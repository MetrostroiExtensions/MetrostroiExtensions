-- Client measurements. Store complete frame intervals in microseconds, not a
-- stream of per-call events. Each detail row accumulates across the session.
local Memory = include("metrostroi/extensions/profiler/memory.lua")
local Recording = {readKB = Memory.readKB}
Recording.__index = Recording
local clock = SysTime
local floor = math.floor

local function round(n)
    return floor(n * 1000 + 0.5) / 1000
end

function Recording.new(mode)
    local frame = {}
    return setmetatable({
        rows = {}, frame = frame, intervals = {}, worst = {}, samples = {},
        memory = {frameKB = {}}, meter = mode == "alloc" and Memory.new(frame) or nil, started = clock()
    }, Recording)
end

function Recording:row(kind, class, method, name)
    local rows = self.rows
    local row = {
        id = #rows + 1, kind = kind, class = class, method = method, name = name,
        calls = 0, totalMs = 0, maxMs = 0
    }
    if self.meter then row.memory = Memory.stats() end
    rows[row.id] = row
    return row
end

-- Also used by the station profiler for intervals marked inside a function.
local function addTime(row, frame, field, ms, inactive)
    row.calls = row.calls + 1
    row.totalMs = row.totalMs + ms
    if ms > row.maxMs then
        row.maxMs = ms
        row.maxFrame = frame.index
    end
    if inactive then
        row.inactiveCalls = (row.inactiveCalls or 0) + 1
        row.inactiveMs = (row.inactiveMs or 0) + ms
    end
    frame[field] = (frame[field] or 0) + ms
    if row.kind == "method" and (row.method == "SpawnCSEnt" or row.method == "RemoveCSEnt" or row.method == "DrawPost") then
        frame[row.method] = (frame[row.method] or 0) + 1
    end
    if row.kind == "inject" and ms > (frame.slowestInjectMs or 0) then
        frame.slowestInjectMs = ms
        frame.slowestInjectId = row.id
    elseif row.kind == "auto" then
        frame.autoCalls = (frame.autoCalls or 0) + 1
        if ms > (frame.slowestAutoMs or 0) then
            frame.slowestAutoMs, frame.slowestAutoId = ms, row.id
        end
    end
end
Recording.addTime = addTime

-- Pass through every return value, including nil holes and MEL.Return. Avoid
-- allocating a results table or suppressing errors from the measured code.
local function finish(row, frame, field, start, inactive, ...)
    if not frame.stopped then addTime(row, frame, field, (clock() - start) * 1000, inactive) end
    return ...
end

function Recording:timed(fn, row, field)
    local frame = self.frame
    if self.meter then fn = self.meter:wrap(fn, row) end
    if row.method == "Think" and row.class:sub(1, 11) == "gmod_subway" then
        return function(wagon, ...)
            if frame.stopped then return fn(wagon, ...) end
            local inactive = wagon.RenderClientEnts == false or wagon.CreatingCSEnts
            local start = clock()
            return finish(row, frame, field, start, inactive, fn(wagon, ...))
        end
    end
    return function(...)
        if frame.stopped then return fn(...) end
        local start = clock()
        return finish(row, frame, field, start, false, fn(...))
    end
end

function Recording:counter(fn, row)
    local frame, method = self.frame, row.method
    if self.meter then fn = self.meter:wrap(fn, row) end
    return function(...)
        if frame.stopped then return fn(...) end
        row.calls = row.calls + 1
        frame[method] = (frame[method] or 0) + 1
        return fn(...)
    end
end

