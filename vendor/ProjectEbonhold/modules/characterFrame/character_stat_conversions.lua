-- Feuille de personnage : les conversions de stat de classe dans l'infobulle, comme retail.
--
-- Sur Ashendor, les talents de conversion sont des sorts de base de la classe (SpellLevelMgr,
-- niveau 1, 2026-09-15) : 50 % de l'Intelligence du mage en puissance des sorts, 100 % de
-- l'Intelligence du chasseur en puissance d'attaque a distance, etc. L'infobulle d'origine ne
-- le dit pas. On ajoute, a la suite de ce que la stat donne deja, une ligne par effet :
-- "Increases Spell Power by 470." - sans detail de provenance, comme retail.
--
-- Valeurs lues dans spells.spell (dev, 2026-11-10 ; toutes reverifiees le 2026-11-19 et dans Spell.dbc le 2026-11-27). Le serveur prend la stat totale
-- (Unit::GetStat), on fait pareil avec la valeur effective de UnitStat.
-- Changer une valeur cote serveur = la changer ici aussi.

if type(PaperDollFrame_SetStat) ~= "function" then return end

local L = ProjectEbonhold.L
local STR, AGI, STA, INT, SPI = 1, 2, 3, 4, 5

-- Selon la classe seulement : tout ce qui est ici est un sort de base de la classe. Les
-- procs et buffs de glyphe (Expose Weakness, Life Tap, Shadowy Insight) n'y sont pas.
-- to : sp = puissance des sorts (degats et soins), heal = soins seulement, ap, rap, mp5, armor,
-- moonkin / tree = conversions du druide qui ne jouent que dans cette forme (dit dans la ligne).
local CONVERSIONS = {
    PALADIN = {
        { from = INT, pct = 50, to = "sp" },    -- 31841 Holy Guidance (50 % since 2026-11-26)
        { from = STR, pct = 50, to = "sp" },    -- 53592 Touched by the Light
    },
    HUNTER = {
        { from = INT, pct = 100, to = "rap" },  -- 34484 Careful Aim
        { from = STA, pct = 50, to = "ap" },    -- 56341 Hunter vs. Wild
        { from = STA, pct = 50, to = "rap" },
    },
    PRIEST = {
        { from = INT, pct = 50, to = "sp" },    -- 15031 Spiritual Guidance (Intellect since 2026-11-20, 50 % since 2026-11-26)
        { from = INT, pct = 150, to = "armor" }, -- 54659 Arcane Fortitude (tissu, 2026-11-20)
    },
    SHAMAN = {
        { from = INT, pct = 50, to = "sp" },    -- 30869 Nature's Blessing (50 % since 2026-11-26)
        { from = INT, pct = 100, to = "ap" },   -- 51885 Mental Dexterity
        { from = INT, pct = 12, to = "mp5" },   -- 30666 Unrelenting Storm
    },
    MAGE = {
        { from = INT, pct = 50, to = "sp" },    -- 31588 Mind Mastery (50 % since 2026-11-26)
        { from = INT, pct = 150, to = "armor" }, -- 54659 Arcane Fortitude (tissu, 2026-11-20)
    },
    WARLOCK = {
        { from = INT, pct = 50, to = "sp" },    -- 92140 Fel Attunement (50 % Int since 2026-11-26)
        { from = INT, pct = 150, to = "armor" }, -- 54659 Arcane Fortitude (tissu, 2026-11-20)
    },
    DRUID = {
        { from = INT, pct = 50, to = "sp" },    -- 33591 Lunar Guidance (50 % since 2026-11-26)
        { from = AGI, pct = 50, to = "heal" },  -- 33873 Nurturing Instinct
        { from = INT, pct = 10, to = "mp5" },   -- 33956 Dreamstate
        { from = SPI, pct = 50, to = "moonkin" },   -- 48396 Improved Moonkin Form (50 % since 2026-11-26)
        { from = SPI, pct = 50, to = "tree" },      -- 48537 Improved Tree of Life (50 % since 2026-11-26)
    },
}

-- 1 PA par 36 d'armure : 61222 Armored to the Teeth (guerrier), 49393 Bladed Armor (DK).
local ARMOR_PER_AP = { WARRIOR = 36, DEATHKNIGHT = 36 }

local LINE_FORMAT = {
    sp      = L["Increases Spell Power by %s."],
    heal    = L["Increases healing done by your spells by %s."],
    ap      = L["Increases Attack Power by %s."],
    rap     = L["Increases Ranged Attack Power by %s."],
    mp5     = L["Increases mana regeneration by %s every 5 seconds."],
    armor   = L["Increases Armor by %s."],
    moonkin = L["Increases spell damage by %s in Moonkin Form."],
    tree    = L["Increases healing done by your spells by %s in Tree of Life Form."],
}

