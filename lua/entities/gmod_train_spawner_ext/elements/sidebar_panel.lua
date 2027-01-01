local PANEL = {}

function PANEL:Init()
    self:Dock(TOP)
    self:SetSize(200, 70)
    self:DockMargin(10, 0, 10, 0)
    self:SetPaintBackground(false)
    self.Label = self:Add("DLabel")
    self.Label:SetFont("MEL.Spawner.Label")
    self.Label:Dock(TOP)
    self.Label:DockMargin(0, 10, 0, 0)
end

function PANEL:SetText(text)
    self.Label:SetText(text)
end

return vgui.Register("ExtSpawnerSidebarPanel", PANEL, "DPanel")
