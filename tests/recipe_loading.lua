-- Local GMod server. All recipe files, entities, hooks and ConVars are isolated.
-- lua_run RunString(file.Read("addons/MetrostroiExtensions/tests/recipe_loading.lua", "GAME"))
local function noop() end
local function run(fast, debugging)
    local class = "gmod_train_test"
    local proto, hooks, visits = {}, {}, {}
    local scans, pass, spawners, systems, errors, sends, runs = 0, 0, 0, 0, 0, 0, 0
    local function getClass()
        scans = scans + 1
        return class
    end
    local a, b, c = {id = "A", GetClass = getClass}, {id = "B", GetClass = getClass}, {id = "C", GetClass = getClass}
    local entities = {a, b}
    local mel = {
        RandomFields = {}, ApplyBackports = noop, GetSpawner = noop, _LoadHelpers = noop,
        _OverrideAnimate = noop, _OverrideSetLightPower = noop, _OverrideShowHide = noop, _OverrideHidePanel = noop
    }
    local function inject(_, ent)
        if ent == proto then
            assert(not mel.InjectIntoSpawnedEnt)
            pass = pass + 1
        else
            assert(mel.InjectIntoSpawnedEnt)
            visits[#visits + 1] = pass .. ent.id
            if pass == 1 then
                -- GMod replaces the shared iterator table on creation/removal.
                b.removed = true
                entities = {a, c}
            end
        end
    end
    local files = {
        ["sv_loop.lua"] = [[MEL.DefineRecipe("loop", {class, class, class}) RECIPE.Inject = visit]],
        ["sv_outer.lua"] = [[MEL.DefineRecipe("outer", class) include("inner.lua")]],
        ["sv_unreadable.lua"] = [[MEL.DefineRecipe("unreadable", class)]],
        ["sv_fallback.lua"] = [[MEL.DefineRecipe("fallback", class)]],
        ["ts_worker.lua"] = [[MEL.DefineRecipe("worker", class) function RECIPE:InjectSystem() workerReady = true end]],
        ["cl_option.lua"] = [[MEL.DefineRecipe("option", class) RECIPE.Description = "test"]],
        ["sv_bad.lua"] = [[recordRun() error("expected error")]]
    }
    local function convar(name)
        local enabled = true
        if name == "metrostroi_ext_fast_load" then enabled = fast end
        if name == "metrostroi_ext_debug" then enabled = debugging end
        return {GetBool = function() return enabled end}
    end
    local env = setmetatable({
        SERVER = true, CLIENT = false, TURBOSTROI = false, Turbostroi = false,
        MetrostroiExtensionsLib = mel, Metrostroi = {Version = 1781664363, BaseSystems = {}, SpawnedTrains = {}},
        hook = {Add = function(name, _, fn) hooks[name] = fn end},
        concommand = {Add = noop}, util = {AddNetworkString = noop},
        CreateConVar = convar, GetConVar = convar, ConVarExists = noop, MsgC = noop,
        ErrorNoHaltWithStack = function(msg)
            assert(msg:find("expected error", 1, true), msg)
            errors = errors + 1
        end,
        scripted_ents = {GetList = function() return {[class] = true} end, GetStored = function() return {t = proto} end},
        ents = {Iterator = function() return ipairs(entities) end},
        IsValid = function(ent) return ent and not ent.removed end,
        class = class, visit = inject, recordRun = function() runs = runs + 1 end,
        AddCSLuaFile = function(path)
            if path == "recipies/cl_option.lua" then sends = sends + 1 end
        end
    }, {__index = _G})
    env._G = env
    local compiled, included = {}, {}
    env.file = {
        Find = function(pattern)
            if pattern == "metrostroi/extensions/*.lua" then return {"function_inject.lua"} end
            assert(pattern == "recipies/*")
            return {"sv_bad.lua", "sv_loop.lua", "sv_outer.lua", "cl_option.lua", "sv_unreadable.lua", "sv_fallback.lua", "ts_worker.lua"}, {"disabled"}
        end,
        Read = function(path)
            if path ~= "recipies/sv_unreadable.lua" then return files[string.GetFileFromFilename(path)] end
        end
    }
    function env.CompileString(source, name)
        compiled[string.GetFileFromFilename(name)] = true
        if name == "lua/recipies/sv_fallback.lua" then return "simulated compilation error" end
        return setfenv(assert(CompileString(source, name)), env)
    end
    function env.include(path)
        if path == "metrostroi/extensions/function_inject.lua" then return setfenv(assert(CompileFile(path)), env)() end
        if path == "inner.lua" then
            env.RECIPE.InjectSpawner = function() spawners = spawners + 1 end
            env.RECIPE.InjectSystem = function() systems = systems + 1 end
            return
        end
        local name = string.GetFileFromFilename(path)
        included[name] = true
        setfenv(assert(CompileString(assert(files[name]), path)), env)()
    end
    setfenv(assert(CompileFile("metrostroi/sh_extensions_lib.lua")), env)()
    hooks.InitPostEntity()
    assert(errors == 1 and runs == 1 and sends == 1)
    assert(compiled["sv_loop.lua"] == ((fast and not debugging) or nil))
    assert(compiled["sv_fallback.lua"] == compiled["sv_loop.lua"])
    assert(included["sv_fallback.lua"] and included["sv_unreadable.lua"])
    assert(not compiled["sv_outer.lua"] and included["sv_outer.lua"])
    assert(not compiled["ts_worker.lua"] and included["ts_worker.lua"] and env.workerReady)
    assert(spawners == 1 and systems == 1)
    assert(table.concat(visits, ",") == "1A,2A,2C,3A,3C" and scans == 4)
    assert(not mel.InjectIntoSpawnedEnt and not mel.FirstTimeInject)
end

run(false, false)
run(true, false)
run(true, true)
print("Recipe loader and entity injection tests passed")
