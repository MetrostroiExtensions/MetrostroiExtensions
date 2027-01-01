local PANEL = {}
local fallbackImage = "vgui/entities/gmod_subway_none"

function PANEL:Init()
    self:SetPaintBackground(false)
    self:Dock(LEFT)
    self:SetWide(200)
    self.Image = self:Add("DImage")
    self.Image:Dock(TOP)

    self.TypeRow = self:Add("ExtSpawnerSidebarPanel")
    self.Train = self.TypeRow:Add("DComboBox")
    self.Train:Dock(TOP)
    self.Train:DockMargin(0, 10, 0, 0)
    self.Train:SetTall(30)
    self.Train:SetFont("MEL.Spawner.Button")
    self.Train.OnSelect = function(_, _, _, class)
        if not self.Updating then self:OnTrain(class) end
    end

    self.CountRow = self:Add("ExtSpawnerSidebarPanel")
    self.ModeRow = self:Add("ExtSpawnerSidebarPanel")
end

-- A train can attach handlers directly to VGUI.WagNum and VGUI.SpawnMode.
-- Do not keep its closures or disabled controls when selecting another class.
function PANEL:ResetControls()
    if IsValid(self.WagNum) then self.WagNum:Remove() end
    if IsValid(self.Mode) then self.Mode:Remove() end
    self.WagNum = self.CountRow:Add("DNumSlider")
    self.WagNum:Dock(TOP)
    self.WagNum:SetDecimals(0)
    self.WagNum.Label:SetVisible(false)
    self.WagNum.TextArea:SetWide(25)
    local valueChanged = self.WagNum.ValueChanged
    self.WagNum.ValueChanged = function(slider, value)
        valueChanged(slider, value)
        if not self.Updating then self:OnWagonCount(slider:GetValue()) end
    end

    self.Mode = self.ModeRow:Add("ExtSpawnerListOption")
    self.Mode:Dock(TOP)
    self.Mode:DockMargin(0, 10, 0, 0)
    self.Mode:SetTall(30)
    self.Mode.Label:SetVisible(false)
    self.Mode.ComboBox:SetFont("MEL.Spawner.Button")
end

function PANEL:PerformLayout(_, height)
    -- Keep all three selectors reachable even on a short screen.
    local size = math.min(150, height - 220)
    if size == self.ImageSize then return end
    self.ImageSize = size
    self.Image:SetVisible(size >= 60)
    if size >= 60 then
        local margin = (200 - size) / 2
        self.Image:DockMargin(margin, 10, margin, 0)
        self.Image:SetTall(size)
    end
end

function PANEL:RefreshLanguage()
    self.TypeRow:SetText(Metrostroi.GetPhrase("Common.Spawner.Type"))
    self.CountRow:SetText(Metrostroi.GetPhrase("Spawner.WagNum"))
    self.ModeRow:SetText(Metrostroi.GetPhrase("Common.Spawner.SpawnMode"))
end

function PANEL:SetTrains(trains)
    self.Train:Clear()
    self.TrainIDs = {}
    for _, train in ipairs(trains) do
        self.TrainIDs[train.class] = self.Train:AddChoice(train.title, train.class)
    end
    self.Train:SetEnabled(#trains > 0)
end

function PANEL:SelectTrain(class)
    local id = self.TrainIDs[class]
    self.Updating = true
    if id then self.Train:ChooseOptionID(id) end
    self.Updating = false
    self.Train:SetTooltip(id and self.Train:GetOptionText(id) or nil)
    local image = class and "vgui/entities/" .. class:gsub("_custom$", "") or fallbackImage
    self.Image:SetImage(image, fallbackImage)
end

function PANEL:SetWagons(limits, count)
    self.Updating = true
    if self.WagNum:GetMin() ~= limits.min or self.WagNum:GetMax() ~= limits.max then
        self.WagNum:SetMinMax(limits.min, limits.max)
        self.WagNum:SetEnabled(limits.min < limits.max)
    end
    self.WagNum:SetValue(count)
    self.Updating = false
end

return vgui.Register("ExtSpawnerSidebar", PANEL, "DPanel")
