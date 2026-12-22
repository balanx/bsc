{-# LANGUAGE ScopedTypeVariables #-}
-- Undriven port bits read during elaboration are placeholders. Once the
-- module body is done, every driver is known: replace each placeholder by
-- the bits that drive it. A placeholder that reaches itself again, through
-- other ports or shared expressions, is a combinational cycle (G0032).
module IExpandFinal (resolvePortFinals) where

import Control.Monad (forM_)
import Data.Generics (Data, cast, gmapQ, gmapT)
import Data.IORef (IORef, readIORef, writeIORef)
import qualified Data.Array as Array
import Data.Bits (shiftL, (.&.))
import qualified Data.Map as M
import qualified Data.Set as S
import Data.Maybe (fromMaybe)

import Error (ErrorHandle, ErrMsg(..), bsError)
import IExpandPorts (portFinal, portFinalOf, finalBits, finalPart)
import ITransform (iTransExpr)
import Prim (PrimOp(..))
import IntLit (ilValue)
import IExpandUtils
import ISyntax
import Position (prPosition)
import PPrint (text, vcat, (<+>))

type Final = (Integer, Integer, Integer)

data Node = NFinal Final | NPtr Int
    deriving (Eq, Ord)

data Ref = RFinal Final | RPtr Int (IORef HeapCell)

resolvePortFinals :: forall t . Data t => ErrorHandle -> M.Map Integer NativePort -> t -> IO t
resolvePortFinals errh ports top
  | not (any npPending (M.elems ports)) = return top
  | otherwise = do
      let top' = substData narrow top
      (cells, finals) <- explore M.empty S.empty (concatMap exprRefs (exprsOf top'))
      let resolved = M.fromList [(f, final f) | f <- S.toList finals]
          node (RFinal f) = NFinal f
          node (RPtr p _) = NPtr p
          next (NFinal f) = map node (exprRefs (resolved M.! f))
          next (NPtr p) = maybe [] (map node . cellRefs . snd) (M.lookup p cells)
      case findCycle next [NFinal f | f <- S.toList finals] of
        Just path | fs@(_:_) <- [f | NFinal f <- path] -> reportCycle fs
        _ -> return ()
      let done = M.map subst resolved
          subst e | Just f <- portFinalOf e = done M.! f
          subst (IAps f ts es) = IAps (subst f) ts (map subst es)
          subst e = e
      forM_ (M.elems cells) $ \(ref, cell) -> writeIORef ref (substCell subst cell)
      return (substData subst top')
  where
    port key = fromMaybe (error "IExpandFinal: unknown port") (M.lookup key ports)
    final (key,lo,n) = narrow (finalBits errh (port key) lo n)

    -- A selection of a placeholder depends only on the selected bits.
    narrow (IAps f ts es) = select (IAps f ts (map narrow es))
    narrow e = e
    select e@(IAps f ts@[ITNum k, ITNum l, ITNum _] [x])
      | isPrim PrimSelect f, Just (key,lo,_) <- placeholder x = portFinal key (lo+l) k
      | isPrim PrimSelect f, isConcat (deref x) =
          case fst (iTransExpr errh (IAps f ts [deref x])) of
            e'@(IAps g _ _) | isPrim PrimSelect g -> e'
            e' -> narrow e'
    select (IAps f _ [x, ICon _ (ICInt { iVal = h }), ICon _ (ICInt { iVal = l })])
      | isPrim PrimExtract f, Just (key,lo,_) <- placeholder x =
          portFinal key (lo + ilValue l) (ilValue h - ilValue l + 1)
    select e = e
    isPrim op (ICon _ (ICPrim _ op')) = op == op'
    isPrim _ _ = False
    placeholder x = portFinalOf (deref x)
    -- look through a shared placeholder or concatenation
    deref x@(IRefT _ _ _ ref) = case unsafeDerefHeap ref of
                                  HNF { hc_pexpr = P _ e } | simple e -> deref e
                                  _ -> x
    deref e = e
    simple e = isConcat e || maybe False (const True) (portFinalOf e)
    isConcat (IAps f _ _) = isPrim PrimConcat f
    isConcat _ = False

    explore cells finals [] = return (cells, finals)
    explore cells finals (RFinal f : rest)
      | S.member f finals = explore cells finals rest
      | otherwise = explore cells (S.insert f finals) (exprRefs (final f) ++ rest)
    explore cells finals (RPtr p ref : rest)
      | M.member p cells = explore cells finals rest
      | otherwise = do
          cell <- substCell narrow <$> readIORef ref
          explore (M.insert p (ref, cell) cells) finals (cellRefs cell ++ rest)

    -- Each part of the cycle is listed with the drives of its bits. The
    -- error is reported at the first of them.
    reportCycle fs = do
      let part (key,lo,n) =
            let p = port key
                bits = (2^n - 1) `shiftL` fromInteger lo
            in (finalPart p lo n, [d | (m,d,_) <- reverse (npWrites p), m .&. bits /= 0])
          parts = map part fs
          line (name, drives) = text name <+> text (concat ["(driven at " ++ prPosition d ++ ")" | d <- take 1 drives])
          arrows = zipWith (\i l -> if i == (0 :: Int) then l else text "->" <+> l) [0..]
          doc = vcat (arrows (map line parts ++ [text (fst (head parts))]))
          pos = case snd (head parts) of
                  d:_ -> d
                  [] -> npPos (port (let (key,_,_) = head fs in key))
      bsError errh [(pos, EPreSchedCycle doc)]

-- References in an expression, as collected for the final definitions.
exprRefs :: HExpr -> [Ref]
exprRefs e | Just f <- portFinalOf e = [RFinal f]
exprRefs (IAps f _ es) = concatMap exprRefs (f:es)
exprRefs (ICon _ (ICLazyArray _ arr _)) = [RPtr p r | ArrayCell p (HeapData r) <- Array.elems arr]
exprRefs (IRefT _ p _ (HeapData r)) = [RPtr p r]
exprRefs _ = []

cellRefs :: HeapCell -> [Ref]
cellRefs (HNF { hc_pexpr = P _ e }) = exprRefs e
cellRefs (HWHNF { hc_pexpr = P _ e }) = exprRefs e
cellRefs _ = []

substCell :: (HExpr -> HExpr) -> HeapCell -> HeapCell
substCell f c@(HNF { hc_pexpr = P p e }) = c { hc_pexpr = P (substData f p) (f e) }
substCell f c@(HWHNF { hc_pexpr = P p e }) = c { hc_pexpr = P (substData f p) (f e) }
substCell _ c = c

exprsOf :: Data d => d -> [HExpr]
exprsOf d = case cast d of
              Just (e :: HExpr) -> [e]
              Nothing -> concat (gmapQ exprsOf d)

substData :: forall d . Data d => (HExpr -> HExpr) -> d -> d
substData f d = case cast d of
                  Just (e :: HExpr) -> fromMaybe d (cast (f e))
                  Nothing -> gmapT (substData f) d

-- A path from some root back to one of its own nodes, if any.
findCycle :: (Node -> [Node]) -> [Node] -> Maybe [Node]
findCycle next roots = go S.empty roots
  where
    go _ [] = Nothing
    go done (r:rs)
      | S.member r done = go done rs
      | otherwise = case visit done [] r of
                      Left cyc -> Just cyc
                      Right done' -> go done' rs
    visit done path n
      | n `elem` path = Left (n : reverse (takeWhile (/= n) path))
      | S.member n done = Right done
      | otherwise = do
          done' <- foldlM (\acc m -> visit acc (n:path) m) done (next n)
          return (S.insert n done')
    foldlM f z xs = foldl (\acc x -> acc >>= \a -> f a x) (Right z) xs
