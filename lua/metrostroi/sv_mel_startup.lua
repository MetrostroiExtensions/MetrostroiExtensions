-- Metrostroi includes sv_*.lua in name order. Run before sv_util.lua
-- and before the shared MEL loader, while autorun/metrostroi.lua is active.
if not SERVER or not Metrostroi or not Metrostroi.Version then return end
local workshop = Metrostroi.Version <= 1537278077
if not workshop and (Turbostroi or not IsValidEnt) then return end

local function findAutorun()
    local level = 3
    while true do
        local info = debug.getinfo(level, "Sf")
        if not info then return end
        if info.what == "main" and info.source:lower():match("[@/]autorun/metrostroi%.lua$") then
            return info.func
        end
        level = level + 1
    end
end

local autorun = findAutorun()
if not autorun then return end -- e.g. a standalone Lua refresh
local globals = getfenv(autorun)

-- Only the loading chunk sees the temporary lookup. Never detour _G or
-- the hook library. Drop the lookup even if a newer loader skips the call.
local function duringStartup(key, fn)
    local env = setmetatable({[key] = fn}, {__index = globals, __newindex = globals})
    setfenv(autorun, env)
    local function restore()
        rawset(env, key, nil)
        if getfenv(autorun) == env then setfenv(autorun, globals) end
    end
    timer.Simple(0, restore)
    return restore
end

if not workshop then
    -- Git passes its list of current admins to CheckErr, which expects
    -- one player. Keep its original per-player checks and spawn hook.
    local validEntity = globals.IsValidEnt
    local restore
    restore = duringStartup("IsValidEnt", function(ent)
        if not istable(ent) then return validEntity(ent) end
        local caller = debug.getinfo(2, "nf")
        local parent = debug.getinfo(3, "f")
        if caller.name ~= "CheckErr" or not parent or parent.func ~= autorun then return validEntity(ent) end
        restore()
        setfenv(caller.func, globals)
        -- Listen servers already send their warning to the whole list
        -- in the second half of CheckErr.
        if game.IsDedicated() then
            for _, admin in ipairs(ent) do caller.func(admin) end
        end
        return false
    end)
    return
end

-- Workshop registers the removal hook one line before defining its
-- callback. Forward to the real implementation until it can be bound.
local function forward(ent)
    local remove = Metrostroi.RemoveNumber
    if remove and remove ~= forward then return remove(ent) end
end
-- On a second load sv_util may register the previous definition instead.
local registered = Metrostroi.RemoveNumber or forward
Metrostroi.RemoveNumber = registered

-- Modern GMod hides sv_password. Workshop only checks whether it is
-- empty. Keep just that boolean and treat an unknown state as private.
local function monitoringStatus()
    local public = false
    gameevent.Listen("server_spawn")
    hook.Add("server_spawn", "MELMonitoringPrivacy", function(event)
        public = event.password == false or event.password == 0
    end)
    gameevent.Listen("server_cvar")
    hook.Add("server_cvar", "MELMonitoringPrivacy", function(event)
        -- Protected cvar changes are redacted, including password removal.
        if event.cvarname == "sv_password" then public = false end
    end)
    hook.Add("CheckPassword", "MELMonitoringPrivacy", function(_, _, serverPassword)
        public = serverPassword == ""
    end)
    return {GetString = function() return public and "" or "1" end}
end

-- The monitoring block runs after MetrostroiLoaded. Wait until then so
-- that systems and their callbacks keep their original Lua environment.
hook.Add("MetrostroiLoaded", "MELWorkshopStartup", function()
    hook.Remove("MetrostroiLoaded", "MELWorkshopStartup")
    local removed = hook.GetTable().EntityRemoved
    if removed and removed.WagonNumberRemove == registered and isfunction(Metrostroi.RemoveNumber) then
        hook.Add("EntityRemoved", "WagonNumberRemove", Metrostroi.RemoveNumber)
    end

    local getConVar = globals.GetConVar
    local restore
    restore = duringStartup("GetConVar", function(name, ...)
        if name ~= "sv_password" or debug.getinfo(2, "f").func ~= autorun then return getConVar(name, ...) end
        restore()
        return getConVar(name, ...) or monitoringStatus()
    end)
end)
