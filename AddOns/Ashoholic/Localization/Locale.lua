local addon = _G[...]
local Locale = {}
addon.Locale = Locale

Locale.languages = {
    { "enUS", "English" }, { "deDE", "Deutsch" },
    { "esES", "Español" }, { "frFR", "Français" }, { "ruRU", "Русский" },
}

local catalogues, supported = {}, {}
local active = "enUS"
for _, language in ipairs(Locale.languages) do supported[language[1]] = true end

function Locale.IsSupported(code)
    return supported[code] == true
end

function Locale.Register(code, entries)
    if not Locale.IsSupported(code) or catalogues[code] then
        error("Ashoholic cannot register locale " .. tostring(code))
    end
    catalogues[code] = entries
end

function Locale.Suggested()
    local code = GetLocale()
    if code == "esMX" then return "esES" end
    return Locale.IsSupported(code) and code or "enUS"
end

function Locale.Activate(code)
    if not Locale.IsSupported(code) then error("Ashoholic cannot activate an unsupported language.") end
    active = code
end

function Locale.Active()
    return active
end

-- Lua's string.upper only changes the English letters a-z. Headings in other
-- languages also need accented Latin letters (ä -> Ä, é -> É) and Cyrillic
-- letters (д -> Д) changed, so these UTF-8 byte patterns handle them.
-- The German ß has no single-letter capital and is left as it is.
function Locale.Upper(text)
    text = string.upper(text)
    -- Latin-1 lower-case letters à..þ (except ÷) are C3 A0..BE; capitals are 32 lower.
    text = text:gsub("\195([\160-\190])", function(byte)
        if byte == "\183" then return "\195\183" end
        return "\195" .. string.char(string.byte(byte) - 32)
    end)
    text = text:gsub("\197\147", "\197\146") -- œ -> Œ
    -- Cyrillic а..п (D0 B0..BF) -> А..П (D0 90..9F).
    text = text:gsub("\208([\176-\191])", function(byte)
        return "\208" .. string.char(string.byte(byte) - 32)
    end)
    -- Cyrillic р..я (D1 80..8F) -> Р..Я (D0 A0..AF), and ё (D1 91) -> Ё (D0 81).
    text = text:gsub("\209([\128-\143])", function(byte)
        return "\208" .. string.char(string.byte(byte) + 32)
    end)
    text = text:gsub("\209\145", "\208\129")
    return text
end

-- The reverse of Locale.Upper, used so searches ignore letter case in every
-- supported language.
function Locale.Lower(text)
    text = string.lower(text)
    text = text:gsub("\195([\128-\158])", function(byte)
        if byte == "\151" then return "\195\151" end -- × has no lower-case form
        return "\195" .. string.char(string.byte(byte) + 32)
    end)
    text = text:gsub("\197\146", "\197\147") -- Œ -> œ
    -- Cyrillic Ё (D0 81) -> ё (D1 91), then А..П (D0 90..9F) -> а..п (D0 B0..BF).
    text = text:gsub("\208\129", "\209\145")
    text = text:gsub("\208([\144-\175])", function(byte)
        local value = string.byte(byte)
        -- Р..Я (D0 A0..AF) move to the next lead byte: р..я (D1 80..8F).
        if value >= 160 then return "\209" .. string.char(value - 32) end
        return "\208" .. string.char(value + 32)
    end)
    return text
end

local function Plural(code, count)
    count = math.abs(count)
    if code == "ruRU" then
        if count % 1 ~= 0 then return "other" end
        local last, lastTwo = count % 10, count % 100
        if last == 1 and lastTwo ~= 11 then return "one" end
        if last >= 2 and last <= 4 and (lastTwo < 12 or lastTwo > 14) then return "few" end
        return "many"
    end
    if count == 1 or (count == 0 and code == "frFR") then return "one" end
    return "other"
end

function Locale.Text(key, fields, code)
    code = code or active
    local entries = catalogues[code]
    local message = entries and entries[key]
    local function SelectForm(forms, language)
        local count = fields and fields.count
        if type(count) ~= "number" then error("Ashoholic plural message " .. key .. " needs a numeric count.") end
        return forms[Plural(language, count)]
    end
    if type(message) == "table" then message = SelectForm(message, code) end
    if not message then
        message = catalogues.enUS[key]
        if type(message) == "table" then message = SelectForm(message, "enUS") end
    end
    if not message then error("Ashoholic has no English message for " .. tostring(key)) end
    if not fields then return message end
    return (message:gsub("{([%w_]+)}", function(name)
        local value = fields[name]
        if value == nil then error("Ashoholic message " .. key .. " needs " .. name) end
        return tostring(value)
    end))
end

-- Lower layers (Data, Sync, item-group rules, the ProjectEbonhold integration)
-- report problems as fixed English sentences, because tests and other code
-- compare those exact texts. The UI passes such a sentence through
-- Locale.Message just before showing it. If the sentence (with or without an
-- "Ashoholic item groups: " style prefix) is also a message in enUS.lua, the
-- player sees that message in their own language. Anything else, such as a
-- message that contains a server reply, is shown unchanged.
local messageKeys
function Locale.Message(text)
    if type(text) ~= "string" or active == "enUS" then return text end
    if not messageKeys then
        -- Built once, on first use, after every locale file has registered.
        messageKeys = {}
        for key, value in pairs(catalogues.enUS) do
            if type(value) == "string" and not value:find("{", 1, true) then
                -- pairs() has no fixed order; keep the alphabetically first
                -- key so the same sentence always picks the same translation.
                local current = messageKeys[value]
                if not current or key < current then messageKeys[value] = key end
            end
        end
    end
    local key = messageKeys[text]
    if not key then
        local rest = text:match("^Ashoholic[^:]*: (.+)$")
        key = rest and messageKeys[rest]
    end
    return key and Locale.Text(key) or text
end
