local modules = {"resolver", "entities", "compatibility", "diagnostics"}
MEL.Language = MEL.Language or {}
for _, name in ipairs(modules) do
    local path = "metrostroi/extensions/language/" .. name .. ".lua"
    if SERVER then AddCSLuaFile(path) else include(path) end
end
if SERVER then return end

local Language = MEL.Language

function Language.RefreshEntity(class)
    local stored = scripted_ents.GetStored(class)
    local ent = stored and stored.t
    if not ent then return end
    local entry = list.GetForEdit("SpawnableEntities")[class]
    local key = "Entities." .. class .. ".Name"
    if entry then Language.ApplyText(entry, "PrintName", key) end
    if istable(ent.Spawner) and (class:sub(1, 11) == "gmod_subway" or Language.Has(key) or MEL.SpawnerSources[ent.Spawner]) then
        local name = not entry and Language.Has(key) and Language.Get(key)
        Language.PublishSpawner(class, ent, name)
    end
    if not ent.ButtonMap and not ent.ButtonMapCopy then return end
    Language.ApplyButtons(class, ent)
    for _, wagon in pairs(ents.FindByClass(class)) do
        Language.ApplyButtons(class, wagon)
    end
end

function Language.RefreshTrains()
    for _, class in ipairs(MEL.TrainClasses) do Language.RefreshEntity(class) end
    hook.Run("MEL.SpawnerChanged")
end

function Language.Refresh()
    for class in pairs(scripted_ents.GetList()) do Language.RefreshEntity(class) end
    Language.ApplyWeapons()
    hook.Run("MEL.LanguageChanged", Language.GetCurrent())
end

hook.Add("OnEntityCreated", "MEL.Language", function(ent)
    if not IsValid(ent) or ent:GetClass():sub(1, 11) ~= "gmod_subway" then return end
    timer.Simple(0, function()
        if IsValid(ent) then Language.ApplyButtons(ent:GetClass(), ent) end
    end)
end)
