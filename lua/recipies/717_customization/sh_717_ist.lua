MEL.DefineRecipe("717_ist", "gmod_subway_81-717_mvm")

function RECIPE:InjectSpawner(entclass)
    MEL.AddSpawnerField(entclass, {
        Name = "ISTEquipment",
        Section = "Cabine",
        Translation = "Spawner.717.ISTEquipment",
        Type = "List",
        AlsoBase = true,
        Elements = {"Random", "Present", "Absent"}
    }, true)
end

local function withoutIST(wagon)
    return MEL.IsSpawnerSelected(wagon, "ISTEquipment", "Absent")
end

function RECIPE:Inject(ent)
    if CLIENT then
        MEL.HideClientProp(ent, "VKSTToggle", withoutIST)
        MEL.HideClientProp(ent, "!IST", withoutIST)
        MEL.HideClientProp(ent, "!IST_lamp", withoutIST)
        return
    end

    MEL.InjectIntoServerFunction(ent, "TrainSpawnerUpdate", function(wagon)
        local switch = wagon.VKST
        if not switch then return end

        if withoutIST(wagon) then
            switch:TriggerInput("Set", 0)
            switch:TriggerInput("Block", 1)
            wagon.MELRemovedIST = true
        elseif wagon.MELRemovedIST then
            -- Restore the normally closed switch only when reinstalling it.
            switch:TriggerInput("Block", 0)
            switch:TriggerInput("Set", 1)
            wagon.MELRemovedIST = nil
        end
    end, 1)
end
