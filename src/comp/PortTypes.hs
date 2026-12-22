-- Nominal composite interfaces.  Look up fields on the receiver's
-- qualified type; an identically named field in another package is unrelated.
module PortTypes (
    PortNode(..), portNode,
    Shape(..), portShape, interfaceFields, isGroup, isAuto, nativeConstructor, flipId,
    nativeFieldKind, normalPortType, recursiveType,
    needsPortCheck, legacyProvider, legacyCheck, legacyMethod,
    holdsInterface, holdsNativeInterface, portReceiver,
    fieldTypes, constructorArg, groupEquations
    ) where

import Data.List (intercalate)
import Data.Maybe (isNothing)
import Assump
import CSyntax
import CSyntaxUtil (posLiteral, stringLiteralAt)
import CType (tyConArgs, getArrows, allTConNames, leftTyCon)
import Flags (Flags)
import FStringCompat (mkFString)
import Id
import NativePorts
import Position
import Pragma
import Pred (Qual(..), Instantiate(..), expandSyn)
import PreIds
import PVPrint (pvpString)
import Scheme
import SymTab
import TCMisc (expandSynN)

flipId :: Id
flipId = prelude_id noPosition (mkFString "Flipped")

-- Before inference a payload type can still be unknown. The opposite
-- constructor and its parameters are already fixed by the declaration.
portReceiver :: SymTab -> CType -> CType
portReceiver st = reduce . expandSyn
  where
    reduce t@(TAp c x)
      | leftCon c == Just flipId = opposite c (reduce x)
      | otherwise = TAp (reduce c) (reduce x)
    reduce t = t
    opposite _ (TAp c x) | leftCon c == Just flipId = x
    opposite c (TAp vec x) | leftCon vec == Just idVector = TAp vec (opposite c x)
    opposite c t
      | Just cls <- leftCon t
      , Just (TypeInfo _ _ _ (TIstruct (SInterface ps) _) _) <- findType st cls
      , [other] <- [i | PIComposite i <- ps]
      , Just (TypeInfo _ k _ sort _) <- findType st other =
          cTApplys (TCon (TyCon other (Just k) sort)) (tyConArgs t)
      | otherwise = TAp c t

-- A nominal pair shares all its parameters, regardless of which end
-- is flipped. If an entire interface is a variable we also need the
-- origins of the two operands to choose between it and its dual.
-- Leave concrete mismatches to the path-aware diagnostics in PortLayout.
groupEquations :: SymTab -> Maybe PortRelation -> CType -> CType -> [(CType,CType)]
groupEquations st relation l r = match (portReceiver st l) (portReceiver st r)
  where
    match a b
      | BasicNode _ x <- portNode st a, BasicNode _ y <- portNode st b = [(x,y)]
      | leftCon a == Just idVector, leftCon b == Just idVector
      , [n,x] <- tyConArgs a, [m,y] <- tyConArgs b = (n,m) : match x y
      | Just (TyCon i _ (TIstruct (SInterface ps) _)) <- leftTyCon a
      , Just j <- leftCon b, any (paired i j) ps = zip (tyConArgs a) (tyConArgs b)
      | variable a || variable b = case relation of
          Just SameInterface -> [(a,b)]
          Just FlippedInterface | Just (TypeInfo _ k _ sort _) <- findType st flipId ->
            let flipType t = portReceiver st (TAp (TCon (TyCon flipId (Just k) sort)) t)
            in if variable a then [(a,flipType b)] else [(flipType a,b)]
          _ -> []
      | otherwise = []
    paired i j (PIComposite other) = i == j || other == j
    paired _ _ _ = False
    variable t = leftCon t `elem` [Nothing, Just flipId]

-- Preserve legacy type functions in wrappers. Only a field whose
-- expanded type actually refers to Prelude::Flipped needs this step.
normalPortType :: Flags -> SymTab -> CType -> CType
normalPortType flags st ty
  | flipId `elem` allTConNames t = expandSynN flags st t
  | otherwise = t
  where t = expandSyn ty

isAuto :: [IfcPragma] -> Bool
isAuto ps = or [True | PINativeIfc _ <- ps]

-- Compare the resolved declaration with the owner of the generated root.
-- A same-named legacy constructor may return that very interface.
nativeConstructor :: SymTab -> CType -> Id -> Bool
nativeConstructor st t f
  | Just (cls,ps,_) <- interfaceFields st t
  , Just (VarInfo { vi_assump = qf :>: _ }) <- findVar st f =
      any (qualEq qf) [setIdQual m (getIdQual cls) | PINativeIfc m <- ps]
  | otherwise = False

-- Used both for declaration checking and for the concrete layout.
-- The last flag distinguishes a method (including a nullary method)
-- from a subinterface. Basic ports have their own nominal field types.
interfaceFields :: SymTab -> CType -> Maybe (Id,[IfcPragma],[(Id,CType,Bool)])
interfaceFields st t = do
    (cls,SInterface ps,fields) <- fieldTypes st t
    return (cls,ps,fields)

