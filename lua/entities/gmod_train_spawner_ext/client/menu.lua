local Menu = {}
local useStock = CreateClientConVar("metrostroi_ext_use_stock_spawner", "0", true, false,
    "Use the original Metrostroi train spawner instead of MEL.", 0, 1)

-- A cached cl_init.lua can still call Bind after a partial Lua refresh.
-- Older presets panels also access the button when their language changes.
function Menu.Bind(frame)
    local button = frame.Presets and frame.Presets.Stock
    if IsValid(button) then button:SetVisible(false) end
end

function Menu.Install(open)
    local function install()
        -- Both entities can load first. Capture the original after they have
        -- registered, and unwrap our previous dispatcher on Lua refresh.
        local current = net.Receivers.metrostroitrainspawner
        local previous = MEL._SpawnerMenu
        if previous and current == previous.receive then current = previous.stock end
        local function receive(...)
            if useStock:GetBool() and current then return current(...) end
            return open()
        end
        MEL._SpawnerMenu = {receive = receive, stock = current}
        net.Receive("MetrostroiTrainSpawner", receive)
    end
    hook.Add("InitPostEntity", "MEL.SpawnerMenu", install)
    hook.Add("OnReloaded", "MEL.SpawnerMenu", install)

    -- Sandbox removes the old ghosts and clears GhostEntities on mode changes.
    -- The Workshop tool also calls Finish from its first ghost's Think hook,
    -- which would then iterate nil. Let Sandbox perform the cleanup once.
    cvars.AddChangeCallback("gmod_toolmode", function(_, old, new)
        if old ~= "train_spawner" or new ~= "train_spawner_ext" then return end
        local player = LocalPlayer()
        local tool = IsValid(player) and player:GetTool(old)
        local ghost = tool and tool.GhostEntities and tool.GhostEntities[1]
        if IsValid(ghost) then hook.Remove("Think", ghost) end
    end, "MEL.SpawnerPreview")

    hook.Add("PopulateToolMenu", "MEL.SpawnerMenu", function()
        spawnmenu.AddToolMenuOption("Utilities", "Metrostroi", "metrostroi_ext_spawner", "MEL", "", "", function(panel)
            panel:CheckBox(Metrostroi.GetPhrase("Spawner.UseStock"), useStock:GetName())
        end)
    end)
end

return Menu
