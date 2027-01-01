-- Copyright (C) 2025 Anatoly Raev
--
-- This program is free software: you can redistribute it and/or modify
-- it under the terms of the GNU Affero General Public License as
-- published by the Free Software Foundation, either version 3 of the
-- License, or (at your option) any later version.
--
-- This program is distributed in the hope that it will be useful,
-- but WITHOUT ANY WARRANTY; without even the implied warranty of
-- MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
-- GNU Affero General Public License for more details.
--
-- You should have received a copy of the GNU Affero General Public License
-- along with this program.  If not, see <https://www.gnu.org/licenses/>.
if SERVER then
    AddCSLuaFile()
    AddCSLuaFile("metrostroi/extensions/constants/spawner.lua")
end

if not MetrostroiExtensionsLib then MetrostroiExtensionsLib = {} end
MEL = MetrostroiExtensionsLib -- alias. 23 symbols vs 3. and we name it MetrostroiExtensionLib because there is fly's old Metrostroi Extensions.
if CLIENT and MEL.Profiler then MEL.Profiler.Stop("reload") end
local MEL_DEBUG_CONVAR = CreateConVar("metrostroi_ext_debug", 0, {FCVAR_ARCHIVE, FCVAR_REPLICATED,}, "Metrostroi Extensions Debug mode status. See https://metrostroiextensions.github.io/MetrostroiExtensions/recipe_basics/#debug- for more info.", 0, 1)
local fastLoad = SERVER and CreateConVar("metrostroi_ext_fast_load", 0, FCVAR_ARCHIVE, "Compile self-contained recipes directly on the server. Disabled in debug mode.", 0, 1)
local warmClocks = CLIENT and CreateClientConVar("metrostroi_ext_warmup_clocks", "1", true, false,
    "Warm up the station clock digit and dot models on separate frames.")
MEL.IsDebug = function()
    return MEL_DEBUG_CONVAR:GetBool() -- helps with autoreload, but may introduce problems. Disable in production!
end

MEL.Debug = MEL.IsDebug() -- DEPRECATED: Please use MEL.IsDebug function
MEL.BaseRecipies = {}
MEL.Recipes = {}
MEL.InjectStack = {}
MEL.RecipeSpecific = {} -- table with things, that can and should be shared between recipies
-- lookup table for train families
MEL.TrainFamilies = {
    -- for 717 we don't need to modify _custom entity, cause it's used just for spawner
    ["717"] = {"gmod_subway_81-717_lvz", "gmod_subway_81-717_mvm",},
    ["717_714"] = {"gmod_subway_81-717_lvz", "gmod_subway_81-717_mvm", "gmod_subway_81-714_lvz", "gmod_subway_81-714_mvm"},
    ["717_714_mvm"] = {"gmod_subway_81-717_mvm", "gmod_subway_81-714_mvm"},
    ["717_714_lvz"] = {"gmod_subway_81-717_lvz", "gmod_subway_81-714_lvz"},
    ["718_719"] = {"gmod_subway_81-718", "gmod_subway_81-719"},
}

MEL.InjectIntoSpawnedEnt = false -- temp global variable
MEL.FirstTimeInject = true -- temp global variable
MEL.EntTables = {}
MEL.MetrostroiClasses = {}
MEL.TrainClasses = {}
local backportsNeeded = Metrostroi.Version <= 1537278077
local LOG_PREFIX = "[MetrostroiExtensionsLib] "
local WARNING_COLOR = Color(255, 255, 0)
local DEBUG_COLOR = Color(255, 0, 191)
local INFO_COLOR = Color(0, 4, 255)
-- logger methods
local function printPrefix()
    if SERVER then
        MsgC(Color(0, 0, 255), "[Metrostroi", Color(0, 255, 0), "ExtensionsLib] ")
    else
        MsgC(Color(72, 120, 164), "[Metrostroi", Color(44, 131, 61), "ExtensionsLib] ")
    end
end

local function logDebug(format, ...)
    if MEL.IsDebug() then
        printPrefix()
        MsgC(DEBUG_COLOR, "Debug: ", Format(format, ...), "\n")
    end
end

function MEL._LogInfo(msg)
    printPrefix()
    MsgC(INFO_COLOR, "Info: ", color_white, msg, "\n")
end

function MEL._LogWarning(msg)
    printPrefix()
    MsgC(WARNING_COLOR, Format("Warning: %s\n", msg))
end

function MEL._LogError(msg)
    if RECIPE then
        ErrorNoHaltWithStack(Format("%s Error from recipe %s!: %s\n", LOG_PREFIX, RECIPE.ClassName, msg))
    else
        ErrorNoHaltWithStack(Format("%s Error!: %s\n", LOG_PREFIX, msg))
    end
end

function MEL.LogErrorFactory()
    return function(msg) MEL._LogError("error from recipe " .. RECIPE.ClassName .. ": " .. msg) end
end

function MEL.LogWarningFactory()
    return function(msg) MEL._LogWarning("warning from recipe " .. RECIPE.ClassName .. ": " .. msg) end
end

function MEL.LogInfoFactory()
    return function(msg) MEL._LogInfo("info from recipe " .. RECIPE.ClassName .. ": " .. msg) end
end

-- helper methods
function MEL.GetEntclass(ent_or_entclass)
    if not ent_or_entclass then
        MEL._LogError("please provide ent_or_entclass in GetEntclass")
        return
    end

    -- get entclass from ent table or from str entclass
    if istable(ent_or_entclass) then return ent_or_entclass.entclass end
    if isentity(ent_or_entclass) then return ent_or_entclass:GetClass() end
    return ent_or_entclass
