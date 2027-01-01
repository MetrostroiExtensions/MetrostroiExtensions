TOOL.AddToMenu = false
local utils = include("entities/gmod_train_spawner_ext/utils.lua")
local Wagons = SERVER and include("entities/gmod_train_spawner_ext/wagons.lua")
local coupling = SERVER and include("entities/gmod_train_spawner_ext/sv_coupling.lua")
if CLIENT then
    language.Add("tool.train_spawner_ext.name", "Train Spawner")
    language.Add("tool.train_spawner_ext.desc", "Spawns a train")
    language.Add("tool.train_spawner_ext.0", "Primary: Spawns a full train. Secondary: Reverse facing (yellow ed when facing the opposite side). Reload: Copy train settings.")
    language.Add("SBoxLimit_spawner_wrong_pos", "Wrong train position! Can't spawn")
    language.Add("SBoxLimit_spawner_restrict", "This train is restricted for you")
end

local function Trace(ply, tr)
    local verticaloffset = 5 -- Offset for the train model
    local distancecap = 2000 -- When to ignore hitpos and spawn at set distanace
    local pos, ang = nil
    local inhibitrerail = false
    --TODO: Make this work better for raw base ent
    if tr.Hit then
        -- Setup trace to find out of this is a track
        local tracesetup = {}
        tracesetup.start = tr.HitPos
        tracesetup.endpos = tr.HitPos + tr.HitNormal * 80
        tracesetup.filter = ply
        local tracedata = util.TraceLine(tracesetup)
        if tracedata.Hit then
            -- Trackspawn
            pos = (tr.HitPos + tracedata.HitPos) / 2 + Vector(0, 0, verticaloffset)
            ang = tracedata.HitNormal
            ang:Rotate(Angle(0, 90, 0))
            ang = ang:Angle()
            -- Bit ugly because Rotate() messes with the orthogonal vector | Orthogonal? I wrote "origional?!" :V
        else
            -- Regular spawn
            if tr.HitPos:Distance(tr.StartPos) > distancecap then
                -- Spawnpos is far away, put it at distancecap instead
                pos = tr.StartPos + tr.Normal * distancecap
                inhibitrerail = true
            else
                -- Spawn is near
                pos = tr.HitPos + tr.HitNormal * verticaloffset
            end

            ang = Angle(0, tr.Normal:Angle().y, 0)
        end
    else
        -- Trace didn't hit anything, spawn at distancecap
        pos = tr.StartPos + tr.Normal * distancecap
        ang = Angle(0, tr.Normal:Angle().y, 0)
    end
    return {pos, ang, inhibitrerail}
end

local function UpdateGhostPos(pl)
    local trace = util.TraceLine(util.GetPlayerTrace(pl))
    local tbl = Metrostroi.RerailGetTrackData(trace.HitPos, pl:GetAimVector())
    if not tbl then tbl = Trace(pl, trace) end
    local class = IsValid(trace.Entity) and trace.Entity:GetClass()
    local pos, ang = Vector(0, 0, 0), Angle(0, 0, 0)
    if tbl[3] ~= nil then
        pos = tbl[1] + Vector(0, 0, 55)
        ang = tbl[2]
        return pos, ang, false, not class or (class == "func_door" or class == "prop_door_rotating")
    else
        pos = tbl.centerpos + Vector(0, 0, 112)
        ang = tbl.right:Angle() + Angle(0, 90, 0)
        return pos, ang, true, not class or (class == "func_door" or class == "prop_door_rotating")
    end
end

local function UpdateWagPos(pl)
    local trace = util.TraceLine(util.GetPlayerTrace(pl))
    local tbl = Metrostroi.RerailGetTrackData(trace.HitPos, pl:GetAimVector())
    if not tbl then tbl = Trace(pl, trace) end
    local pos, ang = Vector(0, 0, 0), Angle(0, 0, 0)
    if tbl[3] ~= nil then
        pos = tbl[1]
        ang = tbl[2]
        return pos, ang, false
    else
        -- Initialize already raises the car by up to 150 units. Keep the
        -- first downward rerail trace below low tunnel ceilings.
        pos = tbl.centerpos + Vector(0, 0, 32)
        ang = tbl.right:Angle() + Angle(0, 90, 0)
        return pos, ang, true
    end
end

