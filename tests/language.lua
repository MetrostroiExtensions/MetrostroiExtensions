-- Run from the repository root with Lua 5.1+.
CLIENT, SERVER = true, false
unpack = unpack or table.unpack
function istable(x) return type(x) == "table" end
function isstring(x) return type(x) == "string" end
function isnumber(x) return type(x) == "number" end
function isfunction(x) return type(x) == "function" end
function table.Copy(t)
    local result = {}
    for k, v in pairs(t) do result[k] = istable(v) and table.Copy(v) or v end
    return result
end
function table.HasValue(t, value)
    for _, v in pairs(t) do if v == value then return true end end
    return false
end
function include(name) return dofile("lua/" .. name) end

local class = "gmod_subway_test"
local prefix = "Entities." .. class .. "."
local key = prefix .. "Spawner.Test.Field."
local button = prefix .. "Buttons.Main.A"
local field = {"Test.Field", "Raw", "List", {"Old", "New"}}
local map = {Main = {buttons = {{ID = "A"}, {ID = "B", tooltip = "B"}}}}
local ent = {Spawner = {field}, ButtonMap = map}
local wagon = {ButtonMapCopy = {Main = {buttons = {{ID = "B"}, {ID = "A", tooltip = "raw"}}}}}
local weapon = {ClassName = "test", PrintName = "Tool"}
local menus = {Weapon = {}, SpawnableEntities = {}}
local findCalls, reloads, changed = 0, 0, 0
scripted_ents = {GetList = function() return {[class] = true} end,
    GetStored = function() return {t = ent} end}
ents = {FindByClass = function() findCalls = findCalls + 1 return {wagon} end}
list = {GetForEdit = function(name) return menus[name] end}
weapons = {GetList = function() return {weapon} end, GetStored = function() return weapon end}
hook = {Add = function() end, Run = function(name)
    if name == "MEL.LanguageChanged" then changed = changed + 1 end
end}
concommand = {Add = function() end}
cvars = {RemoveChangeCallback = function() end}
function GetConVar() return {GetInt = function() return 1 end} end
function RunConsoleCommand() reloads = reloads + 1 end
Metrostroi = {ChoosedLang = "ru", Languages = {
    ru = {[key .. "Name"] = "RU", [key .. "Old"] = "old-ru", [key .. "2"] = "new-ru",
        [button] = "A-ru", ["Weapons.test.Name"] = "tool-ru", [prefix .. "Name"] = "train-ru"},
    en = {[key .. "Name"] = "EN", [key .. "Old"] = "old-en", [button] = "A-en"}
}}
include("metrostroi/cl_ext_language.lua")
-- Simulate the immediate stock cl_language pass before shared modules.
Metrostroi.CurrentLanguageTable = Metrostroi.Languages.ru
field[2], field[4][2], map.Main.buttons[1].tooltip = "RU", "new-ru", "A-ru"
MEL = {TrainClasses = {class}, EntTables = {[class] = ent},
    TrainFamilies = {["717_714_lvz"] = {}, ["717_714_mvm"] = {}},
    getEntTable = function() return ent end, GetEntclass = function(c) return c end}
