local Transport = {}

function Transport.Encode(state)
    local options = {}
    for _, field in ipairs(state.fields.order) do
        options[field.name] = field:ToData(state.options[field.name])
    end
    return {
        Train = state.entityClass, entityClass = state.entityClass,
        AutoCouple = true, wagonCount = state.wagonCount,
        WagNum = state.wagonCount, -- Metrostroi Advanced
        options = options
    }
end

function Transport.Decode(fields, packet)
    local values = {}
    for _, field in ipairs(fields.order) do
        local value = packet.options[field.name]
        if value ~= nil then
            local id = field:FromData(value)
            -- A dependent list may have no entries until ChangeCallback runs.
            -- The state will validate this data key once the choices exist.
            if id == nil and field.type == "List" then id = value end
            values[field.name] = id
        end
    end
    return values
end

local function setTool(settings)
    local tool = LocalPlayer():GetTool("train_spawner_ext")
    local train = MEL.getEntTable(settings.Train)
    if not tool or not train or not train.Spawner then return false end
    tool.Settings, tool.Train = settings, train
    return true
end

function Transport.Send(state)
    local settings = Transport.Encode(state)
    if not setTool(settings) then return false end
    net.Start("train_spawner_open_ext")
    net.WriteTable(settings)
    net.SendToServer()
    return true
end

function Transport.Receive(open)
    net.Receive("train_spawner_open_ext", function()
        local settings = net.ReadTable()
        if istable(settings) and isstring(settings.Train) and istable(settings.options)
            and setTool(settings) then open(settings) end
    end)
end

return Transport
