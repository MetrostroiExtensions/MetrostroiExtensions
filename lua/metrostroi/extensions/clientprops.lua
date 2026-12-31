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
MEL.AnimateOverrides = {} -- table with Animate overrides
-- (key: ent_class, value: (key: clientProp name, value: sequential table to unpack into animate (starting from min)))
MEL.AnimateValueOverrides = {} -- table with Animate value overrides
-- (key: ent_class, value: (key: clientProp name, value: function to get value))
MEL.ShowHideOverrides = {} -- table with ShowHide value overrides
-- (key: ent_class, value: (key: clientProp name, value: function to get value))
MEL.SetLightPowerPowerOverrides = {} -- table with SetLightPower power value overrides
-- (key: ent_class, value: (key: clientProp name, value: function to get value))
MEL.SetLightPowerBrightnessOverrides = {} -- table with SetLightPower brightness value overrides
-- (key: ent_class, value: (key: clientProp name, value: function to get value))
MEL.DecoratorCache = {} -- table with cached values like angles and vectors for CachedDecorator
-- (key: ent_class, value: (key: decorator name, (key: key, value: cached value)))
MEL.ModelPrecacheTable = {} -- table with model paths to precache
function MEL.AddToModelPrecacheTable(model)
    if not isstring(model) or model == "" then return end
    if not MEL.ModelPrecacheTable[model] then MEL.ModelPrecacheTable[model] = model end
end

-- The same recipe runs for a class and again for every existing wagon.
-- Keep public reload lists ordered arrays. Replacing a list on reload also
-- discards its index without keeping the old list alive.
local reloadIndices = setmetatable({}, {__mode = "k"})
function MEL._MarkForReload(list, name)
    local positions = reloadIndices[list]
    if not positions then
        positions = {}
        for i, value in ipairs(list) do positions[value] = i end
        reloadIndices[list] = positions
    end
    local index = positions[name]
    if index and list[index] == name then return end
    local nextIndex = #list + 1
    list[nextIndex] = name
    positions[name] = nextIndex
end

-- The engine class of an entity is stable for its lifetime. Keep resolving
-- class tables dynamically, and always look up overrides in the live tables.
local wagonClasses = setmetatable({}, {
    __mode = "k",
    __index = function(classes, wagon)
        local class = MEL.GetEntclass(wagon)
        if type(wagon) ~= "table" and isentity(wagon) then classes[wagon] = class end
        return class
    end
})

function MEL._OverrideAnimate(ent)
    function ent.Animate(wagon, clientProp, value, min, max, speed, damping, stickyness)
        local id = clientProp
        local class = wagonClasses[wagon]
        local overrides = MEL.AnimateOverrides[class]
        local override = overrides and overrides[id]
        if override then
            if isfunction(override) then override = override(wagon) end
            min = override[1]
            max = override[2]
            speed = override[3]
            damping = override[4]
            stickyness = override[5]
        end

        --[[ Много где эти значения nil, анимашки с nil тупо ложаться
        if not min or not max or not speed then
            return
        end]]
        local values = MEL.AnimateValueOverrides[class]
        if values and values[id] then value = values[id](wagon) end

        local anims = wagon.Anims
        if not anims then return end
        local state = anims[id]
        if not state then
            state = {val = value, value = min + (max - min) * value, V = 0, block = false, stuck = false, P = value}
            anims[id] = state
        end

        local hidden = wagon.Hidden
        if hidden[id] or hidden.anim[id] then return 0 end
        if state.Ignore then
            if RealTime() < state.Ignore then return state.value end
            state.Ignore = nil
        end

        -- Keep dynamic overrides above this return. A settled animation can
        -- still need to restore the pose of a freshly spawned model.
        local val = state.val
        if value ~= val then
            state.block = false
        elseif state.block then
            if state.reload then
                local model = wagon.ClientEnts[id]
                if IsValid(model) then
                    model:SetPoseParameter("position", state.value)
                    state.reload = false
                end
            end
            return state.value
        end

        -- Generate sticky value
        if stickyness and damping then
            if math.abs(state.P - value) < stickyness and state.stuck then
                value = state.P
                state.stuck = false
            else
                state.P = value
            end
        end

        local dT = FrameTime() --wagon.DeltaTime
        if damping == false then
            local dX = speed * dT
            if value > val then val = val + dX end
            if value < val then val = val - dX end
            if math.abs(value - val) < dX then
                val = value
                state.V = 0
            else
                state.V = dX
            end
        else
            -- Prepare speed limiting
            local delta = math.abs(value - val)
            local max_speed = 1.5 * delta / dT
            local max_accel = 0.5 / dT
            -- Simulate
            local dX2dT = (speed or 128) * (value - val) - state.V * (damping or 8.0)
            if dX2dT > max_accel then dX2dT = max_accel end
            if dX2dT < -max_accel then dX2dT = -max_accel end
            state.V = state.V + dX2dT * dT
            if state.V > max_speed then state.V = max_speed end
            if state.V < -max_speed then state.V = -max_speed end
            val = math.max(0, math.min(1, val + state.V * dT))
            -- Check if value got stuck
            if math.abs(dX2dT) < 0.001 and stickyness and dT > 0 then state.stuck = true end
        end

        local retval = min + (max - min) * val
        local model = wagon.ClientEnts[id]
        if model and IsValid(model) then model:SetPoseParameter("position", retval) end
        if math.abs(state.V) == 0 and math.abs(val - value) == 0 and not state.stuck then state.block = true end
        state.val = val
        state.oldival = value
        state.oldspeed = speed
        state.value = retval
        return retval
    end
