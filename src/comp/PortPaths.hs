-- Syntactic access paths of port operations: a root expression followed
-- by field selections, indices and slices.
module PortPaths (
    PortStep(..), splitPortPath, stripOperand, traverseQual, traverseDef
    ) where

import CSyntax
import Id
import Position

data PortStep = Field Id | Index Position CExpr | Slice CExpr CExpr
    deriving (Eq,Show)

splitPortPath :: CExpr -> (CExpr, [PortStep])
splitPortPath e = go e []
  where
    go (CSelect x i) ss = go x (Field i:ss)
    go (CSub p x i) ss = go x (Index p i:ss)
    go (CSub2 x hi lo) ss = go x (Slice hi lo:ss)
    go x ss = (x,ss)

traverseQual :: Applicative f => (CExpr -> f CExpr) -> CQual -> f CQual
traverseQual visit (CQFilter x) = CQFilter <$> visit x
traverseQual visit (CQGen qt pat x) = CQGen qt pat <$> visit x

traverseDef :: Applicative f => (CExpr -> f CExpr) -> CDefl -> f CDefl
traverseDef visit def = case def of
    CLValueSign (CDef i qt cs) qs -> CLValueSign <$> (CDef i qt <$> traverse clause cs) <*> quals qs
    CLValue i cs qs -> CLValue i <$> traverse clause cs <*> quals qs
    CLMatch pat x -> CLMatch pat <$> visit x
    _ -> pure def
  where
    quals = traverse (traverseQual visit)
    clause (CClause ps qs x) = CClause ps <$> quals qs <*> visit x

stripOperand :: CExpr -> CExpr
stripOperand (COper [CRand x]) = stripOperand x
stripOperand x = x