include("metrostroi/extensions/helpers.lua")
include("metrostroi/extensions/spawner.lua")
include("metrostroi/extensions/language.lua")
local L = MEL.Language
L.Install()
MEL._LoadHelpers()
assert(ent.Spawner.Name == "train-ru" and ent.Spawner[1][4][2] == "new-ru")
assert(field[2] == "Raw" and field[4][2] == "New")
assert(MEL.GetMappingValue(class, "Test.Field", "Old") == 1)
assert(wagon.ButtonMapCopy.Main.buttons[2].tooltip == "A-ru")
assert(weapon.PrintName == "tool-ru")
local copy = table.Copy(map)
local named = {Name = "Test.Field", Type = "List", Translation = "Raw", Elements = {"Old", "New"}}
MEL.AddSpawnerField(class, named)
assert(named[1] == nil and MEL.GetSpawner(ent)[1] == named)
assert(ent.Spawner[1][1] == named.Name and ent.Spawner[1][3] == nil and #ent.Spawner[1] > 0)
assert(L.GetSpawnerFieldName(class, named) == "RU")
assert(L.GetSpawnerElementName(class, named, 1) == "old-ru")
findCalls, changed = 0, 0
Metrostroi.LoadLanguage("en", true)
assert(findCalls == 1 and changed == 1 and reloads == 1)
assert(weapon.PrintName == "Tool" and ent.Spawner.Name == nil)
assert(L.GetSpawnerElementName(class, named, 1) == "old-en")
assert(L.GetSpawnerElementName(class, named, 2) == "New")
assert(wagon.ButtonMapCopy.Main.buttons[2].tooltip == "A-en")
Metrostroi.LoadLanguage("ru")
Metrostroi.LoadLanguage(nil)
assert(L.GetCurrent() == "ru" and L.GetSpawnerFieldName(class, named) == "RU")
assert(named.Elements[1] == "Old" and named.Translation == "Raw")
assert(MEL.GetMappingValue(class, named.Name, "old-ru") == nil)
named.Elements = {"New", "Modern", "Old"}
MEL._LoadHelpers()
assert(MEL.GetMappingValue(class, named.Name, "Old") == 3)
assert(MEL.SpawnerFieldMappings[class][named.Name].list_elements_indexed[1] == "New")
Metrostroi.Languages.ru = {[key .. "Missing"] = "@[bad]"}
Metrostroi.LoadLanguage("ru")
L.ApplyButtons(class, {ButtonMap = copy})
assert(copy.Main.buttons[1].tooltip == nil and map.Main.buttons[1].tooltip == nil)
assert(wagon.ButtonMapCopy.Main.buttons[2].tooltip == "raw")
local warnings = {}
L.Validate(function(message) warnings[message] = true end)
assert(warnings["Unresolved reference: " .. key .. "Missing"])
assert(warnings["Unknown Spawner target: " .. key .. "Missing"])
assert(L.GetSpawnerFieldName(class, named) == "Raw")
local savedID = MEL.GetSpawnerElementID(class, named.Name, 3)
assert(savedID == "Old")
for i = 1, 3 do
    MEL._RestoreSpawnerFields()
    MEL.BuildingSpawner = true
    ent.Spawner = MEL.GetSpawner(ent)
    named.Elements = {"Old", "New"}
    MEL.AddSpawnerField(class, named)
    assert(MEL.GetMappingValue(class, named.Name, savedID) == 1)
    MEL._LoadHelpers()
    MEL.BuildingSpawner = false
    L.RefreshTrains()
    assert(#ent.Spawner == 1 and MEL.FindSpawnerField(class, named.Name) == named)
end
-- A skipped recipe must leave the original field in the translated menu.
MEL._RestoreSpawnerFields()
MEL.BuildingSpawner = true
MEL.RemoveSpawnerField(class, named.Name)
MEL.AddSpawnerField(class, {Name = "Custom", Type = "List", Elements = {"New"}})
MEL.BuildingSpawner = false
L.RefreshTrains()
assert(MEL.FindSpawnerField(class, "Custom") and not MEL.FindSpawnerField(class, named.Name))
MEL._RestoreSpawnerFields()
MEL._LoadHelpers()
L.RefreshTrains()
assert(#ent.Spawner == 1 and MEL.FindSpawnerField(class, named.Name) == named)
assert(not MEL.FindSpawnerField(class, "Custom"))
Metrostroi.LoadLanguage("missing")
assert(L.GetCurrent() == "ru")
local dynamic = {Name = "Dynamic", Elements = function() error("unexpected evaluation") end}
assert(L.GetSpawnerElementName(class, dynamic, 1, {"OK"}) == "OK")
MEL.RemoveSpawnerField(class, named.Name)
assert(not MEL.GetMappingValue(class, named.Name, "Old"))
assert(reloads == 1)
-- The server receives indices without loading the localization module.
CLIENT, SERVER = false, true
MEL.Language = nil
ent.Spawner = {}
MEL.AddSpawnerField(class, named)
MEL._LoadHelpers()
assert(MEL.GetSpawnerElementIndex(class, named.Name, savedID) == 1)
assert(MEL.GetSpawnerElementID(class, named.Name, 1) == savedID)
assert(MEL.GetSpawnerElementIndex(class, named.Name, "Modern") == nil)
-- AlsoBase writes into two lists. A later unrelated addition or replacement
-- must survive a reload, even when several recipes replaced the same field.
local custom = "gmod_subway_81-717_mvm_custom"
local base, original = {"SpawnMode"}, {"SeatType"}
ent.Spawner = {base}
MEL.EntTables[custom] = {Spawner = {original}}
MEL.TrainFamilies["717_714_mvm"] = {class}
MEL.BuildingSpawner = true
MEL.AddSpawnerField(class, {Name = "SeatType", AlsoBase = true})
MEL.AddSpawnerField(class, {Name = "SeatType", AlsoBase = true})
MEL.AddSpawnerField(class, {Name = "LampType"})
assert(ent.Spawner[1][1] == "SeatType" and ent.Spawner[2] == base)
MEL.BuildingSpawner = false
local menu = MEL.EntTables[custom].Spawner
local external = {Name = "LampType"}
menu[2], menu[3] = external, {"Other"}
MEL._RestoreSpawnerFields()
assert(#ent.Spawner == 1 and ent.Spawner[1] == base)
assert(#menu == 3 and menu[1] == original and menu[2] == external and menu[3][1] == "Other")
-- Stock reads positional arguments on both realms. Preserve false and zero.
local function onWagon() end
local function onChange() end
local examples = {
    {Name = "List", Type = "List", Elements = {"a", "b"}, Default = 2, ChangeCallback = onChange},
    {Name = "Bool", Type = "Boolean", Default = false, ChangeCallback = onChange},
    {Name = "Slider", Type = "Slider", Default = 0, Min = 0, Max = 1, Decimals = 2}
}
for i, option in ipairs(examples) do
    option.AlsoBase, option.WagonCallback = true, onWagon
    MEL.AddSpawnerField(class, option)
    local raw = ent.Spawner[i]
    assert(raw[1] == option.Name and raw[3] == option.Type and option[1] == nil)
    local positional = {}
    for k = 1, 8 do positional[k] = raw[k] end
    local restored = MEL.Helpers.SpawnerEnsureNamedFormat(positional)
    assert(restored.Default == option.Default and restored.WagonCallback == onWagon)
    assert(restored.ChangeCallback == option.ChangeCallback and restored.Decimals == option.Decimals)
    assert(restored.Min == option.Min and restored.Max == option.Max)
end
assert(ent.Spawner[1][4][2] == "b" and ent.Spawner[4] == base)
print("Language tests passed")
