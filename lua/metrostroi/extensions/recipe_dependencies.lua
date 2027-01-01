-- Declarations belong to the current file. They are combined by ClassName
-- once all scopes, ConVars and installed train classes are known.
function MEL.Requires(name, options)
    assert(RECIPE, "MEL.Requires must follow MEL.DefineRecipe")
    assert(type(name) == "string" and name ~= "", "expected a recipe name")
    if options == nil then options = {} end
    assert(type(options) == "table", "expected MEL.Requires options")
    local train, mode = options.TrainType, options.OnMissing
    if type(train) == "table" then
        assert(#train > 0, "expected a non-empty list of entity classes")
        for i = 1, #train do
            assert(type(train[i]) == "string" and train[i] ~= "", "expected an entity class in TrainType")
        end
    else
        assert(train == nil or type(train) == "string" and train ~= "", "invalid dependency TrainType")
    end
    assert(mode == nil or mode == "warn" or mode == "skip", "expected OnMissing = 'warn' or 'skip'")
    assert(options.Reason == nil or type(options.Reason) == "string", "expected a dependency reason")

    RECIPE.Dependencies = RECIPE.Dependencies or {}
    table.insert(RECIPE.Dependencies, {
        Name = name, TrainType = train, ClassName = train and MEL._RecipeClassName(name, train),
        OnMissing = mode or "warn", Reason = options.Reason
    })
end

local function buildChecks(recipes)
    local registered, byName, coverage = {}, {}, {}
    for _, recipe in ipairs(recipes) do
        local key, name = recipe.ClassName, recipe.Name
        registered[key] = GetConVar("metrostroi_ext_" .. key)
        byName[name] = byName[name] or {}
        byName[name][key] = recipe
    end

    local function classes(recipe)
        local key = recipe.ClassName
        if not coverage[key] then
            local set = {}
            -- A bad selector in one addon must not abort the entire injection pass.
            local ok, targets = pcall(MEL.GetEntsByTrainType, recipe.TrainType)
            if not ok then
                MEL._LogError("failed to resolve train classes for " .. key .. ": " .. tostring(targets))
                targets = {}
            end
            for _, class in pairs(targets) do
                if MEL.EntTables[class] then set[class] = true end
            end
            coverage[key] = set
        end
        return coverage[key]
    end

    local checks = {}
    for _, recipe in ipairs(recipes) do
        for _, dep in ipairs(recipe.Dependencies or {}) do
            if dep.ClassName then
                -- An explicit dependency can target an unrelated entity, e.g. a coupler.
                checks[#checks + 1] = {owner = recipe.ClassName, dep = dep, keys = {dep.ClassName}}
            else
                -- Every installed class needs coverage. Several recipes of the
                -- same name may cover different (or overlapping) train families.
                for class in pairs(classes(recipe)) do
                    local keys = {}
                    for key, provider in pairs(byName[dep.Name] or {}) do
                        if classes(provider)[class] then keys[#keys + 1] = key end
                    end
                    table.sort(keys)
                    checks[#checks + 1] = {owner = recipe.ClassName, dep = dep, keys = keys, class = class}
                end
            end
        end
    end
    return registered, checks
end

local function satisfied(check, active)
    for _, key in ipairs(check.keys) do
        if active[key] then return true end
    end
    return false
end

local function resolve(registered, checks)
    local configured, active = {}, {}
    for key, convar in pairs(registered) do
        configured[key] = convar:GetBool()
        active[key] = configured[key]
    end

    -- Only remove recipes. This propagates skips regardless of file order,
    -- and a cycle with all requirements satisfied remains enabled.
    local changed
    repeat
        changed = false
        for _, check in ipairs(checks) do
            if active[check.owner] and check.dep.OnMissing == "skip" and not satisfied(check, active) then
                active[check.owner] = false
                changed = true
            end
        end
    until not changed
    return active, configured
end

local function report(checks, active, configured, previous)
    local groups, missing = {}, {}
    for _, check in ipairs(checks) do
        if configured[check.owner] and not satisfied(check, active) then
            local key = check.keys[1]
            local label
            if not key then
                label = check.dep.Name .. " not found"
                missing[label] = missing[label] or {}
                missing[label][check.class] = true
            elseif #check.keys > 1 then
                label = "no active provider among " .. table.concat(check.keys, ", ")
            elseif configured[key] == nil then
                label = key .. " not found"
            elseif configured[key] then
                label = key .. " skipped due to unmet dependencies"
            else
                label = key .. " disabled. Enable with metrostroi_ext_" .. key .. " 1"
            end

            local group = groups[label] or {}
            local dep = check.dep
            if not group[check.owner] or dep.OnMissing == "skip" then group[check.owner] = dep end
            groups[label] = group
        end
    end

    -- A ConVar edit should only announce newly affected recipes. Keep the
    -- list together when a single switch breaks a family of extensions.
    for label, group in SortedPairs(groups) do
        local rows = {}
        for owner, dep in SortedPairs(group) do
            if not previous or not previous[label] or not previous[label][owner] then
                local reason = dep.Reason and " - " .. dep.Reason or ""
                rows[#rows + 1] = owner .. " [" .. dep.OnMissing .. "]" .. reason
            end
        end
        if #rows > 0 then
            local when = previous and " on next load" or ""
            local detail = label
            if missing[label] then
                local classes = table.GetKeys(missing[label])
                table.sort(classes)
                detail = label .. " for " .. table.concat(classes, ", ")
            end
            if #rows > 1 then detail = detail .. "\nAffected recipes (" .. #rows .. "):" end
            MEL._LogWarning("Recipe dependency" .. when .. ": " .. detail .. "\n  " .. table.concat(rows, "\n  "))
        end
    end
    return groups
end

local callbackID = "MEL.RecipeDependencies"
local watched = {}
function MEL._ResolveRecipeDependencies(recipes)
    local registered, checks = buildChecks(recipes)
    local active, configured = resolve(registered, checks)
    -- The server also sees cl_ declarations. Report once, without printing
    -- the same server configuration to every connected player.
    if SERVER then
        for name in pairs(watched) do cvars.RemoveChangeCallback(name, callbackID) end
        watched = {}
        local previous = report(checks, active, configured)
        local function preview()
            local future, settings = resolve(registered, checks)
            previous = report(checks, future, settings, previous)
        end
        local function watch(key)
            local name = "metrostroi_ext_" .. key
            if not registered[key] or watched[name] then return end
            cvars.AddChangeCallback(name, preview, callbackID)
            watched[name] = true
        end
        for _, check in ipairs(checks) do
            watch(check.owner)
            for _, key in ipairs(check.keys) do watch(key) end
        end
    end
    return active
end
