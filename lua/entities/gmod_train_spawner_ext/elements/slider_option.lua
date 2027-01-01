local PANEL = {}

function PANEL:Init()
    self.Slider = self:Add("DNumSlider")
    self.Control = self.Slider
    self.Slider:Dock(FILL)
    -- The caption is above the slider. The stock layout reserves half its width.
    self.Slider.Label:SetVisible(false)
    self.Slider.OnValueChanged = function(_, value) self:Changed(value) end
end

function PANEL:SetDecimals(decimals)
    self.Slider:SetDecimals(decimals)
end

function PANEL:SetMin(min)
    self.Slider:SetMin(min)
end

function PANEL:SetMax(max)
    self.Slider:SetMax(max)
end

function PANEL:SetDefaultValue(default)
    self.Slider:SetDefaultValue(default)
end

function PANEL:SetValue(value)
    self.Slider:SetValue(value)
end

function PANEL:GetValue()
    return self.Slider:GetValue()
end

return vgui.Register("ExtSpawnerSliderOption", PANEL, "ExtSpawnerBaseOption")
