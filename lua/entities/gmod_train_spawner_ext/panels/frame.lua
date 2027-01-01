local PANEL = {}

function PANEL:Init()
    self:SetDeleteOnClose(true)
    self:ShowCloseButton(false)
    self:SetDraggable(true)
    self:SetSizable(true)
    self:SetScreenLock(true)
    self:SetCookieName("MetrostroiExtSpawnerRoot")

    self.Presets = self:Add("ExtSpawnerPresetsMenu")
    self.Actions = self:Add("ExtSpawnerActionBar")
    self.Sidebar = self:Add("ExtSpawnerSidebar")
    self.Options = self:Add("ExtSpawnerOptionsPanel")
    self.Actions.Cancel.DoClick = function() self:Close() end
    self:RefreshLanguage()
    self:Center()
end

function PANEL:LoadCookies()
    self:SetMinWidth(math.min(655, ScrW()))
    self:SetMinHeight(math.min(700, ScrH()))
    local width = math.Clamp(self:GetCookieNumber("width", 655), self:GetMinWidth(), ScrW())
    local height = math.Clamp(self:GetCookieNumber("height", 700), self:GetMinHeight(), ScrH())
    self:SetSize(width, height)
end

function PANEL:OnSizeChanged(width, height)
    if not self.Options then return end
    self:SetCookie("width", width)
    self:SetCookie("height", height)
end

function PANEL:RefreshLanguage()
    self:SetTitle(Metrostroi.GetPhrase("Spawner.Title"))
    self.Sidebar:RefreshLanguage()
    self.Actions:RefreshLanguage()
    self.Presets:RefreshLanguage()
    self.Options:RefreshLanguage()
end

return vgui.Register("ExtSpawnerFrame", PANEL, "DFrame")
