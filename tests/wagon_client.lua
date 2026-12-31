-- Client helper regression tests. Run from the MEL root with Lua 5.1+.
Metrostroi = {Version = 1537278077}
MEL = {Profiler = {_counterOriginals = {}}}
MASK_NPCWORLDSTATIC, GMOD_CHANNEL_STOPPED = 123, 0
local lazy, limit = true, 100
function GetConVar(name)
    assert(name == "metrostroi_renderdistance")
    return {GetFloat = function() return limit end}
end
function CreateClientConVar(name, default)
    assert(name == "metrostroi_ext_lazy_prop_sounds" and default == "1")
    return {GetBool = function() return lazy end}
end
function istable(value) return type(value) == "table" end
function IsValid(value) return value and not value.removed end
local vector = {}
function Angle(x, y, z) return {x = x, y = y, z = z} end
function Vector(x, y, z) return setmetatable({x = x, y = y, z = z}, {__index = vector}) end
function vector:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
function vector:Distance(v)
    return math.sqrt((self.x - v.x) ^ 2 + (self.y - v.y) ^ 2 + (self.z - v.z) ^ 2)
end
local player, posReads, vehicle = {}, 0
function LocalPlayer() return player end
function player:GetPos()
    posReads = posReads + 1
    return Vector(10, 20, 30)
end
function player:GetVehicle() return vehicle end
local helper = dofile("lua/metrostroi/extensions/backports/wagon_client.lua")
local wagon = {Hidden = {anim = {}}, ClientProps = {}, ShouldDrawClientEnt = helper.shouldDrawClientEnt}
function wagon:LocalToWorld(v) return Vector(v.x + 10, v.y + 20, v.z + 30) end

local function visibility()
    local prop = {pos = Vector(100, 0, 0)}
    wagon.ClientProps.door = prop
    assert(wagon:ShouldDrawClientEnt("door") and wagon:ShouldDrawClientEnt(prop))
    assert(wagon:ShouldDrawClientEnt("door", prop, false, "ignored") and not wagon:ShouldDrawClientEnt("missing"))
    limit = 99
    assert(not wagon:ShouldDrawClientEnt("door"))
    limit, prop.hide = 100, 0.5
    assert(not wagon:ShouldDrawClientEnt("door", prop))
    prop.nohide = true
    wagon.Hidden.door = true
    assert(not wagon:ShouldDrawClientEnt("door") and wagon:ShouldDrawClientEnt(prop))
    wagon.Hidden.door, wagon.Hidden.anim.door = nil, true
    assert(not wagon:ShouldDrawClientEnt("door", prop))
    wagon.Hidden.anim.door, prop.nohide, prop.hideseat = nil, nil, true
    assert(select("#", wagon:ShouldDrawClientEnt(prop)) == 0)
    vehicle = {GetParent = function(self) return self.parent end, parent = wagon}
    assert(select("#", wagon:ShouldDrawClientEnt("door")) == 0)
    prop.hideseat = 1
    assert(wagon:ShouldDrawClientEnt("door"))
    vehicle.parent = {}
    assert(wagon:ShouldDrawClientEnt("door") == false)
    vehicle, prop.hideseat, prop.hide = nil, nil, nil

    local viewer = player:GetPos()
    local reads = posReads
    local function measured(...) return helper.shouldDrawClientEnt(...) end
    for _ = 1, 200 do assert(helper.visibleInScan(wagon, "door", prop, viewer)) end
    wagon.ShouldDrawClientEnt = measured
    MEL.Profiler._counterOriginals[measured] = helper.shouldDrawClientEnt
    assert(helper.visibleInScan(wagon, "door", prop, viewer) and posReads == reads)
    wagon.ShouldDrawClientEnt = function(...)
        local target, key, config = ...
        assert(select("#", ...) == 3 and target == wagon and key == "door" and config == prop)
        return "external"
    end
    assert(helper.visibleInScan(wagon, "door", prop, viewer) == "external")
end

