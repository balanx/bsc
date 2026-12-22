-- Elaboration is one serial depth-first traversal. Each key is generated
-- once per compilation, and every compilation regenerates its outputs.
-- A specialization is named by (* setModuleName *), or by its default name
-- when its name is first needed: at genModuleName or at the end of its body.
module SpecPlan (
    Plan, Build, newPlan, forParent, generateRoot, recordModule, checkInstances,
    legacyTops, writeManifests
    ) where

import Control.DeepSeq (deepseq)
import qualified Control.Exception as CE
import Control.Monad (forM_, when, unless, void)
import Data.Char (isAsciiLower, isAsciiUpper, isDigit)
import Data.IORef
import Data.List (intercalate, nub, partition)
import qualified Data.Map.Strict as M
import qualified Data.Set as S
import ABinUtil (moduleChildren)
import ASyntax (APackage, apkg_state_instances, avi_user_import, avi_vmi, avi_vname)
import Backend (Backend(..))
import Error (ErrorHandle, ErrMsg(..), bsError, bsWarning, internalError)
import FileIOUtil (writeFileCatch)
import Flags (Flags(..))
import GenWrapUtils (isGenId)
import Id
import IExpandUtils (NativeImplementation(..), NativeTemplates, NativeRequest(..), NativeService(..))
import ISyntax (IModule(..), IStateVar(..), IDef(..), IPackage(..), IType(..))
import Data.Maybe (listToMaybe)
import Pragma (Pragma(..), PProp(..))
import PreIds (idIsModule, idModule, idId, idPrelude)
import Position (Position, getPosition)
import SimPrimitiveModules (isPrimitiveModule)
import SpecArtifact
import SpecFiles
import SpecKey
import qualified SpecNames as Names
import VModInfo (VName(..), vName)
import Verilog (vKeywords)

-- Elaborate and generate one module. The action returns the final name of
-- the module, and decides it if no rule has done so yet.
type Build = NativeService -> NativeRequest -> IO String -> IO NativeImplementation

type Frame = (String,String)  -- instance, full key
type Path = [Frame]

-- The expression is closed over the final schedule and paths. Each use
-- binds its own wires and allocates fresh port IDs. One edge suffices to
-- reconstruct a deepest path without copying whole subtrees.
data Completed = Completed {
    identity :: Definition,
    instantiate :: NativeImplementation,
    height :: !Int,
    deepest :: Maybe Frame
    }

data Plan = Plan {
    errors :: ErrorHandle,
    options :: Flags,
    registry :: Names.Registry,
    templates :: NativeTemplates,
    baseDictionary :: Maybe (Id,IType),
    done :: IORef (M.Map String Completed),
    -- Keys whose error has been reported. Another root that reaches one
    -- of them fails without reporting it again (-continue-after-errors).
    failed :: IORef (S.Set String),
    counts :: IORef (M.Map Id Int),
    recorded :: IORef (M.Map String Artifact),
    -- Legacy modules that instantiate native modules, by module name:
    -- those of the imported packages, and the roots of this package.
    nativeTops :: IORef (S.Set String),
    ownTops :: IORef [Id]
    }

newPlan :: ErrorHandle -> Flags -> String -> NativeTemplates -> [Id] -> IPackage a -> [IPackage a] -> IO Plan
newPlan errh flags prefix ts roots here imports = do
    reg <- Names.newRegistry errh flags prefix (getIdBaseString (ipkg_name here)) roots
    let pkgs = here : imports
        base = listToMaybe [(i,t) | pkg <- pkgs, ipkg_name pkg == idPrelude,
                            IDef i t _ _ <- ipkg_defs pkg,
                            ITAp (ITAp (ITCon cls _ _) (ITCon m _ _)) (ITCon c _ _) <- [t],
                            cls == idIsModule, m == idModule, c == idId]
        imported = S.fromList [moduleName flags (getIdBaseString i) | p <- imports,
                               Pproperties i ps <- ipkg_pragmas p, PPNativeChildren `elem` ps]
    completed <- newIORef M.empty
    failures <- newIORef S.empty
    totals <- newIORef M.empty
    generated <- newIORef M.empty
    tops <- newIORef imported
    own <- newIORef []
    return Plan { errors = errh, options = flags, registry = reg, templates = ts,
                  baseDictionary = base, done = completed, failed = failures, counts = totals,
                  recorded = generated, nativeTops = tops, ownTops = own }

