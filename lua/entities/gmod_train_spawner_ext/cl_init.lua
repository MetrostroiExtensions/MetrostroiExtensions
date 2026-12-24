include("shared.lua")
local utils = include("utils.lua")
local SidebarPanel = include("elements/sidebar_panel.lua")
local ListOption = include("elements/list_option.lua")
local CheckboxOption = include("elements/checkbox_option.lua")
local SliderOption = include("elements/slider_option.lua")
local PresetCreatorDialog = include("elements/preset_creator_dialog.lua")
local PresetManagerDialog = include("elements/preset_manager_dialog.lua")
-- used then there is no spawnmenu image for entity
local BACKUP_TRAIN_IMAGE = "vgui/entities/gmod_subway_none"
local DEFAULT_WIDTH = utils.resizeWidth(655)
local DEFAULT_HEIGHT = utils.resizeHeight(700)
local currentSettings = {
	options = {}
}

local panelRegistry = {}
local entityTypes = {}
local entityTypesIndexes = {}
surface.CreateFont("Arial15Bold", {
	font = "Arial",
	extended = true,
	size = 15,
	weight = 700,
	blursize = 0,
	scanlines = 0,
	antialias = true,
	underline = false,
	italic = false,
	strikeout = false,
	symbol = false,
	rotary = false,
	shadow = false,
	additive = false,
	outline = false,
})

surface.CreateFont("Arial17", {
	font = "Arial", -- Use the font-name which is shown to you by your operating system Font Viewer.
	extended = true,
	size = 17,
	weight = 500,
	blursize = 0,
	scanlines = 0,
	antialias = true,
	underline = false,
	italic = false,
	strikeout = false,
	symbol = false,
	rotary = false,
	shadow = false,
	additive = false,
	outline = false,
})

surface.CreateFont("Arial20Bold", {
	font = "Arial", -- Use the font-name which is shown to you by your operating system Font Viewer.
	extended = true,
	size = 20,
	weight = 800,
	blursize = 0,
	scanlines = 0,
	antialias = true,
	underline = false,
	italic = false,
	strikeout = false,
	symbol = false,
	rotary = false,
	shadow = false,
	additive = false,
	outline = false,
})

surface.CreateFont("Arial30Bold", {
	font = "Arial", -- Use the font-name which is shown to you by your operating system Font Viewer.
	extended = true,
	size = 30,
	weight = 1000,
	blursize = 0,
	scanlines = 0,
	antialias = true,
	underline = false,
	italic = false,
	strikeout = false,
	symbol = false,
	rotary = false,
	shadow = false,
	additive = false,
	outline = false,
})

local function saveLatestSettings()
	utils.preset.saveLatest(currentSettings)
end

local function drawMenuBar(frame)
	panelRegistry.menuBar = vgui.Create("DMenuBar", frame)
	panelRegistry.menuBar:DockMargin(-3, -6, -3, 0)
	panelRegistry.presetsMenu = panelRegistry.menuBar:AddMenu(Metrostroi.GetPhrase("Spawner.Presets"))
end

local function getEntityTypes()
	entityTypes = {}
	entityTypesIndexes = {}
	for _, class in pairs(MEL.TrainClasses or {}) do
		local entityTable = MEL.getEntTable(class)
		if not entityTable or not istable(entityTable.Spawner) then continue end
		local spawnableEntities = list.Get("SpawnableEntities") or {}
		local entityList = spawnableEntities[class]
		local displayName = nil
		if entityList then
			displayName = entityList.PrintName
		elseif entityTable.Spawner and entityTable.Spawner.Name then
			displayName = entityTable.Spawner.Name
		elseif entityTable.SubwayTrain and entityTable.SubwayTrain.Name and entityTable.SubwayTrain.Manufacturer then
			displayName = string.format("%s (%s)", entityTable.SubwayTrain.Name, entityTable.SubwayTrain.Manufacturer)
		else
			displayName = class
		end

		entityTypes[class] = displayName or class
	end

	-- Keep the menu usable even if no train entries were registered because
	-- another recipe failed to load.
	if next(entityTypes) == nil then
		for class, entityList in pairs(list.Get("SpawnableEntities") or {}) do
			local stored = scripted_ents.GetStored(class)
			local entTable = stored and stored.t
			if not entTable or not istable(entTable.Spawner) then continue end
			entityTypes[class] = (entityList and entityList.PrintName) or entTable.Spawner.Name or class
		end
	end

end

local optionsPanelsRegistry = {}
local optionsRegistry = {}
local searchSectionsRegistry = {}
local isAllDraw = false

local CYRILLIC_UPPER_TO_LOWER = {
	["А"]="а",["Б"]="б",["В"]="в",["Г"]="г",["Д"]="д",["Е"]="е",["Ё"]="ё",["Ж"]="ж",
	["З"]="з",["И"]="и",["Й"]="й",["К"]="к",["Л"]="л",["М"]="м",["Н"]="н",["О"]="о",
	["П"]="п",["Р"]="р",["С"]="с",["Т"]="т",["У"]="у",["Ф"]="ф",["Х"]="х",["Ц"]="ц",
	["Ч"]="ч",["Ш"]="ш",["Щ"]="щ",["Ъ"]="ъ",["Ы"]="ы",["Ь"]="ь",["Э"]="э",["Ю"]="ю",["Я"]="я"
}

