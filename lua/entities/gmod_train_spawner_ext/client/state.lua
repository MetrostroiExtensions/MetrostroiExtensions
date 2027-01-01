local State = {}
State.__index = State

function State.New(class, fields, count, saved)
    local state = setmetatable({
        entityClass = class, fields = fields, wagonCount = count, options = {}
    }, State)
    for _, field in ipairs(fields.order) do
        state.options[field.name] = field:Default()
    end
    state:Apply(saved)
    return state
end

-- Presets can be partial. Keep unknown or currently unavailable choices out of
-- the active settings. A callback may make a requested choice available later.
function State:Apply(values)
    for name, value in pairs(values or {}) do
        local field = self.fields.byName[name]
        if field then
            local normalized = field:Normalize(value)
            if normalized ~= nil then self.options[name] = normalized end
        end
    end
end

function State:SetData(field, data)
    local value = field:FromData(data)
    if value == nil or self.options[field.name] == value then return false end
    self.options[field.name] = value
    return true
end

function State:Snapshot()
    return {entityClass = self.entityClass, options = table.Copy(self.options)}
end

return State
