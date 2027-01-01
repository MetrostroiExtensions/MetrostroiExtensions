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
MEL.DefineRecipe("base_backport", "gmod_subway_base")
RECIPE.BackportPriority = 1
RECIPE.Description = "This recipe backports changes for gmod_subway_base from metrostroi beta"
-- local C_DisableHUD          = GetConVar("metrostroi_disablehud")
local clientMethods, drawTrains
local C_SoftDraw = GetConVar("metrostroi_softdrawmultipier")
local C_DrawDebug = GetConVar("metrostroi_drawdebug")
local C_CabFOV              = GetConVar("metrostroi_cabfov")
local C_CabZ = GetConVar("metrostroi_cabz")
local C_FovDesired          = GetConVar("fov_desired")
-- local C_MinimizedShow       = GetConVar("metrostroi_minimizedshow")
function RECIPE:Init()
    if CLIENT then clientMethods, drawTrains = include("metrostroi/extensions/backports/wagon_methods.lua") end

    hook.Remove("PopulateToolMenu", "Metrostroi cpanel")
    -- Build admin panel
    local function AdminPanel(panel)
        if not LocalPlayer():IsAdmin() then return end
        panel:CheckBox(Metrostroi.GetPhrase("Panel.RequireThirdRail"), "metrostroi_train_requirethirdrail")
    end

    -- Build regular client panel
    local function ClientPanel(panel)
        panel:ClearControls()
        panel:SetPadding(0)
        panel:SetSpacing(0)
        panel:Dock(FILL)
        local Lang = vgui.Create("DComboBox")
        Lang:SetValue(Metrostroi.CurrentLanguageTable and Metrostroi.CurrentLanguageTable.lang or Metrostroi.GetPhrase("Panel.Language"))
        Lang:SetColor(color_black)
        for k, v in pairs(Metrostroi.Languages) do
            Lang:AddChoice(v.lang, k)
        end

        Lang.OnSelect = function(Lang, index, value, data)
            Metrostroi.ChoosedLang = data
            RunConsoleCommand("metrostroi_language", Metrostroi.ChoosedLang)
        end

        panel:AddItem(Lang)
        panel:ControlHelp(Metrostroi.GetPhrase("AuthorText"))
        if Metrostroi.HasPhrase("AuthorTextMetadmin") then panel:ControlHelp(Metrostroi.GetPhrase("AuthorTextMetadmin")) end
        panel:CheckBox(Metrostroi.GetPhrase("Panel.DrawCams"), "metrostroi_drawcams")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.DisableHUD"), "metrostroi_disablehud")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.DisableCamAccel"), "metrostroi_disablecamaccel")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.DisableHoverText"), "metrostroi_disablehovertext")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.DisableHoverTextP"), "metrostroi_disablehovertextpos")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.DisableSeatShadows"), "metrostroi_disableseatshadows")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.ScreenshotMode"), "metrostroi_screenshotmode")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.ShadowsHeadlight"), "metrostroi_shadows1")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.RedLights"), "metrostroi_shadows3")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.ShadowsOther"), "metrostroi_shadows2")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.PanelLights"), "metrostroi_shadows4")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.PanelSprites"), "metrostroi_sprites")
        local DRouteNumber = panel:TextEntry(Metrostroi.GetPhrase("Panel.RouteNumber"), "metrostroi_route_number")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.MinimizedShow"), "metrostroi_minimizedshow")
        panel:NumSlider(Metrostroi.GetPhrase("Panel.FOV"), "metrostroi_cabfov", 65, 100)
        panel:NumSlider(Metrostroi.GetPhrase("Panel.Z"), "metrostroi_cabz", -10, 10)
        panel:NumSlider(Metrostroi.GetPhrase("Panel.RenderDistance"), "metrostroi_renderdistance", 960, 3072)
        panel:NumSlider(Metrostroi.GetPhrase("Panel.RenderSignals"), "metrostroi_signal_distance", 6144, 16384)
        panel:Button(Metrostroi.GetPhrase("Panel.ReloadClient"), "metrostroi_reload_client", true)
        function DRouteNumber:OnChange()
            local oldval = self:GetValue()
            local NewValue = ""
            for i = 1, math.min(3, #oldval) do
                NewValue = NewValue .. ((oldval[i] or ""):upper():match("[%d]+") or "")
            end

            local oldpos = self:GetCaretPos()
            self:SetText(NewValue)
            self:SetCaretPos(math.min(#NewValue, oldpos, 3))
        end
    end

    local function ClientAdvanced(panel)
        panel:ClearControls()
        panel:SetPadding(0)
        panel:SetSpacing(0)
        panel:Dock(FILL)
        panel:CheckBox(Metrostroi.GetPhrase("Panel.DrawDebugInfo"), "metrostroi_drawdebug")
        panel:CheckBox(Metrostroi.GetPhrase("Panel.DrawSignalDebugInfo"), "metrostroi_drawsignaldebug")
        panel:Button(Metrostroi.GetPhrase("Panel.CheckAddons"), "metrostroi_addons_check")
        panel:Button(Metrostroi.GetPhrase("Panel.ReloadLang"), "metrostroi_language_reload", true)
        panel:NumSlider(Metrostroi.GetPhrase("Panel.SoftDraw"), "metrostroi_softdrawmultipier", 25, 400)
        panel:CheckBox(Metrostroi.GetPhrase("Panel.SoftReloadLang"), "metrostroi_language_softreload")
    end

    hook.Add("PopulateToolMenu", "Metrostroi cpanel", function()
        spawnmenu.AddToolMenuOption("Utilities", "Metrostroi", "metrostroi_admin_panel", Metrostroi.GetPhrase("Panel.Admin"), "", "", AdminPanel)
        spawnmenu.AddToolMenuOption("Utilities", "Metrostroi", "metrostroi_client_panel", Metrostroi.GetPhrase("Panel.Client"), "", "", ClientPanel)
        spawnmenu.AddToolMenuOption("Utilities", "Metrostroi", "metrostroi_clientadv_panel", Metrostroi.GetPhrase("Panel.ClientAdvanced"), "", "", ClientAdvanced)
    end)
end

function RECIPE:Inject(ent, entclass)
    ent.CustomThinks = ent.CustomThinks or {}
    ent.CustomSpawnerUpdates = ent.CustomSpawnerUpdates or {}
    local function destroySound(snd, nogc)
        if IsValid(snd) then snd:Stop() end
        if not nogc and snd and snd.__gc then snd:__gc() end
    end

    local function PauseBASS(snd)
        snd:Pause()
        snd:SetTime(0)
    end

    function ent.DestroySound(wagon, snd, nogc)
        destroySound(snd, nogc)
    end

    ent.LeftDoorPositions = {Vector(0, 0, 0)}
    ent.RightDoorPositions = {Vector(0, 0, 0)}
    ent.MirrorCams = {Vector(450, 71, 24), Angle(1, 180, 0), 15, Vector(450, -71, 24), Angle(1, 180, 0), 15,}
    function ent.CreateBASSSound(wagon, name, callback, noblock, onerr)
        if wagon.StopSounds or not wagon.ClientPropsInitialized or wagon.CreatingCSEnts then return end
        sound.PlayFile(Sound("sound/" .. name), "3d noplay mono" .. (noblock and " noblock" or ""), function(snd, err, errName)
            if not IsValid(wagon) then
                destroySound(snd)
                return
            end

            if err then
                wagon:DestroySound(snd)
                if err == 4 or err == 37 then wagon.StopSounds = true end
                if err ~= 41 then
                    MsgC(Color(255, 0, 0), Format("Sound:%s\n\tErrCode:%s, ErrName:%s\n", name, err, errName))
                    if onerr then callback(false) end
                elseif GetConVar("metrostroi_drawdebug"):GetInt() ~= 0 then
                    MsgC(Color(255, 255, 0), Format("Sound:%s\n\tBASS_ERROR_UNKNOWN (it's normal),ErrCode:%s, ErrName:%s\n", name, err, errName))
                    wagon:CreateBASSSound(name, callback)
                end
                return
            elseif not wagon.Sounds then
                wagon:DestroySound(snd)
                if onerr then callback(false) end
            else
                callback(snd)
            end
        end)
    end

    function ent.SetSoundState(wagon, soundid, volume, pitch, time)
        if wagon.StopSounds or not wagon.ClientPropsInitialized or wagon.CreatingCSEnts then return end
        local name = wagon.SoundNames and wagon.SoundNames[soundid]
        local tbl = wagon.SoundPositions[soundid]
        local looptbl = type(name) == "table" and name
        if looptbl and #name > 1 then --triple-looped sound
            if not wagon.Sounds.loop[soundid] then
                wagon.Sounds.loop[soundid] = {
                    state = false,
                    newstate = false,
                    pitch = 0
                }
            end

            local sndtbl = wagon.Sounds.loop[soundid]
            if volume > 0 then sndtbl.volume = volume end
            if pitch > 0 then sndtbl.pitch = pitch end
            for i, v in ipairs(name) do
                if not sndtbl[i] then sndtbl[i] = {} end
                if not IsValid(sndtbl[i].sound) and sndtbl[i].sound ~= false then
                    wagon:CreateBASSSound(v, function(snd)
                        if not snd then
                            destroySound(sndtbl[i].sound)
                            sndtbl[i].sound = nil
                            return
                        end

                        snd:SetPos(wagon:LocalToWorld(tbl[3]), wagon:GetAngles():Forward())
                        sndtbl[i].sound = snd
                        sndtbl[i].volume = volume > 0 and sndtbl.volume or volume or 0
                        wagon:SetBassParameters(snd, pitch, sndtbl[i].volume, tbl, i == 2)
                    end, true, true)

                    sndtbl[i].sound = false
                end
            end

            local state = volume > 0
            if sndtbl.state ~= state then
                sndtbl[1].state = state
                if not state then sndtbl[2].state = false end
                sndtbl[3].state = not state
                sndtbl.control = state and 1 or 3
                sndtbl.state = state
            end
        else
            if looptbl then name = name[1] end
            local snd = wagon.Sounds[soundid]
            if not IsValid(snd) and name and snd ~= false then
                wagon:CreateBASSSound(name, function(snd)
                    if not snd then
                        destroySound(wagon.Sounds[soundid])
                        wagon.Sounds[soundid] = nil
                        return
                    end

                    wagon.Sounds[soundid] = snd
                    wagon.Sounds.isloop[soundid] = true
                    wagon:SetBassParameters(snd, pitch, volume, tbl, looptbl and looptbl.loop)
                end, true, true)

                wagon.Sounds[soundid] = false
                return
            end

            if not IsValid(snd) then return end
            if volume <= 0 or pitch <= 0 then
                if snd:GetTime() > 0 then PauseBASS(snd) end
                return
            end

            if snd:GetState() ~= GMOD_CHANNEL_PLAYING then
                if timeout then snd:SetTime(time) end
                snd:Play()
            end

            snd:SetPlaybackRate(pitch)
            if tbl and tbl[4] then
                snd:SetVolume(tbl[4] * volume)
            else
                snd:SetVolume(volume)
            end
        end
    end

    if SERVER then
        function ent.PlayOnce(wagon, soundid, location, range, pitch, randoff)
            if wagon.OnPlay then soundid, location, range, pitch = wagon:OnPlay(soundid, location, range, pitch) end
            net.Start("metrostroi_client_sound", true)
            net.WriteEntity(wagon)
            net.WriteString(soundid)
            net.WriteString(location or "")
            net.WriteFloat(range or 0.8)
            net.WriteUInt((pitch or 1) * 100, 9)
            net.SendPAS(wagon:GetPos())
        end
    else
        function ent.PlayOnceFromPos(wagon, id, sndname, volume, pitch, min, max, location)
            if wagon.StopSounds or not wagon.ClientPropsInitialized or wagon.CreatingCSEnts then return end
            wagon:DestroySound(wagon.Sounds[id], true)
            wagon.Sounds[id] = nil
            if sndname == "_STOP" then return end
            wagon.SoundPositions[id] = {min, max, location}
            wagon:CreateBASSSound(sndname, function(snd)
                wagon.Sounds[id] = snd
                wagon:SetBassParameters(wagon.Sounds[id], pitch, volume, wagon.SoundPositions[id], false)
                snd:Play()
            end)
        end
    end

    if CLIENT then
        for name, method in pairs(clientMethods) do ent[name] = method end
        hook.Add("PostDrawTranslucentRenderables", "metrostroi_base_draw", drawTrains)

        hook.Remove("CalcView", "Metrostroi_TrainView")
        hook.Add("CalcVehicleView", "Metrostroi_TrainView_EXT", function(seat, ply, tbl)
            local train = ply.InMetrostroiTrain
            if not IsValid(train) then return end
            if seat:GetThirdPersonMode() and train.MirrorCams[1] then
                local trainAng = tbl.angles - train:GetAngles()
                if trainAng.y > 180 then trainAng.y = trainAng.y - 360 end
                if trainAng.y < -180 then trainAng.y = trainAng.y + 360 end
                if trainAng.y > 0 then
                    train.CamPos = train:LocalToWorld(train.MirrorCams[1])
                    train.CamAngles = train:LocalToWorldAngles(train.MirrorCams[2])
                    return {
                        origin = train.CamPos,
                        angles = train.CamAngles,
                        fov = train.MirrorCams[3],
                    }
                else
                    train.CamPos = train:LocalToWorld(train.MirrorCams[4])
                    train.CamAngles = train:LocalToWorldAngles(train.MirrorCams[5])
                    return {
                        origin = train.CamPos,
                        angles = train.CamAngles,
                        fov = train.MirrorCams[6],
                    }
                end
            elseif train.CurrentCamera > 0 and train.Cameras[train.CurrentCamera] then
                local camera = train.Cameras[train.CurrentCamera]
                train.CamPos = train:LocalToWorld(camera[1])
                local tFov = tbl.fov / C_FovDesired:GetFloat() * C_CabFOV:GetFloat()
                return {
                    origin = train.CamPos,
                    angles = tbl.angles, --+train:LocalToWorldAngles(camera[2]),
                    fov = tFov,
                }
            else
                train.CamPos = train:LocalToWorld(train:WorldToLocal(tbl.origin) + Vector(train.HeadAcceleration, 0, C_CabZ:GetFloat()))
                local tFov = tbl.fov / C_FovDesired:GetFloat() * C_CabFOV:GetFloat()
                return {
                    origin = train.CamPos,
                    angles = tbl.angles, --target_ang+train.CamAnglesComp,
                    fov = tFov,
                }
            end
            return
        end)

        local function isValidTrainDriver(ply)
            if IsValid(ply.InMetrostroiTrain) then return ply.InMetrostroiTrain end
            local weapon = IsValid(LocalPlayer():GetActiveWeapon()) and LocalPlayer():GetActiveWeapon():GetClass()
            if weapon ~= "train_kv_wrench" and weapon ~= "train_kv_wrench_gold" then return end
            local train = util.TraceLine({
                start = LocalPlayer():GetPos(),
                endpos = LocalPlayer():GetPos() - LocalPlayer():GetAngles():Up() * 100,
                filter = function(wagon) if wagon.ButtonMap ~= nil then return true end end
            }).Entity

            if not IsValid(train) then
                train = util.TraceLine({
                    start = LocalPlayer():EyePos(),
                    endpos = LocalPlayer():EyePos() + LocalPlayer():EyeAngles():Forward() * 300,
                    filter = function(wagon) if wagon.ButtonMap ~= nil then return true end end
                }).Entity
            end
            return IsValid(train) and train, true
        end

        local function LinePlaneIntersect(PlanePos, PlaneNormal, LinePos, LineDir)
            local dot = LineDir:Dot(PlaneNormal)
            local fac = LinePos - PlanePos
            local dis = -PlaneNormal:Dot(fac) / dot
            return LineDir * dis + LinePos
        end

        local function findAimButton(ply, train)
            local panel, panelDist = nil, 1e9
            for kp, pan in pairs(train.ButtonMap) do
                if not train:ShouldDrawPanel(kp) then continue end
                --If player is looking at this panel
                if pan.aimedAt and (pan.buttons or pan.sensor or pan.mouse) and pan.aimedAt < panelDist then
                    panel = pan
                    panelDist = pan.aimedAt
                end
            end

            if not panel then return false end
            if panel.aimX and panel.aimY and (panel.sensor or panel.mouse) and math.InRangeXY(panel.aimX, panel.aimY, 0, 0, panel.width, panel.height) then return false, panel.aimX, panel.aimY, panel.system end
            if not panel.buttons then return false end
            local buttonTarget
            for _, button in pairs(panel.buttons) do
                if (train.Hidden[button.PropName] or train.Hidden.button[button.PropName]) and (not train.ClientProps[button.PropName] or not train.ClientProps[button.PropName].config or not train.ClientProps[button.PropName].config.staylabel) then continue end
                if (train.Hidden[button.ID] or train.Hidden.button[button.ID]) and (not train.ClientProps[button.ID] or not train.ClientProps[button.ID].config or not train.ClientProps[button.ID].config.staylabel) then continue end
                if button.w and button.h then
                    if panel.aimX >= button.x and panel.aimX <= button.x + button.w and panel.aimY >= button.y and panel.aimY <= button.y + button.h then
                        buttonTarget = button
                        --table.insert(foundbuttons,{button,panel.aimedAt})
                    end
                else
                    --If the aim location is withing button radis
                    local dist = math.Distance(button.x, button.y, panel.aimX, panel.aimY)
                    if dist < (button.radius or 10) then
                        buttonTarget = button
                        --table.insert(foundbuttons,{button,panel.aimedAt})
                    end
                end
            end

            if not buttonTarget then return false end
            return buttonTarget
        end

        local function WorldToScreen(vWorldPos, vPos, vScale, aRot)
            vWorldPos = vWorldPos - vPos
            vWorldPos:Rotate(Angle(0, -aRot.y, 0))
            vWorldPos:Rotate(Angle(-aRot.p, 0, 0))
            vWorldPos:Rotate(Angle(0, 0, -aRot.r))
            return vWorldPos.x / vScale, -vWorldPos.y / vScale
        end

        hook.Remove("Think", "metrostroi-cabin-panel")
        hook.Add("Think", "metrostroi-cabin-panel", function()
            local ply = LocalPlayer()
            if not IsValid(ply) then return end
            toolTipText = nil
            drawCrosshair = false
            canDrawCrosshair = false
            local train, outside = isValidTrainDriver(ply)
            if not IsValid(train) then return end
            if gui.IsConsoleVisible() or gui.IsGameUIVisible() or IsValid(vgui.GetHoveredPanel()) and not vgui.IsHoveringWorld() and vgui.GetHoveredPanel():GetParent() ~= vgui.GetWorldPanel() then return end
            if train.ButtonMap ~= nil then
                canDrawCrosshair = true
                local plyaimvec
                if outside then
                    plyaimvec = ply:GetAimVector()
                else
                    local x, y = input.GetCursorPos()
                    --plyaimvec = util.AimVector( train.CamAngles, train.CamFOV,x,y,ScrW(),ScrH())
                    --plyaimvec = ply:GetAimVector()
                    plyaimvec = gui.ScreenToVector(x, y) -- ply:GetAimVector() is unreliable when in seats
                end

                -- Loop trough every panel
                for k2, panel in pairs(train.ButtonMap) do
                    if not train:ShouldDrawPanel(kp2) then continue end
                    local pang = train:LocalToWorldAngles(panel.ang)
                    if plyaimvec:Dot(pang:Up()) < 0 then
                        local campos = not outside and train.CamPos or ply:EyePos()
                        local ppos = train:LocalToWorld(panel.pos) -- - Vector(math.Round((not outside and train.HeadAcceleration or 0),2),0,0))
                        local isectPos = LinePlaneIntersect(ppos, pang:Up(), campos, plyaimvec)
                        local localx, localy = WorldToScreen(isectPos, ppos, panel.scale, pang)
                        panel.aimX = localx
                        panel.aimY = localy
                        if plyaimvec:Dot(isectPos - campos) / (isectPos - campos):Length() > 0 and localx > 0 and localx < panel.width and localy > 0 and localy < panel.height then
                            panel.aimedAt = isectPos:Distance(campos)
                            drawCrosshair = panel.aimedAt
                        else
                            panel.aimedAt = false
                        end

                        panel.outside = outside
                    else
                        panel.aimedAt = false
                    end
                end

                -- Tooltips
                local ttdelay = GetConVar("metrostroi_tooltip_delay"):GetFloat()
                if GetConVar("metrostroi_disablehovertext"):GetInt() == 0 and ttdelay and ttdelay >= 0 then
                    local button = findAimButton(ply, train)
                    --print(train.ClientProps[button.ID].button)
                    if button and ((train.Hidden[button.ID] or train.Hidden[button.PropName]) and (not train.ClientProps[button.ID].config or not train.ClientProps[button.ID].config.staylabel) or (train.Hidden.button[button.ID] or train.Hidden.button[button.PropName]) and (not train.ClientProps[button.PropName].config or not train.ClientProps[button.PropName].config.staylabel)) then return end
                    if button ~= lastAimButton then
                        lastAimButtonChange = CurTime()
                        lastAimButton = button
                    end

                    if button then
                        if ttdelay == 0 or CurTime() - lastAimButtonChange > ttdelay then
                            if C_DrawDebug:GetInt() > 0 then
                                toolTipText, toolTipColor = button.ID, Color(255, 0, 255)
                            elseif button.plombed then
                                toolTipText, _, toolTipColor = button.plombed(train)
                            else
                                toolTipText, toolTipColor = button.tooltip
                            end

                            --[[toolTipPosition = nil
                            if button.tooltipState then
                                local newTT,newTTpos = button.tooltipState(train)
                                toolTipText = toolTipText..newTT
                                toolTipPosition = Metrostroi.GetPhrase(newTTpos)
                            end]]
                            if GetConVar("metrostroi_disablehovertextpos"):GetInt() == 0 and button.tooltipState and button.tooltip then toolTipText = toolTipText .. button.tooltipState(train) end
                        end
                    end
                end
            end
        end)

        hook.Remove("HUDPaint", "metrostroi-draw-crosshair-tooltip")
        hook.Add("HUDPaint", "metrostroi-draw-crosshair-tooltip", function()
            --if not drawCrosshair then return end
            if IsValid(LocalPlayer()) then
                local scrX, scrY = ScrW(), ScrH()
                if canDrawCrosshair then surface.DrawCircle(scrX / 2, scrY / 2, 4.1, drawCrosshair and Color(255, 0, 0) or Color(255, 255, 150)) end
                if toolTipText ~= nil then
                    surface.SetFont("MetrostroiLabels")
                    local w, h = surface.GetTextSize("SomeText")
                    local height = h * 1.1
                    local texts = string.Explode("\n", toolTipText)
                    surface.SetDrawColor(0, 0, 0, 125)
                    for i, v in ipairs(texts) do
                        local y = scrY / 2 + height * i
                        if #v == 0 then continue end
                        local w2, h2 = surface.GetTextSize(v)
                        surface.DrawRect(scrX / 2 - w2 / 2 - 5, scrY / 2 - h2 / 2 + height * i, w2 + 10, h2)
                        --[[if toolTipPosition and i==#texts then
                            local st,en = v:find(toolTipPosition)
                            local textSt,textEn = v:sub(1,st-1),v:sub(en+1,-1)
                            local x1 = 0-w2/2
                            local x2 = surface.GetTextSize(textSt)-w2/2
                            local x3 = surface.GetTextSize(textSt)+surface.GetTextSize(toolTipPosition)-w2/2
                            draw.SimpleText(textSt,"MetrostroiLabels",scrX/2+x1,y, toolTipColor or Color(255,255,255),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
                            draw.SimpleText(toolTipPosition,"MetrostroiLabels",scrX/2+x2,y, toolTipColor or Color(0,255,0),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
                            draw.SimpleText(textEn,"MetrostroiLabels",scrX/2+x3,y, toolTipColor or Color(255,255,255),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
                            Metrostroi.DrawLine(scrX/2+x2,y+h/2-3,scrX/2+x3,y+h/2-3,toolTipColor or Color(0,255,0),1)
                        else]]
                        draw.SimpleText(v, "MetrostroiLabels", scrX / 2, y, toolTipColor or Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                        --end
                    end
                    --[[
                    local w1 = surface.GetTextSize(text1)
                    local w2 = surface.GetTextSize(text2)

                    surface.SetTextColor(toolTipColor or Color(255,255,255))
                    surface.SetTextPos((scrX-w1)/2,scrY/2+10)
                    surface.DrawText(text1)
                    surface.SetTextPos((scrX-w2)/2,scrY/2+30)
                    surface.DrawText(text2)]]
                end
            end
        end)

        hook.Remove("EntityRemoved", "metrostroi_bass_disable")
        hook.Add("EntityRemoved", "metrostroi_bass_disable", function(wagon)
            if wagon.BASSSounds then
                for k, v in pairs(wagon.BASSSounds) do
                    wagon:DestroySound(v)
                    wagon.BASSSounds[k] = nil
                end
            end
        end)

        -- A reload replaces this hook, but existing wagons may still call
        -- the previous CreateCSEnts. Both generations must see the reset.
        local budget = MEL._ClientPropSpawnBudget or {started = SysTime(), count = 0}
        MEL._ClientPropSpawnBudget = budget
        hook.Remove("Think", "SpwanElasped")
        hook.Add("Think", "SpawnElasped", function()
            budget.started = SysTime()
            budget.count = 0
        end)

        function ent.CreateCSEnts(wagon)
            local mul = C_SoftDraw:GetFloat() / 100
            local time = mul * 0.01
            if wagon.ClientPropsOv then
                for k in pairs(wagon.ClientPropsOv) do
                    if k ~= "BaseClass" and not IsValid(wagon.ClientEnts[k]) and wagon:SpawnCSEnt(k) and SysTime() - budget.started > time then return false end
                end
            end

            for k in pairs(wagon.ClientProps) do
                if k ~= "BaseClass" and not IsValid(wagon.ClientEnts[k]) then
                    if budget.count * mul * 3 > 4 and SysTime() - budget.started > time then return false end
                    if wagon:SpawnCSEnt(k) then budget.count = budget.count + 1 end
                end
            end
            return true
        end

        function ent.CanDrawThings(wagon)
            return not LocalPlayer().InMetrostroiTrain or wagon == LocalPlayer().InMetrostroiTrain
        end

        local function enableDebug()
            if C_DrawDebug:GetInt() > 0 then
                -- if false then
                hook.Add("PostDrawTranslucentRenderables", "MetrostroiTrainDebug", function(bDrawingDepth, bDrawingSkybox)
                    if bDrawingSkybox then return end
                    for wagon in pairs(Metrostroi.SpawnedTrains) do
                        -- Debug draw for buttons
                        if wagon.ButtonMap ~= nil then
                            draw.NoTexture()
                            for kp, panel in pairs(wagon.ButtonMap) do
                                if kp ~= "BaseClass" and LocalPlayer():GetPos():DistToSqr(wagon:LocalToWorld(panel.pos)) < 262144 then
                                    wagon:DrawOnPanel(kp, function()
                                        surface.SetDrawColor(0, 0, 255)
                                        if not wagon:ShouldDrawPanel(kp) then surface.SetDrawColor(255, 0, 0) end
                                        surface.DrawOutlinedRect(0, 0, panel.width, panel.height)
                                        if panel.aimX and panel.aimY then
                                            surface.SetTextColor(255, 255, 255)
                                            surface.SetFont("BudgetLabel")
                                            surface.SetTextPos(panel.width / 2, 5)
                                            surface.DrawText(string.format("%d %d", panel.aimX, panel.aimY))
                                        end

                                        --surface.SetDrawColor(255,255,255)
                                        --surface.DrawRect(0,0,panel.width,panel.height)
                                        if panel.buttons then
                                            surface.SetAlphaMultiplier(0.2)
                                            if wagon.HiddenPanels[kp] then surface.SetAlphaMultiplier(0.1) end
                                            for kb, button in pairs(panel.buttons) do
                                                if wagon.Hidden[button.PropName] or wagon.Hidden[button.ID] or wagon.Hidden.anim[button.PropName] or wagon.Hidden.anim[button.ID] or wagon.Hidden.button[button.PropName] or wagon.Hidden.button[button.ID] then
                                                    surface.SetDrawColor(255, 255, 0)
                                                elseif wagon.Hidden[kb] or wagon.Hidden.anim[kb] then
                                                    surface.SetDrawColor(255, 255, 0)
                                                elseif wagon.HiddenPanels[kp] then
                                                    surface.SetDrawColor(100, 0, 0)
                                                elseif not button.ID or button.ID[1] == "!" then
                                                    surface.SetDrawColor(25, 40, 180)
                                                elseif button.state then
                                                    surface.SetDrawColor(255, 0, 0)
                                                else
                                                    surface.SetDrawColor(0, 255, 0)
                                                end

                                                if button.w and button.h then
                                                    surface.DrawRect(button.x, button.y, button.w, button.h)
                                                    surface.DrawRect(button.x + button.w / 2 - 8, button.y + button.h / 2 - 8, 16, 16)
                                                else
                                                    wagon:DrawCircle(button.x, button.y, button.radius or 10)
                                                    surface.DrawRect(button.x - 8, button.y - 8, 16, 16)
                                                end
                                            end

                                            --Gotta reset this otherwise the qmenu draws transparent as well
                                            surface.SetAlphaMultiplier(1)
                                        end
                                    end, true)
                                end
                            end
                        end
                    end
                end)
            else
                hook.Remove("PostDrawTranslucentRenderables", "MetrostroiTrainDebug")
            end
        end

        hook.Remove("PostDrawTranslucentRenderables", "MetrostroiTrainDebug")
        cvars.AddChangeCallback("metrostroi_drawdebug", enableDebug)
        enableDebug()
        function ent.Initialize(wagon)
            -- Create clientside props
            wagon.ClientEnts = {}
            wagon.HiddenPanels = {}
            wagon.HiddenPanelsDistance = {}
            wagon.HiddenLamps = {}
            wagon.Hidden = {
                anim = {},
                button = {},
                override = {},
            }

            wagon.Anims = {}
            wagon.SmoothHide = {}
            -- Create sounds
            wagon:InitializeSounds()
            wagon.Sounds = {
                loop = {},
                isloop = {},
            }

            wagon.CurrentCamera = 0
            wagon.Sprites = {}
            if wagon.NoTrain then return end
            wagon.ButtonMapMatrix = {}
            -- Passenger models
            wagon.PassengerEnts = {}
            wagon.PassengerEntsStucked = {}
            wagon.PassengerPositions = {}
            --wagon.HiddenQuele = {}
            -- Systems defined in the train
            wagon.Systems = {}
            -- Initialize train systems
            wagon:InitializeSystems()
            MEL._InitBackportLights(wagon)

            --wagon:EntIndex()
            wagon.PassengerModels = {"models/metrostroi/passengers/f1.mdl", "models/metrostroi/passengers/f2.mdl", "models/metrostroi/passengers/f3.mdl", "models/metrostroi/passengers/f4.mdl", "models/metrostroi/passengers/m1.mdl", "models/metrostroi/passengers/m2.mdl", "models/metrostroi/passengers/m4.mdl", "models/metrostroi/passengers/m5.mdl",}
            wagon.WagonNumber = 0
            wagon:PostInitializeSystems()
            wagon.TunnelCoeff = 0
            wagon.StreetCoeff = 0
            wagon.Street = 0
        end

        function ent.OnRemove(wagon, nfinal)
            wagon.RenderBlock = RealTime()
            if nfinal then
                drawCrosshair = false
                canDrawCrosshair = false
                toolTipText = nil
            end

            wagon:RemoveCSEnts()
            wagon.RenderClientEnts = false
            for _, v in pairs(wagon.Sounds) do
                if type(v) ~= "function" and type(v) ~= "table" then wagon:DestroySound(v) end
            end

            for k, v in pairs(wagon.Sounds.loop) do
                for i, sndt in ipairs(v) do
                    wagon:DestroySound(sndt.sound)
                end
            end

            for _, v in pairs(wagon.PassengerEnts or {}) do
                SafeRemoveEntity(v)
            end

            for _, v in pairs(wagon.PassengerEntsStucked or {}) do
                SafeRemoveEntity(v)
            end

            if wagon.GUILocker then wagon:BlockInput(false) end
            wagon.Sounds = {
                loop = {},
                isloop = {}
            }

            wagon.PassengerEnts = {}
            wagon.PassengerEntsStucked = {}
            wagon.DisableSeatShadows = nil
        end

        hook.Remove("KeyPress", "MetrostroiStarted")
        hook.Add("KeyPress", "MetrostroiStarted", function(_, key)
            if key ~= IN_FORWARD and key ~= IN_BACK and key ~= IN_MOVELEFT and key ~= IN_MOVERIGHT then return end
            hook.Add("Think", "MetrostroiStarted", function()
                if MetrostroiStarted == nil then
                    MetrostroiStarted = RealTime()
                elseif MetrostroiStarted == true or MetrostroiStarted and RealTime() - MetrostroiStarted > 3 then
                    MetrostroiStarted = true
                    hook.Remove("Think", "MetrostroiStarted")
                end
            end)

            hook.Remove("KeyPress", "MetrostroiStarted")
        end)

        hook.Remove("Think", "metrostroi_mouse_handle")
        local OldTrainHandle, OldSeat
        hook.Add("Think", "metrostroi_mouse_handle", function()
            local train, outside = isValidTrainDriver(LocalPlayer())
            if outside then train = nil end
            if OldTrainHandle ~= train then
                if IsValid(OldTrainHandle) and OldTrainHandle.BlockInput then OldTrainHandle:BlockInput(false) end
                if IsValid(train) and train.BlockInput then train:BlockInput(train.HandleMouseInput) end
                if IsValid(train) then
                    OldSeat = LocalPlayer():GetVehicle()
                elseif IsValid(OldSeat) then
                    OldSeat.CalcAbsolutePosition = OldSeat.OldCalcAbsolutePosition or OldSeat.CalcAbsolutePosition
                    OldSeat.OldCalcAbsolutePosition = nil
                    OldSeat = nil
                end

                OldTrainHandle = train
            end
        end)

        function ent.Animate(wagon, clientProp, value, min, max, speed, damping, stickyness)
            local id = clientProp
            local anims = wagon.Anims
            if not anims[id] then
                anims[id] = {}
                anims[id].val = value
                anims[id].value = min + (max - min) * value
                anims[id].V = 0.0
                anims[id].block = false
                anims[id].stuck = false
                anims[id].P = value
            end

            if wagon.Hidden[id] or wagon.Hidden.anim[id] then return 0 end
            if anims[id].Ignore then
                if RealTime() - anims[id].Ignore < 0 then
                    return anims[id].value
                else
                    anims[id].Ignore = nil
                end
            end

            local val = anims[id].val
            if value ~= val then anims[id].block = false end
            if anims[id].block then
                if anims[id].reload and IsValid(wagon.ClientEnts[clientProp]) then
                    wagon.ClientEnts[clientProp]:SetPoseParameter("position", anims[id].value)
                    anims[id].reload = false
                end
                return anims[id].value --min + (max-min)*anims[id].val
            end

            --if wagon["_anim_old_"..id] == value then return wagon["_anim_old_"..id] end
            -- Generate sticky value
            if stickyness and damping then
                if math.abs(anims[id].P - value) < stickyness and anims[id].stuck then
                    value = anims[id].P
                    anims[id].stuck = false
                else
                    anims[id].P = value
                end
            end

            local dT = FrameTime() --wagon.DeltaTime
            if damping == false then
                local dX = speed * dT
                if value > val then val = val + dX end
                if value < val then val = val - dX end
                if math.abs(value - val) < dX then
                    val = value
                    anims[id].V = 0
                else
                    anims[id].V = dX
                end
            else
                -- Prepare speed limiting
                local delta = math.abs(value - val)
                local max_speed = 1.5 * delta / dT
                local max_accel = 0.5 / dT
                -- Simulate
                local dX2dT = (speed or 128) * (value - val) - anims[id].V * (damping or 8.0)
                if dX2dT > max_accel then dX2dT = max_accel end
                if dX2dT < -max_accel then dX2dT = -max_accel end
                anims[id].V = anims[id].V + dX2dT * dT
                if anims[id].V > max_speed then anims[id].V = max_speed end
                if anims[id].V < -max_speed then anims[id].V = -max_speed end
                val = math.max(0, math.min(1, val + anims[id].V * dT))
                -- Check if value got stuck
                if math.abs(dX2dT) < 0.001 and stickyness and dT > 0 then anims[id].stuck = true end
            end

            local retval = min + (max - min) * val
            if IsValid(wagon.ClientEnts[clientProp]) then wagon.ClientEnts[clientProp]:SetPoseParameter("position", retval) end
            if math.abs(anims[id].V) == 0 and math.abs(val - value) == 0 and not anims[id].stuck then anims[id].block = true end
            anims[id].val = val
            anims[id].oldival = value
            anims[id].oldspeed = speed
            anims[id].value = retval
            return retval
        end

        function ent.ShowHide(wagon, clientProp, value, over)
            if wagon.Hidden.override[clientProp] then return end
            if value == true and (wagon.Hidden[clientProp] or over) then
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

        function ent.SetLightPower(wagon, index, power, brightness)
            if wagon.HiddenLamps[index] then return end
            local lightData = wagon.LightsOverride[index] or wagon.Lights[index]
            if not lightData then return end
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

            if power and IsValid(wagon.GlowingLights[index]) then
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
                    local brightness = brightness * (lightData.brightness or 0.5)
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

            if IsValid(wagon.GlowingLights[index]) then wagon.GlowingLights[index]:Remove() end
            wagon.GlowingLights[index] = nil
            wagon.LightBrightness[index] = brightness
            if not power then return end
            -- Create light
            if lightData[1] == "light" or lightData[1] == "glow" then
                local light = ents.CreateClientside("gmod_train_sprite")
                light:SetPos(wagon:LocalToWorld(lightData[2]))
                --light:SetLocalAngles(lightData[3])
                -- Set parameters
                local brightness = brightness * (lightData.brightness or 0.5)
                light:SetColor(lightData[4])
                light:SetBrightness(brightness)
                light:SetTexture((lightData.texture or "sprites/light_glow02") .. ".vmt", lightData[1] == "light")
                light:SetSize(lightData.scale or 1.0)
                light:Set3D(false)
                wagon.GlowingLights[index] = light
            elseif lightData[1] == "headlight" and (not lightData.backlight or wagon.RedLights) and (not lightData.panellight or wagon.OtherLights) then
                local light = ProjectedTexture()
                light:SetPos(wagon:LocalToWorld(lightData[2]))
                light:SetAngles(wagon:LocalToWorldAngles(lightData[3]))
                --light:SetParent(wagon)
                --light:SetLocalPos(lightData[2])
                --light:SetLocalAngles(lightData[3])
                -- Set parameters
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
                -- Set Brightness
                light:SetBrightness(brightness * (lightData.brightness or 1.25))
                light:SetColor(lightData[4])
                light:SetTexture(lightData.texture or "effects/flashlight001")
                -- Turn light on
                light:Update() --"effects/flashlight/caustics"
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

    if SERVER then
        local C_MaxWagons = GetConVar("metrostroi_maxwagons")
        local C_MaxTrains = GetConVar("metrostroi_maxtrains")
        local C_MaxTrainsOnPly = GetConVar("metrostroi_maxtrains_onplayer")
        function ent.Initialize(wagon)
            wagon.Joints = {}
            wagon.JointPositions = {}
            if wagon:GetModel() == "models/error.mdl" then wagon:SetModel("models/props_lab/reciever01a.mdl") end
            if not wagon.NoPhysics then
                wagon:PhysicsInit(SOLID_VPHYSICS)
                wagon:SetMoveType(MOVETYPE_VPHYSICS)
                wagon:SetSolid(SOLID_VPHYSICS)
            else
                wagon:SetSolid(SOLID_VPHYSICS)
            end

            wagon:SetUseType(SIMPLE_USE)
            -- Prop-protection related
            if CPPI and IsValid(wagon.Owner) then wagon:CPPISetOwner(wagon.Owner) end
            -- Entities that belong to train and must be cleaned up later
            wagon.TrainEntities = {}
            -- All the sitting positions in train
            wagon.Seats = {}
            -- List of headlights, dynamic lights, sprite lights
            wagon.Lights = {}
            -- Load sounds
            wagon:InitializeSounds()
            if wagon.NoTrain then return end
            -- Possible number of train wires
            wagon.TrainWireCount = wagon.TrainWireCount or 36
            -- Train wires
            wagon:ResetTrainWires()
            wagon:UpdateWagonList()
            wagon:ChooseTrainWireLeader()
            wagon:GenerateWagonNumber()
            -- Systems defined in the train
            wagon.Systems = {}
            -- Initialize train systems
            wagon:InitializeSystems()
            -- Initialize highspeed interface
            wagon:InitializeHighspeedLayout()
            -- Add telemetry recording module if required
            if GetConVar("metrostroi_write_telemetry"):GetInt() == 1 then wagon:LoadSystem("Telemetry") end
            wagon:LoadSystem("FailSim")
            if Wire_CreateInputs then
                -- Initialize wire interface
                wagon.WireIOSystems = wagon.WireIOSystems or {"KV", "ALSCoil", "Pneumatic"}
                wagon.WireIOIgnoreList = wagon.WireIOIgnoreList or {"ALSCoilEnabled", "ALSCoilRealF5"}
                local inputs = {}
                local outputs = {}
                local inputTypes = {}
                local outputTypes = {}
                local ignoreOutputs = {}
                for k, v in pairs(wagon.WireIOIgnoreList) do
                    ignoreOutputs[v] = true
                end

                for _, name in pairs(wagon.WireIOSystems) do
                    local v = wagon.Systems[name]
                    if v then
                        local i = v:Inputs()
                        local o = v:Outputs()
                        for _, v2 in pairs(i) do
                            if type(v2) == "string" then
                                local name = (v.Name or "") .. v2
                                if not ignoreOutputs[name] then
                                    table.insert(inputs, name)
                                    table.insert(inputTypes, "NORMAL")
                                end
                            elseif type(v2) == "table" then
                                local name = (v.Name or "") .. v2[1]
                                if not ignoreOutputs[name] then
                                    table.insert(inputs, name)
                                    table.insert(inputTypes, v2[2])
                                end
                            else
                                ErrorNoHalt("Invalid wire input for metrostroi subway entity")
                            end
                        end

                        for _, v2 in pairs(o) do
                            if type(v2) == "string" then
                                local name = (v.Name or "") .. v2
                                if not ignoreOutputs[name] then
                                    table.insert(outputs, (v.Name or "") .. v2)
                                    table.insert(outputTypes, "NORMAL")
                                end
                            elseif type(v2) == "table" then
                                local name = (v.Name or "") .. v2[1]
                                if not ignoreOutputs[name] then
                                    table.insert(outputs, (v.Name or "") .. v2[1])
                                    table.insert(outputTypes, v2[2])
                                end
                            else
                                ErrorNoHalt("Invalid wire output for metrostroi subway entity")
                            end
                        end
                    end
                end

                -- Add input for a custom driver seat
                table.insert(inputs, "DriverSeat")
                table.insert(inputTypes, "ENTITY")
                -- Add input for wrench
                table.insert(inputs, "DriversWrenchPresent")
                table.insert(inputTypes, "NORMAL")
                -- Add I/O for train wires
                if wagon.SubwayTrain then
                    --for i=1,wagon.TrainWireCount do
                    for i = 1, 20 do
                        table.insert(inputs, "TrainWire" .. i)
                        table.insert(inputTypes, "NORMAL")
                        table.insert(outputs, "TrainWire" .. i)
                        table.insert(outputTypes, "NORMAL")
                    end
                end

                wagon.Inputs = WireLib.CreateSpecialInputs(wagon, inputs, inputTypes)
                wagon.Outputs = WireLib.CreateSpecialOutputs(wagon, outputs, outputTypes)
            else
                wagon.WireIOSystems = {}
                wagon.WireIOIgnoreList = {}
            end

            -- Setup drivers controls
            wagon.ButtonBuffer = {}
            wagon.KeyBuffer = {}
            wagon.KeyMap = {}
            -- Override for if drivers wrench is present
            wagon.DriversWrenchPresent = false
            -- External interaction areas
            wagon.InteractionAreas = {}
            -- Joystick module support
            if joystick then wagon.JoystickBuffer = {} end
            wagon.DebugVars = {}
            -- Cross-connections in train wires
            wagon.TrainWireCrossConnections = {}
            wagon.TrainWireInverts = {}
            wagon.TrainWireWritersID = {}
            wagon.TrainWireTurbostroi = {}
            -- Overrides for train wire values from wiremod interface and special concommand
            wagon.TrainWireOverrides = {}
            wagon.TrainWireOutside = {}
            wagon.TrainWireOutsideFrom = {}
            -- Is this train 'odd' or 'even' in coupled set
            wagon.TrainCoupledIndex = 0
            -- Speed and acceleration of train
            wagon.Speed = 0
            wagon.SpeedSign = 0
            wagon.Acceleration = 0
            -- Initialize train
            if Turbostroi and not wagon.NoPhysics and not wagon.DontAccelerateSimulation then Turbostroi.InitializeTrain(wagon) end
            if not Turbostroi or wagon.DontAccelerateSimulation then wagon.DataCache = {} end
            -- Passenger related data (must be set by derived trains to allow boarding)
            wagon.LeftDoorsOpen = false
            --wagon.LeftDoorsBlocked = false
            wagon.PrevLeftDoorsOpening = false
            wagon.LeftDoorsOpening = false
            wagon.RightDoorsOpen = false
            --wagon.RightDoorsBlocked = false
            wagon.PrevRightDoorsOpening = false
            wagon.RightDoorsOpening = false
            -- Get default train mass
            if IsValid(wagon:GetPhysicsObject()) then wagon.NormalMass = wagon:GetPhysicsObject():GetMass() end
            SetGlobalInt("metrostroi_train_count", Metrostroi.TrainCount())
            net.Start("MetrostroiTrainCount")
            net.Broadcast()
            wagon.FailSim:TriggerInput("TrainWires", wagon.TrainWireCount)
            wagon:FindFineSkin()
            -- Initialize train systems
            wagon:PostInitializeSystems()
            for k, v in pairs(wagon.CustomSpawnerUpdates) do
                if k ~= "BaseClass" then v(wagon) end
            end
        end

        function ent.ElectricConnected(wagon, train, isRear)
            if not IsValid(train) then return end
            local conf = wagon.SubwayTrain
            if isRear then
                local rT = wagon.RearTrain
                local rC = rT.SubwayTrain
                if not IsValid(rT) then return end
                local rTIsFront = rT.FrontTrain == train
                if rTIsFront and rC and rC.NoFrontEKK then return end
                if rC and conf and conf.EKKType ~= rC.EKKType then return end
                if rTIsFront and rT.FrontCoupledBogeyDisconnect or not rTIsFront and rT.RearCoupledBogeyDisconnect or wagon.RearCoupledBogeyDisconnect then return end
                if not IsValid(wagon.RearCouple) or wagon.RearCouple:ElectricDisconnected() or rT.FrontTrain == wagon and (not IsValid(rT.FrontCouple) or rT.FrontCouple:ElectricDisconnected()) or rT.RearTrain == wagon and (not IsValid(rT.RearCouple) or rT.RearCouple:ElectricDisconnected()) then return end
            else
                local fT = wagon.FrontTrain
                local fC = fT.SubwayTrain
                if not IsValid(fT) then return end
                local fTIsFront = fT.FrontTrain == train
                if conf.NoFrontEKK or fTIsFront and fC and fC.NoFrontEKK then return end
                if fC and conf and conf.EKKType ~= fC.EKKType then return end
                if fTIsFront and fT.FrontCoupledBogeyDisconnect or not fTIsFront and fT.RearCoupledBogeyDisconnect or wagon.FrontCoupledBogeyDisconnect then return end
                if IsValid(wagon.FrontCouple) and wagon.FrontCouple:ElectricDisconnected() or fT.FrontTrain == wagon and (not IsValid(fT.FrontCouple) or fT.FrontCouple:ElectricDisconnected()) or fT.RearTrain == wagon and (not IsValid(fT.RearCouple) or fT.RearCouple:ElectricDisconnected()) then return end
            end
            return true
        end

        function ent.LeaderReadTrainWire(wagon, id)
            if wagon.TrainWireOverrides[id] then return wagon.TrainWireOverrides[id] end
            if wagon.TrainWireOutside[id] then return (wagon.TrainWireOutsideFrom[id] and (wagon.TrainWireTurbostroi[wagon.TrainWireOutsideFrom[id]] or 0) or 1) * wagon.TrainWireOutside[id] end
            return (wagon.TrainWireTurbostroi[id] or 0) + (wagon.TrainWireWriters[id] or 0)
        end

        function ent.CreateSeatEntity(wagon, seat_info)
            -- Create seat entity
            local seat = ents.Create("prop_vehicle_prisoner_pod")
            seat:SetModel(seat_info.model or "models/nova/jeep_seat.mdl") --jalopy
            seat:SetPos(wagon:LocalToWorld(seat_info.offset))
            seat:SetAngles(wagon:GetAngles() + Angle(0, -90, 0) + seat_info.angle)
            seat:SetKeyValue("limitview", 0)
            seat:Spawn()
            seat:GetPhysicsObject():SetMass(10)
            seat:SetCollisionGroup(COLLISION_GROUP_WORLD)
            wagon:DrawShadow(false)
            --Assign ownership
            if CPPI and IsValid(wagon:CPPIGetOwner()) then seat:CPPISetOwner(wagon:CPPIGetOwner()) end
            -- Hide the entity visually
            if seat_info.type == "passenger" then
                seat:SetColor(Color(0, 0, 0, 0))
                seat:SetRenderMode(RENDERMODE_TRANSALPHA)
            end

            -- Set some shared information about the seat
            local seats = wagon:GetNW2Int("seats", 0) + 1
            wagon:SetNW2Entity("seat_" .. seats, seat)
            wagon:SetNW2Int("seats", seats)
            seat:SetNW2String("SeatType", seat_info.type)
            seat:SetNW2Entity("TrainEntity", wagon)
            seat_info.entity = seat
            -- Constrain seat to this object
            -- constraint.NoCollide(wagon,seat,0,0)
            seat:SetParent(wagon)
            -- Add to cleanup list
            table.insert(wagon.TrainEntities, seat)
            return seat
        end

        local joints = {{2, 12.5}, {3, 25}, {3, 50}, {2, 75},}
        function ent.Think(wagon)
            if wagon.FrontBogey then
                if wagon.SpeedSign and wagon.WagonList[1] == wagon and (not wagon.FrontTrain and wagon.Speed * wagon.SpeedSign > 0.25 or not wagon.RearTrain and wagon.Speed * wagon.SpeedSign < -0.25) then
                    --print(wagon.FrontBogey.Wheels,wagon.RearBogey)
                    --wagon.TargetDist
                    --wagon.rep = 0
                    --wagon.rep = nil
                    if not wagon.JointRepeats or wagon.JointRepeats <= 0 then
                        local ch
                        repeat
                            ch = math.ceil(math.random() * #joints)
                        until ch ~= wagon.LastJoint

                        wagon.LastJoint = ch
                        wagon.JointDist = joints[ch][2]
                        wagon.JointRepeats = math.floor(math.random(1, joints[ch][1]))
                    end

                    if not wagon.CurrentJointDist then wagon.CurrentJointDist = 0 end
                    if wagon.JointDist then
                        wagon.CurrentJointDist = wagon.CurrentJointDist + wagon.DeltaTime * wagon.Speed * wagon.SpeedSign / 3.6
                        if wagon.JointRepeats > 0 and (wagon.CurrentJointDist > wagon.JointDist or wagon.CurrentJointDist < -wagon.JointDist) then
                            wagon.JointRepeats = wagon.JointRepeats - 1
                            local snd = math.ceil(math.random() * 32)
                            wagon:CreateJointSound(snd)
                            wagon.CurrentJointDist = 0
                        end
                    end
                end

                --DISTANCES
                --0.774
                --WHEELS:81 2.05 --2.66
                --TRAIN:755 19.17 24.79
                --89 2.26 2.92
                --171 4.34 5.61
                --584 14.83 19.17
                --666 16.91 21.84
                if #wagon.Joints > 0 then
                    local first, last = wagon.JointPositions[1], wagon.JointPositions[#wagon.JointPositions]
                    --wagon.Joints = {}
                    for i, j in ipairs(wagon.Joints) do
                        j.dist = j.dist + wagon.DeltaTime * -wagon:GetVelocity():Dot(wagon:GetAngles():Forward())
                        local dist = j.dist
                        local ch = false
                        for iD, jD in ipairs(wagon.JointPositions) do
                            if dist < jD and j.state < iD or dist > jD and j.state > iD then
                                --RunConsoleCommand("say",Format("[%d] dist(%.1f)%sjD(%.1f) %d%+d",i,dist,dist>jD and ">" or "<",jD,j.state,j.state>iD and j.state-1 or j.state+1))
                                j.state = iD --j.state>iD and j.state-1 or j.state+1
                                if 1 < iD and iD < #wagon.JointPositions then
                                    ch = iD
                                else
                                    if iD == 1 and dist > first and IsValid(wagon.FrontTrain) then
                                        wagon.FrontTrain:CreateJointSound(j.type)
                                    elseif iD ~= 1 and dist < last and IsValid(wagon.RearTrain) then
                                        wagon.RearTrain:CreateJointSound(j.type)
                                    end

                                    table.remove(wagon.Joints, i)
                                end

                                break
                            end
                        end

                        if ch then wagon:PlayOnce(ch % 2 > 0 and "a" or "b", "styk", j.type, math.floor(j.state / 2)) end
                    end
                end
            end

            if wagon.FailSim and wagon.FailSim.TrainWireFall and wagon.FailSim.TrainWireFail > 0 then
                wagon.TrainWireOutside[wagon.FailSim.TrainWireFail] = 1
                if fail then wagon.FailSim:TriggerInput("ResetTW") end
            end

            wagon.PrevTime = wagon.PrevTime or CurTime()
            wagon.DeltaTime = CurTime() - wagon.PrevTime
            wagon.PrevTime = CurTime()
            -- Calculate train acceleration
            -- Apply mass of passengers
            if wagon.NormalMass then wagon:GetPhysicsObject():SetMass(wagon.NormalMass + 60 * wagon:GetNW2Float("PassengerCount")) end
            if wagon.AnnouncementToLeaveWagon and wagon:GetNW2Float("PassengerCount") == 0 then wagon.AnnouncementToLeaveWagon = false end
            -- Hack for VAH switch on non-supported maps so you don't have to hold space all the time
            if not wagon.NonSupportedChecked then
                wagon.NonSupportedChecked = true
                if not Metrostroi.MapHasFullSupport("ars") and wagon.NonSupportTrigger then wagon:NonSupportTrigger() end
            end

            -- Calculate turn information, unused right now
            --
            -- Process the keymap for modifiers
            -- TODO: Need a neat way of calling this once after wagon.KeyMap is populated
            if not wagon.KeyMods and wagon.KeyMap then wagon:ProcessKeyMap() end
            -- Keyboard input is done via PlayerButtonDown/Up hooks that call ENT:OnKeyEvent
            -- Joystick input
            if IsValid(wagon.DriverSeat) then
                local ply = wagon.DriverSeat:GetPassenger(0)
                if IsValid(ply) then
                    --if wagon.KeyMap then wagon:HandleKeyboardInput(ply) end
                    if joystick then wagon:HandleJoystickInput(ply) end
                    wagon:SetNW2Bool("GoldenReverser", IsValid(ply) and IsValid(ply:GetWeapon("train_kv_wrench_gold")))
                end
            end

            if Turbostroi and not wagon.DontAccelerateSimulation then
                -- Run iterations on systems simulation
                local iterationsCount = 1
                if not wagon.Schedule or iterationsCount ~= wagon.Schedule.IterationsCount then
                    wagon.Schedule = {
                        IterationsCount = iterationsCount
                    }

                    local SystemIterations = {}
                    -- Find max number of iterations
                    local maxIterations = 0
                    for k, v in pairs(wagon.Systems) do
                        if v.DontAccelerateSimulation then
                            SystemIterations[k] = v.SubIterations or 1
                            maxIterations = math.max(maxIterations, v.SubIterations or 1)
                        end
                    end

                    for iteration = 1, maxIterations do
                        wagon.Schedule[iteration] = {}
                        -- Populate schedule
                        for k, v in pairs(wagon.Systems) do
                            if v.DontAccelerateSimulation and iteration % (maxIterations / (v.SubIterations or 1)) == 0 then table.insert(wagon.Schedule[iteration], v) end
                        end
                    end
                end

                -- Simulate according to schedule
                for i, s in ipairs(wagon.Schedule) do
                    for k, v in ipairs(s) do
                        --v:Think(wagon.DeltaTime / (v.SubIterations or 1)/2,i)
                        v:Think(wagon.DeltaTime / (v.SubIterations or 1), i)
                    end
                end
            else
                -- Output all variable values
                for sys_name, system in pairs(wagon.Systems) do
                    if system.OutputsList and not system.DontAccelerateSimulation then
                        for _, name in pairs(system.OutputsList) do
                            local value = system[name] or 0
                            --if type(value) == "boolean" then value = value and 1 or 0 end
                            if not wagon.DataCache[sys_name] then wagon.DataCache[sys_name] = {} end
                            if wagon.DataCache[sys_name][name] ~= value then
                                wagon:TriggerTurbostroiInput(sys_name, name, value)
                                wagon.DataCache[sys_name][name] = value
                            end
                        end
                    end
                end

                -- Run iterations on systems simulation
                local iterationsCount = 1
                if not wagon.Schedule or iterationsCount ~= wagon.Schedule.IterationsCount then
                    wagon.Schedule = {
                        IterationsCount = iterationsCount
                    }

                    local SystemIterations = {}
                    -- Find max number of iterations
                    local maxIterations = 0
                    for k, v in pairs(wagon.Systems) do
                        SystemIterations[k] = v.SubIterations or 1
                        maxIterations = math.max(maxIterations, SystemIterations[k])
                    end

                    for iteration = 1, maxIterations do
                        wagon.Schedule[iteration] = {}
                        -- Populate schedule
                        for k, v in pairs(wagon.Systems) do
                            if iteration % (maxIterations / SystemIterations[k]) == 0 then table.insert(wagon.Schedule[iteration], v) end
                        end
                    end
                end

                -- Simulate according to schedule
                for i, s in ipairs(wagon.Schedule) do
                    for k, v in ipairs(s) do
                        local el = v.FileName:find("electric")
                        if el then
                            --time = SysTime()
                        end

                        --if v.DontAccelerateSimulation then
                        v:Think(wagon.DeltaTime / (v.SubIterations or 1), i)
                        --[[ else
                            v:Think(wagon.DeltaTime / (v.SubIterations or 1)/2,i)
                            v:Think(wagon.DeltaTime / (v.SubIterations or 1)/2,i)
                        end--]]
                    end
                end
                --print(1/(SysTime()-time))
                -- Wire outputs
                --local triggerOutput = wagon.TriggerOutput
            end

            if wagon.WireIOSystems then
                for _, name in pairs(wagon.WireIOSystems) do
                    local system = wagon.Systems[name]
                    if system and system.OutputsList then
                        for _, name in pairs(system.OutputsList) do
                            local varname = (system.Name or "") .. name
                            if type(system[name]) == "boolean" then
                                wagon.TriggerOutput(wagon, varname, system[name] and 1 or 0)
                            else
                                wagon.TriggerOutput(wagon, varname, tonumber(system[name]) or 0)
                            end
                        end
                    end
                end
            end

            if #wagon.WagonList == 1 then
                for twID in pairs(wagon.TrainWireWritersID) do
                    wagon.TrainWires[twID] = wagon:LeaderReadTrainWire(twID)
                end
            else
                local wires = {}
                for i, train in ipairs(wagon.WagonList) do
                    local inv = train.TrainCoupledIndex ~= wagon.TrainCoupledIndex
                    for twID in pairs(train.TrainWireWritersID) do
                        local target = twID
                        if inv then
                            for a, b in pairs(train.TrainWireCrossConnections) do
                                if target == a then
                                    target = b
                                elseif target == b then
                                    target = a
                                end
                            end
                        end

                        local twVal = train:LeaderReadTrainWire(target)
                        if train.TrainWireInverts[twID] or wires[twID] == true then
                            if twVal <= 0 then
                                wires[twID] = true
                            elseif not wires[twID] or wires[twID] ~= true then
                                wires[twID] = (wires[twID] or 0) + twVal
                            end
                        else
                            wires[twID] = (wires[twID] or 0) + twVal
                        end
                    end
                end

                local TrainCount = #wagon.WagonList
                for i, train in ipairs(wagon.WagonList) do
                    local inv = train.TrainCoupledIndex ~= wagon.TrainCoupledIndex
                    for twID in pairs(wires) do
                        local target = twID
                        if inv then
                            for a, b in pairs(train.TrainWireCrossConnections) do
                                if target == a then
                                    target = b
                                elseif target == b then
                                    target = a
                                end
                            end
                        end

                        if wires[twID] == true then
                            train.TrainWires[target] = 0
                        else
                            train.TrainWires[target] = wires[twID]
                        end
                    end
                end
            end

            if Wire_CreateInputs then
                local readTrainWire = wagon.ReadTrainWire
                for i = 1, 32 do
                    wagon.TriggerOutput(wagon, "TrainWire" .. i, readTrainWire(wagon, i))
                end

                wagon.TriggerOutput(wagon, "TrainWire35", readTrainWire(wagon, 35))
                wagon.TriggerOutput(wagon, "TrainWire36", readTrainWire(wagon, 36))
            end

            -- Calculate own speed and acceleration
            local speed, acceleration = 0, 0
            if IsValid(wagon.FrontBogey) and IsValid(wagon.RearBogey) and not wagon.IgnoreEngine then
                wagon.Speed = (wagon.FrontBogey.Speed + wagon.RearBogey.Speed) / 2
                wagon.SpeedSign = wagon.FrontBogey.SpeedSign or 1
                wagon.Acceleration = (wagon.FrontBogey.Acceleration + wagon.RearBogey.Acceleration) / 2
            else
                wagon.Acceleration = 0
                wagon.Speed = 0
                wagon.SpeedSign = 0
            end

            if wagon.Plombs and wagon.Plombs.Init then
                for k, v in pairs(wagon.Plombs) do
                    if k == "Init" then continue end
                    if wagon.Plombs.Init then
                        --wagon[k]:TriggerInput("Reset",true)
                        wagon[k]:TriggerInput("Block", true)
                    end

                    if type(v) == "table" then
                        wagon:SetPackedBool(k .. "Pl", v[1])
                    else
                        wagon:SetPackedBool(k .. "Pl", v)
                    end
                end

                wagon.Plombs.Init = nil
            end

            if wagon.Electric and wagon.Electric.Overheat1 then
                -- Draw overheat of the engines FIXME
                local smoke_intensity = wagon.Electric.Overheat1 * (wagon.Electric.T1 - 200) / 400 or wagon.Electric.Overheat2 * (wagon.Electric.T2 - 200) / 400 or 0
                -- Generate smoke
                wagon.PrevSmokeTime = wagon.PrevSmokeTime or CurTime()
                if smoke_intensity > 0.0 and CurTime() - wagon.PrevSmokeTime > 0.5 + 4.0 * (1 - smoke_intensity) then
                    wagon.PrevSmokeTime = CurTime()
                    ParticleEffect("generic_smoke", wagon:LocalToWorld(Vector(100 * math.random(), 40, -80)), Angle(0, 0, 0), wagon)
                end
            end

            if (not wagon.SpritesTimer or CurTime() - wagon.SpritesTimer > 1) and wagon.GlowingLights then
                for _, ply in ipairs(player.GetAll()) do
                    local inPVS = wagon:TestPVS(ply)
                    for _, light in pairs(wagon.GlowingLights) do
                        light:SetPreventTransmit(ply, not inPVS)
                    end
                end

                wagon.SpritesTimer = CurTime()
            end

            -- Go to next think
            wagon:SetNW2Float("Accel", math.Round((wagon.OldSpeed or 0) - (wagon.Speed or 0) * (wagon.SpeedSign or 0), 2))
            wagon:SetNW2Float("TrainSpeed", wagon.Speed)
            wagon.OldSpeed = (wagon.Speed or 0) * (wagon.SpeedSign or 0)
            for k, v in pairs(wagon.CustomThinks) do
                if k ~= "BaseClass" then v(wagon) end
            end

            wagon:NextThink(CurTime() + 0.05)
            return true
        end

        function ent.SpawnFunction(wagon, ply, tr, className, rotate, func)
            --MaxTrains limit
            if wagon.ClassName ~= "gmod_subway_base" and not wagon.NoTrain then
                local Limit1 = math.min(2, C_MaxWagons:GetInt()) * C_MaxTrainsOnPly:GetInt() - 1
                local Limit2 = math.max(0, C_MaxWagons:GetInt() - 2) * C_MaxTrainsOnPly:GetInt() - 1
                if Metrostroi.TrainCount() > C_MaxTrains:GetInt() * C_MaxWagons:GetInt() - 1 then
                    ply:LimitHit("train_limit")
                    --Metrostroi.LimitMessage(ply)
                    return
                end

                if Metrostroi.TrainCountOnPlayer(ply) > C_MaxWagons:GetInt() * C_MaxTrainsOnPly:GetInt() - 1 then
                    ply:LimitHit("train_limit")
                    --Metrostroi.LimitMessage(ply)
                    return
                end

                if wagon.SubwayTrain and wagon.SubwayTrain.WagType == 1 then
                    if Metrostroi.TrainCountOnPlayer(ply, 1) > Limit1 then
                        ply:LimitHit("train_limit")
                        --Metrostroi.LimitMessage(ply)
                        return
                    end
                elseif wagon.SubwayTrain and wagon.SubwayTrain.WagType == 2 then
                    if Metrostroi.TrainCountOnPlayer(ply, 2) > Limit2 then
                        ply:LimitHit("train_limit")
                        --Metrostroi.LimitMessage(ply)
                        return
                    end
                    --elseif wagon.ClassName:find("tatra") then
                end
            end

            local verticaloffset = 5 -- Offset for the train model
            local distancecap = 2000 -- When to ignore hitpos and spawn at set distanace
            local pos, ang = nil
            local inhibitrerail = false
            if func then
                pos, ang = func(ply)
                --TODO: Make this work better for raw base ent
            elseif tr.Hit and wagon.NoTrain then
                -- Regular spawn
                if tr.HitPos:Distance(tr.StartPos) > distancecap then
                    -- Spawnpos is far away, put it at distancecap instead
                    pos = tr.StartPos + tr.Normal * distancecap
                else
                    -- Spawn is near
                    pos = tr.HitPos + tr.HitNormal * verticaloffset
                end

                ang = Angle(0, tr.Normal:Angle().y, 0)
            elseif tr.Hit and not wagon.NoTrain then
                -- Setup trace to find out of this is a track
                local tracesetup = {}
                tracesetup.start = tr.HitPos
                tracesetup.endpos = tr.HitPos + tr.HitNormal * 80
                tracesetup.filter = ply
                local tracedata = util.TraceLine(tracesetup)
                if tracedata.Hit then
                    -- Trackspawn
                    pos = (tr.HitPos + tracedata.HitPos) / 2 + Vector(0, 0, verticaloffset)
                    ang = tracedata.HitNormal
                    ang:Rotate(Angle(0, 90, 0))
                    ang = ang:Angle()
                    -- Bit ugly because Rotate() messes with the orthogonal vector | Orthogonal? I wrote "origional?!" :V
                else
                    -- Regular spawn
                    if tr.HitPos:Distance(tr.StartPos) > distancecap then
                        -- Spawnpos is far away, put it at distancecap instead
                        pos = tr.StartPos + tr.Normal * distancecap
                        inhibitrerail = true
                    else
                        -- Spawn is near
                        pos = tr.HitPos + tr.HitNormal * verticaloffset
                    end

                    ang = Angle(0, tr.Normal:Angle().y, 0)
                end
            else
                -- Trace didn't hit anything, spawn at distancecap
                pos = tr.StartPos + tr.Normal * distancecap
                ang = Angle(0, tr.Normal:Angle().y, 0)
            end

            local ent = ents.Create(className or wagon.ClassName)
            ent:SetPos(pos)
            ent:SetAngles(ang)
            if rotate then ent:SetAngles(ent:LocalToWorldAngles(Angle(0, 180, 0))) end
            ent.Owner = ply
            ent:Spawn()
            ent:Activate()
            if not inhibitrerail then inhibitrerail = not Metrostroi.RerailTrain(ent) end
            if rotate and inhibitrerail then
                ent:Remove()
                return false
            end
            -- Debug mode
            --Metrostroi.DebugTrain(ent,ply)
            return ent
        end
    end
end

function RECIPE:InjectNeeded()
    if Metrostroi.Version > 1537278077 then return false end
    return true
end