local function traces()
    local min, max = Vector(-400, -70, -5), Vector(400, 70, 90)
    local expected = {{-70, 0, -198, 0}, {-70, -64, -118, -64}, {70, -64, 118, -64}, {70, 0, 198, 0}, {0, 90, 0, 346}}
    local calls, query, output = 0
    util = {TraceLine = function(q)
        calls = calls + 1
        local i = (calls - 1) % 5 + 1
        query, output = query or q, output or q.output
        assert(q.mask == MASK_NPCWORLDSTATIC and q == query and q.output == output)
        local a, b = q.start, q.endpos
        local e = expected[i]
        assert(a.x == 410 and b.x == 410 and a.y == e[1] + 20 and a.z == e[2] + 30)
        assert(b.y == e[3] + 20 and b.z == e[4] + 30)
        assert(not q.output.Hit)
        if i == 2 then return end -- a miss must not reuse the previous hit
        if i == 3 then return {Hit = true, HitPos = b} end -- wrapper returning its own result
        q.output.Hit, q.output.HitPos = true, b
        if i == 5 then return q.output end
    end}
    for _ = 1, 3 do
        local a, b, c, d, e = helper.soundDistances(wagon, max.x, min, max)
        assert(a == 128 and b == 1000 and c == 48 and d == 128 and e == 256)
    end
    assert(calls == 15)
    util.TraceLine = function(q)
        assert(q.mask == MASK_NPCWORLDSTATIC and q.filter == nil and q.ignoreworld == nil)
        assert(q.output == output and not q.output.Hit and not q.output.HitPos)
        q.mask, q.filter, q.ignoreworld = 99, wagon, true
        q.output = {Hit = true, HitPos = q.endpos}
    end
    assert(helper.soundDistances(wagon, 0, min, max) == 128)
    local inside, outer, inner
    util.TraceLine = function(q)
        if inside then
            inner = q
            assert(outer ~= q and outer.output ~= q.output and q.start.x == 10)
        elseif not outer then
            outer, inside = q, true
            assert(helper.soundDistances(wagon, 0, min, max) == 128)
            inside = false
            assert(q.start.x == -390 and q.start.y == -50)
        end
        q.output.Hit, q.output.HitPos = true, q.endpos
    end
    assert(helper.soundDistances(wagon, min.x, min, max) == 128 and inner)
    util.TraceLine = function() error("trace error") end
    assert(not pcall(helper.soundDistances, wagon, 0, min, max))
    util.TraceLine = function(q) assert(q ~= outer) return {Hit = false} end
    assert(helper.soundDistances(wagon, 0, min, max) == 1000)
end

local function propSounds()
    local ent = {BASSSounds = {}}
    helper.syncPropSounds(ent)
    assert(not ent.CalcAbsolutePosition)
    local point, direction, forwards, played = {}, {}, 0, 0
    local angle = {Forward = function() forwards = forwards + 1 return direction end}
    local sound = {GetState = function() return 1 end, SetPos = function(_, pos, forward)
        assert(pos == point and forward == direction)
        played = played + 1
    end}
    ent.BASSSounds = {sound, {removed = true}, {GetState = function() return 0 end}, sound}
    helper.syncPropSounds(ent)
    local update = ent.CalcAbsolutePosition
    MEL.Profiler._positionFrame = {}
    ent:CalcAbsolutePosition(point, angle)
    assert(forwards == 1 and played == 2 and MEL.Profiler._positionFrame.propPositionCalls == 1)
    ent.BASSSounds = {}
    helper.syncPropSounds(ent)
    assert(not ent.CalcAbsolutePosition)
    lazy = false
    helper.syncPropSounds(ent)
    assert(ent.CalcAbsolutePosition == update)
    ent:CalcAbsolutePosition(point, angle)
    assert(forwards == 1 and MEL.Profiler._positionFrame.propPositionCalls == 2)
    lazy = true
    helper.syncPropSounds(ent, true)
    assert(ent.CalcAbsolutePosition == update)
    local function custom() end
    ent.CalcAbsolutePosition = custom
    helper.syncPropSounds(ent)
    table.insert(ent.BASSSounds, sound)
    helper.syncPropSounds(ent)
    assert(ent.CalcAbsolutePosition == custom)
end

