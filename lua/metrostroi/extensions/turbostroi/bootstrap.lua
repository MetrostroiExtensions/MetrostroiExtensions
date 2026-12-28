-- Run the recipes after all system definitions, before the first constructor.
if not TURBOSTROI then return end

function MEL._LogError(message)
    print("[MEL/Turbostroi] " .. tostring(message))
end

local function applyRecipes()
    RECIPE = nil
    -- The complete top-level list is available even before nested constructors.
    MEL.TrainSystems = {}
    for alias, base in pairs(LoadSystems or {}) do
        if type(base) == "table" then
            MEL.TrainSystems[base[1]] = base[2]
        else
            MEL.TrainSystems[alias] = base
        end
    end
    MEL._ApplySystemRecipes()

    for key, methods in pairs(MEL.FunctionInjectStack) do
        local system = Metrostroi.BaseSystems[key:sub(5)] -- sys_<base name>
        for method, priorities in pairs(methods) do
            if system and type(system[method]) == "function" then
                system[method] = MEL._BuildInject(system[method], priorities)
            else
                MEL._LogError("Missing method " .. key .. "." .. method)
            end
        end
    end
end

local initialize = Initialize
local applied = false
function Initialize(...)
    -- Some v2 workers call Initialize again once CurrentTime is available.
    if not applied then
        applied = true
        local ok, err = pcall(applyRecipes)
        if not ok then MEL._LogError(err) end
    end
    return initialize(...)
end
