local Language = MEL.Language

function Language.GetCurrent()
    return Metrostroi.ChoosedLang
end

function Language.Has(key)
    local phrases = Metrostroi.CurrentLanguageTable
    return phrases ~= nil and phrases[key] ~= nil
end

function Language.Get(key, fallback)
    local phrases = Metrostroi.CurrentLanguageTable
    return (phrases and phrases[key]) or fallback or key
end

function Language.GetSpawnerFieldName(class, field)
    local key = "Entities." .. class .. ".Spawner." .. field.Name .. ".Name"
    return Language.Get(key, Language.Get(field.Translation or field.Name))
end

-- Pass the result of a dynamic list explicitly. Never call its generator here.
function Language.GetSpawnerElementName(class, field, index, elements)
    elements = elements or field.Elements
    if not istable(elements) or elements[index] == nil then return end
    local id = elements[index]
    if not isstring(id) and not isnumber(id) then return id end
    local prefix = "Entities." .. class .. ".Spawner." .. field.Name .. "."
    if id ~= "Name" and Language.Has(prefix .. id) then return Language.Get(prefix .. id) end
    return Language.Get(prefix .. index, Language.Get(id))
end

function Language.GetSectionName(class, section)
    return Language.Get("Entities." .. class .. ".Spawner.Section." .. section,
        Language.Get("Spawner.Section." .. section, section))
end