fieldTypes :: SymTab -> CType -> Maybe (Id,StructSubType,[(Id,CType,Bool)])
fieldTypes st t = do
    i <- leftCon t
    TypeInfo (Just cls) _ _ (TIstruct sub fs) _ <- findType st i
    let args = tyConArgs t
        field f = do
          let qf = setIdQual f (getIdQual cls)
          info <- findFieldInfo st cls qf
          let _ :>: Forall ks (_ :=> ft) = fi_assump info
              -- For data fields remove just the receiver argument.
              -- A stored function retains its own argument types.
              result = case (sub,ft) of
                (SStruct,TAp _ value) -> value
                _ -> snd (getArrows ft)
              method = or [True | PIArgNames _ <- fi_pragmas info]
              -- Method-local variables follow the receiver's variables.
              -- Keep the former generic without losing known parameters.
              ty | length ks <= length args = inst args result
                 | method = inst (args ++ [TGen noPosition n | n <- [length args..length ks-1]]) result
                 | otherwise = result
          return (qf,ty,method)
    fields <- mapM field fs
    return (cls,sub,fields)

constructorArg :: SymTab -> CType -> Id -> Maybe CType
constructorArg st t tag = do
    i <- leftCon t
    cs <- findCon st (setIdQual tag (getIdQual i))
    let args = tyConArgs t
    case [inst args a | info <- cs, ci_id info == i,
                       _ :>: Forall ks (_ :=> ft) <- [ci_assump info],
                       length ks <= length args, [a] <- [fst (getArrows ft)]] of
      [arg] -> return arg
      _ -> Nothing

-- One level of the structure of a port type. The traversals of port types
-- take a type apart with portNode and keep their own handling of each case:
-- classification (portShape), checks of method results (needsPortCheck),
-- field kinds (nativeFieldKind), dictionaries (PortResolve.portContext),
-- elaboration (PortLayout.layout) and the targets of 'assign'.
data PortNode
    = BasicNode PortKind CType                      -- InputPort__ or OutputPort__ of a payload
    | VectorNode CType CType                        -- length and element type
    | FlippedNode CType                             -- Flipped of a type
    | InterfaceNode Id [IfcPragma] [(Id,CType,Bool)] -- an interface and its fields
    | OtherNode                                     -- a variable, data or another type

portNode :: SymTab -> CType -> PortNode
portNode st t
  | Just k <- nativeDirection t, [x] <- tyConArgs t = BasicNode k x
  | Just i <- leftCon t, i == idVector, [n,elt] <- tyConArgs t = VectorNode n elt
  | Just i <- leftCon t, i == flipId, [x] <- tyConArgs t = FlippedNode x
  | Just (cls,ps,fs) <- interfaceFields st t = InterfaceNode cls ps fs
  | otherwise = OtherNode

-- A finite nesting such as Wrap#(Wrap#(T)) revisits a constructor with
-- a strictly smaller argument. Reject recursion without this progress,
-- including a type argument that grows at every visit.
recursiveType :: CType -> [CType] -> Bool
recursiveType t = any (\u -> leftCon t == leftCon u && size t >= size u)
  where
    size :: CType -> Int
    size (TAp f x) = size f + size x
    size _ = 1

-- A method can expose an interface either directly or as an action's result.
fieldResult :: Bool -> CType -> CType
fieldResult method ft
  | method, leftCon t == Just idActionValue, [x] <- tyConArgs t = expandSyn x
  | otherwise = t
  where t = expandSyn ft

-- Check the concrete result again if any member result is unresolved,
-- including mixed declarations whose other fields are already known.
needsPortCheck :: SymTab -> CType -> Bool
needsPortCheck st = visit [] . expandSyn
  where
    visit seen t
      | recursiveType t seen = False
      | otherwise = case portNode st t of
          VectorNode _ elt -> visit seen (expandSyn elt)
          InterfaceNode _ _ fields ->
            or [visit (t:seen) (fieldResult method ft) |
                  (_,ft,method) <- fields, nativeDirection ft == Nothing]
          -- Flipped is a type function as well.
          _ | Just (TyCon _ _ (TIatf {})) <- leftTyCon t -> True
            | otherwise -> isNothing (leftCon t)

-- Parameters containing interface references also keep their identity.
-- PrimPair is the library's tuple representation, including plain data
-- tuples, so inspect the elements of tuples and vectors individually.
holdsInterface :: SymTab -> CType -> Bool
holdsInterface = containsInterface (const True)

holdsNativeInterface :: SymTab -> CType -> Bool
holdsNativeInterface = containsInterface isPortInterface

