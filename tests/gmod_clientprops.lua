-- Local GMod server, no client or live hooks required.
-- lua_run RunString(file.Read("addons/MetrostroiExtensions/tests/gmod_clientprops.lua", "GAME"))
local mel = {
    GetEntclass = function(ent) return ent.entclass end,
    _BindClientPropCallbacks = function() end
}
local hooks = {}
local env = setmetatable({
    CLIENT = true, SERVER = false, MEL = mel, Metrostroi = {},
    hook = {Add = function(event, _, fn) hooks[event] = fn end}
}, {__index = _G})
for _, module in ipairs({"clientprops", "buttonmap", "generate_client_props"}) do
    setfenv(assert(CompileFile("metrostroi/extensions/" .. module .. ".lua")), env)()
end
hooks.MetrostroiLoaded()

local function wagon(class)
    return {
        entclass = class, ButtonMap = {}, ButtonMapCopy = {},
        ClientProps = {lamp = {lamps = {"manual"}}, radio = {}},
        Lights = {rtm = {hidden = "lamp"}}
    }
end

local head, trailer = wagon("head"), wagon("trailer")
for _, w in ipairs({head, wagon("head"), trailer}) do
    mel.NewButtonMap(w, "A", {buttons = {}})
    mel.NewButtonMap(w, "B", {buttons = {}})
    mel.ModifyButtonMap(w, "A")
end
assert(table.concat(mel._UpdatedButtonmaps.head, ",") == "A,B")
assert(table.concat(mel._UpdatedButtonmaps.trailer, ",") == "A,B")
mel._UpdatedButtonmaps = {}
mel.ModifyButtonMap(head, "B")
assert(table.concat(mel._UpdatedButtonmaps.head, ",") == "B")

-- A later pass may associate an existing lamp with a second prop. Keep
-- both associations, and leave manually supplied lamp keys in place.
local generate = env.Metrostroi.GenerateClientProps
generate(head)
generate(head)
head.Lights.rtm.hidden = "radio"
generate(head)
generate(head)
assert(table.concat(head.ClientProps.lamp.lamps, ",") == "manual,rtm")
assert(table.concat(head.ClientProps.radio.lamps, ",") == "rtm")

-- Only explicitly marked, instantaneous, private panel indicators may sleep.
env.Metrostroi.PositionFromPanel = function() return vector_origin end
env.Metrostroi.AngleFromPanel = function() return angle_zero end
local panel = wagon("test")
local buttons = {}
panel.ButtonMap.Main = {buttons = buttons}
panel.ButtonMap.Other = {props = {"shared_lamp"}}
panel.Hidden = {override = {}}
panel.AutoAnims = {}
local calls = {}
function panel:GetPackedBool() return self.active end
function panel:Animate(name, value) calls[name] = value return value end
function panel:ShowHideSmooth() end
function panel:SetLightPower() end
local function add(name, lamp)
    lamp.speed = lamp.speed or 10000000
    lamp.var = name
    buttons[#buttons + 1] = {ID = name, model = {lamp = lamp}}
    panel.Hidden.override[name .. "_lamp"] = true
end
add("led", {skipWhenPanelHidden = true})
add("custom", {skipWhenPanelHidden = true, getfunc = function() return 0.75 end})
add("legacy", {})
add("smooth", {skipWhenPanelHidden = true, speed = 7})
add("light", {skipWhenPanelHidden = true, lcolor = color_white})
add("shared", {skipWhenPanelHidden = true})
add("override", {skipWhenPanelHidden = true})
add("value", {skipWhenPanelHidden = true})
mel.AnimateOverrides.test = {override_lamp_anim = {0, 1, 7}}
mel.AnimateValueOverrides.test = {value_lamp_anim = function() return 1 end}
generate(panel)
generate(panel)
for _, animate in ipairs(panel.AutoAnims) do animate(panel) end
assert(calls.led_lamp_anim == nil and calls.custom_lamp_anim == nil)
for _, name in ipairs({"legacy", "smooth", "light", "shared", "override", "value"}) do
    assert(calls[name .. "_lamp_anim"] == 0, name)
end
mel.AnimateOverrides.test.led_lamp_anim = {0, 1, 7}
mel.ShowHideOverrides.test = {custom_lamp = function() return true end}
for _, animate in ipairs(panel.AutoAnims) do animate(panel) end
assert(calls.led_lamp_anim == 0 and calls.custom_lamp_anim == 0.75)
mel.AnimateOverrides.test.led_lamp_anim = nil
mel.ShowHideOverrides.test = nil
panel.active = true
panel.AutoAnims[panel.AutoAnimIndexes.led_lamp_anim](panel)
assert(calls.led_lamp_anim == 0)
panel.Hidden.override.led_lamp = false
panel.Hidden.override.custom_lamp = false
for _, animate in ipairs(panel.AutoAnims) do animate(panel) end
assert(calls.led_lamp_anim == 1 and calls.custom_lamp_anim == 0.75)
panel.Hidden = {}
panel.active = false
panel.AutoAnims[panel.AutoAnimIndexes.led_lamp_anim](panel)
assert(calls.led_lamp_anim == 0)
print("Client prop generation and button map tests passed")
