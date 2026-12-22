module TypeCheck(cTypeCheck,
                 cCtxReduceDef, cCtxReduceIO,
                 topExpr,
                 qualifyClassDefaults,
                 CATFCache, mergeCATFCaches
                ) where

import Data.Char(isAlphaNum)
import Data.List
import Data.Maybe(catMaybes, fromMaybe, isJust)
import Data.Graph(stronglyConnComp, flattenSCC)
import Control.Monad(when)
import qualified Data.Map as M
import qualified Data.Set as S

import PFPrint
import Id
import Error(internalError, EMsg, WMsg, ErrMsg(..),
             ErrorHandle, bsError, bsErrorNoExit, bsErrorUnsafe, bsWarning)
import ContextErrors
import Flags(Flags, enablePoisonPills, allowIncoherentMatches)
import CSyntax
import CType(isGeneratedTVar, tVarKind)
import PoisonUtils
import Type
import Subst
import SolvedBinds
import TIMonad
import TCMisc
import TCheck
import CtxRed
import SymTab
import Assump
import Pred(predToCPred)
import CSubst(cSubstN)
import CFreeVars(getFVC, getFTCC, getFVD, fvSetToFreeVars)
import MakeSymTab(convCQType)
import Scheme(quantify)
import Util(separate, apFst, quote)

-- Missing provisos of the native modules named in the set are returned
-- instead of reported (see tiExpl).
cTypeCheck :: ErrorHandle -> Flags -> S.Set String -> SymTab -> CPackage ->
             IO (CPackage, Bool, S.Set Id, CATFCache, [(Id,CQType)])
cTypeCheck errh flags natives symtab (CPackage name exports imports impsigs fixs defns includes) = do
    (typecheckedDefns, typeWarns, usedPkgs, haveErrors, atfCache, inferred) <-
        tiDefns errh symtab flags natives defns

    -- Issue type warnings
    when (not (null typeWarns)) $ bsWarning errh typeWarns

    return (CPackage name exports imports impsigs fixs typecheckedDefns includes,
            haveErrors,
            usedPkgs,
            atfCache,
            inferred)


-- Type check the top-level definitions. They are independent, except that
-- a native module may need provisos that its generated type does not state,
-- e.g. those of a generic child module (see tiExpl). The native modules are
-- checked first, children before parents: the provisos recorded for one are
-- added to its type, in the symbol table as well, before its parents are
-- checked. One pass covers a chain of any depth. The types of the native
-- modules that gained provisos are returned.
tiDefns :: ErrorHandle -> SymTab -> Flags -> S.Set String -> [CDefn] ->
           IO ([CDefn], [WMsg], S.Set Id, Bool, CATFCache, [(Id,CQType)])
