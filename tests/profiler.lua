-- Run from the repository root with Lua 5.1+. No GMod client required.
local now, frame, kb, reads = 0, 0, 512, 0
local hooks, commands, files = {}, {}, {}
local function advance(ms) now = now + ms / 1000 end
local function pack(...) return {n = select("#", ...), ...} end
local function noop() end
local addon = "dev/MELProfiler/lua/"
local function load(path) return dofile(addon .. "metrostroi/extensions/" .. path .. ".lua") end
function SysTime() return now end
function FrameNumber() return frame end
function collectgarbage(option)
    assert(option == "count")
    reads = reads + 1
    return kb
end
function IsValid(value) return value and not value.removed end
function isentity(value) return type(value) == "table" and value.mockEntity == true end
function GetConVar(name)
    if name == "metrostroi_ext_platform_budget_ms" then return {GetString = function() return "3.5" end} end
    if name == "metrostroi_ext_lazy_prop_sounds" then return {GetString = function() return "1" end} end
end
function ScrW() return 1920 end
function ScrH() return 1080 end
function include(name) return dofile(addon .. name) end
game = {GetMap = function() return "test" end}
concommand = {Add = function(name, fn) commands[name] = fn end}
hook = {
    Add = function(event, id, callback)
        assert(id == "MEL.ClientProfiler" and not hooks[event])
        hooks[event] = callback
    end,
    Remove = function(event, id)
        assert(id == "MEL.ClientProfiler")
        hooks[event] = nil
    end
}
file = {
    CreateDir = noop, Exists = function(name) return files[name] ~= nil end,
    Write = function(name, data) assert(not files[name]) files[name] = data end,
    Size = function(name) return #files[name] end
}
util = {TableToJSON = function(report)
    assert(report.schema == 1 and not next(hooks))
    return "{}"
end}
local sends = 0
function AddCSLuaFile() sends = sends + 1 end
SERVER, CLIENT, MEL = true, false, {}
load("profiler")
assert(sends == 5 and not MEL.Profiler and not next(commands))
SERVER, CLIENT = false, true
Metrostroi = {SpawnedTrains = {}, Version = 123}
MEL.GetEntclass = function(c) return c end
dofile("lua/metrostroi/extensions/function_inject.lua")
load("profiler")
local profiler = MEL.Profiler
local class = "gmod_subway_test"
local function invoke(...)
    return commands.mel_profile(nil, "mel_profile", {...})
end
local function render(ms)
    advance(ms)
    frame = frame + 1
    hooks.PostRender()
end
local function metric(report, kind, method, index)
    for _, row in ipairs(report.metrics) do
        if row.kind == kind and row.method == method and (not index or index == row.index) then return row end
    end
    error("missing " .. kind .. " " .. method)
end

-- Two contributions sharing a function must still be attributed separately.
local function before(w)
    advance(1)
    -- The dispatcher uses the VM's table length for MEL.Return. Keep this
    -- early exit dense and exercise nil holes on DrawPost below.
    if w.skip then return false, 0, 12, MEL.Return end
end
local function after(_, result) assert(result == false) advance(2) end
MEL.Profiler._injectingRecipe = {ClassName = "717_alpha", Scope = "cl"}
MEL.InjectIntoClientFunction(class, "Think", before)
MEL.Profiler._injectingRecipe = {ClassName = "717_beta", Scope = "sh"}
MEL.InjectIntoClientFunction(class, "Think", before)
MEL.InjectIntoClientFunction(class, "Think", after, 1)
MEL.Profiler._injectingRecipe = nil
MEL.InjectIntoClientFunction(class, "SpawnCSEnt", noop)
local function anim(w) w:Animate() advance(1) end
local function original(w)
    advance(1)
    w.AutoAnims[1](w)
    w.Systems.device:ClientThink()
    w:SetLightPower()
    w:ShouldDrawClientEnt()
    return false, 5
end
local stack = MEL.FunctionInjectStack[class].Think
local dispatch = MEL._BuildInject(original, stack)
profiler.RegisterThink(dispatch, original, stack)
local proto = {
    Think = dispatch, AutoAnims = {anim}, GetTable = function(self) return self end,
    GetClass = function() return class end, Animate = noop, SetLightPower = noop, ShouldDrawClientEnt = noop,
    DrawPost = function(_, ...) advance(1) return ... end,
    SpawnCSEnt = MEL._BuildInject(function() advance(1) return true end, MEL.FunctionInjectStack[class].SpawnCSEnt)
}
local function clientThink() advance(2) end
local function new()
    local w = setmetatable({
        RenderClientEnts = true, Systems = {device = {ClientThink = clientThink, _base = "Device"}},
        GlowingLights = {{}, {removed = true}}, Lights = {{"headlight"}},
        Sprites = {x = true}, ClientEnts = {{}, {}, {removed = true}}
    }, {__index = proto})
    Metrostroi.SpawnedTrains[w] = true
    return w
end
local wagon = new()
local function clean()
    assert(not next(hooks) and stack[-1][1] == before and stack[-1][2] == before and stack[1][1] == after)
    assert(MEL.FunctionInjectStack[class].SpawnCSEnt[-1][1] == noop)
    assert(proto.AutoAnims[1] == anim and wagon.Think == dispatch and rawget(wagon, "Think") == nil)
    assert(wagon.Systems.device.ClientThink == clientThink and rawget(wagon, "Animate") == nil)
