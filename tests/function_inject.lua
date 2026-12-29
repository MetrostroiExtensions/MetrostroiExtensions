-- Run from the repository root with Lua 5.1+.
MEL = {}
dofile("lua/metrostroi/extensions/function_inject.lua")

local function pack(...)
    return {n = select("#", ...), ...}
end

local function checkResult(actual, ...)
    local expected = pack(...)
    assert(actual.n == expected.n)
    for i = 1, expected.n do assert(actual[i] == expected[i]) end
end

local function target(wagon, ...)
    assert(select("#", ...) == 8 and select(8, ...) == 8)
    wagon.trace = wagon.trace .. "T"
    return false, "ignored"
end

local function record(id, after)
    return function(wagon, ...)
        wagon.trace = wagon.trace .. id
        if after then
            assert(select("#", ...) == 9 and (...) == false and select(9, ...) == 8)
        else
            assert(select("#", ...) == 8 and (...) == 1 and select(8, ...) == 8)
        end
        if id == "a" then return nil end
        if id == "b" then return 42 end
        if id == "d" then return MEL.Return, "not last" end
    end
end

local chain = MEL._BuildInject(target, {
    [-200] = {record("c")},
    [-1] = {record("a"), record("b")},
    [2] = {record("d", true)},
    [3] = {record("e", true)}
})
local wagon = {trace = ""}
checkResult(pack(chain(wagon, 1, nil, nil, nil, nil, nil, nil, 8, 9)), false)
assert(wagon.trace == "abcTde")
assert(MEL._BuildInject(target, {}) == target)

for _, level in ipairs({-1, 1}) do
    local function run(fn)
        local wrapped = MEL._BuildInject(target, {[level] = {fn, function() error("did not stop") end}})
        local w = {trace = ""}
        local result = pack(wrapped(w, 1, nil, nil, nil, nil, nil, nil, 8))
        assert(w.trace == (level == 1 and "T" or ""))
        return result
    end

    checkResult(run(function() return MEL.Return end))
    checkResult(run(function() return false, MEL.Return end), false)
    checkResult(run(function() return 1, 2, 3, 4, 5, 6, MEL.Return end), 1, 2, 3, 4, 5, 6)

    -- Length for sparse returns differs across Lua versions. Preserve the
    -- old table constructor's behaviour on the interpreter running this test.
    local function sparse() return true, nil, MEL.Return end
    local old = {sparse()}
    local wrapped = MEL._BuildInject(target, {[level] = {sparse}})
    local result = pack(wrapped({trace = ""}, 1, nil, nil, nil, nil, nil, nil, 8))
    if old[#old] == MEL.Return then
        checkResult(result, true, nil)
    else
        checkResult(result, false)
    end
end

local nested = MEL._BuildInject(target, {[-1] = {function() return 7, MEL.Return end}})
local outer = MEL._BuildInject(target, {[-1] = {function() return nested(), 8, MEL.Return end}})
checkResult(pack(outer({})), 7, 8)
print("Function inject tests passed")
