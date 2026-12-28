local Language = MEL.Language

-- Build expected keys from declarations. Dots are legal in IDs and panel names.
function Language.Validate(report)
    report = report or MEL._LogWarning
    local expected, dynamic = {}, {}
    local count = 0
    local function warn(reason, key)
        count = count + 1
        report(reason .. ": " .. key)
    end
    for _, class in ipairs(MEL.TrainClasses) do
        local ent = MEL.getEntTable(class)
        local prefix = "Entities." .. class .. "."
        for index, raw in pairs(MEL.GetSpawner(ent) or {}) do
            local field = MEL.Helpers.SpawnerEnsureNamedFormat(raw)
            if isnumber(index) and istable(field) and isstring(field.Name) then
                local base = prefix .. "Spawner." .. field.Name .. "."
                expected[base .. "Name"] = true
                if not Language.Has(base .. "Name") and not Language.Has(field.Translation) then
                    warn("No field translation", base .. "Name")
                end
                if isfunction(field.Elements) then
                    dynamic[#dynamic + 1] = base
                elseif istable(field.Elements) then
                    local seen = {}
                    for i, id in pairs(field.Elements) do
                        local key = base .. tostring(id)
                        local numeric = tonumber(id)
                        if seen[key] or id == "Name" or (numeric and numeric ~= i and field.Elements[numeric] ~= nil) then
                            warn("Ambiguous element", key)
                        end
                        seen[key] = true
                        expected[key], expected[base .. i] = true, true
                        if not Language.Has(key) and not Language.Has(base .. i) and not Language.Has(id) then
                            warn("No element translation", key)
                        end
                    end
                end
            end
        end
        for _, map in pairs({ent.ButtonMap, ent.ButtonMapCopy}) do
            for panelName, panel in pairs(map) do
                for _, button in pairs(panel.buttons or {}) do
                    if istable(button) and button.ID then
                        expected[prefix .. "Buttons." .. panelName .. "." .. button.ID] = true
                    end
                end
            end
        end
    end
    for key, text in pairs(Metrostroi.CurrentLanguageTable or {}) do
        if isstring(text) and text:find("@%[[^%]]+%]") then warn("Unresolved reference", key) end
        local class, kind, tail = key:match("^Entities%.(gmod_subway[^%.]*)%.([^%.]+)%.(.+)$")
        if class and (kind == "Buttons" or kind == "Spawner") and not expected[key] then
            local skip = kind == "Spawner" and tail:match("^Section%.")
            for _, base in ipairs(dynamic) do
                if key:sub(1, #base) == base then skip = true break end
            end
            if not skip then warn("Unknown " .. kind .. " target", key) end
        end
    end
    return count
end

concommand.Add("metrostroi_ext_language_validate", function()
    local count = Language.Validate(MEL._LogWarning)
    MEL._LogInfo("Language validation completed, warnings: " .. count)
end)
