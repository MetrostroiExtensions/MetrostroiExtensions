-- Client prop callbacks are registered once per class and rebound to each generated prop.
MEL.ClientPropInjectStack = {}
local bindings = setmetatable({}, {__mode = "k"})
-- A prop references its wrapper. Keep both sides weak so discarded props can be collected.
local owners = setmetatable({}, {__mode = "kv"})

local function buildCallback(stack, original)
    local calls = {}
    local pending = original
    for _, entry in ipairs(stack) do
        if entry.priority > 0 and pending then
            calls[#calls + 1] = pending
            pending = nil
        end
        calls[#calls + 1] = entry.func
    end
    if pending then calls[#calls + 1] = pending end

    return function(wagon, cent)
        for i = 1, #calls do
            if calls[i](wagon, cent) == MEL.Return then return end
        end
    end
end

local function buildModelCallback(stack, original, prop)
    -- Legacy replacements can depend on skipping the original when a model was chosen.
    if not stack.explicit then
        return function(wagon)
            local model
            for i = 1, #stack do
                model = stack[i].func(wagon) or model
            end
            if model then return model end
            if original then return original(wagon) end
        end
    end

    return function(wagon)
        local model = prop.model
        local pending = original
        for i = 1, #stack do
            local entry = stack[i]
            if entry.priority > 0 and pending then
                model = pending(wagon) or model
                pending = nil
            end
            local result, flag
            if entry.legacy then
                result = entry.func(wagon)
            else
                result, flag = entry.func(wagon, model)
            end
            if result == MEL.Return then return flag or model end
            model = result or model
            if flag == MEL.Return then return model end
        end
        if pending then model = pending(wagon) or model end
        return model
    end
end

local function bind(prop, kind, stack)
    local original = prop[kind]
    local binding = bindings[original]
    if binding then
        if binding.stack == stack and owners[original] == prop then return end
        original = binding.original
    end
    local build = kind == "callback" and buildCallback or buildModelCallback
    local wrapper = build(stack, original, prop)
    bindings[wrapper] = {stack = stack, original = original}
    owners[wrapper] = prop
    prop[kind] = wrapper
end

function MEL._BindClientPropCallbacks(ent)
    local props = MEL.ClientPropInjectStack[MEL.GetEntclass(ent)]
    if not props then return end
    for name, callbacks in pairs(props) do
        local prop = ent.ClientProps[name]
        if prop then
            for kind, stack in pairs(callbacks) do bind(prop, kind, stack) end
        end
    end
end

function MEL._ClearClientPropCallbacks(ent, name)
    if MEL.InjectIntoSpawnedEnt then return end
    local props = MEL.ClientPropInjectStack[MEL.GetEntclass(ent)]
    if props then props[name] = nil end
end

local function inject(ent, name, kind, func, priority, fields, error_on_nil, do_not_precache, legacy)
    if not CLIENT then return end
    local prop = ent.ClientProps and ent.ClientProps[name]
    if not prop then
        if error_on_nil then MEL._LogError(Format("no such clientprop with name %s", name)) end
        return
    end
    local class = MEL.GetEntclass(ent)
    local props = MEL.ClientPropInjectStack[class] or {}
    local callbacks = props[name] or {}
    local previous = callbacks[kind]
    if MEL.InjectIntoSpawnedEnt then
        if previous then bind(prop, kind, previous) end
        return
    end

    priority = priority or 1
    if not isnumber(priority) or priority == 0 then
        MEL._LogError(Format("invalid %s priority for %s", kind, name))
        return
    end
    if kind == "modelcallback" and isstring(func) then
        local path = func
        if not do_not_precache then MEL.AddToModelPrecacheTable(path) end
        func = function() return path end
    end
    if not isfunction(func) then
        MEL._LogError(Format("invalid %s for %s", kind, name))
        return
    end

    -- Keep previously captured wrappers immutable. Equal priorities retain registration order.
    local stack = {explicit = not legacy or (previous and previous.explicit)}
    local index = 1
    for i, entry in ipairs(previous or {}) do
        stack[i] = entry
        if entry.priority <= priority then index = i + 1 end
    end
    table.insert(stack, index, {priority = priority, func = func, legacy = legacy})
    callbacks[kind] = stack
    props[name] = callbacks
    MEL.ClientPropInjectStack[class] = props
    bind(prop, kind, stack)
    if fields then MEL.MarkClientPropForReload(ent, name, fields) end
end

function MEL.InjectIntoCallback(ent, name, func, priority, fields, error_on_nil)
    inject(ent, name, "callback", func, priority, fields, error_on_nil)
end

function MEL.InjectIntoModelCallback(ent, name, func, priority, fields, error_on_nil, do_not_precache)
    inject(ent, name, "modelcallback", func, priority, fields, error_on_nil, do_not_precache)
end

function MEL.UpdateCallback(ent, name, func, fields, error_on_nil)
    MEL.InjectIntoCallback(ent, name, func, 1, fields, error_on_nil)
end

function MEL.UpdateModelCallback(ent, name, func, fields, error_on_nil, do_not_precache)
    inject(ent, name, "modelcallback", func, 1, fields, error_on_nil, do_not_precache, true)
end
