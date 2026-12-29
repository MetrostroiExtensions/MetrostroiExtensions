-- Run on a local GMod server with MEL mounted. Uses real Vector/Angle math,
-- no players, physics objects, changes to global hooks or running trains.
-- lua_run RunString(file.Read("addons/MetrostroiExtensions/tests/spawner_coupling.lua", "GAME"))
local scheduled = {}
local track = {
    RerailGetTrackData = function() return false end,
    RerailTrain = function() return true end
}
local loadCoupling = CompileFile("entities/gmod_train_spawner_ext/sv_coupling.lua")
setfenv(loadCoupling, setmetatable({
    Metrostroi = track,
    IsValid = function(ent) return ent and not ent.removed end,
    timer = {Simple = function(delay, callback) scheduled[delay] = callback end}
}, {__index = _G}))
local coupling = loadCoupling()

local entity = {}
function entity:GetPos() return self.pos end
function entity:GetAngles() return self.ang end
function entity:GetForward() return self.ang:Forward() end
function entity:SetPos(pos) self.pos = pos end
function entity:SetAngles(ang) self.ang = ang end
function entity:CallOnRemove(_, callback) self.onRemove = callback end
function entity:RemoveCallOnRemove() self.onRemove = nil end
function entity:LocalToWorld(pos)
    local result = LocalToWorld(pos, angle_zero, self.pos, self.ang)
    return result
end
function entity:LocalToWorldAngles(ang)
    local _, result = LocalToWorld(vector_origin, ang, self.pos, self.ang)
    return result
end
function entity:WorldToLocalAngles(ang)
    local _, result = WorldToLocal(vector_origin, ang, self.pos, self.ang)
    return result
end

local function car(yaw, reach, height)
    local mt = {__index = entity}
    local wagon = setmetatable({pos = vector_origin, ang = Angle(0, yaw, 0)}, mt)
    local function part(x, angle, length)
        local pos, ang = Vector(x, 0, height), Angle(0, angle, 0)
        return setmetatable({
            SpawnPos = pos, SpawnAng = ang, CouplingPointOffset = Vector(length, 0, 0),
            pos = wagon:LocalToWorld(pos), ang = wagon:LocalToWorldAngles(ang)
        }, mt)
    end
    wagon.FrontBogey, wagon.RearBogey = part(310, 180, -168), part(-310, 0, -168)
    if reach then
        wagon.FrontCouple, wagon.RearCouple = part(393, 0, reach), part(-406, 180, reach)
    end
    return wagon
end

local function gap(a, b)
    return a:LocalToWorld(a.CouplingPointOffset):Distance(b:LocalToWorld(b.CouplingPointOffset))
end

-- Unequal reaches and asymmetric pivots expose a swapped front/rear end.
for _, previousRotated in ipairs({false, true}) do
    for _, rotated in ipairs({false, true}) do
        local first, last = car(37, 84.46, -66), car(0, 65, -68)
        local link = assert(coupling.Place(first, last, previousRotated, rotated, true))
        assert(link[1] == (previousRotated and first.FrontCouple or first.RearCouple))
        assert(link[2] == (rotated and last.RearCouple or last.FrontCouple))
        assert(math.abs(gap(link[1], link[2]) - 0.15) < 0.01)
        assert(link[1]:GetForward():Dot(link[2]:GetForward()) < -0.999)
    end
end

local first, last = car(0, 84.46, -66), car(0, 84.46, -66)
local a, b = first.RearCouple, last.RearCouple
last.RearCouple = nil
assert(not coupling.Place(first, last, false, true, true), "missing end used the opposite coupler")
last.RearCouple = b
track.RerailTrain = function() return false end
assert(not coupling.Place(first, last, false, true, true), "accepted failed rerail")
assert(coupling.Place(first, last, false, true, false), "sandbox placement requires rails")

-- The trace misses the switch at the centre, then snaps to another branch.
local attempts = 0
track.GetPositionOnTrack = function()
    return {{path = 1, distance = 0, forward = true, x = 16 * 0.01905}}
end
track.GetTrackPosition = function(path, x)
    assert(path == 1)
    return Vector(-x / 0.01905, 0, 0)
end
track.RerailTrain = function(wagon)
    attempts = attempts + 1
    if attempts < 3 then return false end
    wagon:SetPos(wagon:GetPos() + Vector(0, 100, 0))
    return true
end
local link = assert(coupling.Place(first, last, false, true, true))
assert(attempts == 3 and math.abs(last:GetPos().y) < 0.01)
assert(math.abs(gap(a, b) - 0.15) < 0.01)

