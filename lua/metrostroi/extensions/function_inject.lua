-- Copyright (C) 2025 Anatoly Raev
--
-- This program is free software: you can redistribute it and/or modify
-- it under the terms of the GNU Affero General Public License as
-- published by the Free Software Foundation, either version 3 of the
-- License, or (at your option) any later version.
--
-- This program is distributed in the hope that it will be useful,
-- but WITHOUT ANY WARRANTY; without even the implied warranty of
-- MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
-- GNU Affero General Public License for more details.
--
-- You should have received a copy of the GNU Affero General Public License
-- along with this program.  If not, see <https://www.gnu.org/licenses/>.

if TURBOSTROI then MEL = MEL or {} end
MEL.FunctionInjectStack = {}
MEL.Return = "MEL_RETURN" -- flag, that we need to escape outer function.
if not MEL.FunctionDefaults then
    -- DO NOT overwrite this!!!! IT WILL CAUSE PROBLEMS!
    MEL.FunctionDefaults = {} -- used in function inject, contains default functions (key - function inject key, value - table: (key - name of function, value - default function))
end

local function injectIntoFunction(key, function_name, function_to_inject, priority)
    -- negative priority - inject before default function
    -- positive priority - inject after default function
    -- zero - default function priority, error!
    if priority == 0 then return MEL._LogError(string.format("can't inject into %s: priority can't be zero", function_name)) end
    if not MEL.FunctionInjectStack[key] then MEL.FunctionInjectStack[key] = {} end
    if not MEL.FunctionInjectStack[key][function_name] then MEL.FunctionInjectStack[key][function_name] = {} end
    local inject_priority = priority or -1
    if not MEL.FunctionInjectStack[key][function_name][inject_priority] then MEL.FunctionInjectStack[key][function_name][inject_priority] = {} end
    table.insert(MEL.FunctionInjectStack[key][function_name][inject_priority], function_to_inject)
end

local function injectIntoEntFunction(ent_or_entclass, function_name, function_to_inject, priority)
    -- that shit is not idempotent, so if there would be like 10 wagons spawned and we will reload anything, same code will be called 10*10 times.
    -- very bad, so that flag helps us just ignore that spawned wagons
    if MEL.InjectIntoSpawnedEnt then return end
    local entclass = MEL.GetEntclass(ent_or_entclass)
    injectIntoFunction(entclass, function_name, function_to_inject, priority)
end

function MEL.InjectIntoClientFunction(ent_or_entclass, function_name, function_to_inject, priority)
    if SERVER then return end
    injectIntoEntFunction(ent_or_entclass, function_name, function_to_inject, priority)
end

function MEL.InjectIntoServerFunction(ent_or_entclass, function_name, function_to_inject, priority)
    if CLIENT then return end
    injectIntoEntFunction(ent_or_entclass, function_name, function_to_inject, priority)
end

function MEL.InjectIntoSharedFunction(ent_or_entclass, function_name, function_to_inject, priority)
    injectIntoEntFunction(ent_or_entclass, function_name, function_to_inject, priority)
end

function MEL.InjectIntoSystemFunction(system_name, function_name, function_to_inject, priority)
    injectIntoFunction(string.format("sys_%s", system_name), function_name, function_to_inject, priority)
end

-- Replace only the original call. Before/after hooks still wrap the selected
-- implementation, and other wagons continue to use their original method.
function MEL.OverrideSystemFunction(system, method, replacement, matches)
    local key = "sys_" .. system
    local stack = MEL.FunctionInjectStack
    stack[key] = stack[key] or {}
    local priorities = stack[key][method] or {}
    stack[key][method] = priorities
    assert(not priorities[0], "Duplicate override for " .. system .. "." .. method)
    priorities[0] = {fn = replacement, matches = matches}
end

function MEL._RecipeClassName(name, train)
    if type(train) == "table" then train = table.concat(train, "-") end
    return string.format("%s_%s", train, name)
end

if TURBOSTROI then
    MEL.SystemRecipes = MEL.SystemRecipes or {}
    function MEL.DefineRecipe(name, train)
        local key = MEL._RecipeClassName(name, train)
        assert(not MEL.SystemRecipes[key], "Duplicate TS recipe " .. key)
        RECIPE = {Name = name, TrainType = train, ClassName = key, Scope = "ts"}
        MEL.SystemRecipes[key] = RECIPE
    end
end

-- Rust v3 sends files in arbitrary order. Resolve equal priorities identically
-- on the server and in each isolated LuaJIT state.
function MEL._ApplySystemRecipes()
    local names = {}
    for name in pairs(MEL.SystemRecipes) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local recipe = MEL.SystemRecipes[name]
        local ok, err = pcall(recipe.InjectSystem, recipe)
        if not ok then MEL._LogError(name .. ": " .. tostring(err)) end
    end
end

-- Shared by GLua and the isolated LuaJIT state of each wagon.
function MEL._BuildInject(targetFunction, priorities)
    local override = priorities[0]
    if override then
        local original = targetFunction
        targetFunction = override.fn
        if override.matches then
            targetFunction = function(sys, ...)
                if override.matches(sys) then return override.fn(sys, ...) end
                return original(sys, ...)
            end
        end
    end
    local order, beforeStack, afterStack = {}, {}, {}
    for priority in pairs(priorities) do order[#order + 1] = priority end
    table.sort(order)
    for _, priority in ipairs(order) do
        if priority < 0 then
            beforeStack[#beforeStack + 1] = priorities[priority]
        elseif priority > 0 then
            afterStack[#afterStack + 1] = priorities[priority]
        end
    end

    if #beforeStack == 0 and #afterStack == 0 then return targetFunction end
    -- Keep the fixed argument fast path for train Think hooks.
    return function(wagon, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8)
        for i = #beforeStack, 1, -1 do
            local level = beforeStack[i]
            for j = 1, #level do
                local fn = level[j]
                local rets = {
                    fn(wagon, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8) -- unavoidable allocation :(
                }

                local n = #rets
                if n > 0 and rets[n] == MEL.Return then
                    -- Return all but last
                    if n == 1 then
                        return
                    elseif n == 2 then
                        return rets[1]
                    elseif n == 3 then
                        return rets[1], rets[2]
                    elseif n == 4 then
                        return rets[1], rets[2], rets[3]
                    elseif n == 5 then
                        return rets[1], rets[2], rets[3], rets[4]
                    else
                        -- fallback for >5 returns (really rare)
                        return unpack(rets, 1, n - 1)
                    end
                end
                -- else: continue
            end
        end

        local returnValue = targetFunction(wagon, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8)
        for i = 1, #afterStack do
            local level = afterStack[i]
            for j = 1, #level do
                local fn = level[j]
                local rets = {fn(wagon, returnValue, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8)}
                local n = #rets
                if n > 0 and rets[n] == MEL.Return then
                    if n == 1 then
                        return
                    elseif n == 2 then
                        return rets[1]
                    elseif n == 3 then
                        return rets[1], rets[2]
                    elseif n == 4 then
                        return rets[1], rets[2], rets[3]
                    elseif n == 5 then
                        return rets[1], rets[2], rets[3], rets[4]
                    else
                        return unpack(rets, 1, n - 1)
                    end
                end
            end
        end
        return returnValue
    end
end
