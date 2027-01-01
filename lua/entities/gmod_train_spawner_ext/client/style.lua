-- Keep these names local to the spawner's controls in the shared font registry.
local function font(name, size, weight)
    surface.CreateFont("MEL.Spawner." .. name, {
        font = "Arial", extended = true, size = size, weight = weight, antialias = true
    })
end

font("Button", 15, 700)
font("Label", 17, 500)
font("Subsection", 20, 800)
font("Section", 30, 1000)
