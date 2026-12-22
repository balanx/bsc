-- Shared constructors for native interface fields and port operations.
-- Local and instance ports differ in how their sinks are resolved. They
-- use the same Prelude calls, mask arguments and source descriptions.
module NativePorts(
    nativeIfcName, checkNativeIfcNames, checkNativeAliases, nativeDirection, portTypeKind,
    PortKind(..), portId, portType, portCall, registerFields,
    isPortInterface, portField, PortSide(..), decodeSide, sideCon, sideOfCon, PortRelation(..), requiredRelation,
    drivePort, portSink, PortFunction(..), portFunction, portOp,
    PortStatement(..), statementName, statementCall, isStatement, isPortStatement
    ) where

import Data.Char (toUpper)
import CVPrint ()
import PVPrint (pvpString)
import PortPaths (PortStep(..))
import CSyntax
import CSyntaxUtil
import Error (EMsg, ErrMsg(..), internalError)
import CType (getArrows, tyConArgs)
import Pragma (IfcPragma(..), Pragma(..), PProp(..))
import FStringCompat
import Id
import Position
import PreIds

nativeIfcName :: Id -> Id
nativeIfcName name = setIdBaseString name (capitalize (getIdBaseString name) ++ "Ifc")
  where capitalize [] = []
        capitalize (c:cs) = toUpper c : cs

-- A generated interface is always fresh.  In particular, do not silently
-- hide an imported type by introducing a local declaration of the same name.
checkNativeIfcNames :: CPackage -> [EMsg]
checkNativeIfcNames (CPackage _ _ _ imports _ defs _) =
    [(getIdPosition m, ENativePortType ("Generated interface " ++ getIdBaseString i ++
       " conflicts with an existing type. Rename module " ++ getIdBaseString m ++ ".")) |
       Cstruct _ (SInterface ps) ik _ _ _ <- defs, PINativeIfc m <- ps,
       let i = iKName ik, i `elem` imported || length (filter (==i) local) > 1]
  where
    imported = [unQualId i | CImpSign _ False (CSignature _ _ _ ds) <- imports,
                             d <- ds, Right i <- [getName d]]
    local = [i | d <- defs, Right i <- [getName d]]

-- An alias names one configuration of a native module. Report what the
-- declarations already decide, before any less direct type error.
checkNativeAliases :: CPackage -> [EMsg]
checkNativeAliases (CPackage pkg _ _ imports _ defs _) = concatMap check aliases
  where
    aliases = [(a,t) | CPragma (Pproperties a ps) <- defs, PPNativeAlias t <- ps]
    -- Each native module with its number of type parameters and the types
    -- of its value parameters.
    local = [(m, length vs, values [ty | CValueSign (CDef i (CQType _ ty) _) <- defs, i == m])
            | Cstruct _ (SInterface ps) _ vs _ _ <- defs, PINativeIfc m <- ps]
    imported visible =
        [(owner, length vs, values [ty | CIValueSign i (CQType _ ty) <- ds, i == owner])
        | CImpSign _ qualified (CSignature _ _ _ ds) <- imports, visible qualified,
          Cstruct _ (SInterface ps) ik vs _ _ <- ds, PINativeIfc m <- ps,
          let owner = setIdQual m (getIdQual (iKName ik))]
    values (ty:_) = fst (getArrows ty)
    values [] = []
    candidates t
      | isUnqualId t || getIdQual t == getIdBase pkg =
          case [n | n@(m,_,_) <- local, getIdBase m == getIdBase t] of
            [] | isUnqualId t -> [n | n@(m,_,_) <- imported not, getIdBase m == getIdBase t]
            ns -> ns
      | otherwise = [n | n@(m,_,_) <- imported (const True), m == t]
    given a = case [ifc | CValueSign (CDef i (CQType _ (TAp _ ifc)) _) <- defs, i == a] of
        ifc:_ -> length (tyConArgs ifc)
        [] -> 0
    wire t = maybe False (\c -> qualEq c idClock || qualEq c idReset) (leftCon t)
    check (a,t) =
      let err msg = (getPosition a, ENativeAliasDecl (getIdBaseString a ++ ": " ++ msg))
          target = getIdString t
      in case candidates t of
        [(_,n,ts)]
          | n /= given a -> [err (target ++ " has " ++ show n ++ " type parameter(s). " ++
                                  "Write all of them in #(...).")]
          | n == 0 && all wire ts ->
              [err (target ++ " has no parameters other than Clock and Reset. Select it with -g instead.")]
          | any wire ts ->
              [err (target ++ " also has Clock or Reset parameters, which an alias cannot supply. " ++
                    "Write a wrapper module instead.")]
          | otherwise -> []
        [] -> [err (target ++ " is not a module with a port list.")]
        _ -> []