first.RearAutoCouple, last.RearAutoCouple = true, true
coupling.Start({first, last}, {link})
assert(a.TrainSpawnerCoupleFix and b.TrainSpawnerCoupleFix and not first.FrontCouple.TrainSpawnerCoupleFix)
assert(last.RearBogey.MotorPower == 1 and last.FrontBogey.MotorPower == 0)
a.CoupledEnt, b.CoupledEnt = b, first.FrontCouple
a:OnCoupleSpawner()
assert(last.RearBogey.MotorPower == 1, "wrong neighbour completed spawn")
b.CoupledEnt = a
b:OnCoupleSpawner()
assert(last.RearBogey.MotorPower == 0 and not last.RearAutoCouple)
assert(not a.OnCoupleSpawner and not b.TrainSpawnerCoupleFix and not last.onRemove)
scheduled[1]()
assert(not first.IgnoreEngine and not last.IgnoreEngine)
scheduled[5]() -- timeout after success must do nothing

local front, rear = car(0, nil, -60), car(0, nil, -60)
track.RerailTrain = function() return true end
local legacy = assert(coupling.Place(front, rear, false, false, true))
assert(legacy[1] == front.RearBogey and legacy[2] == rear.FrontBogey)
rear.FrontAutoCouple = true
coupling.Start({front, rear}, {legacy})
assert(rear.FrontBogey.MotorPower == 1)
scheduled[5]()
scheduled[1]()
assert(rear.FrontBogey.MotorPower == 0 and not rear.IgnoreEngine and not legacy[1].OnCoupleSpawner)
coupling.Start({front, rear}, {legacy})
front.removed = true
front.onRemove()
assert(rear.FrontBogey.MotorPower == 0 and not rear.onRemove)
scheduled[1]()
assert(not rear.IgnoreEngine)

-- Only registered head classes may use the MEL path from the stock tool.
-- Re-registering recipes must neither nest wrappers nor keep old classes.
local stock = {SpawnWagon = function(_, trace) return "stock", trace end}
local extended = {SpawnWagon = function(_, trace, native)
    assert(native)
    return "extended", trace
end}
local tools = {train_spawner = stock, train_spawner_ext = extended}
local api = {RecipeSpecific = {}}
local spawner = CompileFile("metrostroi/extensions/spawner.lua")
setfenv(spawner, setmetatable({
    MEL = api,
    weapons = {GetStored = function() return {Tool = tools} end}
}, {__index = _G}))
spawner()
api.UseSpawnerCoupling("head")
local wrapper = stock.SpawnWagon
api.UseSpawnerCoupling("interim")
assert(stock.SpawnWagon == wrapper)
local tool = setmetatable({Train = {ClassName = "other", Spawner = {}}}, {__index = stock})
assert(tool:SpawnWagon() == "stock")
tool.Train.Spawner.head = "head"
local trace = {}
local route, passed = tool:SpawnWagon(trace)
assert(route == "extended" and passed == trace)
api.RecipeSpecific = {}
assert(tool:SpawnWagon() == "stock")
api.UseSpawnerCoupling("other")
assert(tool:SpawnWagon() == "stock")
tool.Train.Spawner.head = nil
assert(tool:SpawnWagon() == "extended")

-- Exercise the Workshop recipe without touching the actual entity class.
local recipe, prototype, couple = {}, {}
local backport = CompileFile("recipies/default_fixes/beta_backport/coupler/sv_coupler_backport.lua")
local weld = true
setfenv(backport, setmetatable({
    RECIPE = recipe,
    MEL = {
        Return = "stop",
        DefineRecipe = function() end,
        InjectIntoServerFunction = function(_, name, callback, priority)
            assert(name == "Couple" and priority < 0)
            couple = callback
        end
    },
    CurTime = function() return 20 end,
    IsValid = function(object) return object ~= nil end,
    constraint = {Weld = function() if weld then return {} end end},
    sound = {Play = function() end}
}, {__index = _G}))
backport()
recipe:Inject(prototype)
local physics = {velocity = Vector(0, 5, -12)}
function physics:GetAngleVelocity() return self.velocity end
function physics:SetAngleVelocityInstantaneous(velocity) self.velocity = velocity end
function prototype:GetPhysicsObject() return physics end
function prototype:NextThink(at) self.at = at end
assert(prototype:Think() and prototype.at == 21 and physics.velocity.y == 5)
prototype.TrainSpawnerCoupleFix = true
assert(prototype:Think() and prototype.at == 20 and physics.velocity == Vector(0, -5, 12))

function entity:OnCouple(other) self.CoupledEnt = other end
for _, reach in ipairs({65, 84.46}) do
    local left = car(15, reach, -66).RearCouple
    local right = car(15, 149.46 - reach, -66).FrontCouple
    assert(couple(left, right) == "stop" and gap(left, right) < 0.01)
    assert(left.CoupledEnt == right and right.CoupledEnt == left)
end
local left, right = car(0, 65, -66).RearCouple, car(0, 65, -66).FrontCouple
assert(couple(left, right) == nil, "ordinary manual coupling must fall through")
left.TrainSpawnerCoupleFix, right.TrainSpawnerCoupleFix = true, true
weld = false
assert(couple(left, right) == "stop" and not left.CoupledEnt and not right.CoupledEnt)
print("MEL spawner coupling tests passed")
