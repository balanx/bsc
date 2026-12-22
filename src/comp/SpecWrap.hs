-- The synthesis boundary of a module: the wrapper of a legacy module, or
-- the ports of a native module, selected without evaluating the body.
module SpecWrap (
    Synthesis(..), wrapped, direct, findDef, rootDefinition, rootWires
    ) where

import qualified Data.Map as M
import CSyntax
import Error (ErrorHandle, internalError)
import ErrorMonad (convErrorMonadToIO)
import PragmaCheck (ArgInfo(Simple), checkModuleArgPragmas, checkModulePortNames, checkMethodPragmas)
import FixupDefs (fixUp)
import Flags (Flags)
import GenWrap (WrapInfo(..), wrappedFields, DefFun)
import GenWrapUtils (modIdRename)
import qualified PortBoundary as PB
import qualified VModInfo as V
import IConv (iConvT)
import IExpandUtils (HeapData, NativeRequest(..), HDef, HExpr)
import ISyntax
import ISyntaxUtil (itGetArrows)
import Id
import Pragma
import SpecKey
import SymTab (SymTab)
import Type (fn, tModule)

type Package = IPackage HeapData

-- The back end is shared. Only the interface to be expanded and the
-- representation returned to the parent differ.
data Synthesis a = Synthesis {
    moduleId :: Id,
    originalType :: CQType,
    properties :: [PProp],
    ports :: Maybe PB.Boundary,
    finish :: DefFun a
    }

wrapped :: WrapInfo -> Synthesis CDefn
wrapped wi = Synthesis (mod_nm wi) (orig_cqt wi) (wi_prags wi) Nothing (deffun wi)

-- The module is elaborated under the name of its definition. Its final
-- name is decided during or after its elaboration, before its interface
-- is returned to the parent.
direct :: ErrorHandle -> Flags -> SymTab -> M.Map Id HExpr -> NativeRequest -> IO String -> PB.Boundary ->
          IO (Synthesis V.VModInfo, HDef)
direct errh flags st env req finalName layout = do
    let i = unQualId (specOwner (nrKey req))
        attrs = PPverilog : nrPragmas req
        pps = attrs ++ PB.properties layout
        args = [(v,ty,Simple v ty) | (v,wire) <- nrWires req, let ty = iToCT wire]
        fields = [(PB.pinName p,PB.pinMethod p,[]) | p <- PB.pins layout]
        t = foldr (fn . iToCT . snd) (TAp tModule (iToCT (nrInterface req))) (nrWires req)
        def = IDef (modIdRename pps i) (iConvT flags st t) (fixUp env (nrBody req)) []
        result _ wire sched paths props _ fields _ = do
            name <- finalName
            return (V.mkVModInfo (V.VName name) (V.wClk wire) (V.wRst wire)
                        (V.wArgs wire) (wrappedFields pps props fields) sched paths)
    convErrorMonadToIO errh $ do
        checkModuleArgPragmas (getPosition i) attrs attrs args
        _ <- checkModulePortNames flags (getPosition i) attrs args fields
        checkMethodPragmas attrs (map PB.pinName (PB.pins layout))
    return (Synthesis i (CQType [] t) pps (Just layout) result, def)

findDef :: Package -> Id -> HDef
findDef pkg i = case [d | d@(IDef j _ _ _) <- ipkg_defs pkg, unQualId i == unQualId j] of
    [d] -> d
    _ -> internalError ("Missing or ambiguous definition " ++ getIdString i)

-- Reuse type checking to supply the IsModule dictionary for the root,
-- just as a call inside a parent module would do. Extra clocks and
-- resets remain arguments of the root.
rootDefinition :: HDef -> [IType] -> (CDefn,IType,HExpr -> HExpr)
rootDefinition (IDef owner ty _ _) wires =
    let ifct = case snd (itGetArrows (noQuant ty)) of
          ITAp _ r -> r
          _ -> internalError ("Non-module native root " ++ show owner)
        i = setInternal (setIdBaseString (unQualId owner) "$root")
        clause = CClause [] [] (CVar owner)
        t = foldr (fn . iToCT) (TAp tModule (iToCT ifct)) wires
        definition = CValueSign (CDef i (CQType [] t) [clause])
        rebind (ILam j t e) = ILam j t (rebind e)
        rebind (ILAM j k e) = ILAM j k (rebind e)
        rebind (IAps f ts es) = IAps (rebind f) ts (map rebind es)
        rebind (ICon j c@(ICDef {})) | j == owner = ICon (bodyId owner) c
        rebind e = e
    in (definition, ifct, rebind)

-- The value parameters of a root that are clocks or resets. They become
-- its clock and reset ports, named as for an instance.
rootWires :: HDef -> [Id] -> [(Id,IType)]
rootWires (IDef _ ty _ _) vs =
    let (args,_) = itGetArrows (noQuant ty)
    in [(v,t) | (v,t) <- zip vs (drop (length args - length vs) args), isWireParam t]

noQuant :: IType -> IType
noQuant (ITForAll _ _ t) = noQuant t
noQuant t = t
