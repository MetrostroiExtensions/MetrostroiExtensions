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
-- Adapted from MetrostroiAddon. See recipies/default_fixes/beta_backport/WARNING.lua.
local wagonClient = include("metrostroi/extensions/backports/wagon_client.lua")
local workshop = wagonClient.workshop
local validEntity = not workshop and IsValidEnt or IsValid
local validSound = not workshop and IsValidSndCh or IsValid
local disableCamAccel = GetConVar("metrostroi_disablecamaccel")
local C_ScreenshotMode = GetConVar("metrostroi_screenshotmode")
local C_DrawDebug = GetConVar("metrostroi_drawdebug")
local C_Shadows1 = GetConVar("metrostroi_shadows1")
local C_Shadows2 = GetConVar("metrostroi_shadows2")
local C_Shadows3 = GetConVar("metrostroi_shadows3")
local C_Shadows4 = GetConVar("metrostroi_shadows4")
local C_AA = GetConVar("mat_antialias")
local C_Sprites = GetConVar("metrostroi_sprites")
local C_DisableSeatShadows = GetConVar("metrostroi_disableseatshadows")

local methods = {
    ShouldDrawClientEnt = wagonClient.shouldDrawClientEnt,
    CalcAbsolutePosition = wagonClient.calcAbsolutePosition
}

local function destroySound(snd)
    if validSound(snd) then snd:Stop() end
    if snd and snd.__gc then snd:__gc() end
end

local function debugSound(snd, id)
    if workshop or C_DrawDebug:GetInt() <= 1 then return end
    local near, far = snd:Get3DFadeDistance()
    local pos = snd:GetPos()
    debugoverlay.Text(pos, id or "", 2, false)
    debugoverlay.Sphere(pos, 0.2, 2, Color(255, 200, 0), true)
    debugoverlay.Sphere(pos, near, 2, Color(255, 0, 0, 100), false)
    debugoverlay.Sphere(pos, far, 2, Color(0, 0, 255, 100), false)
end

function methods.PlayOnce(wagon, soundid, location, range, pitch, randoff)
    if wagon.StopSounds or not wagon.ClientPropsInitialized or wagon.CreatingCSEnts then return end
    if not soundid then return end
    -- Emit sound from right location
    if wagon.ClientSounds and wagon.ClientSounds[soundid] then
        local entsound = wagon.ClientSounds[soundid]
        for i, esnd in ipairs(entsound) do
            local soundid = esnd[2](wagon, range, location)
            local soundname = wagon.SoundNames[soundid]
            if not soundname then continue end

            if type(soundname) == "table" then soundname = table.Random(soundname) end
            local ent = wagon.ClientEnts[esnd[1]]
            if validEntity(ent) and not ent.snd then
                sound.PlayFile("sound/" .. soundname, "3d noplay mono", function(snd, err, errName)
                    if not validEntity(wagon) then
                        destroySound(snd)
                        return
                    end

                    if err then
                        wagon:DestroySound(snd)
                        if err == 4 or err == 37 then wagon.StopSounds = true end
                        if err ~= 41 then
                            MsgC(Color(255, 0, 0), Format("Sound:%s\n\tErrCode:%s, ErrName:%s\n", soundname, err, errName))
                        elseif C_DrawDebug:GetBool() then
                            MsgC(Color(255, 255, 0), Format("Sound:%s\n\tBASS_ERROR_UNKNOWN (it's normal),ErrCode:%s, ErrName:%s\n", soundname, err, errName))
                        end
                        return
                    elseif not validEntity(ent) then
                        wagon:DestroySound(snd)
                    else
                        snd:SetPos(ent:GetPos(), ent:LocalToWorldAngles(esnd[7]):Forward())
                        snd:SetPlaybackRate(esnd[4])
                        snd:SetVolume(esnd[3])
                        if esnd[5] then snd:Set3DFadeDistance(esnd[5], esnd[6]) end
                        table.insert(ent.BASSSounds, snd)
                        wagonClient.syncPropSounds(ent)
                        snd:Play()
                        debugSound(snd, soundid)
                    end
                end)
            end
        end
        return
    end

    local tbl = wagon.SoundPositions[soundid]
    local soundname = wagon.SoundNames[soundid]
    if type(soundname) == "table" then soundname = table.Random(soundname) end
    if not soundname or not tbl then return end

    if validSound(wagon.Sounds[soundid]) then
        wagon:DestroySound(wagon.Sounds[soundid])
        wagon.Sounds[soundid] = nil
    end

    wagon:CreateBASSSound(soundname, function(snd)
        wagon.Sounds[soundid] = snd
        wagon:SetBassParameters(wagon.Sounds[soundid], pitch, range, tbl, false)
        snd:Play()
        debugSound(snd, soundid)
    end)