end

function MEL.OverrideAnimate(ent, clientprop_name, min_or_callback, max, speed, damping, stickyness)
    local ent_class = MEL.GetEntclass(ent)
    if not MEL.AnimateOverrides[ent_class] then MEL.AnimateOverrides[ent_class] = {} end
    if isfunction(min_or_callback) then
        MEL.AnimateOverrides[ent_class][clientprop_name] = min_or_callback
        return
    end

    MEL.AnimateOverrides[ent_class][clientprop_name] = {min_or_callback, max, speed, damping, stickyness}
end

function MEL.OverrideAnimateValue(ent, clientprop_name, value_callback)
    local ent_class = MEL.GetEntclass(ent)
    if not MEL.AnimateValueOverrides[ent_class] then MEL.AnimateValueOverrides[ent_class] = {} end
    MEL.AnimateValueOverrides[ent_class][clientprop_name] = value_callback
end

-- Rules also apply to props regenerated from button maps.
MEL.ClientPropHideRules = {}

local function clearPropRules(ent, name)
    MEL._ClearClientPropCallbacks(ent, name)
    if MEL.InjectIntoSpawnedEnt then return end
    local rules = MEL.ClientPropHideRules[MEL.GetEntclass(ent)]
    if rules then rules[name] = nil end
end

function MEL.DeleteClientProp(ent, clientprop_name, error_on_nil)
    if CLIENT then
        if not ent.ClientProps[clientprop_name] then
            if error_on_nil then MEL._LogError(Format("no such clientprop with name %s", clientprop_name)) end
            return
        end

        clearPropRules(ent, clientprop_name)
        ent.ClientProps[clientprop_name] = nil
    end
end

function MEL.NewClientProp(ent, clientprop_name, clientprop_info, field_name, do_not_override, do_not_precache)
    if CLIENT then
        if do_not_override and ent.ClientProps[clientprop_name] then
            MEL._LogError(Format("there is already clientprop with name %s! are you sure you want to override it?", clientprop_name))
            return
        end

        clearPropRules(ent, clientprop_name)
        ent.ClientProps[clientprop_name] = clientprop_info
        if clientprop_info.hideif then MEL.HideClientProp(ent, clientprop_name, clientprop_info.hideif) end
        if not do_not_precache then MEL.AddToModelPrecacheTable(clientprop_info.model) end
        if field_name then MEL.MarkClientPropForReload(ent, clientprop_name, field_name) end
    end
end

local function resolve(value, wagon)
    if isfunction(value) then return value(wagon) end
    return value
