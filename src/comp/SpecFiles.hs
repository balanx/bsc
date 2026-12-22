-- The file names of generated modules, and the manifests that list them.
module SpecFiles (moduleName, manifestLines, mergeVerilog) where

import Control.Monad (foldM)
import qualified Data.Map.Strict as M
import qualified Data.Set as S
import System.Directory (makeAbsolute)
import System.FilePath (takeDirectory, takeExtension, (</>), splitDirectories, joinPath)

import SpecArtifact
import Error (ErrorHandle)
import FileIOUtil (readFileCatch)
import Backend (Backend(..))
import Flags (Flags(..))
import Position (cmdPosition)

-- The later Verilog dollar pass can still rename local signals.
moduleName :: Flags -> String -> String
moduleName flags s
  | backend flags == Just Verilog && removeVerilogDollar flags =
      map (\c -> if c == '$' then '_' else c) s
  | otherwise = s

relativeTo :: FilePath -> FilePath -> FilePath
relativeTo dir file = go (splitDirectories dir) (splitDirectories file)
  where
    go (d:ds) (f:fs) | d == f = go ds fs
    go ds fs = joinPath (replicate (length ds) ".." ++ fs)

-- The RTL of a root and of the generated modules below it, children
-- first, relative to the manifest next to the RTL of the root.
manifestLines :: M.Map String Artifact -> String -> [FilePath]
manifestLines graph root =
    [relativeTo (takeDirectory path) file | Just path <- [M.lookup root graph >>= artVerilog],
        art <- artifactClosure graph [root],
        Just file <- [artVerilog art]]

-- Expand each manifest into its files, relative to the manifest, and
-- list each file once.
mergeVerilog :: ErrorHandle -> [FilePath] -> IO [FilePath]
mergeVerilog errh files = do
    inputs <- concat <$> mapM expand files
    (_,out) <- foldM add (S.empty,[]) inputs
    return (reverse out)
  where
    expand f | takeExtension f == ".vlist" = do
        entries <- lines <$> readFileCatch errh cmdPosition f
        return [takeDirectory f </> n | line <- entries, let n = takeWhile (/='\r') line, not (null n)]
    expand f = return [f]
    add (seen,acc) f = do
        path <- makeAbsolute f
        return (if S.member path seen then (seen,acc) else (S.insert path seen, f:acc))
