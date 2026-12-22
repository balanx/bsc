> module Parser.BSV.CVParserPorts (
>     nativeIfcName, nativeField, exportNativeIfcs, traverseStmt, nested,
>     nativeModuleBody, checkPortShadow, portError, nativeBodyError, registerDecl,
>     equalsDriveError, lowerLegacyBody, liftModuleParams
>     ) where

> import Control.Monad (unless, when)
> import Data.List (partition, nub)
> import Data.Functor.Const (Const(..))
> import Data.Functor.Identity (runIdentity)
> import Data.Maybe (maybeToList)
> import qualified Data.Map as M
> import qualified Data.Set as S
> import Parsec (failWithErr)
> import CFreeVars (getPV)
> import CSyntax
> import CSyntaxUtil
> import Error (ErrMsg(..))
> import FStringCompat (mkFString)
> import Id
> import NativePorts
> import PortPaths
> import Parser.BSV.CVParserCommon
> import Position
> import Pragma
> import PreIds
> import PVPrint (pvpString)

> portError :: Id -> String -> SV_Parser a
> portError i msg = failWithErr (getPosition i, ENativePortDecl (getIdString i ++ ": " ++ msg))

> -- A port written in a way other than 'assign' (P0226).
> driveError :: Id -> String -> SV_Parser a
> driveError i msg = failWithErr (getPosition i, ENativePortDrive (getIdString i ++ ": " ++ msg))

> nativeBodyError :: Position -> SV_Parser a
> nativeBodyError p = failWithErr (p, ENativePortDecl
>     "A module with ports cannot define methods or return an interface. Use 'assign' to drive an output.")

> nativeField :: PortDecl -> CField
> nativeField (PortDecl k t i _) = portField k t i

> exportNativeIfcs :: [ImperativeStatement] -> [CExport] -> [CExport]
> exportNativeIfcs ss explicit = ordinary ++ map CExpConAll auto
>   where
>     -- Exporting an alias also exports the interface of its target.
>     modules = [m | CExpVar m <- explicit] ++
>               [t | ISModule _ a (Just (Pproperties _ ps)) _ _ <- ss,
>                    CExpVar a `elem` explicit, PPNativeAlias t <- ps]
>     auto = nub [iKName k | ISInterface _ k [PINativeIfc m] _ _ <- ss, any (qualEq m) modules]
>     ordinary = filter keep explicit
>     keep (CExpCon i) = i `notElem` auto
>     keep (CExpConAll i) = i `notElem` auto
>     keep _ = True

> -- The internal binder is deliberately not a legal source identifier.  The
> -- Verilog instance name is independent and must avoid all user bindings.
> privateId :: Id -> Id
> privateId i = setInternal (setIdBaseString i ("$port_" ++ getIdBaseString i))

> binding :: Maybe Id -> Id -> CType -> CExpr -> [ImperativeStatement]
> binding inst i t rhs =
>     [ISDecl p (Right i) (Just t) [], ISBind p attrs (Right i) rhs]
>   where p = getIdPosition i
>         attrs = [(p,PPinst_name n) | n <- maybeToList inst]

> value :: Id -> CType -> CExpr -> [ImperativeStatement]
> value i t rhs = [ISDecl p (Right i) (Just t) [], ISEqual p (Right i) rhs]
>   where p = getIdPosition i

> registerDecl :: Maybe Id -> PortDecl -> [ImperativeStatement]
> registerDecl inst (PortDecl _ t i init) = binding inst i (TAp (cTCon idReg) t) rhs
>   where
>     p = getIdPosition i
>     rhs = case init of
>       Nothing -> CVar (idMkRegU p)
>       Just x -> cVApply (prelude_id p (mkFString "mkReg")) [x]

> type Ports = M.Map Id PortKind

