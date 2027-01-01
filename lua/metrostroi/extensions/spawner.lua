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
MEL.ClientPropsToReload = {} -- client props, injected with Metrostroi Extensions, that needs to be reloaded on spawner update
-- (key: entity class, value: table with key as field name and table with props as value)
MEL.RandomFields = {} -- all fields, that marked as random (first value is list eq. random) (key: entity class, value: {field_name, amount_of_entries})
MEL.SpawnerConflicts = MEL.SpawnerConflicts or {} -- conflict/mutual-exclusion rules per spawner entity class
local SpawnerC = include("metrostroi/extensions/constants/spawner.lua")

-- Only opt in classes whose couplers need the extended placement logic.
-- Leave the stock menu, permissions, limits and all other trains alone.
function MEL.UseSpawnerCoupling(entclass)
    if not SERVER then return end
    local weapon = weapons.GetStored("gmod_tool")
    local tools = weapon and weapon.Tool
    local stock = tools and tools.train_spawner
    if not stock or not stock.SpawnWagon or not tools.train_spawner_ext then return end

    local registry = MEL.RecipeSpecific
    registry.SpawnerCoupling = registry.SpawnerCoupling or {}
    registry.SpawnerCoupling[entclass] = true
    if stock.MELOriginalSpawnWagon then return end

    local original = stock.SpawnWagon
    stock.MELOriginalSpawnWagon = original
    function stock:SpawnWagon(trace)
        local enabled = MEL.RecipeSpecific.SpawnerCoupling
        local head = self.Train.Spawner.head or self.Train.ClassName
        if enabled and enabled[head] then
            return tools.train_spawner_ext.SpawnWagon(self, trace, true)
        end
        return original(self, trace)
    end
end

local mvmIndex, lvzIndex = {}, {}

local function inFamily(members, index, class)
    if not members then return false end
    -- Recipes can extend or replace a family. Validate cached membership and
    -- never cache a miss, so later additions remain visible.
    local key = index[class]
    if key ~= nil and members[key] == class then return true end
    for k, member in pairs(members) do
        if member == class then
            index[class] = k
            return true
        end
    end
    return false
end

local function getSpawnerEntclass(ent_or_entclass)
    local class = isstring(ent_or_entclass) and ent_or_entclass or MEL.GetEntclass(ent_or_entclass)
    local families = MEL.TrainFamilies
    -- Preserve both redirects in order even if an addon overlaps the families.
    if inFamily(families["717_714_mvm"], mvmIndex, class) then class = "gmod_subway_81-717_mvm_custom" end
    if inFamily(families["717_714_lvz"], lvzIndex, class) then class = "gmod_subway_81-717_lvz_custom" end
    return class
end

function MEL.FindSpawnerField(ent_or_entclass, field_name)
    local ent_class = MEL.GetEntclass(ent_or_entclass)
    local ent_table = MEL.EntTables[ent_class]
    local spawner = MEL.GetSpawner(ent_table)
    if not spawner then return end
    local mapping = MEL.SpawnerFieldMappings[ent_class] and MEL.SpawnerFieldMappings[ent_class][field_name]
    if mapping then
        local field = spawner[mapping.index]
        if istable(field) and (field.Name or field[SpawnerC.NAME]) == field_name then return field end
    end
    for i, field in pairs(spawner) do
        if isnumber(i) and istable(field) and (field.Name or field[SpawnerC.NAME]) == field_name then
            if mapping then mapping.index = i end
            return field
        end
    end
end

local function addToReloadTable(ent_class, clientprop_name_or_names, field_name)
    if not MEL.ClientPropsToReload[ent_class][field_name] then MEL.ClientPropsToReload[ent_class][field_name] = {} end
    if isstring(clientprop_name_or_names) then
        MEL._MarkForReload(MEL.ClientPropsToReload[ent_class][field_name], clientprop_name_or_names)
    elseif istable(clientprop_name_or_names) then
        for _, clientprop_name in pairs(clientprop_name_or_names) do
            addToReloadTable(ent_class, clientprop_name, field_name)
        end
    else
        MEL._LogError("clientprop_name_or_names is neither string nor table. can't mark nothing for reload, y'now m8?")
    end
end

