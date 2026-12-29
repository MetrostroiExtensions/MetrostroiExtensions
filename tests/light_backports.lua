-- Local GMod server, no live wagons or global hooks modified.
-- lua_run RunString(file.Read("addons/MetrostroiExtensions/tests/light_backports.lua", "GAME"))
local backports = "default_fixes/beta_backport/"
local lvz = backports .. "717_lvz/717_lvz_lights"
local tisu = backports .. "718/718_new"

local function loadRecipe(path, server)
    local mel = {EntTables = {}, GetEntclass = function(ent) return ent.entclass end}
    local env = setmetatable({
        SERVER = server, CLIENT = not server, MEL = mel, Metrostroi = {},
        hook = {Add = function() end},
        SafeRemoveEntity = function(light) if light then light.removed = true end end
    }, {__index = _G})
    local function run(fileName)
        local chunk = assert(CompileFile(fileName), fileName)
        setfenv(chunk, env)
        chunk()
    end

    run("metrostroi/extensions/function_inject.lua")
    run("metrostroi/extensions/backports.lua")
    mel.DefineRecipe = function(_, class) env.RECIPE = {TrainType = class} end
    run("recipies/" .. path .. ".lua")
    local recipe = env.RECIPE
    if recipe.BackportPriority then
        env.Metrostroi.Version = 1537278078
        assert(not recipe:InjectNeeded())
        env.Metrostroi.Version = 1537278077
        assert(recipe:InjectNeeded())
    end
    local class = {entclass = recipe.TrainType}
    mel.EntTables[class.entclass] = class
    return mel, recipe, class, env
end

local function inject(mel, recipe, class)
    recipe:Inject(class)
    for name, hooks in pairs(mel.FunctionInjectStack[class.entclass] or {}) do
        class[name] = mel._BuildInject(assert(class[name], name), hooks)
    end
end

for _, path in ipairs({lvz, tisu}) do
    local mel, recipe, class = loadRecipe(path, true)
    local calls = 0
    local function setLightPower(wagon, id, power, brightness)
        assert(wagon.Lights[id], "missing Workshop descriptor")
        calls = calls + 1
        return power, brightness
    end

    mel.EntTables.gmod_subway_base = {SetLightPower = setLightPower}
    if path == tisu then
        function class:SetLightPower(...)
            self.calledClassMethod = true
            return setLightPower(self, ...)
        end
    end
    function class:GetClass() return self.entclass end
    function class:SetNW2Vector(key, value) self[key] = value end
    function class:UpdateLampsColors(r)
        for id = 11, 13 do
            self:SetLightPower(id, false)
            self.Lights[id][4] = Vector(r, id, 42)
        end
    end

    inject(mel, recipe, class)
    local wagon = setmetatable({Lights = {}}, {__index = class})
    local owned = path == lvz and {10} or {8, 9, 10, 11, 12, 13, 15, 16, 17, 18, 19, 20, 30, 31}
    for _, id in ipairs(owned) do
        wagon.Lights[id] = {}
        wagon:SetLightPower(id, false)
        wagon:SetLightPower(id, true, 0.6)
    end
    assert(calls == 0)
    local native = path == lvz and 30 or 3
    wagon.Lights[native] = {}
    local power, brightness = wagon:SetLightPower(native, true, 0.3)
    assert(calls == 1 and power and brightness == 0.3)
    if path == tisu then assert(wagon.calledClassMethod) end
    assert(mel.EntTables.gmod_subway_base.SetLightPower == setLightPower)

    if path == tisu then
        for _, r in ipairs({100, 240}) do
            wagon:UpdateLampsColors(r)
            for id = 11, 13 do assert(wagon["lampD" .. id] == Vector(r, id, 42)) end
        end
        wagon.lampD11 = nil
    else
        -- A wagon created by the old recipe can already have lost this slot.
        wagon.Lights[10] = nil
    end

    local cab, other = {}, {}
    wagon.GlowingLights = {[10] = cab, [native] = other}
    mel.InjectIntoSpawnedEnt = true
    recipe:Inject(wagon)
    recipe:Inject(wagon)
    assert(cab.removed and not wagon.GlowingLights[10] and not other.removed)
    if path == tisu then assert(wagon.lampD11 == Vector(240, 11, 42)) end
    wagon:SetLightPower(10, false)
    assert(calls == 1)