> nativeModuleBody :: Position -> Id -> [PortDecl] -> M.Map Id CExpr -> [(Id,Id,CType)] ->
>                     [ImperativeStatement] -> SV_Parser [ImperativeStatement]
> nativeModuleBody pos ifc decls conds aliases body = do
>     let names = [i | PortDecl _ _ i _ <- decls]
>         kinds = M.fromList [(i,k) | PortDecl k _ i _ <- decls]
>         -- An alias is a port of the same kind for the lowering below.
>         ports = M.union kinds (M.fromList [(a,kinds M.! i) | (a,i,_) <- aliases])
>         (subdefs,stmts) = partition isISMethod body
>         subs = [(getLName d,d) | ISMethod _ d <- subdefs]
>         user = concatMap declaredNames stmts
>         used = S.fromList (names ++ user)
>         fresh i suffix = head [n | s <- "" : map (('_':) . show) [1::Int ..],
>                                     let n = setIdBaseString i (getIdBaseString i ++ suffix ++ s),
>                                     S.notMember n used]
>         -- The wire or register of a port: reads are named by the port.
>         storageOf i n = setIdPortStorage n (getIdBase i)
>     checkDistinct "Duplicate port declaration." names
>     -- Every 'interface' port is composite and implemented automatically.
>     mapM_ (\(i,_) -> if M.lookup i ports == Just PortGroup
>              then failWithErr (getPosition i, ENativePortType ("Composite port " ++ getIdBaseString i ++
>                     " is implemented automatically. Use 'assign' or '<>'."))
>              else portError i "A native module cannot define a subinterface with 'interface'.") subs
>     let marker i f = let p = getIdPosition i
>                      in portCall p f [posLiteral p,stringLiteralAt p (getIdBaseString i)]
>         -- A conditional port is created only when its condition holds.
>         -- Otherwise its names are bound to an absent port (syntax.md 4.5.2). A branch
>         -- returns its values through a module bind, which evaluates them,
>         -- so the erroring values are selected outside the branch.
>         condVar i = setInternal (mk_dangling_id ("$cond_" ++ getIdBaseString i) (getIdPosition i))
>         condition (PortDecl _ _ i _) = case M.lookup i conds of
>           Nothing -> []
>           Just c -> let p = getIdPosition i
>                     in binding Nothing (condVar i) (cTCon idBool)
>                          (portCall p "portCondition" [posLiteral p,stringLiteralAt p (pvpString c),c])
>         -- Declare outside the branches. A bind in a branch updates the
>         -- declared variable instead of declaring a new one.
>         conditional i present absent = case M.lookup i conds of
>           Nothing -> present
>           Just _ -> let (ds,ss) = partition isDecl present
>                     in ds ++ [ISIf (getIdPosition i) [CQFilter (CVar (condVar i))]
>                                    (map update ss) (Just (map update absent))]
>         isDecl ISDecl{} = True
>         isDecl _ = False
>         update (ISBind p attrs (Right v) e) = ISUpdateBind p attrs (CVar v) e
>         update s = s
>         guarded i x absent = case M.lookup i conds of
>           Nothing -> x
>           Just _ -> Cif (getIdPosition i) (CVar (condVar i)) x absent
>         setup (PortDecl k t i init) =
>           let p = getIdPosition i
>               v = privateId i
>               bits = TAp (cTCon idBit) (TAp (cTCon (prelude_id p (mkFString "SizeOf"))) t)
>               wire = CVar (prelude_bsv_id p (mkFString "mkBypassWire"))
>               bypass = cVApply (idChangeSpecialWires p)
>                          [mkMaybe Nothing, mkMaybe (Just (CVar idNoReset)), mkMaybe Nothing, wire]
>               absentValue = marker i "absentValue"
>           in case k of
>             PortIn -> conditional i
>                         (binding (Just (storageOf i (fresh i "_w"))) v (TAp (cTCon idReg) bits) bypass)
>                         [ISEqual p (Right v) (anyExprAt p)] ++
>                       value i t (guarded i (cVApply (idUnpackAt p) [CSelect (CVar v) (id_read p)]) absentValue)
>             PortOut -> conditional i
>                          (binding Nothing v (portType p "PortSink" t)
>                            (portCall p "newPortSink" [posLiteral p, stringLiteralAt p (getIdBaseString i)]))
>                          [ISEqual p (Right v) (CVar (portId p "absentSink"))] ++
>                        value (setInternal i) t (portCall p "sinkValue" [posLiteral p, CVar v])
>             PortReg ->
>               let packed x = cVApply idPack [CHasType x (CQType [] t)]
>                   storage = PortDecl PortReg bits v (packed <$> init)
>               in conditional i (registerDecl (Just (storageOf i (fresh i "_reg"))) storage)
>                    [ISEqual p (Right v) (anyExprAt p)] ++
>                  value i (TAp (cTCon idReg) t) (guarded i (portCall p "outputStorageView" [CVar v]) absentValue)
>             PortGroup -> conditional i
>                            (binding Nothing i t (portCall p "newGroup"
>                              [posLiteral p,stringLiteralAt p (getIdBaseString i)]))
>                            [ISBind p [] (Right i) (marker i (portFunction AbsentFn PortGroup))]
>         field (PortDecl k _ i _) =
>           let p = getIdPosition i
>               def x = return (CLValue i [CClause [] []
>                         (guarded i (portOp p PortFn k [x]) (marker i (portFunction AbsentFn k)))] [])
>           in case k of
>             PortIn -> def (CSelect (CVar (privateId i)) (id_write p))
>             PortGroup -> return (CLValue i [CClause [] [] (CVar (resultId i))] [])
>             PortOut -> return (CLValue i [CClause [] [] (CVar (resultId i))] [])
>             PortReg -> def (CSelect (CVar (privateId i)) (id_read p))
>         resultId i = setInternal (mk_dangling_id ("$result_" ++ getIdBaseString i) (getPosition i))
>         finish = concat [conditional i
>                           (binding Nothing (resultId i) (portType p "OutputPort" t)
>                             (portCall p "portFinish" [CVar (privateId i)]))
>                           [ISEqual p (Right (resultId i)) (marker i (portFunction AbsentFn PortOut))] |
>                           PortDecl PortOut t i _ <- decls, let p = getIdPosition i] ++
>                  concat [binding Nothing (resultId i) t
>                           (portCall p "finishGroup" [posLiteral p,stringLiteralAt p (getIdBaseString i),CVar i]) |
>                           PortDecl PortGroup t i _ <- decls, let p = getIdPosition i]
>     -- Each alias views the handles of its port at the type of one
>     -- declaration. It is used only where that declaration exists.
>     let alias (a,i,t) =
>           let p = getIdPosition a
>               cast x = portCall p "portCast" [x]
>               view v ty = value v ty (cast (CVar (if v == a then i else privateId i)))
>           in case kinds M.! i of
>                PortIn -> view a t
>                PortOut -> view (privateId a) (portType p "PortSink" t) ++
>                           value (setInternal a) t (portCall p "sinkValue" [posLiteral p, CVar (privateId a)])
>                -- Cast the values, not the interface.
>                PortReg ->
>                  let x = setInternal (mk_dangling_id "$value" p)
>                      reg = CVar i
>                      methods = [CLValue (id_read p) [CClause [] [] (cast (CSelect reg (id_read p)))] [],
>                                 CLValue (id_write p) [CClause [CPVar x] []
>                                   (CApply (CSelect reg (id_write p)) [cast (CVar x)])] []]
>                  in value a (TAp (cTCon idReg) t) (Cinterface p (Just idReg) methods)
>                PortGroup -> view a t
>     fields <- mapM field decls
>     stmts' <- lowerBlock True ports (bodySides ports body) body
>     let result = Cinterface pos (Just ifc) fields
>     return (concatMap condition decls ++ concatMap setup decls ++ concatMap alias aliases ++
>             stmts' ++ finish ++ [ISReturn pos (Just result)])

> checkDistinct :: String -> [Id] -> SV_Parser ()
> checkDistinct msg = go S.empty
>   where
>     go _ [] = return ()
>     go seen (i:is) | S.member i seen = portError i msg
>                    | otherwise = go (S.insert i seen) is

> checkPortShadow :: S.Set Id -> [ImperativeStatement] -> SV_Parser ()
> checkPortShadow ports ss = unless (S.null ports) $
>     mapM_ (\i -> when (S.member i ports) $
>              portError i "A local declaration cannot shadow a port. Omit 'let' to drive an output.")
>           (concatMap declaredNames ss)
>
> declaredNames :: ImperativeStatement -> [Id]
> declaredNames (ISDecl _ ids _ _) = getIdOrTupleNames ids
> declaredNames (ISBind _ attrs _ _) = [i | (_,PPinst_name i) <- attrs]
> declaredNames (ISInst _ _ i n _ _ _ _ _) = [i,n]
> declaredNames (ISFunction _ _ d) = getLName d : params d
>   where
>     params (CLValueSign (CDef _ _ cs) _) = args cs
>     params (CLValue _ cs _) = args cs
>     params _ = []
>     args cs = [i | CClause ps _ _ <- cs, p <- ps, i <- S.toList (getPV p)]
> declaredNames (ISPatEq _ pat _) = S.toList (getPV pat)
> declaredNames (ISPatBind _ pat _) = S.toList (getPV pat)
> declaredNames s = concatMap declaredNames (nested s)

> -- One surface traversal for collecting sub-blocks, finding reads and
> -- sharing call types. Callers choose whether to enter a nested scope.
> -- Rules keep both their original statements and the converted action.
> traverseStmt :: Applicative f =>
>                 (CExpr -> f CExpr) ->
>                 ([ImperativeStatement] -> f [ImperativeStatement]) ->
>                 ImperativeStatement -> f ImperativeStatement
> traverseStmt visit block s = case s of
>     ISPatEq p pat e -> ISPatEq p pat <$> visit e
>     ISPatBind p pat e -> ISPatBind p pat <$> visit e
>     ISEqual p ids e -> ISEqual p ids <$> visit e
>     ISUpdate p l e -> ISUpdate p <$> visit l <*> visit e
>     ISAssign p l e -> ISAssign p <$> visit l <*> visit e
>     ISBind p ps ids e -> ISBind p ps ids <$> visit e
>     ISUpdateBind p ps l e -> ISUpdateBind p ps <$> visit l <*> visit e
>     ISUpdateReg p l e -> ISUpdateReg p <$> visit l <*> visit e
>     ISRegWrite p l e -> ISRegWrite p <$> visit l <*> visit e
>     ISNakedExpr p e -> ISNakedExpr p <$> visit e
>     ISReturn p e -> ISReturn p <$> traverse visit e
>     ISInst p ps i n t c r w e ->
>         (\v a b d -> ISInst p ps i n t a b d v) <$> visit e <*>
>           traverse visit c <*> traverse visit r <*> traverse visit w
>     ISFunction p ps d -> ISFunction p ps <$> traverseDef visit d
>     ISMethod p d -> ISMethod p <$> traverseDef visit d
>     ISBeginEnd p ss -> ISBeginEnd p <$> block ss
>     ISAction p ss -> ISAction p <$> block ss
>     ISActionValue p ss -> ISActionValue p <$> block ss
>     ISIf p qs a b -> ISIf p <$> traverse (traverseQual visit) qs <*> block a <*> traverse block b
>     ISCase p e as df -> ISCase p <$> visit e <*> traverse arm as <*> fallback df
>     ISCaseTagged p e as df -> ISCaseTagged p <$> visit e <*> traverse tagged as <*> fallback df
>     ISFor p ini e inc ss ->
>         (\a x b i -> ISFor p a x i b) <$> block ini <*> visit e <*> block ss <*> block inc
>     ISWhile p e ss -> ISWhile p <$> visit e <*> block ss
>     _ -> pure s
>   where
>     arm (p,es,ss) = (,,) p <$> traverse visit es <*> block ss
>     tagged (p,pat,es,ss) = (,,,) p pat <$> traverse visit es <*> block ss
>     fallback = traverse (traverse block)

> nested :: ImperativeStatement -> [ImperativeStatement]
> nested = getConst . traverseStmt pure Const

> -- Resolve module-local ports before ordinary imperative updates turn
> -- assignments into new lexical bindings or loop-carried values. An output
> -- of this module is read through its binding from 'sinkValue__', which
> -- the elaborator completes with the final drivers. Other 'assign' and
> -- '<>' statements are resolved by the type checker. A body without
> -- ports (native False) keeps its methods and return.
> lowerBlock :: Bool -> Ports -> Sides -> [ImperativeStatement] -> SV_Parser [ImperativeStatement]
> lowerBlock native ports sides = fmap concat . mapM lower
>   where
>     block = lowerBlock native ports sides
>     -- A drive or connection requires static conditions around it.
>     driving (ISAssign {}) = True
>     driving (ISNakedExpr p (CApply (CVar f) [_,_])) = f == portId p "connectGroups"
>     driving s = any driving (nested s)
>     guards s p es = [ISNakedExpr p (portCall p "portGuard" [posLiteral p,e]) | driving s, e <- es]
>     lower s@(ISIf p qs xs ys) = do
>         xs' <- block xs
>         ys' <- mapM block ys
>         let cond = mkIf p qs (CCon idTrue []) (CCon idFalse [])
>         return (guards s p [cond] ++ [ISIf p qs xs' ys'])
>     lower (ISBeginEnd p ss) = (:[]) . ISBeginEnd p <$> block ss
>     -- A loop of a legacy module is checked the same way when it drives
>     -- a port. Other legacy loops are kept as they are.
>     lower s@(ISFor p xs e ys ss)
>       | native || driving s = do
>         -- Keep the condition and all port operations in the loop's scope.
>         xs' <- block xs
>         body <- lower (ISWhile p e (ss ++ ys))
>         return [ISBeginEnd p (xs' ++ body)]
>       | otherwise = do
>         [xs',ys',ss'] <- mapM block [xs,ys,ss]
>         return [ISFor p xs' e ys' ss']
>     lower s@(ISWhile p e ss)
>       | native || driving s = do
>         ss' <- block ss
>         let checks = guards s p [e]
>         return (checks ++ [ISWhile p e (ss' ++ checks)])
>       | otherwise = (:[]) . ISWhile p e <$> block ss
>     lower (ISCase p e arms dflt) = do
>         arms' <- mapM (\(q,ts,ss) -> (,,) q ts <$> block ss) arms
>         dflt' <- mapM (\(q,ss) -> (,) q <$> block ss) dflt
>         return [ISCase p e arms' dflt']
>     lower (ISCaseTagged p e arms dflt) = do
>         arms' <- mapM (\(q,pat,ts,ss) -> (,,,) q pat ts <$> block ss) arms
>         dflt' <- mapM (\(q,ss) -> (,) q <$> block ss) dflt
>         return [ISCaseTagged p e arms' dflt']
>     lower s@(ISEqual p (Right i) rhs) = assign s p (CVar i) rhs
>     lower s@(ISEqual _ vars _) = tuple s vars
>     lower s@(ISBind _ _ vars@(Left _) _) = tuple s vars
>     lower s@(ISUpdate p lhs rhs) = assign s p lhs rhs
>     lower s@(ISAssign p lhs rhs) = assign s p lhs rhs
>     lower (ISNakedExpr p (CApply (CVar f) [a,b])) | f == portId p "connectGroups" = do
>         (sa,a') <- endpoint p a
>         (sb,b') <- endpoint p b
>         return (sa ++ sb ++ [ISNakedExpr p (connectCall sides p (a,a') (b,b'))])
>     lower (ISBind _ _ (Right i) _) | M.member i ports =
>         driveError i "A port cannot be bound with '<-'. Use 'assign' to drive an output."
>     lower (ISUpdateBind _ _ lhs _) | Just i <- structVar lhs, M.member i ports =
>         driveError i "A port cannot be bound with '<-'. Use 'assign' to drive an output."
>     lower s@(ISReturn p _) = if native then nativeBodyError p else return [s]
>     lower s@(ISMethod _ _) = return [s | not native]
>     lower s = return [s]
>     -- A basic port of this module is a value in the body. '<>' needs it
>     -- as an endpoint: an output by its sink, an input as a new source.
>     endpoint p e@(CVar i) | Just k <- M.lookup i ports = case k of
>       PortIn ->
>         let v = setInternal (mk_dangling_id ("$source_" ++ getIdBaseString i ++ "_" ++
>                   show (getPositionLine p) ++ "_" ++ show (getPositionColumn p)) p)
>             rhs = portCall p "inputSource" [posLiteral p, stringLiteralAt p (getIdBaseString i), e]
>         in return ([ISDecl p (Right v) Nothing [], ISBind p [] (Right v) rhs], CVar v)
>       PortOut -> return ([], portCall p "sinkOutput" [posLiteral p, CVar (privateId i)])
>       PortReg -> driveError i "Write an output register with '<=' in a rule. It cannot be connected with '<>'."
>       PortGroup -> return ([], e)
>     endpoint _ e = return ([], e)
>     tuple s vars =
>       case filter (`M.member` ports) (getIdOrTupleNames vars) of
>         [] -> return [s]
>         i:_ -> driveError i "Drive each port with a separate assignment."
>     assign s p lhs rhs =
>       case (s, splitPortPath lhs) of
>         (_, (CVar i,ss)) | Just k <- M.lookup i ports -> case (s,k) of
>           (_,PortIn) -> driveError i "An input is read-only inside its module."
>           (_,PortReg) -> driveError i "Write an output register with '<=' in a rule."
>           (ISAssign {},PortOut) -> return [ISNakedExpr p (drivePort p (CVar (privateId i)) ss lhs rhs)]
>           (ISAssign {},PortGroup) -> resolved
>           _ -> driveError i equalsDriveError
>         (ISAssign {}, _) -> resolved
>         _ -> return [s]
>       where
>         resolved = return [ISNakedExpr p (assignCall sides p lhs rhs)]

> -- Which side of a group connection an endpoint belongs to, as far as the
> -- statements show it. An instance is bound with '<-'. A port of this
> -- module is local. An alias takes the side of its root. Elaboration
> -- checks the actual endpoints in every case.
> type Sides = M.Map Id PortSide

> bodySides :: Ports -> [ImperativeStatement] -> Sides
> bodySides ports ss = foldl visit (M.map (const LocalSide) ports) (concatMap flatten ss)
>   where
>     flatten s = s : concatMap flatten (nested s)
>     visit m (ISBind _ _ (Right i) _) = M.insert i InstanceSide m
>     visit m (ISInst _ _ i _ _ _ _ _ _) = M.insert i InstanceSide m
>     visit m (ISEqual _ (Right i) e) = case M.lookup i m of
>         Nothing | sd /= UnknownSide -> M.insert i sd m
>         Just old | old /= sd -> M.insert i UnknownSide m
>         _ -> m
>       where sd = endpointSide m e
>     -- an updated element or field may refer to either side
>     visit m (ISUpdate _ lhs _) | Just i <- structVar lhs, M.member i m = M.insert i UnknownSide m
>     visit m _ = m

> endpointSide :: Sides -> CExpr -> PortSide
> endpointSide sides e = case splitPortPath e of
>     (CVar i,_) -> M.findWithDefault UnknownSide i sides
>     _ -> UnknownSide

> -- 'assign lhs = rhs' that the type checker resolves, see TCheck.
> assignCall :: Sides -> Position -> CExpr -> CExpr -> CExpr
> assignCall sides p lhs rhs = portCall p "assign"
>     [posLiteral p, path lhs, path rhs, side lhs, side rhs, lhs, rhs]
>   where
>     path e = stringLiteralAt p (pvpString e)
>     side e = sideCon p (endpointSide sides e)

> -- Each operand as written, which names and places it, and its endpoint.
> connectCall :: Sides -> Position -> (CExpr,CExpr) -> (CExpr,CExpr) -> CExpr
> connectCall sides p (a,a') (b,b') = portCall p "connectGroups"
>     [posLiteral p, path a, path b, CCon idTrue [], side a, side b, a', b']
>   where
>     path e = stringLiteralAt p (pvpString e)
>     side e = sideCon p (endpointSide sides e)

> -- A body without ports still lowers 'assign' and '<>' for its instances.
> -- The legacy converter requires one terminal group of methods. Drives are
> -- independent of statement order, so those among the methods move before.
> lowerLegacyBody :: [ImperativeStatement] -> SV_Parser [ImperativeStatement]
> lowerLegacyBody ss | not (any connects ss) = return ss
>   where
>     connects (ISAssign {}) = True
>     connects (ISNakedExpr p (CApply (CVar f) [_,_])) = f == portId p "connectGroups"
>     connects s = any connects (nested s)
> lowerLegacyBody ss = do
>     ss' <- lowerBlock False M.empty (bodySides M.empty ss) ss
>     let portOp (ISNakedExpr _ (CApply (CVar f) _)) =
>             f `elem` map (portId (getPosition f)) ["assign","connectGroups","portGuard"]
>         portOp s@ISIf{} = not (null (nested s)) && all portOp (nested s)
>         portOp _ = False
>         (trail,rest) = span (\s -> isISMethod s || portOp s) (reverse ss')
>         (ops,methods) = partition portOp (reverse trail)
>     return (reverse rest ++ ops ++ methods)

> -- A concrete Module argument is lifted into the surrounding IsModule
> -- monad. The lowercase 'module' type already denotes that monad.
> liftModuleParams :: [(Id, CType)] -> [ImperativeStatement] -> [ImperativeStatement]
> liftModuleParams params = map lift
>   where
>     lift (ISBind p attrs names arg@(CVar i))
>       | Just t <- lookup i params, Just cls <- leftCon t, cls `qualEq` idModule =
>           ISBind p attrs names (cVApply idLiftModule [arg])
>     lift s = runIdentity (traverseStmt pure (pure . map lift) s)

> -- Ports are driven only by 'assign'. '=' always updates a variable.
> equalsDriveError :: String
> equalsDriveError = "Ports are driven with 'assign', not '='."
