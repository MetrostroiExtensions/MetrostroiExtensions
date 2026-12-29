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
print("Client prop generation and button map tests passed")
