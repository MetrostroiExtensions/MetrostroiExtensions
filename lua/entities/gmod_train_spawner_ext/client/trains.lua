local Trains = {}

function Trains.List()
    -- list.Get copies the entire registry, so take just one snapshot per refresh.
    local spawnable = list.Get("SpawnableEntities") or {}
    local trains, seen = {}, {}
    local function add(class)
        local ent = MEL.getEntTable(class)
        if not ent or not istable(ent.Spawner) or seen[class] then return end
        seen[class] = true
        if hook.Run("Metrostroi.Spawner.RestrictTypeOnClient", class) then return end
        local entry, train = spawnable[class], ent.SubwayTrain
        local title = entry and entry.PrintName or ent.Spawner.Name
        if not title and train and train.Name and train.Manufacturer then
            title = string.format("%s (%s)", train.Name, train.Manufacturer)
        end
        trains[#trains + 1] = {class = class, title = title or class}
    end
    for _, class in pairs(MEL.TrainClasses or {}) do add(class) end
    -- Recipes may have failed to initialize. Never bypass a client restriction.
    if not next(seen) then
        for class in pairs(spawnable) do
            local stored = scripted_ents.GetStored(class)
            if stored and istable(stored.t.Spawner) then add(class) end
        end
    end
    table.sort(trains, function(a, b) return a.class < b.class end)
    return trains
end

return Trains
