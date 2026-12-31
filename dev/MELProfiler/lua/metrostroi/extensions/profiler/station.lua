-- Extra probes for a moving train. All substitutions, including the three
-- engine entry points, use the same reversible registry as the wagon probes.
local Passes = include("metrostroi/extensions/profiler/render.lua")
local Station = {}
Station.__index = Station
local clock = SysTime

local function count(frame, key, amount)
    frame[key] = (frame[key] or 0) + (amount or 1)
end

local function groupFor(class)
    if type(class) ~= "string" or class:sub(1, 11) ~= "gmod_track_" then return end
    if class == "gmod_track_platform" then return "platform" end
    if class:find("signal", 1, true) then return "signal" end
    return "track"
end

function Station.new(instrument)
    local recording = instrument.recording
    recording.windows = {}
    return setmetatable({
        instrument = instrument, recording = recording, frame = recording.frame,
        baseOriginals = setmetatable({}, {__mode = "k"}),
        render = instrument:metric("render", "client", "PreRenderToPostRender")
    }, Station)
end

-- Count successful allocations separately from calls, including a failed
-- constructor. Keep a bounded set of model names, never arbitrary arguments.
function Station:installConstructor(target, method)
    local fn = target[method]
    if type(fn) ~= "function" then return end
    local frame, addTime = self.frame, self.recording.addTime
    local rows, n, meter = {}, 0, self.recording.meter
    local function finish(row, start, balance, epoch, ...)
        if not frame.stopped then
            local ms = (clock() - start) * 1000
            if meter then meter:finish(row, balance, epoch) end
            addTime(row, frame, "modelMs", ms)
            count(frame, "modelCalls")
            local model = ...
            if isentity(model) and IsValid(model) then
                row.created = row.created + 1
                count(frame, "modelsCreated")
            end
            if ms > (frame.slowestModelMs or 0) then
                frame.slowestModelId, frame.slowestModelMs = row.id, ms
            end
        end
        return ...
    end
    self.instrument:replace(target, method, function(...)
        if frame.stopped then return fn(...) end
        local path = ...
        local row = rows[path]
        if not row then
            local setup = meter and meter:begin()
            if n >= 128 or type(path) ~= "string" or #path > 256 or not path:match("^models/[%w_./ %-]+%.mdl$") then
                path = "[other]"
            end
            row = rows[path]
            if not row then
                row = self.instrument:metric("model", "client", method, path)
                row.created = 0
                rows[path] = row
                n = n + 1
            end
            if meter then meter:exclude(setup) end
        end
        local balance, epoch
        if meter then balance, epoch = meter:begin() end
        local start = clock()
        return finish(row, start, balance, epoch, fn(...))
    end)
end

-- Use differences of monotonically increasing frame counters. No global
-- "current entity" state can leak into the next call if game code raises.
function Station:wrapThink(fn, group, class)
    local row = self.instrument:metric(group, class, "Think")
    if self.recording.meter then fn = self.recording.meter:wrap(fn, row) end
    local frame, addTime = self.frame, self.recording.addTime
    local field, models, modelTime = group .. "ThinkMs", group .. "ModelsCreated", group .. "ModelMs"
    local function finish(start, before, beforeMs, ...)
        if not frame.stopped then
            addTime(row, frame, field, (clock() - start) * 1000)
            local created = (frame.modelsCreated or 0) - before
            if created > 0 then count(frame, models, created) end
            local ms = (frame.modelMs or 0) - beforeMs
            if ms > 0 then count(frame, modelTime, ms) end
        end
        return ...
    end
    return function(...)
        if frame.stopped then return fn(...) end
        local before, beforeMs = frame.modelsCreated or 0, frame.modelMs or 0
        local start = clock()
        return finish(start, before, beforeMs, fn(...))
    end
end