end

-- Local transforms run after the original callback. Returning nil keeps its value.
function MEL.UpdatePosition(ent, name, position, fields, error_on_nil)
    MEL.UpdateCallback(ent, name, function(wagon, cent)
        local pos = resolve(position, wagon)
        if pos then cent:SetLocalPos(pos) end
    end, fields, error_on_nil)
end

function MEL.UpdateRotation(ent, name, rotation, fields, error_on_nil)
    MEL.UpdateCallback(ent, name, function(wagon, cent)
        local ang = resolve(rotation, wagon)
        if ang then cent:SetLocalAngles(ang) end
    end, fields, error_on_nil)
end

function MEL.HideClientProp(ent, name, hidden)
    if not CLIENT or MEL.InjectIntoSpawnedEnt then return end
    local class = MEL.GetEntclass(ent)
    local rules = MEL.ClientPropHideRules[class] or {}
    MEL.ClientPropHideRules[class] = rules
    if hidden == nil then hidden = true end
    rules[name] = hidden
end

-- Keep the last ShowHide request separate from the recipe's visibility constraint.
function MEL._RefreshClientPropVisibility(wagon, rules)
    if not rules or not wagon.Hidden then return end
    local state = wagon.Hidden.mel
    if not state then
        state = {}
        wagon.Hidden.mel = state
    end
    for name, rule in pairs(rules) do
        local hidden = resolve(rule, wagon)
        if hidden and state[name] == nil then
            state[name] = not wagon.Hidden[name]
            wagon.Hidden[name] = true
            if wagon.ClientEnts and IsValid(wagon.ClientEnts[name]) then wagon:RemoveCSEnt(name) end
        elseif not hidden and state[name] ~= nil then
            local requested = state[name]
            state[name] = nil
            if not wagon.Hidden.override[name] then wagon.Hidden[name] = not requested end
        end
    end
end

-- Cache per model instance. A replacement model must receive its initial pose.
local function animateBone(cent, bone, channel, value)
    if not IsValid(cent) or bone == nil then return end
    local model = cent:GetModel()
    local cache = cent.MELBonePose
    if not cache or cache.model ~= model then
        cache = {model = model, names = {}, angles = {}, position = {}, scale = {}}
        cent.MELBonePose = cache
    end
    if isstring(bone) then
        cache.names[bone] = cache.names[bone] or cent:LookupBone(bone)
        bone = cache.names[bone]
    end
    if not bone or bone < 0 or bone >= cent:GetBoneCount() then return end
    if cache[channel][bone] == value then return end
    cache[channel][bone] = value
    if channel == "angles" then
        cent:ManipulateBoneAngles(bone, value)
    elseif channel == "position" then
        cent:ManipulateBonePosition(bone, value)
    else
        cent:ManipulateBoneScale(bone, value)
    end
end

function MEL.AnimateBoneAngles(cent, bone, angles)
    animateBone(cent, bone, "angles", angles)
end

function MEL.AnimateBonePosition(cent, bone, position)
    animateBone(cent, bone, "position", position)
end

function MEL.AnimateBoneScale(cent, bone, scale)
    animateBone(cent, bone, "scale", scale)
end

function MEL._ResetClientPropVisibility(wagon)
    local state = wagon.Hidden and wagon.Hidden.mel
    if not state then return end
    for name, requested in pairs(state) do
        if not wagon.Hidden.override[name] then wagon.Hidden[name] = not requested end
    end
    wagon.Hidden.mel = nil
end

