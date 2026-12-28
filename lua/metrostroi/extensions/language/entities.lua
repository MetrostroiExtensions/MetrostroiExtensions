local Language = MEL.Language

-- Respect external changes and restore even absent values when a key disappears.
Language.Originals = Language.Originals or setmetatable({}, {__mode = "k"})
function Language.ApplyText(target, slot, key)
    if not target then return end
    local slots = Language.Originals[target]
    local state = slots and slots[slot]
    if not Language.Has(key) then
        if state and target[slot] == state.applied then target[slot] = state.original end
        if slots then slots[slot] = nil end
        return
    end
    if not slots then
        slots = {}
        Language.Originals[target] = slots
    end
    if not state or state.applied ~= target[slot] then
        state = {original = target[slot]}
        slots[slot] = state
    end
    state.applied = Language.Get(key)
    target[slot] = state.applied
end

local function applyMap(class, map)
    for panelName, panel in pairs(istable(map) and map or {}) do
        local prefix = "Entities." .. class .. ".Buttons." .. panelName .. "."
        for _, button in pairs(istable(panel) and panel.buttons or {}) do
            if istable(button) and button.ID then
                -- ButtonMap is copied by recipes and wagons. Carry the original
                -- with the button so a copy never adopts a translated fallback.
                local key = prefix .. button.ID
                local state = button._MELTooltip
                if state and button.tooltip == state.applied then button.tooltip = state.original end
                button._MELTooltip = nil
                if Language.Has(key) then
                    local text = Language.Get(key)
                    button._MELTooltip = {original = button.tooltip, applied = text}
                    button.tooltip = text
                end
            end
        end
    end
end

function Language.ApplyButtons(class, ent)
    applyMap(class, ent.ButtonMap)
    if ent.ButtonMapCopy ~= ent.ButtonMap then applyMap(class, ent.ButtonMapCopy) end
end

function Language.ApplyWeapons()
    local entries = list.GetForEdit("Weapon")
    for _, weapon in pairs(weapons.GetList()) do
        local class = weapon.ClassName
        if class then
            local stored = weapons.GetStored(class)
            local prefix = "Weapons." .. class .. "."
            Language.ApplyText(stored, "PrintName", prefix .. "Name")
            Language.ApplyText(entries[class], "PrintName", prefix .. "Name")
            Language.ApplyText(stored, "Purpose", prefix .. "Purpose")
            Language.ApplyText(stored, "Instructions", prefix .. "Instructions")
        end
    end
end
