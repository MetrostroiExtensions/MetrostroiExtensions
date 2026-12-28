-- Run from MEL with a Metrostroi lua directory and "workshop" or "git".
local root, version = ...
assert(root and (version == "workshop" or version == "git"))
local workshop = version == "workshop"
local recipes = "lua/recipies/default_fixes/beta_backport/systems/"
local function contains(list, item)
    local count = 0
    for _, name in ipairs(list) do if name == item then count = count + 1 end end
    return count == 1
end

for _, realm in ipairs({"server", "client", "worker"}) do
    SERVER, CLIENT, TURBOSTROI = realm == "server", realm == "client", realm == "worker"
    Metrostroi = {BaseSystems = {}, Version = workshop and 1537278077 or 1781664363}
    function Metrostroi.DefineSystem(name)
        TRAIN_SYSTEM = {}
        Metrostroi.BaseSystems[name] = TRAIN_SYSTEM
    end
    Color = function(...) return {...} end
    surface = {CreateFont = function() end}
    math.Rand = function(a,b) return (a+b)/2 end
    Format = string.format
    IsValid = function(obj) return obj ~= nil end
    for _, name in ipairs({"81_714_electric", "81_717_electric", "81_717_panel", "81_717_pneumatic",
        "81_718_route_number", "81_71_asnp", "81_71_rri", "81_720_electric", "bpsn",
        "igla_cbki1", "igla_cbki2", "yar_13b", "yar_27"}) do
        dofile(root .. "/metrostroi/systems/sys_" .. name .. ".lua")
    end
    MEL = {}
    dofile("lua/metrostroi/extensions/function_inject.lua")
    if TURBOSTROI then
        LoadSystems = {{"Panel", "81_717_Panel"}, {"YAR_13B", "YAR_13B"}}
        Initialize = function() end
        dofile("lua/metrostroi/extensions/turbostroi/bootstrap.lua")
    else
        function MEL.DefineRecipe() RECIPE = {} end
    end
    MEL._LogError = error
    for _, file in ipairs({"cl_mvm_ports","ts_714_circuits","ts_717_circuits","ts_720_circuits","ts_mvm_relays",
        "ts_717_asnp","ts_mvm_panel","ts_mvm_pneumatic","sv_mvm_pneumatic","sh_717_asnp",
        "sh_718_route_number","sh_718_rri","sh_igla_cbki1","sh_igla_cbki2"}) do
        local scope = file:sub(1,2)
        if (SERVER and scope ~= "cl") or (CLIENT and (scope == "sh" or scope == "cl")) or (TURBOSTROI and scope == "ts") then
            dofile(recipes .. file .. ".lua")
            if RECIPE.BackportPriority and not workshop then
                if TURBOSTROI then MEL.SystemRecipes[RECIPE.ClassName] = nil end
            elseif not TURBOSTROI then
                RECIPE:InjectSystem()
            end
        end
    end
    local systems = Metrostroi.BaseSystems
    if TURBOSTROI then Initialize() end
    for key, methods in pairs(MEL.FunctionInjectStack) do
        local system = assert(systems[key:sub(5)], key)
        for method, priorities in pairs(methods) do
            assert(type(system[method]) == "function", key .. "." .. method)
            if not TURBOSTROI then system[method] = MEL._BuildInject(system[method], priorities) end
        end
    end

    local train = {CabFusesCapOpen = {}, Electric = {IRT2 = 1}, Pneumatic = {WeightLoadRatio = 0}, RUTavt = 1}
    function train:GetClass() return "gmod_subway_81-717_mvm" end
    function train:LoadSystem(name)
        assert(name ~= "CabFusesCapOpen")
        self[name] = {Value = 0, TriggerInput = function(relay, _, value) relay.Value = value end}
    end
    local function instance(name)
        return setmetatable({Train = train}, {__index = systems[name]})
    end
    if CLIENT and workshop then
        assert(contains(instance("81_717_Panel"):Outputs(), "IST"))
        assert(contains(instance("81_717_Pneumatic"):Outputs(), "WorkingChamberPressure"))
        assert(contains(instance("YAR_27"):Inputs(), "NoRKTT"))
    end
    if not CLIENT then
        local panel = instance("81_717_Panel")
        panel:Initialize()
        assert(train.VA and train.C1 and train.VKST and train.UESPM_Call)
        for _, name in ipairs({"LEKK","OneFreq","IST"}) do assert(contains(panel:Outputs(), name), name) end
        local air = instance("81_717_Pneumatic")
        air:Initialize()
        assert(train.AutostopValve and air.WorkingChamberPressure ~= nil)
        assert(contains(air:Outputs(), "WorkingChamberPressure"))
        if workshop then
            local asnp = instance("81_71_ASNP")
            asnp:Initialize()
            assert(train.R_ASNPPath and contains(asnp.TriggerNames, "R_Radio"))
            local protection = instance("YAR_13B")
            protection:Initialize()
            function train:ReadTrainWire(id) assert(id == 17) return self.wire end
            train.wire = 1
            train.RPvozvrat:TriggerInput("Close", true)
            assert(train.RPvozvrat.Value == false)
            train.wire = 0
            train.RPvozvrat:TriggerInput("Close", true)
            assert(train.RPvozvrat.Value == true)
            local yar = instance("YAR_27")
            yar:Initialize("MSK")
            assert(contains(yar:Inputs(), "NoRKTT"))
            yar:Think()
            assert(train.RT2r.Value == 1)
            yar:TriggerInput("NoRKTT", 1)
            assert(yar.NoRKTT)
            local power = instance("BPSN")
            power.X2 = {[3] = 1}
            power:Think()
            assert(power.Active == 0)
            local electric = instance("81_717_Electric")
            assert(contains(electric:Inputs(), "OldFLARS"))
            if TURBOSTROI then MEL.TrainSystems.YAR_13B = "YAR_13B_SPB" end
            function train:GetClass() return "gmod_subway_81-717_lvz" end
            assert(not contains(electric:Inputs(), "OldFLARS"))
        end
    end
    if workshop and not TURBOSTROI then
        function train:GetClass() return "gmod_subway_81-718" end
        local route = instance("81_718_RouteNumber")
        if SERVER then
            train.Owner = {GetInfo = function() return "7" end}
            function train:SetNW2String(key, value) self[key] = value end
            route:Initialize(2)
            assert(train.RouteNumber == "070")
        else
            local function digit()
                return {SetSkin = function(self, value) self.skin = value end}
            end
            train.ClientEnts = {route1 = digit(), route2 = digit()}
            function train:GetNW2String() return "070" end
            route:ClientThink()
            assert(train.ClientEnts.route1.skin == 0 and train.ClientEnts.route2.skin == 7)
        end
    end
    print(version, realm, "OK")
end
