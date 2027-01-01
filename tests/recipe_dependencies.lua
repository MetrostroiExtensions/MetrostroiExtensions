-- Local GMod server. Use the real loader with isolated files, ConVars and entities.
-- lua_run RunString(file.Read("addons/MetrostroiExtensions/tests/recipe_dependencies.lua", "GAME"))
local function noop() end
local mvm, lvz = "gmod_subway_81-717_mvm", "gmod_subway_81-717_lvz"
local classes = {[mvm] = {}, [lvz] = {}, ["gmod_subway_81-714_mvm"] = {}, gmod_train_couple = {}}
local hooks, commands, callbacks, registered, warnings, errors = {}, {}, {}, {}, {}, {}
local settings = {
    metrostroi_ext_debug = true, metrostroi_ext_fast_load = false,
    ["metrostroi_ext_" .. mvm .. "_cabs"] = false,
    metrostroi_ext_717_714_seats = false,
    metrostroi_ext_717_mirrors = false,
    metrostroi_ext_717_muted = false,
    metrostroi_ext_gmod_train_couple_removed = true -- stale ConVar after removing a file
}
local function convar(name)
    if settings[name] == nil then settings[name] = true end
    return {GetBool = function() return settings[name] end}
end
local function set(key, enabled)
    local name = "metrostroi_ext_" .. key
    settings[name] = enabled
    assert(callbacks[name], name)()
end

