-- Wall time between paired client hooks. A mirror, camera or other nested
-- view can re-enter the same hook. Charge the child interval only once.
local Passes = {}
Passes.__index = Passes
local clock = SysTime

function Passes.new(instrument, listen)
    local passes = setmetatable({
        stack = {}, starts = {}, children = {}, completed = {}, durations = {},
        frame = instrument.recording.frame, addTime = instrument.recording.addTime
    }, Passes)
    local frame = instrument.recording.frame
    local function stage(method, field, name)
        return {row = instrument:metric("renderPass", "client", method, name), field = field}
    end
    local function pair(method, prefix, world)
        local field = prefix .. "Ms"
        local main = stage(method, field, world and "world" or nil)
        local sky = world and stage(method, "renderSkyboxMs", "skybox")
        local depth = world and stage(method, "renderDepthMs", "depth")
        local extra = world and stage(method, field, "worldRepeat")
        if extra then
            main.passField, extra.passField = prefix .. "Passes", prefix .. "Passes"
            extra.repeatField = prefix .. "RepeatMs"
        end
        listen("Pre" .. method, function(drawingDepth, skybox)
            if passes.number ~= FrameNumber() then return end
            local current = skybox and sky or drawingDepth and depth or main
            -- Classify by start order, even when the second view finishes
            -- first. The hooks alone don't tell us which camera owns a view.
            if world and current == main then
                if main.number == passes.number then current = extra end
                main.number = passes.number
            end
            local i = passes.depth + 1
            passes.depth = i
            passes.stack[i] = current
            passes.children[i], passes.starts[i] = 0, clock()
        end)
        listen("Post" .. method, function(drawingDepth, skybox)
            -- Keep the original pass counters even outside PreRender.
            if method == "DrawTranslucentRenderables" then
                local key = skybox and "skyboxPasses" or drawingDepth and "depthPasses" or "worldPasses"
                frame[key] = (frame[key] or 0) + 1
            end
            if passes.number ~= FrameNumber() then return end
            local i = passes.depth
            local current = skybox and sky or drawingDepth and depth or main
            if current == main and extra and passes.stack[i] == extra then current = extra end
            if i == 0 or passes.stack[i] ~= current then
                -- A hook may be suppressed by another addon. Never guess its
                -- duration or keep charging the next view to an open parent.
                passes.unpaired, passes.depth = passes.unpaired + i + 1, 0
                return
            end
            local elapsed = (clock() - passes.starts[i]) * 1000
            if i > 1 then passes.children[i - 1] = passes.children[i - 1] + elapsed end
            local n = passes.count + 1
            passes.completed[n], passes.durations[n] = current, math.max(0, elapsed - passes.children[i])
            passes.depth, passes.count = i - 1, n
        end)
    end
    pair("DrawOpaqueRenderables", "renderOpaque", true)
    pair("DrawTranslucentRenderables", "renderTranslucent", true)
    pair("DrawEffects", "renderEffects")
    pair("DrawHUD", "renderHud")
    return passes
end

function Passes:beginFrame(number)
    self.number, self.depth, self.count, self.unpaired = number, 0, 0, 0
end

-- Only publish pairs inside a complete PreRender/PostRender interval.
-- Reuse both arrays across frames, without retaining any game objects.
function Passes:finishFrame(number, total)
    if self.number ~= number then return end
    self.number = nil
    local frame, addTime = self.frame, self.addTime
    local measured = 0
    for i = 1, self.count do
        local stage, ms = self.completed[i], self.durations[i]
        addTime(stage.row, frame, stage.field, ms)
        local count, repeated = stage.passField, stage.repeatField
        if count then frame[count] = (frame[count] or 0) + 1 end
        if repeated then frame[repeated] = (frame[repeated] or 0) + ms end
        measured = measured + ms
    end
    if self.unpaired + self.depth > 0 then frame.renderUnpaired = self.unpaired + self.depth end
    frame.renderOtherMs = math.max(0, total - measured)
end

return Passes
