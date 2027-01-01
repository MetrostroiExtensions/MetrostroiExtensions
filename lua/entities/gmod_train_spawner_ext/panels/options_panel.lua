local PANEL = {}
local controls = {
    List = "ExtSpawnerListOption",
    Boolean = "ExtSpawnerCheckboxOption",
    Slider = "ExtSpawnerSliderOption"
}

function PANEL:Init()
    self:Dock(FILL)
    self:SetBackgroundColor(derma.Color("bg_color_sleep", self))
    self.Empty = self:Add("DLabel")
    self.Empty:SetContentAlignment(5)
    self.Empty:SetFont("MEL.Spawner.Label")
    self.Empty:Dock(FILL)
    self.Scroll = self:Add("DScrollPanel")
    self.Scroll:Dock(FILL)
    -- The canvas owns the width. Only the grid should size itself to its children.
    self.Grid = self.Scroll:Add("DIconLayout")
    self.Grid:Dock(TOP)
    -- Two 200px fields still fit with a vertical scrollbar at 640px.
    self.Grid:SetBorder(4)
    self.Grid:DockMargin(0, 6, 0, 6)
    self.Grid:SetSpaceX(6)
    self.Grid:SetSpaceY(6)
    self.Grid:SetStretchWidth(false)
    self.Grid:SetStretchHeight(true)
end

local function heading(grid, group, level)
    if group.name == "Default" then return end
    local panel = grid:Add("DPanel")
    panel.OwnLine = true
    panel:SetPaintBackground(false)
    panel:SetSize(200, level == "Section" and 60 or 30)
    local label = panel:Add("DLabel")
    label:SetFont("MEL.Spawner." .. level)
    label:Dock(BOTTOM)
    label:SetTall(level == "Section" and 36 or 26)
    return {panel = panel, label = label, name = group.name}
end

-- Original skin callbacks use VGUI[field].ID, VGUI[id](value, disabled)
-- and iterate the numeric handlers to release a previous skin's defaults.
local function register(registry, name, widget, isList)
    local exposed = name == "SpawnMode" and widget.ComboBox or widget
    registry[name] = exposed
    local id = #registry + 1
    exposed.ID = id
    registry[id] = function(value, disabled, reset)
        if reset then
            if exposed.Disable then widget:SetEnabled(true) end
            exposed.Disable = nil
            return
        end
        if value ~= nil then
            if isList then widget:ChooseOptionID(value) else widget:SetValue(value) end
        end
        widget:SetEnabled(not disabled)
        exposed.Disable = disabled
    end
end

function PANEL:AddField(field, widget)
    local option = field.option
    widget = widget or self.Grid:Add(controls[field.type])
    self.Widgets[field.name] = widget
    register(self.Registry, field.name, widget, field.type == "List")
    if field.type == "List" then
        widget:Clear()
        for _, key in ipairs(field.keys) do
            widget:AddChoice(MEL.Language.GetSpawnerElementName(self.Class, option, key, field.elements), key)
        end
        widget:Reindex()
    elseif field.type == "Slider" then
        widget:SetDecimals(option.Decimals or 0)
        widget:SetMin(option.Min)
        widget:SetMax(option.Max)
        if option.Default ~= nil then widget:SetDefaultValue(option.Default) end
    end
    widget.OnChanged = function(_, data)
        if self.Widgets[field.name] == widget then self:OnChange(field, data) end
    end
    widget:SetText(MEL.Language.GetSpawnerFieldName(self.Class, option))
end

function PANEL:Build(class, fields, sidebar)
    self.Class, self.Fields = class, fields
    self.Widgets, self.Headings = {}, {}
    sidebar:ResetControls()
    self.Registry = {}
    -- Stock reserves the first two numeric handlers for the sidebar.
    register(self.Registry, "Train", sidebar.Train, true)
    register(self.Registry, "WagNum", sidebar.WagNum, false)
    self.Grid:Clear()
    self.Scroll:GetVBar():SetScroll(0)
    self.Sidebar = sidebar
    local mode = fields.byName.SpawnMode
    if mode then self:AddField(mode, sidebar.Mode) end
    for _, section in ipairs(fields.sections) do
        self.Headings[section] = heading(self.Grid, section, "Section")
        for _, subsection in ipairs(section.children) do
            self.Headings[subsection] = heading(self.Grid, subsection, "Subsection")
            for _, field in ipairs(subsection.children) do self:AddField(field) end
        end
    end
    self:RefreshHeadings()
    self:LayoutFields()
