-- Construct the elaboration operations for a *concrete* interface.
-- A generic port may acquire its fields only when a module is applied.
-- The layout retains nominal identity separately from the leaf types.
module PortLayout (
    GroupOp(..), groupOp, groupExpr, connectionExpr, legacyProvider,
    Layout(..), layout, select, indexed, encodePortPath, checkPinNames
    ) where

import Control.Monad (unless, when)
import Data.List (intercalate)
import qualified Data.Map.Strict as M
import Error (EMsg, ErrMsg(..))
import CSyntax
import CSyntaxUtil
import CType (tyConArgs, getTNum, isTNum)
import Flags (Flags)
import FStringCompat (mkFString)
import Id
import NativePorts
import PortTypes
import Position
import Pragma
import PreIds
import PVPrint (pvpString)
import SymTab (SymTab)
import TCMisc (expandSynN)
import Type (tInteger)

-- Use the same diagnostic before building either kind of boundary.
checkPinNames :: Position -> [(Id,String)] -> Either EMsg ()
checkPinNames pos fields =
    case [(i,a,b) | (i,a:b:_) <- M.toList paths] of
      (i,a,b):_ -> Left (pos, ENativePinClash
          ("Ports " ++ a ++ " and " ++ b ++ " both generate " ++ getIdBaseString i ++ "."))
      [] -> Right ()
  where paths = M.fromListWith (++) [(unQualId i,[path]) | (i,path) <- fields]

-- Absent builds the value of a conditional group that does not exist.
-- Prelude's PortGroupOp__ has the same operations in the same order.
data GroupOp = Allocate | Finish | Register | Expose | Absent deriving (Eq,Show,Enum,Bounded)

-- The operation from the constructor number of a PortGroupOp__
groupOp :: Integer -> Maybe GroupOp
groupOp n | n >= 0 && n <= fromIntegral (fromEnum (maxBound :: GroupOp)) = Just (toEnum (fromInteger n))
          | otherwise = Nothing

data Layout = Basic PortKind CType CType
            | Bundle Id Id [CType] [(Id, Layout)]
            | Array Integer Layout

layout :: Flags -> SymTab -> CType -> Either String Layout
layout flags st = walk []
  where
    walk seen raw = case portNode st t of
        BasicNode k x -> return (Basic k x t)
        VectorNode n elt | isTNum n -> Array (getTNum n) <$> walk seen elt
        InterfaceNode i ps fields
          | [other] <- [x | PIComposite x <- ps]
          , not (null fields), not (recursiveType t seen) -> do
              let field (f,ft,_) = do
                    child <- walk (t:seen) ft
                    return (f,child)
              Bundle i other (tyConArgs t) <$> mapM field fields
        _ -> Left ("Expected a composite interface, got " ++ pvpString t ++
                   ". A mixed or legacy interface cannot be connected as a group.")
      where t = expandSynN flags st raw