end

-- load all methods
local methodModules = file.Find("metrostroi/extensions/*.lua", "LUA")
for _, moduleName in pairs(methodModules) do
    if SERVER then
        include("metrostroi/extensions/" .. moduleName)
        AddCSLuaFile("metrostroi/extensions/" .. moduleName)
    else
        include("metrostroi/extensions/" .. moduleName)
    end
end

MEL.ApplyBackports()

function MEL.GetEntsByTrainType(trainType)
    if not trainType then
        MEL._LogError("trainType in GetEntsByTrainType is nil! Check your recipies.")
        return {}
    end

    -- firstly, check if our train_type is table
    if istable(trainType) then
        local entclasses = {}
        for _, entclass in pairs(trainType) do
            if MEL.EntTables[entclass] then
                table.insert(entclasses, entclass)
            else
                MEL._LogWarning(Format("entity %s is not installed or doesn't exist, skipping...", tostring(entclass)))
            end
        end
        return entclasses
    end
    -- then check if our trainType is all
    if trainType == "all" then return MEL.TrainClasses end
    -- then try to find it as entity class
    if table.HasValue(MEL.MetrostroiClasses, trainType) then return {trainType} end
    -- then try to check it in lookup table
    -- why? just imagine 717: we have 5p, we have some other modifications
    -- and you probably don't want to have a new default 717 cabine in 7175p
    if MEL.TrainFamilies[trainType] then return MEL.TrainFamilies[trainType] end
    -- and finally try to find by searching train family in classname
    local entclasses = {}
    for _, entclass in pairs(MEL.MetrostroiClasses) do
        local containsTrainTypes, _ = string.find(entclass, trainType)
        if containsTrainTypes then table.insert(entclasses, entclass) end
    end

    if #entclasses == 0 then MEL._LogError("no entities for " .. trainType .. ". Perhaps a typo?") end
    return entclasses
end

local CURRENT_SCOPE

function MEL.DefineRecipe(name, train_type)
    if not CURRENT_SCOPE then
        -- Auto Refresh can execute a recipe without loadRecipe. Its remaining
        -- declarations need a table, but must not overwrite the live recipe.
        local detached = {}
        RECIPE = detached
        timer.Simple(0, function()
            if RECIPE == detached then RECIPE = nil end
        end)
        MEL._LogWarning(Format("Recipe %s loaded outside MEL. Use metrostroi_ext_reload to apply changes.", name))
        return
    end

    if CURRENT_SCOPE == "ts" then
        assert(not RECIPE, "expected one DefineRecipe per ts_ file")
        assert(type(name) == "string" and (isstring(train_type) or istable(train_type)), "expected recipe name and train type")
    end
    local class_name = MEL._RecipeClassName(name, train_type)

    if not MEL.BaseRecipies[class_name] then MEL.BaseRecipies[class_name] = {} end
    if not MEL.BaseRecipies[class_name][CURRENT_SCOPE] then MEL.BaseRecipies[class_name][CURRENT_SCOPE] = {} end
    RECIPE = MEL.BaseRecipies[class_name][CURRENT_SCOPE]
    RECIPE.TrainType = train_type
    RECIPE.Name = name
    RECIPE.ClassName = class_name
    RECIPE.Scope = CURRENT_SCOPE
end

local ignoreNames = {
    ["warning.lua"] = true,
    ["license.lua"] = true,
    ["WARNING.lua"] = true,
    ["LICENSE.lua"] = true,
}

local function findRecipeFiles(folder, recipe_files)
    local found_files, found_folders = file.Find(folder .. "/*", "LUA")
    for _, recipe_file in pairs(found_files) do
        if string.GetExtensionFromFilename(recipe_file) ~= "lua" or ignoreNames[recipe_file] or ignoreNames[string.lower(recipe_file)] then continue end
        table.insert(recipe_files, folder .. "/" .. recipe_file)
    end

    if found_folders and #found_folders > 0 then
        for _, found_folder in pairs(found_folders) do
            if found_folder == "disabled" then continue end
            findRecipeFiles(folder .. "/" .. found_folder, recipe_files)
        end
    end
end

