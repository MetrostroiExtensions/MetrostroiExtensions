local PANEL = {}
local muted = Color(145, 145, 145, 210)

function PANEL:Init()
    self:SetSize(200, 50)
    self:SetPaintBackground(false)
    self.Label = self:Add("DLabel")
    self.Label:Dock(TOP)
    self.Label:SetTall(20)
end

function PANEL:SetText(text)
    self.Label:SetText(text or "")
    self:UpdateAvailability()
end

-- The stock ChangeCallback API can disable a control independently of MEL rules.
function PANEL:SetDisabled(disabled)
    self.CallbackDisabled = disabled
    self:UpdateAvailability()
end

function PANEL:SetEnabled(enabled)
    self:SetDisabled(not enabled)
end

function PANEL:SetFieldDisabled(disabled, reason)
    self.RuleDisabled = disabled
    self.DisabledReason = disabled and reason or nil
    self:UpdateAvailability()
end

function PANEL:UpdateAvailability()
    local control = self.Control
    if not control then return end
    local disabled = self.CallbackDisabled or self.RuleDisabled or false
    local reason = self.DisabledReason
    self.IsFieldDisabled = disabled
    control:SetEnabled(not disabled)
    if control.SetDisabled then control:SetDisabled(disabled) end
    control:SetMouseInputEnabled(not disabled)
    control:SetAlpha(disabled and 130 or 255)
    if disabled and control.CloseMenu then control:CloseMenu() end

    local text = self.Label:GetText()
    self.Label:SetTextColor(disabled and muted or nil)
    self:SetTooltip(reason and (text .. "\n" .. reason) or text)
    self:SetTooltipDelay(disabled and 0.2 or 1)
    control:SetTooltip(reason)
    control:SetTooltipDelay(0.2)
end

-- Programmatic updates must not look like additional user input. Public SetValue
-- still fires the normal change event when called by a train's callback.
function PANEL:Display(value)
    self.Displaying = true
    self:SetValue(value)
    self.Displaying = false
end

function PANEL:Changed(value)
    if not self.Displaying and self.OnChanged then self:OnChanged(value) end
end

return vgui.Register("ExtSpawnerBaseOption", PANEL, "DPanel")
