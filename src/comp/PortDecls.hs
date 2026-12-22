-- Package transformation is kept out of the symbol-table queries.
-- The latter are also used by type inference, elaboration and wrappers.
module PortDecls (addCompositeTypes) where

import Data.Maybe (isNothing)
import CSyntax
import Error (ErrorHandle, ErrMsg(..), bsError)
import Id
import MakeSymTab (convCType, mkSymTab)
import NativePorts
import PortTypes (Shape(..), flipId, portShape)
import Pragma
import SymTab (findType)

-- Generate a pair of opposite nominal types and both directions of the
-- coherent Flip__ relation. No user methods or per-instance types are
-- needed. The relation and both field lists travel in the .bo signature.
addCompositeTypes :: ErrorHandle -> CPackage -> IO CPackage
addCompositeTypes errh pkg@(CPackage name exports imps sigs fs ds incs)
  | not (any candidate ds) = return pkg
  | otherwise = do
      st <- mkSymTab errh pkg
      parts <- mapM (transform st) ds
      let pairs = concatMap snd parts
          extend (Left xs) = Left (xs ++ [CExpConAll opp | (i,opp) <- pairs, CExpConAll i `elem` xs] ++
                                         [CExpCon opp | (i,opp) <- pairs, CExpCon i `elem` xs])
          extend x = x
      return (CPackage name (extend exports) imps sigs fs (concatMap fst parts) incs)
  where
    -- A declaration with only methods can still return a composite.
    -- Avoid an extra symbol table pass in packages without any ports.
    checkMethods = any hasPorts ds ||
        or [any hasPorts defs | CImpSign _ _ (CSignature _ _ _ defs) <- sigs]
    hasPorts (Cstruct _ (SInterface ps) _ _ fields _) = isPortInterface ps || any basic fields
    hasPorts _ = False
    basic (CField _ _ (CQType _ t) _ _) = nativeDirection t /= Nothing
    candidate (Cstruct _ (SInterface _) _ _ fields _) =
        any subinterface fields || (checkMethods && not (null fields))
    candidate _ = False
    subinterface (CField _ (Just attrs) _ _ _) = not (or [True | PIArgNames _ <- attrs])
    subinterface _ = False
    transform _ d | not (candidate d) = return ([d],[])
    transform st d@(Cstruct vis (SInterface ps) ik vs fields ds') = do
        let i = iKName ik
            applied x = cTApplys (cTCon x) (map cTVar vs)
            skip = return ([d],[])
        case convCType st (applied i) of
          Left _ -> skip
          Right ty -> case portShape st ty of
            Left msg -> bsError errh [(getPosition i,ENativePortType msg)]
            Right Legacy -> skip
            Right MixedRoot -> skip
            _ -> do
              let opp = head [setInternal candidateId | suffix <- "" : map show [1::Int ..],
                           let candidateId = setIdBaseString i (getIdBaseString i ++ "$Flipped" ++ suffix),
                           isNothing (findType st candidateId)]
                  rename (IdK _) = IdK opp
                  rename (IdKind _ k) = IdKind opp k
                  rename (IdPKind _ k) = IdPKind opp k
                  kind x = PIComposite (qualId name x)
                  base = Cstruct vis (SInterface (kind opp:ps)) ik vs fields ds'
                  dual = Cstruct vis (SInterface [kind i]) (rename ik) vs (map flipped fields) []
                  pair a b = Cinstance (CQType [] (cTApplys (cTCon (portId (getPosition i) "Flip"))
                                                [applied a,applied b])) []
              return ([base,dual,pair i opp,pair opp i],[(i,opp)])
    transform _ d = return ([d],[])
    flipped f@(CField i _ (CQType _ t) _ _) =
      case (nativeDirection t, t) of
        (Just PortIn,TAp _ x) -> portField PortOut x i
        (Just PortOut,TAp _ x) -> portField PortIn x i
        _ -> f {cf_type = CQType [] (TAp (cTCon (setIdPosition (getPosition i) flipId)) t)}
