-- Shared with train_spawner_ext, including its stock coupling adapter.
local utils = {}

function utils.convertToNamedFormat(spawner)
    -- Addons can leave holes in ENT.Spawner. The form and the server must
    -- still process the same definitions in the same order.
    local indices, fields = {}, {}
    for key in pairs(spawner) do
        if isnumber(key) then indices[#indices + 1] = key end
    end
    table.sort(indices)
    for _, index in ipairs(indices) do
        local field = MEL.Helpers.SpawnerEnsureNamedFormat(spawner[index])
        if istable(field) and isstring(field.Name) then fields[#fields + 1] = field end
    end
    return fields
end

-- A wagon may have been spawned by the original (flat) tool or by MEL.
-- Build a fresh table so editing a copied train never edits the source settings.
function utils.copySettings(settings, spawner)
    if not istable(settings) or not isstring(settings.Train) or not istable(spawner) then return end
    local count = settings.WagNum or settings.wagonCount
    if not isnumber(count) or count < 1 or count % 1 ~= 0 then return end
    if settings.options ~= nil and not istable(settings.options) then return end
    local copy = {
        Train = settings.Train, entityClass = settings.Train, AutoCouple = settings.AutoCouple ~= false,
        wagonCount = count, WagNum = count, options = {}
    }
    for _, field in ipairs(utils.convertToNamedFormat(spawner)) do
        -- Stock can change a flat value after copying a MEL wagon.
        local value = settings[field.Name]
        if value == nil and settings.options then value = settings.options[field.Name] end
        if isnumber(value) and math.abs(value) < math.huge or isstring(value) or isbool(value) then
            copy.options[field.Name] = value
        end
    end
    return copy
end

-- Stock Reload and some spawnfunc implementations read options at the top
-- level. Keep the nested MEL settings too, without changing the tool or hooks.
function utils.wagonSettings(settings)
    local copy = table.Copy(settings)
    for name, value in pairs(copy.options) do
        if copy[name] == nil then copy[name] = value end
    end
    return copy
end

return utils
