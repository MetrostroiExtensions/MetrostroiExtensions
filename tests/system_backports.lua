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
    Color = function(r, g, b, a)
        return {r, g, b, a or 255, r = r, g = g, b = b, a = a or 255}
    end
    ColorAlpha = function(col, alpha) return Color(col.r, col.g, col.b, alpha) end
    surface = {CreateFont = function() end}
    math.Rand = function(a, b) return (a + b) / 2 end
    Format = string.format
    IsValid = function(obj) return obj ~= nil end
    for _, name in ipairs({"81_714_electric", "81_717_electric", "81_717_panel", "81_717_pneumatic",
        "81_718_route_number", "81_71_asnp", "81_71_rri", "81_720_electric", "bpsn",
        "igla_cbki1", "igla_cbki2", "yar_13b", "yar_27"}) do
        dofile(root .. "/metrostroi/systems/sys_" .. name .. ".lua")
    end
    local displays, originalCalls = {}, {}
    for _, name in ipairs({"81_71_ASNP", "IGLA_CBKI1", "IGLA_CBKI2"}) do
        local system = Metrostroi.BaseSystems[name]
        if CLIENT and not workshop then
            local printText = assert(system.PrintText)
            function system:PrintText(...)
                originalCalls[name] = (originalCalls[name] or 0) + 1
                return printText(self, ...)
            end
        end
        local original = {}
        for key, value in pairs(system) do original[key] = value end
        displays[name] = original
    end
    MEL = {RecipeSpecific = {}}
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
    if not workshop then
        for name, original in pairs(displays) do
            for key, fn in pairs(original) do
                -- The existing CBKI2 server initializer also runs on Git.
                if CLIENT and key == "PrintText" then
                    assert(systems[name][key] ~= fn, name .. " text optimization missing")
                elseif not (SERVER and name == "IGLA_CBKI2" and key == "Initialize") then
                    assert(systems[name][key] == fn, name .. "." .. key .. " replaced on Git")
                end
            end
        end
    end
    if CLIENT and workshop then
        assert(contains(instance("81_717_Panel"):Outputs(), "IST"))
        assert(contains(instance("81_717_Pneumatic"):Outputs(), "WorkingChamberPressure"))
        assert(contains(instance("YAR_27"):Inputs(), "NoRKTT"))
    end
    if CLIENT then
        local cells = {}
        color_black, TEXT_ALIGN_CENTER = Color(0, 0, 0, 255), 1
        draw = {SimpleText = function(ch, font, x, y, ink, horizontal, vertical)
            assert(horizontal == TEXT_ALIGN_CENTER and vertical == TEXT_ALIGN_CENTER)
            cells[#cells + 1] = {ch, font, x, y, ink}
        end}
        local asnp, igla = instance("81_71_ASNP"), instance("IGLA_CBKI2")
        asnp:PrintText(0, 1, "AБ №🚇")
        assert(#cells == 5 and cells[2][1] == "Б" and cells[5][1] == "🚇")
        assert(cells[5][2] == "Metrostroi_ASNP" and cells[5][3] == 107.5 and cells[5][4] == 80)
        assert(cells[5][5] == color_black)
        cells = {}
        asnp:PrintText(0, 0, "II", true)
        assert(#cells == 4 and cells[2][1] == "I" and cells[4][1] == "I")
        assert(cells[2][3] == 0.8 * 20.5 + 5 and cells[4][3] == 1.2 * 20.5 + 5)
        cells = {}
        igla:PrintText(2, "Я🚇", true)
        assert(#cells == 4 and cells[1][1] == string.char(127) and cells[1][5] == color_black)
        assert(cells[2][1] == "Я" and cells[2][3] == 90 and cells[4][1] == "🚇")
        assert(cells[4][2] == "Metrostroi_ILGAo" and cells[4][3] == 120 and cells[4][4] == 42)
        assert(table.concat(cells[4][5], ",") == "140,190,0,150")
        cells = {}
        igla:PrintText(0, "I")
        assert(#cells == 1 and cells[1][1] == "I" and table.concat(cells[1][5], ",") == "0,0,0,255")
        local white = instance("IGLA_CBKI1")
        local ink = Color(20, 40, 60, 75)
        cells = {}
        white:PrintText(2, 1, "Я🚇", ink)
        assert(#cells == 4 and cells[1][1] == "Я" and cells[4][1] == "🚇")
        assert(cells[1][2] == "MetrostroiSubway_IGLAb" and cells[1][3] == 67 and cells[1][4] == 74)
        assert(cells[1][5].r == 20 and cells[1][5].a == 6 and cells[3][5] == cells[1][5])
        assert(cells[4][2] == "MetrostroiSubway_IGLA" and cells[4][3] == 92 and cells[4][4] == 73 and cells[4][5] == ink)
        cells = {}
        white:PrintText(0, 0, "██", Color(60, 160, 140, 1))
        assert(#cells == 2 and cells[1][2] == "MetrostroiSubway_IGLA" and cells[1][4] == 30)
        cells = {}
        white:PrintText(0, 0, "А", Color(60, 160, 140, 75))
        white:PrintText(0, 1, "Б", Color(60, 160, 140, 75))
        assert(#cells == 4 and cells[1][5] == cells[3][5] and cells[1][5].a == 6)
        -- Other train classes must still dispatch to each original printer.
        if not workshop then
            assert(not next(originalCalls))
            local getClass = train.GetClass
            train.GetClass = function() return "gmod_subway_81-720" end
            asnp:PrintText(0, 0, "A")
            white:PrintText(0, 0, "Б", ink)
            igla:PrintText(0, "В")
            train.GetClass = getClass
            for name in pairs(displays) do assert(originalCalls[name] == 1, name) end
        end

        local stock = displays["81_71_ASNP"].ClientThink
        assert(asnp.ClientThink == stock, "standalone MEL must keep the stock ASNP panel")

        -- MetroPack hides ASNPScreen and draws the same texture on a selectable panel.
        MEL.FunctionInjectStack = {}
        MEL.RecipeSpecific.InformatorList = {
            {name = "RRI"},
            {name = "PNM6-04", screen_buttonmap = "informator_PNM6-04_screen"},
            {name = "PNM4", screen_buttonmap = "informator_PNM4_screen"},
        }
        dofile(recipes .. "sh_717_asnp.lua")
        RECIPE:InjectSystem()
        local updates = MEL.FunctionInjectStack.sys_81_71_ASNP.ClientThink
        asnp.ClientThink = updates and MEL._BuildInject(stock, updates) or stock
        local now, draws, clears = 0, 0, 0
        local function noop() end
        CurTime = function() return now end
        train.ASNP = {}
        function train:GetNW2Int(key, default)
            assert(key == "InfomatorType")
            return self.selection or default
        end
        function train:ShouldDrawPanel(panel) return panel == self.visible end
        render = {
            PushRenderTarget = function(target) assert(target == train.ASNP) end,
            Clear = function() clears = clears + 1 end,
            PopRenderTarget = noop,
        }
        cam = {Start2D = noop, End2D = noop}
        function asnp:ASNPScreen(wagon)
            assert(wagon == train)
            draws = draws + 1
        end
        train.selection, train.visible = 2, "informator_PNM6-04_screen"
        asnp:ClientThink()
        asnp:ClientThink()
        assert(draws == 1 and clears == 1, "visible PNM6-04 must update even with ASNPScreen hidden")
        now, train.selection = 1, 3
        asnp:ClientThink()
        assert(draws == 1, "hidden replacement panel")
        train.visible = "informator_PNM4_screen"
        asnp:ClientThink()
        assert(draws == 2 and clears == 1, "display must follow a changed informator")
        now, train.selection = 2, 1
        asnp:ClientThink()
        assert(draws == 2, "RRI has no ASNP display")
        train.selection = 3
        function train:GetClass() return "gmod_subway_81-720" end
        asnp:ClientThink()
        assert(draws == 2, "another train must use its stock panel")
        train.visible = "ASNPScreen"
        asnp:ClientThink()
        assert(draws == 3, "stock ASNP must still refresh on another train")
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
