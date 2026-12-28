--------------------------------------------------------------------------------
-- ASNP announcer and announcer-related code for 81-70*/81-71* trains
--------------------------------------------------------------------------------
-- Copyright (C) 2013-2018 Metrostroi Team & FoxWorks Aerospace s.r.o.
-- Contains proprietary code. See license.txt for additional information.
--------------------------------------------------------------------------------
MEL.DefineRecipe("717_asnp", "gmod_subway_81-717_mvm")
RECIPE.BackportPriority = 1 -- Workshop only; the server decides before registering this file.

function RECIPE:InjectSystem()
    MEL.InjectIntoSystemFunction("81_71_ASNP", "Initialize", function(sys)
        if TURBOSTROI then
            if MEL.TrainSystems.Panel ~= "81_717_Panel" then return end
        elseif sys.Train:GetClass() ~= "gmod_subway_81-717_mvm" then return end
        table.insert(sys.TriggerNames, "R_ASNPPath")
        table.insert(sys.TriggerNames, "R_Radio")
        if not sys.Train.R_ASNPPath then
            sys.Train:LoadSystem("R_ASNPPath", "Relay", "Switch", {normally_closed = false, bass = true})
        end
    end, 1)
end
