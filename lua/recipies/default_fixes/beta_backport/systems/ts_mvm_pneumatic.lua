--------------------------------------------------------------------------------
-- 81-717 pneumatic system
--------------------------------------------------------------------------------
-- Copyright (C) 2013-2018 Metrostroi Team & FoxWorks Aerospace s.r.o.
-- Contains proprietary code. See license.txt for additional information.
--------------------------------------------------------------------------------
MEL.DefineRecipe("mvm_pneumatic", "717_714_mvm")

local function isMVM(sys)
    if TURBOSTROI then return MEL.TrainSystems.YAR_13B == "YAR_13B" end
    local class = sys.Train:GetClass()
    return class == "gmod_subway_81-717_mvm" or class == "gmod_subway_81-714_mvm"
end

-- The 714 on Git already uses its own stock pneumatic settings.
local function applies(sys)
    if TURBOSTROI then
        return MEL.TrainSystems.Panel == "81_717_Panel" or
            (MEL.TrainSystems.Panel == "81_714_Panel" and isMVM(sys))
    end
    return isMVM(sys) and (Metrostroi.Version <= 1537278077 or sys.Train:GetClass() == "gmod_subway_81-717_mvm")
end

function RECIPE:InjectSystem()
    MEL.InjectIntoSystemFunction("81_717_Pneumatic", "Initialize", function(sys)
        if not applies(sys) then return end
        if TURBOSTROI and MEL.TrainSystems.Panel == "81_714_Panel" and sys.WorkingChamberPressure ~= nil then return end
        if not sys.Train.AutostopValve then sys.Train:LoadSystem("AutostopValve", "Relay", "Switch") end
        sys.TLDisconnectPressure, sys.BLDisconnectPressure = 0, 0
        sys.BLDisconnect, sys.TLDisconnect = true, true
        if sys.WorkingChamberPressure == nil then
            sys.WorkingChamberPressure, sys.WCChargeValve = 0, true
            sys.PN1, sys.PN2, sys.cranPres = 0, 0, 0
            sys.DoorLeft, sys.DoorRight = false, false
            if not TURBOSTROI then
                sys.LeftDoorStuck = {false, false, false, false}
                sys.RightDoorStuck = {false, false, false, false}
            end
        end
    end, 1)
    MEL.InjectIntoSystemFunction("81_717_Pneumatic", "Outputs", function(sys, outputs)
        if not applies(sys) then return end
        for _, name in ipairs(outputs) do
            if name == "WorkingChamberPressure" then return end
        end
        outputs[#outputs + 1] = "WorkingChamberPressure"
    end, 1)
end
