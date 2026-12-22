-- Canonical, source-level identities of separately elaborated modules.
module SpecKey
    ( SpecArg(..), SpecKey(..), makeSpecKey, qualifiedName, bodyId, defaultName,
      stringKey, realKey, typeKey, isWireParam ) where

import Data.Bits (shiftR, xor)
import qualified Data.ByteString as B
import Data.Char (isControl, ord)
import Data.List (intercalate)
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import Data.Word (Word8, Word64)
import Numeric (showHFloat, showHex)
import ErrorUtil (internalError)
import FStringCompat (getFString)
import Id
import ISyntax (IType(..), splitITAp)
import ISyntaxUtil (itClock, itReset)

-- Both fixed-name reservation and instantiation must omit exactly these
-- parameters from the specialization key.
isWireParam :: IType -> Bool
isWireParam t = t == itClock || t == itReset

data SpecArg = SpecArg Id String deriving (Show)
data SpecKey = SpecKey { specOwner :: Id, fullKey :: String, specialized :: Bool }
  deriving (Show)

bodyId :: Id -> Id
bodyId i = setInternal (setIdBaseString i ("$body_" ++ getIdBaseString i))

qualifiedName :: Id -> String
qualifiedName i = (if isUnqualId i then "" else getIdQualString i ++ "::") ++ getIdBaseString i

makeSpecKey :: Id -> [SpecArg] -> SpecKey
makeSpecKey owner args = SpecKey owner key (not (null args))
  where
    key = qualifiedName owner ++ concat ["|" ++ getIdBaseString i ++ "=" ++ s |
                                        SpecArg i s <- args]

-- A specialization is named by its module name and a hash of its full key,
-- and so by nothing else. A module without specialized parameters keeps
-- its name.
defaultName :: SpecKey -> String
defaultName key
  | specialized key = base ++ "_" ++ keyHash (fullKey key)
  | otherwise = base
  where base = getIdBaseString (specOwner key)

-- FNV-1a of the UTF-8 bytes, then the fmix64 finalizer of MurmurHash3, so
-- that keys which differ only at the end still get unrelated names.
keyHash :: String -> String
keyHash key = padded 16 (showHex (fmix (B.foldl' step 0xcbf29ce484222325 bytes)) "")
  where
    bytes = TE.encodeUtf8 (T.pack key)
    step :: Word64 -> Word8 -> Word64
    step h b = (h `xor` fromIntegral b) * 0x100000001b3
    fmix = mix . (* 0xc4ceb9fe1a85ec53) . mix . (* 0xff51afd7ed558ccd) . mix
    mix h = h `xor` (h `shiftR` 33)

typeKey :: IType -> String
typeKey (ITNum n) = show n
typeKey (ITStr s) = stringKey (getFString s)
typeKey (ITCon i _ _) = qualifiedName i
typeKey t@(ITAp _ _) =
    let (base,args) = splitITAp t
    in typeKey base ++ "#(" ++ intercalate "," (map typeKey args) ++ ")"
typeKey t = internalError ("Unresolved specialization type " ++ show t)

-- Use escapes that can be read by the BSV string scanner. Preserve UTF-8
-- characters, including in strings containing the key separators.
stringKey :: String -> String
stringKey s = "\"" ++ concatMap esc s ++ "\""
  where
    esc '"' = "\\\""
    esc '\\' = "\\\\"
    esc '\n' = "\\n"
    esc '\t' = "\\t"
    esc '\v' = "\\v"
    esc '\f' = "\\f"
    esc '\a' = "\\a"
    esc c | isControl c = "\\x" ++ padded 2 (showHex (ord c) "")
          | otherwise = [c]

realKey :: Double -> String
realKey d = case break (=='p') (showHFloat d "") of
    (m,'p':e@(c:_)) | c /= '+' && c /= '-' -> m ++ "p+" ++ e
    (m,e) -> m ++ e

padded :: Int -> String -> String
padded n s = replicate (n - length s) '0' ++ s