function MEL.MarkClientPropForReload(ent_or_entclass, clientprop_name_or_names, field_name_or_names)
    if SERVER then return end
    local ent_class = MEL.GetEntclass(ent_or_entclass)
    if not MEL.ClientPropsToReload[ent_class] then MEL.ClientPropsToReload[ent_class] = {} end
    if isstring(field_name_or_names) then
        addToReloadTable(ent_class, clientprop_name_or_names, field_name_or_names)
    elseif istable(field_name_or_names) then
        for _, field_name in pairs(field_name_or_names) do
            addToReloadTable(ent_class, clientprop_name_or_names, field_name)
        end
    else
        MEL._LogError("field_name_or_names is neither string nor table. can't mark nothing for reload, y'now m8?")
    end
end

local function spawnerChanged(class)
    -- Batch recipe changes. A lookup inside Inject can rebuild this class lazily.
    MEL.SpawnerFieldMappings[class] = nil
    if MEL.BuildingSpawner then return end
    MEL.RebuildSpawnerMappings(class)
    if CLIENT then
        MEL.Language.RefreshEntity(class)
        hook.Run("MEL.SpawnerChanged", class)
    end
end

-- A reload may skip a recipe that used to replace a stock field. Undo just
-- our own edits, keeping the source table and later edits by other addons.
local fieldEdits = {}
local function fieldIndex(spawner, name)
    for i, field in pairs(spawner) do
        if isnumber(i) and istable(field) and (field.Name or field[SpawnerC.NAME]) == name then return i end
    end
end

