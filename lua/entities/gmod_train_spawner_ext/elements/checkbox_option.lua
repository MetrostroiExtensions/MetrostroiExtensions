PANEL = {}

local DISABLED_LABEL_COLOR = Color(145, 145, 145, 210)

function PANEL:Init()
	self:SetName("ExtSpawnerCheckboxOption")
	self.IsFieldDisabled = false
	self.BaseTooltip = ""
	self:SetSize(200, 50)
	self:SetPaintBackground(false)
	self.Label = vgui.Create("DLabel", self)
	self.Label:Dock(TOP)
	self.CheckBox = vgui.Create("DCheckBox", self)
	self.CheckBox:SetPos(0, 20)
end

function PANEL:SetText(text)
	self.BaseTooltip = text or ""
	self.Label:SetText(self.BaseTooltip)
	self:SetTooltip(self.BaseTooltip)
	self:SetTooltipDelay(1)
end

function PANEL:SetFieldDisabled(disabled, reason)
	self.IsFieldDisabled = disabled and true or false
	self.CheckBox:SetEnabled(not self.IsFieldDisabled)
	self.CheckBox:SetDisabled(self.IsFieldDisabled)
	self.CheckBox:SetCursor(self.IsFieldDisabled and "no" or "hand")
	self.CheckBox:SetAlpha(self.IsFieldDisabled and 130 or 255)

	if self.IsFieldDisabled then
		self.Label:SetTextColor(DISABLED_LABEL_COLOR)
		local tip = isstring(reason) and reason ~= "" and (self.BaseTooltip .. "\n" .. reason) or self.BaseTooltip
		self:SetTooltip(tip)
		self:SetTooltipDelay(0.2)
		self.CheckBox:SetTooltip(isstring(reason) and reason ~= "" and reason or nil)
		self.CheckBox:SetTooltipDelay(0.2)
	else
		self.Label:SetTextColor(nil)
		self:SetTooltip(self.BaseTooltip)
		self:SetTooltipDelay(1)
		self.CheckBox:SetTooltip(nil)
	end
end

function PANEL:SetValue(checked)
	self.CheckBox:SetValue(checked)
end

return vgui.Register("ExtSpawnerCheckboxOption", PANEL, "DPanel")
