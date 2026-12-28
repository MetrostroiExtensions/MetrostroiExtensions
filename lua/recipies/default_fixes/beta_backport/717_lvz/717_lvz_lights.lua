-- Copyright (C) 2026 Anatoly Raev
--
-- This program is free software: you can redistribute it and/or modify
-- it under the terms of the GNU Affero General Public License as
-- published by the Free Software Foundation, either version 3 of the
-- License, or (at your option) any later version.
--
-- This program is distributed in the hope that it will be useful,
-- but WITHOUT ANY WARRANTY; without even the implied warranty of
-- MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
-- GNU Affero General Public License for more details.
--
-- You should have received a copy of the GNU Affero General Public License
-- along with this program.  If not, see <https://www.gnu.org/licenses/>.
MEL.DefineRecipe("717_lvz_lights", "gmod_subway_81-717_lvz")
RECIPE.BackportPriority = 4

local cabLights = {
    [10] = {
        "dynamiclight",
        Vector(425, 0, 30),
        Angle(0, 0, 0),
        Color(216, 161, 92),
        distance = 550,
        brightness = 0.25,
        hidden = "salon"
    },
    Lamps_cab1 = {
        "light",
        Vector(396.5, 14.8, 53),
        Angle(0, 0, 0),
        Color(255, 220, 180),
        brightness = 0.25,
        scale = 0.2,
        texture = "sprites/light_glow02",
        hidden = "Lamps_cab1"
    },
    Lamps_cab2 = {
        "light",
        Vector(428, -1.5, 60),
        Angle(0, 0, 0),
        Color(255, 220, 180),
        brightness = 0.35,
        scale = 0.25,
        texture = "sprites/light_glow02",
        hidden = "Lamps_cab2"
    },
    Lamps2_cab1 = {
        "light",
        Vector(396.5, 14.8, 52.5),
        Angle(0, 0, 0),
        Color(255, 220, 180),
        brightness = 0.25,
        scale = 0.2,
        texture = "sprites/light_glow02",
        hidden = "Lamps2_cab1"
    },
    Lamps2_cab2 = {
        "light",
        Vector(428, -1.3, 59.2),
        Angle(0, 0, 0),
        Color(255, 220, 180),
        brightness = 0.35,
        scale = 0.25,
        texture = "sprites/light_glow02",
        hidden = "Lamps2_cab2"
    },
}

function RECIPE:Inject(ent)
    if SERVER then
        if MEL.InjectIntoSpawnedEnt and ent.Lights and ent.Lights[10] then
            ent:SetLightPower(10, false)
            ent.Lights[10] = nil
        end

        MEL.InjectIntoServerFunction(ent, "Initialize", function(wagon)
            if wagon.Lights and wagon.Lights[10] then
                wagon:SetLightPower(10, false)
                wagon.Lights[10] = nil
            end
        end, 1)
    end

    if CLIENT then
        if ent.Lights then
            for id, light in pairs(cabLights) do
                ent.Lights[id] = table.Copy(light)
            end
        end

        MEL.InjectIntoClientFunction(ent, "Think", function(wagon)
            if not wagon.RenderClientEnts or wagon.CreatingCSEnts then return end
            local lamps_cab1 = wagon.Anims and wagon.Anims["lamps_cab1"] and wagon.Anims["lamps_cab1"].value or 0
            local lamps_cab2 = wagon.Anims and wagon.Anims["lamps_cab2"] and wagon.Anims["lamps_cab2"].value or 0
            local cabStrength = (lamps_cab1 * 0.3 + lamps_cab2 * 0.7) ^ 1.5
            wagon:SetLightPower(10, cabStrength > 0, cabStrength)
            if wagon.KVR then
                wagon:SetLightPower("Lamps_cab1", lamps_cab1 > 0, lamps_cab1)
                wagon:SetLightPower("Lamps_cab2", lamps_cab2 > 0, lamps_cab2)
                wagon:SetLightPower("Lamps2_cab1", false, 0)
                wagon:SetLightPower("Lamps2_cab2", false, 0)
            else
                wagon:SetLightPower("Lamps_cab1", false, 0)
                wagon:SetLightPower("Lamps_cab2", false, 0)
                wagon:SetLightPower("Lamps2_cab1", lamps_cab1 > 0, lamps_cab1)
                wagon:SetLightPower("Lamps2_cab2", lamps_cab2 > 0, lamps_cab2)
            end
        end, 1)
    end
end

function RECIPE:InjectNeeded()
    if Metrostroi.Version > 1537278077 then return false end
    return true
end
