-- Value arguments are checked once their enclosing binds and static
-- branches are known. Return a module expression to the ordinary evaluator.
module IExpandParams (adaptModuleMonad, prepareInstance, checkInlineParam) where

import Control.Monad (when)
import Control.Monad.IO.Class (liftIO)
import qualified Data.Array as Array
import Data.List (intercalate)
import qualified Data.Map as M
import Data.Maybe (fromMaybe, listToMaybe, mapMaybe)
import qualified Data.Set as S
import Debug.Trace (traceM)

import Error (ErrMsg(..), internalError)
import Flags (verbose)
import Id
import IntLit (ilValue)
import IExpandUtils
import IConv (iConvField)
import IStateLoc (IStateLoc, stateLocToId)
import ISyntax
import ISyntaxUtil
import PFPrint (ppReadable)
import PortTypes (holdsInterface)
import Position
import PreIds
import Prim (PrimOp(..))
import SpecKey
import SymTab (SymTab, ConInfo(..), findCon, findSClass)
import CType (CTypeclass(..), TISort(TIdata, TIstruct), StructSubType(SClass))
import Pred (inputPositions)
import Util (fromJustOrErr)

type Eval = HExpr -> G PExpr

-- A request in the base Module monad waits for a module bind. For
-- another IsModule context, lift the request only if switching to the
-- base dictionary preserves every other argument type. Otherwise inline.
adaptModuleMonad :: Id -> IType -> HExpr -> [IType] -> [HExpr] -> G (Maybe HExpr)
adaptModuleMonad i ty f ts es = do
  t <- instFunType ty ts
  case snd (itGetArrows t) of
    ITAp (ITCon m _ _) _ | m == idModule -> return Nothing
    ITAp m ifct -> do
      env <- getDefEnv
      svc <- getNativeService
      let impl = bodyId i
          e = fromJustOrErr ("Missing native module " ++ show i) (M.lookup impl env)
          inline = return (Just (IAps e ts es))
          strip (ITForAll v _ t) = let (vs,r) = strip t in (v:vs,r)
          strip t = ([],t)
          (vars,fun) = strip ty
          argTypes = fst (itGetArrows t)
          dictionaries = [(j,mv,cv,c,d) |
              (j,(a,b,d)) <- zip [0..] (zip3 (fst (itGetArrows fun)) argTypes es),
              ITAp (ITAp (ITCon cls _ _) (ITVar mv)) (ITVar cv) <- [a], cls == idIsModule,
              ITAp (ITAp _ m') c <- [b], m' == m]
      case (nsBaseDict svc,dictionaries) of
        (Just (di,dt@(ITAp (ITAp _ bm) bc)),[(j,mv,cv,c,d)])
            | Just dd <- M.lookup di env, length es == length argTypes -> do
          let ts' = zipWith (\v a -> if v == mv then bm else if v == cv then bc else a) vars ts
              change x xs = take j xs ++ x : drop (j+1) xs
          (args,result) <- itGetArrows <$> instFunType ty ts'
          if args == change dt argTypes && result == ITAp bm ifct
            then do
              flags <- getFlags
              sym <- getSymTab
              let liftMethod = iConvField flags sym idIsModule idLiftModule
                  call = IAps f ts' (change (ICon di (ICDef dt dd)) es)
              return (Just (IAps (IAps liftMethod [m,c] [d]) [ifct] [call]))
            else inline
        _ -> inline
    _ -> return Nothing

-- Instantiate a template after all enclosing module binds, conditions and
-- loop indices have been evaluated. The leading term arguments are the
-- typechecker dictionaries, which are not source-level module parameters.
prepareInstance :: Eval -> IStateLoc -> Id -> IType -> [IType] -> [HExpr] ->
                   G (NativeImplementation,IType,[HExpr])
prepareInstance eval ns owner funTy ts es = do
  service <- getNativeService
  env <- getDefEnv
  st <- getSymTab
  norm <- getTypeNormalizer
  signature <- instFunType funTy ts
  let (names,params,props) = fromJustOrErr ("Missing native signature " ++ show owner)
                              (M.lookup owner (nsTemplates service))
      (args,result) = itGetArrows signature
      (dicts,actuals) = splitAt (length es - length params) es
      formals = zip3 params (map norm (drop (length dicts) args)) actuals
      impl = bodyId owner
      body = ICon impl (ICDef funTy (fromJustOrErr ("Missing body " ++ show impl) (M.lookup impl env)))
      inline = return (WrappedModule (IAps body ts es),result,[])
  case norm result of
    ITAp (ITCon m _ _) ifct
      | m == idModule
      , all (\(_,t,_) -> isWireParam t || staticParamType st t) formals -> do
        -- An empty clock or reset is part of the key. The module is then
        -- built without that port, and its conditions see the empty value.
        empties <- mapM (\(_,t,x) -> if isWireParam t then emptyWire eval x else return Nothing) formals
        let (ifc,tyArgs) = splitITAp ifct
            types = [SpecArg i (typeKey t)
                     | (i,t) <- zip names tyArgs]
            wired = zip formals empties
            ports = [(i,t) | ((i,t,_),Nothing) <- wired, isWireParam t]
            inst = getIdBaseString (stateLocToId ns)
        -- An alias has no type parameters of its own. Its interface is the
        -- interface of its target at the actual types.
        when ((not (null names) && length tyArgs /= length names) || length formals /= length params) $
          internalError ("Native module signature mismatch " ++ ppReadable (owner,ifc))
        frozen <- mapM (\((i,t,x),empty) -> case empty of
                       Just (v,s) -> return (v,Just (SpecArg i s))
                       Nothing | isWireParam t -> return (IVar i,Nothing)
                       _ -> do
                         let path = nsPath service ++ [instancePortName ns (getIdBaseString i)]
                         (e,s) <- inspectParam eval FreezeParam (getPosition i) (intercalate "." path) t x
                         return (e,Just (SpecArg i s))) wired
        dictionaries <- mapM unheapDictionary dicts
        let key = makeSpecKey owner (types ++ mapMaybe snd frozen)
            app = IAps body (map norm ts) (dictionaries ++ map fst frozen)
            value = foldr (uncurry ILam) app ports
            -- The base Module dictionary is fixed. A constraint with no
            -- value fields (e.g. Flip__) has no implementation to bind:
            -- its evidence may have been erased at an inferred call site.
            hasMethods t = case splitITAp t of
                (ITCon cls _ (TIstruct SClass members),_) ->
                    cls /= idIsModule && not (null members)
                _ -> False
            chosen = [(norm t,f) | (t,d) <- zip args dictionaries, hasMethods t,
                          f <- fdVars d, not (isUnqualId f)]
            origins = S.toAscList (S.fromList (map (dictionaryOrigin st) chosen))
            request = NativeRequest key inst ifct ports value origins props
                        (getPosition (stateLocToId ns))
        flags <- getFlags
        when (verbose flags) $ traceM ("specialization " ++ fullKey key ++ " at " ++ inst)
        implementation <- liftIO (nsSpecialize service request)
        return (implementation,ifct,[x | ((_,t,x),Nothing) <- wired, isWireParam t])
    _ -> inline

-- noClock and noReset are recognized by value.
emptyWire :: Eval -> HExpr -> G (Maybe (HExpr,String))
emptyWire eval x = do
    P _ v <- eval x
    return $ case v of
      ICon _ (ICClock { iClock = c }) | c == noClock -> Just (v,"noClock")
      ICon _ (ICReset { iReset = r }) | r == noReset -> Just (v,"noReset")
      _ -> Nothing

-- Use the same input positions as instance selection. A derived result
-- (e.g. Bits#(Word,n) changing from 8 to 9 in Datum) can change when the
-- same source package is edited. Its value is not an implementation name.
dictionaryOrigin :: SymTab -> (IType,Id) -> String
dictionaryOrigin st (t,f) =
    case splitITAp t of
      (base@(ITCon cls _ _), args)
        | Just c <- findSClass st (CTypeclass cls) ->
            let inputs = [a | (j,a) <- zip [0..] args, elem j (inputPositions c)]
            in getIdQualString f ++ "::" ++ typeKey (foldl ITAp base inputs)
      _ -> qualifiedName f

checkInlineParam :: Eval -> IStateLoc -> Position -> String -> IType -> HExpr -> G ()
checkInlineParam eval ns pos name t x = do
  service <- getNativeService
  let path = intercalate "." (nsPath service ++ [instancePortName ns name])
  _ <- inspectParam eval CheckInline pos path t x
  return ()

-- Extra clocks and resets are wired independently. Interface, function
-- and module arguments remain live references within the parent.
staticParamType :: SymTab -> IType -> Bool
-- The Prelude represents tuples as PrimPair interfaces even when they
-- contain only ordinary data. Preserve references in mixed tuples.
staticParamType st (ITAp (ITAp (ITCon i _ _) a) b) | i == idPrimPair =
    staticParamType st a && staticParamType st b
staticParamType st t = not (liveReference t || holdsInterface st (iToCT t))

-- A tuple is a container even though PrimPair is declared as an interface.
liveReference :: IType -> Bool
liveReference (ITAp (ITAp (ITCon i _ _) _) _) | i == idPrimPair = False
liveReference (ITAp (ITCon i _ _) _) | i == idModule = True
liveReference t = isIfcType t || isFunType t || isWireParam t

-- Inline arguments retain live references, but a reference in one field
-- must not exempt its neighbours from the constant-value check.  Only the
-- specialization path uses the rebuilt tree and its canonical spelling.
data ParamMode = CheckInline | FreezeParam

-- The constructor of a data type with this tag, as written in the key.
constructorName :: SymTab -> IType -> Integer -> Maybe String
constructorName sym t tag = case fst (splitITAp t) of
    ITCon ty _ (TIdata cs _) ->
        listToMaybe [getIdBaseString c | c <- cs,
                     ConInfo { ci_id = i, ci_taginfo = cti } <- fromMaybe [] (findCon sym c),
                     qualEq ty i, conTag cti == tag]
    _ -> Nothing

inspectParam :: Eval -> ParamMode -> Position -> String -> IType -> HExpr -> G (HExpr,String)
inspectParam eval mode pos = go
  where
    bad path = errG (pos,EPortParam path)
    fields fs ss = "{" ++ intercalate "," (zipWith (\i s -> getIdBaseString i ++ "=" ++ s) fs ss) ++ "}"
    pretty sym t fallback xs ss = case (t,xs,ss) of
      (_, [ICon _ (ICInt _ lit)], _) | t == itBool ->
        if ilValue lit == 0 then "False" else "True"
      (ITAp (ITCon i _ _) (ITNum n),[ICon _ (ICInt _ lit)],_) | i == idInt || i == idUInt ->
        let x = ilValue lit
        in show (if i == idInt && n > 0 && x >= 2^(n-1) then x - 2^n else x)
      (ITAp (ITAp (ITCon i _ _) _) _,_,[s]) | i == idVector -> s
      -- A constructor without a payload is evaluated to its tag (PrimChr).
      (_,[ICon _ (ICInt _ lit)],_) | Just c <- constructorName sym t (ilValue lit) -> c
      _ -> fallback ss
    record path con c ts xs fallback = do
      (args,t) <- itGetArrows <$> instFunType (iConType c) ts
      let paths = case c of
            ICTuple _ fs -> [path ++ "." ++ getIdBaseString f | f <- fs]
            _ -> replicate (length xs) path
      -- Never let a truncated zip silently skip an ordinary field.
      when (length args /= length xs || length paths /= length xs) $
          internalError ("Invalid parameter constructor at " ++ path)
      (ys,ss) <- unzip <$> sequence (zipWith3 go paths args xs)
      sym <- getSymTab
      return (IAps con ts ys,pretty sym t fallback ys ss)
    go path t e | CheckInline <- mode, liveReference t = return (e,"")
    go path _ e = do
      P pred value <- eval e
      when (pred /= pTrue) (bad path)
      case value of
        ICon _ (ICInt t lit) -> return (iMkLitAt pos t (ilValue lit),show (ilValue lit))
        ICon _ (ICReal _ d) -> return (iMkRealLitAt pos d,realKey d)
        ICon _ (ICChar _ c) -> return (iMkCharAt pos c,show c)
        ICon _ (ICString _ s) -> return (iMkStringAt pos s,stringKey s)
        ICon _ (ICTuple {}) -> return (value,"{}")
        ICon _ (ICLazyArray (ITAp _ t) arr Nothing) -> do
          let cell (j,ArrayCell n r) = go (path ++ "[" ++ show j ++ "]") t (IRefT t n S.empty r)
          (ys,ss) <- unzip <$> mapM cell (Array.assocs arr)
          return (IAps (icPrimBuildArray (length ys)) [t] ys,"[" ++ intercalate "," ss ++ "]")
        IAps con@(ICon _ c@(ICTuple _ fs)) ts xs -> record path con c ts xs (fields fs)
        IAps con@(ICon i c@(ICCon {})) ts xs ->
          record path con c ts xs (\ss -> getIdBaseString i ++ "(" ++ intercalate "," ss ++ ")")
        IAps con@(ICon _ c@(ICPrim _ PrimChr)) ts xs -> record path con c ts xs (intercalate ",")
        _ -> bad path