end

local function testSalon(name, version, serverLights)
    local lib, salon, wagon, env = loadRecipe("717_customization/salon_lamp_types/sv_salon_lamp_types", true)
    env.Metrostroi.Version = version
    lib.Helpers = {IsSPB = function(class) return class:sub(-4) == "_lvz" end}
    local definition = {glow = {count = 3}}
    local lamps = {head = definition, int = definition, light_color = Color(255, 163, 25)}
    lib.RecipeSpecific = {SalonLampList = {lamps}}
    function wagon:GetClass() return name end
    function wagon:GetNW2Int() return 1 end
    function wagon:SetNW2Vector(key, value) self[key] = value end
    function wagon:SetLightPower(id, on)
        assert(serverLights and not on)
        self.GlowingLights[id] = nil
    end

    wagon.Lights, wagon.GlowingLights = {}, {}
    salon:Inject(wagon, name)
    for id = 11, 13 do
        wagon.Lights[id] = {"dynamiclight", nil, nil, Vector(255, 245, 245)}
        wagon.GlowingLights[id] = true
    end
    for _, expected in ipairs({Vector(255, 163, 25), Vector(255, 255, 255)}) do
        wagon:UpdateLampsColors()
        for id = 11, 13 do
            assert(wagon["lampD" .. id] == expected)
            if serverLights then
                assert(not wagon.GlowingLights[id] and wagon.Lights[id][4] == expected)
                wagon.GlowingLights[id] = true
            else
                assert(wagon.GlowingLights[id] and wagon.Lights[id][4] == Vector(255, 245, 245))
            end
        end
        wagon:UpdateLampsColors()
        for id = 11, 13 do assert(wagon.GlowingLights[id], "unchanged light was switched off") end
        lamps.light_color = nil
    end
end
testSalon("gmod_subway_81-717_lvz", 1537278077, true)
testSalon("gmod_subway_81-714_lvz", 1537278077, true)
testSalon("gmod_subway_81-717_mvm", 1537278077, false)
testSalon("gmod_subway_81-717_lvz", 1537278078, false)

local mel, recipe, class = loadRecipe(lvz, false)
class.Lights = {}
function class:Think() end
inject(mel, recipe, class)
local cab = setmetatable({RenderClientEnts = true, Anims = {}}, {__index = class})
local power = {}
function cab:SetLightPower(id, on, strength)
    assert(self.Lights[id])
    power[id] = on and strength or 0
end
for _, kvr in ipairs({true, false}) do
    cab.KVR = kvr
    for a = 0, 1 do
        for b = 0, 1 do
            cab.Anims.lamps_cab1, cab.Anims.lamps_cab2 = {value = a}, {value = b}
            cab:Think()
            assert(math.abs(power[10] - (0.3 * a + 0.7 * b) ^ 1.5) < 1e-6)
            assert(power.Lamps_cab1 == (kvr and a or 0) and power.Lamps_cab2 == (kvr and b or 0))
            assert(power.Lamps2_cab1 == (kvr and 0 or a) and power.Lamps2_cab2 == (kvr and 0 or b))
        end
    end
end

local client, lights, train = loadRecipe(tisu, false)
inject(client, lights, train)
local existing = {Lights = train.Lights, LightsOverride = {[12] = {custom = true}}}
client._InitBackportLights(existing)
client._InitBackportLights(existing)
assert(existing.Sprites and existing.GlowingLights and existing.HiddenLamps and existing.LightBrightness)
assert(existing.LightsOverride[12].custom)
for _, id in ipairs({11, 13}) do
    assert(existing.LightsOverride[id] and existing.LightsOverride[id] ~= train.Lights[id])
end
print("MEL light backport tests passed")