local function toLowerUTF8(str)
	if not isstring(str) or str == "" then return "" end
	str = string.lower(str)
	return (string.gsub(str, "[\208\209][\128-\191]", function(ch)
		return CYRILLIC_UPPER_TO_LOWER[ch] or ch
	end))
end

local function buildOptionSearchText(option, panel, sectionTitle, subsectionTitle)
	local parts = {
		option.Translation or "",
		option.Name or "",
		sectionTitle or "",
		subsectionTitle or "",
	}
	if IsValid(panel) and panel.ComboBox and istable(panel.ComboBox.Choices) then
		for _, choiceText in ipairs(panel.ComboBox.Choices) do
			parts[#parts + 1] = tostring(choiceText)
		end
	end
	return toLowerUTF8(table.concat(parts, " "))
end

local function applySearchFilter(rawQuery)
	local query = toLowerUTF8(string.Trim(rawQuery or ""))
	local isFiltering = query ~= ""

	if IsValid(panelRegistry.searchClearBtn) then
		panelRegistry.searchClearBtn:SetVisible(isFiltering)
	end

	for _, sectionEntry in ipairs(searchSectionsRegistry) do
		local sectionVisible = false
		for _, subEntry in ipairs(sectionEntry.subsections) do
			local subVisible = false
			for _, optEntry in ipairs(subEntry.options) do
				if IsValid(optEntry.panel) then
					local match = (not isFiltering) or (string.find(optEntry.searchText, query, 1, true) ~= nil)
					optEntry.panel:SetVisible(match)
					if match then subVisible = true end
				end
			end
			if IsValid(subEntry.header) then
				subEntry.header:SetVisible(subVisible)
			end
			if subVisible then sectionVisible = true end
		end
		if IsValid(sectionEntry.header) then
			sectionEntry.header:SetVisible(sectionVisible)
		end
	end

	if IsValid(panelRegistry.layout) then
		panelRegistry.layout:InvalidateLayout(true)
		panelRegistry.layout:Layout()
	end
	if IsValid(panelRegistry.scrollPanel) then
		panelRegistry.scrollPanel:InvalidateLayout(true)
		if isFiltering and IsValid(panelRegistry.scrollPanel.VBar) then
			panelRegistry.scrollPanel.VBar:SetScroll(0)
		end
	end
end
local isPopulatingValues = false
local isEvaluatingConflicts = false

local function translateConflictReason(reason, sourceField)
	if isstring(reason) and reason ~= "" then
		local phrase = Metrostroi.GetPhrase(reason)
		if phrase and phrase ~= reason then return phrase end
		return reason
	end

	local opt = sourceField and optionsRegistry[sourceField]
	local fieldTitle = opt and opt.Translation or sourceField or ""
	local prefix = Metrostroi.GetPhrase("Spawner.Conflict.IncompatibleWith")
	if not prefix or prefix == "Spawner.Conflict.IncompatibleWith" then
		prefix = "Несовместимо с: "
	end
	return prefix .. fieldTitle
end

local function valueMatchesSpec(currentVal, spec, getCurrentValue)
	if not istable(spec) then return false end
	if isfunction(spec.predicate) then
		return spec.predicate(currentVal, getCurrentValue) and true or false
	end
	if istable(spec.values) then
		for _, v in ipairs(spec.values) do
			if currentVal == v then return true end
		end
		return false
	end
	if istable(spec.notValues) then
		if currentVal == nil then return false end
		for _, v in ipairs(spec.notValues) do
			if currentVal == v then return false end
		end
		return true
	end
	return false
end

local function resolveOptionDataIndex(entClass, fieldName, valName)
	local classMappings = MEL.SpawnerFieldMappings and MEL.SpawnerFieldMappings[entClass]
	local mapping = classMappings and classMappings[fieldName]
	if mapping and mapping.list_elements and mapping.list_elements[valName] ~= nil then
		return mapping.list_elements[valName]
	end
	local panel = optionsPanelsRegistry[fieldName]
	if panel and panel.OptionByData and panel.OptionByData[valName] ~= nil then
		return valName
	end
	return nil
end

local function evaluateConflicts(changedField)
	if isEvaluatingConflicts or not isAllDraw or isPopulatingValues then return end
	local entClass = currentSettings.entityClass
	if not entClass then return end

	local rules = MEL.SpawnerConflicts and MEL.SpawnerConflicts[entClass]
	if not istable(rules) or #rules == 0 then
		for _, panel in pairs(optionsPanelsRegistry) do
			if IsValid(panel) then
				if panel.SetDisabledOptions then panel:SetDisabledOptions(nil) end
				if panel.SetFieldDisabled then panel:SetFieldDisabled(false) end
			end
		end
		return
	end

	isEvaluatingConflicts = true

	local function getCurrentValue(fieldName)
		return currentSettings.options[fieldName]
	end

	local maxPasses = 4
	for _ = 1, maxPasses do
		local disabledOptionsByField = {}
		local disabledFields = {}
		local fallbackByField = {}

		local function applyForbid(targetSpec, reasonText)
			if not istable(targetSpec) or not targetSpec.field then return end
			local fieldName = targetSpec.field
			if targetSpec.disableField then
				if not disabledFields[fieldName] then
					disabledFields[fieldName] = reasonText
				end
				return
			end

			if istable(targetSpec.values) then
				disabledOptionsByField[fieldName] = disabledOptionsByField[fieldName] or {}
				for _, valName in ipairs(targetSpec.values) do
					local dataIdx = resolveOptionDataIndex(entClass, fieldName, valName)
					if dataIdx ~= nil and not disabledOptionsByField[fieldName][dataIdx] then
						disabledOptionsByField[fieldName][dataIdx] = reasonText
					end
				end
			end

			if targetSpec.fallback ~= nil and fallbackByField[fieldName] == nil then
				fallbackByField[fieldName] = targetSpec.fallback
			end
		end

		for _, rule in ipairs(rules) do
			if rule.type == "forbid" then
				local whenSpec = rule.when
				local targetSpec = rule.target
				if istable(whenSpec) and istable(targetSpec) and whenSpec.field then
					if valueMatchesSpec(getCurrentValue(whenSpec.field), whenSpec, getCurrentValue) then
						local reason = translateConflictReason(rule.reason, whenSpec.field)
						applyForbid(targetSpec, reason)
					end
				end
			elseif rule.type == "mutex" then
				local aSpec = rule.a
				local bSpec = rule.b
				if istable(aSpec) and istable(bSpec) and aSpec.field and bSpec.field then
					local aActive = valueMatchesSpec(getCurrentValue(aSpec.field), aSpec, getCurrentValue)
					local bActive = valueMatchesSpec(getCurrentValue(bSpec.field), bSpec, getCurrentValue)

					if aActive and bActive then
						if changedField == bSpec.field then
							applyForbid(aSpec, translateConflictReason(rule.reasonA or rule.reason, bSpec.field))
						else
							applyForbid(bSpec, translateConflictReason(rule.reasonB or rule.reason, aSpec.field))
						end
					elseif aActive then
						applyForbid(bSpec, translateConflictReason(rule.reasonB or rule.reason, aSpec.field))
					elseif bActive then
						applyForbid(aSpec, translateConflictReason(rule.reasonA or rule.reason, bSpec.field))
					end
				end
			end
		end

		for fieldName, panel in pairs(optionsPanelsRegistry) do
			if not IsValid(panel) then continue end
			if panel.SetDisabledOptions then
				panel:SetDisabledOptions(disabledOptionsByField[fieldName])
			end
			if panel.SetFieldDisabled then
				local fieldReason = disabledFields[fieldName]
				panel:SetFieldDisabled(fieldReason ~= nil, fieldReason)
			end
		end

		local anyChanged = false
		for fieldName, disabledMap in pairs(disabledOptionsByField) do
			local panel = optionsPanelsRegistry[fieldName]
			if not IsValid(panel) or not panel.GetFirstEnabledData or disabledFields[fieldName] then continue end

			local curVal = currentSettings.options[fieldName]
			local curData = resolveOptionDataIndex(entClass, fieldName, curVal)
			if curData ~= nil and disabledMap[curData] then
				local preferred = {}
				if fallbackByField[fieldName] ~= nil then
					preferred[#preferred + 1] = resolveOptionDataIndex(entClass, fieldName, fallbackByField[fieldName])
				end
				preferred[#preferred + 1] = resolveOptionDataIndex(entClass, fieldName, "None")
				preferred[#preferred + 1] = resolveOptionDataIndex(entClass, fieldName, "Empty")
				preferred[#preferred + 1] = resolveOptionDataIndex(entClass, fieldName, "Random")

				local nextData = panel:GetFirstEnabledData(preferred)
				if nextData ~= nil and nextData ~= curData then
					panel:SetValue(nextData)
					anyChanged = true
				end
			end
		end

		if not anyChanged then break end
	end

	isEvaluatingConflicts = false
end

local function updateListSettingsDecorator(name, callback)
	return function(self, index, value, data)
		if isAllDraw and callback then callback(self, optionsPanelsRegistry) end
		local mappedValue = nil
		local mapping = MEL.SpawnerFieldMappings[currentSettings.entityClass][name]
		if mapping and mapping.list_elements_indexed then mappedValue = mapping.list_elements_indexed[data] end
		currentSettings.options[name] = mappedValue or data
		if isAllDraw and not isPopulatingValues then evaluateConflicts(name) end
	end
end

local function createList(option)
	local elements = option.Elements
	if isfunction(elements) then elements = elements() end
	-- Don't create empty or invalid list since it can break something
	if not istable(elements) or #elements == 0 and table.Count(elements) == 0 then return end
	local setting = panelRegistry.layout:Add(ListOption)
	setting.ComboBox.OnSelect = updateListSettingsDecorator(option.Name, option.ChangeCallback)
	setting:SetText(option.Translation)
	for i, value in pairs(elements) do
		if not setting.FirstId then setting.FirstId = i end
		setting:AddChoice(value, i)
	end
	return setting
end

local function updateCheckboxSettingsDecorator(name, callback)
	return function(self, value) 
		if isAllDraw and callback then callback(self, optionsPanelsRegistry) end

		currentSettings.options[name] = value 
		if isAllDraw and not isPopulatingValues then evaluateConflicts(name) end
	end
end

local function createCheckbox(option)
	local setting = panelRegistry.layout:Add(CheckboxOption)
	setting:SetText(option.Translation)
	setting.CheckBox.OnChange = updateCheckboxSettingsDecorator(option.Name, option.ChangeCallback)
	return setting
end

local function updateSliderSettingsDecorator(name, callback)
	return function(self, value)
		if isAllDraw and callback then callback(self, optionsPanelsRegistry) end
		currentSettings.options[name] = value
		if isAllDraw and not isPopulatingValues then evaluateConflicts(name) end
	end
end

local function createSlider(option)
	local setting = panelRegistry.layout:Add(SliderOption)
	setting:SetText(option.Translation)
	setting:SetDecimals(option.Decimals)
	setting:SetMin(option.Min)
	setting:SetMax(option.Max)
	setting.Slider.OnValueChanged = updateSliderSettingsDecorator(option.Name, option.ChangeCallback)
	if option.Default then setting:SetDefaultValue(option.Default) end
	return setting
end

local function aggregateBySection(spawner)
	local bySection = {
		Default = {}
	}

	for i, option in pairs(spawner) do
		if not option.Section then
			option.Section = "Default"
		elseif not bySection[option.Section] then
			bySection[option.Section] = {}
		end

		-- TODO: refactor. ugly... maybe do it recursivly as tree?
		if not option.Subsection then option.Subsection = "Default" end
		if not bySection[option.Section][option.Subsection] then bySection[option.Section][option.Subsection] = {} end
		table.insert(bySection[option.Section][option.Subsection], option)
	end
	return bySection
end

local function drawOptions(options, targetList, sectionTitle, subsectionTitle)
	if not options then
		-- TODO: why?
		return
	end

	-- First pass: create and not call any callbacks
	for _, option in pairs(options) do
		createFunction = nil
		if option.Name == "SpawnMode" then
			-- special case for spawnMode combobox
			-- without this Metrostroi Advanced would break everything
			panelRegistry.spawnMode:Clear()
			-- just in case
			optionsPanelsRegistry.SpawnMode = panelRegistry.spawnMode
			for i, value in pairs(option.Elements) do
				panelRegistry.spawnMode:AddChoice(value, i)
			end

			-- FIXME: forgive me god wtf is this shit lol
			local mapping = MEL.SpawnerFieldMappings[currentSettings.entityClass][option.Name]
			local valueID = mapping and mapping.list_elements[currentSettings.options[option.Name]] or nil
			panelRegistry.spawnMode:ChooseOptionID(valueID or option.Default or 1)
			panelRegistry.spawnMode.OnSelect = updateListSettingsDecorator(option.Name)
			continue
		end

		if option.Type == "List" then
			createFunction = createList
		elseif option.Type == "Boolean" then
			createFunction = createCheckbox
		elseif option.Type == "Slider" then
			createFunction = createSlider
		else
			continue
		end

		local panel = createFunction(option)
		if not panel then continue end
		optionsPanelsRegistry[option.Name] = panel
		optionsRegistry[option.Name] = option
		if targetList then
			targetList[#targetList + 1] = {
				panel = panel,
				searchText = buildOptionSearchText(option, panel, sectionTitle, subsectionTitle),
			}
		end
	end
end

local function getSectionTranslation(sectionName)
	local sectionNameFormated = Format("Entities.%s.Spawner.Section.%s", currentSettings.entityClass, sectionName)
	local langName = Metrostroi.GetPhrase(sectionNameFormated)
	if langName == sectionNameFormated then
		sectionNameFormated = Format("Spawner.Section.%s", sectionName)
		langName = Metrostroi.GetPhrase(sectionNameFormated)
	end
	
	return langName == sectionNameFormated and sectionName or langName
end

local function drawSubsections(subsections, sectionEntry, sectionTitle)
	-- draw Default subsection first without section label
	local defaultSub = { header = nil, options = {} }
	drawOptions(subsections.Default, defaultSub.options, sectionTitle, "")
	sectionEntry.subsections[#sectionEntry.subsections + 1] = defaultSub
	subsections.Default = nil
	-- draw all other subsections
	for sectionName, options in pairs(subsections) do
		local subTitle = getSectionTranslation(sectionName)
		local subsectionPanel = panelRegistry.layout:Add("DPanel")
		subsectionPanel.OwnLine = true
		subsectionPanel:SetPaintBackground(false)
		subsectionPanel:SetTall(utils.resizeHeight(30))
		subsectionPanel:SetWide(utils.resizeWidth(200))
		subsectionLabel = subsectionPanel:Add("DLabel")
		subsectionLabel:SetText(subTitle)
		subsectionLabel:SetFont("Arial20Bold")
		subsectionLabel:Dock(BOTTOM)
		local subEntry = { header = subsectionPanel, options = {} }
		drawOptions(options, subEntry.options, sectionTitle, subTitle)
		sectionEntry.subsections[#sectionEntry.subsections + 1] = subEntry
	end
end

local function drawSections(sections)
	isAllDraw = false
	optionsPanelsRegistry = {}
	optionsRegistry = {}
	searchSectionsRegistry = {}
	-- draw Default section first without section label
	local defaultSection = { header = nil, subsections = {} }
	drawSubsections(sections.Default, defaultSection, "")
	searchSectionsRegistry[#searchSectionsRegistry + 1] = defaultSection
	sections.Default = nil
	-- draw all other sections
	for sectionName, subsections in pairs(sections) do
		local secTitle = getSectionTranslation(sectionName)
		local sectionPanel = panelRegistry.layout:Add("DPanel")
		sectionPanel.OwnLine = true
		sectionPanel:SetPaintBackground(false)
		sectionPanel:SetTall(utils.resizeHeight(60))
		sectionPanel:SetWide(utils.resizeWidth(200))
		sectionLabel = sectionPanel:Add("DLabel")
		sectionLabel:SetText(secTitle)
		sectionLabel:SetFont("Arial30Bold")
		sectionLabel:Dock(BOTTOM)
		local secEntry = { header = sectionPanel, subsections = {} }
		drawSubsections(subsections, secEntry, secTitle)
		searchSectionsRegistry[#searchSectionsRegistry + 1] = secEntry
	end

	-- Some trains rely on this (e.g. Ezh3 RU1)
	optionsPanelsRegistry.WagNum = panelRegistry.wagonCount
	isAllDraw = true
	isPopulatingValues = true
	-- Second pass: create and call all of callbacks, select values and of that shit
	for name, setting in pairs(optionsPanelsRegistry) do
		if name == "SpawnMode" or name == "WagNum" then continue end
		local option = optionsRegistry[name]
		if not setting or not option then continue end
		if option.ChangeCallback then option.ChangeCallback(setting.ComboBox or setting.Slider or setting.CheckBox, optionsPanelsRegistry) end
		-- FIXME: Dynamically created options (e.g. Attach508t on RU1) are not saving their value
		-- Possibly because they populate their list after that invocation below
		local default_value = nil
		-- remember that we can deal with boolean values. so if we can't really use one-liner here
		if currentSettings.options[name] ~= nil then
			local mapping = MEL.SpawnerFieldMappings[currentSettings.entityClass][name]
			default_value = mapping and mapping.list_elements[currentSettings.options[name]] or currentSettings.options[name]
		elseif option.Default ~= nil then
			default_value = option.Default
		elseif setting.FirstId then
			default_value = setting.FirstId
		else
			default_value = 1
		end

		setting:SetValue(default_value)
	end
	isPopulatingValues = false
	evaluateConflicts(nil)
end

local function applyPresetFactory(presetName)
	return function()
		local preset_table = utils.preset.presets[currentSettings.entityClass][presetName]
		isPopulatingValues = true
		for option_name, option_value in pairs(preset_table.options) do
			local option_panel = optionsPanelsRegistry[option_name]
			if option_panel then
				local panel_name = option_panel:GetName()
				local mapping = MEL.SpawnerFieldMappings[currentSettings.entityClass][option_name]
				local mapping_value = mapping and mapping.list_elements[option_value] or nil
				local discovered_value = nil
				if panel_name == "ExtSpawnerCheckboxOption" or panel_name == "ExtSpawnerSliderOption" then
					discovered_value = option_value
				elseif mapping_value then
					discovered_value = mapping_value
				elseif option_panel.OptionByData and option_panel.OptionByData[option_value] then
					discovered_value = option_value
				end

				if discovered_value ~= nil then
					if option_name == "SpawnMode" then
						-- FIXME: weird special case...
						option_panel:ChooseOptionID(discovered_value)
					else
						option_panel:SetValue(discovered_value)
					end
				end
			end
		end
		isPopulatingValues = false
		evaluateConflicts(nil)

		notification.AddLegacy(Metrostroi.GetPhrase("Spawner.PresetApplied"), NOTIFY_HINT, 2)
	end
end

local drawPresets
local function createPreset(_, name)
	presetSettings = table.Copy(currentSettings)
	presetSettings.name = name
	utils.preset.saveNew(Format("preset_%s_%s", utils.preset.safe_name(name), os.date("%Y_%m_%d-%H_%M_%S", os.time())), presetSettings)
	-- TODO: Not so efficient :)
	drawPresets()
end

function drawPresets()
	utils.preset.discover()
	panelRegistry.presetsMenu:Clear()

	for name, presetTable in pairs(utils.preset.presets[currentSettings.entityClass] or {}) do
		panelRegistry.presetsMenu:AddOption(presetTable.name or name, applyPresetFactory(name))
	end

	panelRegistry.presetsMenu:AddSpacer()

	panelRegistry.createNewPreset = panelRegistry.presetsMenu:AddOption(Metrostroi.GetPhrase("Spawner.NewPreset"), function()
		local presetCreatorDialog = vgui.CreateFromTable(PresetCreatorDialog, panelRegistry.rootFrame)
		presetCreatorDialog.OnCreatePressed = createPreset
	end)
	panelRegistry.createNewPreset:SetIcon("icon16/add.png")

	panelRegistry.presetsManageMenu = panelRegistry.presetsMenu:AddOption(Metrostroi.GetPhrase("Spawner.ManagePresets"), function ()
		local presetManagerDialog = vgui.CreateFromTable(PresetManagerDialog, panelRegistry.rootFrame)
		for name, presetTable in pairs(utils.preset.presets[currentSettings.entityClass] or {}) do
			presetManagerDialog:AddPreset(presetTable.name or name, presetTable)
		end
		presetManagerDialog.UpdateCallback = function()
			drawPresets()
		end
	end)
	panelRegistry.presetsManageMenu:SetIcon("icon16/cog_edit.png")
end

local function updateWagonCountSliderRange(numSlider)
	if not numSlider or not numSlider.SetMax then return end

	local minWagons = 2
	local maxWagonsPerTrain = math.max(GetGlobalInt("metrostroi_maxwagons"), 1)
	local maxWagons = maxWagonsPerTrain
	if minWagons >= maxWagons then minWagons = maxWagons end

	numSlider:SetMin(minWagons)
	numSlider:SetMax(maxWagons)
	numSlider:SetValue(math.Clamp(numSlider:GetValue(), minWagons, maxWagons))
	return minWagons, maxWagons
end

local function entityTypeCallback(self, index, value)
	if currentSettings.entityClass then saveLatestSettings() end
	currentSettings.entityClass = self:GetOptionData(index)
	panelRegistry.rootFrame:SetCookie("lastEntityType", currentSettings.entityClass)
	currentSettings.options = {}
	-- try to load saved settings
	local savedSettings = utils.preset.loadLatest(currentSettings.entityClass)
	if savedSettings then currentSettings = savedSettings end
	updateWagonCountSliderRange(panelRegistry.wagonCount)
	-- if this is custom entity we should use spawnmenu image of original entity
	local image = string.format("vgui/entities/%s", currentSettings.entityClass)
	image = string.Replace(image, "_custom", "")
	panelRegistry.entityImage:SetImage(image, BACKUP_TRAIN_IMAGE)
	panelRegistry.layout:Clear()
	if IsValid(panelRegistry.searchBox) then
		panelRegistry.searchBox:SetValue("")
	end
	if IsValid(panelRegistry.searchClearBtn) then
		panelRegistry.searchClearBtn:SetVisible(false)
	end

	drawPresets()

	local spawner = MEL.getEntTable(currentSettings.entityClass).Spawner
	local sections = aggregateBySection(utils.convertToNamedFormat(spawner))
	drawSections(sections)
	-- FIXME: really weird hack here...
	-- do not even ask why that works and why IconLayout doesn't want to work right without this
	panelRegistry.rootFrame:SetTall(panelRegistry.rootFrame:GetTall() - 1)
	timer.Simple(0, function() panelRegistry.rootFrame:SetTall(panelRegistry.rootFrame:GetTall() + 1) end)
end

local function drawSidebar(frame)
	local panel = vgui.Create("DPanel", frame)
	panel:SetPaintBackground(false)
	panel:Dock(LEFT)
	panel:SetSize(utils.resizeWidth(200), 0)
	-- Image of wagon type
	panelRegistry.entityImage = vgui.Create("DImage", panel)
	panelRegistry.entityImage:SetSize(utils.resizeWidth(150), utils.resizeWidth(150))
	panelRegistry.entityImage:DockMargin(utils.resizeWidth(25), utils.resizeHeight(10), utils.resizeWidth(25), 0)
	panelRegistry.entityImage:Dock(TOP)
	panelRegistry.entityImage:SetImage("vgui/entities/gmod_subway_81-717_mvm")
	-- PANEL Entity type chooser
	local entityTypePanel = panel:Add(SidebarPanel)
	entityTypePanel:SetText(Metrostroi.GetPhrase("Common.Spawner.Type"))
	panelRegistry.entityTypeComboBox = vgui.Create("DComboBox", entityTypePanel)
	panelRegistry.entityTypeComboBox:Dock(TOP)
	panelRegistry.entityTypeComboBox:DockMargin(0, 10, 0, 0)
	panelRegistry.entityTypeComboBox:SetSize(0, utils.resizeHeight(30))
	panelRegistry.entityTypeComboBox:SetFont("Arial15Bold")
	panelRegistry.entityTypeComboBox:SetTextColor()
	local counter = 1
	for entityType, displayName in SortedPairs(entityTypes) do
		if hook.Run("Metrostroi.Spawner.RestrictTypeOnClient", entityType) then continue end

		entityTypesIndexes[entityType] = counter
		panelRegistry.entityTypeComboBox:AddChoice(displayName, entityType)
		counter = counter + 1
	end

	panelRegistry.entityTypeComboBox.OnSelect = entityTypeCallback
	-- PANEL Wagon count chooser
	local wagonCountPanel = panel:Add(SidebarPanel)
	wagonCountPanel:SetText(Metrostroi.GetPhrase("Spawner.WagNum"))
	panelRegistry.wagonCount = vgui.Create("DNumSlider", wagonCountPanel)
	panelRegistry.wagonCount:Dock(TOP)
	panelRegistry.wagonCount:SetDecimals(0)

	local minWagons, maxWagons = updateWagonCountSliderRange(panelRegistry.wagonCount)
	panelRegistry.wagonCount:SetValue(math.Clamp(panelRegistry.rootFrame:GetCookie("wagonCount", 2), minWagons, maxWagons ))
	-- WARNING: HACKS AHEAD!
	-- We don't need label here, cause we got it on top as wagonCountLabel. Can we reuse this label? probably.
	panelRegistry.wagonCount.Label:SetSize(0, 0)
	-- Default TextArea is tooooooo wide (45 pixels). Wagon count is usually in single digit values, so 16 pixels is enough
	panelRegistry.wagonCount.TextArea:SetWide(utils.resizeWidth(16))
	-- PerformLayout of DNumSlider resets size of Label again
	-- https://github.com/Facepunch/garrysmod/blob/2303e61a5ea696dba22140cdda0549bb6a1a2487/garrysmod/lua/vgui/dnumslider.lua#L159
	function panelRegistry.wagonCount.PerformLayout()
	end

	function panelRegistry.wagonCount:OnValueChanged(value)
		value = math.Round(value, 0)
		panelRegistry.rootFrame:SetCookie("wagonCount", value)
		self:SetValue(value)
	end

	-- PANEL Spawn mode chooser
	local spawnModePanel = panel:Add(SidebarPanel)
	spawnModePanel:SetText(Metrostroi.GetPhrase("Common.Spawner.SpawnMode"))
	panelRegistry.spawnMode = vgui.Create("DComboBox", spawnModePanel)
	panelRegistry.spawnMode:Dock(TOP)
	panelRegistry.spawnMode:DockMargin(0, 10, 0, 0)
	panelRegistry.spawnMode:SetSize(0, utils.resizeHeight(30))
	panelRegistry.spawnMode:SetFont("Arial15Bold")
	panelRegistry.spawnMode:SetTextColor()
end

local function drawMain(frame)
	local container = vgui.Create("DPanel", frame)
	container:SetPaintBackground(false)
	container:Dock(FILL)

	local searchBar = vgui.Create("DPanel", container)
	searchBar:SetPaintBackground(false)
	searchBar:Dock(TOP)
	searchBar:SetTall(utils.resizeHeight(28))
	searchBar:DockMargin(0, 0, 0, utils.resizeHeight(6))

	local clearBtn = vgui.Create("DButton", searchBar)
	clearBtn:Dock(RIGHT)
	clearBtn:SetWide(utils.resizeWidth(28))
	clearBtn:DockMargin(utils.resizeWidth(4), 0, 0, 0)
	clearBtn:SetText("✕")
	clearBtn:SetVisible(false)
	panelRegistry.searchClearBtn = clearBtn

	local searchBox = vgui.Create("DTextEntry", searchBar)
	searchBox:Dock(FILL)
	local placeholder = Metrostroi.GetPhrase("Spawner.Search")
	if not placeholder or placeholder == "Spawner.Search" then
		placeholder = "Поиск по опциям..."
	end
	searchBox:SetPlaceholderText(placeholder)
	searchBox:SetUpdateOnType(true)
	searchBox.OnValueChange = function(self, value)
		applySearchFilter(value)
	end
	clearBtn.DoClick = function()
		searchBox:SetValue("")
		applySearchFilter("")
		searchBox:RequestFocus()
	end
	panelRegistry.searchBox = searchBox

	local panel = vgui.Create("DScrollPanel", container)
	panel:SetPaintBackground(true)
	panel:SetBackgroundColor(derma.Color("bg_color_sleep", panel))
	panel:Dock(FILL)
	panelRegistry.scrollPanel = panel
	panelRegistry.layout = vgui.Create("DIconLayout", panel)
	panelRegistry.layout:SetZPos(10)
	panelRegistry.layout:Dock(FILL)
	panelRegistry.layout:SetBorder(10)
	panelRegistry.layout:SetSpaceX(utils.resizeWidth(6))
	panelRegistry.layout:SetSpaceY(utils.resizeHeight(6))
	panelRegistry.layout:SetStretchWidth(true)
	panelRegistry.layout:SetStretchHeight(true)
	-- FIXME: why without this it doesn't work???
	for i = 1, 100 do
		local listItem = panelRegistry.layout:Add("DPanel")
		listItem:SetSize(200, 40)
		listItem:SetPaintBackground(false)
	end
end

local function spawn()
	saveLatestSettings()
	local settings = table.Copy(currentSettings)
	settings.Train = panelRegistry.entityTypeComboBox:GetOptionData(panelRegistry.entityTypeComboBox:GetSelectedID())
	settings.AutoCouple = true
	settings.wagonCount = math.Round(panelRegistry.wagonCount:GetValue(), 0)
	for name, value in pairs(settings.options) do
		local mapping = MEL.SpawnerFieldMappings[currentSettings.entityClass][name]
		if mapping and mapping.list_elements[value] then
			settings.options[name] = mapping.list_elements[value]
		else
			settings.options[name] = value
		end
	end

	-- needed for Metrostroi Advanced
	settings.WagNum = settings.wagonCount
	net.Start("train_spawner_open_ext")
	net.WriteTable(settings)
	net.SendToServer()
	local tool = LocalPlayer():GetTool("train_spawner_ext")
	tool.Settings = settings
	local ENT = MEL.getEntTable(tool.Settings.Train)
	if ENT and ENT.Spawner then tool.Train = ENT end
	panelRegistry.rootFrame:Close()
end

local function drawActionbar(frame)
	local panel = vgui.Create("DPanel", frame)
	panel:SetPaintBackground(false)
	panel:Dock(BOTTOM)
	panel:SetHeight(utils.resizeHeight(40))
	panel:DockMargin(utils.resizeWidth(10), 0, utils.resizeWidth(10), 0)
	local closeButton = vgui.Create("DButton", panel)
	closeButton:SetText(Metrostroi.GetPhrase("Spawner.Close"))
	closeButton:Dock(LEFT)
	closeButton:DockMargin(0, utils.resizeHeight(5), 0, utils.resizeHeight(5))
	closeButton:SetWide(utils.resizeWidth(100))
	closeButton:SetIcon("icon16/cross.png")
	closeButton:SetFont("Arial15Bold")
	closeButton.DoClick = function()
		saveLatestSettings()
		panelRegistry.rootFrame:Close()
	end

	local spawnButton = vgui.Create("DButton", panel)
	spawnButton:SetText(Metrostroi.GetPhrase("Spawner.Spawn"))
	spawnButton:Dock(RIGHT)
	spawnButton:DockMargin(0, utils.resizeHeight(5), 0, utils.resizeHeight(5))
	spawnButton:SetWide(utils.resizeWidth(150))
	spawnButton:SetIcon("icon16/accept.png")
	spawnButton:SetFont("Arial15Bold")
	spawnButton.DoClick = spawn
end

local function draw(frame)
	-- TODO: we don't need this right now, cause actionbar is not usable
	drawMenuBar(frame)
	drawActionbar(frame)
	drawSidebar(frame)
	drawMain(frame)
	local lastEntityType = panelRegistry.rootFrame:GetCookie("lastEntityType")
	local entityTypeIndex = entityTypesIndexes[lastEntityType] or 1
	-- FIXME: if we call this in same tick, max amount of options that we can have would be limited to amount of options on first draw.. wtf
	timer.Simple(0, function()
		if IsValid(panelRegistry.entityTypeComboBox) and panelRegistry.entityTypeComboBox:GetOptionText(entityTypeIndex) then
			panelRegistry.entityTypeComboBox:ChooseOptionID(entityTypeIndex)
		end
	end)
end

local function createRootFrame()
	getEntityTypes()
	if not panelRegistry.rootFrame or not panelRegistry.rootFrame:IsValid() then
		panelRegistry.rootFrame = vgui.Create("DFrame", nil, "metrostroi_ext_spawner")
		panelRegistry.rootFrame:SetDeleteOnClose(true)
		panelRegistry.rootFrame:SetTitle(Metrostroi.GetPhrase("Spawner.Title"))
		panelRegistry.rootFrame:SetDraggable(true)
		panelRegistry.rootFrame:SetMinWidth(DEFAULT_WIDTH)
		panelRegistry.rootFrame:SetMinHeight(DEFAULT_HEIGHT)
		panelRegistry.rootFrame:SetSizable(true)
		panelRegistry.rootFrame:MakePopup()
		panelRegistry.rootFrame:ShowCloseButton(false)
		panelRegistry.rootFrame.LoadCookies = function(self)
			-- overengineering?
			-- i wanted to preserve size of spawner window, but
			-- i changed my monitor and can't access "close" button now cause it's outside of my screen
			-- i hate bad UX, so i wrote this
			local width = self:GetCookie("width", DEFAULT_WIDTH)
			local height = self:GetCookie("height", DEFAULT_HEIGHT)
			self:SetWide(math.Clamp(width, DEFAULT_WIDTH, ScrW()))
			self:SetTall(math.Clamp(height, DEFAULT_HEIGHT, ScrH()))
		end

		panelRegistry.rootFrame:SetCookieName("MetrostroiExtSpawnerRoot")
		draw(panelRegistry.rootFrame)
		panelRegistry.rootFrame:Center()
		panelRegistry.rootFrame.OnSizeChanged = function(self)
			self:SetCookie("width", self:GetWide())
			self:SetCookie("height", self:GetTall())
		end
	end
end

net.Receive("MetrostroiTrainSpawner", createRootFrame)
net.Receive("MetrostroiMaxWagons", function()
	updateWagonCountSliderRange(panelRegistry.wagonCount)
end)
