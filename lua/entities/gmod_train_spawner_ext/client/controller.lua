local root = "entities/gmod_train_spawner_ext/client/"
local Fields = include(root .. "fields.lua")
local State = include(root .. "state.lua")
local Bindings = include(root .. "bindings.lua")
local Trains = include(root .. "trains.lua")
local Wagons = include("entities/gmod_train_spawner_ext/wagons.lua")
local Presets = include(root .. "presets.lua")
local Transport = include(root .. "transport.lua")

local Controller = {}
Controller.__index = Controller

function Controller:Save()
    if self.state then Presets.SaveLatest(self.state:Snapshot()) end
end

function Controller:Spawn()
    if self.state and not self.limits.unavailable and Transport.Send(self.state) then
        self.frame:Close()
    end
end

function Controller:SetCount(value, applyingPreset)
    local count = Wagons.Count(self.limits, value)
    local changed = count ~= self.state.wagonCount
    self.state.wagonCount = count
    self.frame.Sidebar:SetWagons(self.limits, count)
    self.frame:SetCookie("wagonCount", count)
    if changed and not applyingPreset and self.bindings and not self.bindings.pending then
        self.bindings:Update("WagNum")
    end
end

function Controller:UpdateLimits(maximum)
    self.maximum = maximum
    self.limits = Wagons.Limits(self.spawner, maximum)
    self.frame.Actions.Spawn:SetDisabled(self.limits.unavailable)
    self.frame.Actions.Spawn:SetTooltip(self.limits.unavailable and Metrostroi.GetPhrase("Spawner.WagonLimit") or nil)
    self:SetCount(self.state.wagonCount)
end

function Controller:Select(class, copy)
    local frame = self.frame
    local previous = self.state
    local same = previous and class == previous.entityClass
    if previous and not same then self:Save() end
    frame.Presets:ClosePopups()
    frame.Presets.Open:SetDisabled(not class)
    frame.Sidebar:SelectTrain(class)
    self.spawner = class and MEL.GetSpawner(MEL.getEntTable(class)) or {}
    local fields = Fields.Build(self.spawner)
    self.bindings, self.state = nil, nil
    frame.Options:Build(class, fields, frame.Sidebar)
    if not class then
        frame.Actions.Spawn:SetDisabled(true)
        frame.Sidebar.WagNum:SetEnabled(false)
        return
    end

    local values, count
    if copy then
        values = Transport.Decode(fields, copy)
        count = copy.wagonCount
    elseif same then
        values = previous.options
        count = previous.wagonCount
    else
        local latest = Presets.LoadLatest(class)
        values = latest and latest.options
        count = frame:GetCookieNumber("wagonCount", latest and latest.wagonCount or 2)
    end
    frame:SetCookie("lastEntityType", class)
    self.state = State.New(class, fields, count, values)
    self:UpdateLimits(GetGlobalInt("metrostroi_maxwagons", 3))
    self.bindings = Bindings.New(frame.Options, self.state)
    self.bindings:Update(nil, values, true)
end

function Controller:Refresh(copy)
    local trains = Trains.List()
    local frame = self.frame
    frame.Sidebar:SetTrains(trains)
    local class = copy and copy.Train or self.state and self.state.entityClass or frame:GetCookie("lastEntityType")
    if not frame.Sidebar.TrainIDs[class] then
        class = trains[1] and trains[1].class
        copy = nil
    end
    self:Select(class, copy)
end

function Controller:RefreshLanguage()
    local frame = self.frame
    frame:RefreshLanguage()
    local class = self.state and self.state.entityClass
    frame.Sidebar:SetTrains(Trains.List())
    if not frame.Sidebar.TrainIDs[class] then return self:Refresh() end
    frame.Sidebar:SelectTrain(class)
    frame.Options:ShowRestrictions(self.bindings.result)
    if self.limits.unavailable then frame.Actions.Spawn:SetTooltip(Metrostroi.GetPhrase("Spawner.WagonLimit")) end
end

function Controller:ApplyPreset(preset)
    if preset.entityClass ~= self.state.entityClass then return end
    if preset.wagonCount then self:SetCount(preset.wagonCount, true) end
    self.state:Apply(preset.options)
    self.bindings:Update(nil, preset.options)
    notification.AddLegacy(Metrostroi.GetPhrase("Spawner.PresetApplied"), NOTIFY_HINT, 2)
end

function Controller.New(frame)
    local controller = setmetatable({frame = frame}, Controller)
    local store = Presets.New()
    frame.OnClose = function() controller:Save() end
    frame.Sidebar.OnTrain = function(_, class) controller:Select(class) end
    frame.Sidebar.OnWagonCount = function(_, value)
        if controller.state then controller:SetCount(value) end
    end
    -- Leave MetrostroiMaxWagons with its stock receiver, including train counters.
    frame.Sidebar.Think = function()
        local maximum = GetGlobalInt("metrostroi_maxwagons", 3)
        if controller.state and maximum ~= controller.maximum then controller:UpdateLimits(maximum) end
    end
    frame.Actions.Spawn.DoClick = function() controller:Spawn() end
    local menu = frame.Presets
    menu.GetPresets = function() return store:List(controller.state.entityClass) end
    menu.ApplyPreset = function(_, preset) controller:ApplyPreset(preset) end
    menu.CreatePreset = function(_, name) return store:Create(name, controller.state:Snapshot()) end
    menu.DeletePreset = function(_, preset) return store:Delete(preset) end
    return controller
end

return Controller
