-- Resolve on IDs only. Translation and any VGUI callbacks belong to the caller.
local Conflicts = {}

local function matches(spec, get, result)
    if not istable(spec) or not isstring(spec.field) then return false end
    local current = get(spec.field)
    if isfunction(spec.predicate) then
        local ok, value = pcall(spec.predicate, current, get)
        if ok then return not not value end
        result.warning = "predicate " .. spec.field .. ": " .. tostring(value)
        return false
    end
    if current == nil then return false end
    local positive = istable(spec.values)
    local list = positive and spec.values or spec.notValues
    if not istable(list) then return false end
    for _, value in ipairs(list) do
        if current == value then return positive end
    end
    return not positive
end

local function restrictions(fields, values, rules, changed, result)
    local disabled, options = {}, {}
    local function get(name) return values[name] end
    local function forbid(target, source, reason)
        local field = istable(target) and fields.byName[target.field]
        if not field then return end
        local name = field.name
        local block = {source = source.field, reason = reason, fallback = target.fallback}
        if target.disableField then
            disabled[name] = disabled[name] or block
        elseif field.type == "List" and istable(target.values) then
            local forbidden = options[name] or {}
            options[name] = forbidden
            for _, value in ipairs(target.values) do
                local id = field:Normalize(value)
                -- Different rules may forbid different choices in the same list.
                if id ~= nil and not forbidden[id] then forbidden[id] = block end
            end
        end
    end

    for _, rule in ipairs(rules) do
        if rule.type == "forbid" and matches(rule.when, get, result) then
            forbid(rule.target, rule.when, rule.reason)
        elseif rule.type == "mutex" then
            local a, b = rule.a, rule.b
            local left, right = matches(a, get, result), matches(b, get, result)
            -- Presets have no last edit, so the first side wins ties.
            if right and (not left or changed == b.field) then
                forbid(a, b, rule.reasonA or rule.reason)
            elseif left then
                forbid(b, a, rule.reasonB or rule.reason)
            end
        end
    end
    return disabled, options
end

local defaults = {"None", "Empty", "Random"}
local function replacement(field, forbidden, block)
    local preferred = field:Normalize(block.fallback)
    if preferred ~= nil and not forbidden[preferred] then return preferred end
    for _, id in ipairs(defaults) do
        if field:ToData(id) ~= nil and not forbidden[id] then return id end
    end
    for _, id in ipairs(field.values) do
        if not forbidden[id] then return id end
    end
end

local function same(a, b)
    for k, v in pairs(a) do
        if b[k] ~= v then return false end
    end
    return true
end

function Conflicts.Resolve(fields, values, rules, changed)
    local history = {}
    local result = {}
    rules = rules or {}
    while true do
        local disabled, options = restrictions(fields, values, rules, changed, result)
        result.values, result.disabled, result.options = values, disabled, options
        for _, previous in ipairs(history) do
            if same(previous, values) then
                result.problem = "cyclic conflict rules"
                return result
            end
        end
        if #history > #rules * 2 + 4 then
            result.problem = "conflict rules did not settle"
            return result
        end

        local updated, unavailable
        for name, forbidden in pairs(options) do
            local block = forbidden[values[name]]
            if block and not disabled[name] then
                local value = replacement(fields.byName[name], forbidden, block)
                if value ~= nil then
                    if not updated then
                        updated = {}
                        for k, v in pairs(values) do updated[k] = v end
                    end
                    updated[name] = value
                else
                    unavailable = name
                end
            end
        end
        if not updated then
            if unavailable then result.problem = "all choices forbidden for " .. unavailable end
            return result
        end
        history[#history + 1] = values
        values = updated
    end
end

return Conflicts