ignored :: Plan -> Position -> IO ()
ignored plan p = bsWarning (errors plan) [(p,WSetModuleNameIgnored)]

-- A legacy root may instantiate native modules. It then cannot itself be
-- instantiated by another module.
forParent :: Plan -> Build -> Id -> NativeService
forParent plan build i =
    NativeService (templates plan) (baseDictionary plan) [name] Nothing Nothing (\p _ -> ignored plan p) $ \req -> do
        marked <- S.member n <$> readIORef (nativeTops plan)
        unless marked $ do
            modifyIORef' (nativeTops plan) (S.insert n)
            modifyIORef' (ownTops plan) (i:)
        instantiate <$> generate plan build [(name,"")] req
  where
    name = getIdBaseString i
    n = moduleName (options plan) name

generateRoot :: Plan -> Build -> NativeRequest -> IO ()
generateRoot plan build req = void (generate plan build [] req)

pathText :: Path -> String
pathText = intercalate " -> " . map label
  where label (i,"") = i
        label (i,k) = i ++ " (" ++ k ++ ")"

-- An ordinary Verilog identifier.
validName :: String -> Bool
validName (c:cs) = (letter c || c == '_') && all (\x -> letter x || isDigit x || x == '_') cs
  where letter x = isAsciiLower x || isAsciiUpper x
validName [] = False

generate :: Plan -> Build -> Path -> NativeRequest -> IO Completed
generate plan build stack req = do
    let key = nrKey req
        k = fullKey key
        owner = specOwner key
        pos = getPosition owner
        at = nrPosition req
        origins = nrInstances req
        path = stack ++ [(nrInstance req,k)]
        limit = specializationMaxDepth (options plan)
        tooDeep rest = bsError (errors plan)
                           [(pos,ESpecializationDepth limit (pathText (path ++ rest)))]
    when (k `elem` map snd stack) $
      bsError (errors plan) [(pos,ESpecializationCycle (pathText path))]
    when (length stack > limit) $ tooDeep []
    let d = Native k origins
    known <- readIORef (done plan)
    case M.lookup k known of
      Just result -> do
        when (identity result /= d) $ bsError (errors plan)
            [(pos,ESpecializationInstances (describe d ++ " conflicts with " ++ describe (identity result) ++ "."))]
        let suffix r = case deepest r of
              Nothing -> []
              Just edge@(_,child) -> edge : suffix (known M.! child)
        when (length stack + height result > limit) $ tooDeep (suffix result)
        return result
      Nothing -> do
        reported <- S.member k <$> readIORef (failed plan)
        when reported $ CE.throwIO (CE.ErrorCall "")
        count plan key
        named <- newIORef Nothing
        longest <- newIORef (0,Nothing)
        let decideName = do
                m <- readIORef named
                case m of
                  Just n -> return n
                  Nothing -> do
                    let n = moduleName (options plan) (defaultName key)
                    Names.claim (registry plan) at key origins n
                    writeIORef named (Just n)
                    return n
            setName p s
              | not (specialized key) = ignored plan p
              | otherwise = do
                  m <- readIORef named
                  forM_ m $ \n -> bsError (errors plan) [(p,ESetModuleName ("The name of " ++ k ++
                      " is already " ++ n ++ ". Write a single (* setModuleName *)," ++
                      " before any use of genModuleName."))]
                  unless (validName s) $ bsError (errors plan)
                      [(p,ESetModuleName (show s ++ " is not an ordinary Verilog identifier."))]
                  when (s `elem` vKeywords) $ bsError (errors plan)
                      [(p,ESetModuleName (show s ++ " is a Verilog keyword."))]
                  Names.claim (registry plan) at key origins s
                  writeIORef named (Just s)
            specialize child = do
                c <- generate plan build path child
                let h = height c + 1
                modifyIORef' longest $ \old ->
                    if h > fst old then (h,Just (nrInstance child,fullKey (nrKey child))) else old
                return (instantiate c)
            service = NativeService (templates plan) (baseDictionary plan) (map fst path)
                                    (Just (k,at)) (Just decideName) setName specialize
        e <- build service req decideName `CE.onException` modifyIORef' (failed plan) (S.insert k)
        (h,next) <- readIORef longest
        let result = Completed d e h next
        modifyIORef' (done plan) (M.insert k result)
        return result

