local Conflicts = include("entities/gmod_train_spawner_ext/client/conflicts.lua")
local Bindings = {}
Bindings.__index = Bindings

function Bindings.New(view, state)
    local bindings = setmetatable({view = view, state = state}, Bindings)
    view.OnChange = function(_, field, data)
        if not state:SetData(field, data) then return end
        if bindings.pending then
            bindings.pending[field.name] = true
        else
            bindings:Update(field.name)
        end
    end
    return bindings
end

local function changedKeys(a, b)
    if #a ~= #b then return true end
    for i, key in ipairs(a) do
        if key ~= b[i] then return true end
    end
    return false
end

-- A stock callback may clear and refill another combo. Revisit saved choices
-- only after that list exists, without replaying the entire preset.
function Bindings:ReadLists(requested)
    local state, view = self.state, self.view
    local relayout = false
    for _, field in ipairs(state.fields.order) do
        if field.type == "List" then
            local name = field.name
            local widget = view.Widgets[name]
            local keys, replaced = widget:Reindex()
            if replaced or changedKeys(field.keys, keys) then
                relayout = true
                field:SetKeys(keys)
                local value = requested and field:Normalize(requested[name])
                if value == nil then value = field:Normalize(state.options[name]) end
                if value == nil then value = field:FromData(widget:GetValue()) end
                if value == nil then value = field:Default() end
                if state.options[name] ~= value then
                    state.options[name] = value
                    self.pending[name] = true
                end
            end
        end
    end
    if relayout then view:LayoutFields() end
end

function Bindings:Callbacks(requested, initialize)
    local view = self.view
    local called = false
    for _, field in ipairs(self.state.fields.order) do
        if self.pending[field.name] then
            self.pending[field.name] = nil
            local callback = field.option.ChangeCallback
            if isfunction(callback) then
                called = true
                local ok, err = pcall(callback, view.Widgets[field.name].Control, view.Registry)
                if not ok then MEL._LogError("Spawner ChangeCallback " .. field.name .. ": " .. tostring(err)) end
            end
        end
    end
    -- Stock notifies the wagon slider after all field callbacks, including
    -- those that just installed a handler to fill another combo.
    local slider = view.Registry.WagNum
    if initialize and slider.ValueChanged then
        local ok, err = pcall(slider.ValueChanged, slider, self.state.wagonCount)
        if not ok then MEL._LogError("Spawner WagNum: " .. tostring(err)) end
        called = true
    end
    if called or requested then self:ReadLists(requested) end
end

-- All widgets have their initial values before any callback sees the registry.
-- Changes made by callbacks are queued, so a callback never reenters itself.
function Bindings:Update(changed, requested, initialize)
    local view, state = self.view, self.state
    local rules = MEL.SpawnerConflicts and MEL.SpawnerConflicts[state.entityClass]
    self.pending = {}
    if changed then
        if changed == "WagNum" then
            self:ReadLists(requested)
        else
            self.pending[changed] = true
        end
    else
        for _, field in ipairs(state.fields.order) do
            if initialize or not requested or requested[field.name] ~= nil then self.pending[field.name] = true end
        end
    end
    -- Release defaults imposed by the previous skin on both a user selection
    -- and a preset change. The new skin can immediately apply its defaults.
    local field = state.fields.byName[changed]
    if field and field.type ~= "Slider" or requested and not initialize then
        for _, reset in ipairs(view.Registry) do reset(nil, nil, true) end
    end
    view:Display(state.options)
    for pass = 1, #state.fields.order + 2 do
        self:Callbacks(requested, initialize and pass == 1)
        local result = Conflicts.Resolve(state.fields, state.options, rules, changed)
        for name, value in pairs(result.values) do
            if state.options[name] ~= value then self.pending[name] = true end
        end
        state.options, self.result = result.values, result
        view:Display(state.options)
        if result.problem or not next(self.pending) then break end
    end
    if self.result.problem or next(self.pending) then
        MEL._LogError("Spawner " .. state.entityClass .. ": " .. (self.result.problem or "cyclic ChangeCallback"))
    end
    if self.result.warning then MEL._LogWarning("Spawner " .. state.entityClass .. ": " .. self.result.warning) end
    self.pending = nil
    view:ShowRestrictions(self.result)
end

return Bindings
