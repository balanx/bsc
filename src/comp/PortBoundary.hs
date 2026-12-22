-- A concrete, all-native synthesis boundary. Build the outward projections
-- and inward constructors in the same walk, before evaluating the body.
-- No generated package, flat interface declaration or wrapper symbol table.
module PortBoundary (Boundary(..), Pin(..), boundary) where

import qualified Data.Set as S
import CType (cTStr)
import CSyntax
import CSyntaxUtil
import Error (EMsg, ErrMsg(..), internalError)
import Flags (Flags)
import FStringCompat (mkFString)
import GenWrapUtils (mkTypeProxyExpr)
import Id
import NativePorts
import PortLayout (Layout(..), layout, LayoutStep(..), foldLayout, stepsPath, encodePortPath, checkPinNames)
import PortTypes (Shape(..), portShape, interfaceFields, isAuto)
import Position
import Pragma
import PreIds
import SymTab (SymTab)
import TCMisc (expandSynN)
import Type (fn, tAction_, tPrimUnit, tBitN)
import TypeAnalysis (getBitWidth)

data Boundary = Boundary {
    pins :: [Pin],
    properties :: [PProp],
    expose :: CExpr,           -- original interface -> Module ()
    bindInstance :: CExpr      -- packed fields -> Module original interface
    }

data Pin = Pin {
    pinName :: Id,
    pinPath :: String,
    pinKind :: PortKind,
    pinData :: CType,
    pinMethod :: CType,
    project :: CExpr,          -- original interface -> packed field
    pinPresent :: CExpr        -- original interface -> Bit 1
    }

-- Decide on the complete concrete type of a native root interface,
-- including interface parameters and Flipped, exactly once.
-- An instance of a module whose conditional ports do not exist for its
-- actuals binds those paths to absent ports, named after the module.
boundary :: Flags -> SymTab -> (String, S.Set String) -> Position -> CType -> Either EMsg Boundary
boundary flags st (owner,absent) pos raw = do
    let ty = expandSynN flags st raw
        resolve = either (Left . (,) pos . ENativePortType) Right
    shape <- resolve (portShape st ty)
    case interfaceFields st ty of
      Just (owner,ps,fs) | isAuto ps && (shape == Composite || null fs) -> do
        let field (f,t,_) = do
                node <- resolve (layout flags st t)
                return (f,node)
        tree <- Bundle owner owner [] <$> mapM field fs
        ((fields,exports,bindings),value) <- foldLayout pos setInternal leaf (CVar top) tree
        checkPinNames pos [(pinName p,pinPath p) | p <- fields]
        let pragma pin = PPalwaysReady [[pinName pin]] :
                         [PPalwaysEnabled [[pinName pin]] | pinKind pin == PortIn]
            fromPin pin = CLam (Right (argument (pinName pin)))
            done result = CSExpr Nothing (cVApply (idReturn pos) [result])
            out = CLam (Right top) (Cdo False (exports ++ [done (mkTuple pos [])]))
            into = foldr fromPin (Cdo False (bindings ++ [done value])) fields
        return (Boundary fields (concatMap pragma fields) out into)
      _ -> internalError ("PortBoundary: a native root interface has only ports: " ++ show ty)
  where
    top = setInternal (mk_dangling_id "__$top" pos)
    argument i = setInternal (mk_dangling_id ("__$raw_" ++ getIdBaseString i) (getPosition i))
    reference path = setInternal (mk_dangling_id ("__$ref_" ++ encodePortPath path) pos)
    -- The pin of a field takes its path without the leading '.', and its
    -- Verilog name from the field names and indices.
    leaf steps ref node = let path = drop 1 (stepsPath steps)
                          in walk path (map key steps) ref node
    key (FieldStep f) = unQualId f
    key (IndexStep j) = mk_dangling_id (show j) pos
    -- Empty arrays have no pin. They still need a distinct instance owner
    -- so that a later whole-group connection can check its direction.
    walk path _ _ (Array 0 _) =
        let i = reference path
            bind = portCall pos "bindGroup" [posLiteral pos,stringLiteralAt pos path,cToVector False []]
        in return (([],[],[CSBind (CPVar i) Nothing [] bind]),CVar i)
    walk path keys ref (Basic kind t fieldTy) = do
        let p = getPosition (last keys)
            name = setIdPosition p (flattenUSId keys)
            input = kind == PortIn
            proxy = mkTypeProxyExpr (TAp (cTCon idStrArg) (cTStr (mkFString path) p))
            label = stringLiteralAt p (getIdBaseString name)
            -- The native WrapField instances produce ICMethod, including
            -- the empty tuple convention for a zero-width argument.
            toField = cVApply idToWrapField [proxy,label,mkList p [],label,noRead ref]
            fromField = cVApply idFromWrapField [proxy,CVar (argument name)]
            showPort = portCall p (if input then "exposeInput" else "exposeOutput") [noRead ref]
            bind = portCall p (if input then "bindInput" else "bindOutput")
                        [posLiteral p,stringLiteralAt p path,fromField]
            i = reference path
            missing = S.member path absent
            marker = portCall p (if input then "absentInput" else "absentOutput")
                        [posLiteral p,stringLiteralAt p (owner ++ "." ++ path)]
            stmt = CSBindT (CPVar i) Nothing [] (CQType [] fieldTy)
                       (if missing then cVApply (idReturn p) [marker] else bind)
            sink = portCall p (if input then "inputSink" else "outputSink") [noRead ref]
            present = CLam (Right top) (portCall p "portPresentBit" [sink])
        n <- maybe (internalError ("PortBoundary: cannot resolve the Bits width of port " ++ path))
                   Right (getBitWidth flags st t)
        let bits = if n == 0 then tPrimUnit else tBitN n p
            method = if input then bits `fn` tAction_ else bits
            pin = Pin name path kind t method (CLam (Right top) toField) present
        return (([pin | not missing],[CSExpr Nothing showPort],[stmt]),CVar i)
    walk _ _ _ _ = internalError "PortBoundary: a group is not a leaf"