function Recording:sample(now, snapshot)
    snapshot.timeMs = round((now - self.started) * 1000)
    snapshot.frame = #self.intervals
    local kb = Memory.readKB()
    if kb then
        snapshot.luaKB = round(kb)
        local m = self.memory
        m.startKB = m.startKB or snapshot.luaKB
        m.endKB = snapshot.luaKB
        m.peakKB = math.max(m.peakKB or 0, snapshot.luaKB)
    end
    self.samples[#self.samples + 1] = snapshot
end

-- Keep short, contiguous windows instead of retaining dozens of columns
-- per frame. Never split a long stall between two windows.
local windowUs, maxWindows = 250000, 2400
local perFrameOnly = {
    index = true, slowestInjectMs = true, slowestInjectId = true, slowestModelMs = true,
    slowestModelId = true, maxGrowthKB = true, maxGrowthId = true,
    slowestAutoMs = true, slowestAutoId = true, slowestPositionMs = true, slowestPositionId = true
}
local function addWindow(windows, frame, index, us, timeMs)
    local window = windows[#windows]
    if not window or window.durationUs >= windowUs then
        window = {firstFrame = index, durationUs = 0, maxUs = -1}
        windows[#windows + 1] = window
    end
    window.lastFrame = index
    window.timeMs = timeMs
    window.durationUs = window.durationUs + us
    if us > window.maxUs then window.maxUs, window.maxFrame = us, index end
    -- Test the shared budget against the sum of all platforms in one frame,
    -- even when the frame itself does not make the ten longest intervals.
    if frame.populateMs then
        window.populateFrames = (window.populateFrames or 0) + 1
        if frame.populateMs > (window.maxPopulateMs or -1) then
            window.maxPopulateMs, window.maxPopulateFrame = frame.populateMs, index
        end
    end
    for key, value in pairs(frame) do
        if not perFrameOnly[key] then
            window[key] = (window[key] or 0) + value
        end
    end
    return #windows >= maxWindows and window.durationUs >= windowUs
end

function Recording:postRender(now)
    local frame, previous = self.frame, self.previous
    local windowLimit
    self.previous = now
    Memory.postRender(self, previous and #self.intervals + 1)
    if previous then
        local us = floor((now - previous) * 1000000 + 0.5)
        local intervals, worst = self.intervals, self.worst
        intervals[#intervals + 1] = us
        if self.windows then windowLimit = addWindow(self.windows, frame, #intervals, us, (now - self.started) * 1000) end
        if #worst < 10 or us > worst[#worst].us then
            local spike = {frame = #intervals, us = us, timeMs = round((now - self.started) * 1000)}
            for key, value in pairs(frame) do
                if key ~= "index" then spike[key] = round(value) end
            end
            local i = #worst + 1
            while i > 1 and worst[i - 1].us < us do
                worst[i] = worst[i - 1]
                i = i - 1
            end
            worst[i] = spike
            worst[11] = nil
        end
    end
    for key in pairs(frame) do frame[key] = nil end
    frame.index = #self.intervals + 1
    return windowLimit
end

local function frameStats(intervals)
    local n = #intervals
    if n == 0 then return {count = 0} end
    local sorted, total, slow, stalls = {}, 0, 0, 0
    for i, us in ipairs(intervals) do
        sorted[i] = us
        total = total + us
        if us > 1000000 / 60 then slow = slow + 1 end
        if us > 50000 then stalls = stalls + 1 end
    end
    table.sort(sorted)
    return {
        count = n, meanMs = round(total / n / 1000),
        fps = total > 0 and round(n * 1000000 / total) or 0,
        medianMs = (sorted[math.ceil(n / 2)] + sorted[floor(n / 2) + 1]) / 2000,
        p95Ms = sorted[math.ceil(0.95 * n)] / 1000,
        p99Ms = sorted[math.ceil(0.99 * n)] / 1000, maxMs = sorted[n] / 1000,
        over60FpsBudget = slow, over50Ms = stalls
    }
end

local function byTime(a, b)
    if a.totalMs == b.totalMs then return a.id < b.id end
    return a.totalMs > b.totalMs
end

local function summarize(rows, n)
    local active, recipes, byRecipe = {}, {}, {}
    for _, row in ipairs(rows) do
        if row.calls > 0 then
            active[#active + 1] = row
            if row.recipe then
                local recipe = byRecipe[row.recipe]
                if not recipe then
                    recipe = {id = #recipes + 1, recipe = row.recipe, calls = 0, totalMs = 0, maxMs = 0}
                    recipes[recipe.id] = recipe
                    byRecipe[row.recipe] = recipe
                end
                recipe.totalMs = recipe.totalMs + row.totalMs
                recipe.calls = recipe.calls + row.calls
                if row.memory then
                    recipe.memory = recipe.memory or Memory.stats()
                    Memory.merge(recipe.memory, row.memory)
                end
                if row.maxMs > recipe.maxMs then
                    recipe.maxMs, recipe.maxFrame = row.maxMs, row.maxFrame
                end
            end
        end
    end
    for _, group in ipairs({active, recipes}) do
        table.sort(group, byTime)
        for _, row in ipairs(group) do
            if row.memory then
                -- A render interval spans unrelated callbacks and is never
                -- charged against the nested-call meter.
                if row.memory.calls + row.memory.skippedCalls == 0 then
                    row.memory = nil
                else
                    Memory.finalize(row.memory, n)
                end
            end
            if row.kind == "counter" then
                row.totalMs, row.maxMs = nil, nil
            else
                row.avgUs = round(row.totalMs * 1000 / row.calls)
                -- A manual stop may fall in a partially rendered frame.
                if row.maxFrame and row.maxFrame > n then row.maxFrame = nil end
                if row.inactiveMs then row.inactiveMs = round(row.inactiveMs) end
                row.msPerFrame = n > 0 and round(row.totalMs / n) or nil
                row.totalMs, row.maxMs = round(row.totalMs), round(row.maxMs)
            end
        end
    end
    return active, recipes
end

function Recording:report(now, reason)
    Memory.summarize(self.memory, self.intervals)
    local allocations = self.meter and Memory.ranking(self.rows)
    local rows, recipes = summarize(self.rows, #self.intervals)
    if self.windows then
        for _, window in ipairs(self.windows) do
            for key, value in pairs(window) do window[key] = round(value) end
        end
    end
    return {
        schema = 1, context = self.context, reason = reason,
        elapsedMs = round((now - self.started) * 1000),
        frames = frameStats(self.intervals), frameUs = self.intervals, worstFrames = self.worst,
        luaMemory = self.memory, allocations = allocations, samples = self.samples,
        metrics = rows, recipes = recipes, windows = self.windows
    }
end

return Recording
