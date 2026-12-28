--------------------------------------------------------------------------------
-- Box with relays (YaR-13B)
--------------------------------------------------------------------------------
-- Copyright (C) 2013-2018 Metrostroi Team & FoxWorks Aerospace s.r.o.
-- Contains proprietary code. See license.txt for additional information.
--------------------------------------------------------------------------------
MEL.DefineRecipe("mvm_relays", "717_714_mvm")
RECIPE.BackportPriority = 1 -- Workshop only; the server decides before registering this file.

local function isMVM(sys)
    if TURBOSTROI then return MEL.TrainSystems.YAR_13B == "YAR_13B" end
    local class = sys.Train:GetClass()
    return class == "gmod_subway_81-717_mvm" or class == "gmod_subway_81-714_mvm"
end

function RECIPE:InjectSystem()
    MEL.InjectIntoSystemFunction("BPSN", "Think", function(sys)
        if sys.X2[3] ~= 1 or not isMVM(sys) then return end
        -- Inhibit the converter before the overvoltage check can trip RZP.
        sys.X2_1, sys.X2_2, sys.X6_2, sys.Active = 0, 0, 0, 0
        return MEL.Return
    end)

    MEL.InjectIntoSystemFunction("YAR_27", "Initialize", function(sys)
        if not isMVM(sys) then return end
        sys.Train:LoadSystem("RT2r", "Relay", "REV-830", {close_time = 0, open_time = 0.6})
    end, 1)
    MEL.InjectIntoSystemFunction("YAR_27", "Inputs", function(sys, inputs)
        if isMVM(sys) then inputs[#inputs + 1] = "NoRKTT" end
    end, 1)
    MEL.InjectIntoSystemFunction("YAR_27", "TriggerInput", function(sys, name, value)
        if name == "NoRKTT" and isMVM(sys) then sys.NoRKTT = value > 0 end
    end)
    MEL.InjectIntoSystemFunction("YAR_27", "Think", function(sys)
        if not sys.NoRKTT and isMVM(sys) then
            sys.Train.RT2r:TriggerInput("Set", sys.Train.RT2.Value)
        end
    end, 1)

    -- Only this contact needs the extra wire 17 interlock.
    MEL.InjectIntoSystemFunction("YAR_13B", "Initialize", function(sys)
        if not isMVM(sys) then return end
        local relay = sys.Train.RPvozvrat
        local trigger = relay.TriggerInput
        relay.TriggerInput = function(self, name, value)
            if name == "Close" and sys.Train:ReadTrainWire(17) ~= 0 then value = false end
            return trigger(self, name, value)
        end
    end, 1)
end
