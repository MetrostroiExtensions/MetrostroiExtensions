--------------------------------------------------------------------------------
-- 81-718 Route number helper system
--------------------------------------------------------------------------------
-- Copyright (C) 2013-2018 Metrostroi Team & FoxWorks Aerospace s.r.o.
-- Contains proprietary code. See license.txt for additional information.
--------------------------------------------------------------------------------
MEL.DefineRecipe("718_route_number", "gmod_subway_81-718")

function RECIPE:InjectSystem()
    if Metrostroi.Version > 1537278077 then return end
    local system = "81_718_RouteNumber"
    if SERVER then
        MEL.InjectIntoSystemFunction(system, "Initialize", function(sys)
            local owner = sys.Train.Owner
            if not IsValid(owner) then return end
            local num = tonumber(owner:GetInfo("metrostroi_route_number")) or 0
            sys.RouteNumber = string.format("%03d", num * 10 ^ (3 - sys.Max) % 1000)
            sys.Train:SetNW2String("RouteNumber", sys.RouteNumber)
        end, 1)
    else
        -- Workshop formats the number with only two digits. Correct just the
        -- leading zeroes when it refreshes a three-digit value below 100.
        MEL.InjectIntoSystemFunction(system, "ClientThink", function(sys)
            local train = sys.Train
            local number = train:GetNW2String("RouteNumber", "00")
            if sys.Reloaded and sys.RouteNumber == number then return end
            local value = tonumber(number)
            if not value or value >= 100 or not train.ClientEnts.route1 then return end
            local digits = string.format("%03d", value)
            for i = 1, 2 do
                for _, suffix in ipairs({"", "_s", "_r"}) do
                    local part = train.ClientEnts["route" .. i .. suffix]
                    if IsValid(part) then part:SetSkin(tonumber(digits:sub(i, i))) end
                end
            end
            sys.RouteNumber, sys.Reloaded = number, true
            return MEL.Return
        end)
    end
end