function TOOL:UpdateGhost()
    local good, canDraw
    for i, e in ipairs(self.GhostEntities) do
        local t = self.Model[i]
        local pos, ang
        if i == 1 then
            pos, ang, good, canDraw = UpdateGhostPos(self:GetOwner())
            if self:GetOwner():GetNW2Bool("metrostroi_train_spawner_rev") then ang = ang + Angle(0, 180, 0) end
        elseif type(t) ~= "string" then
            pos, ang = self.GhostEntities[1]:LocalToWorld(t.pos or Vector(0, 0, 0)), self.GhostEntities[1]:LocalToWorldAngles(self.Model[i].ang or Angle(0, 0, 0))
        else
            pos, ang = self.GhostEntities[1]:GetPos(), self.GhostEntities[1]:GetAngles()
        end

        e:SetNoDraw(not canDraw)
        --if not pos then bad = true else pos,ang = rpos,rang end
        if not good then
            e:SetColor(Color(255, 150, 150, 255))
        elseif self:GetOwner():GetNW2Bool("metrostroi_train_spawner_rev") then
            e:SetColor(Color(255, 255, 150, 255))
        else
            e:SetColor(Color(255, 255, 255, 255))
        end

        e:SetPos(pos)
        e:SetAngles(ang)
    end
end

function TOOL:Holster()
    if not IsFirstTimePredicted() or SERVER then return end
end

function TOOL:Think()
    if not self.Train then return end
    if CLIENT and self.Train.Spawner.model then
        if not self.GhostEntities then self.GhostEntities = {} end
        if not IsValid(self.GhostEntities[1]) or self.Model ~= self.Train.Spawner.model then
            self.Model = self.Train.Spawner.model
            for _, e in pairs(self.GhostEntities) do
                SafeRemoveEntity(e)
            end

            self.GhostEntities = {}
            if isstring(self.Model) then
                self.GhostEntities[1] = ClientsideModel(self.Model, RENDERGROUP_OPAQUE)
                self.GhostEntities[1]:SetModel(self.Model)
            else
                for i, t in pairs(self.Model) do
                    if isstring(t) then
                        self.GhostEntities[i] = ClientsideModel(t, RENDERGROUP_OPAQUE)
                        self.GhostEntities[i]:SetModel(t)
                    else
                        self.GhostEntities[i] = ClientsideModel(t[1], RENDERGROUP_OPAQUE)
                        self.GhostEntities[i]:SetModel(t[1])
                    end
                end
            end

            for i, e in pairs(self.GhostEntities) do
                e:SetRenderMode(RENDERMODE_TRANSALPHA)
                e.GetBodyColor = function() return Vector(1, 1, 1) end
                e.GetDirtLevel = function() return 0.25 end
            end

            hook.Add("Think", self.GhostEntities[1], function() if not IsValid(self:GetOwner():GetActiveWeapon()) or self:GetOwner():GetActiveWeapon():GetClass() ~= "gmod_tool" or GetConVar("gmod_toolmode"):GetString() ~= "train_spawner_ext" then self:OnRemove() end end)
            local oldOR = self.GhostEntities[1].OnRemove
            self.GhostEntities[1].OnRemove = function(ent)
                hook.Remove("Think", ent)
                if oldOR then oldOR(ent) end
            end
        else
            self:UpdateGhost()
        end
    end
    ---if SERVER then self.Rev = self.Rev end
end

local function setValue(entity, name, value)
    if isnumber(value) then
        entity:SetNW2Int(name, value)
    elseif isstring(value) then
        entity:SetNW2String(name, value)
    elseif isbool(value) then
        entity:SetNW2Bool(name, value)
    end
end

local function newOperation(tool, stock)
    -- Read the count checked by the active tool's LeftClick. Stock settings
    -- are flat and must stay that way for MetrostroiSpawnerUpdate hooks.
    return {
        count = stock and tool.Settings.WagNum or tool.Settings.wagonCount,
        options = stock and tool.Settings or tool.Settings.options,
        fields = utils.convertToNamedFormat(tool.Train.Spawner),
        -- A single snapshot per consist is shared by per-train recipe callbacks.
        stored = stock and tool.Settings or utils.wagonSettings(tool.Settings),
        choices = {}
    }
end

local function setOptions(tool, ent, rotated, i, single, operation)
    operation = operation or newOperation(tool)
    for _, option in ipairs(operation.fields) do
        local value = operation.options[option.Name]
        if option.RandomPerConsist and value == nil then value = 1 end
        if option.WagonCallback and isfunction(option.WagonCallback) then
            option.WagonCallback(ent, value, rotated, i, operation.count, single)
        else
            setValue(ent, option.Name, value)
        end
    end
end
TOOL.setOptions = setOptions