containsInterface :: ([IfcPragma] -> Bool) -> SymTab -> CType -> Bool
containsInterface accept st = visit [] . expandSyn
  where
    visit seen t
      | recursiveType t seen = False
      | VectorNode _ elt <- portNode st t = visit seen (expandSyn elt)
      | Just cls <- leftCon t, cls == idPrimPair = any (visit seen . expandSyn) (tyConArgs t)
      | Just (_,SInterface ps,_) <- fieldTypes st t = accept ps
      | Just (_,SStruct,fs) <- fieldTypes st t = any (\(_,ft,_) -> visit (t:seen) (expandSyn ft)) fs
      | Just (TyCon _ _ (TIdata tags _)) <- leftTyCon t =
          or [visit (t:seen) (expandSyn ft) | tag <- tags, Just ft <- [constructorArg st t tag]]
      | otherwise = False

data Shape = Composite | Legacy | Deferred | MixedRoot deriving (Eq,Show)

-- A type parameter may stand for either kind of interface. Delay that
-- part of the check until the formal has an actual type. The generated
-- root is the only place where old and new fields can coexist.
portShape :: SymTab -> CType -> Either String Shape
portShape st = shape [] . expandSyn
  where
    shape seen t = case portNode st t of
      VectorNode _ elemTy -> shape seen (expandSyn elemTy)
      FlippedNode x -> do
          s <- shape seen (expandSyn x)
          if s == Legacy || s == MixedRoot
             then Left ("Cannot flip " ++ pvpString x ++ ". Flipped requires a composite interface.")
             else return Composite
      InterfaceNode _ ps fs ->
          if recursiveType t seen
          then return Legacy
          else do
            let check (f,ft,method) = do
                  let ft' = expandSyn ft
                  k <- case nativeDirection ft' of
                    Just _ -> return Composite
                    Nothing | method -> checkMethod (shape (t:seen)) f ft' >> return Legacy
                            | otherwise -> shape (t:seen) ft'
                  return (getIdBaseString f ++ " (" ++ pvpString ft' ++ ")", k)
            fields <- mapM check fs
            let has k = any ((== k) . snd) fields
                bad = Left ("Interface " ++ pvpString t ++
                      " mixes composite ports and legacy fields: " ++
                      intercalate ", " (map fst fields) ++ ".")
            case () of
              _ | has MixedRoot -> if isAuto ps then return MixedRoot else bad
                | has Composite && has Legacy -> if isAuto ps then return MixedRoot else bad
                | has Composite -> return Composite
                | has Legacy || null fs -> return Legacy
                | otherwise -> return Deferred
      _ | Just (TyCon _ _ (TIatf {})) <- leftTyCon t -> return Deferred
        | Nothing <- leftCon t -> return Deferred
        | otherwise -> return Legacy

-- A method can quantify its own type parameters independently of its
-- receiver. Reuse the declaration check when a call instantiates them.
legacyMethod :: SymTab -> Id -> CType -> Either String ()
legacyMethod st = checkMethod (portShape st)

checkMethod :: (CType -> Either String Shape) -> Id -> CType -> Either String ()
checkMethod classify f ft = do
    result <- classify (fieldResult True ft)
    if result `elem` [Composite, MixedRoot]
      then Left ("Method " ++ getIdBaseString f ++ " cannot return composite interface " ++
                 pvpString ft ++ ".")
      else return ()

-- A legacy wrapper may forward an already generated module root.
-- Only the native front end can allocate a manual composite interface.
legacyProvider :: SymTab -> Bool -> CType -> Either String ()
-- ModuleContext pairs a state value with the result of the wrapped
-- module. A tuple is a container, even though PrimPair is an interface.
legacyProvider st True t
  | let u = expandSyn t, leftCon u == Just idPrimPair =
      mapM_ (legacyProvider st True) (tyConArgs u)
legacyProvider st forwardRoot t = do
    kind <- portShape st t
    case (kind,interfaceFields st (expandSyn t)) of
      (Composite,Just (_,ps,_)) | forwardRoot && isAuto ps -> return ()
      (Composite,_) -> Left ("Cannot provide composite interface " ++ pvpString t ++
                            " in a legacy module or a manual definition. Use a native port list.")
      _ -> return ()

legacyCheck :: Bool -> Id -> CType -> CExpr
legacyCheck forwardRoot name t = portCall p "legacyResult"
    [posLiteral p,stringLiteralAt p (getIdBaseString name),
     CCon (if forwardRoot then idTrue else idFalse) [],CHasType (anyExprAt p) (CQType [] t)]
  where p = getPosition name

isGroup :: SymTab -> CType -> Bool
isGroup st t = portShape st t == Right Composite

nativeFieldKind :: SymTab -> CType -> Maybe PortKind
nativeFieldKind st t = case portNode st t of
    BasicNode k _ -> Just k
    InterfaceNode _ ps _ | isPortInterface ps, isGroup st t -> Just PortGroup
    VectorNode _ elt | Just PortGroup <- nativeFieldKind st (expandSyn elt) -> Just PortGroup
    _ -> Nothing