-- Every leaf is bound to an elaboration operation in declaration order.
-- Returning a group builds an internal interface value, never source
-- method declarations. Selections on original references use asIfc.
groupExpr :: Flags -> SymTab -> GroupOp -> Position -> String -> CType -> Either String CExpr
groupExpr flags st op pos name ty = do
    tree <- layout flags st ty
    let (stmts,result) = collect name (CVar arg) tree
        ret = CSExpr Nothing (cVApply (idReturn pos) [result])
    return (CLam (Right arg) (Cdo False (stmts ++ [ret])))
  where
    arg = temp "group"
    temp n = setInternal (mk_dangling_id ("__$port_" ++ n) pos)
    collect path ref (Bundle i _ _ fs) =
      let field (f,sub) = collect (path ++ "." ++ getIdBaseString f) (CSelect ref f) sub
          (ss,es) = unzip (map field fs)
          defs = [CLValue (setInternal (unQualId f)) [CClause [] [] e] [] | ((f,_),e) <- zip fs es]
      in (concat ss,Cinterface pos (Just i) defs)
    -- Allocate a nested empty Vector as its own group. Its owner cannot
    -- be recovered from leaf handles because none will be allocated.
    collect path ref (Array 0 _)
      | path /= name, op == Allocate || op == Register =
          let binder = temp (encodePortPath path)
              common = [posLiteral pos,stringLiteralAt pos path]
              make | op == Allocate = portCall pos "newGroup" common
                   | otherwise = portCall pos "bindGroup" (common ++ [ref])
          in ([CSBind (CPVar binder) Nothing [] make], CVar binder)
    collect path ref (Array n sub) =
      let (ss,es) = unzip [collect (indexed path j) (select pos ref j) sub | j <- [0..n-1]]
      in (concat ss,cToVector False es)
    collect path ref (Basic dir _ ft) =
      let raw = noRead ref
          binder = temp (encodePortPath path)
          wire = temp ("wire$" ++ encodePortPath path)
          bind i t val = CSBindT (CPVar i) Nothing [] (CQType [] t) val
          put f args = ([bind binder ft (portCall pos f args)], CVar binder)
          common = [posLiteral pos,stringLiteralAt pos path]
          bypass = cVApply (idChangeSpecialWires pos)
                     [mkMaybe Nothing,mkMaybe (Just (CVar idNoReset)),mkMaybe Nothing,
                      CVar (prelude_bsv_id pos (mkFString "mkBypassWire"))]
          input = dir == PortIn
      in case op of
           Allocate | input ->
              let (ss,result) = put "localInput" (common ++ [noRead (CVar wire)])
              in (CSBind (CPVar wire) Nothing [] bypass:ss,result)
                    | otherwise -> put "localOutput" common
           Finish | input -> ([],raw)
                  | otherwise -> put "finishOutput" [raw]
           Absent -> ([],portCall pos (if input then "absentInput" else "absentOutput") common)
           Register -> put (if input then "bindInput" else "bindOutput") (common ++ [raw])
           Expose -> ([CSExpr Nothing (portCall pos (if input then "exposeInput" else "exposeOutput") [raw])],raw)

-- An empty vector needs a binder but no pin. Preserve field and index
-- boundaries even when two paths flatten to the same Verilog name.
-- Escape '$' as well because it is legal inside a BSV identifier.
encodePortPath :: String -> String
encodePortPath = concatMap escape
  where
    escape '$' = "$s"
    escape '.' = "$f"
    escape '[' = "$i"
    escape ']' = "$e"
    escape c = [c]

select :: Position -> CExpr -> Integer -> CExpr
select p obj j = cVApply (idPrimSelectFn p)
    [posLiteral p,obj,CHasType (numLiteralAt p j) (CQType [] tInteger)]

indexed :: String -> Integer -> String
indexed x j = x ++ "[" ++ show j ++ "]"

type Leaf = (String,Layout,CExpr)

flatten :: Position -> String -> CExpr -> Layout -> [Leaf]
flatten pos path ref leaf@Basic{} = [(path,leaf,noRead ref)]
flatten pos path ref empty@(Array 0 _) = [(path,empty,ref)]
flatten pos path ref (Array n elt) = concat
    [flatten pos (indexed path j) (select pos ref j) elt | j <- [0..n-1]]
flatten pos path ref (Bundle _ _ _ fs) = concat
    [flatten pos (path ++ "." ++ getIdBaseString f) (CSelect ref f) sub | (f,sub) <- fs]

-- Retain the nominal relation even when a vector has no leaf pairs.
typeRelation :: Layout -> Layout -> Maybe PortRelation
typeRelation (Array n x) (Array m y) | n == m = typeRelation x y
-- Two basic ports of one payload type: like two interfaces, the same
-- direction is the same type and opposite directions are flipped.
typeRelation (Basic k t _) (Basic j u _)
  | t == u = Just (if k == j then SameInterface else FlippedInterface)