local function applySettings(tool, wagon, rotated, index, operation, editMode)
    local spawner = tool.Train.Spawner
    local settings = tool.Settings
    wagon._Settings = operation.stored
    setOptions(tool, wagon, rotated, index, editMode == "single", operation)
    if spawner.func then spawner.func(wagon, index, operation.count, rotated) end
    if spawner.wagfunc then
        wagon:GenerateWagonNumber(function(_, number) return spawner.wagfunc(wagon, index, number) end)
    elseif editMode then
        wagon:GenerateWagonNumber()
    end

    if wagon.TrainSpawnerUpdate then
        wagon.MELConsistChoices = operation.choices
        wagon:TrainSpawnerUpdate()
        wagon.MELConsistChoices = nil
    end
    for name, update in pairs(wagon.CustomSpawnerUpdates or {}) do
        if name ~= "BaseClass" then update(wagon) end
    end
    hook.Run("MetrostroiSpawnerUpdate", wagon, settings)
    wagon:UpdateTextures()
end

function TOOL:SpawnWagon(trace, stock)
    if CLIENT then return end
    local ply = self:GetOwner()
    local spawner = self.Train.Spawner
    local operation = newOperation(self, stock)
    local count = operation.count
    if count < 1 then return false end
    local trains, links = {}, {}
    local previousRotated = false
    local onTrack
    local function locate(player)
        local pos, ang, track = UpdateWagPos(player)
        onTrack = track
        return pos, ang, track
    end

    -- spawnfunc may add temporary state while choosing the car classes.
    local settings = table.Copy(operation.stored)
    settings.WagNum = count

    -- Preserve the original spawner's entity index randomization.
    local placeholders = {}
    for i = 1, math.random(12) do
        local sprite = ents.Create("env_sprite")
        if not IsValid(sprite) then break end
        sprite:Spawn()
        placeholders[i] = sprite
    end

    local function abortSpawn()
        for _, wagon in ipairs(trains) do SafeRemoveEntity(wagon) end
        for _, sprite in ipairs(placeholders) do SafeRemoveEntity(sprite) end
        ply:LimitHit("spawner_wrong_pos")
        return false
    end

    for i = 1, count do
        local rotated = false
        if i > 1 then
            if spawner.rotatefunc then
                rotated = spawner.rotatefunc(i, count) and true or false
            else
                rotated = i == count or math.random() > 0.5
            end
        end

        local class = spawner.head or self.Train.ClassName
        if spawner.spawnfunc then
            class = spawner.spawnfunc(i, settings, self.Train)
        elseif i > 1 and i < count then
            class = spawner.interim or class
        end
        if not class then return abortSpawn() end

        local wagon
        if i == 1 then
            wagon = self.Train:SpawnFunction(ply, trace, class, ply:GetNW2Bool("metrostroi_train_spawner_rev"), locate)
        else
            wagon = ents.Create(class)
            if not IsValid(wagon) then return abortSpawn() end
            wagon.Owner = ply
            wagon:Spawn()
        end
        if not IsValid(wagon) then return abortSpawn() end
        trains[i] = wagon
        -- Both versions of SpawnFunction can return the leading car after
        -- a failed rerail. A successful rerail makes it temporarily non-solid.
        if i == 1 and onTrack and wagon:GetSolid() ~= SOLID_NONE then return abortSpawn() end
        if count > 1 and (not IsValid(wagon.FrontBogey) or not IsValid(wagon.RearBogey)) then return abortSpawn() end
        if i > 1 then
            local link = coupling.Place(trains[i - 1], wagon, previousRotated, rotated, onTrack)
            if not link then return abortSpawn() end
            links[i - 1] = link
        end

        applySettings(self, wagon, rotated, i, operation)
        wagon.FrontAutoCouple = (i > 1 and not rotated) or (i < count and rotated)
        wagon.RearAutoCouple = (i > 1 and rotated) or (i < count and not rotated)
        previousRotated = rotated
    end

    for _, sprite in ipairs(placeholders) do SafeRemoveEntity(sprite) end
    undo.Create(spawner.head or self.Train.ClassName)
    for _, wagon in ipairs(trains) do undo.AddEntity(wagon) end
    undo.SetPlayer(ply)
    undo.SetCustomUndoText("Undone a train")
    undo.Finish()
    if spawner.postfunc then spawner.postfunc(trains, count) end
    coupling.Start(trains, links)
end

function TOOL:OnRemove()
    self:Finish()
end

function TOOL:Finish()
    if self.GhostEntities then
        for _, e in pairs(self.GhostEntities) do
            SafeRemoveEntity(e)
        end
    end
    self.GhostEntities = {}
