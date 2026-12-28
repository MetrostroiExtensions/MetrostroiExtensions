-- Clients cache InputsList and OutputsList without running server constructors.
MEL.DefineRecipe("mvm_ports", "717_714_mvm")
RECIPE.BackportPriority = 1

local function addPorts(system, method, names)
    MEL.InjectIntoSystemFunction(system, method, function(sys, ports)
        local class = sys.Train:GetClass()
        if class ~= "gmod_subway_81-717_mvm" and class ~= "gmod_subway_81-714_mvm" then return end
        for _, name in ipairs(names) do ports[#ports + 1] = name end
    end, 1)
end

function RECIPE:InjectSystem()
    addPorts("81_717_Panel", "Outputs", {"LEKK", "OneFreq", "IST"})
    addPorts("81_717_Pneumatic", "Outputs", {"WorkingChamberPressure"})
    addPorts("YAR_27", "Inputs", {"NoRKTT"})
end