end

function PANEL:LayoutFields()
    local mode = self.Fields.byName.SpawnMode
    self.Sidebar.ModeRow:SetVisible(mode ~= nil and #mode.keys > 0)

    local hasOptions = false
    for _, section in ipairs(self.Fields.sections) do
        local hasSection = false
        for _, subsection in ipairs(section.children) do
            local hasFields = false
            for _, field in ipairs(subsection.children) do
                local visible = field.type ~= "List" or #field.keys > 0
                self.Widgets[field.name]:SetVisible(visible)
                hasFields = hasFields or visible
            end
            if self.Headings[subsection] then self.Headings[subsection].panel:SetVisible(hasFields) end
            hasSection = hasSection or hasFields
        end
        if self.Headings[section] then self.Headings[section].panel:SetVisible(hasSection) end
        hasOptions = hasOptions or hasSection
    end
    self.Empty:SetVisible(not hasOptions)
    self.Scroll:SetVisible(hasOptions)
    self.Grid:Layout()
    self.Scroll:InvalidateLayout()
end

function PANEL:RefreshHeadings()
    for _, item in pairs(self.Headings) do
        item.label:SetText(MEL.Language.GetSectionName(self.Class, item.name))
        item.label:SizeToContentsX()
        item.panel:SetWide(item.label:GetWide())
    end
end

function PANEL:RefreshLanguage()
    self.Empty:SetText(Metrostroi.GetPhrase("Spawner.NoOptions"))
    if not self.Fields then return end
    self:RefreshHeadings()
    for _, field in ipairs(self.Fields.order) do
        local widget = self.Widgets[field.name]
        widget:SetText(MEL.Language.GetSpawnerFieldName(self.Class, field.option))
        if field.type == "List" then
            local combo = widget.ComboBox
            combo:CloseMenu()
            field.elements = field:ReadElements()
            for index, key in ipairs(field.keys) do
                local text = MEL.Language.GetSpawnerElementName(self.Class, field.option, key, field.elements)
                if text then combo.Choices[index] = text end
            end
            combo:SetText(combo:GetOptionText(combo:GetSelectedID()) or "")
        end
    end
    self.Grid:Layout()
end

function PANEL:Display(values)
    for _, field in ipairs(self.Fields.order) do
        local widget = self.Widgets[field.name]
        local data = field:ToData(values[field.name])
        if data ~= nil and widget:GetValue() ~= data then widget:Display(data) end
    end
end

local function translate(class, fields, block)
    if isstring(block.reason) and block.reason ~= "" then return MEL.Language.Get(block.reason) end
    local source = fields.byName[block.source]
    local title = source and MEL.Language.GetSpawnerFieldName(class, source.option) or block.source
    return MEL.Language.Get("Spawner.Conflict.IncompatibleWith", "Incompatible with: ") .. title
end

function PANEL:ShowRestrictions(result)
    for _, field in ipairs(self.Fields.order) do
        local name = field.name
        local widget = self.Widgets[name]
        local block = result.disabled[name]
        if block or widget.RuleDisabled then
            widget:SetFieldDisabled(block ~= nil, block and translate(self.Class, self.Fields, block))
        end
        if field.type == "List" then
            local disabled
            if result.options[name] then
                disabled = {}
                for id, reason in pairs(result.options[name]) do
                    disabled[field:ToData(id)] = translate(self.Class, self.Fields, reason)
                end
            end
            widget:SetDisabledOptions(disabled)
        end
    end
end

return vgui.Register("ExtSpawnerOptionsPanel", PANEL, "DPanel")
