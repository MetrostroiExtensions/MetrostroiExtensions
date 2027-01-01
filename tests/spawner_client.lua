-- Local GMod client with MEL loaded. Uses real VGUI and JSON, no player data,
-- network messages, live trains, global registration or saved settings.
-- lua_run_cl RunString(file.Read("addons/MetrostroiExtensions/tests/spawner_client.lua", "GAME"))
assert(CLIENT and MEL and MEL.Language)
local root = "entities/gmod_train_spawner_ext/client/"
local Fields = include(root .. "fields.lua")
local State = include(root .. "state.lua")
local Bindings = include(root .. "bindings.lua")
local Transport = include(root .. "transport.lua")

local function testControls(parent)
    local view = parent:Add("ExtSpawnerOptionsPanel")
    local sidebar = parent:Add("ExtSpawnerSidebar")
    local locale = "first"
    local class = "mel_test_spawner"
    local fields = Fields.Build({
        {"Skin", "Skin", "List", {"Default", "Custom"}, 1, nil, function(control, panels)
            if control:GetSelectedID() == 2 then panels[panels.Color.ID](2, true) end
        end},
        {"Color", "Color", "List", {"Blue", "Green"}},
        {"Type", "Type", "List", {"A", "B"}, 1, nil, function(control, panels)
            -- A stock addon may install the handler after the initial slider
            -- value was set, and refill a dependent DComboBox directly.
            panels.WagNum.OnValueChanged = function(slider)
                local combo = panels.Cars.ComboBox
                combo:Clear()
                for i = 1, slider:GetValue() do combo:AddChoice(tostring(i), i, i == 1) end
            end
            if control:GetSelectedID() == 2 then panels.WagNum:ValueChanged(panels.WagNum:GetValue()) end
        end},
        {"Cars", "Intermediate cars", "List", function() return {} end},
        {"Enabled", "Enabled", "Boolean", true},
        {"Dirt", "Dirt", "Slider", 2, 0, 1, 0.75},
        {"SpawnMode", "Mode", "List", function() return {cold = locale, hot = "Full"} end}
    })
    local packet = {options = {Color = 1, Skin = 2, Cars = 3, Dirt = 0, Enabled = false, SpawnMode = "cold"}}
    local requested = Transport.Decode(fields, packet)
    local state = State.New(class, fields, 3, requested)
    view:Build(class, fields, sidebar)
    sidebar:SetWagons({min = 1, max = 8}, 3)
    local bindings = Bindings.New(view, state)
    sidebar.OnWagonCount = function(_, count)
        if count == state.wagonCount then return end
        state.wagonCount = count
        bindings:Update("WagNum")
    end
    bindings:Update(nil, requested, true)
    local widgets = view.Widgets
    assert(widgets.Cars:IsVisible() and widgets.Cars:GetValue() == 3 and state.options.Cars == 3)
    assert(widgets.Color:GetValue() == 2 and state.options.Color == "Green" and widgets.Color.IsFieldDisabled)
    assert(not widgets.Enabled:GetChecked() and widgets.Dirt:GetValue() == 0)
    assert(view.Registry.SpawnMode == sidebar.Mode.ComboBox and view.Registry.WagNum == sidebar.WagNum)
    assert(view.Registry.Train == sidebar.Train and sidebar.Train.ID == 1 and sidebar.WagNum.ID == 2)
    assert(widgets.Color:GetOptionText(2) == "Green" and widgets.Color:GetSelected() == "Green")
    widgets.Skin:ChooseOptionID(1)
    assert(not widgets.Color.IsFieldDisabled and widgets.Color:GetValue() == 2)
    widgets.Skin:ChooseOptionID(2)
    assert(widgets.Color.IsFieldDisabled)
    local clearSkin = {Skin = "Default", Color = "Blue"}
    state:Apply(clearSkin)
    bindings:Update(nil, clearSkin)
    assert(not widgets.Color.IsFieldDisabled and widgets.Color:GetValue() == 1)
    sidebar.WagNum:SetValue(2)
    assert(state.wagonCount == 2 and #fields.byName.Cars.keys == 2)
    local preset = {Type = "B", Cars = 2}
    state:Apply(preset)
    bindings:Update(nil, preset)
    assert(widgets.Cars:GetValue() == 2 and state.options.Cars == 2)
    locale = "second"
    view:RefreshLanguage()
    assert(sidebar.Mode.ComboBox:GetValue() == locale and state.options.SpawnMode == "cold")
    assert(widgets.Cars:GetValue() == 2 and widgets.Cars.ComboBox:GetValue() == "2")
    local previous = sidebar.WagNum
    view:Build(class, Fields.Build({}), sidebar)
    assert(previous ~= sidebar.WagNum and not sidebar.ModeRow:IsVisible() and view.Empty:IsVisible())
end

local parent = vgui.Create("DPanel")
parent:SetVisible(false)
local ok, err = xpcall(function() testControls(parent) end, debug.traceback)
parent:Remove()
assert(ok, err)

-- Real serializer, private filesystem. Same-second names must not overwrite
-- existing files, and invalid or unrelated files must remain untouched.
local folder = "metrostroi_extensions/spawner/"
local files = {
    [folder .. "broken.json"] = "{",
    [folder .. "invalid.json"] = [[{"entityClass":"train","options":false}]],
    [folder .. "old.json"] = [[{"entityClass":"train","wagonCount":4,"options":{"Bool":false,"Dirt":0,"Skin":2}}]],
    [folder .. "other.json"] = [[{"entityClass":"other"}]]
}
local scans, warnings = 0, 0
local memory = {
    CreateDir = function() end,
    Read = function(path, realm) assert(realm == "DATA") return files[path] end,
    Write = function(path, json) files[path] = json return true end,
    Exists = function(path, realm) assert(realm == "DATA") return files[path] ~= nil end,
    Delete = function(path) files[path] = nil end,
    Find = function(pattern, realm)
        assert(pattern == folder .. "*.json" and realm == "DATA")
        scans = scans + 1
        local names = {}
        for path in pairs(files) do
            local name = path:sub(#folder + 1)
            if not name:find("/") then names[#names + 1] = name end
        end
        table.sort(names)
        return names
    end
}
local loadPresets = assert(CompileFile(root .. "presets.lua"))
setfenv(loadPresets, setmetatable({
    file = memory, os = {date = function() return "_test" end},
    MEL = {IsDebug = function() return false end, _LogWarning = function() warnings = warnings + 1 end}
}, {__index = _G}))
local Presets = loadPresets()
local store = Presets.New()
assert(scans == 0)
local old = store:List("train")[1]
assert(warnings == 2 and old.name == "old" and old.wagonCount == 4 and old.options.Bool == false)
assert(#store:List("other") == 1 and scans == 1 and old.options.Dirt == 0 and old.options.Skin == 2)
local settings = {entityClass = "train", options = {Skin = "Blue", Bool = false, Dirt = 0}}
assert(Presets.SaveLatest(settings) and Presets.LoadLatest("train").options.Bool == false)
assert(not Presets.LoadLatest("../train") and not Presets.SaveLatest({entityClass = "../train"}))
assert(store:Create("ЛВЗ 01", settings) and store:Create("ЛВЗ 01", settings))
assert(not settings["$schema"] and not settings.name)
local entries = store:List("train")
assert(#entries == 3 and entries[2].name == "ЛВЗ 01" and entries[2].fileName ~= entries[3].fileName)
assert(util.JSONToTable(files[folder .. entries[2].fileName])["$schema"])
assert(not store:Delete({entityClass = "train", fileName = "other.json"}))
assert(store:Delete(entries[2]) and #store:List("train") == 2 and files[folder .. "other.json"])
print("Spawner client controls and presets passed")
