AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
AddCSLuaFile("utils.lua")
AddCSLuaFile("wagons.lua")
local panels = include("shared.lua")
for _, path in ipairs(panels) do AddCSLuaFile(path) end
for _, name in ipairs({"bindings", "conflicts", "controller", "fields", "menu", "presets", "state", "trains", "transport"}) do
    AddCSLuaFile("client/" .. name .. ".lua")
end

-- Metrostroi owns the global wagon limits, cvar callbacks and broadcast timer.
-- Keep the existing entity entry for scripts and the tool's reload action.
util.AddNetworkString("MetrostroiTrainSpawner")
function ENT:SpawnFunction(ply)
    if not ply:HasWeapon("gmod_tool") then return end
    SetGlobalInt("metrostroi_train_count", Metrostroi.TrainCount())
    timer.Simple(0, function()
        if not IsValid(ply) then return end
        net.Start("MetrostroiTrainSpawner")
        net.Send(ply)
    end)
end
