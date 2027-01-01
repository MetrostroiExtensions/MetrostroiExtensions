local Wagons = {}

function Wagons.Limits(spawner, maximum)
    local max = math.max(maximum, 1)
    local limits = {min = 1, max = max, unavailable = maximum < 1}
    local allowed = spawner.WagNumTable
    if not istable(allowed) or #allowed == 0 then return limits end
    limits.allowed = {}
    for _, count in ipairs(allowed) do
        if isnumber(count) and count >= 1 and count <= max and count % 1 == 0 then
            table.insert(limits.allowed, count)
        end
    end
    table.sort(limits.allowed)
    if #limits.allowed == 0 then
        limits.unavailable = true
        limits.min = max
    else
        limits.min = limits.allowed[1]
        limits.max = limits.allowed[#limits.allowed]
    end
    return limits
end

-- Match the stock spawner's lower allowed length between discrete stops.
function Wagons.Count(limits, value)
    local count = math.Clamp(math.Round(value), limits.min, limits.max)
    if not limits.allowed then return count end
    for i = #limits.allowed, 1, -1 do
        if count >= limits.allowed[i] then return limits.allowed[i] end
    end
    return limits.min
end

-- Metrostroi Advanced can raise WagNum to the server minimum. MEL callbacks
-- may instead edit wagonCount. Never round a hook's minimum back down.
function Wagons.AfterRestriction(limits, requested, settings, remaining)
    local count = settings.WagNum
    if count == requested then count = settings.wagonCount end
    if not isnumber(count) or count % 1 ~= 0 or count > remaining or limits.unavailable then return end
    if Wagons.Count(limits, count) == count then return count end
end

return Wagons
