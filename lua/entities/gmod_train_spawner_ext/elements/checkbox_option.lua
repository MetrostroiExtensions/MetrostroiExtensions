local PANEL = {}

function PANEL:Init()
    self.CheckBox = self:Add("DCheckBox")
    self.Control = self.CheckBox
    self.CheckBox:SetPos(0, 20)
    self.CheckBox.OnChange = function(_, value) self:Changed(value) end
end

function PANEL:SetValue(checked)
    self.CheckBox:SetValue(checked)
end

function PANEL:GetChecked()
    return self.CheckBox:GetChecked()
end

PANEL.GetValue = PANEL.GetChecked

return vgui.Register("ExtSpawnerCheckboxOption", PANEL, "ExtSpawnerBaseOption")
