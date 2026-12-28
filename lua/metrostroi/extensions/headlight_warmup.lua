if SERVER then return end

local enabled = CreateClientConVar("metrostroi_ext_warmup_headlight", "1", true, false,
    "Warm up projected shadows once in the first 81-717 cab after joining.")
local id = "MEL_HeadlightWarmup"
local probe, owner, started, firstFrame

local function finish()
    hook.Remove("Think", id)
    hook.Remove("ShutDown", id)
    if IsValid(probe) then probe:Remove() end
    probe, owner = nil, nil
end

hook.Add("Think", id, function()
    local ply = LocalPlayer()
    local wagon = IsValid(ply) and ply.InMetrostroiTrain
    if owner then
        if not enabled:GetBool() or not IsValid(owner) or wagon ~= owner or not owner.HeadlightShadows
            or not owner.RenderClientEnts or owner:GetNW2Int("ReverserPosition", 1) ~= 1
            or not owner.GlowingLights or IsValid(owner.GlowingLights[1]) or not IsValid(probe) then
            finish()
        elseif FrameNumber() - firstFrame >= 12 and SysTime() - started >= 1 then
            finish()
            print("[MEL] Cab headlight warmup finished.")
        end
        return
    end
    if not enabled:GetBool() or not IsValid(wagon) or not wagon.HeadlightShadows
        or not wagon.RenderClientEnts or wagon.CreatingCSEnts or not wagon.ClientPropsInitialized
        or not string.StartWith(wagon:GetClass(), "gmod_subway_81-717") then return end

    local data = wagon.LightsOverride and wagon.LightsOverride[1] or wagon.Lights and wagon.Lights[1]
    if not data or not data.headlight or (data.shadows or 0) <= 0 or not wagon.GlowingLights then return end
    if IsValid(wagon.GlowingLights[1]) or wagon:GetNW2Int("ReverserPosition", 1) ~= 1 then return finish() end

    -- Use the driver's actual view and beam geometry. Never replace the live light.
    owner, started, firstFrame = wagon, SysTime(), FrameNumber()
    hook.Add("ShutDown", id, finish)
    probe = MEL._CreateProjectedLight(wagon, data, 0.01)
end)
