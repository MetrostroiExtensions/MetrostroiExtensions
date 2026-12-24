PANEL = {}

local DISABLED_LABEL_COLOR = Color(145, 145, 145, 210)
local DISABLED_OPTION_TEXT_COLOR = Color(145, 145, 145, 210)
local DISABLED_OPTION_BG_COLOR = Color(215, 215, 215, 130)

function PANEL:Init()
	self:SetName("ExtSpawnerListOption")
	self.OptionByData = {}
	self.DisabledOptions = {}
	self.IsFieldDisabled = false
	self.BaseTooltip = ""
	self.FirstId = nil
	self:SetSize(200, 50)
	self:SetPaintBackground(false)
	self.Label = vgui.Create("DLabel", self)
	self.Label:Dock(TOP)
	self.ComboBox = vgui.Create("DComboBox", self)
	self.ComboBox:Dock(TOP)
	self.ComboBox:SetSize(0, 30)
	self.ComboBox:SetSortItems(true)

	local parent = self
	function self.ComboBox:OpenMenu(pControlOpener)
		if parent.IsFieldDisabled then return end
		if pControlOpener and pControlOpener == self.TextEntry then return end
		if #self.Choices == 0 then return end

		if IsValid(self.Menu) then
			self.Menu:Remove()
			self.Menu = nil
		end

		CloseDermaMenus()
		self.Menu = DermaMenu(false, self)

		local ordered = {}
		if self:GetSortItems() then
			for k, v in SortedPairsByValue(self.Choices) do
				ordered[#ordered + 1] = {id = k, text = v}
			end
		else
			for k, v in ipairs(self.Choices) do
				ordered[#ordered + 1] = {id = k, text = v}
			end
		end

		for _, entry in ipairs(ordered) do
			local k, v = entry.id, entry.text
			local data = self:GetOptionData(k)
			local disabledReason = parent.DisabledOptions and parent.DisabledOptions[data]

			if disabledReason then
				local option = self.Menu:AddOption(v, function() end)
				option.OnMousePressed = function() end
				option.OnMouseReleased = function() end
				option.DoClick = function() end
				option.DoClickInternal = function() end
				option:SetCursor("no")
				option:SetTextColor(DISABLED_OPTION_TEXT_COLOR)
				option.UpdateColours = function(btn)
					return btn:SetTextStyleColor(DISABLED_OPTION_TEXT_COLOR)
				end
				if isstring(disabledReason) and disabledReason ~= "" then
					option:SetTooltip(disabledReason)
					option:SetTooltipDelay(0.15)
				end
				option.Paint = function(btn, w, h)
					surface.SetDrawColor(DISABLED_OPTION_BG_COLOR)
					surface.DrawRect(1, 1, w - 2, h - 2)
					return false
				end
			else
				local option = self.Menu:AddOption(v, function() self:ChooseOption(v, k) end)
				if self.ChoiceIcons and self.ChoiceIcons[k] then
					option:SetIcon(self.ChoiceIcons[k])
				end
			end
		end

		local x, y = self:LocalToScreen(0, self:GetTall())
		self.Menu:SetMinimumWidth(self:GetWide())
		self.Menu:Open(x, y, false, self)
	end
end

function PANEL:SetText(text)
	self.BaseTooltip = text or ""
	self.Label:SetText(self.BaseTooltip)
	self:SetTooltip(self.BaseTooltip)
	self:SetTooltipDelay(1)
end

function PANEL:SetDisabledOptions(disabledMap)
	self.DisabledOptions = disabledMap or {}
end

function PANEL:SetFieldDisabled(disabled, reason)
	self.IsFieldDisabled = disabled and true or false
	self.ComboBox:SetEnabled(not self.IsFieldDisabled)
	self.ComboBox:SetDisabled(self.IsFieldDisabled)
	self.ComboBox:SetCursor(self.IsFieldDisabled and "no" or "hand")
	self.ComboBox:SetAlpha(self.IsFieldDisabled and 130 or 255)

	if self.IsFieldDisabled then
		self.Label:SetTextColor(DISABLED_LABEL_COLOR)
		local tip = isstring(reason) and reason ~= "" and (self.BaseTooltip .. "\n" .. reason) or self.BaseTooltip
		self:SetTooltip(tip)
		self:SetTooltipDelay(0.2)
		self.ComboBox:SetTooltip(isstring(reason) and reason ~= "" and reason or nil)
		self.ComboBox:SetTooltipDelay(0.2)
		if IsValid(self.ComboBox.Menu) then
			self.ComboBox.Menu:Remove()
			self.ComboBox.Menu = nil
		end
	else
		self.Label:SetTextColor(nil)
		self:SetTooltip(self.BaseTooltip)
		self:SetTooltipDelay(1)
		self.ComboBox:SetTooltip(nil)
	end
end

function PANEL:GetFirstEnabledData(preferredDataList)
	if istable(preferredDataList) then
		for _, data in ipairs(preferredDataList) do
			if data ~= nil and self.OptionByData[data] and not self.DisabledOptions[data] then
				return data
			end
		end
	end

	for id = 1, #self.ComboBox.Choices do
		local data = self.ComboBox:GetOptionData(id)
		if data ~= nil and not self.DisabledOptions[data] then
			return data
		end
	end
end

function PANEL:SetValue(data)
	-- Set and select default value
	if self.OptionByData[data] then
		self.ComboBox:ChooseOptionID(self.OptionByData[data])
	else
		-- Some trains dynamically change the list contents
		-- This often depends on skin registry, or wagon count (Ezh3 RU1 with older wagons coupled)
		-- So we want to set something here, if the saved option was not found
		self.ComboBox:ChooseOptionID(1)
	end
end

function PANEL:AddChoice(value, data)
	self.OptionByData[data] = self.ComboBox:AddChoice(value, data)
end

return vgui.Register("ExtSpawnerListOption", PANEL, "DPanel")
