-- Build a view over the source spawner. Never annotate ENT.Spawner or a recipe.
local utils = include("entities/gmod_train_spawner_ext/utils.lua")
local Fields = {}
local Field = {}
Field.__index = Field

local function sortedKeys(elements)
    local keys = {}
    for key in pairs(elements) do
        if isnumber(key) or isstring(key) then keys[#keys + 1] = key end
    end
    table.sort(keys, function(a, b)
        if type(a) ~= type(b) then return isnumber(a) end
        return a < b
    end)
    return keys
end

-- List identifiers are stored in settings. The stock callback and tool use data
-- keys, which need not be the ordinal positions in a sorted DComboBox.
function Field:SetKeys(keys)
    self.keys = keys
    self.dataForID, self.idForData, self.values = {}, {}, {}
    for _, key in ipairs(keys) do
        local id = self.staticIDs and self.staticIDs[key] or key
        self.idForData[key] = id
        self.dataForID[id] = self.dataForID[id] or key
        self.values[#self.values + 1] = id
    end
end

function Field:FromData(data)
    if self.type == "List" then return self.idForData[data] end
    return self:Normalize(data)
end

function Field:ToData(value)
    if self.type == "List" then return self.dataForID[value] end
    return value
end

function Field:Normalize(value)
    if value == nil then return end
    if self.type == "List" then
        if self.dataForID[value] ~= nil then return value end
        return self.idForData[value] -- presets from before permanent IDs
    elseif self.type == "Boolean" then
        if isbool(value) then return value end
        if value == 0 or value == 1 then return value == 1 end
    elseif isnumber(value) and value == value and math.abs(value) < math.huge then
        local option = self.option
        return math.Clamp(math.Round(value, option.Decimals or 0), option.Min, option.Max)
    end
end

function Field:Default()
    -- In a positional field the default is a data key, even if a numeric
    -- element ID happens to match a different key.
    if self.type == "List" and self.idForData[self.option.Default] ~= nil then
        return self.idForData[self.option.Default]
    end
    local value = self:Normalize(self.option.Default)
    if value ~= nil then return value end
    if self.type == "List" then return self.values[1] end
    if self.type == "Boolean" then return false end
    return self:Normalize(1)
end

function Field:ReadElements()
    local elements = self.option.Elements
    if isfunction(elements) then
        local ok, result = pcall(elements)
        if not ok then
            MEL._LogError("Spawner list " .. self.name .. ": " .. tostring(result))
            return self.elements or {}
        end
        elements = result
    end
    return istable(elements) and elements or {}
end

local function makeField(option)
    if not istable(option) or not isstring(option.Name) or option.Name == "" then return end
    if option.Name == "SpawnMode" and option.Type ~= "List" then return end
    local field = setmetatable({name = option.Name, type = option.Type, option = option}, Field)
    if field.type == "List" then
        -- Empty lists can be filled later by another field's ChangeCallback.
        field.elements = field:ReadElements()
        if istable(option.Elements) then field.staticIDs = field.elements end
        field:SetKeys(sortedKeys(field.elements))
    elseif field.type == "Slider" then
        if not isnumber(option.Min) or not isnumber(option.Max) or option.Min > option.Max then return end
    elseif field.type ~= "Boolean" then
        return
    end
    return field
end

local function group(groups, indexes, name)
    name = name or "Default"
    if not indexes[name] then
        local item = {name = name, children = {}, index = {}}
        indexes[name] = item
        table.insert(groups, name == "Default" and 1 or #groups + 1, item)
    end
    return indexes[name]
end

function Fields.Build(spawner)
    local fields = {order = {}, byName = {}, sections = {}}
    local sections = {}
    for _, option in ipairs(utils.convertToNamedFormat(spawner)) do
        local field = makeField(option)
        if field and not fields.byName[field.name] then
            fields.order[#fields.order + 1] = field
            fields.byName[field.name] = field
            if field.name ~= "SpawnMode" then
                local section = group(fields.sections, sections, option.Section)
                local subsection = group(section.children, section.index, option.Subsection)
                table.insert(subsection.children, field)
            end
        end
    end
    return fields
end

return Fields
