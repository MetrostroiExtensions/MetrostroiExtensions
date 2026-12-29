local coupling = {}
-- Leave a small clearance above the two model tips. A larger run-up lets
-- the drawbars swing apart when RerailTrain releases them on a curve.
local COUPLER_GAP = 0.15
local MAX_COUPLE_DISTANCE = 20 -- gmod_train_couple:StartTouch
local MAX_HEIGHT_ERROR = 6 -- combined vertical travel of the two drawbars
local MIN_TRACK_DOT = math.cos(math.rad(15))
local MAX_CENTER_SHIFT = 32 -- Less than half the track gauge.

local function couplingPoint(part)
    return LocalToWorld(part.CouplingPointOffset, angle_zero, part.SpawnPos, part.SpawnAng)
end

local function followTrack(origin, pos, ang, rotated)
    -- On a bend the tangent halfway between the cars approximates the
    -- chord between their centres. Extrapolating the previous car misses
    -- the rails by the time the next car reaches RerailTrain.
    local step = pos - origin
    local direction = step:GetNormalized()
    local middle = Metrostroi.RerailGetTrackData(origin + step * 0.5, direction)
    if not middle or middle.forward:Dot(direction) < MIN_TRACK_DOT then return pos, ang end

    local tangent = middle.forward:GetNormalized()
    local center = origin + tangent * step:Length()
    local track = Metrostroi.RerailGetTrackData(center, tangent)
    if not track or track.forward:Dot(tangent) < MIN_TRACK_DOT then return pos, ang end

    -- Don't snap across a switch to an adjacent track. RerailTrain will
    -- determine the actual height from this wagon's bogeys.
    local shift = track.centerpos - center
    shift.z = 0
    if shift:LengthSqr() < MAX_CENTER_SHIFT ^ 2 then
        center.x, center.y = track.centerpos.x, track.centerpos.y
    end
    return center, (rotated and track.forward or -track.forward):Angle()
end

local function positionPart(wagon, part)
    if not IsValid(part) then return end
    part:SetPos(wagon:LocalToWorld(part.SpawnPos))
    part:SetAngles(wagon:LocalToWorldAngles(part.SpawnAng))
end

local function positionWagon(wagon, pos, ang)
    wagon:SetPos(pos)
    wagon:SetAngles(ang)
    positionPart(wagon, wagon.FrontBogey)
    positionPart(wagon, wagon.RearBogey)
    positionPart(wagon, wagon.FrontCouple)
    positionPart(wagon, wagon.RearCouple)
end

-- At a switch the trace can hit the other branch or even the track bed.
-- Only consult the track graph for a failed or implausible rerail. Sample
-- the path under this car's bogeys, staying on the previous car's path.
local function pathPose(wagon, origin, direction, distance, rotated)
    if not Metrostroi.GetPositionOnTrack or not Metrostroi.GetTrackPosition then return end
    -- Positions exactly on a node can fall outside both open segments.
    local probe = 16
    local info = Metrostroi.GetPositionOnTrack(origin + direction * probe, direction:Angle())[1]
    if not info or info.distance > MAX_CENTER_SHIFT then return end

    local scale = info.forward and 0.01905 or -0.01905 -- metres per Source unit
    local function point(step)
        return Metrostroi.GetTrackPosition(info.path, info.x + (step - probe) * scale)
    end
    local sign = rotated and 1 or -1
    local base, center = point(0), point(distance)
    local front = point(distance + sign * wagon.FrontBogey.SpawnPos.x)
    local rear = point(distance + sign * wagon.RearBogey.SpawnPos.x)
    if not base or not center or not front or not rear then return end
    local step = center - base
    local chord = step:GetNormalized()
    local forward = (front - rear):GetNormalized()
    if chord:Dot(direction) < MIN_TRACK_DOT or sign * forward:Dot(chord) < MIN_TRACK_DOT then return end
    return origin + step, forward:Angle()
end

-- At a switch the bogey trace can still miss a rail. Probe just ahead
-- and behind on the same tangent. Alignment restores the actual gap.
local function rerailOnPath(wagon, pos, ang)
    local tangent = ang:Forward()
    for _, step in ipairs({0, 8, -8}) do
        positionWagon(wagon, pos + tangent * step, ang)
        if Metrostroi.RerailTrain(wagon) then return true end
    end
    return false
end

local function placeOnTrack(wagon, origin, direction, pos, ang, rotated, target, point)
    local center, angle = followTrack(origin, pos, ang, rotated)
    positionWagon(wagon, center, angle)
    local ok = Metrostroi.RerailTrain(wagon)
    local delta = wagon:LocalToWorld(point) - target
    if ok and delta:LengthSqr() <= 12 ^ 2 and math.abs(delta.z) <= MAX_HEIGHT_ERROR then return true end

    local fallback, facing = pathPose(wagon, origin, direction, origin:Distance(pos), rotated)
    if not fallback then return ok end
    if not ok then
        if not rerailOnPath(wagon, fallback, facing) then return false end
        delta = wagon:LocalToWorld(point) - target
    end

    local corrected = LocalToWorld(point, angle_zero, fallback, facing) - target
    local fixesHeight = math.abs(corrected.z) < MAX_HEIGHT_ERROR and math.abs(delta.z) > MAX_HEIGHT_ERROR
    if corrected:LengthSqr() < delta:LengthSqr() or (fixesHeight and corrected:LengthSqr() < MAX_CENTER_SHIFT ^ 2) then
        positionWagon(wagon, fallback, facing)
    end
    return true
end

local function endParts(wagon, front)
    if front then return wagon.FrontCouple, wagon.FrontBogey end
    return wagon.RearCouple, wagon.RearBogey
end

