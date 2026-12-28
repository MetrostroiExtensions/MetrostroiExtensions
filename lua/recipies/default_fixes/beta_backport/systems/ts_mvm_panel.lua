--------------------------------------------------------------------------------
-- 81-717 Moscow controller panel
--------------------------------------------------------------------------------
-- Copyright (C) 2013-2018 Metrostroi Team & FoxWorks Aerospace s.r.o.
-- Contains proprietary code. See license.txt for additional information.
--------------------------------------------------------------------------------
MEL.DefineRecipe("mvm_panel", "gmod_subway_81-717_mvm")

function RECIPE:InjectSystem()
    MEL.InjectIntoSystemFunction("81_717_Panel", "Initialize", function(sys)
        local train = sys.Train
        local function add(name, settings)
            -- MetroPack can also load CabFusesCapOpen at wagon level.
            if train[name] or (TURBOSTROI and MEL.TrainSystems[name]) then return end
            train:LoadSystem(name, "Relay", "Switch", settings or {bass = true})
        end
        add("CabFusesCapOpen")
        add("UESPM_Power")
        add("UESPM_Call")
        add("UESPM_Reset")
        add("VA")
        if not train.C1 then add("C1", {bass = true, close_time = 4.5 + math.random()}) end
        add("VKST", {bass = true, normally_closed = true})
        sys.LEKK, sys.OneFreq, sys.IST = sys.LEKK or 0, sys.OneFreq or 0, sys.IST or 0
    end, 1)
    MEL.InjectIntoSystemFunction("81_717_Panel", "Outputs", function(sys, outputs)
        local present = {}
        for _, name in ipairs(outputs) do present[name] = true end
        for _, name in ipairs({"LEKK", "OneFreq", "IST"}) do
            if not present[name] then outputs[#outputs + 1] = name end
        end
    end, 1)
end