end

local function selectTool(ply, settings)
    local tool = ply:GetTool("train_spawner_ext")
    if not tool then return end
    local class = istable(settings) and settings.Train
    local train = isstring(class) and scripted_ents.Get(class)
    local copy = train and utils.copySettings(settings, train.Spawner)
    if not copy then return end
    tool.AllowSpawn = true
    tool.Settings, tool.Train = copy, train
    ply:ConCommand("gmod_tool train_spawner_ext")
    ply:SelectWeapon("gmod_tool")
    return copy
end

function TOOL:Reload(trace)
    if CLIENT then return end
    local ply = self:GetOwner()
    if IsValid(trace.Entity) and trace.Entity._Settings then
        local settings = selectTool(ply, trace.Entity._Settings)
        if settings then
            net.Start("train_spawner_open_ext")
            net.WriteTable(settings)
            net.Send(ply)
            return
        end
    end

    local spawner = scripted_ents.GetStored("gmod_train_spawner_ext")
    if spawner then spawner.t:SpawnFunction(ply) end
end

local function editTrain(tool, target, single)
    local spawner = tool.Train.Spawner
    if target.ClassName ~= (spawner.head or tool.Train.ClassName) and target.ClassName ~= spawner.interim then return end

    local operation = newOperation(tool)
    if single then
        -- A single-car edit with "Random" keeps the existing shared choices.
        for name, field in pairs(MEL.RandomFields[target:GetClass()] or {}) do
            if field.perConsist then
                local value = MEL.GetRealSpawnerValue(target, name)
                if value > 1 then operation.choices[name] = value end
            end
        end
    end

    -- Changing an electrical connector can rebuild WagonList during the edit.
    local wagons = table.Copy(target.WagonList)
    for i, wagon in ipairs(wagons) do
        if single and wagon ~= target then continue end
        local rotated = i > 1 and wagon.RearTrain == wagons[i - 1]
        applySettings(tool, wagon, rotated, i, operation, single and "single" or "consist")
    end
    if spawner.postfunc then spawner.postfunc(single and {target} or wagons, tool.Settings.wagonCount) end
end

local function canSpawn(tool)
    local owner, settings = tool:GetOwner(), tool.Settings
    local maximum = GetConVar("metrostroi_maxwagons"):GetInt()
    local limits = Wagons.Limits(tool.Train.Spawner, maximum)
    local count = Wagons.Count(limits, settings.wagonCount)
    local remaining = math.min(
        GetConVar("metrostroi_maxtrains_onplayer"):GetInt() * maximum - Metrostroi.TrainCountOnPlayer(owner),
        GetConVar("metrostroi_maxtrains"):GetInt() * maximum - Metrostroi.TrainCount()
    )
    if limits.unavailable or count > remaining then
        owner:LimitHit("train_limit")
        return false
    end

    settings.wagonCount, settings.WagNum = count, count
    local blocked = hook.Run("MetrostroiSpawnerRestrict", owner, settings)
    local approved = Wagons.AfterRestriction(limits, count, settings, remaining)
    if blocked or not approved then
        settings.wagonCount, settings.WagNum = count, count
        owner:LimitHit(blocked and "spawner_restrict" or "train_limit")
        return false
    end
    settings.wagonCount, settings.WagNum = approved, approved
    return true
end

function TOOL:LeftClick(trace)
    if not self.Train then return end
    local class = IsValid(trace.Entity) and trace.Entity:GetClass()
    if class and (trace.Entity.Spawner or class ~= "func_door" and class ~= "prop_door_rotating") then
        if SERVER then editTrain(self, trace.Entity, false) end
        return
    end

    if not self.AllowSpawn or SERVER and not canSpawn(self) then return end
    self:SpawnWagon(trace)
    return
end

function TOOL:RightClick(trace)
    if not self.Train then return end
    if IsValid(trace.Entity) then
        if SERVER then editTrain(self, trace.Entity, true) end
        return
    end

    if not self.AllowSpawn or not self.Train then return end
    if CLIENT then return end
    self.Rev = not self.Rev
    self:GetOwner():SetNW2Bool("metrostroi_train_spawner_rev", self.Rev)
end

function TOOL.BuildCPanel(panel)
    panel:SetName("#Tool.train_spawner_ext.name")
    panel:Help("#Tool.train_spawner_ext.desc")
end

if SERVER then
    util.AddNetworkString("train_spawner_open_ext")
    net.Receive("train_spawner_open_ext", function(len, ply)
        selectTool(ply, net.ReadTable())
    end)
    return
end