function MEL._OverrideShowHide(ent)
    if SERVER then return end
    function ent.ShowHide(wagon, clientProp, value, over)
        local overrides = MEL.ShowHideOverrides[wagonClasses[wagon]]
        if overrides and overrides[clientProp] then value = overrides[clientProp](wagon) end
        if wagon.Hidden.override[clientProp] then return end
        if wagon.Hidden.mel and wagon.Hidden.mel[clientProp] ~= nil then
            wagon.Hidden.mel[clientProp] = value == true
            return
        end
        -- ShowHideSmooth sets Hidden.anim even when there was no model to hide.
        -- Treat its first show as a transition. An explicit false leaves retries
        -- after distance culling to the regular visibility check.
        if value == true and (wagon.Hidden[clientProp] or over or
            (wagon.Hidden[clientProp] == nil and wagon.Hidden.anim[clientProp] == false)) then
            wagon.Hidden[clientProp] = false
            if not IsValid(wagon.ClientEnts[clientProp]) and wagon:SpawnCSEnt(clientProp) then wagon.UpdateRender = true end
            return true
        elseif value ~= true and (not wagon.Hidden[clientProp] or over) then
            if IsValid(wagon.ClientEnts[clientProp]) then
                wagon.ClientEnts[clientProp]:Remove()
                wagon.UpdateRender = true
            end

            wagon.Hidden[clientProp] = true
            return true
        end
    end
end

function MEL.OverrideShowHide(ent, clientprop_name, value_callback)
    local ent_class = MEL.GetEntclass(ent)
    if not MEL.ShowHideOverrides[ent_class] then MEL.ShowHideOverrides[ent_class] = {} end
    MEL.ShowHideOverrides[ent_class][clientprop_name] = value_callback
end

function MEL.CachedDecorator(ent_or_entclass, decorator_name, getter, precision)
    local ent_class = MEL.GetEntclass(ent_or_entclass)
    if not precision then precision = 2 end
    return function(value)
        local rounded_value = math.Round(value, precision)
        if not MEL.DecoratorCache[ent_class] then MEL.DecoratorCache[ent_class] = {} end
        if not MEL.DecoratorCache[ent_class][decorator_name] then MEL.DecoratorCache[ent_class][decorator_name] = {} end
        local cache = MEL.DecoratorCache[ent_class][decorator_name]
        if not cache[rounded_value] then cache[rounded_value] = getter(rounded_value) end
        return cache[rounded_value]
    end
end

function MEL._CreateProjectedLight(wagon, lightData, brightness)
    local light = ProjectedTexture()
    light:SetPos(wagon:LocalToWorld(lightData[2]))
    light:SetAngles(wagon:LocalToWorldAngles(lightData[3]))
    if lightData.headlight and wagon.HeadlightShadows or not lightData.headlight and wagon.OtherShadows then
        light:SetEnableShadows((lightData.shadows or 0) > 0)
    else
        light:SetEnableShadows(false)
    end

    if (lightData.shadows or 0) > 0 then
        light:SetFarZ(math.max(lightData.farz or 2048, 10))
    else
        light:SetFarZ(lightData.farz or 2048)
    end

    light:SetNearZ(lightData.nearz or 16)
    if lightData.fov then light:SetFOV(lightData.fov or 120) end
    if lightData.hfov then light:SetHorizontalFOV(lightData.hfov) end
    if lightData.vfov then light:SetVerticalFOV(lightData.vfov or 120) end
    light:SetOrthographic(false)
    light:SetBrightness(brightness * (lightData.brightness or 1.25))
    light:SetColor(lightData[4])
    light:SetTexture(lightData.texture or "effects/flashlight001")
    light:Update()
    return light
end