end

function methods.SpawnCSEnt(wagon, k, override)
    if override and (wagon.Hidden[k] or wagon.Hidden.anim[k]) or not override and not wagon:ShouldDrawClientEnt(k, wagon.ClientProps[k]) then return false end
    local v = wagon.ClientPropsOv and wagon.ClientPropsOv[k] or wagon.ClientProps[k]
    if v and not validEntity(wagon.ClientEnts[k]) and v.model ~= "" then
        local model = v.model
        if v.modelcallback then model = v.modelcallback(wagon) or v.model end
        local cent = ClientsideModel(model, RENDERGROUP_OPAQUE)
        if not workshop then cent.Name = k end
        cent.GetBodyColor = function()
            if not validEntity(wagon) then return Vector(1) end
            return wagon:GetBodyColor()
        end

        cent.GetDirtLevel = function()
            if not validEntity(wagon) then return 0.25 end
            return wagon:GetDirtLevel()
        end

        cent:SetParent(wagon)
        cent:SetPos(wagon:LocalToWorld(v.pos))
        cent:SetAngles(wagon:LocalToWorldAngles(v.ang))
        cent:SetLOD(C_ScreenshotMode:GetBool() and 0 or -1)
        cent:SetSkin(v.skin or 0)
        if v.scale then cent:SetModelScale(v.scale) end
        if v.bscale then cent:ManipulateBoneScale(0, v.bscale) end
        if wagon.Anims[k] and wagon.Anims[k].value and type(wagon.Anims[k].value) == "number" then cent:SetPoseParameter("position", wagon.Anims[k].value) end
        if v.bodygroup then
            for k1, v1 in pairs(v.bodygroup) do
                cent:SetBodygroup(v1, k1)
            end
        end

        if v.lamps then
            for i, k in ipairs(v.lamps) do
                wagon.HiddenLamps[k] = false
            end
        end

        cent.lamps = v.lamps
        local texture = Metrostroi.Skins["train"][wagon:GetNW2String("Texture")]
        local passtexture = Metrostroi.Skins["pass"][wagon:GetNW2String("PassTexture")]
        local cabintexture = Metrostroi.Skins["cab"][wagon:GetNW2String("CabTexture")]
        for k1, v1 in pairs(cent:GetMaterials() or {}) do
            local tex = v1:gsub("^.+/", "")
            if cabintexture and cabintexture.textures and cabintexture.textures[tex] then if type(cabintexture.textures[tex]) ~= "table" then cent:SetSubMaterial(k1 - 1, cabintexture.textures[tex]) end end
            if passtexture and passtexture.textures and passtexture.textures[tex] then cent:SetSubMaterial(k1 - 1, passtexture.textures[tex]) end
            if texture and texture.textures and texture.textures[tex] then cent:SetSubMaterial(k1 - 1, texture.textures[tex]) end
        end

        wagon.ClientEnts[k] = cent
        if wagon.SmoothHide[k] then
            if wagon.SmoothHide[k] > 0 then
                cent:SetColor(ColorAlpha(v.color or color_white, wagon.SmoothHide[k] * 255))
                cent:SetRenderMode(RENDERMODE_TRANSALPHA)
            else
                cent:Remove()
                wagon:ShowHide(k, false, true)
            end
        elseif v.colora then
            cent:SetRenderMode(RENDERMODE_TRANSCOLOR)
            cent:SetColor(v.colora)
        else
            cent:SetColor(v.color or color_white)
        end

        cent.BASSSounds = {}
        cent.DestroySound = wagon.DestroySound
        if workshop then
            cent.Think = function(ent)
                for i = #ent.BASSSounds, 1, -1 do
                    local channel = ent.BASSSounds[i]
                    if not validSound(channel) or channel:GetState() == GMOD_CHANNEL_STOPPED then
                        wagon:DestroySound(channel)
                        table.remove(ent.BASSSounds, i)
                    end
                end

                wagonClient.syncPropSounds(ent)
                ent:SetNextClientThink(CurTime() + 0.5)
                return true
            end
        end

        wagonClient.syncPropSounds(cent, v.callback or nil)

        if v.lamps then
            cent:CallOnRemove("RemoveLights", function(ent)
                if validEntity(wagon) then
                    for i, k in ipairs(ent.lamps) do
                        wagon:SetLightPower(k, false)
                        wagon.HiddenLamps[k] = true
                    end
                end
            end)
        end

        wagon:ShowHide(k, not wagon.Hidden[k], true)
        if v.callback then
            v.callback(wagon, cent)
            if validEntity(cent) then wagonClient.syncPropSounds(cent) end
        end
        return true
    end
    return false
