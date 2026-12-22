-- Elaboration of native endpoints. The evaluator owns reduction and
-- sequencing. This module owns identity, coverage, and continuous drivers.
module IExpandPorts (
    Evaluator(..), portReference, canCollapseSelection, possibleIndex,
    emptyPortVector, markEmpty, emptySide,
    connectLeaf, drive, watch, staticValue, warnUndriven, registeredPort,
    fieldMask, indexMask, sliceMask,
    readValue, portFinal, portFinalOf, finalRefs, finalBits, finalPart, pendingError
    ) where

import Control.Monad (when)
import qualified Data.Array as Array
import qualified Data.Bits as Bits
import Data.List (find, foldl', intercalate, nub)
import qualified Data.Map as M
import Data.Maybe (fromMaybe)
import qualified Data.Set as S

import CType (TISort(..), StructSubType(..))
import Error (ErrMsg(..), ErrorHandle)
import FStringCompat (mkFString)
import Id
import IntLit (ilValue)
import IExpandUtils
import ISyntax
import ISyntaxUtil
import ITransform (iTransExpr)
import IWireSet (wsAddClock)
import IntegerUtil (mask)
import NativePorts (portId, PortSide(..), isPortInterface)
import qualified PortRange as Range
import PortTypes (holdsNativeInterface)
import Position
import PreIds
import Prim (PrimOp(..))

data Evaluator = Evaluator {
    whnf :: HExpr -> G PExpr,
    normalize :: HExpr -> G (PExpr, HWireSet),
    reduce :: HExpr -> G PExpr
    }

-- Inspect a selector without consuming its implicit condition. The data
-- path and the enables still carry the predicate.
view :: Evaluator -> HExpr -> G HExpr
view ev e = do
  P _ v <- whnf ev e
  return v

possibleIndex :: Evaluator -> Integer -> HExpr -> G (Integer -> Bool)
possibleIndex ev = Range.possibleIndex (view ev)

staticValue :: Evaluator -> Position -> String -> HExpr -> G Integer
staticValue ev pos what e = do
  P cond v <- whnf ev e
  case v of
    ICon _ (ICInt _ lit) | cond == pTrue -> return (ilValue lit)
    _ -> do unheapAll v >>= pendingError pos
            errG (pos, EPortDynamic what)

-- Keep every reachable endpoint. [] generates a hardware enable. An
-- unresolved conditional can provide a source, but cannot select a sink.
data Selection = Selection { byCondition :: Bool, enable :: HExpr }

candidates :: Evaluator -> Position -> String -> HExpr ->
              (Selection -> HExpr -> G a) -> G [a]
candidates ev pos path ref leaf = visit (Selection False iTrue) ref
  where
    visit sel expr = do
      P pred x <- whnf ev expr
      when (pred /= pTrue) $ errG (pos,EPortImplicit path)
      case x of
        -- The sink is a one-field struct. Vector is the unary V constructor.
        IAps (ICon _ ICTuple{}) _ [key] -> visit sel key
        IAps (ICon _ ICCon{}) _ [array] -> visit sel array
        IAps (ICon _ (ICPrim _ PrimSetSelPosition)) _ [_,v] -> visit sel v
        IAps (ICon _ (ICPrim _ PrimArrayDynSelect)) [t,sz@(ITNum width)] [array,idx] -> do
          arr <- view ev array
          case arr of
            ICon _ (ICLazyArray _ cells Nothing) -> do
              possible <- possibleIndex ev width idx
              let branch (j, ArrayCell ptr r) =
                    let selected = iePrimEQ sz idx (iMkLitSize width j)
                        next = sel {enable = ieAnd (enable sel) selected}
                    in visit next (IRefT t ptr S.empty r)
              concat <$> mapM branch (filter (possible . fst) (Array.assocs cells))
            _ -> errG (pos,EPortDynamic ("target " ++ path))
        IAps (ICon _ (ICPrim _ PrimIf)) _ [_,a,b] ->
          let next = sel {byCondition = True}
          in (++) <$> visit next a <*> visit next b
        _ -> (:[]) <$> leaf sel x

-- Port numbers start at 0. Prelude marks a port value without a number
-- with -1 (unregisteredPort__) and an absent port with -2 (absentPort__).
registeredPort :: Integer -> Bool
registeredPort key = key >= 0

-- A zero-length port vector has no endpoint IDs. Mark the private array
-- once at creation and consult its actual owners after aliasing/selection.
emptyPortVector :: IType -> Bool
emptyPortVector (ITAp (ITAp (ITCon i _ _) (ITNum 0)) _) = i == idVector
emptyPortVector _ = False

-- The owner of a zero-length port vector, as the label of its array
-- constant. The labels name no function.
emptyLabel :: Position -> PortSide -> Id
emptyLabel pos side = setInternal (mk_dangling_id name pos)
  where name = if side == LocalSide then "__$empty_local" else "__$empty_instance"

markEmpty :: Evaluator -> Position -> PortSide -> HExpr -> G HExpr
markEmpty ev pos side ref = do
  let marker = emptyLabel pos side
      bad = errG (pos,ENativeConnect "Expected an empty Vector port reference.")
  vector <- view ev ref
  case vector of
    IAps con ts [v] -> do
      value <- view ev v
      case value of
        ICon _ c@ICLazyArray{} -> return (IAps con ts [ICon marker c])
        _ -> bad
    _ -> bad

emptySide :: Evaluator -> Position -> String -> HExpr -> G PortSide
emptySide ev pos path ref = do
  let owner _ (ICon i ICLazyArray{})
        | i == emptyLabel pos LocalSide = return LocalSide
        | i == emptyLabel pos InstanceSide = return InstanceSide
      owner _ _ = return UnknownSide
  sides <- candidates ev pos path ref owner
  case nub sides of
    [s] | s /= UnknownSide -> return s
    _ -> errG (pos,ENativeConnect ("Cannot determine a consistent port direction for the empty Vector " ++ path ++ "."))

-- A single statement may reach the same endpoint through several indices.
-- Combine those enables before checking overlap with other statements.
type PortTargets = M.Map Integer HExpr
data Endpoint = Source | Destination PortTargets

portTarget :: Evaluator -> Position -> String -> HExpr -> G Endpoint
portTarget ev pos path ref = do
  endpoints <- candidates ev pos path ref endpoint
  let targets = [(key,gate) | Just (key,gate) <- endpoints]
  if null targets then return Source
    else if length targets == length endpoints
         then return (Destination (M.fromListWith ieOrOpt targets))
         else errG (pos, ENativeConnect
                ("Incompatible directions among the candidates for " ++ path ++ "."))
  where
    dynamic = errG (pos,EPortDynamic ("target " ++ path))
    endpoint sel (ICon _ (ICInt _ lit)) = do
      let key = ilValue lit
      port <- getNativePort key
      case npUse port of
        LocalInput -> return Nothing
        InstanceOutput _ -> do
          setNativePort key port {npUse = InstanceOutput True}
          return Nothing
        _ | byCondition sel -> dynamic
          | otherwise -> return (Just (key,enable sel))
    endpoint _ _ = dynamic

connectLeaf :: Evaluator -> Position -> Bool ->
               (String,HExpr,HExpr) -> (String,HExpr,HExpr) -> G ()
connectLeaf ev pos both (l,x,a) (r,y,b) = do
  left <- portTarget ev pos l x
  right <- portTarget ev pos r y
  let desc = l ++ (if both then " <> " else " = ") ++ r
      connect dst src = driveTargets ev pos desc dst (Whole src)
  case (left,right) of
    (Destination dst, Source) -> connect dst b
    (Source, Destination dst) | both -> connect dst a
                              | otherwise -> errG (pos, ENativeConnect
                                  (l ++ " is a source and cannot be driven from " ++ r ++
                                   ". Use '<>' for a bidirectional connection."))
    _ -> errG (pos, ENativeConnect
            ("Incompatible directions for " ++ l ++ " and " ++ r ++
             ". Each pair needs exactly one source and one driven port."))

drive :: Evaluator -> Position -> String -> HExpr -> HExpr -> HExpr -> G ()
drive ev pos desc ref maskE update = do
  targets <- portTarget ev pos desc ref
  case targets of
    Source -> errG (pos,ENativeConnect (desc ++ ": the destination port is read-only."))
    Destination dst -> do
      extent <- staticValue ev pos "index" maskE
      driveTargets ev pos desc dst (Update extent update)

data Driver = Whole HExpr | Update Integer HExpr

driveTargets :: Evaluator -> Position -> String -> PortTargets -> Driver -> G ()
driveTargets ev pos desc targets driver = mapM_ write (M.toList targets)
  where
    write (key,gate) = do
      port <- getNativePort key
      let n = npWidth port
          zero = iMkLitSize n 0
          (extent,bits) = case driver of
            Whole x -> (2^n-1,x)
            Update m f -> (m,iAp f zero)
          rhs = ieIf (itBitN n) gate bits zero
      driveNativePort ev pos desc key port extent rhs

driveNativePort :: Evaluator -> Position -> String -> Integer -> NativePort -> Integer -> HExpr -> G ()
driveNativePort ev pos desc key port extent rhs = do
  let overlap (m,_,_) = m Bits..&. extent /= 0
  case find overlap (npWrites port) of
    Just (m,prev,_) -> errG (pos,EPortConflict (portPart port (m Bits..&. extent)) prev)
    Nothing -> return ()
  (P cond value,ws) <- normalize ev rhs
  when (cond /= pTrue) $ errG (pos,EPortImplicit (npName port ++ " (" ++ desc ++ ")"))
  let clk = npClock port
      wires = if isMissingDefaultClock clk then ws else wsAddClock clk ws
  chkClockDomain "port" (mkId pos (mkFString (npName port))) wires value
  bits <- mergePortBits pos port extent value
  -- Evaluating the value may have read this port (see readValue).
  pending <- npPending <$> getNativePort key
  setNativePort key port { npBits = bits,
                           npDriven = npDriven port Bits..|. extent,
                           npWrites = (extent,pos,desc) : npWrites port,
                           npPending = pending }

-- Preserve interface selections until their identities and candidate
-- ranges can be checked by the port operations.
portReference :: IType -> Bool
portReference t | emptyPortVector t = groupElement t
  where
    groupElement (ITAp (ITAp (ITCon i _ _) _) elt) | i == idVector = groupElement elt
    groupElement elt = portReference elt
portReference (ITAp t _) = portReference t
portReference (ITCon _ _ (TIstruct (SInterface pragmas) _)) =
    isPortInterface pragmas
portReference (ITCon i _ _) =
    i `elem` map (portId noPosition) ["InputPort", "OutputPort", "PortSink"]
portReference _ = False

-- Keep the selection through projection from tuples and user structs,
-- but still let improveIf merge their ordinary data fields.
canCollapseSelection :: IType -> G Bool
canCollapseSelection t = do
  st <- getSymTab
  let holds a =
        let (headTy,args) = splitITAp a
        in portReference a || any holds args ||
           (aggregate headTy && (not (closed a) || holdsNativeInterface st (iToCT a)))
      aggregate (ITCon _ _ (TIstruct SStruct _)) = True
      aggregate (ITCon _ _ (TIdata _ _)) = True
      aggregate (ITCon _ _ (TItype _ _)) = True
      aggregate _ = False
      -- iToCT requires a concrete type. Keep an open aggregate intact.
      closed ITVar{} = False
      closed ITForAll{} = False
      closed (ITAp f a) = closed f && closed a
      closed _ = True
  return (not (holds t))

-- Evaluate a packed field update with two *independent* symbolic inputs.
-- Neither is part of the emitted module. Only a verified routing of the
-- replacement bits is used as a layout; a user-defined Bits instance can
-- couple fields even when the all-zero and all-one encodings look right.
fieldMask :: Evaluator -> Position -> Integer -> Integer -> HExpr -> HExpr -> G PExpr
fieldMask ev pos n k setter field = do
  let old = setInternal (mkId pos (mkFString "$port_old"))
      new = setInternal (mkId pos (mkFString "$port_new"))
      symbol i width = ICon i (ICModParam (itBitN width))
      update = iAp (iAp setter (symbol old n)) (symbol new k)
  (P pred bits,_) <- normalize ev update
  raw <- unheapAll bits
  errh <- getErrHandle
  let packed = fst (iTransExpr errh raw)
  value <- view ev field
  case Range.fieldLayout old new n k value packed of
    Just layout | pred == pTrue -> do
      case value of
        ICon _ (ICInt _ lit) -> do
          let m = foldl' Bits.setBit 0 [j | (j,Just i) <- zip [0..] layout,
                                             Bits.testBit (ilValue lit) (fromInteger i)]
          return (P pTrue (iMkLitSize n m))
        _ -> do
          let bit Nothing = iFalse
              bit (Just i) = IAps (icSelect pos) [ITNum 1,ITNum i,ITNum k] [field]
          reduce ev (portConcat 1 (map bit layout))
    _ -> errG (pos,ENativePortType
           "Cannot determine an independent packed bit range for this field. Assign the whole port instead.")

