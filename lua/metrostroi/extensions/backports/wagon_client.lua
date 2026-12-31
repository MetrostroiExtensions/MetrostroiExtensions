-- Client-only helpers shared by Git and Workshop.
local workshop = Metrostroi.Version <= 1537278077
local validEntity = not workshop and IsValidEnt or IsValid
local validSound = not workshop and IsValidSndCh or IsValid
local renderDistance = GetConVar("metrostroi_renderdistance")
local lazyPropSounds = CreateClientConVar("metrostroi_ext_lazy_prop_sounds", "1", true, false,
    "Update client prop sound positions only while the prop has audio channels.")
local scanToken = {}

-- Accept Workshop's (config) and Git/MEL's (key, config) signatures.
local function shouldDrawClientEnt(wagon, key, config, token, viewerPos)
    if istable(key) and config == nil then
        config = key
    else
        if wagon.Hidden[key] or wagon.Hidden.anim[key] then return false end
        config = config or wagon.ClientProps[key]
    end
    if not config then return false end
    if config.nohide then return true end

    local scale = config.hide
    if config.hideseat then
        local seat = LocalPlayer():GetVehicle()
        if validEntity(seat) and wagon ~= seat:GetParent() then return false end
        -- The original boolean branch falls through without a return value.
        if config.hideseat == true then return end
        scale = config.hideseat
    end

    -- Keep the original world-space comparison, including the exact boundary.
    local pos = token == scanToken and viewerPos or LocalPlayer():GetPos()
    local distance = pos:Distance(wagon:LocalToWorld(config.pos))
    local limit = renderDistance:GetFloat()
    return distance <= (scale and limit * scale or limit)
end

-- Pass the scan's snapshot only to our implementation. In particular, a
-- third-party override may count arguments or change during SpawnCSEnt.
local function visibleInScan(wagon, key, config, viewerPos)
    local method = wagon.ShouldDrawClientEnt
    if method == shouldDrawClientEnt or MEL.Profiler and MEL.Profiler._counterOriginals
        and MEL.Profiler._counterOriginals[method] == shouldDrawClientEnt then
        return method(wagon, key, config, scanToken, viewerPos)
    end
    return method(wagon, key, config)
end

-- Use separate local endpoints. LocalToWorld produces the world coordinates
-- consumed by the engine. Only the distance leaves this function.
local function soundTrace(buffer, wagon, x, y1, z1, y2, z2)
    local from, to, query, output = buffer.from, buffer.to, buffer.query, buffer.output
    from:SetUnpacked(x, y1, z1)
    to:SetUnpacked(x, y2, z2)
    local start = wagon:LocalToWorld(from)
    -- A TraceLine detour may add a filter or replace the output table.
    -- Keep those changes local to one ray.
    for key in pairs(query) do query[key] = nil end
    query.start, query.endpos = start, wagon:LocalToWorld(to)
    query.mask, query.output = MASK_NPCWORLDSTATIC, output
    output.Hit, output.HitPos = false, nil
    local result = util.TraceLine(query) or query.output or output
    if result.Hit then return start:Distance(result.HitPos) end
    return 1000
end

local spare
local function soundDistances(wagon, x, min, max)
    -- Take the buffer out of circulation while tracing. A hook re-entering
    -- Think gets its own, and an error cannot leave a busy flag behind.
    local buffer = spare or {
        from = Vector(), to = Vector(),
        query = {}, output = {}
    }
    spare = nil
    local left = soundTrace(buffer, wagon, x, min.y, 0, min.y - 128, 0)
    local lowerLeft = soundTrace(buffer, wagon, x, min.y, -64, min.y - 48, -64)
    local lowerRight = soundTrace(buffer, wagon, x, max.y, -64, max.y + 48, -64)
    local right = soundTrace(buffer, wagon, x, max.y, 0, max.y + 128, 0)
    local up = soundTrace(buffer, wagon, x, 0, max.z, 0, max.z + 256)
    spare = buffer
    return left, lowerLeft, lowerRight, right, up
end

local function native(fn)
    local info = type(fn) == "function" and debug and debug.getinfo and debug.getinfo(fn, "S")
    return info and info.what == "C"
end

-- DrawSprite consumes its color immediately. Lua overrides may keep it
-- after returning, so only reuse the color with the native renderer.
local drawSprite = render and native(render.DrawSprite) and render.DrawSprite
local scratchColor = drawSprite and Color(255, 255, 255)
local function spriteColor(col, brightness)
    local r, g, b = 255, 255, 255
    if col then r, g, b = col.r, col.g, col.b end
    if not drawSprite or drawSprite ~= render.DrawSprite then return Color(r * brightness, g * brightness, b * brightness) end
    scratchColor.r = math.min(r * brightness, 255)
    scratchColor.g = math.min(g * brightness, 255)
    scratchColor.b = math.min(b * brightness, 255)
    return scratchColor
end

-- Translating a local point needs no output Angle. A Lua override of
-- LocalToWorld or SetPos may keep the vector, so use the original transform
-- for it and lend the scratch vector only to native channels.
local world = native(LocalToWorld) and LocalToWorld
local channelSetter, sparePoint
local zero = Angle(0, 0, 0)

