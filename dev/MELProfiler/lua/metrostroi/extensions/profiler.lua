-- Client-only profiler. Outside a capture there are no sampling hooks,
-- timers, method wrappers or changes to the hot path of a MEL dispatcher.
local folder = "metrostroi/extensions/profiler/"
if SERVER then
    AddCSLuaFile(folder .. "memory.lua")
    AddCSLuaFile(folder .. "recording.lua")
    AddCSLuaFile(folder .. "instrument.lua")
    AddCSLuaFile(folder .. "render.lua")
    AddCSLuaFile(folder .. "station.lua")
    return
end

local Profiler = MEL.Profiler or {}
if Profiler.Stop then Profiler.Stop("reload") end
MEL.Profiler = Profiler
local Recording = include(folder .. "recording.lua")
local Instrument = include(folder .. "instrument.lua")
Profiler.RegisterHook = Instrument.registerHook
Profiler.RegisterThink = Instrument.registerThink

local id = "MEL.ClientProfiler"
local directory = "metrostroi_ext/profiles"
local modes = {frames = true, basic = true, full = true, station = true, alloc = true}
local usage = "mel_profile start [seconds, 0 for manual stop] [frames|basic|full|station|alloc] [label] | stop | status | export"
local active
local function log(message) print("[MEL profiler] " .. message) end

local function context(seconds, mode, label)
    local settings = {}
    for _, name in ipairs({
        "fps_max", "mat_vsync", "metrostroi_renderdistance", "metrostroi_softdrawmultipier",
        "metrostroi_screenshotmode", "metrostroi_sprites", "metrostroi_shadows1",
        "metrostroi_shadows2", "metrostroi_shadows3", "metrostroi_shadows4",
        "metrostroi_ext_platform_budget_ms", "metrostroi_ext_lazy_prop_sounds", "metrostroi_ext_warmup_clocks"
    }) do
        local cvar = GetConVar(name)
        if cvar then settings[name] = cvar:GetString() end
    end
    return {
        label = label, mode = mode, requestedSeconds = seconds, settings = settings,
        startedUTC = os.date("!%Y-%m-%dT%H:%M:%SZ"), map = game.GetMap(),
        width = ScrW(), height = ScrH(), metrostroi = Metrostroi.Version, clockModelsWarmed = Profiler._warmedClockModels or 0,
        arch = jit and jit.arch, runtime = jit and jit.version
    }
end

local function writeReport(report)
    local json = assert(util.TableToJSON(report), "JSON serialization failed")
    file.CreateDir(directory)
    local base = directory .. "/" .. os.date("%Y%m%d_%H%M%S") .. "_" .. report.context.mode
    local path, n = base .. ".json", 1
    while file.Exists(path, "DATA") do
        n = n + 1
        path = base .. "_" .. n .. ".json"
    end
    if file.Write(path, json) == false or file.Size(path, "DATA") ~= #json then
        error("could not write data/" .. path)
    end
    return path
end

function Profiler.Export()
    if active then return nil, "Stop the active capture before exporting." end
    if not Profiler.LastReport then return nil, "No completed capture." end
    local ok, path = pcall(writeReport, Profiler.LastReport)
    if not ok then return nil, tostring(path) end
    Profiler.LastPath = path
    log("Saved data/" .. path)
    return path
end

local function cleanup(session)
    active = nil
    -- Addons may retain a reference to a temporary wrapper. Such a reference
    -- must become a pass-through and cannot keep updating the saved report.
    session.recording.frame.stopped = true
    for event in pairs(session.events) do hook.Remove(event, id) end
    if session.instrument then session.instrument:restore() end
end

local function sample(session, now)
    local recording = session.recording
    local before = recording.readKB()
    local snapshot = {}
    if session.instrument then session.instrument:scan(snapshot) end
    if session.station then session.station:sample(snapshot) end
    recording:sample(now, snapshot)
    -- This work is part of the observed frame. Make sampler spikes identifiable.
    snapshot.sampleMs = math.floor((SysTime() - now) * 1000000 + 0.5) / 1000
    recording.frame.sampleMs = (recording.frame.sampleMs or 0) + snapshot.sampleMs
    if before and snapshot.luaKB then
        snapshot.sampleDeltaKB = math.floor((snapshot.luaKB - before) * 1000 + 0.5) / 1000
        recording.frame.sampleDeltaKB = (recording.frame.sampleDeltaKB or 0) + snapshot.sampleDeltaKB
    end
    session.nextSample = now + 1
end