local function aim(coupler, direction)
    -- Same travel limits as CreateCouple's AdvBallsocket.
    local angle = coupler:WorldToLocalAngles(direction:Angle())
    local pitch = math.Clamp(math.NormalizeAngle(angle.p), -2, 2)
    local yaw = math.Clamp(math.NormalizeAngle(angle.y), -15, 15)
    coupler:SetAngles(coupler:LocalToWorldAngles(Angle(pitch, yaw, 0)))
end

local function alignCouplers(wagon, a, b, rotated)
    local first, second = a.CouplingPointOffset, b.CouplingPointOffset
    -- Only straight, centreline drawbars can be aligned by pivot distance.
    if first.x <= 0 or second.x <= 0 or first.y ~= 0 or first.z ~= 0 or second.y ~= 0 or second.z ~= 0 then return true end

    -- RerailTrain changes the chord on curves. Slide the new car along
    -- its tangent to restore the clearance before aiming both drawbars.
    local delta = b:GetPos() - a:GetPos()
    local tangent = rotated and wagon:GetForward() or -wagon:GetForward()
    local axial = delta:Dot(tangent)
    local reach = first.x + second.x + COUPLER_GAP
    local lengthSqr = reach ^ 2 - (delta - tangent * axial):LengthSqr()
    if axial <= 0 or lengthSqr <= 0 then return false end
    local shift = math.sqrt(lengthSqr) - axial
    if math.abs(shift) > MAX_COUPLE_DISTANCE then return false end
    if math.abs(shift) > 0.01 then
        positionWagon(wagon, wagon:GetPos() + tangent * shift, wagon:GetAngles())
    end

    local axis = (b:GetPos() - a:GetPos()):GetNormalized()
    aim(a, axis)
    aim(b, -axis)
    return a:LocalToWorld(first):DistToSqr(b:LocalToWorld(second)) < MAX_COUPLE_DISTANCE ^ 2
end

function coupling.Place(previous, wagon, previousRotated, rotated, onTrack)
    local a, bogeyA = endParts(previous, previousRotated)
    local b, bogeyB = endParts(wagon, not rotated)
    local bogeyOnly = not IsValid(a) and not IsValid(b)
    if bogeyOnly then a, b = bogeyA, bogeyB end
    if not IsValid(a) or not IsValid(b) or not a.CouplingPointOffset or not b.CouplingPointOffset then return end

    local gap = COUPLER_GAP
    if bogeyOnly then
        -- Preserve the larger clearance used by legacy bogey couplings.
        gap = math.abs(a.CouplingPointOffset.x) * 0.1 + math.abs(b.CouplingPointOffset.x) * 0.05
    end
    local direction = previousRotated and previous:GetForward() or -previous:GetForward()
    local ang = previous:LocalToWorldAngles(Angle(0, rotated ~= previousRotated and 180 or 0, 0))
    local target = previous:LocalToWorld(couplingPoint(a)) + direction * gap
    local point = couplingPoint(b)
    local pos = target - LocalToWorld(point, angle_zero, vector_origin, ang)

    if onTrack then
        if not placeOnTrack(wagon, previous:GetPos(), direction, pos, ang, rotated, target, point) then return end
        if not bogeyOnly and not alignCouplers(wagon, a, b, rotated) then return end
    else
        positionWagon(wagon, pos, ang)
        Metrostroi.RerailTrain(wagon)
    end
    return {a, b}
end

local function setDrive(bogey, pressure)
    if not IsValid(bogey) then return end
    bogey.MotorPower = 0
    bogey.BrakeCylinderPressure = pressure
end

function coupling.Start(trains, links)
    if #links == 0 then return end

    local stopped = false
    local function stop()
        if stopped then return end
        stopped = true
        for _, link in ipairs(links) do
            for _, part in ipairs(link) do
                if IsValid(part) then
                    part.TrainSpawnerCoupleFix = nil
                    part.OnCoupleSpawner = nil
                end
            end
        end
        for _, wagon in ipairs(trains) do
            if IsValid(wagon) then
                wagon:RemoveCallOnRemove("MEL.AutoCouple")
                wagon.FrontAutoCouple, wagon.RearAutoCouple = false, false
                setDrive(wagon.FrontBogey, 3)
                setDrive(wagon.RearBogey, 3)
            end
        end
        timer.Simple(1, function()
            for _, wagon in ipairs(trains) do
                if IsValid(wagon) then wagon.IgnoreEngine = false end
            end
        end)
    end

    -- Each side calls back separately. Count only reciprocal connections
    -- between the intended neighbours, including on bogey-only trains.
    local function checkLinks()
        for _, link in ipairs(links) do
            local a, b = link[1], link[2]
            if not IsValid(a) or not IsValid(b) then return stop() end
            if (a.CoupledEnt or a.CoupledBogey) ~= b or (b.CoupledEnt or b.CoupledBogey) ~= a then return end
        end
        stop()
    end

    for _, link in ipairs(links) do
        for _, part in ipairs(link) do
            part.TrainSpawnerCoupleFix = true
            part.OnCoupleSpawner = checkLinks
        end
    end
    for i, wagon in ipairs(trains) do
        wagon:CallOnRemove("MEL.AutoCouple", stop)
        wagon.IgnoreEngine = true
        for _, bogey in ipairs({wagon.FrontBogey, wagon.RearBogey}) do
            bogey.MotorForce = 40000
            bogey.PneumaticBrakeForce = 50000
            setDrive(bogey, i == 1 and 3 or 0)
        end
    end
    local last = trains[#trains]
    local drive = last.RearAutoCouple and last.RearBogey or last.FrontBogey
    drive.MotorPower = 1
    timer.Simple(3 + #trains, stop)
end

return coupling
