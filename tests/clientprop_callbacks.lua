-- Run from the repository root with Lua 5.1+.
CLIENT, SERVER = true, false
Format = string.format
function isnumber(v) return type(v) == "number" end
function isfunction(v) return type(v) == "function" end
function isstring(v) return type(v) == "string" end

local errors, reload, precache = 0, {}, {}
MEL = {
    Return = "MEL_RETURN",
    GetEntclass = function(ent) return ent.entclass end,
    _LogError = function() errors = errors + 1 end,
    MarkClientPropForReload = function(_, _, fields) table.insert(reload, fields) end,
    AddToModelPrecacheTable = function(path) precache[path] = true end
}
dofile("lua/metrostroi/extensions/clientprop_callbacks.lua")

local calls = {}
local function record(id)
    return function(wagon, cent)
        assert(wagon == "wagon" and cent == "cent")
        table.insert(calls, id)
    end
end
local function check(prop, expected)
    calls = {}
    prop.callback("wagon", "cent")
    assert(table.concat(calls) == expected, table.concat(calls))
end
local prop = {model = "base", callback = record("O")}
local ent = {entclass = "test", ClientProps = {cab = prop}}
MEL.UpdateCallback(ent, "cab", record("A"), "Skin")
local captured = prop.callback
MEL.UpdateCallback(ent, "cab", record("B"), {"Body", "Type"})
MEL.InjectIntoCallback(ent, "cab", record("D"), -1)
MEL.InjectIntoCallback(ent, "cab", record("C"), -2)
check(prop, "CDOAB")
check({callback = captured}, "OA")
assert(reload[1] == "Skin" and reload[2][2] == "Type")

local copy = {entclass = "test", ClientProps = {cab = {callback = record("X")}}}
MEL.InjectIntoSpawnedEnt = true
MEL.UpdateCallback(copy, "cab", record("A"))
MEL.UpdateCallback(ent, "cab", record("B"))
MEL.InjectIntoSpawnedEnt = false
check(copy.ClientProps.cab, "CDXAB")
check(prop, "CDOAB")
MEL.InjectIntoCallback(ent, "cab", function() return MEL.Return end, -1)
check(prop, "CD")

local count = 0
prop.modelcallback = function(...)
    assert(select("#", ...) == 1)
    count = count + 1
    return "original"
end
MEL.UpdateModelCallback(ent, "cab", function(w) if w.a then return "A" end end)
MEL.UpdateModelCallback(ent, "cab", function(w) if w.b then return "B" end end)
assert(prop.modelcallback({a = true}) == "A")
assert(prop.modelcallback({a = true, b = true}) == "B" and count == 0)
assert(prop.modelcallback({}) == "original" and count == 1)
MEL.InjectIntoModelCallback(ent, "cab", function(_, model)
    assert(model == "base")
    return "before"
end, -1)
MEL.InjectIntoModelCallback(ent, "cab", function(_, model) return model .. "+" end, 2)
assert(prop.modelcallback({}) == "original+" and count == 2)
assert(prop.modelcallback({a = true}) == "A+" and count == 3)
MEL.InjectIntoModelCallback(ent, "cab", function() return MEL.Return, "stop" end, -2)
assert(prop.modelcallback({}) == "stop" and count == 3)

local other = {entclass = "other", ClientProps = {cab = {model = "base"}}}
MEL.UpdateModelCallback(other, "cab", "one")
MEL.UpdateModelCallback(other, "cab", "two", nil, false, true)
assert(precache.one and not precache.two)
MEL.InjectIntoModelCallback(other, "cab", function(_, model) return model .. "!", MEL.Return end, 2)
MEL.InjectIntoModelCallback(other, "cab", "ignored", 3)
assert(other.ClientProps.cab.modelcallback({}) == "two!")
MEL.UpdateCallback(other, "cab", record("1"))
MEL.UpdateCallback(other, "cab", record("2"))
other.ClientProps.cab = {model = "new"}
MEL._BindClientPropCallbacks(other)
MEL._BindClientPropCallbacks(other)
check(other.ClientProps.cab, "12")
assert(other.ClientProps.cab.modelcallback({}) == "two!")
-- Reload restores clean prop definitions and discards the previous class stacks.
MEL.ClientPropInjectStack = {}
other.ClientProps.cab = {callback = record("O"), model = "fresh"}
MEL.UpdateCallback(other, "cab", record("N"))
MEL.InjectIntoModelCallback(other, "cab", function(_, model) return model .. "+" end)
MEL._BindClientPropCallbacks(other)
check(other.ClientProps.cab, "ON")
assert(other.ClientProps.cab.modelcallback({}) == "fresh+")
MEL._ClearClientPropCallbacks(other, "cab")
other.ClientProps.cab = {}
MEL._BindClientPropCallbacks(other)
assert(not other.ClientProps.cab.callback)
MEL.UpdateCallback(other, "missing", record("x"), nil, true)
MEL.InjectIntoCallback(other, "cab", record("x"), 0)
assert(errors == 2)
CLIENT, SERVER = false, true
MEL.UpdateCallback(other, "cab", record("x"))
assert(not other.ClientProps.cab.callback)
print("Client prop callback tests passed")