end
clean()
assert(not profiler.Start(-1) and not profiler.Start(601) and not profiler.Start("bad"))
assert(not profiler.Start(1, "invalid") and not profiler.Export() and not profiler.Stop())
clean()
assert(commands.metrostroi_ext_profile == commands.mel_profile)
invoke("start", "0", "full", "test", "../cab")
assert(not profiler.Start(1) and not profiler.Export())
assert(wagon.Think ~= dispatch and stack[-1][1] ~= before)
render(1)
local beforeReads = reads
local out = pack(wagon:Think())
assert(out.n == 1 and out[1] == false)
local draw = pack(wagon:DrawPost(nil, false, 42, nil))
assert(draw.n == 4 and draw[2] == false and draw[3] == 42)
assert(wagon:SpawnCSEnt())
assert(reads == beforeReads) -- no memory probes per call in full
render(0)
hooks.PostRender() -- second render pass, same FrameNumber
wagon.CreatingCSEnts = true
wagon.skip = true
out = pack(wagon:Think())
assert(out.n == 3 and out[1] == false and out[2] == 0 and out[3] == 12)
render(19)
kb = 768
render(200)
local second = new()
second.Think = dispatch
hooks.Think()
assert(second.Think ~= dispatch)
second:Think()
render(32)
local thirdParty = function() return "replacement" end
second.DrawPost = thirdParty
local retained, retainedAnimate, retainedHook = wagon.Think, wagon.Animate, stack[-1][1]
invoke("stop")
local report = profiler.LastReport
assert(retained(wagon) == false)
retainedAnimate(wagon)
retainedHook(wagon)
assert(report.context.label == "test ../cab" and report.reason == "manual")
assert(report.frames.count == 4 and report.frames.medianMs == 30 and report.frames.p95Ms == 200)
assert(report.frames.p99Ms == 200 and report.frames.meanMs == 67.5 and report.frames.over50Ms == 1)
assert(report.worstFrames[1].frame == 3 and report.worstFrames[1].us == 200000)
assert(report.worstFrames[4].Animate == 1 and report.worstFrames[4].injectMs == 4)
assert(report.worstFrames[4].SpawnCSEnt == 1 and metric(report, "method", "SpawnCSEnt").maxFrame == 1)
assert(metric(report, "inject", "SpawnCSEnt").calls == 1)
assert(report.luaMemory.startKB == 512 and report.luaMemory.endKB == 768)
assert(report.luaMemory.baselineKB == 512 and #report.luaMemory.frameKB == #report.frameUs)
assert(report.luaMemory.frameKB[3] == 768 and report.worstFrames[1].luaDeltaKB == 256)
assert(report.luaMemory.growthKB == 256 and report.luaMemory.dropKB == 0 and not report.allocations)
assert(not metric(report, "method", "Think").memory)
local sample = report.samples[1]
assert(sample.wagons == 1 and sample.ready == 1 and sample.models == 2 and sample.lights == 1 and sample.sprites == 1)
assert(sample.classes[class] == 1 and sample.projected == 1 and sample.sampleMs == 0)
assert(metric(report, "method", "Think").calls == 3 and metric(report, "method", "Think").inactiveCalls == 1)
assert(metric(report, "original", "Think").totalMs == 8)
assert(metric(report, "system", "ClientThink").totalMs == 4)
assert(metric(report, "counter", "SetLightPower").calls == 2)
assert(metric(report, "counter", "Animate").calls == 2)
assert(metric(report, "counter", "ShouldDrawClientEnt").calls == 2)
assert(metric(report, "auto", "AutoAnims").calls == 2)
assert(metric(report, "inject", "Think", 2).recipe == "717_beta")
assert(report.recipes[1].recipe == "717_beta" and report.recipes[1].totalMs == 6)
assert(report.recipes[2].recipe == "717_alpha" and report.recipes[2].totalMs == 3)
assert(second.Think == dispatch and second.DrawPost == thirdParty)
local path = profiler.LastPath
assert(files[path] and not path:find("..", 1, true))
invoke("export")
assert(files[profiler.LastPath] and path ~= profiler.LastPath)
clean()

-- A frame-only recording must not instrument even a single method.
assert(profiler.Start(1, "frames"))
assert(wagon.Think == dispatch and stack[-1][1] == before and proto.AutoAnims[1] == anim)
render(1)
for _ = 1, 100 do render(10) end
assert(profiler.LastReport.reason == "duration" and #profiler.LastReport.metrics == 0)
assert(profiler.LastReport.frames.count == 100 and #profiler.LastReport.worstFrames == 10)
clean()
-- A failed reading cannot shift the timeline or charge a two-frame change
-- to a single frame. A missing collector must not interrupt timing.
local function testFrameMemory()
    kb = 1024
    assert(profiler.Start(0, "frames"))
    render(1)
    kb = 1152
    render(25)
    hooks.PostRender()
    kb = 640
    render(75)
    kb = 0 / 0
    render(100)
    kb = 256
    render(100)
    kb = 224
    render(50)
    kb = 288
    render(50)
    local result = profiler.Stop()
    local mem = result.luaMemory
    assert(mem.baselineKB == 1024 and mem.peakKB == 1152 and mem.endKB == 288)
    assert(#mem.frameKB == 6 and mem.frameKB[3] == false and mem.frameKB[4] == 256)
    assert(mem.measuredFrames == 4 and mem.growthKB == 192 and mem.growthKBPerSecond == 960)
    assert(mem.dropFrames == 2 and mem.over50MsWithDrop == 1 and mem.over50MsMeasured == 1 and mem.dropKB == 544)
    assert(mem.maxDropKB == 512 and mem.maxDropFrame == 2 and result.frameUs[2] == 75000)
    assert(not result.worstFrames[1].luaDeltaKB and not result.worstFrames[2].luaDeltaKB)
    assert(result.worstFrames[3].luaDeltaKB == -512 and result.worstFrames[3].luaDropKB == 512)
    local read = collectgarbage
    collectgarbage = function() error("unavailable") end
    assert(not profiler.Start(0, "alloc") and not next(hooks))
    assert(profiler.Start(0, "frames"))
    render(1)
    render(20)
    mem = profiler.Stop().luaMemory
    assert(mem.measuredFrames == 0 and mem.frameKB[1] == false and not mem.peakKB)
    collectgarbage, kb = read, 768
    clean()
end
testFrameMemory()

-- A metric first seen inside a measured function can allocate its own
-- metadata. Even nested scopes must exclude that setup from the ranking.
local function testProbeSetup()
    local Memory = load("profiler/memory")
    local state = {index = 1}
    local meter = Memory.new(state)
    local parent = {id = 1, memory = Memory.stats()}
    local child = {id = 2, memory = Memory.stats()}
    local nested = meter:wrap(function()
        kb = kb + 3
        local setup = meter:begin()
        kb = kb + 1024
        meter:exclude(setup)
        kb = kb + 2
    end, child)
    local outer = meter:wrap(function()
        kb = kb + 11
        nested()
    end, parent)
    outer()
    assert(child.memory.growthKB == 5 and parent.memory.growthKB == 11)
    assert(state.measuredGrowthKB == 16 and state.maxGrowthId == parent.id)
end
testProbeSetup()
wagon.skip, wagon.CreatingCSEnts = false, false
assert(profiler.Start(0, "basic"))
assert(wagon.Think ~= dispatch and stack[-1][1] == before and proto.AutoAnims[1] == anim)
assert(wagon.Systems.device.ClientThink == clientThink)
hooks.OnReloaded()
assert(profiler.LastReport.reason == "reload" and profiler.LastReport.frames.count == 0)
clean()

-- A paused renderer should not keep the client instrumented indefinitely.
assert(profiler.Start(1, "full"))
advance(2100)
hooks.Think()
assert(profiler.LastReport.reason == "duration" and profiler.LastReport.frames.count == 0)
clean()

-- A failed write must leave the client clean and the report exportable.
local write = file.Write
file.Write = function() return false end
invoke("start")
local metro = Metrostroi
Metrostroi = nil
hooks.ShutDown()
assert(not profiler.Start(0))
Metrostroi = metro
assert(profiler.LastReport.reason == "shutdown" and not profiler.LastPath)
clean()
file.Write = write
assert(profiler.Export())
-- A failed install must undo all patches that were already made.
local bad = new()
bad.GetTable = function() error("simulated failure") end
assert(not profiler.Start(0))
clean()
Metrostroi.SpawnedTrains[bad] = nil
-- Discovery of an invalid wagon during capture must also undo previous patches.
assert(profiler.Start(0))
Metrostroi.SpawnedTrains[bad] = true
hooks.Think()
Metrostroi.SpawnedTrains[bad] = nil
clean()
-- A game error is still propagated to the caller. A copy of the animation
-- table made during the last frame must not retain profiler wrappers.
assert(profiler.Start(0))
local failing = new()
failing.DrawPost = function() error("game error") end
hooks.Think()
local ok, err = pcall(failing.DrawPost, failing)
assert(not ok and err:find("game error", 1, true))
local late = new()
late.AutoAnims = {proto.AutoAnims[1]}
assert(profiler.Stop() and late.AutoAnims[1] == anim)
clean()
-- Refreshing the command module must preserve ownership of compiled hooks.
assert(profiler.Start(0))
load("profiler")
assert(profiler.LastReport.reason == "reload")
clean()
assert(profiler.Start(0))
render(1)
wagon:Think()
render(3)
report = profiler.Stop()
assert(metric(report, "original", "Think").calls == 1)
assert(metric(report, "inject", "Think", 2).recipe == "717_beta")
clean()

-- A train enters a station. All costs and frame boundaries here are deterministic.
local function testStation()
    local traces, events = 0, {}
    local function trace(v) traces = traces + 1 kb = kb + 2 advance(1) return v end
    local function makeModel(name)
        kb = kb + 3
        advance(4)
        if name == "missing" then return nil, false, nil end
        return {name = name, mockEntity = true}, nil, "ok", nil
    end
    local function prop() advance(2) return {mockEntity = true} end
    ClientsideModel, util.TraceLine = makeModel, trace
    ents = {CreateClientProp = prop, FindByClass = function(pattern)
        assert(pattern == "gmod_track_*")
        return events
    end}
    local pos = {Distance = function(_, other) return other end}
    function LocalPlayer() return {GetPos = function() return pos end} end

    local function entity(name)
        local methods = {
            GetClass = function() return name end, GetTable = function(self) return self end,
            GetPos = function() return 320.4 end, IsDormant = function(self) return self.asleep end,
            Draw = function() advance(1) end
        }
        return setmetatable({}, {__index = methods})
    end
    local platform = entity("gmod_track_platform")
    local function populate(self)
        kb = kb + 5
        self.Pool = self.Pool or {}
        for _ = 1, 2 do
            assert(util.TraceLine(true))
            self.Pool[#self.Pool + 1] = {}
        end
        advance(1)
        return nil, 2, nil
    end
    platform.PopulatePlatform = populate
    local model, removed = {mockEntity = true}, {mockEntity = true, removed = true}
    platform.ClientModels = {[11] = model, [20] = removed, have = true}
    platform.CleanupModels = {{ent = model}, {ent = removed}, {ent = true}, false}
    local function platformThink(self)
        kb = kb + 7
        local values = pack(self:PopulatePlatform())
        assert(values.n == 3 and values[2] == 2)
        local made = pack(ClientsideModel("models/metrostroi/passengers/m1.mdl"))
        assert(made.n == 4 and made[3] == "ok")
        self.ClientModels[100] = made[1]
        return false, nil, 17, nil
    end
    platform.Think = platformThink
    -- gmod_track_signal keeps a boolean flag alongside the three model groups.
    -- As in GLua, IsValid(true) raises instead of returning false.
    local existing = entity("gmod_track_signal")
    existing.Models = {{model, removed}, {}, {[4] = model}, have = true}
    local signal = entity("gmod_track_signal_minsk")
    signal.Models = {model, removed, {{mockEntity = true}, true}, have = true, count = 2}
    local function signalThink() return ents.CreateClientProp("models/signal.mdl") end
    local untracked = entity("prop_physics")
    local dormant = entity("gmod_track_signal")
    dormant.asleep = true
    events = {platform, dormant, existing}
    local base = {Think = function(self)
        local start, balance, epoch = profiler._basePhase()
        advance(3)
        kb = kb + 11
        start, balance, epoch = profiler._basePhase("baseSoundsMs", start, balance, epoch)
        self.PassengerEnts[1] = ClientsideModel("models/metrostroi/passengers/f1.mdl")
        kb = kb + 13
        profiler._basePhase("basePassengersMs", start, balance, epoch)
    end}
    local baseThink = base.Think
    local train = entity(class)
    train.BaseClass, train.PassengerEnts = base, {}
    train.ClientEnts = {
        {CalcAbsolutePosition = noop, BASSSounds = {{}}}, {BASSSounds = {}},
        {CalcAbsolutePosition = noop}, {removed = true, CalcAbsolutePosition = noop, BASSSounds = {{}}}
    }
    train.Think = function(self) self.BaseClass.Think(self) end
    train.DrawOnPanel = function(_, _, drawPanel) drawPanel() end
    train.DrawPost = function(self) self:DrawOnPanel("cab", function() advance(1) end) end
    Metrostroi.SpawnedTrains = {[train] = true}
    local function stationClean()
        clean()
        assert(not profiler._basePhase and not profiler._observePlatform and ClientsideModel == makeModel and util.TraceLine == trace)
        assert(not profiler._updateLight and not profiler._positionFrame)
        assert(platform.Think == platformThink and platform.PopulatePlatform == populate)
        assert(base.Think == baseThink and rawget(platform, "Draw") == nil)
        assert(rawget(existing, "Draw") == nil and rawget(signal, "Draw") == nil)
    end

    assert(profiler.Start(0, "full"))
    assert(not hooks.PreRender and not hooks.NotifyShouldTransmit and platform.Think == platformThink)
    assert(ClientsideModel == makeModel and base.Think == baseThink and not profiler._basePhase)
    assert(not profiler.Stop().windows)
    stationClean()
    invoke("start", "45", "station", "arrival")
    assert(profiler.Status():find("Recording station", 1, true))
    assert(platform.Think ~= platformThink and not rawget(dormant, "Draw"))
    local cachedModel, cachedThink = ClientsideModel, platform.Think
    kb = 1024
    render(1)
    frame = frame + 1
    hooks.NetworkEntityCreated(untracked)
    assert(not rawget(untracked, "Draw"))
    events[3] = signal
    hooks.NetworkEntityCreated(signal)
    signal.Think = signalThink
    hooks.NotifyShouldTransmit(signal, true)
    hooks.NotifyShouldTransmit(platform, true)
    hooks.NotifyShouldTransmit(dormant, false)
    local values = pack(platform:Think())
    assert(values.n == 4 and values[1] == false and values[3] == 17 and traces == 2)
    assert(util.TraceLine("other") == "other")
    assert(signal:Think())
    train:Think()
    values = pack(ClientsideModel("missing"))
    assert(values.n == 3 and values[2] == false)
    kb = 1124
    hooks.PreRender()
    hooks.PostDrawTranslucentRenderables(false, true)
    hooks.PostDrawTranslucentRenderables(true, false)
    hooks.PostDrawTranslucentRenderables(false, false)
    train:DrawPost()
    kb = 1260
    hooks.PreRender() -- secondary view should not reset the frame's start
    train:DrawPost()
    signal:Draw()
    train:Draw()
    advance(52)
    kb = 824
    hooks.PostRender()
    hooks.PostRender()
    render(100)
    render(100)
    local copy = entity(class)
    copy.BaseClass = {Think = base.Think}
    Metrostroi.SpawnedTrains[copy] = true
    advance(1000)
    hooks.Think()
    assert(copy.BaseClass.Think == base.Think)
    render(1)
    local details = profiler.Stop()
    assert(copy.BaseClass.Think == baseThink and signal.Think == signalThink)
    Metrostroi.SpawnedTrains[copy] = nil
    stationClean()
    assert(details.frames.count == 4 and details.context.mode == "station")
    assert(details.context.settings.metrostroi_ext_platform_budget_ms == "3.5")
    local peak = details.worstFrames[4]
    assert(peak.frame == 1 and peak.us == 77000)
    assert(peak.platformThinkMs == 7 and peak.populateMs == 3 and peak.populateCalls == 1)
    assert(peak.poolAdded == 2 and peak.platformTraces == 2 and peak.TraceLine == 3)
    assert(peak.modelCalls == 4 and peak.modelsCreated == 3 and peak.modelMs == 14)
    assert(peak.signalThinkMs == 2 and peak.signalModelsCreated == 1 and peak.signalModelMs == 2)
    assert(peak.platformModelsCreated == 1 and peak.platformModelMs == 4 and peak.baseModelsCreated == 1)
    assert(peak.baseThinkMs == 7 and peak.basePassengersMs == 4 and peak.baseSoundsMs == 3)
    assert(peak.worldPasses == 1 and peak.depthPasses == 1 and peak.skyboxPasses == 1)
    assert(peak.signalNew == 1 and peak.signalEnter == 1 and peak.signalLeave == 1 and peak.platformEnter == 1)
    assert(peak.renderMs == 56 and peak.beforeRenderMs == 21 and peak.renderFrames == 1)
    assert(peak.luaDeltaKB == -200 and peak.beforeRenderDeltaKB == 100 and peak.renderDeltaKB == -300)
    assert(details.luaMemory.maxDropFrame == 1 and details.luaMemory.over50MsWithDrop == 1)
    assert(not details.allocations and not metric(details, "counter", "TraceLine").memory)
    assert(peak.DrawPost == 2 and peak.drawPostMs == 2 and peak.panelMs == 2)
    assert(peak.signalDrawMs == 1 and peak.wagonDrawMs == 1)
    assert(not details.worstFrames[1].renderMs)
    local inventory = details.samples[2].station
    assert(details.samples[1].models == 3 and details.samples[1].propPositionHooks == 2 and details.samples[1].propsWithSounds == 1)
    assert(details.samples[1].station.signalModels == 2)
    assert(details.samples[1].station.classes.gmod_track_signal == 1)
    assert(inventory.platforms == 1 and inventory.signals == 1 and inventory.signalModels == 2)
    assert(inventory.pool == 2 and inventory.waiting == 2 and inventory.leaving == 1 and inventory.onBoard == 1)
    assert(inventory.nearestPlatform == 320 and inventory.classes.gmod_track_signal_minsk == 1)
    assert(metric(details, "platform", "Think").calls == 1 and metric(details, "signal", "Think").calls == 1)
    assert(metric(details, "render", "PreRenderToPostRender").totalMs == 56)
    assert(metric(details, "model", "CreateClientProp").created == 1)
    local first = details.windows[1]
    assert(first.luaDeltaKB == -200 and first.luaDropKB == 200 and first.renderDeltaKB == -300)
    assert(not details.worstFrames[1].renderDeltaKB)
    assert(#details.windows == 2 and first.firstFrame == 1 and first.lastFrame == 3 and first.durationUs == 277000)
    assert(first.timeMs == 278 and first.platformThinkMs == 7 and first.modelCalls == 4 and first.renderFrames == 1)
    assert(first.populateFrames == 1 and first.maxPopulateMs == 3 and first.maxPopulateFrame == 1)
    assert(not details.windows[2].populateFrames and not details.windows[2].maxPopulateMs)
    assert(not first.slowestModelId and details.windows[2].maxFrame == 4)
    cachedModel("cached")
    cachedThink(platform)
    assert(metric(details, "platform", "Think").calls == 1)

    -- Memory is exclusive across platform, generator, trace, model, base,
    -- phase and wagon wrappers. No nested change is counted twice.
    invoke("start", "0", "alloc", "arrival")
    assert(profiler.Status():find("Recording alloc", 1, true))
    render(1)
    local retainedModel = ClientsideModel
    values = pack(platform:Think())
    assert(values.n == 4 and values[1] == false and values[3] == 17)
    train:Think()
    render(1)
    local alloc = profiler.Stop()
    stationClean()
    local measured = alloc.worstFrames[1]
    assert(alloc.context.mode == "alloc" and alloc.context.label == "arrival")
    assert(measured.luaDeltaKB == 46 and measured.measuredGrowthKB == 46 and alloc.allocations.growthKB == 46)
    assert(alloc.windows[1].measuredGrowthKB == 46 and not alloc.windows[1].maxGrowthId)
    assert(metric(alloc, "counter", "TraceLine").memory.growthKB == 4)
    assert(metric(alloc, "platform", "Think").memory.growthKB == 7)
    assert(metric(alloc, "platform", "PopulatePlatform").memory.growthKB == 5)
    assert(metric(alloc, "method", "Think").memory.growthKB == 0)
    assert(metric(alloc, "base", "Think").memory.growthKB == 0)
    local byId = {}
    for _, row in ipairs(alloc.metrics) do byId[row.id] = row end
    assert(byId[measured.maxGrowthId].name == "basePassengersMs" and measured.maxGrowthKB == 13)
    assert(alloc.allocations.metricIds[1] == measured.maxGrowthId)
    assert(byId[alloc.allocations.metricIds[2]].name == "baseSoundsMs")
    assert(byId[measured.maxGrowthId].memory.maxGrowthFrame == 1)
    local oldReads = reads
    retainedModel("cached")
    assert(reads == oldReads and metric(alloc, "model", "ClientsideModel").memory.calls == 1)

    -- Both network events can precede the entity's Lua methods. Attach before
    -- the next inventory scan, even if an entity appeared after the last tick.
    local latePlatform, afterTick = entity("gmod_track_platform"), entity("gmod_track_platform")
    local gone, left = entity("gmod_track_signal"), entity("gmod_track_signal")
    local lateThink = function(self) return self:PopulatePlatform() end
    assert(profiler.Start(0, "station"))
    render(1)
    latePlatform.GetTable = noop
    hooks.NetworkEntityCreated(latePlatform)
    hooks.NotifyShouldTransmit(latePlatform, true)
    hooks.NetworkEntityCreated(gone)
    hooks.NotifyShouldTransmit(left, true)
    hooks.NotifyShouldTransmit(left, false)
    gone.removed, left.Think = true, signalThink
    latePlatform.GetTable, latePlatform.Think, latePlatform.PopulatePlatform = nil, lateThink, populate
    hooks.Tick()
    assert(latePlatform.Think ~= lateThink and latePlatform.PopulatePlatform ~= populate)
    assert(left.Think == signalThink)
    latePlatform:Think()
    local replaced = function() return false end
    latePlatform.Think = replaced
    hooks.NetworkEntityCreated(afterTick)
    afterTick.Think, afterTick.PopulatePlatform = lateThink, populate
    hooks.PreRender()
    assert(latePlatform.Think == replaced and afterTick.Think ~= lateThink)
    afterTick:Think()
    render(1)
    afterTick:Think()
    render(1)
    local arrival = profiler.Stop()
    local burst = arrival.worstFrames[1]
    assert(burst.platformNew == 2 and burst.platformEnter == 1)
    assert(burst.populateCalls == 2 and burst.poolAdded == 4 and burst.platformTraces == 4)
    assert(burst.platformThinkMs == 6 and burst.populateMs == 6)
    local window = arrival.windows[1]
    assert(window.populateMs == 9 and window.populateCalls == 3 and window.populateFrames == 2)
    assert(window.maxPopulateMs == 6 and window.maxPopulateFrame == 1)
    assert(latePlatform.Think == replaced and latePlatform.PopulatePlatform == populate)
    assert(afterTick.Think == lateThink and afterTick.PopulatePlatform == populate)
    stationClean()

    -- With the budget disabled, the first batch can run before Tick or
    -- PreRender. A notification from the backport must not double-wrap it.
    local early = entity("gmod_track_platform")
    assert(profiler.Start(0, "station"))
    render(1)
    hooks.NetworkEntityCreated(early)
    early.PopulatePlatform = populate
    profiler._observePlatform(early)
    early:PopulatePlatform()
    hooks.Tick()
    hooks.PreRender()
    early:PopulatePlatform()
    local partial = entity("gmod_track_platform")
    partial.Think = lateThink
    hooks.NetworkEntityCreated(partial)
    partial.PopulatePlatform = populate
    profiler._observePlatform(partial)
    partial:Think()
    render(1)
    local earlyReport = profiler.Stop()
    assert(earlyReport.windows[1].poolAdded == 6 and earlyReport.windows[1].populateCalls == 3)
    assert(earlyReport.windows[1].platformNew == 2 and earlyReport.windows[1].platformLateThink == 1)
    assert(early.PopulatePlatform == populate and partial.PopulatePlatform == populate)
    stationClean()

    -- A replacement made during profiling belongs to its new owner.
    assert(profiler.Start(0, "station"))
    local replacement = function() return true end
    ents.CreateClientProp = replacement
    hooks.OnReloaded()
    assert(ents.CreateClientProp == replacement)
    stationClean()
    ents.CreateClientProp = prop
    local find = ents.FindByClass
    ents.FindByClass = function() error("scan failure") end
    assert(not profiler.Start(0, "station"))
    ents.FindByClass = find
    stationClean()
    assert(ents.CreateClientProp == prop)
end
testStation()

local function testLightUpdates()
    Metrostroi.SpawnedTrains = {}
    ents.FindByClass = function() return {} end
    local w = {Lights = {{"dynamiclight"}}, LightsOverride = {{"headlight"}}}
    local function position()
        local start, balance, epoch = profiler._basePhase()
        kb = kb + 1
        advance(0.25)
        local part, partBalance, generation = profiler._basePhase("positionLightsMs", start, balance, epoch, 1)
        kb = kb + 2
        advance(1.25)
        part, partBalance, generation = profiler._basePhase("positionSoundsMs", part, partBalance, generation, 4)
        advance(0.5)
        profiler._basePhase("positionLoopsMs", part, partBalance, generation, 0)
        profiler._basePhase("wagonPositionMs", start, balance, epoch)
    end
    for _, mode in ipairs({"station", "alloc"}) do
        local calls = 0
        local light = {Update = function()
            calls = calls + 1
            if not profiler._positionFrame then return end
            local f = profiler._positionFrame
            f.propPositionCalls = (f.propPositionCalls or 0) + 10
            position()
            kb = kb + 7
            advance(1)
        end}
        assert(profiler.Start(0, mode))
        render(1)
        local update = profiler._updateLight
        assert(not pcall(update, w, 1, {Update = function() error("failed light") end}))
        position()
        profiler._positionFrame.propPositionCalls = 5
        local start, balance, epoch = profiler._basePhase()
        kb = kb + 2
        update(w, 1, light)
        profiler._basePhase("baseLightsMs", start, balance, epoch)
        render(1)
        local result = profiler.Stop()
        assert(result.context.settings.metrostroi_ext_lazy_prop_sounds == "1")
        assert(not profiler._basePhase and not profiler._updateLight and not profiler._positionFrame)
        local row = metric(result, "light", "Update")
        assert(row.name == "headlight" and row.calls == 1 and row.totalMs == 3)
        local positions = metric(result, "position", "CalcAbsolutePosition")
        assert(positions.calls == 2 and positions.totalMs == 4)
        local part = metric(result, "positionPart", "CalcAbsolutePosition")
        assert(part.name == "positionSoundsMs" and part.calls == 2 and part.maxMs == 1.25)
        assert(result.worstFrames[1].slowestPositionId == part.id and result.worstFrames[1].slowestPositionMs == 1.25)
        assert(not result.windows[1].slowestPositionMs and not result.windows[1].slowestPositionId)
        for _, f in ipairs({result.windows[1], result.worstFrames[1]}) do
            assert(f.positionLights == 2 and f.positionSounds == 8 and f.positionLoops == 0)
            assert(f.positionLightsMs == 0.5 and f.positionSoundsMs == 2.5 and f.positionLoopsMs == 1)
            assert(f.lightUpdateMs == 3 and f.lightUpdateCalls == 1 and f.baseLightsMs == 3)
            assert(f.wagonPositionCalls == 2 and f.lightWagonPositions == 1 and f.lightWagonPositionMs == 2)
            assert(f.propPositionCalls == 15 and f.lightPropPositions == 10)
        end
        if mode == "alloc" then
            assert(row.memory.growthKB == 7 and positions.memory.growthKB == 0 and part.memory.growthKB == 4)
            assert(metric(result, "phase", "Think").memory.growthKB == 2)
            assert(result.allocations.growthKB == 15)
        else
            assert(not row.memory and not positions.memory)
        end
        update(w, 1, light)
        assert(calls == 2 and row.calls == 1)
    end
end
testLightUpdates()

-- A mirror inside a world pass, missing hooks and a lost PostRender. All
-- timings below are exclusive of nested render passes, but not train work.
local function testRenderPasses()
    local function panel(_, a) advance(1) kb = kb + 1 return a, nil, true end
    local function animation() advance(2) end
    local train = {
        DrawRTOnPanel = panel, AutoAnims = {animation}, AutoAnimNames = {"test"},
        GetClass = function() return class end, GetTable = function(self) return self end
    }
    Metrostroi.SpawnedTrains = {[train] = true}
    ents.FindByClass = function() return {} end
    MEL.Profiler._warmedClockModels = 2
    for _, mode in ipairs({"station", "alloc"}) do
        assert(profiler.Start(0, mode))
        render(1)
        frame = frame + 1
        local phase = profiler._basePhase
        local start, balance, epoch = phase()
        train.AutoAnims[1](train)
        phase("baseAnimsMs", start, balance, epoch, 3)
        hooks.PreRender()
        advance(1)
        assert(pack(hooks.PreDrawOpaqueRenderables(false, false)).n == 0)
        advance(2)
        hooks.PreRender()
        hooks.PreDrawOpaqueRenderables(true, false)
        advance(3)
        hooks.PostDrawOpaqueRenderables(true, false)
        hooks.PreDrawOpaqueRenderables(false, false)
        advance(2)
        hooks.PostDrawOpaqueRenderables(false, false)
        hooks.PreDrawTranslucentRenderables(false, true)
        advance(4)
        hooks.PostDrawTranslucentRenderables(false, true)
        advance(1)
        hooks.PostDrawOpaqueRenderables(false, false)
        hooks.PreDrawTranslucentRenderables(false, false)
        start, balance, epoch = phase()
        advance(2)
        kb = kb + 3
        phase("spriteDrawMs", start, balance, epoch, 8, 3)
        start, balance, epoch = phase()
        local result = pack(train:DrawRTOnPanel(42))
        assert(result.n == 3 and result[1] == 42 and not result[2] and result[3])
        advance(2)
        kb = kb + 2
        phase("systemDrawMs", start, balance, epoch, 4)
        hooks.PostDrawTranslucentRenderables(false, false)
        hooks.PreDrawTranslucentRenderables(false, false)
        advance(1)
        hooks.PostDrawTranslucentRenderables(false, false)
        hooks.PreDrawEffects()
        advance(6)
        hooks.PostDrawEffects()
        hooks.PreDrawHUD()
        advance(7)
        hooks.PostDrawHUD()
        advance(1)
        hooks.PostRender()
        -- Completed pairs in an abandoned view must not pollute the report.
        frame = frame + 1
        hooks.PreRender()
        hooks.PreDrawHUD()
        advance(1)
        hooks.PostDrawHUD()
        frame = frame + 1
        hooks.PreRender()
        hooks.PreDrawHUD()
        hooks.PostDrawEffects()
        hooks.PreDrawOpaqueRenderables(false, false)
        advance(3)
        hooks.PostRender()
        local stale = hooks.PostDrawHUD
        local r = profiler.Stop()
        stale()
        assert(not next(hooks) and train.DrawRTOnPanel == panel and train.AutoAnims[1] == animation)
        assert(r.context.clockModelsWarmed == 2 and r.frames.count == 2)
        local peak, other, window = r.worstFrames[1], r.worstFrames[2], r.windows[1]
        assert(peak.frame == 1 and peak.renderMs == 33 and peak.beforeRenderMs == 2 and not peak.renderUnpaired)
        for _, f in ipairs({peak, window}) do
            assert(f.renderOpaqueMs == 5 and f.renderDepthMs == 3 and f.renderSkyboxMs == 4)
            assert(f.renderTranslucentMs == 6 and f.renderEffectsMs == 6 and f.renderHudMs == 7)
            assert(f.renderOpaquePasses == 2 and f.renderOpaqueRepeatMs == 2)
            assert(f.renderTranslucentPasses == 2 and f.renderTranslucentRepeatMs == 1)
            assert(f.spriteChecks == 8 and f.spritesDrawn == 3 and f.spriteDrawMs == 2)
            assert(f.systemDrawCalls == 4 and f.systemDrawMs == 3 and f.panelRTMs == 1)
            assert(f.autoSlots == 3 and f.autoCalls == 1 and f.autoMs == 2)
        end
        assert(peak.renderOtherMs == 2 and other.renderOtherMs == 3 and window.renderOtherMs == 5)
        assert(other.renderUnpaired == 3 and not other.renderHudMs and not other.renderOpaqueMs)
        assert(peak.slowestAutoId == metric(r, "auto", "AutoAnims").id and peak.slowestAutoMs == 2)
        assert(not window.slowestAutoId and not window.slowestAutoMs)
        local hud = metric(r, "renderPass", "DrawHUD")
        assert(hud.calls == 1 and hud.maxFrame == 1 and hud.totalMs == 7 and not hud.memory)
        local opaque = metric(r, "renderPass", "DrawOpaqueRenderables")
        assert(opaque.calls == 1 and opaque.maxMs == 3)
        if mode == "alloc" then
            assert(r.allocations.growthKB == 6 and metric(r, "render", "DrawRTOnPanel").memory.growthKB == 1)
            assert(metric(r, "drawPhase", "PostDrawTranslucentRenderables").memory.growthKB == 2)
        end
    end
    MEL.Profiler._warmedClockModels = nil
end
testRenderPasses()

-- A common slot name does not imply a common implementation. Also exercise
-- switching one wagon to the other type during a capture.
local function testSystemAliases()
    local function system(base, size)
        return {_base = base, ClientThink = function() kb = kb + size end}
    end
    local function train(sys)
        return {Systems = {IGLA_CBKI = sys}, GetClass = function() return class end, GetTable = function(self) return self end}
    end
    local a, b = system("IGLA_CBKI1", 1), system("IGLA_CBKI2", 3)
    local first, otherTrain = train(a), train(b)
    local originalA, originalB = a.ClientThink, b.ClientThink
    Metrostroi.SpawnedTrains = {[first] = true, [otherTrain] = true}
    assert(profiler.Start(0, "alloc"))
    render(1)
    a:ClientThink()
    b:ClientThink()
    local swapped = system("IGLA_CBKI2", 3)
    local originalSwap = swapped.ClientThink
    first.Systems.IGLA_CBKI = swapped
    advance(1100)
    hooks.Think()
    swapped:ClientThink()
    render(1)
    local result = profiler.Stop()
    local rows = {}
    for _, row in ipairs(result.metrics) do
        if row.kind == "system" and row.name == "IGLA_CBKI" then rows[row.system] = row end
    end
    assert(rows.IGLA_CBKI1.calls == 1 and rows.IGLA_CBKI1.memory.growthKB == 1)
    assert(rows.IGLA_CBKI2.calls == 2 and rows.IGLA_CBKI2.memory.growthKB == 6)
    assert(a.ClientThink == originalA and b.ClientThink == originalB and swapped.ClientThink == originalSwap)
end
testSystemAliases()

-- A compiled MEL chain, recursive calls, a collection inside a child and
-- one between siblings. Spike attribution cannot escape into the next call.
local function testAlloc()
    local name = "gmod_subway_heap"
    local function pre(w)
        kb = kb + 3
        if w.skip then return false, 0, 12, MEL.Return end
    end
    local function post() kb = kb + 5 end
    MEL.Profiler._injectingRecipe = {ClassName = "allocation_test", Scope = "cl"}
    MEL.InjectIntoClientFunction(name, "Think", pre)
    MEL.InjectIntoClientFunction(name, "Think", post, 1)
    MEL.Profiler._injectingRecipe = nil
    local function tone(_, delta)
        kb = kb + delta
        return nil, false, 42, nil
    end
    local function needle(w)
        kb = kb + 11
        w:SetSoundState(w.drop and -100 or 13)
        kb = kb + 7
    end
    local function system() kb = kb + 17 end
    local function think(w)
        kb = kb + 19
        w.AutoAnims[1](w)
        if w.between then kb = kb - 10 end
        w.Systems.test:ClientThink()
        return false
    end
    local priorities = MEL.FunctionInjectStack[name].Think
    local chain = MEL._BuildInject(think, priorities)
    profiler.RegisterThink(chain, think, priorities)
    local function recursiveDraw(self, depth)
        if depth < 0 then error("draw failure") end
        kb = kb + 2
        if depth > 0 then return self:DrawPost(depth - 1) end
        return nil, false, 42, nil
    end
    local w = {
        Think = chain, GetClass = function() return name end, GetTable = function(self) return self end,
        Systems = {test = {ClientThink = system}}, AutoAnims = {needle}, AutoAnimNames = {"needle"},
        SetSoundState = tone, DrawPost = recursiveDraw
    }
    Metrostroi.SpawnedTrains = {[w] = true}
    ents.FindByClass = function() kb = kb + 6 return {} end
    kb = 2048
    assert(profiler.Start(0, "station"))
    assert(w.SetSoundState == tone)
    profiler.Stop()
    assert(profiler.Start(0, "alloc"))
    local cached = w.SetSoundState
    assert(cached ~= tone and priorities[-1][1] ~= pre)
    render(1)
    assert(w:Think() == false)
    local result = pack(w:DrawPost(2))
    assert(result.n == 4 and result[2] == false and result[3] == 42)
    render(80) -- 19 + 11 + 13 + 7 + 17 + 3 + 5 + 6 = 81
    w.drop = true
    assert(w:Think() == false)
    render(60)
    w.drop, w.between = false, true
    assert(w:Think() == false)
    render(50)
    w.skip = true
    result = pack(w:Think())
    assert(result.n == 3 and result[1] == false and result[2] == 0 and result[3] == 12)
    local success, message = pcall(w.DrawPost, w, -1)
    assert(not success and message:find("draw failure", 1, true))
    result = pack(w:SetSoundState(23))
    assert(result.n == 4 and result[2] == false and result[3] == 42)
    render(30)
    advance(1000)
    hooks.Think()
    render(1)
    -- An invalid reading in a partial final frame must not leak its index.
    kb = math.huge
    w:SetSoundState(1)
    kb = 2048
    w:SetSoundState(25)
    local alloc = profiler.Stop()
    assert(w.Think == chain and w.DrawPost == recursiveDraw and w.AutoAnims[1] == needle and w.SetSoundState == tone)
    assert(w.Systems.test.ClientThink == system and priorities[-1][1] == pre and priorities[1][1] == post)
    local animation = metric(alloc, "auto", "AutoAnims")
    assert(animation.name == "#1 needle" and animation.line and animation.source)
    assert(animation.memory.growthKB == 36 and animation.memory.skippedCalls == 1)
    local sound = metric(alloc, "counter", "SetSoundState")
    assert(sound.calls == 6 and not sound.totalMs and sound.memory.calls == 4 and sound.memory.skippedCalls == 2)
    assert(sound.memory.growthKB == 74 and sound.memory.maxGrowthKB == 25 and not sound.memory.maxGrowthFrame)
    local orig = metric(alloc, "original", "Think").memory
    assert(orig.calls == 1 and orig.skippedCalls == 2 and orig.growthKB == 19)
    assert(metric(alloc, "method", "Think").memory.growthKB == 0)
    local drawing = metric(alloc, "method", "DrawPost").memory
    assert(drawing.calls == 3 and drawing.growthKB == 6 and drawing.maxGrowthKB == 2)
    assert(metric(alloc, "system", "ClientThink").memory.growthKB == 51)
    assert(alloc.recipes[1].recipe == "allocation_test" and alloc.recipes[1].memory.growthKB == 27)
    assert(alloc.recipes[1].memory.calls == 7 and alloc.recipes[1].memory.maxGrowthKB == 5)
    assert(alloc.allocations.growthKB == 213 and alloc.allocations.metricIds[1] == sound.id)
    assert(alloc.worstFrames[2].luaDeltaKB == 81 and alloc.worstFrames[2].measuredGrowthKB == 81)
    assert(alloc.worstFrames[3].luaDeltaKB == -38 and alloc.worstFrames[3].measuredGrowthKB == 25)
    assert(alloc.worstFrames[4].luaDeltaKB == 65 and alloc.worstFrames[4].measuredGrowthKB == 56)
    assert(alloc.samples[2].sampleDeltaKB == 6 and alloc.worstFrames[1].sampleDeltaKB == 6)
    assert(alloc.worstFrames[1].luaDeltaKB == 6 and not alloc.worstFrames[1].measuredGrowthKB)
    local oldReads = reads
    assert(pack(cached(w, 1)).n == 4 and reads == oldReads and sound.memory.growthKB == 74)
    assert(profiler.Start(0, "alloc"))
    hooks.OnReloaded()
    assert(profiler.LastReport.reason == "reload" and not next(hooks))
    assert(w.Think == chain and w.DrawPost == recursiveDraw and w.AutoAnims[1] == needle and w.SetSoundState == tone)
    assert(w.Systems.test.ClientThink == system and priorities[-1][1] == pre and priorities[1][1] == post)
end
testAlloc()

-- The lamp recipe compares ShowHideSmooth with the stock implementation.
-- A probe must preserve the cache path but leave a real override alone.
local function testProfiledLamps()
    local name = "gmod_subway_81-717_mvm"
    local function smooth(w, key, _, color) w.colors[key] = color end
    local readsByWagon = {}
    local function makeWagon(fn)
        local w = {
            ShowHideSmooth = fn, colors = {}, ClientEnts = {},
            GetTable = function(self) return self end, GetClass = function() return name end,
            GetNW2Int = function() return 1 end, GetPackedBool = function(_, key) return key == "SalonLampEnabled1" end,
            GetNW2Vector = function(self)
                readsByWagon[self] = (readsByWagon[self] or 0) + 1
                return Vector(10, 20, 30)
            end,
            Animate = function(_, _, value) return value end
        }
        return w
    end
    function Vector(x, y, z) return {x = x, y = y, z = z} end
    function Color(r, g, b) return {r = r, g = g, b = b} end
    color_white = Color(255, 255, 255)
    function istable(value) return type(value) == "table" end
    MEL.DefineRecipe = function() RECIPE = {} end
    MEL.LogErrorFactory = function() return error end
    MEL.AddToModelPrecacheTable, MEL.NewClientProp, MEL.DeleteClientProp = noop, noop, noop
    MEL.Helpers = {Is717 = function() return true end}
    MEL.EntTables = {gmod_subway_base = {ShowHideSmooth = smooth}}
    MEL.RecipeSpecific = {SalonLampList = {{head = {glow = {count = 3}}}}}
    dofile("lua/recipies/717_customization/salon_lamp_types/cl_salon_lamp_types.lua")
    MEL.GetEntclass = function(ent) return ent.entclass end
    local prototype = {entclass = name}
    RECIPE:Inject(prototype, name)
    local think = MEL._BuildInject(noop, MEL.FunctionInjectStack[name].Think)
    local function custom(w, key, state, color)
        assert(color.r == 10)
        color.r = 0
        smooth(w, key, state, color)
    end
    local stock, modified = makeWagon(smooth), makeWagon(custom)
    stock.Think, modified.Think = think, think
    Metrostroi.SpawnedTrains = {[stock] = true, [modified] = true}
    local glow = "salon_lamps_glow1"
    stock:Think()
    local cached = stock.colors[glow]
    assert(readsByWagon[stock] == 1 and cached.r == 10)
    assert(profiler.Start(0, "alloc"))
    local retainedSmooth = stock.ShowHideSmooth
    assert(retainedSmooth ~= smooth and modified.ShowHideSmooth ~= custom)
    render(1)
    stock:Think()
    stock:Think()
    modified:Think()
    modified:Think()
    render(20)
    local result = profiler.Stop()
    assert(stock.ShowHideSmooth == smooth and modified.ShowHideSmooth == custom)
    assert(readsByWagon[stock] == 3 and stock.colors[glow] == cached, "profiler bypassed the lamp cache")
    assert(readsByWagon[modified] == 6 and modified.colors[glow].r == 0)
    assert(metric(result, "counter", "ShowHideSmooth").calls == 12)
    -- Other addons can cache a forwarding function across captures.
    stock.ShowHideSmooth = retainedSmooth
    stock:Think()
    assert(stock.colors[glow] == cached and readsByWagon[stock] == 4)
    assert(metric(result, "counter", "ShowHideSmooth").calls == 12)
    stock.ShowHideSmooth = smooth
end
testProfiledLamps()
print("Client profiler tests passed")