function Station:wrapPopulate(fn, class)
    local row = self.instrument:metric("platform", class, "PopulatePlatform")
    if self.recording.meter then fn = self.recording.meter:wrap(fn, row) end
    local frame, addTime = self.frame, self.recording.addTime
    local function finish(ent, start, size, traces, ...)
        if not frame.stopped then
            addTime(row, frame, "populateMs", (clock() - start) * 1000)
            count(frame, "populateCalls")
            count(frame, "poolAdded", math.max(0, (ent.Pool and #ent.Pool or 0) - size))
            if frame.TraceLine then count(frame, "platformTraces", frame.TraceLine - traces) end
        end
        return ...
    end
    return function(ent, ...)
        if frame.stopped then return fn(ent, ...) end
        local size, traces = ent.Pool and #ent.Pool or 0, frame.TraceLine or 0
        local start = clock()
        return finish(ent, start, size, traces, fn(ent, ...))
    end
end

function Station:timeMethod(target, source, group, class, method, field)
    local changed = self.instrument.changed[target]
    if changed and changed[method] then return end
    local fn = source[method]
    if type(fn) ~= "function" then return end
    local row = self.instrument:metric(group, class, method)
    self.instrument:replace(target, method, self.recording:timed(fn, row, field))
end

function Station:attachTrain(wagon, target, class)
    local base = wagon.BaseClass
    -- Several wagons can share a BaseClass. Keep the actual virtual method
    -- intact and follow the explicit self.BaseClass.Think(self) call.
    if type(base) == "table" and base ~= target and not self.instrument.changed[base] and type(base.Think) == "function" and not self.baseOriginals[base.Think] then
        local wrapped = self:wrapThink(base.Think, "base", "gmod_subway_base")
        self.baseOriginals[wrapped] = base.Think
        self.instrument:replace(base, "Think", wrapped)
    end
    self:timeMethod(target, wagon, "render", class, "Draw", "wagonDrawMs")
    self:timeMethod(target, wagon, "render", class, "DrawTranslucent", "wagonTranslucentMs")
    self:timeMethod(target, wagon, "render", class, "DrawOnPanel", "panelMs")
    self:timeMethod(target, wagon, "render", class, "DrawRTOnPanel", "panelRTMs")
end

-- A wagon spawned during a capture may receive a copy of the temporarily
-- wrapped BaseClass (just like AutoAnims). Never change an inherited slot.
function Station:restoreBase(base)
    if type(base) ~= "table" then return end
    local original = self.baseOriginals[rawget(base, "Think")]
    if original then rawset(base, "Think", original) end
end

function Station:observe(ent)
    if not IsValid(ent) then return end
    local class = ent:GetClass()
    local group = groupFor(class)
    if not group then return end
    local target = ent:GetTable()
    if not target then return group, class end
    -- Some methods become available only after the network creation event.
    -- Record each slot once, preserving later changes from other addons.
    local changed = self.instrument.changed[target]
    if not (changed and changed.Think) and type(ent.Think) == "function" then
        self.instrument:replace(target, "Think", self:wrapThink(ent.Think, group, class))
    end
    if group == "platform" and not (changed and changed.PopulatePlatform) and type(ent.PopulatePlatform) == "function" then
        self.instrument:replace(target, "PopulatePlatform", self:wrapPopulate(ent.PopulatePlatform, class))
    end
    self:timeMethod(target, ent, group, class, "Draw", group .. "DrawMs")
    self:timeMethod(target, ent, group, class, "DrawTranslucent", group .. "TranslucentMs")
    return group, class
end

local positionCounts = {
    positionLightsMs = "positionLights", positionSoundsMs = "positionSounds", positionLoopsMs = "positionLoops"
}
local drawCounts = {spriteDrawMs = "spriteChecks", systemDrawMs = "systemDrawCalls"}

-- MEL's shared base Think marks individual phases. A custom base Think
-- still gets total BaseClass timing when the wagon delegates to it.
function Station:installPhases()
    local rows, frame, addTime = {}, self.frame, self.recording.addTime
    local meter = self.recording.meter
    self.instrument:replace(MEL.Profiler, "_basePhase", function(field, start, balance, epoch, items, drawn)
        if frame.stopped then return clock() end
        if field then
            local now = clock()
            local row = rows[field]
            if not row then
                local setup = meter and meter:begin()
                if field == "wagonPositionMs" then
                    row = self.instrument:metric("position", "gmod_subway_base", "CalcAbsolutePosition")
                elseif positionCounts[field] then
                    row = self.instrument:metric("positionPart", "gmod_subway_base", "CalcAbsolutePosition", field)
                elseif drawCounts[field] then
                    row = self.instrument:metric("drawPhase", "gmod_subway_base", "PostDrawTranslucentRenderables", field)
                else
                    row = self.instrument:metric("phase", "gmod_subway_base", "Think", field)
                end
                rows[field] = row
                if meter then meter:exclude(setup) end
            end
            if meter then meter:finish(row, balance, epoch) end
            local ms = (now - start) * 1000
            addTime(row, frame, field, ms)
            if field == "wagonPositionMs" then
                count(frame, "wagonPositionCalls")
                return
            elseif positionCounts[field] then
                count(frame, positionCounts[field], items or 0)
                if ms > (frame.slowestPositionMs or 0) then
                    frame.slowestPositionMs, frame.slowestPositionId = ms, row.id
                end
                if field == "positionLoopsMs" then return end
            elseif drawCounts[field] then
                count(frame, drawCounts[field], items or 0)
                if drawn then count(frame, "spritesDrawn", drawn) end
                return
            elseif field == "baseAnimsMs" and items then
                count(frame, "autoSlots", items)
            elseif field == "baseCustomMs" then
                return
            end
        end
        if meter then return clock(), meter:begin() end
        return clock()
    end)
end

-- Measure just the Update calls in the shared Think loop. An engine
-- update can synchronously recalculate transforms of wagons and their props.
-- Counter deltas avoid per-prop timers and unwind safely on a Lua error.
function Station:installLights()
    local rows, frame, addTime = {}, self.frame, self.recording.addTime
    local meter = self.recording.meter
    self.instrument:replace(MEL.Profiler, "_positionFrame", frame)
    self.instrument:replace(MEL.Profiler, "_updateLight", function(wagon, id, light)
        if frame.stopped then return light:Update() end
        local config = wagon.LightsOverride and wagon.LightsOverride[id] or wagon.Lights and wagon.Lights[id]
        local kind = config and config[1]
        if kind ~= "headlight" and kind ~= "dynamiclight" then kind = "other" end
        local row = rows[kind]
        if not row then
            local setup = meter and meter:begin()
            row = self.instrument:metric("light", "gmod_subway_base", "Update", kind)
            rows[kind] = row
            if meter then meter:exclude(setup) end
        end
        local props, wagons, ms = frame.propPositionCalls or 0, frame.wagonPositionCalls or 0, frame.wagonPositionMs or 0
        local balance, epoch
        if meter then balance, epoch = meter:begin() end
        local start = clock()
        light:Update()
        if frame.stopped then return end
        local elapsed = (clock() - start) * 1000
        if meter then meter:finish(row, balance, epoch) end
        addTime(row, frame, "lightUpdateMs", elapsed)
        count(frame, "lightUpdateCalls")
        count(frame, "lightPropPositions", (frame.propPositionCalls or 0) - props)
        count(frame, "lightWagonPositions", (frame.wagonPositionCalls or 0) - wagons)
        count(frame, "lightWagonPositionMs", (frame.wagonPositionMs or 0) - ms)
    end)
end

function Station:install(listen)
    self:installConstructor(_G, "ClientsideModel")
    self:installConstructor(ents, "CreateClientProp")
    if util.TraceLine then
        local row = self.instrument:metric("counter", "client", "TraceLine")
        self.instrument:replace(util, "TraceLine", self.recording:counter(util.TraceLine, row))
    end
    self:installPhases()
    self:installLights()
    self.instrument:replace(MEL.Profiler, "_observePlatform", function(platform)
        if self.frame.stopped then return end
        -- This callback runs inside Think. We can still measure its first
        -- PopulatePlatform call, but cannot recover the start of Think.
        local changed = self.instrument.changed[platform:GetTable()]
        if not changed or not changed.Think or platform.Think ~= changed.Think.wrapper then
            count(self.frame, "platformLateThink")
        end
        if not changed or not changed.Think or not changed.PopulatePlatform then
            local meter = self.recording.meter
            local setup = meter and meter:begin()
            self:observe(platform)
            if meter then meter:exclude(setup) end
        end
    end)
    -- Both network notifications can arrive before the Lua table or its
    -- methods are ready. Retry just these entities on the next tick and
    -- before drawing, without scanning the entire map or recounting events.
    local pending = {}
    local function networkEvent(ent, event)
        local group = self:observe(ent)
        if not group then return end
        count(self.frame, group .. event)
        pending[ent] = event ~= "Leave" or nil
    end
    listen("NetworkEntityCreated", function(ent) networkEvent(ent, "New") end)
    listen("NotifyShouldTransmit", function(ent, entering)
        networkEvent(ent, entering and "Enter" or "Leave")
    end)
    listen("Tick", function()
        for ent, needsTick in pairs(pending) do
            if needsTick then
                self:observe(ent)
                pending[ent] = false
            end
        end
    end)
    listen("PreRender", function()
        local number = FrameNumber()
        if self.preFrame == number then return end
        self.preFrame, self.preTime = number, clock()
        if self.recording.previous then self.passes:beginFrame(number) end
        self.recording.preRenderKB = self.recording.readKB()
        for ent in pairs(pending) do
            self:observe(ent)
            pending[ent] = nil
        end
    end)
    self.passes = Passes.new(self.instrument, listen)
end

function Station:postRender(number, now)
    local previous = self.recording.previous
    if not previous or self.preFrame ~= number or self.preTime < previous then return end
    local ms = (now - self.preTime) * 1000
    self.recording.addTime(self.render, self.frame, "renderMs", ms)
    self.passes:finishFrame(number, ms)
    self.frame.beforeRenderMs = (self.preTime - previous) * 1000
    self.frame.renderFrames = 1
end

-- Signals mix groups of models, direct entities and flags (Models.have).
-- GLua's IsValid indexes its argument, so filter out metadata first.
local function validCount(models, entries)
    if isentity(models) then return IsValid(models) and 1 or 0 end
    if type(models) ~= "table" then return 0 end
    local n = 0
    for _, model in pairs(models) do
        if entries and type(model) == "table" then model = model.ent end
        if isentity(model) and IsValid(model) then n = n + 1 end
    end
    return n
end

-- One inventory pass per sample, not per frame. Notifications above handle
-- entities that first appear between two samples, before the next scan.
function Station:sample(snapshot)
    local stats = {
        classes = {}, platforms = 0, signals = 0, pool = 0, waiting = 0,
        leaving = 0, onBoard = 0, signalModels = 0
    }
    snapshot.station = stats
    local player = LocalPlayer()
    local pos = IsValid(player) and player:GetPos()
    for _, ent in ipairs(ents.FindByClass("gmod_track_*")) do
        if IsValid(ent) and not ent:IsDormant() then
            local group, class = self:observe(ent)
            if group then count(stats.classes, class) end
            if group == "platform" then
                stats.platforms = stats.platforms + 1
                stats.pool = stats.pool + (ent.Pool and #ent.Pool or 0)
                stats.waiting = stats.waiting + validCount(ent.ClientModels)
                stats.leaving = stats.leaving + validCount(ent.CleanupModels, true)
                if pos then
                    local distance = math.floor(pos:Distance(ent:GetPos()) + 0.5)
                    stats.nearestPlatform = math.min(stats.nearestPlatform or distance, distance)
                end
            elseif group == "signal" then
                stats.signals = stats.signals + 1
                if type(ent.Models) == "table" then
                    for _, models in pairs(ent.Models) do
                        stats.signalModels = stats.signalModels + validCount(models)
                    end
                end
            end
        end
    end
    for wagon in pairs(Metrostroi.SpawnedTrains) do
        if IsValid(wagon) then
            stats.onBoard = stats.onBoard + validCount(wagon.PassengerEnts) + validCount(wagon.PassengerEntsStucked)
        end
    end
end

return Station