count :: Plan -> SpecKey -> IO ()
count plan key = do
    let owner = specOwner key
        warn = specializationWarnLimit (options plan)
    modifyIORef' (counts plan) (M.insertWith (+) owner 1)
    n <- M.lookup owner <$> readIORef (counts plan)
    when (warn > 0 && n == Just (warn+1)) $
        bsWarning (errors plan) [(getPosition owner,WSpecializationCount warn (qualifiedName owner))]

-- Reserve the names of actual BVI instances.
checkInstances :: Plan -> IModule a -> IO ()
checkInstances plan m = do
    let spell = moduleName (options plan)
    forM_ [(getPosition i,spell n) | (i,sv) <- imod_state_insts m, isv_is_user_import sv,
                                     let VName n = vName (isv_vmi sv)] $ \(p,n) ->
        Names.reserve (registry plan) p n Names.External

-- Record the generated modules that a module instantiates, including the
-- function modules lifted by aNoInline. Primitive and BVI modules, and
-- modules generated by other compilations, have no entry of their own.
recordModule :: Plan -> String -> APackage -> IO Definition
recordModule plan name pkg = do
    let flags = options plan
        reg = registry plan
        spell = moduleName flags
        n = spell name
        (instances,functions) = moduleChildren pkg
        -- AConv preserves the generated ID on a noinline call. A Classic
        -- foreign function uses the same backend node but supplies its RTL.
        (generated,foreignFns) = partition (isGenId . fst) (nub [(i,m) | (i,_,m) <- functions])
        children = nub (map snd instances ++ map snd generated)
    forM_ foreignFns $ \(i,m) -> Names.reserve reg (getPosition i) (spell m) Names.External
    tops <- readIORef (nativeTops plan)
    forM_ [(avi_vname avi,spell m) | avi <- apkg_state_instances pkg, not (avi_user_import avi),
                                     let VName m = vName (avi_vmi avi)] $ \(i,m) ->
        when (m `S.member` tops) $ bsError (errors plan) [(getPosition i,ELegacyNativeTop m n)]
    owner <- Names.lookupOwner reg n
    d <- maybe (internalError ("Missing generated module identity for " ++ n)) (return . snd) owner
    let file = if backend flags == Just Verilog then Just (Names.fileFor reg n) else Nothing
        art = Artifact n d file [spell m | m <- children, not (isPrimitiveModule m)]
    art `deepseq` modifyIORef' (recorded plan) (M.insert n art)
    return d

-- The legacy roots of this package that instantiate native modules.
legacyTops :: Plan -> IO [Id]
legacyTops plan = reverse <$> readIORef (ownTops plan)

-- Each root lists the RTL that it uses.
writeManifests :: Plan -> [Id] -> IO ()
writeManifests plan roots = when (backend (options plan) == Just Verilog) $ do
    graph <- readIORef (recorded plan)
    let spell = moduleName (options plan)
    forM_ roots $ \i -> do
        let n = spell (getIdBaseString i)
        when (M.member n graph) $
            writeFileCatch (errors plan) (Names.fileFor (registry plan) n ++ "list")
                           (unlines (manifestLines graph n))
