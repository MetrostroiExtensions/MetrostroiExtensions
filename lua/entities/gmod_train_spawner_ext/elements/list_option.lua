local PANEL = {}
local muted = Color(145, 145, 145, 210)

-- Preserve the stock menu (modal parents, sorting, icons) for unrestricted lists.
local function openRestrictedMenu(combo, disabled)
    combo:CloseMenu()
    if #combo.Choices == 0 then return end
    local menu = DermaMenu(false, combo)
    combo.Menu = menu
    local iterator = combo:GetSortItems() and SortedPairsByValue or ipairs
    for i, label in iterator(combo.Choices) do
        local reason = disabled[combo:GetOptionData(i) or i]
        local item = menu:AddOption(label, function() combo:ChooseOptionID(i) end)
        if reason then
            -- A disabled DMenuOption still needs mouse input for its tooltip.
            item.OnMousePressed = function() end
            item.OnMouseReleased = function() end
            item.DoClick = function() end
            item.DoClickInternal = function() end
            item:SetCursor("no")
            item:SetTooltip(reason)
            item:SetTooltipDelay(0.15)
            item.UpdateColours = function(button) button:SetTextStyleColor(muted) end
            item.Paint = function(_, w, h)
                surface.SetDrawColor(215, 215, 215, 130)
                surface.DrawRect(1, 1, w - 2, h - 2)
            end
        elseif combo.ChoiceIcons and combo.ChoiceIcons[i] then
            item:SetIcon(combo.ChoiceIcons[i])
        end
    end
    local x, y = combo:LocalToScreen(0, combo:GetTall())
    menu:SetMinimumWidth(combo:GetWide())
    menu:Open(x, y, false, combo)
    combo:OnMenuOpened(menu)
end

function PANEL:Init()
    self.OptionByData = {}
    self.ComboBox = self:Add("DComboBox")
    self.Control = self.ComboBox
    self.ComboBox:Dock(FILL)
    local open = self.ComboBox.OpenMenu
    self.ComboBox.OpenMenu = function(combo, opener)
        if self.IsFieldDisabled then return end
        if not self.DisabledOptions or not next(self.DisabledOptions) then return open(combo, opener) end
        openRestrictedMenu(combo, self.DisabledOptions)
    end
    self.ComboBox.OnSelect = function(_, index, _, data)
        self:Changed(data or index)
    end
end

function PANEL:SetDisabledOptions(disabled)
    self.DisabledOptions = disabled
end

function PANEL:Clear()
    self.ComboBox:Clear()
    self.OptionByData = {}
    self.FirstId = nil
end

function PANEL:AddChoice(text, data, select, icon)
    local index = self.ComboBox:AddChoice(text, data, false, icon)
    data = data or index
    self.OptionByData[data] = index
    self.FirstId = self.FirstId or data
    if select then self:ChooseOptionID(index) end
    return index
end

-- Some trains rebuild the underlying DComboBox directly in ChangeCallback.
function PANEL:Reindex()
    local combo = self.ComboBox
    local replaced = self.IndexedChoices ~= combo.Choices
    self.IndexedChoices = combo.Choices
    local keys = {}
    self.OptionByData = {}
    for index in ipairs(combo.Choices) do
        local data = combo:GetOptionData(index) or index
        keys[index] = data
        self.OptionByData[data] = index
    end
    self.FirstId = keys[1]
    return keys, replaced
end

function PANEL:GetSelectedID()
    return self.ComboBox:GetSelectedID()
end

function PANEL:GetSelected()
    return self.ComboBox:GetSelected()
end

function PANEL:GetOptionText(index)
    return self.ComboBox:GetOptionText(index)
end

function PANEL:GetOptionData(index)
    return self.ComboBox:GetOptionData(index)
end

function PANEL:ChooseOptionID(index)
    if self.ComboBox:GetOptionText(index) ~= nil then self.ComboBox:ChooseOptionID(index) end
end

function PANEL:GetValue()
    local index = self:GetSelectedID()
    return index and (self:GetOptionData(index) or index)
end

function PANEL:SetValue(data)
    local index = self.OptionByData[data]
    if not index or (self:GetOptionData(index) or index) ~= data then
        self:Reindex()
        index = self.OptionByData[data]
    end
    self:ChooseOptionID(index or 1)
end

return vgui.Register("ExtSpawnerListOption", PANEL, "ExtSpawnerBaseOption")