-- Keep the tree shallow for large vectors. The first element is the LSB.
portConcat :: Integer -> [HExpr] -> HExpr
portConcat k es = concatBits [(k,e) | e <- es]

concatBits :: [(Integer,HExpr)] -> HExpr
concatBits = reduce
  where
    reduce [] = iMkLitSize 0 0
    reduce [(_,x)] = x
    reduce xs = reduce (pairs xs)
    pairs (x:y:xs) = fuseBits x y : pairs xs
    pairs xs = xs

-- The Bits instances for Bit and Vector pack element 0 at the low end.
-- An arbitrary PrimUpdateable instance need not have that layout.
indexMask :: Evaluator -> Position -> IType -> Integer -> Integer -> Integer ->
                 Bool -> HExpr -> HExpr -> G PExpr
indexMask ev pos ty dx k n active idx child = do
  let len = n `div` k
      standard = case ty of
        ITAp (ITCon i _ _) _ -> i == idBit && k == 1
        ITAp (ITAp (ITCon i _ _) (ITNum l)) _ -> i == idVector && n == l*k
        _ -> False
  when (not standard) $ errG (pos,ENativePortType
      "Cannot determine the packed element layout. Assign the whole port instead.")
  possible <- possibleIndex ev dx idx
  v <- view ev idx
  let live = active && not (isIConInt v)
      gate i | not (possible i) = iMkLitSize k 0
             | live = ieIf (itBitN k) (iePrimEQ (ITNum dx) idx (iMkLitSize dx i))
                           child (iMkLitSize k 0)
             | otherwise = child
  c <- view ev child
  case c of
    ICon _ (ICInt _ lit) | not live -> do
      let add acc j = acc Bits..|. Bits.shiftL (ilValue lit) (fromInteger (j*k))
          indices = case v of
            ICon _ (ICInt _ l) -> [ilValue l | ilValue l < len]
            _ -> filter possible [0..len-1]
      return (P pTrue (iMkLitSize n (foldl' add 0 indices)))
    _ -> reduce ev (portConcat k (map gate [0..len-1]))

sliceMask :: Evaluator -> Integer -> Integer -> HExpr -> HExpr -> G PExpr
sliceMask ev dx n hi lo = do
  width <- Range.sliceWidth (view ev) hi lo
  possible <- possibleIndex ev dx lo
  let include acc i =
        let count = min (n-i) (fromMaybe n width)
        in acc Bits..|. Bits.shiftL (2^count-1) (fromInteger i)
  return (P pTrue (iMkLitSize n (foldl' include 0 (filter possible [0..n-1]))))

-- Keep independently driven spans independent in the expression too.
-- In particular a later runtime bit must not make a constant bit read
-- by an elaboration condition appear dynamic.
mergePortBits :: Position -> NativePort -> Integer -> HExpr -> G HExpr
mergePortBits pos port extent new
  | extent == 0 = return (npBits port)
  | extent == 2^width - 1 = return new
  | otherwise = do
      errh <- getErrHandle
      let piece (selected,lo,n) =
            let val = if selected then new else npBits port
                part = IAps (icSelect pos) [ITNum n, ITNum lo, ITNum width] [val]
            in (n, fst (iTransExpr errh part))
      return (concatBits (map piece (Range.spans width extent)))
  where
    width = npWidth port

watch :: Integer -> G ()
watch key = do
  port <- getNativePort key
  case npUse port of
    InstanceOutput _ -> setNativePort key port {npUse = InstanceOutput True}
    _ -> return ()

-- A read sees the final value of the port. Bits driven so far already
-- have it. The rest are placeholders, replaced once every driver is known.
readValue :: Integer -> NativePort -> G HExpr
readValue key port
  | npDriven port == 2^width - 1 = return (npBits port)
  | otherwise = do
      errh <- getErrHandle
      setNativePort key port { npPending = True }
      let piece (True,lo,n) = (n, finalBits errh port lo n)
          piece (False,lo,n) = (n, portFinal key lo n)
      return (concatBits (map piece (Range.spans width (npDriven port))))
  where
    width = npWidth port

portFinal :: Integer -> Integer -> Integer -> HExpr
portFinal key lo n = IAps (ICon idFinal (ICPrim t PrimPortFinal)) [ITNum n]
                          [iMkLitAt noPosition itInteger key, iMkLitAt noPosition itInteger lo]
  where
    idFinal = mkId noPosition (mkFString "primPortFinal")
    t = ITForAll v IKNum (itInteger `itFun` itInteger `itFun` aitBit (ITVar v))
    (v,_,_) = take3tmpVarIds

portFinalOf :: IExpr a -> Maybe (Integer, Integer, Integer)
portFinalOf (IAps (ICon _ (ICPrim _ PrimPortFinal)) [ITNum n]
                  [ICon _ (ICInt { iVal = k }), ICon _ (ICInt { iVal = l })]) =
  Just (ilValue k, ilValue l, n)
portFinalOf _ = Nothing

-- Placeholders in an expression, without following heap references.
finalRefs :: IExpr a -> [(Integer, Integer, Integer)]
finalRefs e | Just r <- portFinalOf e = [r]
finalRefs (IAps f _ es) = concatMap finalRefs (f:es)
finalRefs (ILam _ _ b) = finalRefs b
finalRefs (ILAM _ _ b) = finalRefs b
finalRefs _ = []

-- n bits of the drivers of a port, starting at bit lo.
finalBits :: ErrorHandle -> NativePort -> Integer -> Integer -> HExpr
finalBits errh port lo n
  | lo == 0 && n == width = npBits port
  | otherwise = fst (iTransExpr errh (IAps (icSelect (npPos port)) [ITNum n, ITNum lo, ITNum width] [npBits port]))
  where
    width = npWidth port

finalPart :: NativePort -> Integer -> Integer -> String
finalPart port lo n = portPart port ((2^n - 1) `Bits.shiftL` fromInteger lo)

-- A value needed during elaboration cannot wait for later drivers.
pendingError :: Position -> HExpr -> G ()
pendingError pos e = case finalRefs e of
  (key,lo,n):_ -> do
    port <- getNativePort key
    errG (pos, EPortUnassigned (finalPart port lo n))
  [] -> return ()

warnUndriven :: NativePort -> G ()
warnUndriven port = do
  let missing = mask (npWidth port) (Bits.complement (npDriven port))
  when (missing /= 0) $ eWarning (npPos port,WPortUnconnected (portPart port missing))

-- Include all disjoint ranges, with bit zero at the right of the packed value.
portPart :: NativePort -> Integer -> String
portPart port bits
  | bits == mask (npWidth port) (-1) = npName port
  | otherwise = intercalate ", " [part lo n | (True,lo,n) <- Range.spans (npWidth port) bits]
  where
    part lo n = npName port ++ "[" ++ high ++ show lo ++ "]"
      where high = if n == 1 then "" else show (lo+n-1) ++ ":"
