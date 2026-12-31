-- collectgarbage("count") observes the whole Lua heap in KiB. It neither
-- counts allocations nor tells us how long a collection took.
local Memory = {}
Memory.__index = Memory
local floor = math.floor

local function round(n)
    return floor(n * 1000 + 0.5) / 1000
end

function Memory.readKB()
    local ok, kb = pcall(collectgarbage, "count")
    if ok and type(kb) == "number" and kb >= 0 and kb < math.huge then return kb end
end

-- Preserve the alignment with frameUs even if a reading fails. Never assign
-- the change over a gap to a single frame.
function Memory.postRender(recording, index)
    local kb = Memory.readKB()
    local memory, frame, previous = recording.memory, recording.frame, recording.previousKB
    recording.previousKB = kb
    if kb then memory.peakKB = math.max(memory.peakKB or 0, kb) end
    if not index then
        memory.baselineKB = kb and round(kb) or false
        return
    end
    memory.frameKB[index] = kb and round(kb) or false
    if not kb or not previous then return end
    frame.luaDeltaKB = kb - previous
    if kb < previous then frame.luaDropKB = previous - kb end
    if frame.renderFrames and recording.preRenderKB then
        frame.beforeRenderDeltaKB = recording.preRenderKB - previous
        frame.renderDeltaKB = kb - recording.preRenderKB
    end
end

-- Compute the summary after capture, outside the render hook.
function Memory.summarize(memory, intervals)
    local previous, duration = memory.baselineKB, 0
    local growth, drop, largest, measured, drops, slow, slowDrops = 0, 0, 0, 0, 0, 0, 0
    for i, kb in ipairs(memory.frameKB) do
        if kb and previous then
            local delta = kb - previous
            duration = duration + intervals[i]
            measured = measured + 1
            if intervals[i] > 50000 then slow = slow + 1 end
            if delta < 0 then
                drop, drops = drop - delta, drops + 1
                if intervals[i] > 50000 then slowDrops = slowDrops + 1 end
                if -delta > largest then largest, memory.maxDropFrame = -delta, i end
            else
                growth = growth + delta
            end
        end
        previous = kb
    end
    if memory.peakKB then memory.peakKB = round(memory.peakKB) end
    memory.measuredFrames = measured
    if measured == 0 then return end
    memory.growthKB, memory.dropKB, memory.maxDropKB = round(growth), round(drop), round(largest)
    memory.dropFrames, memory.over50MsMeasured, memory.over50MsWithDrop = drops, slow, slowDrops
    if duration > 0 then memory.growthKBPerSecond = round(growth * 1000000 / duration) end
end

-- Only alloc mode creates a meter. Synchronous calls share a signed total
-- and a counter of bad readings. The meter never retains the recording.
function Memory.new(frame)
    return setmetatable({frame = frame, accounted = 0, epoch = 0, lastKB = false}, Memory)
end

function Memory.stats()
    return {calls = 0, skippedCalls = 0, growthKB = 0, maxGrowthKB = 0}
end

local function readForCall(self)
    local kb = Memory.readKB()
    -- This also catches a drop between siblings, even when later growth
    -- would have hidden it in the enclosing function's final reading.
    if not kb or self.lastKB and kb < self.lastKB then self.epoch = self.epoch + 1 end
    self.lastKB = kb
    return kb
end

function Memory:begin()
    local kb = readForCall(self)
    if kb then return kb - self.accounted, self.epoch end
end

-- Lazy probe registration happens inside measured game calls. Account for
-- its change like a child call, without assigning it to a game metric.
function Memory:exclude(balance)
    local kb = readForCall(self)
    if kb and balance then self.accounted = kb - balance end
end

function Memory:finish(row, balance, epoch)
    local kb = readForCall(self)
    local stats = row.memory
    -- Subtract the signed changes already charged to completed children.
    -- Locals unwind naturally after an error, even if the caller catches it.
    local own = kb and balance and kb - self.accounted - balance
    if own then self.accounted = kb - balance end
    if not own or own < 0 or self.epoch ~= epoch then
        -- A falling heap or missing reading also invalidates enclosing calls.
        stats.skippedCalls = stats.skippedCalls + 1
        return
    end
    stats.calls = stats.calls + 1
    if own == 0 then return end
    local frame = self.frame
    stats.growthKB = stats.growthKB + own
    if own > stats.maxGrowthKB then
        stats.maxGrowthKB, stats.maxGrowthFrame = own, frame.index
    end
    frame.measuredGrowthKB = (frame.measuredGrowthKB or 0) + own
    if own > (frame.maxGrowthKB or 0) then
        frame.maxGrowthKB, frame.maxGrowthId = own, row.id
    end
end

function Memory:wrap(fn, row)
    local function finish(balance, epoch, ...)
        if not self.frame.stopped then self:finish(row, balance, epoch) end
        return ...
    end
    return function(...)
        if self.frame.stopped then return fn(...) end
        local balance, epoch = self:begin()
        return finish(balance, epoch, fn(...))
    end
end

function Memory.merge(target, source)
    target.calls = target.calls + source.calls
    target.skippedCalls = target.skippedCalls + source.skippedCalls
    target.growthKB = target.growthKB + source.growthKB
    if source.maxGrowthKB > target.maxGrowthKB then
        target.maxGrowthKB, target.maxGrowthFrame = source.maxGrowthKB, source.maxGrowthFrame
    end
end

function Memory.finalize(stats, n)
    if stats.maxGrowthFrame and stats.maxGrowthFrame > n then stats.maxGrowthFrame = nil end
    stats.growthKB, stats.maxGrowthKB = round(stats.growthKB), round(stats.maxGrowthKB)
end

-- Keep metrics in their usual time order and reference the largest sources
-- by id. Do not duplicate source paths or recipe names in the JSON.
function Memory.ranking(rows)
    local ids, sum = {}, 0
    for _, row in ipairs(rows) do
        if row.memory and row.memory.growthKB > 0 then
            ids[#ids + 1] = row.id
            sum = sum + row.memory.growthKB
        end
    end
    table.sort(ids, function(a, b)
        local left, right = rows[a].memory.growthKB, rows[b].memory.growthKB
        if left == right then return a < b end
        return left > right
    end)
    return {growthKB = round(sum), metricIds = ids}
end

return Memory
