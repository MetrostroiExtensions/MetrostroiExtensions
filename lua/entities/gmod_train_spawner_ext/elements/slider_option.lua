PANEL = {}

local DISABLED_LABEL_COLOR = Color(145, 145, 145, 210)

function PANEL:Init()
	self:SetName("ExtSpawnerSliderOption")
	self.IsFieldDisabled = false
	self.BaseTooltip = ""
	self:SetSize(200, 50)
	self:SetPaintBackground(false)
	self.Label = vgui.Create("DLabel", self)
	self.Label:Dock(TOP)
	self.Slider = vgui.Create("DNumSlider", self)
	self.Slider:Dock(TOP)
	self.Slider:SetSize(0, 30)
	-- WARNING: HACKS AHEAD!
	-- We don't need label here, cause we got it on top. Can we reuse this label? probably
	self.Slider.Label:SetSize(0, 0)
	-- PerformLayout of DNumSlider resets size of Label again
	-- https://github.com/Facepunch/garrysmod/blob/2303e61a5ea696dba22140cdda0549bb6a1a2487/garrysmod/lua/vgui/dnumslider.lua#L159
	function self.Slider.PerformLayout()
	end
end

function PANEL:SetText(text)
	self.BaseTooltip = text or ""
	self.Label:SetText(self.BaseTooltip)
	self:SetTooltip(self.BaseTooltip)
	self:SetTooltipDelay(1)
end

function PANEL:SetFieldDisabled(disabled, reason)
	self.IsFieldDisabled = disabled and true or false
	self.Slider:SetEnabled(not self.IsFieldDisabled)
	self.Slider:SetMouseInputEnabled(not self.IsFieldDisabled)
	self.Slider:SetAlpha(self.IsFieldDisabled and 130 or 255)

	if self.IsFieldDisabled then
		self.Label:SetTextColor(DISABLED_LABEL_COLOR)
		local tip = isstring(reason) and reason ~= "" and (self.BaseTooltip .. "\n" .. reason) or self.BaseTooltip
		self:SetTooltip(tip)
		self:SetTooltipDelay(0.2)
	else
		self.Label:SetTextColor(nil)
		self:SetTooltip(self.BaseTooltip)
		self:SetTooltipDelay(1)
	end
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

return vgui.Register("ExtSpawnerSliderOption", PANEL, "DPanel")
