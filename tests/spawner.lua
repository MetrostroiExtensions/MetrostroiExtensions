-- Run from the MEL root with Lua 5.1+. No GMod, addons or user files needed.
function include(path) return dofile("lua/" .. path) end
function isstring(v) return type(v) == "string" end
function isnumber(v) return type(v) == "number" end
function isbool(v) return type(v) == "boolean" end
function istable(v) return type(v) == "table" end
function isfunction(v) return type(v) == "function" end
function math.Clamp(n, low, high) return math.max(low, math.min(high, n)) end
function math.Round(n, digits)
    local scale = 10 ^ (digits or 0)
    return math.floor(n * scale + 0.5) / scale
end
function table.Copy(source)
    local result = {}
    for k, v in pairs(source) do result[k] = istable(v) and table.Copy(v) or v end
    return result
end
MEL = {SpawnerConflicts = {}, _LogError = error}
include("metrostroi/extensions/helpers.lua")
local folder = "entities/gmod_train_spawner_ext/client/"
local Fields = include(folder .. "fields.lua")
local State = include(folder .. "state.lua")
local Wagons = include("entities/gmod_train_spawner_ext/wagons.lua")
local Conflicts = include(folder .. "conflicts.lua")
local Bindings = include(folder .. "bindings.lua")

local calls = 0
local named = {Name = "Cab", Type = "List", Elements = {"Random", "Blue", "Red"}, Section = "Cabine"}
local raw = {
    named, {}, {1},
    {"Enabled", "Enabled", "Boolean", true},
    {"Ratio", "Ratio", "Slider", 2, 0, 1, 0},
    {"Skin", "Skin", "List", function()
        calls = calls + 1
        return {key = "Localized", alt = "Alternative"}
    end},
    {Name = "Device", Type = "List", Section = "Cabine", Subsection = "Equipment", Elements = {"Yes", "None"}},
    {"SpawnMode", "Mode", "List", {"Full", "Cold"}},
    {"Count", "Count", "List", function() return {} end},
    head = "train", model = {"model.mdl"}
}
local fields = Fields.Build(raw)
assert(calls == 1 and #fields.order == 7)
assert(#fields.sections == 2 and fields.sections[1].name == "Default")
assert(fields.sections[2].children[2].name == "Equipment")
assert(named.Subsection == nil and raw[4].Section == nil)
local saved = {Cab = 2, Enabled = false, Ratio = 0, Skin = "key", SpawnMode = "Cold", Count = 5, Mystery = true}
local state = State.New("train", fields, 3, saved)
assert(state.options.Cab == "Blue" and state.options.SpawnMode == "Cold")
assert(state.options.Enabled == false and state.options.Ratio == 0 and state.options.Mystery == nil)
assert(fields.byName.Skin:ToData(state.options.Skin) == "key" and state.options.Count == nil)
state:Apply({Cab = "missing", Ratio = 1.1, Enabled = "false"})
assert(state.options.Cab == "Blue" and state.options.Enabled == false and state.options.Ratio == 1)
state:Apply({Ratio = 0.334})
assert(state.options.Ratio == 0.33)

-- A dependent list is filled through the raw control. All inputs are ready,
-- the callback sees the right panel, and initialization is not a second click.
local view = {Widgets = {}, Registry = {WagNum = {}}, Display = function() end,
    LayoutFields = function() end, ShowRestrictions = function() end}
for _, field in ipairs(fields.order) do
    local widget = {Control = {}, keys = field.keys}
    function widget:Reindex() return self.keys end
    function widget:GetValue() return self.keys[1] end
    view.Widgets[field.name] = widget
    view.Registry[field.name] = widget
end
local hits, toggles = 0, 0
named.ChangeCallback = function(control, panels)
    hits = hits + 1
    assert(control == panels.Cab.Control and panels.WagNum)
    panels.Count.keys = {1, 3, 5}
end
fields.byName.Enabled.option.ChangeCallback = function() toggles = toggles + 1 end
local bindings = Bindings.New(view, state)
bindings:Update(nil, saved, true)
assert(hits == 1 and toggles == 1 and state.options.Count == 5)
view:OnChange(fields.byName.Enabled, true)
view:OnChange(fields.byName.Enabled, true)
assert(toggles == 2 and state.options.Enabled)
view:OnChange(fields.byName.Cab, 3)
assert(hits == 2 and state.options.Cab == "Red")
assert(saved.Cab == 2 and saved.Enabled == false and calls == 1)

local rule = {type = "mutex", a = {field = "Device", values = {"Yes"}, fallback = "None"},
    b = {field = "Cab", values = {"Blue"}, fallback = "Red"}}
local values = {Device = "Yes", Cab = "Blue", Enabled = false}
local first = Conflicts.Resolve(fields, values, {rule})
local last = Conflicts.Resolve(fields, values, {rule}, "Cab")
assert(first.values.Device == "Yes" and first.values.Cab == "Red")
assert(last.values.Device == "None" and last.values.Cab == "Blue")
assert(values.Device == "Yes" and values.Cab == "Blue" and first.options.Cab.Blue.source == "Device")
local disable = {type = "forbid", when = {field = "Enabled", predicate = function(value, get)
    return value == false and get("Device") == "Yes"
end}, target = {field = "Cab", disableField = true}}
assert(Conflicts.Resolve(fields, values, {disable}).disabled.Cab)
local broken = {type = "forbid", when = {field = "Cab", predicate = function() error("broken") end}}
local partial = Conflicts.Resolve(fields, values, {broken, disable})
assert(partial.warning and partial.disabled.Cab and not partial.problem)
local all = {type = "forbid", when = {field = "Device", notValues = {"None"}},
    target = {field = "Cab", values = {"Red", "Blue", "Random"}}}
assert(Conflicts.Resolve(fields, values, {all}).problem)
assert(not Conflicts.Resolve(fields, {Cab = "Blue"}, {all}).problem)
local function forbid(from, to)
    return {type = "forbid", when = {field = "Cab", values = {from}},
        target = {field = "Cab", values = {from}, fallback = to}}
end
assert(Conflicts.Resolve(fields, values, {forbid("Blue", "Red"), forbid("Red", "Blue")}).problem)

-- Four overlapping LVZ rules. The specific fallback must follow the actual
-- forbidden value for every order of registration, including preset restores.
local liveries = {"Random", "Blue", "Gray", "YellowOld", "YellowMPL", "YellowFPL"}
local lvz = Fields.Build({{"Pult", "", "List", liveries}})
local function restrict(source, triggers, colors, fallback)
    return {type = "forbid", when = {field = source, values = triggers},
        target = {field = "Pult", values = colors, fallback = fallback}}
end
local rules = {
    restrict("Wagon", {"KVR"}, {"Blue", "Gray", "YellowOld"}, "Random"),
    restrict("Wagon", {"717"}, {"YellowMPL", "YellowFPL"}, "Random"),
    restrict("Line", {2}, {"YellowFPL"}, "YellowMPL"),
    restrict("Line", {4, 5}, {"YellowMPL"}, "YellowFPL")
}
local count = 0
local function permutations(i, check)
    if i > #rules then check() return end
    for j = i, #rules do
        rules[i], rules[j] = rules[j], rules[i]
        permutations(i + 1, check)
        rules[i], rules[j] = rules[j], rules[i]
    end
end
for _, wagon in ipairs({"Random", "717", "KVR"}) do
    for _, line in ipairs({2, 4, 5}) do
        for _, color in ipairs(liveries) do
            local selected = {Wagon = wagon, Line = line, Pult = color}
            local expect = color
            local yellow = color == "YellowMPL" or color == "YellowFPL"
            if wagon == "717" and yellow or wagon == "KVR" and not yellow then
                expect = "Random"
            elseif yellow then
                expect = line == 2 and "YellowMPL" or "YellowFPL"
            end
            permutations(1, function()
                local result = Conflicts.Resolve(lvz, selected, rules)
                assert(not result.problem and result.values.Pult == expect)
                count = count + 1
            end)
        end
    end
end
assert(count == 1296)

local train = {WagNumTable = {3, 6, 8}}
assert(Wagons.Count(Wagons.Limits(train, 8), 5) == 3)
assert(Wagons.Count(Wagons.Limits(train, 7), 8) == 6)
assert(Wagons.Limits(train, 2).unavailable and Wagons.Limits({}, 0).unavailable)
assert(Wagons.Count(Wagons.Limits({}, 1), 8) == 1)
assert(Wagons.Count(Wagons.Limits({}, 8), 1) == 1)
local limits = Wagons.Limits({}, 3)
local minimum = {WagNum = 2, wagonCount = 1}
assert(Wagons.AfterRestriction(limits, 1, minimum, 3) == 2)
assert(not Wagons.AfterRestriction(limits, 1, minimum, 1))
assert(Wagons.AfterRestriction(limits, 2, minimum, 3) == 1)
assert(not Wagons.AfterRestriction(limits, 1, {WagNum = 4}, 12))
assert(not Wagons.AfterRestriction(limits, 1, {WagNum = 1.5}, 3))
assert(not Wagons.AfterRestriction(Wagons.Limits(train, 8), 3, {WagNum = 5}, 8))
local Transport = include(folder .. "transport.lua")
local utils = include("entities/gmod_train_spawner_ext/utils.lua")
local sparse = {[1] = raw[4], [4] = "invalid", [8] = named, [10] = raw[5]}
assert(Fields.Build(sparse).order[3].name == "Ratio")
assert(utils.copySettings({Train = "train", WagNum = 1, Ratio = 0}, sparse).options.Ratio == 0)
local packet = Transport.Encode(state)
assert(packet.Train == "train" and packet.entityClass == "train" and packet.WagNum == 3 and packet.wagonCount == 3)
assert(packet.options.SpawnMode == 2 and packet.options.Cab == 3 and packet.options.Skin == "key")
assert(packet.options.Enabled == true and packet.options.Count == 5 and not packet["$schema"])
local decoded = Transport.Decode(fields, packet)
for name, value in pairs(state.options) do assert(decoded[name] == value) end
local flat = {Train = "train", WagNum = 6, Skin = "alt", Enabled = false, Cab = 2, SpawnMode = 1, Ratio = 0}
local copy = utils.copySettings(flat, raw)
assert(copy.wagonCount == 6 and copy.WagNum == 6 and copy.options.Cab == 2 and copy.options.Enabled == false)
assert(copy.options.Ratio == 0 and copy.options.Skin == "alt" and copy.options.Train == nil)
assert(utils.copySettings(copy, raw).options.Cab == 2)
local wagon = utils.wagonSettings(copy)
assert(wagon.Cab == 2 and wagon.options.Cab == 2 and wagon.Enabled == false and copy.Cab == nil)
wagon.Cab, wagon.WagNum = 1, 4
assert(utils.copySettings(wagon, raw).options.Cab == 1 and utils.copySettings(wagon, raw).wagonCount == 4)
copy.options.Cab = 3
assert(wagon.options.Cab == 2 and copy.wagonCount == 6)
assert(flat.Cab == 2 and not flat.options and not flat.wagonCount)
assert(not utils.copySettings({Train = "train", wagonCount = 1.5}, raw))
assert(not utils.copySettings({Train = "train", wagonCount = 2, options = false}, raw))
-- Both entities register before InitPostEntity. Reinstallation must never
-- capture our own receiver as stock or touch either original data channel.
local callbacks = {}
hook = {Add = function(event, _, fn) callbacks[event] = fn end}
cvars = {AddChangeCallback = function() end}
local option = {}
function option:GetBool() return self.value end
function option:SetBool(value) self.value = value end
function option:GetName() return self.name end
function CreateClientConVar(name, default, archive, userinfo)
    assert(name == "metrostroi_ext_use_stock_spawner" and default == "0" and archive and not userinfo)
    option.name = name
    return option
end
net = {Receivers = {}}
function net.Receive(name, cb) net.Receivers[name:lower()] = cb end
local function untouched() error("unrelated receiver was called") end
net.Receive("MetrostroiMaxWagons", untouched)
net.Receive("train_spawner_open", untouched)
local open, stock = 0, 0
local function original(length, player)
    assert(length == 7 and player == "player")
    stock = stock + 1
    return "stock"
end
local function extended() open = open + 1 return "MEL" end
local Menu = include(folder .. "menu.lua")
-- An older cl_init.lua still calls Bind after a partial Lua refresh.
function IsValid(panel) return panel ~= nil end
local frame = {Presets = {}}
Menu.Bind(frame)
assert(frame.Presets.Stock == nil)
local button = {visible = true}
function button:SetVisible(visible) self.visible = visible end
frame.Presets.Stock = button
Menu.Bind(frame)
assert(not button.visible)

local function receive() return net.Receivers.metrostroitrainspawner(7, "player") end
for _, stockFirst in ipairs({true, false}) do
    option:SetBool(false)
    net.Receivers.metrostroitrainspawner = nil
    if stockFirst then net.Receive("MetrostroiTrainSpawner", original) end
    Menu.Install(extended)
    if not stockFirst then net.Receive("MetrostroiTrainSpawner", original) end
    callbacks.InitPostEntity()
    assert(receive() == "MEL")
    option:SetBool(true)
    assert(receive() == "stock")
    Menu.Install(extended)
    callbacks.OnReloaded()
    callbacks.OnReloaded()
    assert(receive() == "stock" and MEL._SpawnerMenu.stock == original)
    assert(net.Receivers.metrostroimaxwagons == untouched and net.Receivers.train_spawner_open == untouched)
end
assert(open == 2 and stock == 4)
local checkboxes = 0
Metrostroi = {GetPhrase = function(key) return key end}
spawnmenu = {AddToolMenuOption = function(tab, category, _, title, _, _, build)
    assert(tab == "Utilities" and category == "Metrostroi" and title == "MEL")
    build({CheckBox = function(_, label, name)
        assert(label == "Spawner.UseStock" and name == option:GetName())
        checkboxes = checkboxes + 1
    end})
end}
callbacks.PopulateToolMenu()
assert(checkboxes == 1)
net.Receivers.metrostroitrainspawner = nil
callbacks.OnReloaded()
assert(receive() == "MEL" and not MEL._SpawnerMenu.stock)

-- A completely restricted list must not be repopulated from the fallback.
local Trains = include(folder .. "trains.lua")
local registered = {a = {Spawner = {}}, b = {Spawner = {}}, c = {}}
local snapshots = 0
list = {Get = function()
    snapshots = snapshots + 1
    return {a = {PrintName = "A"}, b = {PrintName = "B"}, c = {}}
end}
scripted_ents = {GetStored = function(class) return {t = registered[class]} end}
MEL.getEntTable = function(class) return registered[class] end
MEL.TrainClasses = {"a", "a"}
hook.Run = function(event, class)
    assert(event == "Metrostroi.Spawner.RestrictTypeOnClient")
    return class == "a"
end
assert(#Trains.List() == 0 and snapshots == 1)
MEL.TrainClasses = {}
local fallback = Trains.List()
assert(snapshots == 2 and #fallback == 1 and fallback[1].class == "b" and fallback[1].title == "B")
print("Spawner fields, callbacks, conflicts, wagon limits, transport and menu passed")
