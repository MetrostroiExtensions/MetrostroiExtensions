local Presets = {}
Presets.__index = Presets
local folder = "metrostroi_extensions/spawner"
local schema = "https://raw.githubusercontent.com/MetrostroiExtensions/MetrostroiExtensions/refs/heads/main/data_static/spawner_schema_v1.json"

local transliteration = {
    ["а"] = "a", ["б"] = "b", ["в"] = "v", ["г"] = "g", ["д"] = "d", ["е"] = "e",
    ["ё"] = "yo", ["ж"] = "zh", ["з"] = "z", ["и"] = "i", ["й"] = "y", ["к"] = "k",
    ["л"] = "l", ["м"] = "m", ["н"] = "n", ["о"] = "o", ["п"] = "p", ["р"] = "r",
    ["с"] = "s", ["т"] = "t", ["у"] = "u", ["ф"] = "f", ["х"] = "kh", ["ц"] = "ts",
    ["ч"] = "ch", ["ш"] = "sh", ["щ"] = "shch", ["ъ"] = "", ["ы"] = "y", ["ь"] = "",
    ["э"] = "e", ["ю"] = "yu", ["я"] = "ya"
}

local function safeName(name)
    local parts = {}
    for _, code in utf8.codes(string.lower(name)) do
        if code >= 1040 and code <= 1071 then code = code + 32 end
        if code == 1025 then code = 1105 end
        local c = utf8.char(code)
        parts[#parts + 1] = transliteration[c] or c:match("[a-z0-9]") or "_"
    end
    return table.concat(parts):sub(1, 80)
end

local function validClass(class)
    return isstring(class) and class:match("^[%w_%-]+$") ~= nil
end

local function read(path, expectedClass)
    local json = file.Read(path, "DATA")
    if not json then return end
    local ok, data = pcall(util.JSONToTable, json)
    if not ok or not istable(data) or not validClass(data.entityClass)
        or expectedClass and data.entityClass ~= expectedClass
        or data.options ~= nil and not istable(data.options) then
        MEL._LogWarning("Ignoring invalid spawner preset " .. path)
        return
    end
    local preset = {entityClass = data.entityClass, options = {}}
    if isstring(data.name) and data.name ~= "" then preset.name = data.name end
    if isnumber(data.wagonCount) and data.wagonCount >= 1 and data.wagonCount % 1 == 0 then
        preset.wagonCount = data.wagonCount
    end
    for name, value in pairs(data.options or {}) do
        if isstring(name) and (isbool(value) or isnumber(value) or isstring(value)) then
            preset.options[name] = value
        end
    end
    return preset
end

local function write(path, settings, name)
    local json = util.TableToJSON({
        ["$schema"] = schema, entityClass = settings.entityClass,
        name = name, options = settings.options
    }, MEL.IsDebug())
    if not json then return false end
    return file.Write(path, json) ~= false
end

function Presets.New()
    return setmetatable({}, Presets)
end

function Presets:List(class)
    -- Only read the directory when the presets menu is actually opened.
    if not self.byClass then
        self.byClass = {}
        local files = file.Find(folder .. "/*.json", "DATA")
        for _, name in ipairs(files) do
            local preset = read(folder .. "/" .. name)
            if preset then
                local group = self.byClass[preset.entityClass] or {}
                self.byClass[preset.entityClass] = group
                preset.fileName = name
                preset.name = preset.name or name:sub(1, -6)
                group[#group + 1] = preset
            end
        end
    end
    return self.byClass[class] or {}
end

function Presets:Create(name, settings)
    if not validClass(settings.entityClass) then return false end
    file.CreateDir(folder)
    local base = folder .. "/preset_" .. safeName(name) .. os.date("_%Y_%m_%d-%H_%M_%S")
    local path, n = base .. ".json", 1
    while file.Exists(path, "DATA") do
        n = n + 1
        path = base .. "_" .. n .. ".json"
    end
    if not write(path, settings, name) then return false end
    self.byClass = nil
    return true
end

function Presets:Delete(preset)
    local group = self.byClass and self.byClass[preset.entityClass]
    for index, entry in ipairs(group or {}) do
        if entry == preset then
            local path = folder .. "/" .. entry.fileName
            file.Delete(path)
            if file.Exists(path, "DATA") then return false end
            table.remove(group, index)
            return true
        end
    end
    return false
end

function Presets.SaveLatest(settings)
    if not validClass(settings.entityClass) then return false end
    file.CreateDir(folder .. "/latest")
    return write(folder .. "/latest/" .. settings.entityClass .. ".json", settings)
end

function Presets.LoadLatest(class)
    if validClass(class) then return read(folder .. "/latest/" .. class .. ".json", class) end
end

return Presets
