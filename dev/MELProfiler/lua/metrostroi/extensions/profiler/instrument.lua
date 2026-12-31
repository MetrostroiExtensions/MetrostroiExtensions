local Instrument = {}
Instrument.__index = Instrument

local methods = {
    Think = "thinkMs", DrawPost = "drawPostMs", CreateCSEnts = "createModelsMs",
    SpawnCSEnt = "spawnMs", RemoveCSEnt = "removeMs", UpdateTextures = "texturesMs"
}
local counters = {"Animate", "SetLightPower", "ShouldDrawClientEnt"}
local allocCounters = {"ShowHide", "ShowHideSmooth", "SetSoundState", "SetPitchVolume", "SetBASSPos"}
local function weakKeys() return setmetatable({}, {__mode = "k"}) end

local function sourceLocation(row, fn)
    if row.source or type(fn) ~= "function" then return end
    local info = debug.getinfo(fn, "S")
    -- Anonymous chunks can contain source code. Only export file locations.
    local path = info.source:gsub("\\", "/"):gsub("^@+", ""):gsub("^.-/lua/", ""):gsub("^lua/", "")
    row.source = path:match("^[%w_%. /%-]+%.lua$") or "[dynamic]"
    row.line = info.linedefined
end

-- Registration is done once while loading recipes. No profiler checks are
-- needed in the dispatcher, even for an already spawned wagon.
-- A client Auto Refresh of the profiler itself does not rebuild MEL's chains.
local owners = MEL.Profiler._owners or weakKeys()
local chains = MEL.Profiler._chains or weakKeys()
MEL.Profiler._owners, MEL.Profiler._chains = owners, chains
-- Some recipes compare a method with its stock implementation. Keep the
-- mapping weak so even a cached pass-through can be recognised after stop.
local counterOriginals = MEL.Profiler._counterOriginals or weakKeys()
MEL.Profiler._counterOriginals = counterOriginals

function Instrument.registerHook(stack, index, recipe)
    if type(recipe) ~= "table" or not recipe.ClassName then return end
    owners[stack] = owners[stack] or {}
    owners[stack][index] = {recipe = recipe.ClassName, scope = recipe.Scope}
end

function Instrument.registerThink(wrapped, original, priorities)
    if wrapped ~= original and not priorities[0] then
        chains[wrapped] = {original = original, priorities = priorities}
    end
end

function Instrument.new(recording, mode)
    return setmetatable({
        recording = recording, full = mode == "full" or mode == "station" or mode == "alloc", classes = {},
        changed = weakKeys(), attached = weakKeys(), autoTables = weakKeys(),
        autoOriginals = weakKeys(), dispatchers = {}
    }, Instrument)
end

-- Some methods come from the entity's prototype. Restore a missing raw
-- field as nil so future changes to the prototype still reach that wagon.
function Instrument:replace(target, key, wrapper)
    local changes = self.changed[target]
    if not changes then
        changes = {}
        self.changed[target] = changes
    end
    changes[key] = {previous = rawget(target, key), wrapper = wrapper}
    rawset(target, key, wrapper)
end

-- The compiled dispatcher uses the existing priority arrays by reference.
-- Keep slots distinct even if a recipe registers the same function twice.
function Instrument:installHooks()
    if not self.full then return end
    for class, functions in pairs(MEL.FunctionInjectStack) do
        for method, priorities in pairs(functions) do
            for priority, stack in pairs(priorities) do
                if priority ~= 0 then
                    for i, fn in ipairs(stack) do
                        local row = self.recording:row("inject", class, method)
                        local owner = owners[stack] and owners[stack][i]
                        if owner then row.recipe, row.scope = owner.recipe, owner.scope end
                        sourceLocation(row, fn)
                        row.priority, row.index = priority, i
                        self:replace(stack, i, self.recording:timed(fn, row, "injectMs"))
                    end
                end
            end
        end
    end
end

function Instrument:metric(kind, class, method, name, system)
    local rows = self.classes[class]
    if not rows then
        rows = {}
        self.classes[class] = rows
    end
    local id = kind .. "/" .. method .. "/" .. (name or "")
    -- Different wagons can use different implementations of the same slot,
    -- e.g. IGLA_CBKI1 and IGLA_CBKI2 under the alias IGLA_CBKI.
    if system then id = id .. "\0" .. system end
    if not rows[id] then
        rows[id] = self.recording:row(kind, class, method, name)
        rows[id].system = system
    end
    return rows[id]
end

function Instrument:wrapThink(class, fn)
    local chain = chains[fn]
    -- Only rebuild a known MEL chain. Respect a third-party replacement.
    if not chain then return fn end
    local wrapped = self.dispatchers[fn]
    if not wrapped then
        local row = self:metric("original", class, "Think")
        local original = self.recording:timed(chain.original, row, "originalThinkMs")
        wrapped = MEL._BuildInject(original, chain.priorities)
        self.dispatchers[fn] = wrapped
    end
    return wrapped
end