-- La valeur en blanc dans la ligne doree, comme les chiffres des infobulles retail.
local function White(value)
    return (HIGHLIGHT_FONT_COLOR_CODE or "|cffffffff") .. value .. (FONT_COLOR_CODE_CLOSE or "|r")
end
local LINE_ORDER = { "sp", "heal", "ap", "rap", "mp5", "armor", "moonkin", "tree" }

local _, playerClass = UnitClass("player")

local function AppendLines(statFrame, lines)
    if #lines == 0 then return end
    local text = table.concat(lines, "\n")
    if statFrame.tooltip2 and statFrame.tooltip2 ~= "" then
        statFrame.tooltip2 = statFrame.tooltip2 .. "\n" .. text
    else
        statFrame.tooltip2 = text
    end
end

-- La ligne de critique de l'infobulle d'origine ne dit pas QUEL critique : l'Agilite ne donne que
-- le critique physique (melee et distance), l'Intelligence que le critique des sorts. On remplace
-- cette ligne, telle que la FrameXML l'a formatee, par une ligne qui le dit (2026-11-29).
-- La ligne d'origine est celle de DEFAULT_STATn_TOOLTIP qui porte le "%.2f" : on la reformate
-- avec la meme valeur et on la cherche en texte brut, ce qui marche dans toutes les langues.
local CRIT_LINE = {
    [AGI] = { text = L["Increases Melee and Ranged Critical Hit chance by %s"], value = function() return GetCritChanceFromAgility("player") end },
    [INT] = { text = L["Increases Spell Critical Hit chance by %s"], value = function() return GetSpellCritChanceFromIntellect("player") end },
}

local function ClarifyCritLine(statFrame, statIndex)
    local entry = CRIT_LINE[statIndex]
    if not entry then return end
    local crit = entry.value()
    if type(crit) ~= "number" then return end
    local ours = format(entry.text, format("%.2f%%", crit))
    local tooltip = statFrame.tooltip2

    -- Sans mana (guerrier, voleur, DK), la FrameXML efface la ligne de l'Intelligence : il ne
    -- reste rien, ou seulement "\n" + le bonus du familier. On y met la ligne nous-memes, pour
    -- qu'un joueur physique voie que l'Intelligence ne lui donne pas de critique de melee.
    if statIndex == INT and not UnitHasMana("player") then
        statFrame.tooltip2 = ours .. (type(tooltip) == "string" and tooltip or "")
        return
    end

    if type(tooltip) ~= "string" or tooltip == "" then return end
    local template = _G["DEFAULT_STAT" .. statIndex .. "_TOOLTIP"]
    if type(template) ~= "string" then return end
    for line in template:gmatch("[^\n]+") do
        if line:find("%.2f", 1, true) then
            local ok, stock = pcall(format, line, crit)
            local s, e
            if ok then s, e = tooltip:find(stock, 1, true) end
            if s then
                statFrame.tooltip2 = tooltip:sub(1, s - 1) .. ours .. tooltip:sub(e + 1)
            end
            return
        end
    end
end

hooksecurefunc("PaperDollFrame_SetStat", function(statFrame, statIndex)
    if not statFrame then return end
    ClarifyCritLine(statFrame, statIndex)
    local list = CONVERSIONS[playerClass]
    if not list then return end
    local _, effective = UnitStat("player", statIndex)
    if not effective or effective <= 0 then return end

    local totals = {}
    for _, c in ipairs(list) do
        if c.from == statIndex then
            totals[c.to] = (totals[c.to] or 0) + effective * c.pct / 100
        end
    end

    local lines = {}
    for _, key in ipairs(LINE_ORDER) do
        local value = totals[key] and math.floor(totals[key])
        if value and value > 0 then
            lines[#lines + 1] = format(LINE_FORMAT[key], White(value))
        end
    end
    AppendLines(statFrame, lines)
end)

if type(PaperDollFrame_SetArmor) == "function" and ARMOR_PER_AP[playerClass] then
    hooksecurefunc("PaperDollFrame_SetArmor", function(statFrame, unit)
        if not statFrame or (unit and unit ~= "player") then return end
        local _, effectiveArmor = UnitArmor("player")
        local ap = effectiveArmor and math.floor(effectiveArmor / ARMOR_PER_AP[playerClass])
        if ap and ap > 0 then
            AppendLines(statFrame, { format(LINE_FORMAT.ap, White(ap)) })
        end
    end)
end
