-- Run on a GMod server with lua_run RunString(file.Read("addons/MetrostroiExtensions/tests/startup.lua","GAME"))
-- Compile the startup sequence as its own chunk, just like Metrostroi's autorun.
local function fixture(workshop, turbo)
    local hooks, timers, events = {}, {}, {}
    local function add(event, key, fn)
        assert(isfunction(fn), "missing callback for " .. key)
        hooks[event] = hooks[event] or {}
        hooks[event][key] = fn
    end
    local function run(event, ...)
        for _, fn in pairs(hooks[event] or {}) do
            assert(fn(...) == nil, "unexpected return from " .. event)
        end
    end
    local env = setmetatable({
        SERVER = true, CLIENT = false, Turbostroi = turbo or false,
        Metrostroi = {Version = workshop and 1537278077 or 1781664363},
        game = {IsDedicated = function() return true end},
        gameevent = {Listen = function(name) events[name] = true end},
        hook = {
            Add = add, Run = run, GetTable = function() return hooks end,
            Remove = function(event, key) hooks[event][key] = nil end
        },
        timer = {Simple = function(delay, fn) assert(delay == 0) timers[#timers + 1] = fn end},
        istable = function(val) return type(val) == "table" and not val.player end,
        IsValidEnt = function(val) assert(val.player, "typed validator received the admin list") return not val.invalid end,
        admins = {}, warnings = {}, events = 0, used = {[42] = true}
    }, {__index = _G})
    env._G = env
    function env.GetConVar(name)
        if name == "sv_password" then return env.nativePassword end
        return "untouched"
    end
    function env.includeMEL()
        local fn = assert(CompileFile("metrostroi/sv_mel_startup.lua"))
        setfenv(fn, env)()
    end
    add("MetrostroiLoaded", "test", function() env.events = env.events + 1 end)
    local function boot(source, path)
        local valid, convar = env.IsValidEnt, env.GetConVar
        local loader = CompileString(source, path or "addons/metrostroiaddon/lua/autorun/metrostroi.lua", false)
        assert(isfunction(loader), tostring(loader))
        setfenv(loader, env)()
        assert(env.GetConVar == convar and env.IsValidEnt == valid and env.hook.Add == add)
        for _, fn in ipairs(timers) do fn() end
        timers = {}
        assert(getfenv(loader) == env and env.GetConVar == convar and env.IsValidEnt == valid)
    end
    return env, boot, hooks, events
end

local git = [[
    includeMEL()
    local function CheckErr(ply)
        if not Turbostroi and IsValidEnt(ply) and (ply.super or not game.IsDedicated()) then
            warnings[#warnings + 1] = ply
        end
        if not game.IsDedicated() then listenNotice = ply end
    end
    CheckErr(admins)
    hook.Add("PlayerInitialSpawn", "MetrostroiWarnMessage", CheckErr)
    hook.Run("MetrostroiLoaded")
    Metrostroi.Loaded = true
]]
for _, turbo in ipairs({false, true}) do
    local env, boot, hooks = fixture(false, turbo)
    local super, admin = {player = true, super = true}, {player = true}
    env.admins = {super, admin, {player = true, invalid = true}}
    boot(git)
    assert(env.Metrostroi.Loaded and env.events == 1 and not hooks.CheckPassword)
    assert(#env.warnings == (turbo and 0 or 1))
    local warn = hooks.PlayerInitialSpawn.MetrostroiWarnMessage
    assert(getfenv(warn) == env)
    warn(admin)
    warn(super)
    assert(#env.warnings == (turbo and 0 or 2))
    if not turbo then assert(env.warnings[1] == super and env.warnings[2] == super) end
    env.admins = {}
    boot(git, "lua/autorun/metrostroi.lua")
    assert(env.events == 2 and #env.warnings == (turbo and 0 or 2))
    assert(getfenv(hooks.PlayerInitialSpawn.MetrostroiWarnMessage) == env)
end

local listen, loadListen = fixture(false)
listen.game.IsDedicated = function() return false end
loadListen(git)
assert(listen.listenNotice == listen.admins and listen.events == 1)

local workshop = [[
    includeMEL()
    hook.Add("EntityRemoved", "WagonNumberRemove", Metrostroi.RemoveNumber)
    function Metrostroi.RemoveNumber(ent) used[ent.number] = nil end
    if custom then hook.Add("EntityRemoved", "WagonNumberRemove", custom) end
    hook.Run("MetrostroiLoaded")
    assert(GetConVar("other") == "untouched")
    local function unrelated()
        local cv = GetConVar("sv_password")
        return cv
    end
    assert(unrelated() == nativePassword)
    password = GetConVar("sv_password")
    assert(isstring(password:GetString()))
    assert(GetConVar("sv_password") == nativePassword)
]]
local env, boot, hooks, events = fixture(true)
boot(workshop)
assert(env.events == 1 and not hooks.MetrostroiLoaded.MELWorkshopStartup)
assert(hooks.EntityRemoved.WagonNumberRemove == env.Metrostroi.RemoveNumber)
env.hook.Run("EntityRemoved", {number = 42})
assert(not env.used[42])
assert(events.server_spawn and events.server_cvar)
local cv = env.password
assert(cv:GetString() ~= "")
env.hook.Run("server_spawn", {password = false})
assert(cv:GetString("sv_password") == "")
env.hook.Run("server_cvar", {cvarname = "hostname"})
assert(cv:GetString() == "")
env.hook.Run("server_cvar", {cvarname = "sv_password", cvarvalue = "***PROTECTED***"})
assert(cv:GetString() ~= "")
env.hook.Run("CheckPassword", nil, nil, "", "ignored")
assert(cv:GetString() == "")
env.hook.Run("CheckPassword", nil, nil, "protected", "")
assert(cv:GetString() ~= "" and cv:GetString() ~= "protected")
boot(workshop, "lua/autorun/metrostroi.lua")
assert(hooks.EntityRemoved.WagonNumberRemove == env.Metrostroi.RemoveNumber)
env.hook.Run("server_spawn", {password = 0})
assert(env.events == 2 and env.password:GetString() == "" and cv:GetString() ~= "")
env.hook.Run("server_spawn", {password = true})
assert(env.password:GetString() ~= "")

local native, loadNative, nativeHooks, nativeEvents = fixture(true)
native.nativePassword = {GetString = function() return "" end}
native.custom = function() end
loadNative(workshop)
assert(native.password == native.nativePassword and not next(nativeEvents) and not nativeHooks.CheckPassword)
assert(nativeHooks.EntityRemoved.WagonNumberRemove == native.custom)

-- A fixed upstream loader may no longer hit either affected call.
for _, isWorkshop in ipairs({true, false}) do
    local _, run = fixture(isWorkshop)
    run('includeMEL() hook.Run("MetrostroiLoaded")')
    local standalone, reload, registered = fixture(isWorkshop)
    reload("includeMEL()", "lua/autorun/unrelated.lua")
    assert(not standalone.Metrostroi.RemoveNumber and not registered.MetrostroiLoaded.MELWorkshopStartup)
end
print("Metrostroi startup tests passed")