function Instrument:attachDetails(wagon, class)
    local anims = wagon.AutoAnims
    if anims and not self.autoTables[anims] then
        self.autoTables[anims] = true
        local row
        for i, fn in ipairs(anims) do
            if not self.autoOriginals[fn] then
                if self.recording.meter then
                    local name = wagon.AutoAnimNames and wagon.AutoAnimNames[i]
                    local label = "#" .. i
                    if type(name) == "string" and #name <= 128 then label = label .. " " .. name end
                    row = self:metric("auto", class, "AutoAnims", label)
                    sourceLocation(row, fn)
                else
                    row = row or self:metric("auto", class, "AutoAnims")
                end
                local wrapper = self.recording:timed(fn, row, "autoMs")
                self.autoOriginals[wrapper] = fn
                anims[i] = wrapper
            end
        end
    end
    for name, system in pairs(wagon.Systems or {}) do
        if type(system) == "table" and not self.changed[system] then
            local method = system.ClientThink
            if type(method) == "function" then
                local base = type(system._base) == "string" and system._base or nil
                local row = self:metric("system", class, "ClientThink", tostring(name), base)
                if self.recording.meter then sourceLocation(row, method) end
                self:replace(system, "ClientThink", self.recording:timed(method, row, "clientThinkMs"))
            end
        end
    end
end

function Instrument:attachCounters(wagon, target, class, names)
    for _, name in ipairs(names) do
        local fn = wagon[name]
        if type(fn) == "function" then
            local row = self:metric("counter", class, name)
            if self.recording.meter then sourceLocation(row, fn) end
            local wrapper = self.recording:counter(fn, row)
            counterOriginals[wrapper] = counterOriginals[fn] or fn
            self:replace(target, name, wrapper)
        end
    end
end

function Instrument:attach(wagon)
    local class = wagon:GetClass()
    local target = wagon:GetTable()
    self.attached[wagon] = class
    for method, field in pairs(methods) do
        local fn = wagon[method]
        if type(fn) == "function" then
            if method == "Think" then fn = self:wrapThink(class, fn) end
            local row = self:metric("method", class, method)
            self:replace(target, method, self.recording:timed(fn, row, field))
        end
    end
    if self.full then
        self:attachCounters(wagon, target, class, counters)
        if self.recording.meter then self:attachCounters(wagon, target, class, allocCounters) end
        self:attachDetails(wagon, class)
    end
    if self.station then self.station:attachTrain(wagon, target, class) end
end

-- New trains can enter the PVS during a capture. The expensive inventory
-- scan and discovery of newly loaded systems run only on sample boundaries.
function Instrument:scan(snapshot)
    local wagons, ready, creating, models, lights, projected, sprites = 0, 0, 0, 0, 0, 0, 0
    local positionHooks, soundProps = 0, 0
    if snapshot then snapshot.classes = {} end
    for wagon in pairs(Metrostroi.SpawnedTrains) do
        if IsValid(wagon) then
            local class = self.attached[wagon]
            if not class then
                self:attach(wagon)
                class = self.attached[wagon]
            elseif snapshot and self.full then
                self:attachDetails(wagon, class)
            end
            if snapshot then
                wagons = wagons + 1
                snapshot.classes[class] = (snapshot.classes[class] or 0) + 1
                if wagon.CreatingCSEnts then
                    creating = creating + 1
                elseif wagon.RenderClientEnts then
                    ready = ready + 1
                end
                for _, model in pairs(wagon.ClientEnts or {}) do
                    if IsValid(model) then
                        models = models + 1
                        if self.station then
                            if type(model.CalcAbsolutePosition) == "function" then positionHooks = positionHooks + 1 end
                            local channels = model.BASSSounds
                            if type(channels) == "table" and next(channels) then soundProps = soundProps + 1 end
                        end
                    end
                end
                for index, light in pairs(wagon.GlowingLights or {}) do
                    if IsValid(light) then
                        lights = lights + 1
                        local config = wagon.LightsOverride and wagon.LightsOverride[index] or wagon.Lights and wagon.Lights[index]
                        if config and config[1] == "headlight" then projected = projected + 1 end
                    end
                end
                for _ in pairs(wagon.Sprites or {}) do sprites = sprites + 1 end
            end
        end
    end
    if snapshot then
        snapshot.wagons, snapshot.ready, snapshot.creating = wagons, ready, creating
        snapshot.models, snapshot.lights, snapshot.projected, snapshot.sprites = models, lights, projected, sprites
        if self.station then snapshot.propPositionHooks, snapshot.propsWithSounds = positionHooks, soundProps end
    end
end

function Instrument:restore()
    for target, changes in pairs(self.changed) do
        for key, change in pairs(changes) do
            if rawget(target, key) == change.wrapper then rawset(target, key, change.previous) end
        end
    end
    local function restoreAnims(anims)
        if not anims then return end
        for i, fn in pairs(anims) do
            local original = self.autoOriginals[fn]
            if original then anims[i] = original end
        end
    end
    for anims in pairs(self.autoTables) do restoreAnims(anims) end
    -- New entities may have copied class tables since our last scan.
    if self.full and Metrostroi and Metrostroi.SpawnedTrains then
        for wagon in pairs(Metrostroi.SpawnedTrains) do
            if IsValid(wagon) then
                restoreAnims(wagon.AutoAnims)
                if self.station then self.station:restoreBase(wagon.BaseClass) end
            end
        end
    end
    -- A cached reference to a model constructor must not retain the session.
    if self.station then self.station.instrument, self.station.recording = nil, nil end
end

return Instrument
