local PANEL = {}

function PANEL:Init()
    self:DockMargin(-3, -6, -3, 0)
    self.Open = self:Add("DButton")
    self.Open:Dock(LEFT)
    self.Open:SetIsMenu(true)
    self.Open:SetPaintBackground(false)
    self.Open.DoClick = function() self:OpenPresets() end
end

function PANEL:ClosePopups()
    if IsValid(self.Menu) then self.Menu:Remove() end
    if IsValid(self.Dialog) then self.Dialog:Close() end
end

function PANEL:RefreshLanguage()
    if IsValid(self.Menu) then self.Menu:Remove() end
    if IsValid(self.Dialog) then self.Dialog:RefreshLanguage() end
    self.Open:SetText(Metrostroi.GetPhrase("Spawner.Presets"))
    self.Open:SizeToContentsX(20)
end

function PANEL:OpenPresets()
    if IsValid(self.Menu) then self.Menu:Remove() return end
    if IsValid(self.Dialog) then self.Dialog:MakePopup() return end
    local menu = DermaMenu(false, self)
    self.Menu = menu
    local presets = self:GetPresets()
    for _, preset in ipairs(presets) do
        menu:AddOption(preset.name, function() self:ApplyPreset(preset) end)
    end
    if #presets > 0 then menu:AddSpacer() end

    menu:AddOption(Metrostroi.GetPhrase("Spawner.NewPreset"), function()
        local dialog = self:GetParent():Add("ExtSpawnerPresetCreatorDialog")
        self.Dialog = dialog
        dialog.OnCreatePressed = function(_, name) return self:CreatePreset(name) end
    end):SetIcon("icon16/add.png")
    menu:AddOption(Metrostroi.GetPhrase("Spawner.ManagePresets"), function()
        local dialog = self:GetParent():Add("ExtSpawnerPresetManagerDialog")
        self.Dialog = dialog
        for _, preset in ipairs(presets) do dialog:AddPreset(preset.name, preset) end
        dialog.DeletePreset = function(_, preset) return self:DeletePreset(preset) end
    end):SetIcon("icon16/cog_edit.png")
    local x, y = self.Open:LocalToScreen(0, self.Open:GetTall())
    menu:Open(x, y, false, self.Open)
end

return vgui.Register("ExtSpawnerPresetsMenu", PANEL, "DMenuBar")
