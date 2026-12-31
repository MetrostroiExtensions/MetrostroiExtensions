-- Run from the MEL repository root with Lua 5.1+.
local path = "lua/metrostroi/extensions/backports/platform_population.lua"
local frame, clock, limit = 0, 0, 3.5
local startPos, endPos, center = {}, {}, {}
function CreateClientConVar(name, default, archive, userinfo)
    assert(name == "metrostroi_ext_platform_budget_ms" and default == "3.5" and archive and not userinfo)
    return {GetFloat = function() return limit end}
end
function FrameNumber() return frame end
function SysTime() return clock end
function IsValid(p) return not p.removed end

local function platform(cost, size)
    local p = {calls = 0, cost = cost, size = size or 1024}
    function p:IsDormant() return self.asleep end
    function p:PoolSize() return self.size end
    function p:PopulatePlatform(a, b, c)
        assert(a == startPos and b == endPos and c == center)
        assert(IsValid(self) and not self:IsDormant())
        self.calls = self.calls + 1
        self.Pool = self.Pool or {}
        local offset = #self.Pool
        assert(offset < self.size and offset % 32 == 0)
        for i = 1, math.min(32, self.size - offset) do self.Pool[offset + i] = offset end
        clock = clock + self.cost / 1000
    end
    return p
end

local population
local function tick(...)
    frame = frame + 1
    for i = 1, select("#", ...) do
        local p = select(i, ...)
        if p.asleep then
            if population.cancel(p) or p.Pool then p.Pool = nil end
        elseif not p.Pool or #p.Pool ~= p:PoolSize() then
            population.populate(p, startPos, endPos, center)
        end
    end
end

-- Two platforms with 32 original batches per platform, as on gm_metro_minsk_1984.
-- Even at fixed Think order a slow batch must not starve the second one.
population = dofile(path)
local a, b = platform(9.47), platform(1.8)
tick(a, b)
assert(a.calls == 0 and b.calls == 0)
for i = 1, 64 do
    tick(a, a, b, b)
    assert(a.calls == math.ceil(i / 2) and b.calls == math.floor(i / 2))
end
assert(#a.Pool == 1024 and #b.Pool == 1024)
for i = 1, 1024 do assert(a.Pool[i] == math.floor((i - 1) / 32) * 32 and a.Pool[i] == b.Pool[i]) end

-- Fast batches can share a frame. Unrelated game work is outside the budget.
population = dofile(path)
a, b = platform(0.35, 33), platform(0.4, 33)
tick(a, b)
tick(a)
clock = clock + 1
population.populate(b, startPos, endPos, center)
assert(a.calls == 1 and b.calls == 1)
tick(a, b)
assert(#a.Pool == 33 and #b.Pool == 33)

-- A turn reserved for an entity with no pool must still trigger cleanup
-- once if it goes dormant before the very first batch.
population = dofile(path)
a, b = platform(5), platform(5)
tick(a, b)
b.asleep = true
tick(a)
assert(not b.Pool and population.cancel(b) and not population.cancel(b))

-- Adapt to lower costs on the same pair of platforms. The stricter setting
-- can also be enabled without discarding either partially generated pool.
population = dofile(path)
a, b = platform(5), platform(5)
tick(a, b)
tick(a, b)
tick(a, b)
a.cost, b.cost = 1.6, 1.6
tick(a, b)
tick(a, b)
assert(a.calls == 2 and b.calls == 2)
tick(a, b)
assert(a.calls == 3 and b.calls == 3)
limit = 2
tick(a, b)
assert(a.calls == 4 and b.calls == 3)
tick(a, b)
assert(a.calls == 4 and b.calls == 4)

-- A cheap platform cannot hide the known cost of a more expensive neighbour.
population = dofile(path)
a, b = platform(0.25), platform(6)
tick(a, b)
tick(a, b)
assert(a.calls == 1 and b.calls == 1)
tick(a, b)
assert(a.calls == 2 and b.calls == 1)
tick(a, b)
assert(a.calls == 2 and b.calls == 2)

-- Do not retain a turn for a removed or dormant entity, or resume an old
-- request when the engine resets a platform's pool on leaving the PVS.
population = dofile(path)
a, b = platform(5), platform(5)
local c = platform(5)
tick(a, b, c)
tick(a, b, c)
assert(a.calls == 1)
b.asleep, c.removed = true, true
tick(a, b)
assert(a.calls == 2)
a.Pool, b.asleep = nil, false
tick(a, b)
assert(not a.Pool and not b.Pool)
tick(a, b)
assert(#a.Pool == 32)
tick(a, b)
assert(#b.Pool == 32)

-- Irregular Think cadence and changing order must not deadlock the queue.
population = dofile(path)
a, b = platform(4, 96), platform(4, 96)
for i = 1, 8 do tick(i % 2 == 1 and a or b) end
assert(a.calls == 3 and b.calls == 3)

-- Zero restores direct calls, including a change during a partially filled pool.
population = dofile(path)
a, b = platform(10), platform(10)
tick(a, b)
tick(a, b)
limit = 0
tick(a, b)
assert(a.calls == 2 and b.calls == 1)
local direct = platform(10)
tick(direct)
assert(direct.calls == 1)
print("Platform population tests passed")
