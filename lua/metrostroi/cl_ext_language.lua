-- Metrostroi includes cl_*.lua before sh_*.lua. Keep the values that the
-- first cl_language.lua pass may overwrite, even on an already loaded map.
if MetrostroiExtensionsLib and MetrostroiExtensionsLib.Language then return end

local originals = {}
local function save(target, slot, key)
    if target then
        originals[#originals + 1] = {target, slot, key, target[slot]}
    end
end

local spawnable = list.GetForEdit("SpawnableEntities")
for class in pairs(scripted_ents.GetList()) do
    local stored = scripted_ents.GetStored(class)
    local ent = stored and stored.t
    local prefix = "Entities." .. class .. "."
    if ent then
        if spawnable[class] then
            save(spawnable[class], "PrintName", prefix .. "Name")
        elseif istable(ent.Spawner) then
            save(ent.Spawner, "Name", prefix .. "Name")
        end
        for _, field in pairs(istable(ent.Spawner) and ent.Spawner or {}) do
            if istable(field) and isstring(field[1]) then
                local key = prefix .. "Spawner." .. field[1] .. "."
                save(field, 2, key .. "Name")
                if field[3] == "List" and istable(field[4]) then
                    for index in pairs(field[4]) do save(field[4], index, key .. index) end
                end
            end
        end
        for panelName, panel in pairs(istable(ent.ButtonMap) and ent.ButtonMap or {}) do
            for _, button in pairs(istable(panel) and panel.buttons or {}) do
                if istable(button) and button.ID then save(button, "tooltip", prefix .. "Buttons." .. panelName .. "." .. button.ID) end
            end
        end
    end
end
local weaponList = list.GetForEdit("Weapon")
for _, weapon in pairs(weapons.GetList()) do
    local class = weapon.ClassName
    if class then
        local stored = weapons.GetStored(class)
        local prefix = "Weapons." .. class .. "."
        save(stored, "PrintName", prefix .. "Name")
        save(weaponList[class], "PrintName", prefix .. "Name")
        save(stored, "Purpose", prefix .. "Purpose")
        save(stored, "Instructions", prefix .. "Instructions")
    end
end

function Metrostroi.MELRestoreLanguageDefaults()
    local phrases = Metrostroi.CurrentLanguageTable or {}
    for _, entry in ipairs(originals) do
        local target, slot, key, original = unpack(entry)
        if phrases[key] and target[slot] == phrases[key] then target[slot] = original end
    end
    Metrostroi.MELRestoreLanguageDefaults = nil
end