function MEL._OverrideSetLightPower(ent)
    if SERVER then return end
    function ent.SetLightPower(wagon, index, power, brightness)
        if wagon.HiddenLamps and wagon.HiddenLamps[index] then return end
        local lightData = wagon.LightsOverride and wagon.LightsOverride[index] or wagon.Lights[index]
        if not lightData then return end
        local class = wagonClasses[wagon]
        local powerOverrides = MEL.SetLightPowerPowerOverrides[class]
        if powerOverrides and powerOverrides[index] then power = powerOverrides[index](wagon) end
        local brightnessOverrides = MEL.SetLightPowerBrightnessOverrides[class]
        if brightnessOverrides and brightnessOverrides[index] then brightness = brightnessOverrides[index](wagon) end
        brightness = brightness or 1
        if lightData[1] == "glow" or lightData[1] == "light" then
            if lightData.panel and not wagon.SpritesEnabled or lightData.aa and wagon.AAEnabled then return end
            wagon.LightBrightness[index] = brightness * (lightData.brightness or 0.5)
            if power and wagon.Sprites[index] then return end
            wagon.Sprites[index] = nil
            if not power then return end
            wagon.Sprites[index] = util.GetPixelVisibleHandle()
            lightData.mat = Metrostroi.MakeSpriteTexture(lightData.texture or "sprites/light_glow02", lightData[1] == "light")
            return
        end

        if power and wagon.GlowingLights and IsValid(wagon.GlowingLights[index]) then
            if lightData[1] == "headlight" and IsValid(wagon.GlowingLights[index]) then
                -- Check if light already glowing
                if brightness ~= wagon.LightBrightness[index] then
                    local light = wagon.GlowingLights[index]
                    light:SetBrightness(brightness * (lightData.brightness or 1.25))
                    light:Update()
                    wagon.LightBrightness[index] = brightness
                end
                return
            elseif lightData[1] == "glow" or lightData[1] == "light" then
                brightness = brightness * (lightData.brightness or 0.5)
                if brightness ~= wagon.LightBrightness[index] then
                    local light = wagon.GlowingLights[index]
                    light:SetBrightness(brightness)
                    wagon.LightBrightness[index] = brightness
                end
                return
            elseif lightData[1] == "dynamiclight" then
                if brightness ~= wagon.LightBrightness[index] then
                    local light = wagon.GlowingLights[index]
                    light:SetLightStrength(brightness)
                    wagon.LightBrightness[index] = brightness
                end
                return
            end
        end

        if wagon.GlowingLights and IsValid(wagon.GlowingLights[index]) then wagon.GlowingLights[index]:Remove() end
        wagon.GlowingLights[index] = nil
        wagon.LightBrightness[index] = brightness
        if not power then return end
        -- Create light
        if lightData[1] == "light" or lightData[1] == "glow" then
            local light = ents.CreateClientside("gmod_train_sprite")
            light:SetPos(wagon:LocalToWorld(lightData[2]))
            --light:SetLocalAngles(lightData[3])
            -- Set parameters
            brightness = brightness * (lightData.brightness or 0.5)
            light:SetColor(lightData[4])
            light:SetBrightness(brightness)
            light:SetTexture((lightData.texture or "sprites/light_glow02") .. ".vmt", lightData[1] == "light")
            light:SetSize(lightData.scale or 1.0)
            light:Set3D(false)
            wagon.GlowingLights[index] = light
        elseif lightData[1] == "headlight" and (not lightData.backlight or wagon.RedLights) and (not lightData.panellight or wagon.OtherLights) then
            local light = MEL._CreateProjectedLight(wagon, lightData, brightness)
            wagon.GlowingLights[index] = light
        elseif lightData[1] == "dynamiclight" then
            local light = ents.CreateClientside("gmod_train_dlight")
            light:SetParent(wagon)
            -- Set position
            light:SetLocalPos(lightData[2])
            --light:SetLocalAngles(lightData[3])
            -- Set parameters
            light:SetDColor(lightData[4])
            light:SetSize(lightData.distance)
            light:SetBrightness(lightData.brightness or 2)
            light:SetLightStrength(brightness)
            -- Turn light on
            light:Spawn()
            wagon.GlowingLights[index] = light
        end
    end
end

-- ееее тавталогия
-- оввериде сет лигхт повер повер
function MEL.OverrideSetLightPowerPower(ent, index, value_callback)
    local ent_class = MEL.GetEntclass(ent)
    if not MEL.SetLightPowerPowerOverrides[ent_class] then MEL.SetLightPowerPowerOverrides[ent_class] = {} end
    MEL.SetLightPowerPowerOverrides[ent_class][index] = value_callback
end

function MEL.OverrideSetLightPowerBrightness(ent, index, value_callback)
    local ent_class = MEL.GetEntclass(ent)
    if not MEL.SetLightPowerBrightnessOverrides[ent_class] then MEL.SetLightPowerBrightnessOverrides[ent_class] = {} end
    MEL.SetLightPowerBrightnessOverrides[ent_class][index] = value_callback
end
