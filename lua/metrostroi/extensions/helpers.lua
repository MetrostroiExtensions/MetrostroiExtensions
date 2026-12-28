-- Copyright (C) 2025 Anatoly Raev
--
-- This program is free software: you can redistribute it and/or modify
-- it under the terms of the GNU Affero General Public License as
-- published by the Free Software Foundation, either version 3 of the
-- License, or (at your option) any later version.
--
-- This program is distributed in the hope that it will be useful,
-- but WITHOUT ANY WARRANTY; without even the implied warranty of
-- MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
-- GNU Affero General Public License for more details.
--
-- You should have received a copy of the GNU Affero General Public License
-- along with this program.  If not, see <https://www.gnu.org/licenses/>.
if not MEL.SpawnerFieldMappings then
    MEL.SpawnerFieldMappings = {} -- lookup table for accessing spawner fields by name and list elements by default, non-translated name
end

-- (key: train_class, value: (key: field_name, value: {index = index_of_field, list_elements = (key: name of list element, value: index)}))
if not MEL.ButtonmapButtonMappings then
    MEL.ButtonmapButtonMappings = {} -- lookup table for accessing button of buttonmap by its id
end

MEL.SyncTableHashed = {} -- lookup table checking if some value is in SyncTable
--  (key: train_class, value: (key: sync key, value: always true)
local ENTCLASS_714_PATTERN = "714"
local ENTCLASS_717_PATTERN = "717"
local ENTCLASS_LVZ_PATTERN = "lvz"
MEL.Helpers = {}
local function stringContains(str, pattern)
    local i, _, _ = string.find(str, pattern)
    return i and true or false
end

-- helpers for checking wagon families
function MEL.Helpers.Is717(entclass)
    return stringContains(entclass, ENTCLASS_717_PATTERN)
end

function MEL.Helpers.Is714(entclass)
    return stringContains(entclass, ENTCLASS_714_PATTERN)
end

function MEL.Helpers.IsSPB(entclass)
    -- we probably should call this function as "IsLVZ", but this causes confusion. fuck metrostroi
    return stringContains(entclass, ENTCLASS_LVZ_PATTERN)
end

local SpawnerC = include("metrostroi/extensions/constants/spawner.lua")
function MEL.Helpers.getListElementIndex(field_table, element_name)
    field_table = MEL.Helpers.SpawnerEnsureNamedFormat(field_table)
    if field_table.Type == SpawnerC.TYPE_LIST and istable(field_table.Elements) then
        for list_i, name in pairs(field_table.Elements) do
            if name == element_name then return list_i end
        end
    end
end

function MEL.Helpers.SpawnerEnsureNamedFormat(option)
    local convertedOption = {}
    -- TODO: why do we even get functions/primitives here sometimes?
    if not istable(option) then return option end
    -- already in named format, no need to convert it
    if option.Name then
        convertedOption = option
    else
        convertedOption.Name = option[SpawnerC.NAME]
        convertedOption.Translation = option[SpawnerC.TRANSLATION]
        convertedOption.Type = option[SpawnerC.TYPE]
        if convertedOption.Type == SpawnerC.TYPE_LIST then
            convertedOption.Elements = option[SpawnerC.List.ELEMENTS]
            convertedOption.Default = option[SpawnerC.List.DEFAULT_VALUE]
            convertedOption.WagonCallback = option[SpawnerC.List.WAGON_CALLBACK]
            convertedOption.ChangeCallback = option[SpawnerC.List.CHANGE_CALLBACK]
        elseif convertedOption.Type == SpawnerC.TYPE_SLIDER then
            convertedOption.Decimals = option[SpawnerC.Slider.DECIMALS]
            convertedOption.Min = option[SpawnerC.Slider.MIN_VALUE]
            convertedOption.Max = option[SpawnerC.Slider.MAX_VALUE]
            convertedOption.Default = option[SpawnerC.Slider.DEFAULT]
            convertedOption.WagonCallback = option[SpawnerC.Slider.WAGON_CALLBACK]
        elseif convertedOption.Type == SpawnerC.TYPE_BOOLEAN then
            convertedOption.Default = option[SpawnerC.Boolean.DEFAULT]
            convertedOption.WagonCallback = option[SpawnerC.Boolean.WAGON_CALLBACK]
            convertedOption.ChangeCallback = option[SpawnerC.Boolean.CHANGE_CALLBACK]
        end
        if option.Section then convertedOption.Section = option.Section end
        if option.Subsection then convertedOption.Subsection = option.Subsection end
    end
    return convertedOption
end

function MEL.Helpers.getWeightedRandomValue(distribution)
    local total = 0
    for _, part in pairs(distribution) do
        total = total + part
    end

    local random = math.random(total)
    local cursor = 0
    for i = 1, #distribution do
        cursor = cursor + distribution[i]
        if cursor >= random then return i end
    end

    MEL._LogError("getWeightedRandomValue is broken lol. Please report this error")
end

function MEL.GetButtonmapButtonMapping(ent_or_entclass, buttonmap_name, button_name, ignore_error)
    local ent_class = MEL.GetEntclass(ent_or_entclass)
    local ent_table = MEL.getEntTable(ent_class)
    if not ent_table or not ent_table.ButtonMap then return end
    local buttonmap = ent_table.ButtonMap[buttonmap_name]
    if not MEL.ButtonmapButtonMappings[ent_class] then MEL.ButtonmapButtonMappings[ent_class] = {} end
    if not MEL.ButtonmapButtonMappings[ent_class][buttonmap_name] then MEL.ButtonmapButtonMappings[ent_class][buttonmap_name] = {} end
    local button_index = MEL.ButtonmapButtonMappings[ent_class][buttonmap_name][button_name]
    if not button_index then
        for i, button in pairs(buttonmap.buttons) do
            if button.ID and button.ID == button_name then
                MEL.ButtonmapButtonMappings[ent_class][buttonmap_name][button_name] = i
                button_index = i
            end
        end
    end

    if not ignore_error and not button_index then
        MEL._LogError(Format("can't find button %s in buttonmap %s", button_name, buttonmap_name))
        return
    end
    return button_index
end

function MEL.BodygroupLookup(model)
    local entity = ents.Create("prop_dynamic")
    entity:SetModel(model)
    local transformed = {}
    local bodyGroups = entity:GetBodyGroups()
    for bodyGroupId, bodyGroup in pairs(bodyGroups) do
        transformed[bodyGroup.name] = {}
        local bodyGroupData = transformed[bodyGroup.name]
        -- we need -1 here cause SetBodygroup doesn't accomodate main model id
        bodyGroupData.id = bodyGroupId - 1
        for subModelId, subModel in pairs(bodyGroup.submodels) do
            bodyGroupData[subModel] = subModelId
        end
    end

    entity:Remove()
    return transformed
end

-- The stock client menu reads ENT.Spawner. Its translated view is disposable.
MEL.SpawnerSources = MEL.SpawnerSources or setmetatable({}, {__mode = "k"})
function MEL.GetSpawner(ent)
    local spawner = ent and ent.Spawner
    return MEL.SpawnerSources[spawner] or spawner
end

function MEL.RebuildSpawnerMappings(class)
    local mappings = {}
    MEL.SpawnerFieldMappings[class] = mappings
    for index, raw in pairs(MEL.GetSpawner(MEL.getEntTable(class)) or {}) do
        local field = MEL.Helpers.SpawnerEnsureNamedFormat(raw)
        if isnumber(index) and istable(field) and isstring(field.Name) then
            local mapping = {index = index, list_elements = {}, list_elements_indexed = {}}
            mappings[field.Name] = mapping
            if field.Type == SpawnerC.TYPE_LIST and istable(field.Elements) then
                for i, id in pairs(field.Elements) do
                    mapping.list_elements[id] = mapping.list_elements[id] or i
                    mapping.list_elements_indexed[i] = id
                end
            end
        end
    end
    return mappings
end

-- These lookups take the exact spawner class (including _custom).
local function getFieldMapping(class, name)
    local mappings = MEL.SpawnerFieldMappings[class] or MEL.RebuildSpawnerMappings(class)
    return mappings[name]
end

function MEL.GetSpawnerElementIndex(class, name, id)
    local mapping = getFieldMapping(class, name)
    return mapping and mapping.list_elements[id]
end

function MEL.GetSpawnerElementID(class, name, index)
    local mapping = getFieldMapping(class, name)
    return mapping and mapping.list_elements_indexed[index]
end

function MEL._populateSpawnerFieldMappings()
    MEL.SpawnerFieldMappings = {}
    for _, class in ipairs(MEL.TrainClasses) do MEL.RebuildSpawnerMappings(class) end
end

local function populateButtonmapButtonMappings()
    if SERVER then return end
    for _, train_class in pairs(MEL.TrainClasses) do
        local ent_table = MEL.EntTables[train_class]
        MEL.ButtonmapButtonMappings[train_class] = {}
        for buttonmap_name, buttonmap in pairs(ent_table.ButtonMap or {}) do
            local buttons = {}
            MEL.ButtonmapButtonMappings[train_class][buttonmap_name] = buttons
            for i, button in pairs(buttonmap.buttons or {}) do
                if istable(button) and button.ID then buttons[button.ID] = i end
            end
        end
    end
end

local function populateSyncTableHashed()
    if CLIENT then return end
    for _, train_class in pairs(MEL.TrainClasses) do
        local ent_table = MEL.EntTables[train_class]
        MEL.SyncTableHashed[train_class] = {}
        for _, sync_key in pairs(ent_table.SyncTable or {}) do
            MEL.SyncTableHashed[train_class][sync_key] = true
        end
    end
end

function MEL._LoadHelpers()
    MEL._populateSpawnerFieldMappings()
    populateButtonmapButtonMappings()
    populateSyncTableHashed()
end