local function createRecipeConVar(recipe)
    if not ConVarExists("metrostroi_ext_" .. recipe.ClassName) then
        -- add convar that will be able to disable that recipe on server
        CreateConVar("metrostroi_ext_" .. recipe.ClassName, 1, {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "Status of Metrostroi Extensions recipe \"" .. recipe.ClassName .. "\": " .. recipe.Description .. ".", 0, 1)
    end
end

-- RegisterSystem appends on some DLLs, even on a MEL reload.
MEL.RegisteredSimulationFiles = MEL.RegisteredSimulationFiles or {}
local function registerSimulationFile(path)
    if MEL.RegisteredSimulationFiles[path] then return end
    if path == "metrostroi/extensions/function_inject.lua" and Turbostroi.InternalInitializeTrain then
        -- SmileDoge v3.1 sends registered files in arbitrary order. Install the
        -- API in the worker's initial chunk, before it processes those files.
        local start = Turbostroi.InternalInitializeTrain
        local core = assert(file.Read(path, "LUA"), "missing " .. path)
        Turbostroi.InternalInitializeTrain = function(id, code)
            return start(id, code .. "\n" .. core)
        end
    else
        Turbostroi.RegisterSystem("MEL/" .. path, path)
    end
    MEL.RegisteredSimulationFiles[path] = true
end

local pendingRecipes
local function initRecipe(recipe)
    -- Init has always run even for disabled recipes. Some recipes publish
    -- shared helpers there. Server-side cl_ files only declare metadata.
    if not (SERVER and recipe.Scope == "cl") then recipe:Init() end
    createRecipeConVar(recipe)
    pendingRecipes[#pendingRecipes + 1] = recipe
end

local function activateRecipe(recipe)
    if SERVER and recipe.Scope == "cl" then return end
    if recipe.Scope == "ts" then
        MEL.SystemRecipes[recipe.ClassName] = recipe
        if Turbostroi and Turbostroi.RegisterSystem then
            registerSimulationFile("metrostroi/extensions/function_inject.lua")
            registerSimulationFile("metrostroi/extensions/turbostroi/bootstrap.lua")
            registerSimulationFile(recipe.FileName)
        end
        return
    end

    if recipe.BackportPriority then
        table.insert(MEL.InjectStack, 1, recipe)
    else
        table.insert(MEL.InjectStack, recipe)
    end
    for key, value in pairs(recipe.Specific) do
        MEL.RecipeSpecific[key] = value
    end
end

local function activateRecipes()
    -- The backport and ordinary passes share one decision per load.
    if not pendingRecipes then return end
    local active = MEL._ResolveRecipeDependencies(pendingRecipes)
    for _, recipe in ipairs(pendingRecipes) do
        if active[recipe.ClassName] then
            local ok, err = xpcall(activateRecipe, debug.traceback, recipe)
            if not ok then MEL._LogError(Format("failed to activate recipe %s: %s", recipe.ClassName, err)) end
        end
    end
    pendingRecipes = nil
end

local scopes = {
    ["ts_"] = true,
    ["sh_"] = true,
    ["sv_"] = true,
    ["cl_"] = true,
}

local function emptyInject() end

-- Direct compilation does not set GMod's relative include directory or
-- register a file for Auto Refresh. Keep the engine loader for those cases.
local function compileRecipe(filename)
    if not fastLoad or not fastLoad:GetBool() or MEL.IsDebug() or CURRENT_SCOPE == "ts" then return end
    local source = file.Read(filename, "LUA")
    if not source or source:find("include", 1, true) or source:find("AddCSLuaFile", 1, true) or source:find("CompileFile", 1, true) then return end
    local chunk = CompileString(source, "lua/" .. filename, false)
    if isfunction(chunk) then return chunk end
end

local function loadRecipe(filename)
    local File = string.GetFileFromFilename(filename)
    -- RECIPE is a legacy global. Clear it before every include so a malformed
    -- recipe cannot accidentally reuse the previous file's registration.
    RECIPE = nil
    CURRENT_SCOPE = scopes[string.sub(File, 1, 3)] and string.sub(File, 1, 2) or "sh"
    if CLIENT and (CURRENT_SCOPE == "ts" or CURRENT_SCOPE == "sv") then
        CURRENT_SCOPE = nil
        return
    end
    -- load recipe
    -- send shared or client recipe to client
    if SERVER and (CURRENT_SCOPE == "sh" or CURRENT_SCOPE == "cl") then AddCSLuaFile(filename) end

    local includeOk, includeError = xpcall(function()
        local chunk = compileRecipe(filename)
        if chunk then chunk() else include(filename) end
        if CURRENT_SCOPE == "ts" then
            assert(RECIPE and type(RECIPE.InjectSystem) == "function", "expected DefineRecipe and RECIPE:InjectSystem()")
        end
    end, debug.traceback)
    if not includeOk then
        MEL._LogError(Format("failed to load recipe file %s: %s", filename, includeError))
        RECIPE = nil
        CURRENT_SCOPE = nil
        return
    end

    if CLIENT and CURRENT_SCOPE == "sv" and not game.SinglePlayer() then
        MEL._LogError("ACHTUNG!!! SERVER RECIPE ON CLIENT!!!")
        RECIPE = nil
        CURRENT_SCOPE = nil
        return
    end

    if not RECIPE then
        MEL._LogWarning("looks like RECIPE table for " .. filename .. " is nil. Ensure that DefineRecipe was called (or ignore if this file is not a MEL recipe).")
        RECIPE = nil
        CURRENT_SCOPE = nil
        return
    end

    if not RECIPE.TrainType then
        MEL._LogError("looks like you forgot to specify train type for " .. filename .. ". Refusing to load it.")
        RECIPE = nil
        CURRENT_SCOPE = nil
        return
    end

    local recipe_file_name = string.sub(File, 1, string.find(File, "%.lua") - 1)
    if scopes[string.sub(File, 1, 3)] then recipe_file_name = string.sub(File, 4, string.find(File, "%.lua") - 1) end
    if RECIPE.Name ~= recipe_file_name then MEL._LogWarning(Format("recipe \"%s\" file name and name defined in DefineRecipe (%s) differs. Consider renaming your file.", recipe_file_name, RECIPE.Name)) end
    logDebug("[%s] loading recipe %s from %s", RECIPE.Scope, RECIPE.ClassName, filename)
    RECIPE.Description = RECIPE.Description or "No description"
    RECIPE.Specific = {}
    RECIPE.Init = RECIPE.Init or function() end
    RECIPE.BeforeInject = RECIPE.BeforeInject or function() end
    RECIPE.InjectNeeded = RECIPE.InjectNeeded or function() return true end
    RECIPE.Inject = RECIPE.Inject or emptyInject
    RECIPE.InjectSystem = RECIPE.InjectSystem or function() end
    RECIPE.InjectSpawner = RECIPE.InjectSpawner or function() end
    if not MEL.Recipes[RECIPE.ClassName] then MEL.Recipes[RECIPE.ClassName] = {} end
    if MEL.Recipes[RECIPE.ClassName][RECIPE.Scope] then
        MEL._LogError(Format("recipe with name \"%s\" and scope %s already exists. Refusing to load recipe from %s.", RECIPE.ClassName, RECIPE.Scope, filename))
        RECIPE = nil
        CURRENT_SCOPE = nil
        return
    end

    if CURRENT_SCOPE == "ts" then RECIPE.FileName = filename end
    MEL.Recipes[RECIPE.ClassName][RECIPE.Scope] = RECIPE
    -- initialize recipe
    if RECIPE.BackportPriority and backportsNeeded or not RECIPE.BackportPriority then initRecipe(RECIPE) end
    RECIPE = nil
    CURRENT_SCOPE = nil
end

local function discoverRecipies()
    if MEL._RestoreSpawnerFields then MEL._RestoreSpawnerFields() end
    MEL.SystemRecipes = {}
    pendingRecipes = {}
    -- load all recipies recursively
    MEL._LogInfo("loading recipies...")
    local recipe_files = {}
    findRecipeFiles("recipies", recipe_files)
    for _, recipe_file in pairs(recipe_files) do
        if not recipe_file then -- for some reason, recipe_file can be nil...
            continue
        end

        local ok, err = xpcall(function()
            loadRecipe(recipe_file)
        end, debug.traceback)
        if not ok then
            -- A broken recipe must not prevent the remaining recipes from
            -- loading, otherwise the client spawner may have no train list.
            RECIPE = nil
            CURRENT_SCOPE = nil
            MEL._LogError(Format("recipe loader failed for %s: %s", recipe_file, err))
        end
    end

    MEL._LogInfo(Format("loaded %d recipies", table.Count(MEL.Recipes)))
end

local prefixes = {
    ["gmod_subway"] = true,
    ["gmod_train_"] = true,
    ["gmod_track_"] = true
}

local clientRecipeFields = {"ClientProps", "ButtonMap", "ButtonMapCopy", "AutoAnims", "AutoAnimNames", "AutoAnimIndexes", "Lights"}
MEL.ClientRecipeDefaults = MEL.ClientRecipeDefaults or {}

local function saveClientRecipeDefaults(entclass, entTable)
    if not CLIENT or MEL.ClientRecipeDefaults[entclass] then return end
    local defaults = {}
    for _, field in ipairs(clientRecipeFields) do
        defaults[field] = entTable[field]
    end
    MEL.ClientRecipeDefaults[entclass] = table.Copy(defaults)
end

local function restoreClientRecipeDefaults()
    local function restore(entTable, defaults)
        local restored = table.Copy(defaults)
        for _, field in ipairs(clientRecipeFields) do
            entTable[field] = restored[field]
        end
    end

    for entclass, defaults in pairs(MEL.ClientRecipeDefaults) do
        local stored = scripted_ents.GetStored(entclass)
        if stored then restore(stored.t, defaults) end
    end
    for ent in pairs(Metrostroi.SpawnedTrains) do
        local defaults = MEL.ClientRecipeDefaults[ent:GetClass()]
        if defaults then restore(ent, defaults) end
        MEL._ResetClientPropVisibility(ent)
    end
end

local function getEntTables()
    -- Reset class lists so repeated calls (e.g. backports + main inject) do not duplicate entries
    MEL.MetrostroiClasses = {}
    MEL.TrainClasses = {}
    -- we are using this method cause default metrotroi table caused problems
    for entclass in pairs(scripted_ents.GetList()) do
        local prefix = string.sub(entclass, 1, 11)
        if prefixes[prefix] then
            table.insert(MEL.MetrostroiClasses, entclass)
            local ent_table = scripted_ents.GetStored(entclass).t
            ent_table.entclass = entclass -- add entclass for convience
            ent_table.spawner = MEL.GetSpawner(ent_table)
            saveClientRecipeDefaults(entclass, ent_table)
            MEL.EntTables[entclass] = ent_table
        end

        if prefix == "gmod_subway" then table.insert(MEL.TrainClasses, entclass) end
    end
end

function MEL.getEntTable(ent_class)
    if MEL.EntTables[ent_class] then return MEL.EntTables[ent_class] end
    local stored = scripted_ents.GetStored(ent_class)
    if not stored then return nil end
    local ent_table = stored.t
    ent_table.entclass = ent_class -- add entclass for convience
    MEL.EntTables[ent_class] = ent_table
    return ent_table
end

local function processRandomField(wagon, entclass, custom, name, data)
    local field_in_spawner = custom or (MEL.FindSpawnerField(entclass, name) ~= nil)
    if data.type_ == "List" then
        local elements_length = data.elements_length
        -- A shared choice only lives for one spawn or whole-train edit. Keep
        -- the original "Random" setting intact for the next use of the tool.
        local choices = data.perConsist and wagon.MELConsistChoices
        -- Initialize also calls TrainSpawnerUpdate, before the tool has
        -- supplied settings. Don't roll a hidden field once per car there.
        if data.perConsist and not choices and not field_in_spawner then return end
        local value = field_in_spawner and wagon:GetNW2Int(name, 1) or 1
        if value == 1 then
            if choices and choices[name] then
                value = choices[name]
            elseif data.distribution then
                value = MEL.Helpers.getWeightedRandomValue(data.distribution) + 1 -- +1 cause first is random, and we dont include it in distribution table
            elseif data.callback then
                value = data.callback(wagon, elements_length)
            else
                value = math.random(2, elements_length)
            end
            if choices then choices[name] = value end
        end

        wagon:SetNW2Int(name, value - 1)
    elseif data.type_ == "Slider" then
        local min = data.min
        local max = data.max
        local decimals = data.decimals
        local value = wagon:GetNW2Float(name, min)
        if not field_in_spawner or value == min then
            if decimals > 0 then
                wagon:SetNW2Float(name, math.Rand(min + 1 / decimals, max))
            else
                wagon:SetNW2Float(name, math.random(min + 1, max))
            end
        end
    end
end

local function randomFieldHelper(wagon, entclass)
    if entclass ~= wagon:GetClass() then return end
    math.randomseed(wagon.WagonNumber + wagon.SubwayTrain.EKKType)
    local custom = true
    if table.HasValue(MEL.TrainFamilies["717_714_mvm"], entclass) or table.HasValue(MEL.TrainFamilies["717_714_lvz"], entclass) then
        custom = wagon.CustomSettings and true or false
    end

    -- Resolve WagonType first so dependent callbacks (e.g., KVR pult skin / crane / equipment) see the final value
    if MEL.RandomFields[entclass]["WagonType"] then
        processRandomField(wagon, entclass, custom, "WagonType", MEL.RandomFields[entclass]["WagonType"])
    end

    for name, data in pairs(MEL.RandomFields[entclass]) do
        if name ~= "WagonType" then
            processRandomField(wagon, entclass, custom, name, data)
        end
    end

    math.randomseed(os.time())
end

local function injectRandomFieldHelper(entclass, entTable)
    if not MEL.RandomFields[entclass] then return end
    -- add helper inject to server TrainSpawnerUpdate in order to automaticly handle random value
    MEL.InjectIntoServerFunction(entclass, "TrainSpawnerUpdate", function(wagon, ...) randomFieldHelper(wagon, entclass) end, -1)
    -- and inject it to interim too
    if entTable.spawner and entTable.spawner.interim then MEL.InjectIntoServerFunction(entTable.spawner.interim, "TrainSpawnerUpdate", function(wagon, ...) randomFieldHelper(wagon, entclass) end, -1) end
end

local function injectAnimationReloadHelper(entclass, entTable)
    -- add helper inject reload all animations on UpdateWagonNumber
    -- we need this cause AnimateOverrides can change things like min/max on change of some wagon parameter
    if not entTable.UpdateWagonNumber then return end
    MEL.InjectIntoClientFunction(entclass, "UpdateWagonNumber", function(wagon, ...)
        for key, value in pairs(wagon.Anims or {}) do
            if MEL.AnimateOverrides[entclass] and isfunction(MEL.AnimateOverrides[entclass][key]) then
                wagon:Animate(key, value.val < 0.5 and 1 or 0) -- we need inverted value in order to reload anim
            end
        end
    end, 1)
end

local function injectFieldUpdateHelper(entclass)
    local rules = MEL.ClientPropHideRules[entclass]
    if not MEL.ClientPropsToReload[entclass] and not rules then return end
    -- add helper inject to client UpdateWagonNumber & Think in order to reload all models,
    -- even if NW2 vars arrive after UpdateWagonNumber
    local entclass_inject = entclass
    if entclass == "gmod_subway_81-717_mvm_custom" then entclass_inject = "gmod_subway_81-717_mvm" end
    if entclass == "gmod_subway_81-717_lvz_custom" then entclass_inject = "gmod_subway_81-717_lvz" end

    -- Missing NW2 data must differ from every real value, including 0, 1 and false.
    local unset = {}
    local function checkReloadProps(wagon, forceDebug)
        MEL._RefreshClientPropVisibility(wagon, MEL.ClientPropHideRules[entclass])
        local reload = MEL.ClientPropsToReload[entclass]
        if not reload then return end
        wagon.MELClientPropReloadValues = wagon.MELClientPropReloadValues or {}

        for key, props in pairs(reload) do
            local value = wagon:GetNW2Var(key)
            if value == nil then value = unset end
            if (forceDebug and MEL.IsDebug()) or wagon.MELClientPropReloadValues[key] ~= value then
                for _, prop_name in pairs(props) do
                    wagon:RemoveCSEnt(prop_name)
                end

                wagon.MELClientPropReloadValues[key] = value
            end
        end
    end

    if rules then
        MEL.InjectIntoClientFunction(entclass_inject, "Initialize", function(wagon)
            MEL._RefreshClientPropVisibility(wagon, MEL.ClientPropHideRules[entclass])
        end, 1)
    end

    MEL.InjectIntoClientFunction(entclass_inject, "UpdateWagonNumber", function(wagon)
        checkReloadProps(wagon, true)
    end)

    MEL.InjectIntoClientFunction(entclass_inject, "Think", function(wagon)
        local now = CurTime()
        if (wagon._MELNextPropReloadCheck or 0) > now then return end
        wagon._MELNextPropReloadCheck = now + 0.25
        checkReloadProps(wagon, false)
    end)
end

local function injectFunction(key, tbl)
    if not MEL.FunctionInjectStack[key] then return end
    local builtInjects = {}
    for functionName, priorities in pairs(MEL.FunctionInjectStack[key]) do
        -- check for missing function from some table
        if not tbl[functionName] then
            MEL._LogError(Format("can't inject into %s: function %s doesn't exists!", key, functionName))
            continue
        end

        if not MEL.FunctionDefaults[key] then MEL.FunctionDefaults[key] = {} end
        if not MEL.FunctionDefaults[key][functionName] then MEL.FunctionDefaults[key][functionName] = tbl[functionName] end
        local targetFunction = MEL.FunctionDefaults[key][functionName]
        local wrapped = MEL._BuildInject(targetFunction, priorities)
        if CLIENT and functionName == "Think" and MEL.Profiler then
            MEL.Profiler.RegisterThink(wrapped, targetFunction, priorities)
        end
        builtInjects[functionName] = wrapped
        tbl[functionName] = wrapped
    end

    if string.StartsWith(key, "sys_") then return end
    if not string.StartsWith(key, "gmod_subway") then
        if ents and ents.FindByClass then
            for _, ent in ipairs(ents.FindByClass(key)) do
                for functionName, wrapped in pairs(builtInjects) do
                    ent[functionName] = wrapped
                end
            end
        end
        return
    end
    -- Generate once after all methods are installed, before replaying the
    -- initialization callbacks of wagons that were already in view.
    if CLIENT and key ~= "gmod_subway_base" and next(builtInjects) then
        Metrostroi.GenerateClientProps(tbl)
        MEL._reloadButtonMapProps(tbl)
    end
    -- FIXME: can we actually reinject after injecting all functions? this would save a lot of iterations
    for ent, _ in pairs(Metrostroi.SpawnedTrains) do
        if ent:GetClass() ~= key then continue end
        -- reinject functions on already spawned wagons
        for functionName, wrapped in pairs(builtInjects) do
            ent[functionName] = wrapped
        end

        -- call all Initialize injects on client
        -- we need this cause Initialize would be called before MEL would build injects
        if CLIENT and MEL.FirstTimeInject then
            for _, functionName in pairs({"Initialize", "InitializeSystems", "InitializeSounds"}) do
                if not MEL.FunctionInjectStack[key][functionName] then continue end
                for priority, functionStack in SortedPairs(MEL.FunctionInjectStack[key][functionName]) do
                    for _, func in pairs(functionStack) do
                        func(ent)
                    end
                end
            end

            -- regenerate buttonmap props
            if key ~= "gmod_subway_base" then
                Metrostroi.GenerateClientProps(ent)
                MEL._reloadButtonMapProps(ent)
            end
        end
    end
end

local function finishSpawnerChanges()
    MEL._LoadHelpers()
    MEL.BuildingSpawner = false
    if CLIENT then MEL.Language.RefreshTrains() end
end

-- GMod replaces the iterator's backing array when an entity is created or
-- removed. Reuse its class index only while that same snapshot is current.
local function createEntityLookup()
    local snapshot, byClass
    local empty = {}
    return function(class)
        local iter, entities, first = ents.Iterator()
        if not istable(entities) or entities ~= snapshot then
            local index = {}
            for _, ent in iter, entities, first do
                if not IsValid(ent) then continue end
                local key = ent:GetClass()
                local bucket = index[key]
                if not bucket then
                    bucket = {}
                    index[key] = bucket
                end
                bucket[#bucket + 1] = ent
            end
            snapshot, byClass = entities, index
        end
        return byClass[class] or empty
    end
end

local function inject(isBackports)
    activateRecipes()
    MEL.BuildingSpawner = true
    if CLIENT then
        for _, class in ipairs(MEL.TrainClasses) do
            local ent = MEL.EntTables[class]
            ent.Spawner = MEL.GetSpawner(ent)
        end
    end
    local start_time = SysTime()
    MEL._LogInfo(Format("injecting recipies (isBackports: %s)...", isBackports and "yes" or "no"))
    MEL._LoadHelpers()
    MEL._OverrideAnimate(MEL.EntTables["gmod_subway_base"])
    MEL._OverrideSetLightPower(MEL.EntTables["gmod_subway_base"])
    MEL._OverrideHidePanel(MEL.EntTables["gmod_subway_base"])
    MEL._OverrideShowHide(MEL.EntTables["gmod_subway_base"])
    -- we do it on spawned trains too because if we will enter on server and spawn right with some wagon on PVS - this wagon would get old animate, hidepanel and showhide methods
    for ent, _ in pairs(Metrostroi.SpawnedTrains) do
        MEL._OverrideAnimate(ent)
        MEL._OverrideSetLightPower(ent)
        MEL._OverrideHidePanel(ent)
        MEL._OverrideShowHide(ent)
    end

    -- method that finalizes inject on all trains. called after init of recipies
    for _, recipe in pairs(MEL.InjectStack) do
        if isBackports then -- TODO: Probably do something with this
            continue
        end

        if CLIENT and MEL.Profiler then MEL.Profiler._injectingRecipe = recipe end
        xpcall(recipe.BeforeInject, function(err)
            MEL._LogError(Format("BeforeInject failed for recipe %s: %s", recipe.ClassName, err))
        end, recipe)
        if CLIENT and MEL.Profiler then MEL.Profiler._injectingRecipe = nil end
    end

    for key, value in pairs(MEL.RecipeSpecific) do
        if istable(value) then table.sort(value, function(a, b) return a.name > b.name end) end
    end

    if isBackports then table.sort(MEL.InjectStack, function(a, b) return (a.BackportPriority or 9999) < (b.BackportPriority or 9999) end) end
    local entitiesForClass = createEntityLookup()
    for _, recipe in pairs(MEL.InjectStack) do
        if isBackports and not recipe.BackportPriority then -- we do this cause all backports recipies will be in start of table
            finishSpawnerChanges()
            return
        end

        if not isBackports and recipe.BackportPriority then -- TODO: Probably do something with this
            continue
        end

        logDebug("[%s] injecting recipe %s", recipe.Scope, recipe.ClassName)
        -- call Inject method on every ent that recipe changes
        if CLIENT and MEL.Profiler then MEL.Profiler._injectingRecipe = recipe end
        xpcall(function()
            for _, entclass in pairs(MEL.GetEntsByTrainType(recipe.TrainType)) do
                if not MEL.EntTables[entclass] then continue end
                if recipe:InjectNeeded(entclass) then
                    recipe:InjectSpawner(entclass)
                    if recipe.Inject == emptyInject then continue end
                    recipe:Inject(MEL.EntTables[entclass], entclass)
                    MEL.InjectIntoSpawnedEnt = true
                    for _, ent in ipairs(entitiesForClass(entclass)) do
                        -- An earlier callback in this bucket can remove a sibling.
                        if IsValid(ent) then recipe:Inject(ent, entclass) end
                    end

                    MEL.InjectIntoSpawnedEnt = false
                end
            end

            recipe:InjectSystem()
        end, function(err)
            MEL.InjectIntoSpawnedEnt = false
            MEL._LogError(Format("inject failed for recipe %s: %s", recipe.ClassName, err))
        end)
        if CLIENT and MEL.Profiler then MEL.Profiler._injectingRecipe = nil end
    end

    -- inject into functions with some helpers first
    for entclass, entTable in pairs(MEL.EntTables) do
        if SERVER then injectRandomFieldHelper(entclass, entTable) end
        if CLIENT then
            injectFieldUpdateHelper(entclass)
            injectAnimationReloadHelper(entclass, entTable)
        end
    end

    -- build injects second
    for entclass, entTable in pairs(MEL.EntTables) do
        injectFunction(entclass, entTable)
    end

    -- inject into systems
    if SERVER and not isBackports then MEL._ApplySystemRecipes() end
    for systemClass, systemTable in pairs(Metrostroi.BaseSystems) do
        injectFunction(Format("sys_%s", systemClass), systemTable)
    end

    if CLIENT then
        MEL._PrecachedModels = MEL._PrecachedModels or {}
        MEL._PrecachedLightMaterials = MEL._PrecachedLightMaterials or {}
        local precacheQueue = MEL._PrecacheQueue or {}
        MEL._PrecacheQueue = precacheQueue

        -- Both clock entities request these on the very first frame in PVS.
        -- Queue once across the backport pass, regular injection and reloads.
        if warmClocks:GetBool() then
            for _, model in ipairs({"models/metrostroi/mus_clock/ind_msk_type2_numb.mdl", "models/metrostroi/mus_clock/ind_msk_type2_dot.mdl"}) do
                if not MEL._PrecachedModels[model] and file.Exists(model, "GAME") then
                    MEL._PrecachedModels[model] = true
                    precacheQueue[#precacheQueue + 1] = {kind = "clock", model = model}
                end
            end
        end

        local lightMatCount = 0
        for _, entTable in pairs(MEL.EntTables) do
            if istable(entTable.ClientProps) then
                for k, prop in pairs(entTable.ClientProps) do
                    if k ~= "BaseClass" and istable(prop) then
                        MEL.AddToModelPrecacheTable(prop.model)
                    end
                end
            end

            if istable(entTable.Lights) then
                for k, lightData in pairs(entTable.Lights) do
                    if k == "BaseClass" or not istable(lightData) then continue end
                    local lightType = lightData[1]
                    if (lightType == "light" or lightType == "glow") and Metrostroi.MakeSpriteTexture then
                        local tex = lightData.texture or "sprites/light_glow02"
                        if isstring(tex) and tex ~= "" then
                            local isSprite = lightType == "light"
                            local key = (isSprite and "s:" or "g:") .. tex
                            if not MEL._PrecachedLightMaterials[key] then
                                MEL._PrecachedLightMaterials[key] = true
                                lightMatCount = lightMatCount + 1
                                precacheQueue[#precacheQueue + 1] = {kind = "sprite", tex = tex, isSprite = isSprite}
                            end
                        end
                    elseif lightType == "headlight" then
                        local tex = lightData.texture or "effects/flashlight001"
                        if isstring(tex) and tex ~= "" then
                            local key = "h:" .. tex
                            if not MEL._PrecachedLightMaterials[key] then
                                MEL._PrecachedLightMaterials[key] = true
                                lightMatCount = lightMatCount + 1
                                precacheQueue[#precacheQueue + 1] = {kind = "material", tex = tex}
                            end
                        end
                    end
                end
            end
        end

        local modelCount = 0
        for _, model in pairs(MEL.ModelPrecacheTable) do
            if isstring(model) and model ~= "" and not MEL._PrecachedModels[model] then
                MEL._PrecachedModels[model] = true
                modelCount = modelCount + 1
                precacheQueue[#precacheQueue + 1] = {kind = "model", model = model}
            end
        end

        if #precacheQueue > 0 then
            local queueStart = SysTime()
            local queueIdx = MEL._PrecacheQueueIdx or 1
            MEL._PrecacheQueueIdx = queueIdx
            logDebug("Queued precaching of %d models and %d light materials...", modelCount, lightMatCount)

            hook.Add("Think", "MEL_PrecacheQueue", function()
                local frameStart = SysTime()
                local idx = MEL._PrecacheQueueIdx or 1
                local total = #precacheQueue
                while idx <= total do
                    local item = precacheQueue[idx]
                    idx = idx + 1
                    if item.kind == "sprite" then
                        Metrostroi.MakeSpriteTexture(item.tex, item.isSprite)
                    elseif item.kind == "material" then
                        Material(item.tex)
                    elseif item.kind == "clock" then
                        -- util.PrecacheModel is a no-op on the client. Release
                        -- the temporary model in this Think, before drawing.
                        if warmClocks:GetBool() then
                            local clock = ClientsideModel(item.model, RENDERGROUP_OPAQUE)
                            if isentity(clock) and IsValid(clock) then
                                clock:SetNoDraw(true)
                                clock:Remove()
                                if MEL.Profiler then
                                    MEL.Profiler._warmedClockModels = (MEL.Profiler._warmedClockModels or 0) + 1
                                end
                            end
                        end
                        break
                    elseif item.kind == "model" then
                        util.PrecacheModel(item.model)
                    end

                    if SysTime() - frameStart >= 0.004 then break end
                end

                MEL._PrecacheQueueIdx = idx
                if idx > total then
                    hook.Remove("Think", "MEL_PrecacheQueue")
                    MEL._PrecacheQueue = nil
                    MEL._PrecacheQueueIdx = nil
                    logDebug("Finished background precaching in %.2f seconds", SysTime() - queueStart)
                end
            end)
        end
    end

    finishSpawnerChanges()
    MEL.FirstTimeInject = false
    MEL._LogInfo(Format("injected recipies in %f seconds", SysTime() - start_time))
end

local function injectBackports()
    inject(true)
    if SERVER then return end
    -- Wagons already in view ran the Workshop Initialize before the recipes
    -- installed their client lights. Fill in missing per-wagon state now.
    for wagon in pairs(Metrostroi.SpawnedTrains) do MEL._InitBackportLights(wagon) end
end

if CLIENT then MEL.Language.Install() end
discoverRecipies()
-- injection logic
hook.Add("InitPostEntity", "MetrostroiExtensionsLibInject", function()
    -- Install client methods before the first platform batches and before
    -- ordinary recipes capture the base wagon's methods.
    if backportsNeeded then
        getEntTables()
        injectBackports()
    elseif CLIENT then
        MEL._ApplyGitClientOptimizations()
    end

    local function applyRecipes()
        getEntTables()
        inject()
    end

    -- Clients load systems and announcers on timers. On the server, finish
    -- both passes before a wagon can spawn with only the backports installed.
    if CLIENT then
        timer.Simple(1, applyRecipes)
    else
        applyRecipes()
    end
end)

-- reload command:
-- reloads all recipies on client and server
if SERVER then
    util.AddNetworkString("MetrostroiExtDoReload")
    concommand.Add("metrostroi_ext_reload", function(ply, cmd, args)
        if not MEL.IsDebug() then
            if IsValid(ply) then
                ply:PrintMessage(HUD_PRINTCONSOLE, "Can't use metrostroi_ext_reload with metrostroi_ext_debug 0")
            else
                MEL._LogWarning("Can't use metrostroi_ext_reload with metrostroi_ext_debug 0")
            end
            return
        end

        net.Start("MetrostroiExtDoReload")
        net.Broadcast()
        MEL.ApplyBackports()
        MEL._LogInfo(Format("(%s) reloading recipies...", string.FormattedTime(CurTime(), "%02i:%02i:%02i")))
        -- clear all inject stacks
        MEL.FunctionInjectStack = {}
        MEL.BaseRecipies = {}
        MEL.Recipes = {}
        MEL.InjectStack = {}
        MEL.RecipeSpecific = {}
        MEL.EntTables = {}
        MEL.TrainClasses = {}
        MEL.RandomFields = {}
        MEL.SpawnerConflicts = {}
        MEL.MetrostroiClasses = {}
        MEL.SyncTableHashed = {}
        discoverRecipies()
        getEntTables()
        if backportsNeeded then injectBackports() end
        inject()
    end)
end

if CLIENT then
    net.Receive("MetrostroiExtDoReload", function(len, ply)
        if MEL.Profiler then MEL.Profiler.Stop("reload") end
        MEL._LogInfo(Format("(%s) reloading recipies...", string.FormattedTime(CurTime(), "%02i:%02i:%02i")))
        MEL.ClientPropInjectStack = {}
        restoreClientRecipeDefaults()
        MEL.ApplyBackports()
        -- clear all inject stacks
        MEL.FunctionInjectStack = {}
        MEL.BaseRecipies = {}
        MEL.Recipes = {}
        MEL.InjectStack = {}
        MEL.RecipeSpecific = {}
        MEL.EntTables = {}
        MEL.TrainClasses = {}
        MEL.RandomFields = {}
        MEL.SpawnerConflicts = {}
        MEL.MetrostroiClasses = {}
        MEL.ShowHideOverrides = {}
        MEL.ClientPropHideRules = {}
        MEL.AnimateOverrides = {}
        MEL.AnimateValueOverrides = {}
        MEL.HidePanelOverrides = {}
        MEL.SetLightPowerPowerOverrides = {}
        MEL.SetLightPowerBrightnessOverrides = {}
        MEL.ClientPropsToReload = {}
        MEL.DecoratorCache = {}
        MEL._UpdatedButtonmaps = {}
        MEL.ButtonmapButtonMappings = {}
        discoverRecipies()
        getEntTables()
        if backportsNeeded then
            injectBackports()
        else
            MEL._ApplyGitClientOptimizations()
        end
        inject()
        -- try to reload all spawned trains csents, lights and buttonmaps
        for ent, _ in pairs(Metrostroi.SpawnedTrains) do
            if ent:GetClass() ~= "gmod_subway_base" then
                Metrostroi.GenerateClientProps(ent)
                MEL._reloadButtonMapProps(ent)
            end

            for _, light in pairs(ent.GlowingLights or {}) do
                if IsValid(light) then light:Remove() end
            end

            ent.GlowingLights = {}
            ent.LightBrightness = {}
            ent.Sprites = {}
            ent.HiddenLamps = {}
            MEL._RefreshClientPropVisibility(ent, MEL.ClientPropHideRules[ent:GetClass()])
            ent.ClientPropsInitialized = false
            ent:RemoveCSEnts()
            ent:ClearButtons()
        end
    end)
end