portId :: Position -> String -> Id
portId pos name = setInternal (prelude_id pos (mkFString (name ++ "__")))

data PortKind = PortIn | PortOut | PortReg | PortGroup deriving (Eq,Show)

-- An interface parameter or a mutable aggregate need not have a single
-- orientation. In that case consult the actual reference at each leaf.
-- Prelude's PortSide__ has the same constructors in the same order.
data PortSide = UnknownSide | LocalSide | InstanceSide deriving (Eq,Enum,Bounded)

sideName :: PortSide -> String
sideName UnknownSide = "PortUnknownSide__"
sideName LocalSide = "PortLocalSide__"
sideName InstanceSide = "PortInstanceSide__"

sideId :: Position -> PortSide -> Id
sideId pos s = setInternal (prelude_id pos (mkFString (sideName s)))

-- The side as a value of PortSide__
sideCon :: Position -> PortSide -> CExpr
sideCon pos s = CCon (sideId pos s) []

-- The side of a PortSide__ constructor written by the front end
sideOfCon :: CExpr -> Maybe PortSide
sideOfCon (CCon c []) = case [s | s <- [minBound..maxBound], qualEq c (sideId noPosition s)] of
    [s] -> Just s
    _ -> Nothing
sideOfCon _ = Nothing

-- The side from the constructor number of an elaborated PortSide__
decodeSide :: Integer -> PortSide
decodeSide n | n >= 0 && n <= fromIntegral (fromEnum (maxBound :: PortSide)) = toEnum (fromInteger n)
             | otherwise = UnknownSide

-- Inference and checking must agree even for groups with no leaves.
data PortRelation = SameInterface | FlippedInterface deriving (Eq)

requiredRelation :: PortSide -> PortSide -> Maybe PortRelation
requiredRelation UnknownSide _ = Nothing
requiredRelation _ UnknownSide = Nothing
requiredRelation a b = Just (if a == b then FlippedInterface else SameInterface)

isPortInterface :: [IfcPragma] -> Bool
isPortInterface = any marker
  where marker (PINativeIfc _) = True
        marker (PIComposite _) = True
        marker _ = False

portField :: PortKind -> CType -> Id -> CField
portField k t i = CField i (Just pragmas) (CQType [] typ) [] Nothing
  where
    pos = getIdPosition i
    (typ,pragmas) = case k of
      PortIn -> (portType pos "InputPort" t,
                 [PIAlwaysRdy, PIAlwaysEnabled, PIPrefixStr "", PIArgNames [i]])
      PortGroup -> (t,[])
      _ -> (portType pos "OutputPort" t, [PIAlwaysRdy, PIArgNames []])

-- The type constructors of port values in Prelude, with the direction of
-- the port. PortSink__ holds the number of a port and has no direction.
-- Both the type checker (CType) and the elaborator (IType) use this list.
portTypes :: [(Id, Maybe PortKind)]
portTypes = [(portId noPosition "InputPort", Just PortIn),
             (portId noPosition "OutputPort", Just PortOut),
             (portId noPosition "PortSink", Nothing)]

-- Just the direction, if any, when the constructor is a port type.
portTypeKind :: Id -> Maybe (Maybe PortKind)
portTypeKind i = lookup i portTypes

nativeDirection :: CType -> Maybe PortKind
nativeDirection t = leftCon t >>= portTypeKind >>= id

portType :: Position -> String -> CType -> CType
portType pos name = TAp (cTCon (portId pos name))

portCall :: Position -> String -> [CExpr] -> CExpr
portCall pos name = cVApply (portId pos name)

-- An operation on one port. Prelude has one function of each operation
-- for each kind of port: the names below are the only place where the
-- compiler chooses between them.
data PortFunction = BindFn | ExposeFn | AbsentFn | SinkFn | EndpointFn | LocalFn | ReadFn | PortFn
  deriving (Eq,Show)

-- For an input, an output (also an output register) and a composite port.
functions :: PortFunction -> (String,String,Maybe String)
functions BindFn = ("bindInput","bindOutput",Just "bindGroup")
functions ExposeFn = ("exposeInput","exposeOutput",Just "exposeGroup")
functions AbsentFn = ("absentInput","absentOutput",Just "absentGroup")
functions SinkFn = ("inputSink","outputSink",Nothing)
functions EndpointFn = ("inputEndpoint","outputEndpoint",Nothing)
functions LocalFn = ("localInput","localOutput",Nothing)
functions ReadFn = ("readInput","readOutput",Nothing)
functions PortFn = ("inputPort","outputPort",Nothing)

portFunction :: PortFunction -> PortKind -> String
portFunction f k = case (k,functions f) of
    (PortIn,(i,_,_)) -> i
    (PortGroup,(_,_,Just g)) -> g
    (PortGroup,_) -> internalError ("NativePorts.portFunction: no " ++ show f ++ " of a composite port")
    (_,(_,o,_)) -> o

