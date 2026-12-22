-- A composite port 'interface T f' needs the imported declaration of T.
-- Once the imported signatures are known, add the declarations of the
-- dual types, check that each such port has a composite interface type,
-- and add the dictionaries that the data leaves of a generic composite
-- port need. The bodies were lowered by the parser and are not changed.
module PortResolve (resolvePortTypes) where

import Control.Monad (unless)
import Data.List (nub)
import qualified Data.Map.Lazy as M
import qualified Data.Set as S
import CSyntax
import CFreeVars (getFQTyVars)
import Error (ErrorHandle, ErrMsg(..), bsError)
import Flags (Flags)
import Id
import MakeSymTab (mkSymTab, convCType)
import NativePorts
import PortTypes
import PortDecls (addCompositeTypes)
import Parser.BSV.CVParserCommon (PortHeader(..), defaultModuleMonadInfo)
import Parser.BSV.CVParserImperative (substMonadType)
import PFPrint (pfpString)
import Pred (expandSyn)
import PreIds
import SymTab
import TCMisc (expandSynN)

resolvePortTypes :: ErrorHandle -> Flags -> CPackage -> [PortHeader] -> IO CPackage
resolvePortTypes errh flags original headers = do
    pkg@(CPackage name exps imps sigs fs ds incs) <- addCompositeTypes errh original
    if null headers then return pkg else do
      st <- mkSymTab errh pkg
      let norm = portReceiver st . expandSynN flags st
          declType t = either (const Nothing) (Just . norm)
            (convCType st (fst (substMonadType defaultModuleMonadInfo t)))
          -- A type variable is checked once it is known (Deferred).
          check (i,t) = case portShape st <$> declType t of
            Just (Left msg) -> [(getPosition i, ENativePortType msg)]
            Just (Right shape) | shape `elem` [Legacy,MixedRoot] -> [(getPosition i, ENativePortType
              ("Port " ++ getIdBaseString i ++ " has the legacy interface type " ++ pfpString t ++
               ". A native module port list supports only basic ports and composite interfaces."))]
            _ -> []
          errors = concat [check g | h <- headers, g <- headerGroups h]
      unless (null errors) $ bsError errh errors
      let byName = M.fromList [(headerName h,h) | h <- headers]
          update (CValueSign (CDef i qt cs))
            | Just h <- M.lookup i byName = CValueSign (CDef i (portContext st h qt) cs)
          update d = d
      return (CPackage name exps imps sigs fs (map update ds) incs)

-- As with a basic polymorphic port, a generic composite carries the
-- dictionaries needed by its data leaves and any deferred Flipped types.
portContext :: SymTab -> PortHeader -> CQType -> CQType
portContext st header (CQType ps t) = CQType (ps ++ extra) t
  where
    flipVar ty | VectorNode _ elt <- portNode st ty = flipVar (expandSyn elt)
    flipVar x@TVar{} = [(portId (getPosition x) "Flip",x)]
    flipVar _ = []
    collect seen ty = case portNode st ty of
      FlippedNode x -> flipVar (expandSyn x) ++ collect seen (expandSyn x)
      VectorNode _ x -> collect seen (expandSyn x)
      BasicNode _ x -> [(idBits,x)]
      InterfaceNode _ attrs fields | not (recursiveType ty seen), isPortInterface attrs ->
          concat [collect (ty:seen) (expandSyn ft) | (_,ft,_) <- fields]
      _ -> []
    types = map snd (headerParams header ++ headerGroups header)
    preds = nub [pr | ty <- types, Right ft <- [convCType st ty], pr <- collect [] (expandSyn ft)]
    addPred ((c,x),n) =
      let v = cTVar (mk_dangling_id ("$port_type_" ++ show n) (getPosition x))
          ys = [b | CPred (CTypeclass k) [a,b] <- ps, k `qualEq` c, a == x]
          y = case ys of b:_ -> b; _ -> v
      in [CPred (CTypeclass c) [x,y] | null ys] ++
         [CPred (CTypeclass c) [y,x] | c /= idBits,
            null [() | CPred (CTypeclass k) [b,a] <- ps, k `qualEq` c, a == x, b == y]]
    extra = concatMap addPred [p | p@((_,x),_) <- zip preds [0::Int ..],
                                   not (S.null (getFQTyVars (CQType [] x)))]
