local PANEL = {}

function PANEL:Init()
    self:SetSize(320, 104)
    self:Center()
    self:SetDrawOnTop(true)
    self:MakePopup()

    self.createButton = self:Add("DButton")
    self.createButton:Dock(BOTTOM)
    self.createButton:SetIcon("icon16/add.png")
    self.createButton:SetDisabled(true)
    self.nameLabel = self:Add("DLabel")
    self.nameLabel:Dock(LEFT)
    self.nameEdit = self:Add("DTextEntry")
    self.nameEdit:Dock(FILL)
    self.nameEdit:DockMargin(0, 6, 0, 10)
    self.nameEdit.OnChange = function(edit)
        self.createButton:SetDisabled(string.Trim(edit:GetText()) == "")
    end
    local function submit()
        local name = string.Trim(self.nameEdit:GetText())
        if name ~= "" and self:OnCreatePressed(name) ~= false then self:Close() end
    end
    self.createButton.DoClick = submit
    self.nameEdit.OnEnter = submit
    self:RefreshLanguage()
    self.nameEdit:RequestFocus()
end

function PANEL:RefreshLanguage()
    self:SetTitle(Metrostroi.GetPhrase("Spawner.PresetCreator.Title"))
    self.nameLabel:SetText(Metrostroi.GetPhrase("Spawner.PresetCreator.NameLabel"))
    self.nameLabel:SizeToContentsX(10)
    self.nameEdit:SetPlaceholderText(Metrostroi.GetPhrase("Spawner.PresetCreator.NamePlaceholder"))
    self.createButton:SetText(Metrostroi.GetPhrase("Spawner.PresetCreator.CreateButton"))
end

function PANEL:OnCreatePressed(name) end

return vgui.Register("ExtSpawnerPresetCreatorDialog", PANEL, "DFrame")
