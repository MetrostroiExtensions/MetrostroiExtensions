-- Copyright (C) 2025 Anatoly Raev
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
-- Adapted from MetrostroiAddon. See recipies/default_fixes/beta_backport/WARNING.lua.
local population = include("metrostroi/extensions/backports/platform_population.lua")
local validEntity = IsValidEnt or IsValid

return function(platform)
    platform.PrevTime = platform.PrevTime or CurTime()
    platform.DeltaTime = CurTime() - platform.PrevTime
    platform.PrevTime = CurTime()
    if platform:IsDormant() then
        if population.cancel(platform) or platform.Pool then platform:OnRemove() end
        return
    end

    if platform:GetNW2Bool("MustPlayAnnounces") then
        platform.PassengerSounds:SetSoundLevel(105)
        platform.PassengerSounds:Play()
        platform.PassengerSounds:SetSoundLevel(105)
        platform.PassengerSounds:ChangeVolume(0.3)
    else
        if platform.PassengerSounds:IsPlaying() then platform.PassengerSounds:Stop() end
    end

    if platform:GetNW2Bool("MustPlaySpooky") then
        platform.NonPassengerSounds:SetSoundLevel(105)
        platform.NonPassengerSounds:Play()
        platform.NonPassengerSounds:SetSoundLevel(105)
        platform.NonPassengerSounds:ChangeVolume(1)
    else
        if platform.NonPassengerSounds:IsPlaying() then platform.NonPassengerSounds:Stop() end
    end

    -- Platform parameters
    local platformStart = platform:GetNW2Vector("PlatformStart", false)
    local platformEnd = platform:GetNW2Vector("PlatformEnd", false)
    local stationCenter = platform:GetPos()
    if not platformStart or not platformEnd or not stationCenter or not platform:GetNW2Float("X0", false) or not platform:GetNW2Float("Sigma", false) then return end
    -- Platforms with tracks in middle
    local dot = (stationCenter - platformStart):Cross(platformEnd - platformStart)
    if dot.z > 0.0 then
        local a, b = platformStart, platformEnd
        platformStart, platformEnd = b, a
    end

    local poolReady = platform.Pool and #platform.Pool == platform:PoolSize()
    if not poolReady and stationCenter:Length() > 0.0 then
        -- On the first Think the network hooks may not have seen
        -- PopulatePlatform yet, especially with the budget disabled.
        if not platform.Pool and MEL.Profiler and MEL.Profiler._observePlatform then MEL.Profiler._observePlatform(platform) end
        population.populate(platform, platformStart, platformEnd, stationCenter)
    end
    local modelCount = 0
    -- Check if set of models changed
    if CurTime() - (platform.ModelCheckTimer or 0) > 1.0 and poolReady then
        platform.ModelCheckTimer = CurTime()
        local WindowStart = platform:GetNW2Int("WindowStart")
        local WindowEnd = platform:GetNW2Int("WindowEnd")
        for i = 1, platform:PoolSize() do
            local in_bounds = false
            if WindowStart <= WindowEnd then in_bounds = i >= WindowStart and i < WindowEnd end
            if WindowStart > WindowEnd then in_bounds = i >= WindowStart or i <= WindowEnd end
            if in_bounds then
                -- Model in window
                if not platform.ClientModels[i] then
                    platform.ClientModels[i] = ClientsideModel(platform.Pool[i].model, RENDERGROUP_OPAQUE)
                    platform.ClientModels[i]:SetPos(platform.Pool[i].pos)
                    platform.ClientModels[i]:SetAngles(platform.Pool[i].ang)
                    platform.ClientModels[i]:SetSkin(math.floor(platform.ClientModels[i]:SkinCount() * platform.Pool[i].skin))
                    platform.ClientModels[i]:SetModelScale(platform.Pool[i].scale, 0)
                    platform.ClientModels[i]:DestroyShadow()
                    platform.ClientModels[i]:DrawShadow(false)
                    modelCount = modelCount + 1
                    if modelCount > 15 then
                        poolReady = false
                        platform.ModelCheckTimer = platform.ModelCheckTimer - 0.9
                        break
                    end
                end
            else
                -- Model found that is not in window
                if validEntity(platform.ClientModels[i]) then
                    -- Get nearest door
                    local count = platform:GetNW2Int("TrainDoorCount", 0)
                    local distance = 1e9
                    local target = Vector(0, 0, 0)
                    for j = 1, count do
                        local vec = platform:GetNW2Vector("TrainDoor" .. j, Vector(0, 0, 0))
                        local d = vec:DistToSqr(platform.ClientModels[i]:GetPos())
                        if d < distance then
                            target = vec
                            distance = d
                        end
                    end

                    -- Add to list of cleanups
                    table.insert(platform.CleanupModels, {
                        ent = platform.ClientModels[i],
                        target = target,
                    })

                    platform.ClientModels[i] = nil
                end
            end
        end
    end

    -- Add models for cleanup of people who left trains
    platform.PassengersLeft = platform.PassengersLeft or platform:GetNW2Int("PassengersLeft")
    while poolReady and platform.PassengersLeft < platform:GetNW2Int("PassengersLeft") do
        -- Get random door
        local count = platform:GetNW2Int("TrainDoorCount", 0)
        local i = math.max(1, math.min(count, 1 + math.floor((count - 1) * math.random() + 0.5)))
        local pos = platform:GetNW2Vector("TrainDoor" .. i, Vector(0, 0, 0))
        pos.z = platform:GetPos().z
        -- Create clientside model
        local i = math.max(1, math.min(platform:PoolSize(), 1 + math.floor(math.random() * platform:PoolSize() + 0.5)))
        local ent = ClientsideModel(platform.Pool[i].model, RENDERGROUP_OPAQUE)
        ent:SetPos(pos)
        ent:SetSkin(math.floor(ent:SkinCount() * platform.Pool[i].skin))
        ent:SetModelScale(platform.Pool[i].scale, 0)
        -- Generate target pos
        local platformDir = platformEnd - platformStart
        local platformN = (platformDir:Angle() + Angle(0, 90, 0)):Forward()
        local platformD = platformDir:GetNormalized()
        local platformWidth = ((platformStart - stationCenter) - (platformStart - stationCenter):Dot(platformD) * platformD):Length()
        local target = pos + platformN * platformWidth
        pos = pos - platformN * 4.0 * math.random()
        pos = pos + platformD * 16.0 * math.random()
        target = target + platformD * 128.0 * math.random()
        -- Add to list of cleanups
        table.insert(platform.CleanupModels, {
            ent = ent,
            target = target,
        })

        -- Add passenger
        platform.PassengersLeft = platform.PassengersLeft + 1
    end

    -- Animate models for cleanup
    for k, v in pairs(platform.CleanupModels) do
        if not validEntity(v.ent) then
            platform.CleanupModels[k] = nil
            continue
        end

        -- Get pos and target in XY plane
        local pos = v.ent:GetPos()
        local target = v.target
        pos.z = 0
        target.z = 0
        local distance = pos:DistToSqr(target)
        local count = platform:GetNW2Int("TrainDoorCount", 0)
        -- Delete if reached the target point
        if distance < 2 * 256 or math.abs(LocalPlayer():GetPos().z - v.ent:GetPos().z) > 256 or count == 0 then --[[threshold]]
            v.ent:Remove()
            platform.CleanupModels[k] = nil
            continue
        end

        -- Find direction in which pedestrians must walk
        local targetDir = (target - pos):GetNormalized()
        -- Make it go along the platform if too far
        local threshold = 16
        if distance > 36864 then --[[192]]
            local platformDir = (platformEnd - platformStart):GetNormalized()
            local projection = targetDir:Dot(platformDir)
            if math.abs(projection) > 0.1 then targetDir = (platformDir * projection):GetNormalized() end
        end

        -- Move pedestrian
        local speed = 150
        if distance > 1048576 then --[[1024]]
            speed = 256
        end

        v.ent:SetPos(v.ent:GetPos() + targetDir * math.min(threshold, speed * platform.DeltaTime))
        -- Rotate pedestrian
        v.ent:SetAngles(targetDir:Angle() + Angle(0, 180, 0))
    end
end
