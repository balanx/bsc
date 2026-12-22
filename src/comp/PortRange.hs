-- Bounds on port accesses are elaboration facts, not a rewriting of the
-- hardware index.  An unrecognised expression can only widen the check.
module PortRange (possibleIndex, sliceWidth, fieldLayout, spans) where

import Data.Bits ((.&.), (.|.), xor, complement, testBit)
import Data.List (sort)
import Data.Maybe (catMaybes)
import Id (Id)
import IntegerUtil (mask)
import IntLit (ilValue)
import ISyntax
import Prim (PrimOp(..))

literal :: IExpr a -> Maybe Integer
literal (ICon _ (ICInt _ l)) = Just (ilValue l)
literal _ = Nothing

-- Test actual indices rather than enumerate the values of a potentially
-- very wide selector. Bound the walk of a shared expression DAG. This pass
-- only inspects the operands needed to prove an index unreachable.
possibleIndex :: Monad m => (IExpr a -> m (IExpr a)) -> Integer -> IExpr a ->
                 m (Integer -> Bool)
possibleIndex view w e = do
    test <- go (64 :: Int) w e
    return (\j -> j >= 0 && j < 2^w && test j)
  where
    go 0 _ _ = return (const True)
    go fuel width expr = do
      x <- view expr
      let next = go (fuel - 1) width
          branch = go (fuel `div` 2)
          offset op arg c = do
            p <- next arg
            return (p . mask width . (\j -> op j c))
      case x of
        _ | Just n <- literal x -> return (== n)
        IAps (ICon _ (ICPrim _ PrimIf)) _ [_,a,b] -> do
            l <- branch width a
            r <- branch width b
            return (\j -> l j || r j)
        -- A constant XOR may already have become an inversion of a
        -- subword. Invert within that subword's width when testing indices.
        IAps (ICon _ (ICPrim _ PrimInv)) _ [a] -> do
            test <- next a
            return (test . mask width . complement)
        IAps (ICon _ (ICPrim _ PrimConcat)) [ITNum hi,ITNum lo,_] [a,b] -> do
            h <- branch hi a
            l <- branch lo b
            return (\j -> h (j `div` 2^lo) && l (mask lo j))
        IAps (ICon _ (ICPrim _ op)) _ [a,b]
          | op `elem` [PrimAdd,PrimSub,PrimAnd,PrimOr,PrimXor] -> do
            u <- literal <$> view a
            v <- literal <$> view b
            case (op,u,v) of
              (PrimSub,_,Just c) -> offset (+) a c
              (PrimSub,Just c,_) -> offset (flip (-)) b c
              (_,Just c,_) -> constant offset op c b
              (_,_,Just c) -> constant offset op c a
              _ -> return (const True)
        _ -> return (const True)
    constant offset op c arg = case op of
        PrimAdd -> offset (-) arg c
        PrimXor -> offset xor arg c
        PrimAnd -> return (\j -> j .&. complement c == 0)
        PrimOr  -> return (\j -> j .|. c == j)
        _ -> return (const True)

-- A fixed-width slice may use two expressions with a common base (e.g.
-- i+3:i or i+4:i+1). A different base cannot justify pruning any bits.
sliceWidth :: Monad m => (IExpr a -> m (IExpr a)) -> IExpr a -> IExpr a ->
              m (Maybe Integer)
sliceWidth view hi lo = do
    (h,a) <- base hi
    (l,b) <- base lo
    return (if h == l && a >= b then Just (a-b+1) else Nothing)
  where
    base e = do
      x <- view e
      case x of
        IAps (ICon _ (ICPrim _ op)) _ [u,v] | op == PrimAdd || op == PrimSub -> do
          u' <- view u
          v' <- view v
          return $ case (literal u',literal v') of
            (_,Just n) -> (u',if op == PrimAdd then n else -n)
            (Just n,_) | op == PrimAdd -> (v',n)
            _ -> (x,0)
        _ -> return (x,0)

-- Map each packed output position to a bit of the replacement field,
-- least significant bit first. The symbolic update has independent old
-- and new inputs. A permutation or inversion is safe. Arbitrary mixing of
-- the inputs, a missing bit, or a duplicated bit is not a field layout.
fieldLayout :: Id -> Id -> Integer -> Integer -> IExpr a -> IExpr a -> Maybe [Maybe Integer]
fieldLayout old new n k selected expr = do
    fields <- bits n expr
    if sort (catMaybes fields) == [0..k-1] && toInteger (length fields) == n
       then Just fields else Nothing
  where
    uses i (ICon j (ICModParam {})) = i == j
    uses i (IAps f _ es) = any (uses i) (f:es)
    uses _ _ = False
    bits w _ | w == 0 = Just []
    bits w (ICon i (ICModParam {})) | i == new = Just (map Just [0..w-1])
    bits w (IAps (ICon _ (ICPrim _ PrimConcat)) [ITNum h,ITNum l,_] [a,b]) =
        (++) <$> bits l b <*> bits h a
    bits w (IAps (ICon _ (ICPrim _ PrimSelect)) [_,ITNum lo,ITNum total] [a]) =
        take (fromInteger w) . drop (fromInteger lo) <$> bits total a
    bits w (IAps (ICon _ (ICPrim _ op)) _ [a]) | op == PrimInv || op == PrimBNot = bits w a
    -- A tag can choose between a payload and padding. The whole field
    -- owns both. For a subfield, equal bit numbers across the branches
    -- are insufficient: a different bit may control an inversion.
    bits w e@(IAps (ICon _ (ICPrim _ PrimIf)) _ [c,a,b])
      | not (uses old e)
      , not (uses new c) || literal selected == Just (mask k (-1)) = do
          as <- bits w a
          bs <- bits w b
          let merge Nothing y = Just y
              merge x Nothing = Just x
              merge x y | x == y = Just x
                        | otherwise = Nothing
          sequence (zipWith merge as bs)
    bits w e | not (uses new e) = Just (replicate (fromInteger w) Nothing)
             | otherwise = Nothing

-- Maximal contiguous spans of equal coverage, in increasing bit order.
-- Reassembly and diagnostics must agree on the endpoints of every span.
spans :: Integer -> Integer -> [(Bool,Integer,Integer)]
spans width extent = run 0
  where
    covered i = testBit extent (fromInteger i)
    run lo | lo >= width = []
    run lo = let bit = covered lo
                 next i | i < width && covered i == bit = next (i+1)
                        | otherwise = i
                 end = next (lo+1)
             in (bit,lo,end-lo) : run end