end

function methods.ShowHideSmooth(wagon, clientProp, value, color)
    if wagon.Hidden.override[clientProp] then return value end
    local smooth = wagon.SmoothHide
    local old = smooth[clientProp]
    -- A fully dark lamp stays dark even when its model was culled.
    -- Positive values must still restore a disappeared model.
    if old == 0 and value == 0 and not color then return value end
    if old and not validEntity(wagon.ClientEnts[clientProp]) then
        old = 0
        smooth[clientProp] = 0
    end
    if old and old == value and not color then return value end
    smooth[clientProp] = value
    wagon.Hidden.anim[clientProp] = value == 0
    if value > 0 and not validEntity(wagon.ClientEnts[clientProp]) and wagon:ShowHide(clientProp, true) then wagon.SmoothHide[clientProp] = nil end
    if value == 0 and validEntity(wagon.ClientEnts[clientProp]) and wagon:ShowHide(clientProp, false) then wagon.SmoothHide[clientProp] = nil end
    if validEntity(wagon.ClientEnts[clientProp]) then
        local v = wagon.ClientPropsOv and wagon.ClientPropsOv[clientProp] or wagon.ClientProps[clientProp]
        wagon.ClientEnts[clientProp]:SetRenderMode(RENDERMODE_TRANSALPHA)
        if color then
            wagon.ClientEnts[clientProp]:SetColor(ColorAlpha(color, value * 255))
        else
            wagon.ClientEnts[clientProp]:SetColor(ColorAlpha(v.color or color_white, value * 255))
        end
    end
    return value
end