-- Simulate native vector consumption separately from a Lua detour that can
-- keep the vector after SetPos returns.
local function positions()
    local rawType, info = type, debug.getinfo
    function type(obj)
        if rawType(obj) == "table" and obj.channel then return "IGModAudioChannel" end
        return rawType(obj)
    end
    local rotations, transforms = 0, 0
    function vector:Set(v) self.x, self.y, self.z = v.x, v.y, v.z end
    function vector:Rotate(a)
        assert(a.y == 90)
        rotations = rotations + 1
        self.x, self.y = -self.y, self.x
    end
    function vector:Add(v) self.x, self.y, self.z = self.x + v.x, self.y + v.y, self.z + v.z end
    local function transform(v, zero, origin, a)
        assert(zero.x == 0 and zero.y == 0 and zero.z == 0 and a.y == 90)
        transforms = transforms + 1
        return Vector(origin.x - v.y, origin.y + v.x, origin.z + v.z), a
    end
    local function setPos(channel, pos, direction)
        if channel.onSet then channel.onSet() end
        channel.x, channel.y, channel.z, channel.direction = pos.x, pos.y, pos.z, direction
    end
    LocalToWorld = transform
    debug.getinfo = function(fn, what)
        if fn == transform or fn == setPos then return {what = "C"} end
        return info(fn, what)
    end
    local calc = dofile("lua/metrostroi/extensions/backports/wagon_client.lua").calcAbsolutePosition
    GMOD_CHANNEL_PLAYING = 1
    local function makeChannel(state)
        return {channel = true, GetState = function() return state or 1 end, SetPos = setPos}
    end
    local origin, angles, forward = Vector(1, 2, 3), Angle(0, 90, 0), Vector(0, 1, 0)
    local directions = 0
    function angles:Forward() directions = directions + 1 return forward end
    local single, plain, stopped, invalid = makeChannel(), makeChannel(), makeChannel(0), makeChannel()
    invalid.removed = true
    local a, b, retained = makeChannel(), makeChannel(), makeChannel()
    function retained:SetPos(pos) self.saved = pos end
    local w = {
        RenderClientEnts = true,
        SoundPositions = {single = {0, 0, Vector(4, 5, 6)}, run = {0, 0, Vector(2, 3, 4)}},
        Sounds = {single = single, plain = plain, stopped = stopped, invalid = invalid,
            loop = {run = {{sound = a}, {sound = b}, {sound = retained}, {sound = invalid}, {sound = stopped}}}}
    }
    local create, temporary, frame = Vector, 0, {}
    function Vector(x, y, z)
        if not x then temporary = temporary + 1 end
        return create(x, y, z)
    end
    MEL.Profiler._basePhase = function() return 0 end
    MEL.Profiler._positionFrame = frame
    local p, r = calc(w, origin, angles)
    assert(p == origin and r == angles and directions == 1 and not w.Sounds.invalid)
    assert(single.x == -4 and single.y == 6 and single.z == 9 and single.direction == forward)
    assert(plain.x == 1 and not plain.direction and not stopped.x)
    assert(a.x == -2 and b.y == 4 and a.z == 7 and retained.saved:Distance(Vector(-2, 4, 7)) == 0)
    assert(rotations == 2 and transforms == 1 and w.SoundPositions.single[3].x == 4)
    local saved = retained.saved
    origin.x = 51
    LocalToWorld = function(...) return transform(...) end
    calc(w, origin, angles)
    assert(rotations == 2 and transforms == 3 and single.x == 46 and a.x == 48 and saved.x == -2)
    assert(temporary == 1 and frame.soundRotations == 2 and frame.soundWorldTransforms == 3)
    w.RenderClientEnts = false
    calc(w, origin, angles)
    assert(directions == 2 and transforms == 3)
    -- The outer channel must still see its own coordinates when a second
    -- wagon is updated synchronously during SetPos.
    LocalToWorld, w.RenderClientEnts = transform, true
    calc(w, origin, angles)
    assert(temporary == 1 and saved.x == -2)
    local other = {RenderClientEnts = true, SoundPositions = w.SoundPositions, Sounds = {single = makeChannel(), loop = {}}}
    single.onSet = function() calc(other, Vector(100, 0, 0), angles) end
    calc(w, origin, angles)
    assert(temporary == 2 and single.x == 46 and other.Sounds.single.x == 95)
    assert(frame.soundRotations == 7 and frame.soundWorldTransforms == 5)
    MEL.Profiler._basePhase, MEL.Profiler._positionFrame = nil, nil
    type, debug.getinfo, Vector = rawType, info, create
end

-- Match Color's upper clamp and alpha, including a missing glow color.
-- A draw hook can retain the result for use after the next sprite.
local function spriteColors()
    local previous, info = render, debug.getinfo
    local function drawSprite() end
    render = {DrawSprite = drawSprite}
    debug.getinfo = function(fn, what)
        if fn == drawSprite then return {what = "C"} end
        return info(fn, what)
    end
    local made = 0
    function Color(r, g, b)
        made = made + 1
        return {r = math.min(r, 255), g = math.min(g, 255), b = math.min(b, 255), a = 255}
    end
    local color = dofile("lua/metrostroi/extensions/backports/wagon_client.lua").spriteColor
    local light = {r = 30, g = 150, b = 215, a = 31}
    local out = color(light, 2)
    assert(out.r == 60 and out.g == 255 and out.b == 255 and out.a == 255)
    assert(color(nil, 0.5) == out and out.r == 127.5 and out.b == 127.5 and made == 1)
    render.DrawSprite = function() end
    local kept = color(light, 0.5)
    assert(kept ~= out and kept.g == 75 and kept.a == 255)
    assert(color(nil, 3) ~= kept and made == 3)
    render.DrawSprite = drawSprite
    assert(color(light, 0.25) == out and kept.g == 75 and light.a == 31 and light.g == 150)
    render, debug.getinfo = previous, info
end

spriteColors()
positions()
visibility()
traces()
propSounds()
print("Wagon client tests passed")
