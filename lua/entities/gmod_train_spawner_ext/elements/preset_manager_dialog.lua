local PANEL = {}

function PANEL:Init()
    self:SetSize(500, 300)
    self:Center()
    self:SetDrawOnTop(true)
    self:MakePopup()
    self.deleteButton = self:Add("DButton")
    self.deleteButton:Dock(BOTTOM)
    self.deleteButton:SetIcon("icon16/table_delete.png")
    self.deleteButton:SetDisabled(true)
    self.deleteButton.DoClick = function() self:OnDelete() end

    self.listView = self:Add("DListView")
    self.listView:Dock(FILL)
    self.nameColumn = self.listView:AddColumn("")
    self.listView:SetMultiSelect(false)
    self.listView.OnRowSelected = function() self.deleteButton:SetDisabled(false) end
    self:RefreshLanguage()
end

function PANEL:RefreshLanguage()
    self:SetTitle(Metrostroi.GetPhrase("Spawner.PresetManager.Title"))
    self.nameColumn:SetName(Metrostroi.GetPhrase("Spawner.PresetManager.NameColumn"))
    self.deleteButton:SetText(Metrostroi.GetPhrase("Spawner.PresetManager.DeleteButton"))
end

function PANEL:OnDelete()
    local index, line = self.listView:GetSelectedLine()
    if not line or not self:DeletePreset(line.presetTable) then return end
    self.listView:RemoveLine(index)
    self.deleteButton:SetDisabled(true)
end

function PANEL:AddPreset(name, preset)
    self.listView:AddLine(name).presetTable = preset
end

return vgui.Register("ExtSpawnerPresetManagerDialog", PANEL, "DFrame")
