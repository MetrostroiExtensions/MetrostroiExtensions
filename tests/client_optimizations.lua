-- Local GMod server, real GLua compiler and vectors, isolated client and server tables.
-- lua_run RunString(file.Read("addons/MetrostroiExtensions/tests/client_optimizations.lua", "GAME"))
local function noop() end
local function valid(obj) return obj and not obj.removed end
local function stock() error("unexpected call to the original method") end
local function custom() end
local function trainThink(self) self.BaseClass.Think(self) end
local function instance(class)
    local object = table.Copy(class)
    object.BaseClass = table.Copy(class)
    object.Think, object.ShouldDrawClientEnt = trainThink, custom
    object.GetClass = function() return "gmod_subway_81-717_mvm" end
    object.RemoveCSEnts, object.ClearButtons = noop, noop
    return object
end

local function load(server, workshop, profiler)
    local base = {
        Think = stock, Initialize = stock, OnRemove = stock, CreateCSEnts = stock, DestroySound = stock,
        PlayOnce = stock, SpawnCSEnt = stock, ShouldDrawClientEnt = stock, CalcAbsolutePosition = stock,
        ShowHideSmooth = stock, SetSoundState = stock
    }
    local platform = {Think = stock, PopulatePlatform = stock}
    local wagon, existing, modified = instance(base), table.Copy(platform), {Think = custom}
    local classes = {gmod_subway_base = {t = base}, gmod_track_platform = {t = platform}}
    local hooks, sent, commands, settings = {}, {}, {}, {metrostroi_renderdistance = 100}
    local function convar(name, default)
        if settings[name] == nil then settings[name] = tonumber(default) or 0 end
        local function read()
            if name == "metrostroi_ext_lazy_prop_sounds" then settings.lazyReads = (settings.lazyReads or 0) + 1 end
            return settings[name]
        end
        return {GetBool = function() return read() ~= 0 end, GetFloat = read, GetInt = read}
    end
    local mel = {
        GetSpawner = noop, _LoadHelpers = noop, _OverrideAnimate = noop, _OverrideSetLightPower = noop,
        _OverrideHidePanel = noop, _OverrideShowHide = noop, _ResetClientPropVisibility = noop,
        _RefreshClientPropVisibility = noop, _reloadButtonMapProps = noop, ClientPropHideRules = {},
        ClientPropsToReload = {}, ModelPrecacheTable = {}, RandomFields = {},
        Language = {Install = noop, RefreshTrains = noop}
    }
    local apply, reload
    local env = setmetatable({
        SERVER = server, CLIENT = not server, TURBOSTROI = false, Turbostroi = false,
        MetrostroiExtensionsLib = mel, MetrostroiStarted = true,
        Metrostroi = {Version = workshop and 1537278077 or 1781664363, BaseSystems = {},
            SpawnedTrains = {[wagon] = true}, GenerateClientProps = noop, Skins = {train = {}, cab = {}, pass = {}}},
        CreateClientConVar = convar, CreateConVar = convar, GetConVar = convar, ConVarExists = noop,
        cvars = {AddChangeCallback = noop}, concommand = {Add = function(name, fn) commands[name] = fn end},
        MsgC = noop, ErrorNoHaltWithStack = error,
        hook = {
            Add = function(_, id, fn) hooks[id] = assert(fn) end,
            Remove = function(_, id) hooks[id] = nil end
        },
        AddCSLuaFile = function(path) if path then sent[path] = true end end,
        net = {Receive = function(_, fn) reload = fn end}, util = {AddNetworkString = noop},
        timer = {Simple = function(_, fn) apply = fn end},
        IsValid = valid, IsValidEnt = valid, IsValidSndCh = valid,
        scripted_ents = {GetList = function() return classes end, GetStored = function(key) return classes[key] end,
            Register = noop},
        ents = {
            GetAll = function() return {} end,
            Iterator = function() return ipairs({}) end,
            FindByClass = function(class) assert(class == "gmod_track_platform") return {existing, modified} end
        },
        file = {
            Exists = function() return false end,
            Find = function(pattern)
                if pattern == "metrostroi/extensions/*.lua" then
                    local files = {"backports.lua", "function_inject.lua", "recipe_dependencies.lua"}
                    if profiler then files[#files + 1] = "profiler.lua" end
                    return files
                end
                assert(pattern == "recipies/*")
                return {"base_backport.lua", "platform_backport.lua", "sh_marker.lua"}, {}
            end
        }
    }, {__index = _G})
    env._G = env
    if workshop then env.IsValidEnt, env.IsValidSndCh = false, false end
    function env.include(path)
        if path == "recipies/sh_marker.lua" then
            mel.DefineRecipe("marker", "gmod_subway_base")
            function env.RECIPE:Inject(ent) self.smooth = ent.ShowHideSmooth end
            return
        end
        if path == "recipies/base_backport.lua" then path = "recipies/default_fixes/beta_backport/base_backport.lua" end
        if path == "recipies/platform_backport.lua" then path = "recipies/default_fixes/beta_backport/platform/platform_backport.lua" end
        return setfenv(assert(CompileFile(path), path), env)()
    end
    env.include("metrostroi/sh_extensions_lib.lua")
    hooks.MetrostroiExtensionsLibInject()
    if profiler and not server then
        assert(mel.Profiler and commands.mel_profile and commands.mel_profile == commands.metrostroi_ext_profile)
        assert(not hooks["MEL.ClientProfiler"])
    else
        assert(not mel.Profiler and not commands.mel_profile and not commands.metrostroi_ext_profile)
    end
    if server then
        assert(not workshop and not apply and base.Think == stock and platform.Think == stock)
        for _, name in ipairs({"platform_client", "platform_population", "wagon_client", "wagon_methods"}) do
            assert(sent["metrostroi/extensions/backports/" .. name .. ".lua"], name)
        end
        for _, name in ipairs({"profiler", "profiler/memory", "profiler/recording", "profiler/instrument", "profiler/render", "profiler/station"}) do
            assert(sent["metrostroi/extensions/" .. name .. ".lua"] == profiler, name)
        end
        assert(not hooks.metrostroi_base_draw and not settings.metrostroi_ext_lazy_prop_sounds)
        return
    end
    local function check()
        assert(base.Think ~= stock and base.ShowHideSmooth ~= stock and base.SpawnCSEnt ~= stock)
        assert(base.ShouldDrawClientEnt ~= stock and base.CalcAbsolutePosition ~= stock and base.PlayOnce ~= stock)
        assert(platform.Think ~= stock and platform.PopulatePlatform == stock and hooks.metrostroi_base_draw)
        if workshop then
            assert(base.Initialize ~= stock and hooks.Metrostroi_TrainView_EXT)
        else
            assert(base.Initialize == stock and base.OnRemove == stock and base.CreateCSEnts == stock)
            assert(base.DestroySound == stock and base.SetSoundState == stock)
            assert(not hooks.Metrostroi_TrainView_EXT and not hooks.MetrostroiStarted)
            assert(wagon.Think == trainThink and wagon.BaseClass.Think == base.Think)
            assert(wagon.ShouldDrawClientEnt == custom and wagon.BaseClass.ShouldDrawClientEnt == base.ShouldDrawClientEnt)
            assert(wagon.PlayOnce == base.PlayOnce and wagon.CalcAbsolutePosition == base.CalcAbsolutePosition)
            assert(existing.Think == platform.Think and modified.Think == custom)
        end
    end
    -- Before the one-second timer, platforms must already share the budget.
    check()
    assert(settings.metrostroi_ext_platform_budget_ms == 3.5 and settings.metrostroi_ext_lazy_prop_sounds == 1)
    apply()
    check()
    assert(mel.Recipes.gmod_subway_base_marker.sh.smooth == base.ShowHideSmooth)
    local previousCreate = base.CreateCSEnts
    reload()
    check()
    assert(mel.Recipes.gmod_subway_base_marker.sh.smooth == base.ShowHideSmooth)
    if workshop then
        -- Existing wagons keep the old method when the Think hook is replaced.
        local clock, now = env.SysTime, 0
        env.SysTime = function() return now end
        settings.metrostroi_softdrawmultipier = 100
        local train = {ClientProps = {a = {}, b = {}, c = {}, d = {}}, ClientEnts = {}}
        function train:SpawnCSEnt(key)
            self.ClientEnts[key] = {}
            return true
        end
        hooks.SpawnElasped()
        now = 0.1
        assert(not previousCreate(train) and table.Count(train.ClientEnts) == 2)
        hooks.SpawnElasped()
        now = 0.2
        assert(previousCreate(train) and table.Count(train.ClientEnts) == 4)
        env.SysTime = clock
    end
    return env, base, platform, hooks, settings
end

local function testPlatform(env, class, settings)
    local frame, now, observed = 0, 0, 0
    env.FrameNumber = function() return frame end
    env.SysTime = function() return now end
    env.MEL.Profiler = {_observePlatform = function() observed = observed + 1 end}
    local function new()
        local sound = {IsPlaying = function() return false end}
        local p = {
            PassengerSounds = sound, NonPassengerSounds = sound, CleanupModels = {},
            GetNW2Bool = noop, GetNW2Float = function() return 1 end, GetNW2Int = function() return 0 end,
            GetPos = function() return Vector(10, 0, 0) end,
            GetNW2Vector = function(_, k) return Vector(k == "PlatformStart" and 0 or 20, 0, 0) end,
            PoolSize = function() return 64 end
        }
        function p:IsDormant() return self.asleep end
        function p:OnRemove() self.cleared = (self.cleared or 0) + 1 self.Pool = nil end
        function p:PopulatePlatform(a, b, center)
            assert(a.x == 0 and b.x == 20 and center.x == 10)
            self.Pool = self.Pool or {}
            for _ = 1, 32 do self.Pool[#self.Pool + 1] = true end
            now = now + 0.006
        end
        return setmetatable(p, {__index = class})
    end
    local a, b, c = new(), new(), new()
    a:Think() b:Think() c:Think()
    assert(observed == 3 and not a.Pool and not b.Pool and not c.Pool)
    frame, c.asleep = 1, true
    a:Think() b:Think() c:Think()
    assert(#a.Pool == 32 and not b.Pool and c.cleared == 1)
    frame = 2
    a:Think() b:Think() c:Think()
    assert(#a.Pool == 32 and #b.Pool == 32 and c.cleared == 1)
    settings.metrostroi_ext_platform_budget_ms = 0
    frame = 3
    a:Think() b:Think()
    assert(#a.Pool == 64 and #b.Pool == 64)
end

local function testWagon(env, base, hooks, settings, workshop)
    local reads, rays, phases, checks = 0, 0, {}, 0
    local player = {GetPos = function() reads = reads + 1 return vector_origin end}
    env.LocalPlayer = function() return player end
    env.RealTime = function() return 1 end
    env.util.TraceLine = function(query)
        rays = rays + 1
        assert(query.output and not query.output.Hit)
        return query.output
    end
    env.MEL.Profiler = {_basePhase = function(key) if key then phases[key] = (phases[key] or 0) + 1 end end}
    local seat = {SetRenderMode = noop, AddEffects = noop, RemoveEffects = noop}
    if workshop then seat.DrawShadow, seat.SetNoDraw = noop, noop end
    local function readNumber(_, key)
        if key == "Accel" then return workshop and 0.25 or 5 end
        assert(key == "PassengerCount")
        return 0
    end
    local w = {
        FirstTick = true, RenderClientEnts = true, ClientPropsInitialized = true, PrevTime = 0.99,
        ShouldRenderClientEnts = function() return true end, GetWagonNumber = noop, GetNW2String = noop,
        GetNW2Int = function(self, key)
            if key == "seats" then return 1 end
            assert(not workshop, key)
            return readNumber(self, key)
        end,
        GetNW2Float = function(self, key) assert(workshop, key) return readNumber(self, key) end,
        GetNW2Entity = function() return seat end, GetNW2Bool = noop, SetLOD = noop,
        Animate = function(_, name, value) assert(name == "accel" and value == 0.625) return value end,
        Systems = {{ClientThink = function() checks = checks + 1 end, ClientDraw = noop}},
        OBBMins = function() return Vector(-400, -70, -5) end, OBBMaxs = function() return Vector(400, 70, 90) end,
        LocalToWorld = function(_, v) return v end, LocalToWorldAngles = function(_, a) return a end,
        TunnelCoeff = 0, StreetCoeff = 0, Sounds = {loop = {}, isloop = {}}, SoundPositions = {}, HiddenLamps = {},
        ClientProps = {near = {pos = Vector(75, 0, 0)}, far = {pos = Vector(101, 0, 0)}},
        ClientEnts = {near = {SetLOD = noop}}, ButtonMap = {panel = {pos = Vector(150, 0, 0), hide = 1}},
        Hidden = {anim = {}, override = {}}, HiddenPanelsDistance = {}, SmoothHide = {dark = 0}, Anims = {},
        AutoAnims = {function() checks = checks + 1 end, stock}, AutoAnimNames = {"near", "off"},
        PassengerEnts = {{Remove = noop}}, PassengerPositions = {vector_origin}, LeftDoorPositions = {}, RightDoorPositions = {},
        CustomThinks = {test = function() checks = checks + 1 end},
        IsDormant = noop, CanDrawThings = function() return true end
    }
    setmetatable(w, {__index = base})
    w.Hidden.off = true
    settings.metrostroi_disableseatshadows = 1
    w:Think()
    assert(w.HeadAcceleration == 3.75 and #w.PassengerEnts == 0 and #w.PassengerPositions == 0)
    assert(reads == 1 and rays == 5 and w.HiddenPanelsDistance.panel and w.SoundTraceI == 1 and checks == 3)
    for _, key in ipairs({"Setup", "Systems", "Sounds", "SoundTrace", "Input", "Visibility", "Anims", "Lights", "Passengers", "Custom"}) do
        assert(phases["base" .. key .. "Ms"] == 1, key)
    end
    assert(w:ShowHideSmooth("dark", 0) == 0)
    local light = {SetPos = function(self, pos) self.pos = pos end, SetAngles = noop}
    w.GlowingLights = {lamp = light}
    w.Lights = {lamp = {"headlight", Vector(1, 0, 0), angle_zero}}
    w.LightsOverride = {lamp = {"headlight", Vector(2, 0, 0), angle_zero}}
    w:CalcAbsolutePosition(vector_origin, angle_zero)
    assert(light.pos.x == (workshop and 2 or 1) and phases.wagonPositionMs == 1)
    w.Sprites, w.LightBrightness = {lamp = true}, {lamp = 0.5}
    w.LightsOverride.lamp = {"glow", vector_origin, angle_zero, Color(200, 80, 60), scale = 1, mat = true}
    env.Metrostroi.SpawnedTrains = {[w] = true}
    env.cam = {IgnoreZ = noop}
    env.util.PixelVisible = function() return 1 end
    env.render = {SetMaterial = noop, DrawSprite = function(_, width, height, color)
        assert(width == 128 and height == 128 and color.r == 100)
        checks = checks + 1
    end}
    hooks.metrostroi_base_draw(false, false)
    assert(checks == 4 and phases.spriteDrawMs == 1 and phases.systemDrawMs == 1)
    return w
end

local function testPropAudio(env, w, settings, workshop)
    local finish, released, moved = nil, 0, 0
    env.GMOD_CHANNEL_STOPPED = 0
    env.ClientsideModel = function()
        return {
            GetPos = function() return vector_origin end, LocalToWorldAngles = w.LocalToWorldAngles,
            SetParent = noop, SetPos = noop, SetAngles = noop, SetLOD = noop, SetSkin = noop,
            GetMaterials = noop, SetColor = noop, SetNextClientThink = noop
        }
    end
    env.sound = {PlayFile = function(_, _, callback) finish = callback end}
    w.ShowHide = noop
    w.DestroySound = function() released = released + 1 end
    w.ClientSounds = {button = {{"toggle", function() return "click" end, 1, 1, nil, nil, angle_zero}}}
    w.SoundNames = {click = "switch.wav"}
    w.ClientProps.toggle = {model = "switch.mdl", pos = vector_origin, ang = angle_zero}
    assert(w:SpawnCSEnt("toggle", true))
    local prop = w.ClientEnts.toggle
    assert(not prop.CalcAbsolutePosition)
    if not workshop then assert(prop.Name == "toggle" and not prop.Think) end
    -- Unmapped controls must neither start an audio request nor flood the console.
    env.print, env.ErrorNoHalt = error, error
    w.ClientSounds.unknown = {{"toggle", function() return "unmapped" end}}
    w:PlayOnce(nil)
    w:PlayOnce("unknown")
    assert(not finish)
    env.print, env.ErrorNoHalt = nil, nil
    local active, stopped = 1, 0
    local function channel()
        local sound = {state = active, SetPlaybackRate = noop, SetVolume = noop}
        function sound:GetState() return self.state end
        function sound:SetPos() moved = moved + 1 end
        function sound:Play() assert(prop.CalcAbsolutePosition, "position callback installed too late") end
        return sound
    end
    w:PlayOnce("button")
    assert(finish and not prop.CalcAbsolutePosition)
    local a, b = channel(), channel()
    finish(a)
    prop:CalcAbsolutePosition(vector_origin, angle_zero)
    assert(moved == 2 and released == 0)
    prop.BASSSounds[2] = b
    a.state, b.state = stopped, stopped
    if workshop then prop:Think() else prop:CalcAbsolutePosition(vector_origin, angle_zero) end
    assert(released == 2 and not next(prop.BASSSounds) and not prop.CalcAbsolutePosition)
    local function scan()
        if workshop then return prop:Think() end
        w.LastCheck, w.GlowingLights = nil, nil
        w:Think()
    end
    settings.metrostroi_ext_lazy_prop_sounds = 0
    scan()
    assert(prop.CalcAbsolutePosition)
    settings.metrostroi_ext_lazy_prop_sounds = 1
    scan()
    assert(not prop.CalcAbsolutePosition)
    prop.BASSSounds[1] = channel()
    scan()
    assert(prop.CalcAbsolutePosition)
    prop.CalcAbsolutePosition = custom
    w:PlayOnce("button")
    finish(channel())
    scan()
    assert(prop.CalcAbsolutePosition == custom)
end

local function testVisibility(w, settings, workshop)
    local function model()
        return {BASSSounds = {}, SetLOD = noop, Remove = function(self) self.removed = true end}
    end
    local always, close, far = model(), model(), model()
    w.ClientProps = {
        always = {pos = vector_origin, nohide = true, lamps = {1}},
        close = {pos = vector_origin},
        far = {pos = Vector(200, 0, 0), lamps = {2}}
    }
    w.ClientEnts = {always = always, close = close, far = far}
    w.SetLightPower = function(_, _, on) assert(not on) end
    w.Hidden.always, w.LastCheck, w.GlowingLights = true, nil, nil
    settings.lazyReads = 0
    w:Think()
    assert(settings.lazyReads == (workshop and 0 or 1))
    assert(not close.removed and far.removed and w.HiddenLamps[2])
    assert((always.removed == true) == workshop and (w.HiddenLamps[1] == true) == workshop)
    -- In screenshot mode Git keeps existing models. Workshop still
    -- removes anything explicitly hidden by the train.
    settings.metrostroi_screenshotmode = 1
    w.ClientProps.always, w.ClientProps.far = nil, nil
    w.Hidden.anim.close, w.LastCheck = true, nil
    w:Think()
    assert((close.removed == true) == workshop)
end

load(true, false)
-- Also verify MEL's module discovery and reload with the optional addon mounted.
if file.Exists("metrostroi/extensions/profiler.lua", "LUA") then
    load(true, false, true)
    load(false, false, true)
    load(false, true, true)
end
for _, workshop in ipairs({false, true}) do
    local env, base, platform, hooks, settings = load(false, workshop)
    testPlatform(env, platform, settings)
    local wagon = testWagon(env, base, hooks, settings, workshop)
    testPropAudio(env, wagon, settings, workshop)
    testVisibility(wagon, settings, workshop)
end
print("Git and Workshop client optimization tests passed")