tiDefns errh s0 flags natives ds = do
  let ai = allowIncoherentMatches flags
  let nativeId (CValueSign (CDef i _ _)) | S.member (getIdBaseString i) natives = Just i
      nativeId _ = Nothing
      checkWith infer s d = runTI flags ai s $ do
                  setInferTarget (if infer then nativeId d else Nothing)
                  checked <- tiOneDef d
                  checkNativeInference (getFree checked)
                  return checked
      indexed = zip [0 :: Int ..] ds
      (s, nativeResults, signatures) =
          inferNatives nativeId checkWith s0 [(k,d) | (k,d) <- indexed, isJust (nativeId d)]
      check = checkWith True s
      summarize ti_res = (defErr, warns, usedPkgs, atfCache)
        where (warns, usedPkgs, atfCache) = (tiWarnings ti_res, tiUsedPackages ti_res, tiATFCache ti_res)
              defErr = case tiResult ti_res of
                          (Left emsgs)  -> Left emsgs
                          (Right cdefn) -> rmFreeTypeVars cdefn
  let results = [fromMaybe (check d) (M.lookup k nativeResults) | (k,d) <- indexed]
  let (checks, wss, pkgss, atfCaches) = unzip4 (map summarize results)
  let (errors, ds') = apFst concat $ separate checks
  let have_errors = not (null errors)
  let mkErrorDef (Left _)  (CValueSign (CDef i t _)) = Just (mkPoisonedCDefn i t)
      mkErrorDef (Left _)  (Cclass {}) = Nothing
      mkErrorDef (Left _)  (CValue {}) = Nothing -- Can't recover from missing signature error.
      mkErrorDef (Left _)  d = internalError ("tiDefns - not CValueSign or Cclass: " ++ ppReadable d)
      mkErrorDef (Right _) _ = Nothing
  let error_defs = catMaybes (zipWith mkErrorDef checks ds)
  let (double_error_msgs, error_defs') =
          apFst concat $ separate $ map (\(x,_,_,_) -> x) (map (summarize . check) error_defs)
  -- Accumulate all used packages (only from the first round, poison pills don't use new symbols)
  let allUsedPkgs = S.unions pkgss
  let mergedATFCache = foldl mergeCATFCaches M.empty atfCaches
  -- XXX: we give up - some type signatures are bogus
  when ((not (null double_error_msgs)) || (have_errors && not (enablePoisonPills flags))) $
      bsError errh (nub errors) -- the underyling error should be in errors
  when (have_errors && enablePoisonPills flags) $ bsErrorNoExit errh errors
  return (ds' ++ error_defs', concat wss, allUsedPkgs, have_errors, mergedATFCache, signatures)

-- Check the native modules children first, by the strongly connected
-- components of their references. A component is checked again after its
-- recorded provisos are added, until it records none. Provisos that cannot
-- be added, or keep coming back, are reported by a check without inference.
inferNatives :: (CDefn -> Maybe Id) -> (Bool -> SymTab -> CDefn -> TIResult CDefn) ->
                SymTab -> [(Int,CDefn)] -> (SymTab, M.Map Int (TIResult CDefn), [(Id,CQType)])
inferNatives nativeId checkWith s0 nds = foldl component (s0, M.empty, []) sccs
  where
    names = S.fromList [getIdBaseString i | (_,d) <- nds, Just i <- [nativeId d]]
    refs (CValueSign def) = [n | v <- fvSetToFreeVars (getFVD def),
                                 let n = getIdBaseString v, S.member n names]
    refs _ = []
    sccs = stronglyConnComp [((k,d), getIdBaseString i, refs d) | (k,d) <- nds, Just i <- [nativeId d]]
    component (s, rs, sigs) scc = settle (8 :: Int) s (flattenSCC scc) sigs
      where
        settle n s' members sigs' =
          let checked = [(k, checkWith True s' d) | (k,d) <- members]
              found = concat [tiInferred r | (_,r) <- checked]
              members' = [(k, addProvisos found d) | (k,d) <- members]
              grown = [d' | ((_,d),(_,d')) <- zip members members', signature d /= signature d']
              finish s'' results sigs'' = (s'', foldr (uncurry M.insert) rs results, sigs'')
          in if null found then finish s' checked sigs'
             else if null grown || n == 0
             then finish s' [(k, checkWith False s' d) | (k,d) <- members] sigs'
             else settle (n - 1) (foldl updateSignature s' grown) members'
                         ([(i,qt) | CValueSign (CDef i qt _) <- grown] ++
                          [sig | sig@(i,_) <- sigs', i `notElem` [j | CValueSign (CDef j _ _) <- grown]])
    signature (CValueSign (CDef _ qt _)) = Just qt
    signature _ = Nothing

-- Add the provisos recorded for a native module to its type.
addProvisos :: [(Id,[CPred])] -> CDefn -> CDefn
addProvisos found d@(CValueSign (CDef j (CQType ps t) cs))
  | new@(_:_) <- concat [qs | (i,qs) <- found, getIdBaseString i == getIdBaseString j] =
      CValueSign (CDef j (CQType (ps ++ (nub (readableTyVars d new) \\ ps)) t) cs)
addProvisos _ d = d

-- Give the symbol table the new type of a native module.
updateSignature :: SymTab -> CDefn -> SymTab
updateSignature s (CValueSign (CDef j qt _))
  | Just (VarInfo k (v :>: _) dep pkg) <- findVar s j, Right q <- convCQType s qt =
      addVarsUQ s [(v, VarInfo k (v :>: quantify (tv q) q) dep pkg)]
updateSignature s _ = s

nullAssump :: [Assump]
nullAssump = []

-- The provisos recorded for a native module become part of its type. Name
-- the type variables generated for them after their kind, skipping any
-- name that occurs in the definition.
readableTyVars :: CDefn -> [CPred] -> [CPred]
readableTyVars d ps = [CPred c (apSub sub ts) | CPred c ts <- ps]
  where
    text = show d
    fresh = nub [v | CPred _ ts <- ps, v <- tv ts, isGeneratedTVar v]
    prefix v = case tv_kind v of
                 KNum -> "n"
                 KStr -> "s"
                 _ -> "t"
    pick used v = head [n | k <- [1 :: Int ..], let n = prefix v ++ show k,
                            S.notMember n used, not (occursName n text)]
    step used v = let n = pick used v in (S.insert n used, (v, n))
    sub = mkSubst [(v, TVar (tVarKind (setIdBaseString (tv_name v) n) (tv_kind v)))
                  | (v, n) <- snd (mapAccumL step S.empty fresh)]

-- Whether the name occurs as a whole identifier in the text.
occursName :: String -> String -> Bool
occursName n = go ' '
  where
    go prev rest@(c:cs) = (not (identChar prev) && n `isPrefixOf` rest &&
                           not (identChar (head (drop (length n) rest ++ " ")))) || go c cs
    go _ [] = False
    identChar c = isAlphaNum c || c `elem` "_$'"

tiOneDef :: CDefn -> TI CDefn
tiOneDef d@(CValueSign (CDef i t s)) = do
        --trace ("TC " ++ ppReadable i) $ return ()
        (rs, ~(CLValueSign d' _)) <- tiExpl nullAssump (i, t, s, [])
        -- A native module records the provisos it still needs (see tiExpl).
        infer <- if null rs then return False else inferringFor i
        if infer then recordInferred (nub (map (predToCPred . toPred) rs))
        else checkTopPreds (Just i) d rs
        s <- getSubst'
        clearSubst
        return (CValueSign (apSub s d'))
tiOneDef d@(Cclass incoh cps ik is fd ats fs) = do
    let -- we can assume that the current class is available, so make it
        -- as a pred
        ts :: [CType]
        ts = map cTVar is -- XXX no kind?
        this_p :: CPred
        this_p = CPred (CTypeclass (iKName ik)) ts
        tiF :: CField -> TI CField
        tiF f@(CField { cf_default = [] }) = return f
        tiF f@(CField fid _ (CQType fps fty) fcs _) = do
          let -- we don't need to include the superclasses ("cps")
              fps' = [this_p] ++ fps
              fqt' = CQType fps' fty
          (rs, ~(CLValueSign (CDefT _ _ _ fcs') _))
               <- tiExpl nullAssump (fid, fqt', fcs, [])
          checkTopPreds (Just fid) fid rs
          clearSubst
          return (f { cf_default = fcs' })
    fs' <- mapM tiF fs
    -- XXX We could return the mangled typechecked clauses here if
    -- XXX * we typecheck Cclass first and re-insert into the symt
    -- XXX * typecheck the rest of the pkg (which may use those defaults)
    -- XXX   and have "tiExpl" of structs not re-typecheck defaults
    -- XXX * have "genSign" use the symt containing the typechecked defaults
    -- XXX Until then, "genSign" inserts qualifiers, to preserve the scope
    -- traceM ("Cclass: " ++ ppReadable fs')
    return d
tiOneDef d@(CValue i s) = errorAtId ENoTopTypeSign i
tiOneDef d = return d

-- Force the substitution to make sure we don't drag around cruft.
getSubst' :: TI Subst
getSubst' = do
        s <- getSubst
        if s == s then return s else internalError "TypeCheck.getSubst': s /= s (WTF!?)"

-- Any predicates at the top level should be reported as an error
checkTopPreds :: (HasPosition a, PPrint a) => Maybe Id -> a -> [VPred] -> TI ()
checkTopPreds _ _ [] = return ()
checkTopPreds mid a ps = do
    -- reduce the predicates as much as possible
    (ps', ls) <- satisfy [] ps
    if null ps' then
        -- they shouldn't reduce away completely
        internalError ("checkTopPreds " ++ ppReadable (a, ps))
     else do
        addExplPreds []  -- add en empty context
        handleContextReduction mid (getPosition a) ps'

-- typecheck an expression as a top-level object
-- returning any unsatisfied preds
topExpr :: CType -> CExpr -> TI ([VPred], CExpr)
topExpr td e = do
  (ps, e') <- tiExpr [] td e
  (ps', sbs0) <- satisfy [] ps
  sbs <- warnTransitiveIncoherent sbs0
  s <- getSubst
  let rec_defls    = getRecursiveDefls sbs
      nonrec_defls = getNonRecursiveDefls sbs
  -- Generate code: nonrec outside (letseq), rec inside (letrec)
  return (apSub s (ps', cLetSeq nonrec_defls $ cLetRec rec_defls e'))

------

qualifyClassDefaults :: ErrorHandle -> SymTab -> [CDefn] -> [CDefn]
qualifyClassDefaults errh symt ds =
    let
        mkCQual c =
            case (findCon symt c) of
              Just [ConInfo { ci_assump = (qc :>: _) }] -> (c, qc)
              Just ds ->
                  let msg = "The signature file generation for typeclass " ++
                            "defaults cannot disambiguate the constructor " ++
                            quote (getIdString c) ++ ".  Perhaps adding " ++
                            "a package qualifier will help."
                  in  bsErrorUnsafe errh [(getPosition c, EGeneric msg)]
              Nothing ->
                  -- it could be a struct/interface (or an alias of one?)
                  case (findType symt c) of
                    Just (TypeInfo (Just qc) _ _ _ _) -> (c, qc)
                    _ -> internalError ("qualifyClassDefaults: " ++
                                        "constructor not found: " ++
                                        ppReadable c)
        mkTQual t =
            case (findType symt t) of
              Just (TypeInfo (Just qt) _ _ _ _) -> (t, qt)
              Just (TypeInfo Nothing _ _ _ _) ->
                  internalError ("qualifyClassDefaults: " ++
                                 "unexpected numeric or string type: " ++ ppReadable t)
              Nothing -> internalError ("qualifyClassDefaults: " ++
                                        "type not found: " ++ ppReadable t)
        mkVQual v =
            case (findVar symt v) of
              Just (VarInfo _ (qv :>: _) _ _) -> (v, CVar qv)
              Nothing -> internalError ("qualifyClassDefaults: " ++
                                        "var not found: " ++ ppReadable v)
        qualDef (Cclass incoh cps ik is deps ats fs) =
            let qualField (CField fi fps fqt fdefaults foqt) =
                    let (csets, vsets) = unzip $ map getFVC fdefaults
                        cset = S.unions csets
                        vset = S.unions vsets
                        tset = S.unions (map getFTCC fdefaults)
                        -- make the mappings
                        cmap = M.fromList (map mkCQual (S.toList cset))
                        vmap = M.fromList (map mkVQual (S.toList vset))
                        tmap = M.fromList (map mkTQual (S.toList tset))
                        -- substitute into the clauses
                        fdefaults' = cSubstN (tmap,cmap,vmap,M.empty) fdefaults
                    in  (CField fi fps fqt fdefaults' foqt)
            in  (Cclass incoh cps ik is deps ats (map qualField fs))
        qualDef d = d
    in
        map qualDef ds

------

-- remove free type variables from toplevel definitions:
--  - substitute vars of kind * with ()
--  - report unknown size on remaining free vars of kind #
-- crash on free type variables of other kinds (presumed typecheck bug)
rmFreeTypeVars :: CDefn -> Either [EMsg] CDefn
rmFreeTypeVars defn
    | null typeVars = Right defn
    | not (null unresolvedTypeVarsNum) = Left msgs
    | null typeVarsBad =
        Right (apSub substitution defn)
    | otherwise = internalError ("Typecheck.rmFreeD: toplevel type vars with" ++
                                 " kind neither * nor #:\n" ++
                                 ppReadable [(var, kind var) | var <- typeVarsBad] ++
                                 ppReadable defn)
    where typeVars = getFree defn
          (unresolvedTypeVarsNum, typeVars') = partition ((== KNum) . kind) typeVars
          (typeVarsStar, typeVarsBad) = partition ((== KStar) . kind) typeVars'
          substitution = mkSubst (zip typeVarsStar (repeat tPrimUnit))
          msgs = [(getPosition var, EUnknownSize) | var <- unresolvedTypeVarsNum]

-- get free type variables and hints about unknown size bit vectors
getFree :: CDefn -> [TyVar]
getFree (CValueSign (CDefT i vs qt cs)) = concatMap (getFreeC vs) cs
getFree d = []

getFreeC :: [TyVar] -> CClause -> [TyVar]
getFreeC vs (CClause ps qs e) = concatMap (getFreeQ vs) qs ++ getFreeE vs e

getFreeQ :: [TyVar] -> CQual -> [TyVar]
getFreeQ vs (CQGen t p e) = getFreeT vs t ++ getFreeE vs e
getFreeQ vs (CQFilter e) = getFreeE vs e

getFreeE :: [TyVar] -> CExpr -> [TyVar]
--getFreeE vs (CLam i e) = getFreeE vs e
--getFreeE vs (CLamT i _ e) = getFreeE vs e
getFreeE vs (Cletseq ds e) = concatMap (getFreeD vs) ds ++ getFreeE vs e
getFreeE vs (Cletrec ds e) = concatMap (getFreeD vs) ds ++ getFreeE vs e
getFreeE vs (CSelectT ti i) = []
getFreeE vs (CConT t i es) = concatMap (getFreeE vs) es
--getFreeE vs (Ccase _ _ _) =
getFreeE vs (CStructT t fs) = getFreeT vs t ++ concatMap (getFreeE vs . snd) fs
getFreeE vs e@(CAny {}) = []
getFreeE vs e@(CVar _) = []
getFreeE vs e@(CApply f es) = getFreeE vs f ++ concatMap (getFreeE vs) es
-- task application is the same as a normal application here
-- except checking the type for free variables (as CmoduleVerilogT does)
getFreeE vs e@(CTaskApplyT f t es) = getFreeT vs t ++ getFreeE vs f ++ concatMap (getFreeE vs) es
getFreeE vs e@(CLit _) = []
--getFreeE vs (CBinOp _ _ _) =
--getFreeE vs (CHasType _ _) =
--getFreeE vs (Cif _ _ _ _) =
--getFreeE vs (Csub _ _) =
getFreeE vs (Crules _ rs) = concatMap (getFreeR vs) rs
getFreeE vs (CTApply e ts) = getFreeE vs e ++ concatMap (getFreeT vs) ts
--getFreeE vs (CmoduleVerilog e _ _ _ ses _ _ _) =
getFreeE vs (CmoduleVerilogT t e es _ _ ses _ _ _) =
   getFreeT vs t ++ getFreeE vs e ++ concatMap (getFreeE vs . snd) ses
--getFreeE vs (CForeignFuncC _ cqt) =
getFreeE vs (CForeignFuncCT _ t) = getFreeT vs t
getFreeE vs e@(CLitT t _) = getFreeT vs t
getFreeE vs e@(CAnyT _ _ t) = getFreeT vs t
getFreeE vs e@(Cattributes _) = []
getFreeE vs e = internalError ("TypeCheck.getFreeE: " ++ ppReadable e ++ "\nshowing " ++ show e )

getFreeD :: [TyVar] -> CDefl -> [TyVar]
getFreeD vs (CLValueSign (CDefT i vs' qt cs) qs) =
        let vs'' = vs' ++ vs
        in  getFreeQT vs'' qt ++ concatMap (getFreeC vs'') cs ++ concatMap (getFreeQ vs) qs
getFreeD vs _ = internalError "TypeCheck.getFreeD: not CLValueSign"

getFreeT :: [TyVar] -> CType -> [TyVar]
getFreeT vs (TVar v) | v `notElem` vs = [v]
getFreeT vs (TAp t1 t2) = getFreeT vs t1 ++ getFreeT vs t2
getFreeT vs t = []

getFreeQT :: [TyVar] -> CQType -> [TyVar]
getFreeQT vs (CQType ps t) = getFreeT vs t                -- XXX ps

getFreeR :: [TyVar] -> CRule -> [TyVar]
getFreeR vs (CRule _ mi qs e) = getFreeME vs mi ++ concatMap (getFreeQ vs) qs ++ getFreeE vs e
getFreeR vs (CRuleNest _ mi qs rs) = getFreeME vs mi ++ concatMap (getFreeQ vs) qs ++ concatMap (getFreeR vs) rs

getFreeME :: [TyVar] -> Maybe CExpr -> [TyVar]
getFreeME vs Nothing = []
getFreeME vs (Just e) = getFreeE vs e