local mel = {
    RandomFields = {}, ApplyBackports = noop, GetSpawner = noop, _LoadHelpers = noop,
    _OverrideAnimate = noop, _OverrideSetLightPower = noop, _OverrideShowHide = noop, _OverrideHidePanel = noop
}
local env = setmetatable({
    SERVER = true, CLIENT = false, TURBOSTROI = false, mvm = mvm, lvz = lvz,
    Turbostroi = {RegisterSystem = function(_, path) registered[path] = true end},
    MetrostroiExtensionsLib = mel, Metrostroi = {Version = 1537278077, BaseSystems = {}, SpawnedTrains = {}},
    CreateConVar = convar, GetConVar = convar, ConVarExists = noop, AddCSLuaFile = noop, MsgC = noop,
    cvars = {
        AddChangeCallback = function(name, fn) assert(not callbacks[name]) callbacks[name] = fn end,
        RemoveChangeCallback = function(name) assert(callbacks[name]) callbacks[name] = nil end
    },
    ErrorNoHaltWithStack = function(msg) errors[#errors + 1] = msg end,
    net = {Start = noop, Broadcast = noop}, util = {AddNetworkString = noop},
    hook = {Add = function(name, _, fn) hooks[name] = fn end},
    concommand = {Add = function(name, fn) commands[name] = fn end},
    scripted_ents = {GetList = function() return classes end, GetStored = function(key) return {t = classes[key]} end},
    ents = {Iterator = function() return ipairs({}) end}
}, {__index = _G})
env._G = env

-- Consumers precede providers. Only sh_ declares the dependency for the
-- matching sv_ and ts_ files, including one loaded before the declaration.
local files, sources = {}, {}
local function add(name, source)
    files[#files + 1] = name .. ".lua"
    sources["recipies/" .. name .. ".lua"] = source
end
add("sh_meters", [[MEL.DefineRecipe("meters", "717")
    MEL.Requires("cabs", {Reason = "overlap"})
    MEL.Requires("model", {TrainType = "gmod_train_couple", OnMissing = "skip"})
    function RECIPE:Inject() meters = (meters or 0) + 1 end]])
add("sv_seat", [[MEL.DefineRecipe("seat", "717_714_mvm")
    function RECIPE:Inject() seatInjected = true end]])
add("sh_seat", [[MEL.DefineRecipe("seat", "717_714_mvm")
    MEL.Requires("seats", {OnMissing = "skip"})
    function RECIPE:Init() self.Specific.Seat = true end
    function RECIPE:BeforeInject() MEL.RecipeSpecific.Seats[1] = {name = "new"} end
    function RECIPE:InjectSpawner() seatSpawnerInjected = true end]])
add("ts_seat", [[MEL.DefineRecipe("seat", "717_714_mvm")
    function RECIPE:InjectSystem() seatSystemInjected = true end]])
add("sh_trim", [[MEL.DefineRecipe("trim", "717_714_mvm") MEL.Requires("seats", {OnMissing = "skip"})]])
add("sh_cover", [[MEL.DefineRecipe("cover", mvm) MEL.Requires("trim", {OnMissing = "skip"})]])
add("sh_muted", [[MEL.DefineRecipe("muted", "717") MEL.Requires("absent")]])
add("sh_broken", [[MEL.DefineRecipe("broken", "717") MEL.Requires("absent", {OnMissing = "skip"})]])
add("sh_foreign", [[MEL.DefineRecipe("foreign", "717")
    MEL.Requires("removed", {TrainType = "gmod_train_couple", OnMissing = "skip"})
    function RECIPE:BeforeInject() error("stale ConVar satisfied a missing dependency") end]])
add("cl_cabs", [[MEL.DefineRecipe("cabs", mvm) function RECIPE:Init() error("client Init on server") end]])
add("sh_cabs", [[MEL.DefineRecipe("cabs", lvz)]])
add("sh_model", [[MEL.DefineRecipe("model", "gmod_train_couple")]])
add("sh_seats", [[MEL.DefineRecipe("seats", "717_714")
    function RECIPE:Init() self.Specific.Seats = {} end]])
-- An enabled, wider family covers the disabled alternative. A cycle of
-- satisfied dependencies does not impose an order on the loader.
add("sh_mirrors", [[MEL.DefineRecipe("mirrors", "717")]])
add("cl_mirrors", [[MEL.DefineRecipe("mirrors", "717_714")]])
add("sh_a", [[MEL.DefineRecipe("a", "717")
    MEL.Requires("mirrors", {OnMissing = "skip"})
    MEL.Requires("b", {OnMissing = "skip"})
    function RECIPE:BeforeInject() aReady = true end]])
add("sh_b", [[MEL.DefineRecipe("b", "717") MEL.Requires("a", {OnMissing = "skip"})]])
env.file = {Find = function(pattern)
    if pattern == "metrostroi/extensions/*.lua" then return {"function_inject.lua", "recipe_dependencies.lua"} end
    assert(pattern == "recipies/*")
    return files, {}
end}
function env.include(path)
    local fn = sources[path] and CompileString(sources[path], path) or CompileFile(path)
    setfenv(assert(fn, path), env)()
end
env.include("metrostroi/sh_extensions_lib.lua")
mel._LogWarning = function(message) warnings[#warnings + 1] = message end
local function warning(needle)
    for _, message in ipairs(warnings) do
        if message:find(needle, 1, true) then return message end
    end
end
local function checkErrors() assert(#errors == 0, table.concat(errors, "\n")) end
hooks.InitPostEntity()
checkErrors()
assert(env.aReady and env.meters == 2 and #warnings == 5, table.concat(warnings, "\n"))
assert(warning("overlap"):find("metrostroi_ext_" .. mvm .. "_cabs 1", 1, true))
assert(not warning(lvz .. "_cabs") and not warning("muted"))
local missing = assert(warning("absent not found"))
assert(missing:find("broken", 1, true) and missing:find(mvm, 1, true) and missing:find(lvz, 1, true))
assert(warning("gmod_train_couple_removed not found"):find("717_foreign", 1, true))
assert(warning("seats disabled"):find("Affected recipes (2)", 1, true))
assert(warning("seats disabled"):find("mvm_seat ", 1, true) and warning("seats disabled"):find("mvm_trim ", 1, true))
assert(warning("trim skipped"):find("cover", 1, true))
assert(not env.seatInjected and not env.seatSpawnerInjected and not env.seatSystemInjected and not registered["recipies/ts_seat.lua"])
assert(not mel.RecipeSpecific.Seat and not mel.RecipeSpecific.Seats and settings.metrostroi_ext_717_714_mvm_seat)

-- Changes preview future warnings without mutating the current injection.
warnings = {}
set("717_714_seats", true)
set(mvm .. "_cabs", true)
assert(#warnings == 0 and not mel.RecipeSpecific.Seats)
set(lvz .. "_cabs", false)
assert(#warnings == 1 and warning(lvz .. "_cabs"):find("overlap", 1, true))
set(lvz .. "_cabs", true)
set("gmod_train_couple_model", false)
assert(#warnings == 2 and warning("gmod_train_couple_model"):find("717_meters", 1, true))
assert(env.meters == 2)

warnings = {}
commands.metrostroi_ext_reload()
checkErrors()
assert(env.meters == 2 and #warnings == 3 and warning("absent") and warning("gmod_train_couple_model"))
assert(env.seatInjected and env.seatSpawnerInjected and env.seatSystemInjected and registered["recipies/ts_seat.lua"])
assert(mel.RecipeSpecific.Seat and mel.RecipeSpecific.Seats[1].name == "new")

-- Removing declarations must also remove their ConVar callbacks on reload.
files = {"sh_cabs.lua", "sh_model.lua"}
warnings = {}
commands.metrostroi_ext_reload()
checkErrors()
assert(not next(callbacks) and #warnings == 0)
assert(not pcall(mel.Requires, "undeclared"))
env.RECIPE = {}
assert(not pcall(mel.Requires, "", {}))
assert(not pcall(mel.Requires, "bad", {TrainType = {false}}))
assert(not pcall(mel.Requires, "bad", {OnMissing = "enable"}))
assert(not pcall(mel.Requires, "bad", {Reason = {}}))
print("Recipe dependency tests passed")
