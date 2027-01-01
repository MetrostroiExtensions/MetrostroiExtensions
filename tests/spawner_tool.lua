-- Local GMod server with MEL. Compile a private tool with simulated net,
-- player and limit hooks. No live tools, convars or entities are modified.
-- lua_run RunString(file.Read("addons/MetrostroiExtensions/tests/spawner_tool.lua", "GAME"))
local tool, owner = {}, {}
local received, incoming, sent, limit, restrict
local opened, spawned, hookCalls = 0, 0, 0
local maximum, total, owned = 8, 0, 0
local train = {ClassName = "train", Spawner = {
    {"Color", "Color", "List", {"Blue", "Green"}},
    {"Enabled", "Enabled", "Boolean", true},
    {Name = "Dirt", Type = "Slider", Min = 0, Max = 1, Decimals = 2,
        WagonCallback = function(ent, value, rotated, index, count, single)
            ent.dirt, ent.rotated, ent.index, ent.count, ent.single = value, rotated, index, count, single
        end}
}}
function tool:GetOwner() return owner end
function owner:GetTool(name) assert(name == "train_spawner_ext") return tool end
function owner:LimitHit(kind) limit = kind end
function owner:ConCommand(cmd) assert(cmd == "gmod_tool train_spawner_ext") end
function owner:SelectWeapon(name) assert(name == "gmod_tool") end
local function checkChannel(name) assert(name == "train_spawner_open_ext") end
local function spawnFunction(_, ply) assert(ply == owner) opened = opened + 1 end
local env = setmetatable({
    TOOL = tool, SERVER = true, CLIENT = false,
    IsValid = function(ent) return ent and ent.valid end,
    scripted_ents = {
        Get = function(class) if class == train.ClassName then return train end end,
        GetStored = function(class)
            assert(class == "gmod_train_spawner_ext")
            return {t = {SpawnFunction = spawnFunction}}
        end
    },
    util = {AddNetworkString = checkChannel},
    net = {
        Receive = function(name, fn) checkChannel(name) received = fn end,
        ReadTable = function() return incoming end,
        Start = checkChannel,
        WriteTable = function(packet) sent = packet end,
        Send = function(ply) assert(ply == owner) end
    },
    GetConVar = function(name)
        local limits = {metrostroi_maxwagons = maximum, metrostroi_maxtrains_onplayer = 1, metrostroi_maxtrains = 2}
        return {GetInt = function() return assert(limits[name]) end}
    end,
    Metrostroi = {
        TrainCountOnPlayer = function(ply) assert(ply == owner) return owned end,
        TrainCount = function() return total end
    },
    hook = {Run = function(name, ply, settings)
        assert(name == "MetrostroiSpawnerRestrict" and ply == owner and settings == tool.Settings)
        assert(settings.WagNum == settings.wagonCount)
        hookCalls = hookCalls + 1
        if restrict then return restrict(settings) end
    end}
}, {__index = _G})
setfenv(assert(CompileFile("weapons/gmod_tool/stools/train_spawner_ext.lua")), env)()
function tool:SpawnWagon() spawned = spawned + 1 end

incoming = {Train = "unknown", WagNum = 2}
received(0, owner)
assert(not tool.AllowSpawn)
incoming = {Train = "train", wagonCount = 1, options = {Color = 2, Enabled = false, Dirt = 0}}
received(0, owner)
assert(tool.AllowSpawn and tool.Train == train and tool.Settings.options ~= incoming.options)
assert(tool.Settings.WagNum == 1 and tool.Settings.options.Enabled == false)
-- Metrostroi Advanced raises the minimum through the stock field.
restrict = function(settings) settings.WagNum = 2 end
tool:LeftClick({})
assert(spawned == 1 and hookCalls == 1 and tool.Settings.WagNum == 2 and tool.Settings.wagonCount == 2)
local wagon = {valid = true}
function wagon:SetNW2Bool(name, value) self[name] = value end
function wagon:SetNW2Int(name, value) self[name] = value end
tool:setOptions(wagon, true, 1, true)
assert(wagon.Color == 2 and wagon.Enabled == false and wagon.dirt == 0)
assert(wagon.rotated and wagon.index == 1 and wagon.count == 2 and wagon.single)

-- Check both remaining quotas again if a hook increases the requested count.
restrict = function(settings) settings.WagNum = 4 end
owned = 5
tool:LeftClick({})
assert(limit == "train_limit" and spawned == 1 and tool.Settings.WagNum == 2)
limit, owned, total = nil, 0, 13
tool:LeftClick({})
assert(limit == "train_limit" and spawned == 1)
total, restrict = 0, function() return true end
tool:LeftClick({})
assert(limit == "spawner_restrict" and spawned == 1)

-- A length selected before a server limit change must still be legal.
train.Spawner.WagNumTable = {3, 6, 8}
maximum, restrict = 7, nil
incoming.wagonCount = 8
received(0, owner)
tool:LeftClick({})
assert(spawned == 2 and tool.Settings.WagNum == 6 and tool.Settings.wagonCount == 6)
maximum = 2
tool:LeftClick({})
assert(spawned == 2 and limit == "train_limit")

-- Stock -> MEL reload opens from the copy packet exactly once. Reload on
-- empty space goes through the normal menu entry without creating an entity.
wagon._Settings = {Train = "train", WagNum = 3, Color = 1, Enabled = false, Dirt = 0}
tool:Reload({Entity = wagon})
assert(opened == 0 and sent.Train == "train" and sent.wagonCount == 3 and sent.options.Color == 1)
assert(sent.options.Enabled == false and sent.options.Dirt == 0 and not wagon._Settings.options)
sent = nil
tool:Reload({})
assert(opened == 1 and sent == nil)
print("Spawner server tool, limits and copy tests passed")