portOp :: Position -> PortFunction -> PortKind -> [CExpr] -> CExpr
portOp p f k = portCall p (portFunction f k)

-- The port statements of a module body: 'assign', '<>' and the guard of a
-- drive under a static condition. The parser writes each as a call of a
-- Prelude name, and the later phases recognize the call by that name.
-- assign__ has no definition: TCheck rewrites every call of it, into a
-- drive of a port or a call of connectGroups__.
data PortStatement = AssignStmt | ConnectStmt | GuardStmt
  deriving (Eq,Show,Enum,Bounded)

statementName :: PortStatement -> String
statementName AssignStmt = "assign"
statementName ConnectStmt = "connectGroups"
statementName GuardStmt = "portGuard"

statementCall :: Position -> PortStatement -> [CExpr] -> CExpr
statementCall p s = portCall p (statementName s)

isStatement :: PortStatement -> Id -> Bool
isStatement s f = f == portId (getPosition f) (statementName s)

isPortStatement :: Id -> Bool
isPortStatement f = any (`isStatement` f) [minBound ..]

-- Inline and separately synthesized implementations both allocate an
-- identity for each basic field.  It survives aliasing of the interface.
registerFields :: [(Id,PortKind)] -> [CDefl] -> ([CStmt],[CDefl])
registerFields kinds = foldr insert ([],[])
  where
    insert (CLValue f [CClause [] [] value] []) (ss,ds)
      | Just k <- lookup (unQualId f) kinds =
          let pos = getPosition f
              name = getIdBaseString f
              i = setInternal (mk_dangling_id ("__$ref_" ++ name) pos)
              expr = portOp pos BindFn k [posLiteral pos,stringLiteralAt pos name,value]
              s = CSBind (CPVar i) Nothing [] expr
              d = CLValue f [CClause [] [] (CVar i)] []
          in (s:ss,d:ds)
    insert d (ss,ds) = (ss,d:ds)

data Access = Reading | Driving

-- The drivable endpoint of a port field selected from an interface.
portSink :: Position -> PortKind -> CExpr -> CExpr
portSink p k e = portOp p SinkFn k [cVApply (setIdPosition (getPosition e) idAsIfc) [e]]

drivePort :: Position -> CExpr -> [PortStep] -> CExpr -> CExpr -> CExpr
drivePort p sink ss lhs rhs =
    portCall p "portDrive" [posLiteral p, desc, sink, portExtent p Driving ss, portUpdate p rhs ss]
  where
    desc = stringLiteralAt p (pvpString lhs ++ " = " ++ pvpString rhs)

-- A path has two masks: all bits covered by this statement at elaboration,
-- and the subset receiving data on this cycle. Work in packed bits from
-- the leaf up. In particular a full assignment never decodes a marker as
-- a value of the payload type (that would lose inactive union payloads).
portExtent :: Position -> Access -> [PortStep] -> CExpr
portExtent p access ss = CLam (Right active) (walk ss)
  where
    local s = setInternal (mk_dangling_id s p)
    active = local "$port_active"
    value = local "$port_value"
    base = local "$port_base"
    new = local "$port_field"
    mode = case access of
      Reading -> CCon idFalse []
      Driving -> CCon idTrue []
    walk steps = CLam (Right value) (go (CVar value) steps)
    go x [] = portCall p "portFullMask" [x]
    go x (Field f:rest) =
      let getter = CLam (Right base) (CSelect (CVar base) f)
          setter = CLam (Right base) (CLam (Right new) (CStructUpd (CVar base) [(f,CVar new)]))
      in portCall p "portFieldMask" [posLiteral p,x,getter,setter,walk rest]
    go x (Index pos i:rest) =
      portCall pos "portIndexMask" [posLiteral pos,mode,CVar active,x,i,walk rest]
    go x (Slice hi lo:rest) =
      let part = portCall p "portBitMask" [posLiteral p,mode,x,hi,lo]
      in case rest of
           [] -> part
           _  -> CSubUpdate p (numLiteralAt p (0::Integer)) (hi,lo) (go (CSub2 x hi lo) rest)

portUpdate :: Position -> CExpr -> [PortStep] -> CExpr
portUpdate p rhs steps = CLam (Right v) (go (CVar v) steps)
  where
    v = setInternal (mk_dangling_id "$port_data" p)
    go _ [] = rhs
    go x (Field f:ss) = CStructUpd x [(f, go (CSelect x f) ss)]
    go x (Index pos i:ss) =
      cVApply (idPrimUpdateFn pos) [posLiteral pos, x, i, go (CSub pos x i) ss]
    go x (Slice hi lo:ss) = CSubUpdate p x (hi,lo) (go (CSub2 x hi lo) ss)
