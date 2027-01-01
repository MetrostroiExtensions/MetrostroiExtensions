-- Run from MEL with Lua 5.1+. Pass "metro" to exercise the sibling addons too.
local core = "lua/metrostroi/extensions/function_inject.lua"
local bootstrap = "lua/metrostroi/extensions/turbostroi/bootstrap.lua"
local function recipeZ()
    MEL.DefineRecipe("z", {"test"})
    MEL.Requires("a", {OnMissing = "skip"})
    function RECIPE:InjectSystem()
        MEL.InjectIntoSystemFunction("Test", "Think", function(sys)
            sys.trace = sys.trace .. "z"
        end)
    end
end
local function recipeA()
    MEL.DefineRecipe("a", "test")
    function RECIPE:InjectSystem()
        assert(self.ClassName == "test_a")
        MEL.InjectIntoSystemFunction("Test", "Think", function(sys)
            sys.trace = sys.trace .. "a"
        end)
        MEL.InjectIntoSystemFunction("Test", "Think", function(sys, n)
            if n == 0 then return false, MEL.Return end
            sys.trace = sys.trace .. "b"
        end, -2)
        MEL.InjectIntoSystemFunction("Test", "Think", function(sys, result, n)
            assert(result == n + 1)
            return result * 2, MEL.Return
        end, 1)
    end
end

-- v2 registers the core first. Rust v3 installs it in the initial chunk,
-- then delivers bootstrap and the two recipes in any order.
local files = {function() dofile(bootstrap) end, recipeZ, recipeA}
for _, order in ipairs({"123", "132", "213", "231", "312", "321"}) do
    MEL, TURBOSTROI = nil, true
    Metrostroi = {BaseSystems = {}}
    function Initialize(ready)
        if ready then return Metrostroi.BaseSystems.Test.Think end
    end
    dofile(core)
    for i in order:gmatch(".") do files[tonumber(i)]() end
    assert(not pcall(MEL.DefineRecipe, "z", "test"))
    Metrostroi.BaseSystems.Test = {Think = function(sys, n)
        sys.trace = sys.trace .. "t"
        return n + 1
    end}
    Initialize(false)
    assert(RECIPE == nil)
    local think = Initialize(true)
    local sys = {trace = ""}
    assert(think(sys, 3) == 8 and sys.trace == "azbt", order)
    assert(think(sys, 0) == false and sys.trace == "azbtaz", order)
end
print("Turbostroi: all six load orders passed")

local function registerTestRelay()
    MEL.DefineRecipe("ppk_test", "gmod_subway_81-717_lvz")

    function RECIPE:InjectSystem()
        if MEL.TrainSystems.MELTestPanel ~= "81_717LVZ_Panel" then return end

        MEL.InjectIntoSystemFunction("Relay", "TriggerInput", function(sys, name, value)
            if sys.Name ~= "PPK" or name ~= "MELTest" then return end
            sys.MELPending = value
            return MEL.Return
        end)

        MEL.InjectIntoSystemFunction("Relay", "Think", function(sys, dt)
            if sys.MELPending == nil or dt <= 0 then return end
            local value = sys.MELPending
            sys.MELPending = nil
            sys:TriggerInput("Set", value)
        end)
    end
end
for _, systems in ipairs({
    {Panel = "81_717LVZ_Panel"},
    {MELTestPanel = "81_717LVZ_Panel"},
    {{"MELTestPanel", "81_717LVZ_Panel"}}
}) do
    LoadSystems, MEL = systems, nil
    local relay = {}
    function relay:TriggerInput(name, value)
        assert(name == "Set", "test input escaped to original method")
        self.Value = value
    end
    function relay:Think(dt) self.Time = self.Time + dt end
    local original = relay.Think
    Metrostroi = {BaseSystems = {Relay = relay}}
    function Initialize() end
    dofile(core)
    registerTestRelay()
    dofile(bootstrap)
    Initialize()
    if systems.Panel then
        assert(relay.Think == original, "ordinary wagon was instrumented")
    else
        local sys = setmetatable({Name = "PPK", Time = 0}, {__index = relay})
        for _, value in ipairs({1, 0}) do
            sys:TriggerInput("MELTest", value)
            assert(sys.Value ~= value and sys.MELPending == value)
            sys:Think(0.5)
            assert(sys.Value == value and sys.MELPending == nil)
        end
        assert(sys.Time == 1)
    end
end
print("PPK: TriggerInput, Think and normal wagon isolation passed")

-- Method overrides participate in the ordinary hook chain.
MEL.FunctionInjectStack = {}
MEL.InjectIntoSystemFunction("Test", "Run", function(sys) sys.calls = sys.calls + 1 end)
MEL.OverrideSystemFunction("Test", "Run", function(_, value) return value * 2 end,
    function(sys) return sys.enabled end)
assert(not pcall(MEL.OverrideSystemFunction, "Test", "Run", function() end))
MEL.InjectIntoSystemFunction("Test", "Run", function(_, value) return value + 1, MEL.Return end, 1)
local run = MEL._BuildInject(function(_, value) return value end, MEL.FunctionInjectStack.sys_Test.Run)
local target = {calls = 0, enabled = true}
assert(run(target, 5) == 11)
target.enabled = false
assert(run(target, 5) == 6 and target.calls == 2)
print("Conditional override and surrounding hooks passed")

if arg[1] ~= "metro" then return end
local panel = "../MetrostroiAddon/lua/metrostroi/systems/sys_81_717lvz_panel.lua"
local pack = "../MetrostroiExtensions-MetroPack/lua/recipies/81-717_spb/cabine/cab_packswitches/ts_cab_packswitches.lua"
for _, worker in ipairs({false, true}) do
    TURBOSTROI, MEL, RECIPE = worker, {}, nil
    Metrostroi = {BaseSystems = {}}
    function Metrostroi.DefineSystem(name)
        TRAIN_SYSTEM = {}
        Metrostroi.BaseSystems[name] = TRAIN_SYSTEM
    end
    function Initialize() return TRAIN_SYSTEM.Initialize end
    dofile(core)
    if not worker then
        function MEL.DefineRecipe(name, train)
            RECIPE = {ClassName = MEL._RecipeClassName(name, train)}
        end
    end
    dofile(pack)
    dofile(bootstrap)
    dofile(panel)
    if not worker then
        assert(RECIPE.ClassName == "gmod_subway_81-717_lvz_cab_packswitches")
        MEL.SystemRecipes = {[RECIPE.ClassName] = RECIPE}
        MEL._ApplySystemRecipes()
        local stack = MEL.FunctionInjectStack.sys_81_717LVZ_Panel.Initialize
        TRAIN_SYSTEM.Initialize = MEL._BuildInject(TRAIN_SYSTEM.Initialize, stack)
    end
    local init = Initialize()
    local count = 0
    local train = {}
    function train:LoadSystem(name, base, kind)
        if name == "PPK" then
            assert(base == "Relay" and kind == "Switch")
            count = count + 1
        end
        self[name] = {}
    end
    init(setmetatable({Train = train}, {__index = TRAIN_SYSTEM}))
    assert(count == 1 and train.VB and train.PVK)
end
print("LVZ panel: server and worker passed")
