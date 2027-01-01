ENT.Type            = "anim"

ENT.Author          = "cralix"
ENT.Instructions    = "Spawns a train with settings"
ENT.Category		= "Metrostroi"

ENT.Spawnable       = false
ENT.AdminSpawnable  = false

-- Register bases before derived panels on the client. The server sends exactly
-- the same list, independently of the order returned by the filesystem.
return {
    "client/style.lua",
    "elements/base_option.lua",
    "elements/checkbox_option.lua",
    "elements/list_option.lua",
    "elements/slider_option.lua",
    "elements/sidebar_panel.lua",
    "elements/preset_creator_dialog.lua",
    "elements/preset_manager_dialog.lua",
    "panels/presets_menu.lua",
    "panels/action_bar.lua",
    "panels/sidebar.lua",
    "panels/options_panel.lua",
    "panels/frame.lua"
}
