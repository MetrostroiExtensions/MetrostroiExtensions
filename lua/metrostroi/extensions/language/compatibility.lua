local Language = MEL.Language

-- Only the stock menu needs translated positional slots. Keep callbacks,
-- metadata and the named fields intact. MEL.GetSpawner always returns source.
function Language.PublishSpawner(class, ent, name)
    local source = MEL.GetSpawner(ent)
    if not source then return end
    local view = {}
    for index, raw in pairs(source) do
        view[index] = raw
        if isnumber(index) and istable(raw) and isstring(raw.Name) and raw[1] == nil then
            -- Stock counts #menu == 0 as a blank row. A named-only field
            -- occupies no space there, but keeps its index and MEL metadata.
            local target = {[1] = raw.Name}
            for k, v in pairs(raw) do target[k] = v end
            view[index] = target
        elseif isnumber(index) and istable(raw) and isstring(raw[1]) then
            local field = MEL.Helpers.SpawnerEnsureNamedFormat(raw)
            local target = {}
            for k, v in pairs(raw) do target[k] = v end
            view[index] = target
            if raw[2] ~= nil or Language.Has("Entities." .. class .. ".Spawner." .. field.Name .. ".Name") then
                target[2] = Language.GetSpawnerFieldName(class, field)
            end
            if field.Type == "List" and istable(field.Elements) then
                target[4] = {}
                for i in pairs(field.Elements) do
                    target[4][i] = Language.GetSpawnerElementName(class, field, i)
                end
            end
        end
    end
    view.Name = name or source.Name
    ent.Spawner = view
    MEL.SpawnerSources[view] = source
end

-- Metrostroi owns file parsing, fallback, reload commands and its "language"
-- cvar callback. Replace only the destructive application step.
function Language.Install()
    if Metrostroi.MELRestoreLanguageDefaults then Metrostroi.MELRestoreLanguageDefaults() end
    cvars.RemoveChangeCallback("metrostroi_language", "ext_language")
    function Metrostroi.LoadLanguage(lang, force)
        lang = lang or Metrostroi.ChoosedLang
        local phrases = Metrostroi.Languages and Metrostroi.Languages[lang]
        if not phrases then return end
        Metrostroi.ChoosedLang = lang
        Metrostroi.CurrentLanguageTable = phrases
        Language.Refresh()
        local soft = GetConVar("metrostroi_language_softreload")
        if force or not soft or soft:GetInt() ~= 1 then
            RunConsoleCommand("spawnmenu_reload")
            hook.Run("GameContentChanged")
        end
    end
    Language.Refresh()
end
