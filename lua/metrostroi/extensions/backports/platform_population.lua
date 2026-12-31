-- One budget for all client platforms, including entities already in the PVS
-- when the recipe is injected. Only platform Think requests work here.
local budget = CreateClientConVar("metrostroi_ext_platform_budget_ms", "3.5", true, false,
    "Soft client time budget in ms per frame for all platform passenger pools. 0 restores the original schedule.", 0)
local pending = setmetatable({}, {__mode = "k"})
local serial = 0
local frame, first, spentMs, lastMs

local function beginFrame(number)
    frame, first, spentMs, lastMs = number, nil, 0, nil
    -- Reserve the first batch for the oldest waiting platform. Entity Think
    -- order can be constant. An absent entity may not hold up the next frame.
    for platform, request in pairs(pending) do
        if not IsValid(platform) or request.costMs and not platform.Pool then
            pending[platform] = nil
        elseif request.seen == number - 1 and not platform:IsDormant() and (not first or request.order < first.order) then
            first = request
        end
    end
end

-- The first deferred Think may already have started the station sounds,
-- even though the original generator has not allocated its pool yet.
local function cancel(platform)
    local request = pending[platform]
    if not request then return false end
    pending[platform] = nil
    if request == first then first = nil end
    return true
end

local function populate(platform, startPos, endPos, center)
    local limit = budget:GetFloat()
    if limit <= 0 then
        cancel(platform)
        return platform:PopulatePlatform(startPos, endPos, center)
    end

    local number = FrameNumber()
    if number ~= frame then beginFrame(number) end
    local request = pending[platform]
    if not request then
        -- Leave the first frame free for network creation and station models.
        serial = serial + 1
        pending[platform] = {seen = number, order = serial}
        return
    end
    if request.seen == number then return end
    request.seen = number
    -- A platform that skipped Think last frame can be older than the
    -- reservation. Let it through so alternating callers also make progress.
    if first and first.order < request.order then return end
    -- The generator reseeds at the start of each batch of 32. Keep that
    -- boundary intact, even when one batch alone exceeds the budget.
    -- For subsequent calls use both the current frame and this platform's
    -- most recent cost. Another platform can have much cheaper traces.
    if lastMs and spentMs + math.max(lastMs, request.costMs or 0) > limit then return end
    first = nil
    local started = SysTime()
    platform:PopulatePlatform(startPos, endPos, center)
    lastMs = (SysTime() - started) * 1000
    spentMs = spentMs + lastMs

    if platform.Pool and #platform.Pool == platform:PoolSize() then
        pending[platform] = nil
    else
        serial = serial + 1
        request.order, request.costMs = serial, lastMs
    end
end

return {populate = populate, cancel = cancel}