local function soundPoint(sound, offset, origin, angles, point, frame)
    if world and world == LocalToWorld then
        local setter = sound.SetPos
        if channelSetter == nil and type(sound) == "IGModAudioChannel" then
            channelSetter = native(setter) and setter or false
        end
        if setter and setter == channelSetter then
            -- Re-entering CalcAbsolutePosition must get a different vector.
            if not point then point, sparePoint = sparePoint or Vector(), nil end
            point:Set(offset)
            point:Rotate(angles)
            point:Add(origin)
            if frame then frame.soundRotations = (frame.soundRotations or 0) + 1 end
            return point, point
        end
    end
    local pos = LocalToWorld(offset, zero, origin, angles)
    if frame then frame.soundWorldTransforms = (frame.soundWorldTransforms or 0) + 1 end
    return pos, point
end

local function calcAbsolutePosition(wagon, pos, ang)
    local phase = MEL.Profiler and MEL.Profiler._basePhase
    local started, balance, epoch
    if phase then started, balance, epoch = phase() end
    if wagon.RenderClientEnts then
        local part, before, generation = started, balance, epoch
        local lights, channels, loops = 0, 0, 0
        if wagon.Lights and wagon.GlowingLights then
            for id, light in pairs(wagon.GlowingLights) do
                if IsValid(light) then
                    local config = workshop and wagon.LightsOverride and wagon.LightsOverride[id] or wagon.Lights[id]
                    if config then
                        light:SetPos(wagon:LocalToWorld(config[2]))
                        light:SetAngles(wagon:LocalToWorldAngles(config[3]))
                        lights = lights + 1
                    end
                end
            end
        end
        if phase then part, before, generation = phase("positionLightsMs", part, before, generation, lights) end

        local point, forward
        local frame = phase and MEL.Profiler._positionFrame
        for key, sound in pairs(wagon.Sounds) do
            if type(sound) == "IGModAudioChannel" then
                if not validSound(sound) then
                    wagon.Sounds[key] = nil
                elseif sound:GetState() ~= GMOD_CHANNEL_STOPPED then
                    local config = wagon.SoundPositions[key]
                    if config then
                        local target
                        target, point = soundPoint(sound, config[3], pos, ang, point, frame)
                        forward = forward or ang:Forward()
                        sound:SetPos(target, forward)
                    else
                        sound:SetPos(pos)
                    end
                    channels = channels + 1
                end
            end
        end
        if phase then part, before, generation = phase("positionSoundsMs", part, before, generation, channels) end

        for key, entries in pairs(wagon.Sounds.loop) do
            local config, target = wagon.SoundPositions[key], nil
            for _, entry in ipairs(entries) do
                local sound = entry.sound
                if validSound(sound) and sound:GetState() == GMOD_CHANNEL_PLAYING and config then
                    -- Channels in one loop share the same position. If a
                    -- custom channel follows a native one, give it a copy.
                    if not target or (rawequal(target, point) and sound.SetPos ~= channelSetter) then
                        target, point = soundPoint(sound, config[3], pos, ang, point, frame)
                    end
                    forward = forward or ang:Forward()
                    sound:SetPos(target, forward)
                    loops = loops + 1
                end
            end
        end
        if point then sparePoint = point end
        if phase then phase("positionLoopsMs", part, before, generation, loops) end
    end
    if phase then phase("wagonPositionMs", started, balance, epoch) end
    return pos, ang
end

local syncPropSounds
local function updatePropSounds(ent, pos, ang)
    local frame = MEL.Profiler and MEL.Profiler._positionFrame
    if frame then frame.propPositionCalls = (frame.propPositionCalls or 0) + 1 end
    local forward
    local sounds = ent.BASSSounds
    local count = #sounds
    if count == 0 then return end
    -- Git releases finished channels here. Workshop does that on its
    -- half-second Think. Walk backwards so adjacent removals cannot skip.
    for i = count, 1, -1 do
        local sound = sounds[i]
        if validSound(sound) and sound:GetState() ~= GMOD_CHANNEL_STOPPED then
            forward = forward or ang:Forward()
            sound:SetPos(pos, forward)
        elseif not workshop then
            ent:DestroySound(sound)
            table.remove(sounds, i)
        end
    end
    if not workshop and #sounds == 0 then syncPropSounds(ent) end
end

-- Assign on the entity itself so the engine enables/disables the callback.
-- Leave replacements installed by addons alone. Expose the original callback
-- during prop setup in case an addon wants to wrap it. The visibility scan
-- passes the setting once per wagon instead of querying it for each prop.
function syncPropSounds(ent, always)
    local current = ent.CalcAbsolutePosition
    if current ~= nil and current ~= updatePropSounds then return end
    local needed = always or next(ent.BASSSounds)
    if not needed and always == nil then needed = not lazyPropSounds:GetBool() end
    if needed and not current then
        ent.CalcAbsolutePosition = updatePropSounds
    elseif not needed and current then
        ent.CalcAbsolutePosition = nil
    end
end

return {
    workshop = workshop,
    lazyPropSounds = lazyPropSounds,
    shouldDrawClientEnt = shouldDrawClientEnt,
    visibleInScan = visibleInScan,
    soundDistances = soundDistances,
    spriteColor = spriteColor,
    calcAbsolutePosition = calcAbsolutePosition,
    syncPropSounds = syncPropSounds
}
