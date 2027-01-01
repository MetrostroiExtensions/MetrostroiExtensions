local PANEL = {}

local function button(parent, side, width, icon)
    local item = parent:Add("DButton")
    item:Dock(side)
    item:DockMargin(0, 5, 0, 5)
    item:SetWide(width)
    item:SetIcon("icon16/" .. icon .. ".png")
    item:SetFont("MEL.Spawner.Button")
    return item
end

function PANEL:Init()
    self:SetPaintBackground(false)
    self:Dock(BOTTOM)
    self:SetTall(40)
    self:DockMargin(10, 0, 10, 0)
    self.Cancel = button(self, LEFT, 100, "cross")
    self.Spawn = button(self, RIGHT, 150, "accept")
    self.Spawn:SetDisabled(true)
end

function PANEL:RefreshLanguage()
    self.Cancel:SetText(Metrostroi.GetPhrase("Spawner.Close"))
    self.Spawn:SetText(Metrostroi.GetPhrase("Spawner.Spawn"))
end

return vgui.Register("ExtSpawnerActionBar", PANEL, "DPanel")
