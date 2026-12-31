-- Run from the MEL repository root with Lua.
CLIENT = true
function isnumber(v) return type(v) == "number" end
function isfunction(v) return type(v) == "function" end
function isstring(v) return type(v) == "string" end
function istable(v) return type(v) == "table" end
function IsValid(v) return v and not v.removed end
function isentity(v) return v.entity end
function include(path) return dofile("lua/" .. path) end
function table.HasValue() return false end

MEL = {
    Return = "MEL_RETURN",
    TrainFamilies = {},
    GetEntclass = function(ent) return ent.entclass or ent end,
    _LogError = error
}
include("metrostroi/extensions/clientprop_callbacks.lua")
include("metrostroi/extensions/clientprops.lua")
include("metrostroi/extensions/spawner.lua")

local wagon = {
    entclass = "test", entity = true, ClientProps = {}, ClientEnts = {},
    Hidden = {override = {}, anim = {}},
    RemoveCSEnt = function(self, name) self.ClientEnts[name] = nil end,
    SpawnCSEnt = function(self, name) self.ClientEnts[name] = {} return true end
}
MEL._OverrideShowHide(wagon)
-- ShowHideSmooth can start at zero before the model has ever been spawned.
-- On the first positive frame it clears Hidden.anim and calls ShowHide.
wagon.SmoothHide = {lamp = 0.1}
wagon.Hidden.anim.lamp = false
assert(wagon:ShowHide("lamp", true) and wagon.ClientEnts.lamp)
assert(not wagon:ShowHide("lamp", true))
-- A failed distance check must not trigger another spawn attempt every frame.
local spawn, attempts = wagon.SpawnCSEnt, 0
wagon.SpawnCSEnt = function() attempts = attempts + 1 return false end
wagon.SmoothHide.distant = 1
wagon.Hidden.anim.distant = false
wagon:ShowHide("distant", true)
wagon:ShowHide("distant", true)
assert(attempts == 1)
wagon.SpawnCSEnt = spawn
local prop = {
    SetLocalPos = function(self, pos) self.pos = pos end,
    SetLocalAngles = function(self, ang) self.ang = ang end
}
MEL.NewClientProp(wagon, "item", {
    callback = function(_, cent) cent.ang = 30 end,
    hideif = function(w) return w.disabled end
})
MEL.UpdatePosition(wagon, "item", 42, "variant")
MEL.UpdateRotation(wagon, "item", function(w) return w.rotation end)
wagon.ClientProps.item.callback(wagon, prop)
assert(prop.pos == 42 and prop.ang == 30)
assert(MEL.ClientPropsToReload.test.variant[1] == "item")
MEL.MarkClientPropForReload(wagon, {"item", "other", "item"}, {"variant", "second"})
for _, list in pairs(MEL.ClientPropsToReload.test) do
    assert(#list == 2 and list[1] == "item" and list[2] == "other")
end
MEL.ClientPropsToReload = {}
MEL.MarkClientPropForReload(wagon, "item", "variant")
assert(#MEL.ClientPropsToReload.test.variant == 1)
wagon.rotation = 90
wagon.ClientProps.item.callback(wagon, prop)
assert(prop.ang == 90)

local function refresh(disabled)
    wagon.disabled = disabled
    MEL._RefreshClientPropVisibility(wagon, MEL.ClientPropHideRules.test)
end
wagon.ClientEnts.item = prop
MEL.HideClientProp(wagon, "permanent")
refresh(true)
assert(wagon.Hidden.item and wagon.Hidden.permanent and not wagon.ClientEnts.item)
wagon:ShowHide("item", true, true)
assert(wagon.Hidden.item and not wagon.ClientEnts.item)
refresh(false)
assert(not wagon.Hidden.item and wagon.Hidden.permanent)
refresh(true)
wagon:ShowHide("item", false)
refresh(false)
assert(wagon.Hidden.item)
wagon:ShowHide("item", true)
refresh(true)
wagon.Hidden.override.item = true
refresh(false)
assert(wagon.Hidden.item)
wagon.Hidden.override.item = false
wagon:ShowHide("item", true, true)
assert(not wagon.Hidden.item and wagon.ClientEnts.item)
MEL._ResetClientPropVisibility(wagon)
assert(not wagon.Hidden.permanent and not wagon.Hidden.mel)
MEL.NewClientProp(wagon, "item", {})
refresh(true)
assert(not wagon.Hidden.item)
MEL.DeleteClientProp(wagon, "item")
assert(not wagon.ClientProps.item)

local writes = 0
local function write(_, bone, value)
    assert(bone == 0 and value == 12)
    writes = writes + 1
end
prop.GetModel = function(self) return self.model end
prop.GetBoneCount = function() return 1 end
prop.LookupBone = function(_, name) if name == "root" then return 0 end end
prop.ManipulateBoneAngles = write
prop.ManipulateBonePosition = write
prop.ManipulateBoneScale = write
MEL.AnimateBoneAngles(prop, "root", 12)
MEL.AnimateBoneAngles(prop, 0, 12)
MEL.AnimateBoneAngles(prop, "missing", 12)
MEL.AnimateBoneAngles(prop, 1, 12)
MEL.AnimateBonePosition(prop, 0, 12)
MEL.AnimateBoneScale(prop, 0, 12)
assert(writes == 3)
prop.model = "replacement"
MEL.AnimateBoneAngles(prop, 0, 12)
assert(writes == 4)

MEL.RandomFields.head = {BodyType = true}
wagon.GetNW2Int = function() return 2 end
MEL.GetSpawnerElementIndex = function(class, field, id)
    if class == "head" and field == "BodyType" and id == "Late" then return 3 end
end
assert(MEL.IsSpawnerSelected(wagon, "BodyType", "Late", "head"))
assert(not MEL.IsSpawnerSelected(wagon, "BodyType", "Late"))

local mvm = "gmod_subway_81-717_mvm_custom"
local lvz = "gmod_subway_81-717_lvz_custom"
local expected = "head"
MEL.GetSpawnerElementIndex = function(class)
    assert(class == expected)
    return 3
end
-- Families can be edited in place by another recipe. The field offset
-- always comes from the source car, even when the spawner is redirected.
assert(MEL.IsSpawnerSelected(wagon, "BodyType", "Late", "head"))
MEL.TrainFamilies["717_714_mvm"] = {"head"}
expected = mvm
assert(MEL.IsSpawnerSelected(wagon, "BodyType", "Late", "head"))
MEL.TrainFamilies["717_714_mvm"][1] = "other"
MEL.TrainFamilies["717_714_lvz"] = {"head"}
expected = lvz
assert(MEL.IsSpawnerSelected(wagon, "BodyType", "Late", "head"))
MEL.TrainFamilies["717_714_mvm"][1] = "head"
expected = mvm
assert(MEL.IsSpawnerSelected(wagon, "BodyType", "Late", "head"))
MEL.TrainFamilies["717_714_lvz"][2] = mvm
expected = lvz
assert(MEL.IsSpawnerSelected(wagon, "BodyType", "Late", "head"))
MEL.TrainFamilies["717_714_mvm"] = {}
MEL.TrainFamilies["717_714_lvz"] = {}
expected = "head"
assert(MEL.IsSpawnerSelected(wagon, "BodyType", "Late", "head"))
MEL.GetRealSpawnerValue = function(ent, field, source)
    assert(ent == wagon and field == "BodyType" and source == "head")
    return 2
end
assert(not MEL.IsSpawnerSelected(wagon, "BodyType", "Late", "head"))

-- A blocked animation still runs dynamic MEL rules, can restore a model
-- after a respawn and can start moving on the very next call.
local function settledAnimation()
    local now, rules, values, poses = 0, 0, 0, {}
    function RealTime() return now end
    function FrameTime() return 0.125 end
    local train = {
        entclass = "cab", entity = true, Anims = {}, ClientEnts = {},
        Hidden = {anim = {}}, target = 0.5
    }
    MEL._OverrideAnimate(train)
    local function pose(_, key, value)
        assert(key == "position")
        poses[#poses + 1] = value
    end
    MEL.AnimateOverrides.cab = {lever = function(ent)
        assert(ent == train)
        rules = rules + 1
        return {2, 6, 2, false}
    end}
    MEL.AnimateValueOverrides.cab = {lever = function(ent)
        values = values + 1
        return ent.target
    end}
    local function update() return train:Animate("lever", 0, 0, 1, 1, false) end
    train.ClientEnts.lever = {SetPoseParameter = pose}
    assert(update() == 4 and poses[1] == 4)
    local state = train.Anims.lever
    assert(state.block and update() == 4 and #poses == 1 and rules == 2 and values == 2)
    state.reload = true
    train.ClientEnts.lever.removed = true
    assert(update() == 4 and state.reload and #poses == 1)
    train.ClientEnts.lever = {SetPoseParameter = pose}
    assert(update() == 4 and not state.reload and poses[2] == 4)
    train.target = 1
    train.Hidden.anim.lever = true
    assert(update() == 0 and state.block)
    train.Hidden.anim.lever = false
    state.Ignore = 1
    assert(update() == 4 and #poses == 2)
    now = 1
    assert(update() == 5 and not state.Ignore and not state.block)
    assert(update() == 6 and state.block and poses[4] == 6)
    -- Replace the table and switch a class definition in place. Both
    -- changes must be seen without recreating the function.
    MEL.AnimateValueOverrides.cab = {lever = function() return 0 end}
    assert(update() == 5 and values == 8 and rules == 9)
    train.entclass = "other"
    assert(update() == 0.625 and values == 8 and rules == 9)
    train.Anims = nil
    assert(update() == nil)
end
settledAnimation()
print("Client prop rule tests passed")
