-- Run from the MEL repository root with Lua 5.1+.
local path = "lua/recipies/717_customization/salon_lamp_types/"
local head, trailer = "gmod_subway_81-717_mvm", "gmod_subway_81-714_lvz"
local now, rolls = 1, 0
local function noop() end
local function profile(n, m)
    return {head = {glow = {count = n}}, int = {glow = {count = m}}, emergency_Ip = 2}
end
local function smooth(wagon, key, state, color)
    wagon.shown[key] = {state, color}
end

function CurTime() return now end
function Vector(x, y, z) return {x = x, y = y, z = z} end
function Color(r, g, b) return {r = r, g = g, b = b} end
color_white = Color(255, 255, 255)
function IsValid(model) return model ~= nil end
function istable(v) return type(v) == "table" end
function math.Rand()
    rolls = rolls + 1
    return 0.5
end

Metrostroi = {Version = 1537278077}
MEL = {
    RecipeSpecific = {SalonLampList = {profile(3, 4), profile(1, 1), profile(3, 4)}},
    Helpers = {Is717 = function(class) return class == head end, IsSPB = function() return false end},
    EntTables = {gmod_subway_base = {ShowHideSmooth = smooth}},
    DefineRecipe = function() RECIPE = {} end,
    LogErrorFactory = function() return error end,
    InjectIntoServerFunction = function(ent, method, fn) ent[method] = fn end,
    InjectIntoClientFunction = function(ent, method, fn) ent[method] = fn end,
    AddToModelPrecacheTable = noop, NewClientProp = noop, DeleteClientProp = noop
}

local function car(class)
    local w = {
        profile = 1, writes = 0, flags = {}, colors = {}, shown = {}, ClientEnts = {},
        _NetData = {}, Panel = {MainLights = 0, EmergencyLights = 0},
        SalonLamps = {broken = {[3] = true}}, ShowHideSmooth = smooth
    }
    function w:GetClass() return class end
    function w:GetNW2Int() return self.profile end
    function w:GetNW2Bool(key, default)
        if self.flags[key] == nil then return default end
        return self.flags[key]
    end
    function w:SetPackedBool(key, value)
        if key:find("SalonLampEnabled", 1, true) then self.writes = self.writes + 1 end
        self.flags[key] = value
    end
    function w:GetNW2Vector(key) return self.colors[key] or Vector(0, 0, 0) end
    function w:Animate(_, value) return self.fade or value end
    function w:ShowHide(key, visible) self.shown[key] = visible end
    w.GetPackedBool = w.GetNW2Bool
    RECIPE:Inject(w, class)
    return w
end

dofile(path .. "sv_salon_lamp_types.lua")
local a, b = car(head), car(trailer)
a:Think()
b:Think()
assert(a.writes == 3 and b.writes == 4 and a.flags.SalonLampEnabled1 == false)
a:Think()
assert(a.writes == 3)
a.flags.SalonLampEnabled1 = true
a:Think()
assert(a.writes == 4 and a.flags.SalonLampEnabled1 == false)
a.Panel.MainLights = 1
a:Think()
now = 1.5
a:Think()
assert(rolls == 4 and a.writes == 4)
now = 1.51
a:Think()
assert(a.flags.SalonLampEnabled1 and a.flags.SalonLampEnabled2 and not a.flags.SalonLampEnabled3)
assert(a.writes == 6 and rolls == 4)
a.Panel.MainLights, a.Panel.EmergencyLights = 0, 1
a:Think()
assert(a.writes == 7 and a.flags.SalonLampEnabled1 and not a.flags.SalonLampEnabled2)
a._NetData = {}
a:Think()
assert(a.writes == 10)
a.SalonLamps = {broken = {}}
a:Think()
assert(a.writes == 13)
a.profile = 2
a:Think()
assert(a.writes == 13)
a.profile = 3
a:Think()
assert(a.writes == 16)
-- Refresh the handler without recreating the wagon or the profile table.
dofile(path .. "sv_salon_lamp_types.lua")
RECIPE:Inject(a, head)
a:Think()
assert(a.writes == 16)

dofile(path .. "cl_salon_lamp_types.lua")
local first, second = car(head), car(trailer)
local glow = "salon_lamps_glow1"
first:Think()
assert(first.shown[glow][1] == 0 and first.shown[glow][2] and not first.shown.salon_lamps_glow4)
first.flags.SalonLampEnabled1 = true
first:Think()
assert(first.shown[glow][2].r == 0)
first.colors.SalonLampColor1 = Vector(90, 45, 15)
first:Think()
local color = first.shown[glow][2]
first:Think()
assert(color.r == 90 and first.shown[glow][2] == color)
second.flags.SalonLampEnabled1 = true
second:Think()
assert(second.shown.salon_lamps_glow4 and second.shown[glow][2].r == 0)
first.fade = 0.25
first.flags.SalonLampEnabled1 = false
first.colors.SalonLampColor1.x = 33
first:Think()
assert(first.shown[glow][2].r == 33 and first.shown[glow][1] == 0.25)
first.fade, first.ClientEnts[glow] = 0, {}
first:Think()
assert(first.shown[glow][2].r == 33)
first.ClientEnts[glow] = nil
first.ShowHideSmooth = function(w, key, state, c)
    if key == glow then
        assert(c.r == 33)
        c.r = 0
    end
end
first:Think()
first:Think()
first.profile, first.flags.EmergencyLights, first.flags.MainLights = 2, true, false
first:Think()
assert(first.shown[glow] == true and first.shown.salon_lamps_glow2 == false)
print("Salon lamp tests passed")