function methods.Think(wagon)
    -- Keep phase state local so an early return or a nested Think
    -- cannot carry a measurement over to a different wagon.
    local phase = MEL.Profiler and MEL.Profiler._basePhase
    local started, balance, epoch
    if phase then started, balance, epoch = phase() end
    wagon.PrevTime = wagon.PrevTime or RealTime()
    wagon.DeltaTime = RealTime() - wagon.PrevTime
    wagon.PrevTime = RealTime()
    if MetrostroiStarted ~= true then return end
    if not wagon.FirstTick then
        wagon.FirstTick = true
        wagon.RenderClientEnts = true
        wagon.CreatingCSEnts = false
        return
    end

    if wagon.RenderClientEnts ~= wagon:ShouldRenderClientEnts() then
        wagon.RenderClientEnts = wagon:ShouldRenderClientEnts()
        if wagon.RenderClientEnts then
            wagon.CreatingCSEnts = true
            wagon:BlockInput(wagon.HandleMouseInput)
        else
            wagon:OnRemove(true)
            return
        end
    end

    if not wagon.RenderClientEnts then return end
    if wagon.RenderBlock then
        if RealTime() - wagon.RenderBlock < 3 then
            wagon.ClientPropsInitialized = false
            return
        else
            wagon.RenderBlock = false
        end
    end

    if not wagon.ClientPropsInitialized then
        wagon.ClientPropsInitialized = true
        wagon:RemoveCSEnts()
        wagon:InitializeSounds()
        wagon.RenderClientEnts = false
        wagon.StopSounds = false
    end

    if wagon.GlowingLights and (wagon.HeadlightShadows ~= C_Shadows1:GetBool() or wagon.OtherShadows ~= C_Shadows2:GetBool() or wagon.RedLights ~= C_Shadows3:GetBool() or wagon.OtherLights ~= C_Shadows4:GetBool() or wagon.AAEnabled ~= (C_AA:GetInt() > 1) or wagon.SpritesEnabled ~= C_Sprites:GetBool()) then
        wagon.HeadlightShadows = C_Shadows1:GetBool()
        wagon.OtherShadows = C_Shadows2:GetBool()
        wagon.RedLights = C_Shadows3:GetBool()
        wagon.OtherLights = C_Shadows4:GetBool()
        wagon.SpritesEnabled = C_Sprites:GetBool()
        wagon.AAEnabled = C_AA:GetInt() > 1
        for k, v in pairs(wagon.GlowingLights or {}) do
            if IsValid(v) then v:Remove() end
        end

        wagon.GlowingLights = {}
        wagon.LightBrightness = {}
        wagon.Sprites = {}
    end

    if wagon.RenderClientEnts and wagon.CreatingCSEnts then
        wagon.CreatingCSEnts = not wagon:CreateCSEnts()
        if not wagon.CreatingCSEnts then
            wagon:UpdateTextures()
            if wagon.Systems then
                for _, v in pairs(wagon.Systems) do
                    if v.ClientReload then v:ClientReload() end
                end
            end
        end
    end

    if not wagon.RenderClientEnts or wagon.CreatingCSEnts then return end
    if wagon.WagonNumber ~= wagon:GetWagonNumber() then
        wagon.WagonNumber = wagon:GetWagonNumber()
        wagon:UpdateWagonNumber()
    end

    if wagon.Texture ~= wagon:GetNW2String("Texture") then wagon:UpdateTextures() end
    if wagon.PassTexture ~= wagon:GetNW2String("PassTexture") then wagon:UpdateTextures() end
    if wagon.CabinTexture ~= wagon:GetNW2String("CabTexture") then wagon:UpdateTextures() end
    local hasGoldenReverser = wagon:GetNW2Bool("GoldenReverser")
    if wagon.HasGoldenReverser ~= hasGoldenReverser then
        wagon.HasGoldenReverser = hasGoldenReverser
        for id, v in pairs(wagon.ClientProps) do
            if v.model == "models/metrostroi_train/reversor/reversor_classic.mdl" and v.modelcallback and validEntity(wagon.ClientEnts[id]) then
                wagon:RemoveCSEnt(id)
                wagon:SpawnCSEnt(id)
            end
        end
    end

    local disableSeatShadows = C_DisableSeatShadows:GetBool()
    if wagon.DisableSeatShadows ~= disableSeatShadows then
        for i = 1, wagon:GetNW2Int("seats", 0) do
            local seat = wagon:GetNW2Entity("seat_" .. i)
            if validEntity(seat) then
                seat:SetRenderMode(disableSeatShadows and RENDERMODE_NONE or RENDERMODE_TRANSALPHA)
                if disableSeatShadows then
                    if workshop then
                        seat:DrawShadow(false)
                        seat:SetNoDraw(true)
                    end
                    seat:AddEffects(EF_NODRAW)
                else
                    seat:RemoveEffects(EF_NODRAW)
                end
            end
        end

        wagon.DisableSeatShadows = disableSeatShadows
        if workshop and not disableSeatShadows then wagon.DisableSeatShadows = nil end
    end

    if not disableCamAccel:GetBool() then
        -- Git packs acceleration in twentieths, Workshop sends a float.
        local accel = workshop and wagon:GetNW2Float("Accel", 0) or wagon:GetNW2Int("Accel", 0) / 20
        wagon.HeadAcceleration = wagon:Animate("accel", (accel + 1) / 2, 0, 1, 4, 1) * 30 - 15
    else
        wagon.HeadAcceleration = 0
    end

    if phase then started, balance, epoch = phase("baseSetupMs", started, balance, epoch) end
    -- Simulate systems
    if wagon.Systems then
        for _, v in pairs(wagon.Systems) do
            v:ClientThink(wagon.DeltaTime)
        end
    end

    if phase then started, balance, epoch = phase("baseSystemsMs", started, balance, epoch) end
    if not wagon.StopSounds then
        local soundPos = wagon.SoundPositions
        local soundNames = wagon.SoundNames
        for k, v in pairs(wagon.Sounds.loop) do
            local tbl = soundPos[k]
            local ntbl = soundNames[k]
            local good = true
            for i, stbl in ipairs(v) do
                if not stbl.volume then good = false end
            end

            if not good then continue end
            for i, stbl in ipairs(v) do
                local snd = stbl.sound
                if not validSound(snd) then continue end
                if snd:GetState() == GMOD_CHANNEL_PLAYING then
                    wagon:SetPitchVolume(snd, v.pitch or 1, stbl.volume, tbl)
                    if stbl.volume == 0 and not stbl.time then
                        snd:Pause()
                        snd:SetTime(0)
                    end
                end

                if snd:GetState() ~= GMOD_CHANNEL_PLAYING and stbl.volume ~= 0 then stbl.volume = 0 end
                if stbl.time then
                    local targetvol = stbl.state and v.volume or 0
                    if stbl.time == true then
                        stbl.volume = targetvol
                    else
                        stbl.volume = math.Clamp((stbl.volume or 0) + FrameTime() / (stbl.time / v.pitch) * (stbl.state and 1 or -1) * v.volume, 0, v.volume)
                    end

                    if stbl.volume == targetvol then stbl.time = nil end
                end

                if i == 1 then
                    local no1 = ntbl.loop and ntbl.loop == 0
                    local endt = ntbl.loop and snd:GetTime() > ntbl.loop or snd:GetTime() / snd:GetLength() >= 0.8 or no1
                    if stbl.state and stbl.volume < v.volume and not no1 then
                        if snd:GetState() ~= GMOD_CHANNEL_PLAYING then
                            snd:Play()
                            wagon:SetBASSPos(snd, tbl)
                        end

                        stbl.volume = v.volume
                        wagon:SetPitchVolume(snd, v.pitch, stbl.volume, tbl)
                        for i = 2, 3 do
                            if not v[i].volume or v[i].volume > 0 then
                                v[i].time = 2
                                if v[i].GetState and v[i]:GetState() ~= GMOD_CHANNEL_PLAYING then
                                    v[i]:EnableLooping(i == 2)
                                    v[i]:Play()
                                    wagon:SetBASSPos(v[i], tbl)
                                end

                                wagon:SetPitchVolume(v[i].sound, v.pitch, v[i].volume, tbl)
                            end
                        end

                        stbl.time = nil
                    end

                    if stbl.state and endt then
                        stbl.state = false
                        if no1 then
                            stbl.time = true
                            v[2].state = not v[3].state
                        end
                    end

                    if not stbl.state and stbl.volume == v.volume and not stbl.time then
                        stbl.time = not ntbl.loop or 0.1 / v.pitch
                        v[2].state = not v[3].state
                    end
                end

                if i == 2 then
                    if stbl.state and not stbl.time and stbl.volume == 0 then
                        if snd:GetState() ~= GMOD_CHANNEL_PLAYING then
                            snd:EnableLooping(true)
                            snd:Play()
                            wagon:SetBASSPos(snd, tbl)
                        end

                        if v[1].time == true then
                            stbl.volume = v.volume
                        elseif v[1].time then
                            stbl.time = v[1].time
                            stbl.volume = 0
                        end

                        wagon:SetPitchVolume(snd, v.pitch, stbl.volume, tbl)
                    end

                    if not stbl.state and not stbl.time and stbl.volume > 0 then stbl.time = 0.07 / v.pitch end
                end

                if i == 3 then
                    local time = v[2].time or v[1].time
                    if stbl.state and time and not stbl.time then
                        if snd:GetState() ~= GMOD_CHANNEL_PLAYING then
                            snd:Play()
                            wagon:SetBASSPos(snd, tbl)
                        end

                        stbl.volume = 0
                        wagon:SetPitchVolume(snd, v.pitch, stbl.volume, tbl)
                        stbl.time = 0.1 / v.pitch
                        for i = 1, 2 do
                            if v[i].volume > 0 then
                                v[i].time = 0.07 / v.pitch
                                if v[i].GetState and v[i]:GetState() ~= GMOD_CHANNEL_PLAYING then
                                    v[i]:Play()
                                    wagon:SetBASSPos(v[i], tbl)
                                end

                                wagon:SetPitchVolume(v[i].sound, v.pitch, v[i].volume, tbl)
                            end
                        end
                    elseif (not stbl.state or snd:GetTime() / snd:GetLength() >= 0.9) and stbl.time then
                        stbl.time = nil
                        stbl.volume = 0
                        stbl.state = false
                    end
                end
            end
        end
    end

    if phase then started, balance, epoch = phase("baseSoundsMs", started, balance, epoch) end
    if not wagon.NoTrain then
        wagon.SoundTraceI = wagon.SoundTraceI or 0
        local min, max = wagon:OBBMins(), wagon:OBBMaxs()
        local x = wagon.SoundTraceI == 2 and max.x or wagon.SoundTraceI == 1 and 0 or min.x
        local leftt, leftst, rightst, rightt, upt = wagonClient.soundDistances(wagon, x, min, max)
        wagon.SoundTraceI = wagon.SoundTraceI + 1
        if wagon.SoundTraceI > 2 then wagon.SoundTraceI = 0 end
        if upt > 350 then
            local coeff = 1 - math.min((math.min(130, leftt) / 130 + math.min(130, rightt) / 130) / 2, math.Clamp((leftst - 10) / 40, 0, 1), math.Clamp((rightst - 10) / 40, 0, 1))
            wagon.TunnelCoeff = math.Clamp(wagon.TunnelCoeff + (0 - wagon.TunnelCoeff) * wagon.DeltaTime * 4, 0, 1)
            wagon.StreetCoeff = math.Clamp(wagon.StreetCoeff + ((0.8 + coeff * 0.2) - wagon.StreetCoeff) * wagon.DeltaTime * 4, 0, 1)
            wagon.Street = 1
        else
            local coeff = 1 - math.min(math.Clamp((leftt - 80) / 40, 0, 1) + math.Clamp((rightt - 80) / 40, 0, 1) / 2, (math.Clamp((leftst - 10) / 40, 0, 1) + math.Clamp((rightst - 10) / 40, 0, 1)) / 2)
            wagon.TunnelCoeff = math.Clamp(wagon.TunnelCoeff + ((0.4 + coeff * 0.6) - wagon.TunnelCoeff) * wagon.DeltaTime * 4, 0, 1)
            wagon.StreetCoeff = math.Clamp(wagon.StreetCoeff + ((0.5 - math.max(0, wagon.TunnelCoeff - 0.5)) - wagon.StreetCoeff) * wagon.DeltaTime * 4, 0, 1)
            wagon.Street = 0
        end
    end

    if phase then started, balance, epoch = phase("baseSoundTraceMs", started, balance, epoch) end
    if not wagon.HandleMouseInput and wagon.ButtonMap then
        if wagon == LocalPlayer().InMetrostroiTrain then
            for kp, pan in pairs(wagon.ButtonMap) do
                if not wagon:ShouldDrawPanel(kp) then continue end
                --If player is looking at this panel
                if pan.mouse and not pan.outside and pan.aimX and pan.aimY then
                    local aimX, aimY = math.floor(math.Clamp(pan.aimX, 0, pan.width)), math.floor(math.Clamp(pan.aimY, 0, pan.height))
                    if pan.OldAimX ~= aimX or pan.OldAimY ~= aimY then
                        net.Start("metrostroi-mouse-move", true)
                        net.WriteEntity(wagon)
                        net.WriteString(kp)
                        net.WriteFloat(aimX)
                        net.WriteFloat(aimY)
                        net.SendToServer()
                        pan.OldAimX = aimX
                        pan.OldAimY = aimY
                    end
                end
            end
        end
    end

    if phase then started, balance, epoch = phase("baseInputMs", started, balance, epoch) end
    if wagon.ButtonMap and (not wagon.LastCheck or RealTime() - wagon.LastCheck > 0.5) then
        wagon.LastCheck = RealTime()
        local screenshotMode = C_ScreenshotMode:GetBool()
        if wagon.ScreenshotMode ~= screenshotMode then
            wagon:SetLOD(screenshotMode and 0 or -1)
            for k, cent in pairs(wagon.ClientEnts) do
                if validEntity(cent) then cent:SetLOD(screenshotMode and 0 or -1) end
            end

            wagon.ScreenshotMode = screenshotMode
        end

        for k in pairs(wagon.HiddenLamps) do
            wagon.HiddenLamps[k] = false
        end

        local viewerPos = LocalPlayer():GetPos()
        local alwaysUpdateSounds = not workshop and not wagonClient.lazyPropSounds:GetBool()
        for k, v in pairs(wagon.ClientProps) do
            if not v.pos then continue end
            local cent = wagon.ClientEnts[k]
            local hidden
            if v.nohide or screenshotMode then
                hidden = workshop and (wagon.Hidden[k] or wagon.Hidden.anim[k])
            else
                hidden = not wagonClient.visibleInScan(wagon, k, v, viewerPos)
            end

            if validEntity(cent) then
                if hidden then
                    cent:Remove()
                    wagon.ClientEnts[k] = nil
                elseif not workshop and cent.BASSSounds then
                    -- Git has no per-model Think. Pick up external sounds
                    -- and setting changes in the existing visibility scan.
                    wagonClient.syncPropSounds(cent, alwaysUpdateSounds)
                end
            elseif not hidden then
                wagon:SpawnCSEnt(k, true)
            end

            if v.lamps and hidden then
                for i, k in ipairs(v.lamps) do
                    wagon:SetLightPower(k, false)
                    wagon.HiddenLamps[k] = true
                end
            end
        end

        for k, v in pairs(wagon.Sounds) do
            if type(v) ~= "function" and type(v) ~= "table" and not wagon.Sounds.isloop[k] and (not validSound(v) or v:GetState() == GMOD_CHANNEL_STOPPED) then
                wagon:DestroySound(v)
                wagon.Sounds[k] = nil
            end
        end

        for k, v in pairs(wagon.ButtonMap) do
            if not v.pos then continue end
            if not v.hide or v.nohide or screenshotMode then
                wagon.HiddenPanelsDistance[k] = v.screenHide
                continue
            end

            wagon.HiddenPanelsDistance[k] = not wagonClient.visibleInScan(wagon, k, v, viewerPos)
        end
    end

    if phase then started, balance, epoch = phase("baseVisibilityMs", started, balance, epoch) end
    local slots = 0
    if wagon.AutoAnims and wagon.AutoAnimNames then
        local aAnims = wagon.AutoAnims
        local aAnimNames = wagon.AutoAnimNames
        local hidden = wagon.Hidden
        slots = #aAnims
        for i = 1, slots do
            local animName = aAnimNames[i]
            if not animName or not hidden[animName] then aAnims[i](wagon) end
        end
    end

    if phase then started, balance, epoch = phase("baseAnimsMs", started, balance, epoch, slots) end
    if wagon.Lights and wagon.GlowingLights then
        local update = phase and MEL.Profiler._updateLight
        for id, light in pairs(wagon.GlowingLights) do
            if light.Update then
                if update then update(wagon, id, light) else light:Update() end
            end
        end
    end

    if phase then started, balance, epoch = phase("baseLightsMs", started, balance, epoch) end
    -- Update passengers
    if wagon.RenderClientEnts and wagon.PassengerEnts then
        local stucked = wagon.PassengerEntsStucked
        for i, v in ipairs(wagon.LeftDoorPositions) do
            if wagon:GetPackedBool("DoorLS" .. i) and not validEntity(stucked[i]) then
                local ent = ClientsideModel(table.Random(wagon.PassengerModels), RENDERGROUP_OPAQUE)
                ent:SetPos(wagon:LocalToWorld(Vector(v.x, v.y, wagon:GetStandingArea().z)))
                ent:SetAngles(wagon:LocalToWorldAngles(Angle(0, v.y < 0 and -90 or 90, 0)))
                ent:SetSkin(math.floor(ent:SkinCount() * math.random()))
                ent:SetModelScale(0.98 + -0.02 + 0.04 * math.random(), 0)
                ent:SetParent(wagon)
                stucked[i] = ent
                if math.random() > 0.99 then
                    wagon:PlayOnceFromPos("PassStuckL" .. i, "subway_trains/common/door/pass_stAAAck.mp3", 5, 0.9 + math.random() * 0.2, 150, 400, v)
                elseif math.random() > 0.95 then
                    wagon:PlayOnceFromPos("PassStuckL" .. i, "subway_trains/common/door/tom.mp3", 5, 0.9 + math.random() * 0.2, 150, 400, v)
                elseif ent:GetModel():find("models/metrostroi/passengers/f") then
                    wagon:PlayOnceFromPos("PassStuckL" .. i, "subway_trains/common/door/pass_stuck.mp3", 5, 1.6 + math.random() * 0.2, 150, 400, v)
                else
                    wagon:PlayOnceFromPos("PassStuckL" .. i, "subway_trains/common/door/pass_stuck.mp3", 5, 0.9 + math.random() * 0.2, 150, 400, v)
                end
            elseif not wagon:GetPackedBool("DoorLS" .. i) and validEntity(stucked[i]) then
                SafeRemoveEntity(stucked[i])
            end
        end

        for i, v in ipairs(wagon.RightDoorPositions) do
            if wagon:GetPackedBool("DoorRS" .. i) and not validEntity(stucked[-i]) then
                local ent = ClientsideModel(table.Random(wagon.PassengerModels), RENDERGROUP_OPAQUE)
                ent:SetPos(wagon:LocalToWorld(Vector(v.x, v.y, wagon:GetStandingArea().z)))
                ent:SetAngles(wagon:LocalToWorldAngles(Angle(0, v.y < 0 and -90 or 90, 0)))
                ent:SetSkin(math.floor(ent:SkinCount() * math.random()))
                ent:SetModelScale(0.98 + -0.02 + 0.04 * math.random(), 0)
                ent:SetParent(wagon)
                stucked[-i] = ent
                if math.random() > 0.99 then
                    wagon:PlayOnceFromPos("PassStuckR" .. i, "subway_trains/common/door/pass_stAAAck.mp3", 5, 0.9 + math.random() * 0.2, 150, 400, v)
                elseif math.random() > 0.95 then
                    wagon:PlayOnceFromPos("PassStuckR" .. i, "subway_trains/common/door/tom.mp3", 5, 0.9 + math.random() * 0.2, 150, 400, v)
                elseif ent:GetModel():find("models/metrostroi/passengers/f") then
                    wagon:PlayOnceFromPos("PassStuckR" .. i, "subway_trains/common/door/pass_stuck.mp3", 5, 1.6 + math.random() * 0.2, 150, 400, v)
                else
                    wagon:PlayOnceFromPos("PassStuckR" .. i, "subway_trains/common/door/pass_stuck.mp3", 5, 0.9 + math.random() * 0.2, 150, 400, v)
                end
            elseif not wagon:GetPackedBool("DoorRS" .. i) and validEntity(stucked[-i]) then
                SafeRemoveEntity(stucked[-i])
            end
        end

        local count = workshop and wagon:GetNW2Float("PassengerCount") or wagon:GetNW2Int("PassengerCount")
        if #wagon.PassengerEnts ~= count then
            -- Passengers go out
            while #wagon.PassengerEnts > count do
                local ent = wagon.PassengerEnts[#wagon.PassengerEnts]
                table.remove(wagon.PassengerPositions, #wagon.PassengerPositions)
                table.remove(wagon.PassengerEnts, #wagon.PassengerEnts)
                ent:Remove()
            end

            -- Passengers go in
            while #wagon.PassengerEnts < count do
                local min, max = wagon:GetStandingArea()
                local pos = min + Vector((max.x - min.x) * math.random(), (max.y - min.y) * math.random(), (max.z - min.z) * math.random())
                local ent = ClientsideModel(table.Random(wagon.PassengerModels), RENDERGROUP_OPAQUE)
                ent:SetPos(wagon:LocalToWorld(pos))
                ent:SetAngles(Angle(0, math.random(0, 360), 0))
                ent:SetSkin(math.floor(ent:SkinCount() * math.random()))
                ent:SetModelScale(0.98 + -0.02 + 0.04 * math.random(), 0)
                ent:SetParent(wagon)
                table.insert(wagon.PassengerPositions, pos)
                table.insert(wagon.PassengerEnts, ent)
            end
        end
    end

    if phase then started, balance, epoch = phase("basePassengersMs", started, balance, epoch) end
    for k, v in pairs(wagon.CustomThinks) do
        if k ~= "BaseClass" then v(wagon) end
    end
    if phase then phase("baseCustomMs", started, balance, epoch) end
end

local spriteColor = wagonClient.spriteColor
local noSprites = {}

local function drawTrains(_, isDD)
    if isDD then return end
    local inSeat = LocalPlayer().InMetrostroiTrain
    local phase = MEL.Profiler and MEL.Profiler._basePhase
    local started, balance, epoch
    for wagon in pairs(Metrostroi.SpawnedTrains) do
        if wagon:IsDormant() then continue end
        if MetrostroiStarted and MetrostroiStarted ~= true or wagon.RenderBlock then
            if not inSeat then
                local timeleft = math.max(0, MetrostroiStarted and MetrostroiStarted ~= true and 3 - (RealTime() - MetrostroiStarted) or 3 - (RealTime() - wagon.RenderBlock)) + 0.99
                cam.Start3D2D(wagon:LocalToWorld(Vector(0, -150, 100)), wagon:LocalToWorldAngles(Angle(0, 90, 90)), 1.5)
                draw.SimpleText("Wait, train will be available across " .. string.NiceTime(timeleft))
                cam.End3D2D()
                cam.Start3D2D(wagon:LocalToWorld(Vector(0, 150, 100)), wagon:LocalToWorldAngles(Angle(0, -90, 90)), 1.5)
                draw.SimpleText("Wait, train will be available across " .. string.NiceTime(timeleft))
                cam.End3D2D()
            end

            continue
        end

        local checks, drawn = 0, 0
        if phase then started, balance, epoch = phase() end
        cam.IgnoreZ(true)
        for i, vHandle in pairs(wagon.Sprites or noSprites) do
            local br = wagon.LightBrightness and wagon.LightBrightness[i]
            local lightData = (wagon.LightsOverride and wagon.LightsOverride[i]) or (wagon.Lights and wagon.Lights[i])
            if not lightData or (lightData[1] ~= "glow" and lightData[1] ~= "light") or not br or br <= 0 then continue end
            local pos = wagon:LocalToWorld(lightData[2])
            local visibility = util.PixelVisible(pos, lightData.size or 5, vHandle)
            checks = checks + 1
            if visibility > 0 then
                if lightData.mat then render.SetMaterial(lightData.mat) end
                render.DrawSprite(pos, 128 * lightData.scale, 128 * (lightData.vscale or lightData.scale), spriteColor(lightData[4], visibility * br))
                drawn = drawn + 1
            end
        end

        cam.IgnoreZ(false)
        if phase then phase("spriteDrawMs", started, balance, epoch, checks, drawn) end
        if not wagon.ShouldRenderClientEnts or not wagon:ShouldRenderClientEnts() then continue end
        if wagon.DrawPost then wagon:DrawPost(not wagon:CanDrawThings()) end
        if not wagon:CanDrawThings() then continue end
        wagon.CLDraw = true
        if wagon.Systems then
            local calls = 0
            if phase then started, balance, epoch = phase() end
            for _, v in pairs(wagon.Systems) do
                v:ClientDraw()
                calls = calls + 1
            end
            if phase then phase("systemDrawMs", started, balance, epoch, calls) end
        end
    end
end

return methods, drawTrains