local function writeField(spawner, index, field, pos)
    if index and field then
        spawner[index] = field
    elseif index then
        table.remove(spawner, index)
    elseif field then
        table.insert(spawner, pos or #spawner + 1, field)
    end
end

local function changeField(spawner, name, field, pos)
    local index = fieldIndex(spawner, name)
    if not index and not field then return false end
    if MEL.BuildingSpawner then
        fieldEdits[#fieldEdits + 1] = {
            spawner = spawner, name = name, index = index,
            previous = index and spawner[index], replacement = field
        }
    end
    writeField(spawner, index, field, pos)
    return true
end

function MEL._RestoreSpawnerFields()
    for i = #fieldEdits, 1, -1 do
        local edit = fieldEdits[i]
        local index = fieldIndex(edit.spawner, edit.name)
        if (index and edit.spawner[index]) == edit.replacement then
            writeField(edit.spawner, index, edit.previous, edit.index and math.min(edit.index, #edit.spawner + 1))
        end
        fieldEdits[i] = nil
    end
end

-- AlsoBase publishes a copy readable by both the stock client and its tool.
-- The optional slots differ by type and may include nil, false or zero.
local stockSlots = {
    [SpawnerC.TYPE_LIST] = {"Elements", "Default", "WagonCallback", "ChangeCallback"},
    [SpawnerC.TYPE_BOOLEAN] = {"Default", "WagonCallback", "ChangeCallback"},
    [SpawnerC.TYPE_SLIDER] = {"Decimals", "Min", "Max", "Default", "WagonCallback"}
}

local function stockField(field)
    local copy = table.Copy(field)
    if copy[1] ~= nil then return copy end
    copy[1], copy[2], copy[3] = field.Name, field.Translation or field.Name, field.Type
    for i, key in ipairs(stockSlots[field.Type] or {}) do copy[3 + i] = copy[key] end
    return copy
end

function MEL.AddSpawnerField(ent_or_entclass, field_data, random_field_data, overwrite, pos)
    if not ent_or_entclass then
        MEL._LogError("please provide ent_or_entclass in AddSpawnerField")
        return
    end

    local ent_class = getSpawnerEntclass(ent_or_entclass)
    local ent_table = MEL.EntTables[ent_class]
    local spawner = MEL.GetSpawner(ent_table)
    if not spawner then return end
    field_data = MEL.Helpers.SpawnerEnsureNamedFormat(field_data)

    if random_field_data then
        local entclass_random = MEL.GetEntclass(ent_or_entclass)
        if not MEL.RandomFields[entclass_random] then MEL.RandomFields[entclass_random] = {} end
        local field_type = field_data.Type
        local random_data = {
            name = field_data.Name,
            type_ = field_type
        }

        if istable(random_field_data) then random_data.distribution = random_field_data end
        if isfunction(random_field_data) then random_data.callback = random_field_data end
        if field_type == SpawnerC.TYPE_LIST then
            random_data.elements_length = #field_data.Elements
            random_data.perConsist = field_data.RandomPerConsist
        elseif field_type == SpawnerC.TYPE_SLIDER then
            random_data.min = field_data.Min
            random_data.max = field_data.Max
            random_data.decimals = field_data.Decimals
        end

        MEL.RandomFields[entclass_random][field_data.Name] = random_data
    end

    changeField(spawner, field_data.Name, field_data, pos)

    if field_data.AlsoBase then
        local base_class = MEL.GetEntclass(ent_or_entclass)
        local base_spawner = base_class ~= ent_class and MEL.GetSpawner(MEL.EntTables[base_class])
        if base_spawner then
            changeField(base_spawner, field_data.Name, stockField(field_data), fieldIndex(base_spawner, "SpawnMode"))
            spawnerChanged(base_class)
        end
    end
    spawnerChanged(ent_class)
end

function MEL.RemoveSpawnerField(ent_or_entclass, field_name)
    local ent_class = getSpawnerEntclass(ent_or_entclass)
    local ent_table = MEL.EntTables[ent_class]
    local spawner = MEL.GetSpawner(ent_table)
    if not spawner then return end
    if changeField(spawner, field_name) then spawnerChanged(ent_class) end
end

function MEL.GetMappingValue(ent_or_entclass, field_name, element)
    if not field_name then
        MEL._LogError("please provide field_name for which to obtain spawner mapping value")
        return
    end

    if not element then
        MEL._LogError("please provide element for which to obtain spawner mapping value")
        return
    end

    local ent_class = getSpawnerEntclass(ent_or_entclass)
    return MEL.GetSpawnerElementIndex(ent_class, field_name, element)
end

function MEL.IsRandomField(ent_or_entclass, field_name)
    local class = isstring(ent_or_entclass) and ent_or_entclass or MEL.GetEntclass(ent_or_entclass)
    local fields = MEL.RandomFields[class]
    return fields and fields[field_name] and true or false
end

local function readSpawnerValue(ent, field_name, source_class)
    local value = ent:GetNW2Int(field_name)
    if not value then MEL._LogError(Format("field with name %s doesn't exists in %s. Perhaps a typo?", field_name, MEL.GetEntclass(ent))) end
    if MEL.IsRandomField(source_class, field_name) then
        value = value + 1 -- first value is "random"
    end
    return value
end

function MEL.GetRealSpawnerValue(ent, field_name, source_class)
    if not (isentity(ent) and IsValid(ent)) then
        MEL._LogError("please pass valid entity inside GetRealSpawnerValue. Make sure that you don't pass ent from recipe, but some entity like from function inject.")
        return
    end

    return readSpawnerValue(ent, field_name, source_class or MEL.GetEntclass(ent))
end

local defaultSpawnerValue = MEL.GetRealSpawnerValue

-- An interim car may use the head car's spawner and random-field layout.
function MEL.IsSpawnerSelected(ent, field_name, element, source_class)
    if not (isentity(ent) and IsValid(ent)) then
        MEL._LogError("please pass valid entity inside IsSpawnerSelected. Make sure that you don't pass ent from recipe, but some entity like from function inject.")
        return
    end

    local class = source_class or MEL.GetEntclass(ent)
    -- Preserve an addon's replacement of the public getter, including its
    -- optional source argument. Only the built-in getter can skip validation.
    if MEL.GetRealSpawnerValue ~= defaultSpawnerValue then
        return MEL.GetRealSpawnerValue(ent, field_name, source_class) == MEL.GetMappingValue(class, field_name, element)
    end
    local value = readSpawnerValue(ent, field_name, class)
    return value == MEL.GetMappingValue(class, field_name, element)
end

function MEL.GetSelectedSpawnerName(ent, field_name)
    if not (isentity(ent) and IsValid(ent)) then
        MEL._LogError("please pass valid entity inside GetSelectedSpawnerName. Make sure that you don't pass ent from recipe, but some entity like from function inject.")
        return
    end

    local ent_class = getSpawnerEntclass(ent)
    return MEL.GetSpawnerElementID(ent_class, field_name, MEL.GetRealSpawnerValue(ent, field_name))
end

function MEL.AddSpawnerConflict(ent_or_entclass, rule)
    if not ent_or_entclass then
        MEL._LogError("please provide ent_or_entclass in AddSpawnerConflict")
        return
    end

    if not istable(rule) then
        MEL._LogError("please provide rule table in AddSpawnerConflict")
        return
    end

    local ent_class = getSpawnerEntclass(ent_or_entclass)
    if not MEL.SpawnerConflicts[ent_class] then MEL.SpawnerConflicts[ent_class] = {} end
    table.insert(MEL.SpawnerConflicts[ent_class], rule)
end

function MEL.GetSpawnerConflicts(ent_or_entclass)
    local ent_class = getSpawnerEntclass(ent_or_entclass)
    return MEL.SpawnerConflicts[ent_class]
end