local function logMemory(report, rows)
    local memory = report.luaMemory
    if memory.measuredFrames == 0 then
        if report.frames.count > 0 then log("Lua heap measurements unavailable.") end
        return
    end
    local slow = memory.over50MsMeasured > 0 and string.format(" Drops in %d of %d frames over 50 ms.",
        memory.over50MsWithDrop, memory.over50MsMeasured) or ""
    log(string.format("Lua heap grew by %.2f MiB/s counting positive frame changes only. Drops in %d of %d measured frames.%s",
        (memory.growthKBPerSecond or 0) / 1024, memory.dropFrames, memory.measuredFrames, slow))
    local i = memory.maxDropFrame
    if i then
        log(string.format("Largest Lua heap drop was %.2f MiB in frame #%d (%.2f ms).",
            memory.maxDropKB / 1024, i, report.frameUs[i] / 1000))
    end
    local peak = report.worstFrames[1]
    if peak and peak.renderDeltaKB then
        log(string.format("Peak frame #%d Lua heap change was %+.2f KiB before PreRender and %+.2f KiB during render.",
            peak.frame, peak.beforeRenderDeltaKB, peak.renderDeltaKB))
    end
    if not report.allocations then return end
    local ids = report.allocations.metricIds
    for rank = 1, math.min(5, #ids) do
        local row = rows[ids[rank]]
        local name = row.recipe or row.class
        local detail = row.name and " (" .. row.name .. ")" or ""
        if row.system and row.system ~= row.name then detail = " (" .. row.name .. " / " .. row.system .. ")" end
        log(string.format("Lua growth %.2f KiB own [id=%d] %s %s.%s%s, %d measured, %d skipped.",
            row.memory.growthKB, row.id, row.kind, name, row.method, detail, row.memory.calls, row.memory.skippedCalls))
    end
end

local function logLightUpdates(windows)
    local calls, ms, props, wagons = 0, 0, 0, 0
    for _, window in ipairs(windows) do
        calls = calls + (window.lightUpdateCalls or 0)
        ms = ms + (window.lightUpdateMs or 0)
        props = props + (window.lightPropPositions or 0)
        wagons = wagons + (window.lightWagonPositions or 0)
    end
    if calls == 0 then return end
    log(string.format("Base light updates: %.2f ms in %d calls. Position callbacks inside: %d wagon, %d prop.",
        ms, calls, wagons, props))
end

local function logStationWork(report)
    local function total(field)
        local sum = 0
        for _, w in ipairs(report.windows) do sum = sum + (w[field] or 0) end
        return sum
    end
    local frames = total("renderFrames")
    if frames > 0 then
        local function mean(field) return total(field) / frames end
        log(string.format("Render mean over %d frames (ms): opaque %.2f (%.2f repeat), translucent %.2f (%.2f repeat), depth %.2f, skybox %.2f, effects %.2f, HUD %.2f, other %.2f. Unpaired hooks: %d.",
            frames, mean("renderOpaqueMs"), mean("renderOpaqueRepeatMs"), mean("renderTranslucentMs"), mean("renderTranslucentRepeatMs"),
            mean("renderDepthMs"), mean("renderSkyboxMs"), mean("renderEffectsMs"), mean("renderHudMs"), mean("renderOtherMs"), total("renderUnpaired")))
    end
    local n = report.frames.count
    if total("autoSlots") > 0 or total("spriteDrawMs") + total("systemDrawMs") > 0 then
        log(string.format("Wagon mean per frame: sprites %.2f ms, ClientDraw %.2f ms, AutoAnims loop %.2f ms (%.1f callbacks). Clock models warmed at start: %d.",
            total("spriteDrawMs") / n, total("systemDrawMs") / n, total("baseAnimsMs") / n, total("autoCalls") / n, report.context.clockModelsWarmed))
    end
    local peak
    for _, row in ipairs(report.metrics) do
        if row.kind == "positionPart" and row.maxFrame and (not peak or row.maxMs > peak.maxMs) then peak = row end
    end
    if peak then
        log(string.format("Slowest CalcAbsolutePosition phase: %s, %.3f ms in frame #%d. Sound transforms: %d vector, %d LocalToWorld.",
            peak.name, peak.maxMs, peak.maxFrame, total("soundRotations"), total("soundWorldTransforms")))
    end
end

local function logPlatformPeak(windows)
    local peak, frames, batches, positions = nil, 0, 0, 0
    for _, window in ipairs(windows) do
        if window.populateFrames then
            frames = frames + window.populateFrames
            batches = batches + window.populateCalls
            positions = positions + window.poolAdded
            if not peak or window.maxPopulateMs > peak.maxPopulateMs then peak = window end
        end
    end
    if peak then
        log(string.format("Platform generation peaked at %.2f ms in frame #%d. %d positions in %d batches over %d frames.",
            peak.maxPopulateMs, peak.maxPopulateFrame, positions, batches, frames))
    end
end

function Profiler.Stop(reason)
    local session = active
    if not session then return nil, "No active capture." end
    local now = SysTime()
    -- Restore first. Even a full disk or a JSON failure must not leave a
    -- single live callback instrumented.
    cleanup(session)
    local recording = session.recording
    recording:sample(now, {final = true})
    local report = recording:report(now, reason or "manual")
    Profiler.LastReport, Profiler.LastPath = report, nil
    local stats = report.frames
    if stats.count > 0 then
        log(string.format("%d frames, %.1f FPS. Frame ms: mean %.2f, median %.2f, P95 %.2f, P99 %.2f, max %.2f",
            stats.count, stats.fps, stats.meanMs, stats.medianMs, stats.p95Ms, stats.p99Ms, stats.maxMs))
    else
        log("Capture ended before two rendered frames were observed.")
    end
    local peak = report.worstFrames[1]
    if session.station and peak then
        local function ms(value) return value and string.format("%.2f ms", value) or "n/a" end
        log(string.format("Peak at %.2f s (#%d). Render %s, train Think %s, platforms %s, signals %s, models created %d.",
            peak.timeMs / 1000, peak.frame, ms(peak.renderMs), ms(peak.thinkMs),
            ms(not peak.platformLateThink and peak.platformThinkMs), ms(peak.signalThinkMs), peak.modelsCreated or 0))
        logStationWork(report)
        logPlatformPeak(report.windows)
        logLightUpdates(report.windows)
    end
    logMemory(report, recording.rows)
    for i = 1, math.min(5, #report.recipes) do
        local row = report.recipes[i]
        log(string.format("%s: %.3f ms total in %d calls, max %.3f ms", row.recipe, row.totalMs, row.calls, row.maxMs))
    end
    local path, err = Profiler.Export()
    if not path then log(err .. " Try mel_profile export to save the retained report.") end
    return report, path
end

local function postRender()
    local session = active
    if not session then return end
    local frame = FrameNumber()
    if session.lastFrame == frame then return end
    session.lastFrame = frame
    local now = SysTime()
    if session.station then session.station:postRender(frame, now) end
    local windowLimit = session.recording:postRender(now)
    if now >= session.deadline then
        Profiler.Stop("duration")
    elseif #session.recording.intervals >= 300000 then
        Profiler.Stop("frame limit")
    elseif windowLimit then
        Profiler.Stop("window limit")
    end
end

local function think()
    local session = active
    if not session then return end
    local now = SysTime()
    if now >= session.deadline + 1 then
        -- Some render hooks can suppress PostRender.
        Profiler.Stop("duration")
    elseif now >= session.nextSample then
        sample(session, now)
    elseif session.instrument then
        session.instrument:scan()
    end
end

local function install(session)
    local function listen(event, callback)
        session.events[event] = true
        hook.Add(event, id, function(...)
            if active ~= session then return end
            local ok, err = xpcall(callback, debug.traceback, ...)
            if not ok then
                if active == session then cleanup(session) end
                log("Capture aborted. " .. tostring(err))
            end
        end)
    end

    local mode = session.recording.context.mode
    if mode ~= "frames" then
        session.instrument = Instrument.new(session.recording, mode)
        session.instrument:installHooks()
    end
    if mode == "station" or mode == "alloc" then
        local Station = include(folder .. "station.lua")
        session.station = Station.new(session.instrument)
        session.instrument.station = session.station
        session.station:install(listen)
    end
    sample(session, SysTime())
    listen("PostRender", postRender)
    listen("Think", think)
    listen("ShutDown", function() Profiler.Stop("shutdown") end)
    listen("OnReloaded", function() Profiler.Stop("reload") end)
end

function Profiler.Start(seconds, mode, label)
    if active then return nil, "Already recording. Use mel_profile stop first." end
    if MEL.FirstTimeInject or not Metrostroi or not Metrostroi.SpawnedTrains then return nil, "Wait for MEL to finish loading." end
    seconds = seconds == nil and 30 or tonumber(seconds)
    mode, label = mode or "full", label or ""
    if not seconds or seconds ~= seconds or seconds < 0 or seconds > 600 then return nil, "Use a duration of 0 to 600 seconds." end
    if not modes[mode] then return nil, usage end
    if type(label) ~= "string" or #label > 128 then return nil, "Labels must be at most 128 bytes." end
    if mode == "alloc" and not Recording.readKB() then
        return nil, "Lua heap measurements unavailable. Use station for timings."
    end
    local recording = Recording.new(mode)
    recording.context = context(seconds, mode, label)
    active = {recording = recording, events = {}, deadline = seconds > 0 and recording.started + seconds or math.huge}
    local ok, err = xpcall(function() install(active) end, debug.traceback)
    if not ok then
        cleanup(active)
        return nil, tostring(err)
    end
    log(string.format("Recording %s (%s). Use mel_profile stop to finish.", mode, seconds == 0 and "manual" or seconds .. " s"))
    return true
end

function Profiler.Status()
    if not active then return "Idle. " .. (Profiler.LastPath and "Last report: data/" .. Profiler.LastPath or usage) end
    local recording = active.recording
    return string.format("Recording %s, %.1f s, %d frames.", recording.context.mode, SysTime() - recording.started, #recording.intervals)
end

local function command(_, _, args)
    local action = args[1]
    local ok, err
    if action == "start" then
        ok, err = Profiler.Start(args[2], args[3], table.concat(args, " ", 4))
    elseif action == "stop" then
        ok, err = Profiler.Stop()
    elseif action == "export" then
        ok, err = Profiler.Export()
    elseif action == "status" then
        log(Profiler.Status())
        return
    else
        log(usage)
        return
    end
    if not ok then log(err) end
end

concommand.Add("mel_profile", command, nil, usage)
concommand.Add("metrostroi_ext_profile", command, nil, usage)
