local panels = include("shared.lua")
for _, path in ipairs(panels) do include(path) end

local Controller = include("client/controller.lua")
local active

local function open(copy)
    if active and IsValid(active.frame) then
        if copy then active:Refresh(copy) end
        active.frame:MakePopup()
        return
    end

    local frame = vgui.Create("ExtSpawnerFrame", nil, "metrostroi_ext_spawner")
    active = Controller.New(frame)
    frame.OnRemove = function()
        if active and active.frame == frame then active = nil end
    end
    active:Refresh(copy)
    frame:MakePopup()
end

include("client/menu.lua").Install(open)
include("client/transport.lua").Receive(open)

hook.Add("MEL.LanguageChanged", "MEL.Spawner", function()
    if active and IsValid(active.frame) then active:RefreshLanguage() end
end)
hook.Add("MEL.SpawnerChanged", "MEL.Spawner", function(class)
    if not active or not IsValid(active.frame) then return end
    if not class or not active.state or class == active.state.entityClass then active:Refresh() end
end)