typeRelation (Bundle i other args _) (Bundle j _ args' _)
  | args == args' && (i == j || other == j) = Just (if i == j then SameInterface else FlippedInterface)
typeRelation _ _ = Nothing

connectionExpr :: Flags -> SymTab -> Position -> Bool ->
                  (String,PortSide,CType) -> (String,PortSide,CType) -> Either String CExpr
connectionExpr flags st pos both (l,leftSide,lt) (r,rightSide,rt) = do
    a <- shape l lt
    b <- shape r rt
    case (a,b) of
      (Basic _ t _, Basic _ u _) | t /= u -> Left
        ("Incompatible port types " ++ pvpString t ++ " of " ++ l ++ " and " ++
         pvpString u ++ " of " ++ r ++ ".")
      _ -> return ()
    let x = mk_dangling_id "$left" pos
        y = mk_dangling_id "$right" pos
        ls = flatten pos "" (CVar x) a
        rs = flatten pos "" (CVar y) b
        pairs = zip ls rs
        describe ((f,_,_),(g,_,_)) = l ++ f ++ " and " ++ r ++ g
        describeAll [] = l ++ " and " ++ r
        describeAll ps = intercalate ", " (map describe ps)
        extra prefix rest = [prefix ++ f | (f,_,_) <- rest]
        matching (Basic _ t _) (Basic _ u _) = t == u
        matching t u = typeRelation t u /= Nothing
        mismatches = [describe pair | pair@((f,t,_),(g,u,_)) <- pairs, f /= g || not (matching t u)]
                  ++ extra l (drop (length rs) ls) ++ extra r (drop (length ls) rs)
        detail = case (a,b) of
            (Array n _, Array m _) | n /= m ->
              "Vector length " ++ show n ++ " differs from " ++ show m ++ "."
            _ -> "Mismatched ports: " ++
                 (if null mismatches then describeAll pairs else intercalate ", " mismatches) ++ "."
        incompatible = Left ("Incompatible interface types " ++ pvpString lt ++ " and " ++
                             pvpString rt ++ ". " ++ detail)
    relation <- maybe incompatible return (typeRelation a b)
    unless (null mismatches) incompatible
    case requiredRelation leftSide rightSide of
     Nothing -> return ()
     Just expected -> do
      let provides side (Basic k _ _) = (k == PortIn) == (side == LocalSide)
          provides _ _ = False
          ends = "'<>' connects a port that is driven (an output of this module or an input" ++
                 " of an instance) to a port that provides its value (an input of this" ++
                 " module or an output of an instance)."
      when (relation /= expected) $ Left $ case (a,b) of
        (Basic {}, Basic {})
          | provides leftSide a -> "Both " ++ l ++ " and " ++ r ++ " provide values. " ++ ends
          | otherwise -> "Both " ++ l ++ " and " ++ r ++ " are driven. " ++ ends
        _ -> "Incompatible directions for " ++ describeAll pairs ++
             if relation == SameInterface then ". Use Flipped on one side." else ". Expected the same interface type."
      let source (Basic k _ _) = (k == PortIn) == (leftSide == LocalSide)
          source (Bundle _ _ _ fs) = any (source . snd) fs
          source (Array _ elt) = source elt
          reversePairs = [pair | pair@((_,t,_),_) <- pairs, source t]
      unless (both || null reversePairs) $ Left
        ("Reverse direction for " ++ describeAll reversePairs ++ ". Use '<>' for a bidirectional connection.")
    let endpoint k e = portCall pos (if k == PortIn then "inputEndpoint" else "outputEndpoint")
                                    [posLiteral pos,e]
        connect ((f,t,ref),(g,u,other)) =
          let common = [posLiteral pos,stringLiteralAt pos (l ++ f),stringLiteralAt pos (r ++ g),
                        CCon (if both then idTrue else idFalse) []]
              call op args = [CSExpr Nothing (portCall pos op (common ++ args))]
              unknown = sideCon pos UnknownSide
          in case (t,u) of
              (Basic k _ _,Basic j _ _) -> call "connectLeaf" [endpoint k ref,endpoint j other]
              -- On a nested empty field, recheck the actual array owners.
              -- At the root the check above is sufficient.
              _ | null f -> []
                | otherwise -> call "connectGroups" [unknown,unknown,ref,other]
        done = CSExpr Nothing (cVApply (idReturn pos) [mkTuple pos []])
    return (CLam (Right x) (CLam (Right y) (Cdo False (concatMap connect pairs ++ [done]))))
  where
    -- An operand that is neither a port nor an interface is a value.
    shape name ty = case layout flags st ty of
      Left _ | OtherNode <- portNode st (expandSynN flags st ty) -> Left
        (name ++ " is not a port. '<>' connects two ports. Use 'assign' to drive a port" ++
         " from an expression.")
      result -> result
