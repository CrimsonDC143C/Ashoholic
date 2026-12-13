local L, T = ProjectEbonhold.L, ProjectEbonhold.T
-- cache_cards.lua -- the loot cards: a choice of up to three cards, the player keeps one (owner, 2026-11-28).
--
-- Server side (Ashendor/LootCards): every card choice of the game - an opened gear cache, a raid boss's loot - waits
-- on the character, and they pile up. The first one comes as
--   SEND_LOOT_CARDS_OFFER "OFFER|<entry>~<map>~<map name>~<count>~<affix>;...|<bonus 0/1>|<choices waiting after it>|<de>"
-- (also when the add-on asks with REQUEST_LOOT_CARDS_OFFER: login, /reload, /cache, after each pick). A click on a card
-- sends REQUEST_LOOT_CARDS_PICK "<index 0-based>"; the server hands the item over and answers "OK|<entry>|<bonus>",
-- or "FAIL|bags" (no room: the choice stays) / "FAIL|<reason>". Closing the window keeps the choice: it comes back with
-- /cache or the next login. Cards never open in combat: they wait for its end.
-- <de> is one 0/1 per card (owner, 2026-11-30): a 1 is a card the character could disenchant (enough Enchanting), with a
-- Disenchant button under it that sends "<index>|de" - its materials instead of the item; "FAIL|disenchant" keeps the cards.
-- The Pass button under the cards sends "skip": none of them is taken, the server answers "SKIP|<choices still waiting>".
-- A field after <de>, "|<cache 0/1>": 1 = a gear cache (weekly Dungeon Finder cache, Call Board cache), not a boss's hand.
-- Pass and Disenchant on a cache ask first (a player lost his weekly cache to one misclick, 2026-12-06); a boss's hand
-- keeps the one click, dungeon farmers pick hundreds a day. An older server sends no field: no question.
-- "OPENED|<choices waiting>" follows the OFFER of a Hero's Call cache the player just opened: the add-on asks again and
-- shows the cards, even when they were closed with the cross (bug 4787).
--
-- The card, as validated on the proposal page (https://claude.ai/artifact/MAnUU2cjCA9XmZLFeaxfw2, v13):
--   the echo card's stone, rim and breathing edge light, tinted with the item's QUALITY (perks.lua qualityInfo colours);
--   at the top, the loading-screen painting of the dungeon or raid the piece drops in (source map from the server,
--   MAP_SCREEN below, generated from Map.dbc + LoadingScreens.dbc) (no name over it: owner, 2026-11-28);
--   the item icon round in the Dragonflight portrait ring, tinted with the quality (assets\cache_card_ring, greys):
--   a dark disc with a round hole (cache_card_icon_mat) hides the square's corners - SetPortraitToTexture left the
--   icon square here (owner, 2026-11-28);
--   the painting melts into the stone (cache_card_paint_fade, the same stone with a clear middle, drawn over it);
--   the gap with the piece worn on that slot: a pill on the ring (the loot toast's green arrow and +N item levels, or
--   -N in red) and a column of gaps beside the stats (green better, red worse, "(new)").
-- The client can't tilt a frame or scale text cleanly: the back (no text) is what scales while dealt, the turn is the
-- back narrowing then the face widening, and the text fades in once the face is whole (perks.lua CardFx does the same).

local FRAME_NAME = "EbonholdCacheCards"
local ASSETS = "Interface\\AddOns\\ProjectEbonhold\\assets\\"
local GLOW = "Interface\\GLUES\\Models\\UI_Draenei\\GenericGlow64"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local TOAST = ASSETS .. "loottoast\\LootToastAtlas"
local ARROW_UP = { 878 / 1024, 896 / 1024, 79 / 512, 106 / 512 }   -- the loot toast's green upgrade arrow

-- Dungeons and raids -> their loading screen (Map.dbc LoadingScreenID -> LoadingScreens.dbc), every file checked present
local MAP_SCREEN = {
    [33] = "Interface\\Glues\\LoadingScreens\\LoadScreenShadowFangKeep", -- Shadowfang Keep
    [34] = "Interface\\Glues\\LoadingScreens\\LoadScreenStormwindStockade", -- Stormwind Stockade
    [36] = "Interface\\Glues\\LoadingScreens\\LoadScreenDeadmines", -- Deadmines
    [43] = "Interface\\Glues\\LoadingScreens\\LoadScreenWailingCaverns", -- Wailing Caverns
    [44] = "Interface\\Glues\\LoadingScreens\\LoadScreenRuinedCity", -- <unused> Monastery
    [47] = "Interface\\Glues\\LoadingScreens\\LoadScreenRazorfenKraul", -- Razorfen Kraul
    [48] = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackFathomDeeps", -- Blackfathom Deeps
    [70] = "Interface\\Glues\\LoadingScreens\\LoadScreenUldaman", -- Uldaman
    [90] = "Interface\\Glues\\LoadingScreens\\LoadScreenGnomeregan", -- Gnomeregan
    [109] = "Interface\\Glues\\LoadingScreens\\LoadScreenSunkenTemple", -- Sunken Temple
    [129] = "Interface\\Glues\\LoadingScreens\\LoadScreenRazorfenDowns", -- Razorfen Downs
    [189] = "Interface\\Glues\\LoadingScreens\\LoadScreenMonastery", -- Scarlet Monastery
    [209] = "Interface\\Glues\\LoadingScreens\\LoadScreenZulFarrak", -- Zul'Farrak
    [229] = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackrockSpire", -- Blackrock Spire
    [230] = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackrockDepths", -- Blackrock Depths
    [249] = "Interface\\Glues\\LoadingScreens\\LoadScreenRaid", -- Onyxia's Lair
    [269] = "Interface\\Glues\\LoadingScreens\\LoadScreenCavernsTime", -- Opening of the Dark Portal
    [289] = "Interface\\Glues\\LoadingScreens\\LoadScreenScholomance", -- Scholomance
    [309] = "Interface\\Glues\\LoadingScreens\\LoadScreenZulGurub", -- Zul'Gurub
    [329] = "Interface\\Glues\\LoadingScreens\\LoadScreenStrathome", -- Stratholme
    [349] = "Interface\\Glues\\LoadingScreens\\LoadScreenMaraudon", -- Maraudon
    [389] = "Interface\\Glues\\LoadingScreens\\LoadScreenRagefireChasm", -- Ragefire Chasm
    [409] = "Interface\\Glues\\LoadingScreens\\LoadScreenMoltenCore", -- Molten Core
    [429] = "Interface\\Glues\\LoadingScreens\\LoadScreenDireMaul", -- Dire Maul
    [469] = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackWingLair", -- Blackwing Lair
    [509] = "Interface\\Glues\\LoadingScreens\\LoadScreenAhnQiraj20man", -- Ruins of Ahn'Qiraj
    [531] = "Interface\\Glues\\LoadingScreens\\LoadScreenAhnQiraj40man", -- Ahn'Qiraj Temple
    [532] = "Interface\\Glues\\LoadingScreens\\LoadScreenKarazhan", -- Karazhan
    [533] = "Interface\\Glues\\LoadingScreens\\LoadScreenNaxxramas", -- Naxxramas
    [534] = "Interface\\Glues\\LoadingScreens\\LoadScreenCavernsTime", -- The Battle for Mount Hyjal
    [540] = "Interface\\Glues\\LoadingScreens\\LoadScreenHellfireCitadel", -- Hellfire Citadel: The Shattered Halls
    [542] = "Interface\\Glues\\LoadingScreens\\LoadScreenHellfireCitadel", -- Hellfire Citadel: The Blood Furnace
    [543] = "Interface\\Glues\\LoadingScreens\\LoadScreenHellfireCitadel", -- Hellfire Citadel: Ramparts
    [544] = "Interface\\Glues\\LoadingScreens\\LoadScreenHellfireCitadelRaid", -- Magtheridon's Lair
    [545] = "Interface\\Glues\\LoadingScreens\\LoadScreenCoilFang", -- Coilfang: The Steamvault
    [546] = "Interface\\Glues\\LoadingScreens\\LoadScreenCoilFang", -- Coilfang: The Underbog
    [547] = "Interface\\Glues\\LoadingScreens\\LoadScreenCoilFang", -- Coilfang: The Slave Pens
    [548] = "Interface\\Glues\\LoadingScreens\\LoadScreenCoilFang", -- Coilfang: Serpentshrine Cavern
    [550] = "Interface\\Glues\\LoadingScreens\\LoadScreenTempestKeep", -- Tempest Keep
    [552] = "Interface\\Glues\\LoadingScreens\\LoadScreenTempestKeep", -- Tempest Keep: The Arcatraz
    [553] = "Interface\\Glues\\LoadingScreens\\LoadScreenTempestKeep", -- Tempest Keep: The Botanica
    [554] = "Interface\\Glues\\LoadingScreens\\LoadScreenTempestKeep", -- Tempest Keep: The Mechanar
    [555] = "Interface\\Glues\\LoadingScreens\\LoadScreenAuchindoun", -- Auchindoun: Shadow Labyrinth
    [556] = "Interface\\Glues\\LoadingScreens\\LoadScreenAuchindoun", -- Auchindoun: Sethekk Halls
    [557] = "Interface\\Glues\\LoadingScreens\\LoadScreenAuchindoun", -- Auchindoun: Mana-Tombs
    [558] = "Interface\\Glues\\LoadingScreens\\LoadScreenAuchindoun", -- Auchindoun: Auchenai Crypts
    [560] = "Interface\\Glues\\LoadingScreens\\LoadScreenCavernsTime", -- The Escape From Durnholde
    [564] = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackTemple", -- Black Temple
    [565] = "Interface\\Glues\\LoadingScreens\\LoadScreenGruulsLair", -- Gruul's Lair
    [568] = "Interface\\Glues\\LoadingScreens\\LoadScreenZulAman", -- Zul'Aman
    [574] = "Interface\\Glues\\LoadingScreens\\LoadScreenUtgarde", -- Utgarde Keep
    [575] = "Interface\\Glues\\LoadingScreens\\LoadScreenUtgardePinnecle", -- Utgarde Pinnacle
    [576] = "Interface\\Glues\\LoadingScreens\\LoadScreenNexus70", -- The Nexus
    [578] = "Interface\\Glues\\LoadingScreens\\LoadScreenNexus80", -- The Oculus
    [580] = "Interface\\Glues\\LoadingScreens\\LoadScreenSunwell", -- The Sunwell
    [585] = "Interface\\Glues\\LoadingScreens\\LoadScreenSunwell5Man", -- Magister's Terrace
    [595] = "Interface\\Glues\\LoadingScreens\\LoadScreenOldStrathome", -- The Culling of Stratholme
    [598] = "Interface\\Glues\\LoadingScreens\\LoadScreenEasternKingdom", -- Sunwell Fix (Unused)
    [599] = "Interface\\Glues\\LoadingScreens\\LoadScreenUlduar77", -- Halls of Stone
    [600] = "Interface\\Glues\\LoadingScreens\\LoadScreenDrakTharon", -- Drak'Tharon Keep
    [601] = "Interface\\Glues\\LoadingScreens\\LoadScreenAzjolUpperCity", -- Azjol-Nerub
    [602] = "Interface\\Glues\\LoadingScreens\\LoadScreenUlduar80", -- Halls of Lightning
    [603] = "Interface\\Glues\\LoadingScreens\\LOADSCREENULDUARRAID", -- Ulduar
    [604] = "Interface\\Glues\\LoadingScreens\\LoadScreenGunDrak", -- Gundrak
    [608] = "Interface\\Glues\\LoadingScreens\\LoadScreenDalaranPrison", -- Violet Hold
    [615] = "Interface\\Glues\\LoadingScreens\\LoadScreenChamberBlack", -- The Obsidian Sanctum
    [616] = "Interface\\Glues\\LoadingScreens\\LoadScreenMalygos", -- The Eye of Eternity
    [619] = "Interface\\Glues\\LoadingScreens\\LoadScreenAzjolNerub76", -- Ahn'kahet: The Old Kingdom
    [624] = "Interface\\Glues\\LoadingScreens\\LoadScreenWintergrasp", -- Vault of Archavon
    [631] = "Interface\\Glues\\LoadingScreens\\loadscreenicecrowncitadel", -- Icecrown Citadel
    [632] = "Interface\\Glues\\LoadingScreens\\loadscreenicecrown5man", -- The Forge of Souls
    [649] = "Interface\\Glues\\LoadingScreens\\LoadScreenArgentRaid", -- Trial of the Crusader
    [650] = "Interface\\Glues\\LoadingScreens\\LoadScreenArgentDungeon", -- Trial of the Champion
    [658] = "Interface\\Glues\\LoadingScreens\\loadscreenpitofsaron", -- Pit of Saron
    [668] = "Interface\\Glues\\LoadingScreens\\loadscreenhallsofreflection", -- Halls of Reflection
    [724] = "Interface\\Glues\\LoadingScreens\\loadscreenrubysanctum", -- The Ruby Sanctum
    [801] = "Interface\\Glues\\LoadingScreens\\LoadScreenWailingCaverns", -- Wailing Caverns Lite
    [804] = "Interface\\Glues\\LoadingScreens\\LoadScreenStormwindStockade", -- The Stockade
}
-- No boss drops it: the continent of its item level
local function FallbackScreen(itemLevel)
    if (itemLevel or 0) >= 187 then return "Interface\\Glues\\LoadingScreens\\LoadScreenNorthrend" end
    if (itemLevel or 0) >= 93 then return "Interface\\Glues\\LoadingScreens\\LoadScreenOutland" end
    return "Interface\\Glues\\LoadingScreens\\LoadScreenEasternKingdom"
end
-- the painting's crop in its 1024 square: under the WoW logo, at the card window's 200 x 146
local PAINT_COORDS = { 0.1165, 0.8835, 0.30, 0.86 }
-- Textures from the server repo's tools/callboard/gen_cache_card_art.py: the stone (even, no art window), the same
-- stone over the painting with a clear middle (the painting melts into the card), the rim, and a dark disc with a
-- round hole over the item icon (the icon reads round whatever the client does with a square icon)
local STOCK, PAINT_FADE, RIM, ICON_MAT = ASSETS .. "cache_card_stock", ASSETS .. "cache_card_paint_fade", ASSETS .. "cache_card_rim", ASSETS .. "cache_card_icon_mat"
local ICON_TRIM = { 0.08, 0.92, 0.08, 0.92 }              -- the icon's own bevel, under the ring anyway

-- rim = the card's frame, ring and glow; text = the name (perks.lua qualityInfo: plain blue and purple are too dark)
local QUALITY = {
    [2] = { rim = { 0.1, 1.0, 0.1 }, text = { 0.1, 1.0, 0.1 } },
    [3] = { rim = { 0.15, 0.5, 1.0 }, text = { 0.3, 0.59, 1.0 } },
    [4] = { rim = { 0.6, 0.2, 1.0 }, text = { 0.74, 0.49, 1.0 } },
    [5] = { rim = { 1.0, 0.5, 0.0 }, text = { 1.0, 0.5, 0.0 } },
}
local function Quality(q) return QUALITY[q] or QUALITY[(q or 0) > 5 and 5 or 2] end

-- Character slots an equip location goes in: the gap is taken against the weakest worn piece of them
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_THROWN = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_RELIC = { 18 },
}
local PRIMARY = { "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPIRIT_SHORT" }
local NO_SUBTYPE = { INVTYPE_NECK = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true, INVTYPE_CLOAK = true, INVTYPE_HOLDABLE = true }
local IS_PRIMARY = {}
for _, k in ipairs(PRIMARY) do IS_PRIMARY[k] = true end

-- MAX_LINES stat rows at most (fewer when the name takes two lines): more reads as a wall of numbers (owner,
-- 2026-11-28); the rest is in the tooltip, and the last row says how many are left out
local CARD_W, CARD_H, PITCH, MAX_LINES, ROW_H = 216, 340, 232, 6, 14
-- The echo cards' place and size (a player, 2026-11-30: "let loot cards go to the same spot as the echo cards with the
-- same size"): perks.lua's row (CARD_PITCH above, CARD_ROW_Y, CARD_ARC: the outer cards sit lower) around the centre of
-- the echo frame, wherever Edit Mode put it, and the whole screen at the echo cards' scale (perkUIScale)
local ROW_Y, ARC = 70, 14
local ECHO_FRAME_Y = -40        -- perks.lua: where the echo frame sits until Edit Mode moves it (used if it is missing)
local ART_INSET, ART_H, ICON_Y = 8, 146, -118          -- icon centre from the top of the card
local ICON, RING, MAT = 68, 82, 128                    -- MAT: gen_cache_card_art.py draws its hole and disc for these
local DEAL_SEC, DEAL_STAGGER, FLIP_HALF, TEXT_SEC, DEAL_DROP = 0.36, 0.11, 0.13, 0.18, 420
local HOVER_SEC, LIFT_Y, DIM_ALPHA, GLOW_REST, GLOW_HOT, SHINE_SEC, TIP_DELAY = 0.22, 24, 0.55, 0.14, 0.85, 0.5, 0.45
local BREATH = { lo = 0.35, hi = 0.7 }
local PICK_SEC, PICK_RISE, FLY_SEC, BURN_SEC, BURN_DROP = 0.5, 60, 0.45, 0.36, 46
-- The close cross: DragonUI's retail red button sheet (DragonUI/utils/atlas.lua "redbutton-*", the X between the condense and
-- expand glyphs), its pressed row and its highlight
local CLOSE_TEX = "Interface\\AddOns\\ProjectEbonhold\\DragonUI\\Textures\\UI\\redbutton2x"
local CLOSE_COORDS = {
    normal = { 39 / 256, 75 / 256, 1 / 128, 39 / 128 },
    pushed = { 39 / 256, 75 / 256, 81 / 128, 119 / 128 },
    highlight = { 115 / 256, 151 / 256, 1 / 128, 39 / 128 },
}
local CLOSE_W, CLOSE_H = 30, 32
local INFO_WAIT = 3                                      -- seconds to wait for the item cache before dealing anyway

local frame, cards, offer, state = nil, {}, nil, "hidden"
local stateAt, waitingPick, pickedIndex = 0, nil, nil
local waitingDisenchant, pickedDisenchant = false, false   -- the pick asked is a disenchant: that card burns too
-- what the row is laid out around (the echo frame, else UIParent at ECHO_FRAME_Y), and where a picked card flies to
local anchor, anchorY, flyX, flyY = UIParent, ECHO_FRAME_Y, 0, 0

-- "Skip Card Animations" (perks.lua IsSkipCardAnimations, same setting): dealt face up at once, a pick closes at once
local function SkipAnimations()
    return ProjectEbonholdOptionsService and ProjectEbonholdOptionsService:GetSetting("skipCardAnimations")
end

-- Pass ("skip") or the Disenchant of card <what> (its index): the choice is thrown away, asked of the server now.
local function SendDestroy(what)
    if what == "skip" then
        waitingPick, waitingDisenchant = "skip", false
        PlaySound("igMainMenuOptionCheckBoxOn")
        ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_PICK, "skip")
    else
        waitingPick, waitingDisenchant = what, true
        ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_PICK, (what - 1) .. "|de")
    end
end

-- The question before a cache is thrown away (see the header). Over the cards: they sit in the DIALOG strata too.
local CONFIRM = "EBONHOLD_LOOT_CARDS_DESTROY"
StaticPopupDialogs[CONFIRM] = {
    text = "%s",
    button1 = OKAY,     -- Pass or Disenchant, set by ConfirmDestroy
    button2 = CANCEL,
    OnShow = function(self) self:SetFrameStrata("FULLSCREEN_DIALOG") end,
    OnHide = function(self) self:SetFrameStrata("DIALOG") end,
    OnAccept = function(self, data)
        -- still the same choice, still open to a click (a fight, an echo choice or a card click may have come between)
        if not data or data.offer ~= offer or state ~= "dealt" or waitingPick then return end
        SendDestroy(data.what)
    end,
    showAlert = 1,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
    preferredIndex = 3,
}

local function ConfirmDestroy(text, button, what)
    StaticPopupDialogs[CONFIRM].button1 = button
    StaticPopup_Show(CONFIRM, text, nil, { offer = offer, what = what })
end

local function EchoScale()
    local perkUI = ProjectEbonhold.PerkUI
    return (perkUI and perkUI.GetScale and perkUI.GetScale()) or 1
end

-- Where the cards are dealt, movable in Edit Mode ("Loot Choice", owner 2026-12-03): an invisible frame the size of a
-- row of three cards at the echo scale, centred on the row. Until Edit Mode places it, it follows the echo frame (the
-- echo cards' spot, above); placed, it stays where the player put it (edit_mode.lua sets ebhEditModePlaced).
local ROW_W = 2 * PITCH + CARD_W
local lootAnchor = CreateFrame("Frame", "EbonholdLootCardsAnchor", UIParent)
lootAnchor:SetSize(ROW_W, CARD_H)
lootAnchor:SetPoint("CENTER", UIParent, "CENTER", 0, ECHO_FRAME_Y + ROW_Y)

local function LootAnchor(scale)
    local s = scale or EchoScale()
    lootAnchor:SetSize(ROW_W * s, CARD_H * s)
    -- the spot the player placed, set aside for one hand that it could not hold (ShowOffer): it comes back for the next
    if lootAnchor.ebhSetAsidePoint then
        if lootAnchor.ebhEditModePlaced then
            lootAnchor:ClearAllPoints()
            lootAnchor:SetPoint(unpack(lootAnchor.ebhSetAsidePoint))
        end
        lootAnchor.ebhSetAsidePoint = nil
    end
    if not lootAnchor.ebhEditModePlaced then
        -- offsets in this frame's units (UIParent's): the row sits ROW_Y above the echo frame's centre at scale s
        local echo = _G["ProjectEbonholdPerkFrame"]
        lootAnchor:ClearAllPoints()
        if echo then
            lootAnchor:SetPoint("CENTER", echo, "CENTER", 0, ROW_Y * s)
        else
            lootAnchor:SetPoint("CENTER", UIParent, "CENTER", 0, (ECHO_FRAME_Y + ROW_Y) * s)
        end
    end
    return lootAnchor
end

-- What a hand covers around the row's centre, in the cards' units: the cross on the right, the title above, Pass below.
local ROW_HALF_W, ROW_TOP, ROW_BOTTOM = PITCH + CARD_W / 2 + 16, 230, 250

-- The echo cards' scale, smaller when a hand would not fit on the screen (a small window, a big UI scale)
local function FitScale()
    local s = EchoScale()
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    if W and H and W > 0 and H > 0 then
        s = math.min(s, W / (2 * ROW_HALF_W), H / (ROW_TOP + ROW_BOTTOM))
    end
    return s
end

-- True when the whole hand dealt on anchor a at scale s is on the screen (a is a child of UIParent: UIParent's units)
local function RowOnScreen(a, s)
    local x, y = a:GetCenter()
    if not x then return false end
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    return x - ROW_HALF_W * s >= 0 and x + ROW_HALF_W * s <= W and y - ROW_BOTTOM * s >= 0 and y + ROW_TOP * s <= H
end

local function clamp(v) if v < 0 then return 0 elseif v > 1 then return 1 end return v end
local function easeOut(t) return 1 - (1 - t) ^ 3 end
local function easeIn(t) return t * t * t end
local function smooth(t) return t * t * (3 - 2 * t) end

-- One screen pixel in this frame's units (it takes the echo cards' scale): a card moved by a fraction of a pixel has its text snap to the next pixel at
-- another moment than its textures, and the lift on hover jitters. Every position is rounded to this.
local pixel = 1
local function MeasurePixel()
    local h = tonumber((GetCVar("gxResolution") or ""):match("%d+x(%d+)"))
    local scale = frame:GetEffectiveScale()
    pixel = (h and h > 0 and scale > 0) and (768 / (h * scale)) or 1
end
local function Snap(v) return math.floor(v / pixel + 0.5) * pixel end

local function Tex(parent, layer, file, w, h, blend, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    if file then t:SetTexture(file) end
    if w then t:SetSize(w, h) end
    if blend then t:SetBlendMode(blend) end
    return t
end

local function Font(parent, path, size, justify)
    local f = parent:CreateFontString(nil, "OVERLAY")
    f:SetFont(path, size)
    f:SetShadowOffset(1, -1)
    f:SetJustifyH(justify or "CENTER")
    return f
end

-- ---------------------------------------------------------------- one card

local function BuildCard(i)
    local c = { i = i, h = 0, lines = {} }
    local root = CreateFrame("Frame", nil, frame)
    root:SetSize(CARD_W, CARD_H)
    root:SetFrameLevel(frame:GetFrameLevel() + 5 + i * 8)
    c.root = root
    c.glow = Tex(root, "BACKGROUND", GLOW, CARD_W + 110, CARD_H + 110, "ADD")
    c.glow:SetPoint("CENTER")

    -- face: stone, painting, rim, edge light (the part that widens when the card turns)
    local face = CreateFrame("Frame", nil, root)
    face:SetPoint("CENTER")
    face:SetSize(CARD_W, CARD_H)
    c.face = face
    local stone = Tex(face, "BACKGROUND", STOCK)
    stone:SetAllPoints()
    c.paint = Tex(face, "BORDER")
    c.paint:SetPoint("TOPLEFT", ART_INSET, -ART_INSET)
    c.paint:SetPoint("TOPRIGHT", -ART_INSET, -ART_INSET)
    c.paint:SetHeight(ART_H)
    -- Over the painting, in a frame of its own (draw order between frames is certain, between texture sub-levels
    -- of one layer it is not on this client): the stone fade, the mist, the rim and the edge light
    local top = CreateFrame("Frame", nil, face)
    top:SetAllPoints(face)
    top:SetFrameLevel(face:GetFrameLevel() + 1)
    local fade = Tex(top, "BACKGROUND", PAINT_FADE)
    fade:SetAllPoints(c.paint)
    c.mist = Tex(top, "BORDER", GLOW, 230, 120, "ADD")
    c.mist:SetPoint("CENTER", face, "TOP", 0, ICON_Y)
    c.rim = Tex(top, "ARTWORK", RIM)
    c.rim:SetAllPoints()
    c.edge = Tex(top, "OVERLAY", ASSETS .. "echo_card_edge", nil, nil, "ADD")
    c.edge:SetAllPoints()
    c.shine = Tex(top, "OVERLAY", ASSETS .. "echo_card_shine", nil, nil, "ADD")
    c.shine:SetAllPoints()
    c.shine:Hide()

    -- content: comes once the face is whole
    local content = CreateFrame("Frame", nil, root)
    content:SetAllPoints()
    content:SetFrameLevel(root:GetFrameLevel() + 3)
    c.content = content
    -- the icon square, the dark disc that leaves only its round middle, the ring over the seam
    c.icon = Tex(content, "BORDER", nil, ICON, ICON)
    c.icon:SetPoint("CENTER", content, "TOP", 0, ICON_Y)
    c.icon:SetTexCoord(ICON_TRIM[1], ICON_TRIM[2], ICON_TRIM[3], ICON_TRIM[4])
    local mat = Tex(content, "ARTWORK", ICON_MAT, MAT, MAT)
    mat:SetPoint("CENTER", c.icon, "CENTER")
    c.ring = Tex(content, "OVERLAY", ASSETS .. "cache_card_ring", RING, RING)
    c.ring:SetPoint("CENTER", c.icon, "CENTER")
    -- the item level gap with the worn piece, on the ring
    local pill = CreateFrame("Frame", nil, content)
    pill:SetHeight(20)
    pill:SetPoint("LEFT", c.icon, "TOPRIGHT", -4, -2)
    pill:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    pill:SetBackdropColor(0, 0, 0, 0.8)
    pill:SetBackdropBorderColor(0.5, 0.5, 0.5, 0.6)
    pill:SetFrameLevel(content:GetFrameLevel() + 2)
    c.pillArrow = Tex(pill, "OVERLAY", TOAST, 10, 15)
    c.pillArrow:SetTexCoord(ARROW_UP[1], ARROW_UP[2], ARROW_UP[3], ARROW_UP[4])
    c.pillArrow:SetPoint("LEFT", 5, 0)
    c.pillText = Font(pill, "Fonts\\FRIZQT__.TTF", 11, "LEFT")
    c.pill = pill
    c.name = Font(content, "Fonts\\MORPHEUS.ttf", 18)
    c.name:SetWidth(196)
    c.name:SetPoint("TOP", content, "TOP", 0, -166)
    c.sub = Font(content, "Fonts\\FRIZQT__.TTF", 9)
    c.sub:SetPoint("TOP", c.name, "BOTTOM", 0, -2)
    c.sub:SetSize(196, 12)                              -- one line: a long slot name is cut, never wrapped
    c.sub:SetTextColor(0.72, 0.66, 0.55)
    -- Three columns of one line each: a fixed height makes a long stat name end in "..." instead of wrapping
    -- over the next row
    for k = 1, MAX_LINES do
        local line = {}
        local y = -8 - (k - 1) * ROW_H
        line.v = Font(content, "Fonts\\ARIALN.TTF", 12.5, "RIGHT")
        line.v:SetSize(42, ROW_H)                       -- room for a weapon's "1234.5"
        line.v:SetPoint("TOPLEFT", c.sub, "BOTTOM", -94, y)
        line.n = Font(content, "Fonts\\ARIALN.TTF", 12.5, "LEFT")
        line.n:SetSize(94, ROW_H)
        line.n:SetPoint("LEFT", line.v, "RIGHT", 4, 0)
        line.g = Font(content, "Fonts\\ARIALN.TTF", 12.5, "RIGHT")
        line.g:SetSize(46, ROW_H)
        line.g:SetPoint("TOPRIGHT", c.sub, "BOTTOM", 94, y)
        c.lines[k] = line
    end
    c.more = Font(content, "Fonts\\ARIALN.TTF", 11)
    c.more:SetTextColor(0.6, 0.56, 0.5)

    -- back: no text, so it can scale while it is dealt
    local back = CreateFrame("Frame", nil, root)
    back:SetPoint("CENTER")
    back:SetSize(CARD_W, CARD_H)
    back:SetFrameLevel(root:GetFrameLevel() + 5)
    local bstone = Tex(back, "BACKGROUND", STOCK)
    bstone:SetAllPoints()
    c.backPaint = Tex(back, "BORDER")
    c.backPaint:SetPoint("TOPLEFT", ART_INSET, -ART_INSET)
    c.backPaint:SetPoint("BOTTOMRIGHT", -ART_INSET, ART_INSET)
    c.backPaint:SetAlpha(0.18)
    c.backRim = Tex(back, "ARTWORK", RIM)
    c.backRim:SetAllPoints()
    c.backGlow = Tex(back, "ARTWORK", GLOW, 200, 200, "ADD")
    c.backGlow:SetPoint("CENTER")
    c.back = back

    -- the hit area stays where the card rests: lifting must not slide it from under the mouse
    local hit = CreateFrame("Button", nil, frame)
    hit:SetSize(CARD_W, CARD_H)
    hit:SetFrameLevel(frame:GetFrameLevel() + 60)
    hit:SetScript("OnEnter", function() c.hover = true; c.hoverAt = GetTime() end)
    hit:SetScript("OnLeave", function() c.hover = false; if GameTooltip:IsOwned(hit) then GameTooltip:Hide() end end)
    hit:SetScript("OnClick", function()
        if state ~= "dealt" or waitingPick or not c.entry then return end
        waitingPick, waitingDisenchant = i, false
        GameTooltip:Hide()
        ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_PICK, tostring(i - 1))
    end)
    c.hit = hit

    -- Disenchant (owner, 2026-11-30): under a card the character could disenchant, its materials instead of the item.
    -- Shown by OnUpdate once the cards are dealt, on the cards the server marked.
    local de = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    de:SetSize(130, 24)
    de:SetText(ROLL_DISENCHANT or L["Disenchant"])
    de:SetPoint("TOP", hit, "BOTTOM", 0, -12)
    de:SetFrameLevel(frame:GetFrameLevel() + 65)
    de:SetScript("OnClick", function()
        if state ~= "dealt" or waitingPick or not c.entry then return end
        GameTooltip:Hide()
        if offer.cache then
            local name = select(2, GetItemInfo(offer.cards[i].item)) or c.link or ("item:" .. c.entry)
            ConfirmDestroy(T("Disenchant {item}? It is destroyed for its enchanting materials, and the other pieces of this cache are lost.",
                { item = name }), ROLL_DISENCHANT or L["Disenchant"], i)
            return
        end
        SendDestroy(i)
    end)
    de:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(ROLL_DISENCHANT or L["Disenchant"])
        GameTooltip:AddLine(L["You get its enchanting materials instead of the item. The other cards are lost."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    de:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    de:Hide()
    c.de = de
    return c
end

-- The piece worn on the slot the card's item goes in (the weakest of two rings, trinkets or one-handers)
local function WornFor(equipLoc)
    local best, bestLevel
    for _, slot in ipairs(SLOTS[equipLoc] or {}) do
        local link = GetInventoryItemLink("player", slot)
        local level = link and select(4, GetItemInfo(link)) or 0
        if not best or level < bestLevel then best, bestLevel = link or false, level end
    end
    return best or nil, bestLevel or 0
end

-- The client's name of the "Junk" subclass of Miscellaneous (localized): auction class 11, its first subclass
local junkName
local function JunkName()
    if junkName == nil then junkName = (GetAuctionItemSubClasses(11)) or false end
    return junkName
end

local function FillCard(c, card)
    local name, link, quality, itemLevel, itemType, _, subType, _, equipLoc = GetItemInfo(card.item)
    local Q = Quality(quality)
    c.entry, c.link = card.entry, link
    -- gear = a piece worn on a character slot; a bag (INVTYPE_BAG) or a tabard is equippable but has no item level to
    -- compare: it read "Bag - Bag - Item Level 80" with a "+80" upgrade pill (Dragon Hide Bag, 2026-11-30)
    local gear = equipLoc ~= nil and SLOTS[equipLoc] ~= nil
    local path = MAP_SCREEN[card.map]
    if not path then path = FallbackScreen(itemLevel) end
    for _, t in ipairs({ c.paint, c.backPaint }) do
        t:SetTexture(path)
        t:SetTexCoord(PAINT_COORDS[1], PAINT_COORDS[2], PAINT_COORDS[3], PAINT_COORDS[4])
    end
    for _, t in ipairs({ c.glow, c.mist, c.rim, c.edge, c.ring, c.backRim, c.backGlow }) do t:SetVertexColor(Q.rim[1], Q.rim[2], Q.rim[3]) end
    c.icon:SetTexture(GetItemIcon(card.entry) or "Interface\\Icons\\INV_Misc_QuestionMark")
    local title = name or ("item " .. card.entry)
    if (card.count or 1) > 1 then title = title .. " x" .. card.count end
    c.name:SetText(title)
    c.name:SetTextColor(Q.text[1], Q.text[2], Q.text[3])
    local slot = (gear and _G[equipLoc]) or ""
    local parts = {}
    if slot ~= "" then table.insert(parts, slot) end
    -- the armour or weapon type, where it says something (not on a ring, a neck, a trinket, a cloak or an off-hand)
    if gear and subType and subType ~= "" and not NO_SUBTYPE[equipLoc] then table.insert(parts, subType) end
    if gear then
        table.insert(parts, T("Item Level {ilvl}", { ilvl = itemLevel or 0 }))
    elseif subType and subType ~= "" and subType ~= JunkName() then
        -- a component, a tome: its kind, no item level. A legendary fragment or a Mark of Torment is "Miscellaneous -
        -- Junk" for the client: no line rather than "Junk" under a legendary piece
        table.insert(parts, subType)
    end
    c.sub:SetText(table.concat(parts, "  -  "))

    -- stats, and the gap with the worn piece
    local stats = (gear and link and GetItemStats(link)) or {}
    local worn, wornLevel = WornFor(equipLoc)
    local wornStats = (worn and GetItemStats(worn)) or {}
    -- Rows: a weapon's damage per second, the primary stats, then the others by size. Armour and sockets stay in the
    -- tooltip: on three pieces of one slot they barely differ, and they made the long lists.
    local rows = {}
    local function add(key, label, value, green, fmt)
        if not value or value == 0 then return end
        local gap
        if worn then
            local had = wornStats[key]
            if had then gap = value - had else gap = "new" end
        end
        -- the gap in whole numbers: "(+116.4)" did not fit the column and read cut off (owner, 2026-11-28)
        if type(gap) == "number" then gap = math.floor(gap + 0.5) end
        label = tostring(label):gsub(" Rating$", "")
        table.insert(rows, { v = fmt and string.format(fmt, value) or ("+" .. value), n = label, green = green, gap = gap, fmt = fmt })
    end
    -- "DPS", not the client's "Damage Per Second": too long for the column, it read as a cut-off blur (owner, 2026-11-28)
    add("ITEM_MOD_DAMAGE_PER_SECOND_SHORT", L["DPS"], stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT, false, "%.1f")
    for _, key in ipairs(PRIMARY) do add(key, _G[key] or key, stats[key], false) end
    local others = {}
    for key, value in pairs(stats) do
        if not IS_PRIMARY[key] and key ~= "RESISTANCE0_NAME" and key ~= "ITEM_MOD_DAMAGE_PER_SECOND_SHORT"
            and not key:find("^EMPTY_SOCKET_") and _G[key] then
            table.insert(others, { key, value })
        end
    end
    table.sort(others, function(a, b) return a[2] > b[2] end)
    for _, kv in ipairs(others) do add(kv[1], _G[kv[1]], kv[2], true) end

    -- As many rows as fit under the name (one line or two) and the type line, the last one saying what is left out
    local used = 166 + c.name:GetStringHeight() + 2 + 12 + 8
    local fit = math.max(3, math.min(MAX_LINES, math.floor((CARD_H - 20 - used) / ROW_H)))
    local shown = #rows
    if shown > fit then shown = fit - 1 end
    c.more:ClearAllPoints()
    if shown < #rows then
        c.more:SetPoint("TOP", c.sub, "BOTTOM", 0, -8 - shown * ROW_H - 1)
        c.more:SetText(T("+{count} more", { count = #rows - shown }))
        c.more:Show()
    else
        c.more:Hide()
    end
    for k, line in ipairs(c.lines) do
        local row = k <= shown and rows[k]
        if row then
            local r, g, b = 0.9, 0.86, 0.78
            if row.green then r, g, b = 0.12, 1, 0.12 end
            line.v:SetText(row.v); line.v:SetTextColor(r, g, b)
            line.n:SetText(row.n); line.n:SetTextColor(r, g, b)
            if row.gap == "new" then
                line.g:SetText(L["(new)"]); line.g:SetTextColor(0.12, 1, 0.12)
            elseif row.gap and row.gap ~= 0 then
                local n = math.abs(row.gap)
                line.g:SetText(row.gap > 0 and ("(+" .. n .. ")") or ("(-" .. n .. ")"))
                if row.gap > 0 then line.g:SetTextColor(0.12, 1, 0.12) else line.g:SetTextColor(1, 0.3, 0.3) end
            else
                line.g:SetText("")
            end
            line.v:Show(); line.n:Show(); line.g:Show()
        else
            line.v:Hide(); line.n:Hide(); line.g:Hide()
        end
    end
    -- the pill: item levels above (green arrow) or below (red) the worn piece; an empty slot counts as 0
    local gap = gear and ((itemLevel or 0) - (wornLevel or 0)) or 0
    if gap > 0 then
        c.pillArrow:Show()
        c.pillText:ClearAllPoints(); c.pillText:SetPoint("LEFT", c.pillArrow, "RIGHT", 2, 0)
        c.pillText:SetText("+" .. gap); c.pillText:SetTextColor(0.12, 1, 0.12)
        c.pill:SetWidth(c.pillText:GetStringWidth() + 24)
        c.pill:Show()
    elseif gap < 0 then
        c.pillArrow:Hide()
        c.pillText:ClearAllPoints(); c.pillText:SetPoint("LEFT", c.pill, "LEFT", 7, 0)
        c.pillText:SetText("-" .. -gap); c.pillText:SetTextColor(1, 0.3, 0.3)
        c.pill:SetWidth(c.pillText:GetStringWidth() + 14)
        c.pill:Show()
    else
        c.pill:Hide()
    end
end

-- ---------------------------------------------------------------- the window

-- Moves a card to (x, y) from the centre of the echo frame (anchor), on whole pixels, and only when it really moved: anchoring a
-- frame again each frame re-lays out all its text (the hover used to stutter on that)
local function Place(c, x, y)
    x, y = Snap(x), Snap(y)
    if c.x == x and c.y == y then return end
    c.x, c.y = x, y
    c.root:ClearAllPoints()
    c.root:SetPoint("CENTER", anchor, "CENTER", x, anchorY + y)
end

local function SetAlphaOnce(c, key, f, a)
    if c[key] == a then return end
    c[key] = a
    f:SetAlpha(a)
end

-- The deal: the back flies in small and narrows, the face widens, the text comes last. Once the face is whole none
-- of it is touched again.
local function Turn(c, p, backW, faceW)
    if c.turned then return end
    c.back:SetScale(0.6 + 0.4 * p)
    c.back:SetWidth(math.max(1, CARD_W * backW))
    if backW > 0 then c.back:Show() else c.back:Hide() end
    c.face:SetWidth(math.max(1, CARD_W * faceW))
    if faceW > 0 then c.face:Show() else c.face:Hide() end
    if backW <= 0 and faceW >= 1 then c.turned = true end
end

local function OnUpdate(self, elapsed)
    local now = GetTime()
    if state == "loading" then
        local ready = true
        for _, card in ipairs(offer.cards) do if not GetItemInfo(card.item) then ready = false end end
        if not ready and now - stateAt < INFO_WAIT then return end
        for i, c in ipairs(cards) do
            local card = offer.cards[i]
            if card then FillCard(c, card) end
        end
        -- no animations: the deal is dated far enough back that every card is already face up in this frame
        state, stateAt = "dealing", SkipAnimations() and (now - 10) or now
    end
    if state == "hidden" then return end

    local settled = true
    for i, c in ipairs(cards) do
        if offer.cards[i] then
            local target = (state == "dealt" and not waitingPick and c.hover) and 1 or 0
            if target > c.h and c.h == 0 then c.shineAt = now end
            if target > c.h then c.h = math.min(1, c.h + elapsed / HOVER_SEC) else c.h = math.max(0, c.h - elapsed / HOVER_SEC) end
        end
    end
    for i, c in ipairs(cards) do
        if offer.cards[i] then
            local slotX, slotY = c.slotX, c.slotY
            local t = now - stateAt - (i - 1) * DEAL_STAGGER
            if t < 0 then
                SetAlphaOnce(c, "alpha", c.root, 0); settled = false
            else
                local p = easeOut(clamp(t / DEAL_SEC))
                local f = t - DEAL_SEC
                local backW = (f < 0) and 1 or (1 - clamp(f / FLIP_HALF))
                local faceW = (f < FLIP_HALF) and 0 or clamp((f - FLIP_HALF) / FLIP_HALF)
                local textA = clamp((f - 2 * FLIP_HALF) / TEXT_SEC)
                if textA < 1 then settled = false end
                local others = 0
                for j, o in ipairs(cards) do if j ~= i and offer.cards[j] then others = math.max(others, smooth(o.h)) end end
                local h = smooth(c.h)
                local x, y = slotX, slotY - DEAL_DROP * (1 - p) + LIFT_Y * h
                local alpha = clamp(t / (DEAL_SEC * 0.4)) * (1 - (1 - DIM_ALPHA) * others * (1 - h))
                local glowA = GLOW_REST + (GLOW_HOT - GLOW_REST) * h
                if state == "picked" then
                    local pt = now - stateAt
                    if i == pickedIndex and not pickedDisenchant then
                        local r = easeOut(clamp(pt / PICK_SEC))
                        y = slotY + LIFT_Y + PICK_RISE * r; glowA = GLOW_HOT; alpha = 1; h = 1
                        local fl = easeIn(clamp((pt - PICK_SEC) / FLY_SEC))
                        x = x + (flyX - x) * fl; y = y + (flyY - y) * fl
                        alpha = 1 - clamp((fl - 0.5) / 0.5)
                    else
                        local b = clamp(pt / BURN_SEC)
                        y = slotY - BURN_DROP * easeIn(b); alpha = 1 - b
                    end
                end
                Place(c, x, y)
                SetAlphaOnce(c, "alpha", c.root, alpha)
                Turn(c, p, backW, faceW)
                SetAlphaOnce(c, "textA", c.content, textA)
                c.glow:SetAlpha(faceW * glowA)
                local breath = BREATH.lo + (BREATH.hi - BREATH.lo) * (0.5 + 0.5 * math.sin(now * 2.62 + i * 1.7))
                c.edge:SetAlpha(breath + (1 - breath) * h)
                c.mist:SetAlpha(0.45 + 0.1 * math.sin(now * 1.7 + i) + 0.3 * h)
                local st = c.shineAt and (now - c.shineAt) / SHINE_SEC or 2
                if st >= 0 and st <= 1 and faceW >= 1 then
                    local o = -1 + 2 * st
                    c.shine:SetTexCoord(0 - o, 1 - o, 0, 1)
                    c.shine:Show()
                elseif c.shine:IsShown() then
                    c.shine:Hide()
                end
                if c.hover and state == "dealt" and not waitingPick and c.hoverAt and now - c.hoverAt > TIP_DELAY and not GameTooltip:IsOwned(c.hit) then
                    GameTooltip:SetOwner(c.hit, (slotX < 0) and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
                    GameTooltip:SetHyperlink(c.link or ("item:" .. c.entry))
                    GameTooltip:Show()
                end
            end
        end
    end
    if state == "dealing" and settled then state = "dealt" end
    -- the Disenchant buttons: only while a card can be clicked
    for i, c in ipairs(cards) do
        local card = offer.cards[i]
        local show = state == "dealt" and not waitingPick and card and card.de
        if show and not c.de:IsShown() then c.de:Show() elseif not show and c.de:IsShown() then c.de:Hide() end
    end
    -- the Pass button: same rule
    local passShow = state == "dealt" and not waitingPick
    if passShow and not frame.pass:IsShown() then frame.pass:Show() elseif not passShow and frame.pass:IsShown() then frame.pass:Hide() end
    if state == "picked" and now - stateAt > PICK_SEC + FLY_SEC + 0.3 then
        state = "hidden"
        frame:Hide()
        -- the next waiting choice, if any (the server answers nothing when none is left)
        ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_OFFER, "")
    end
end

-- The bag on the player frame (owner, 2026-11-29: first on the minimap's edge, then "on le voit pas bien, met une
-- rotation de texture lumineuse et met sur le playerFrame"): shown while a choice closed with the cross waits, a click
-- brings the cards back (/cache). The Echo Journal's round icon (disc, round icon, quality ring) over a slowly turning
-- gold glow.
-- Parented to UIParent and only anchored to the player frame: DragonUI's minimap collector swallowed it on the minimap,
-- and ElvUI's player frame (ElvUF_Player) stands in for the stock one when it is on.
-- Closed with the cross, the cards stay closed (owner, 2026-11-29: "si tu as press hide, tu dois les re ouvrir
-- manuellement"): a new boss's loot only fills the bag, and so does the choice waiting at login; the bag, /cache or a
-- pick opens them again. Players found three cards dealt after every dungeon boss too slow.
local BAG_ICON = "Interface\\Icons\\INV_Misc_Bag_10"
local BAG_GLOW = "Interface\\Cooldown\\starburst"  -- turning, ADD, gold: DragonUI's new-item glow (bags_newitems.lua)
local BAG_GLOW_SEC = 8                              -- one turn of the glow
local BAG_SIZE = 32                                 -- the button; disc, icon and ring are sized from it
local BAG_QUALITY = 3                               -- the Echo Journal's epic (purple) disc and ring
local EBH_ASSETS = "Interface\\AddOns\\ProjectEbonhold\\assets\\"
local QUIET_LOGIN_SEC = 10   -- the answer to the login ask goes to the bag
local bag
local dismissed, quietUntil = false, nil
local yieldingToEcho = false   -- the cards are hidden for an echo choice, not closed by the player

-- The loot mode (owner, 2026-11-29: players farming dungeons did not want to choose thousands of items a day): what a
-- boss's hand does for this character, kept by the server (LootCards::Mode). Changed from the player frame's right-click
-- menu (owner: "met le dans le PlayerFrame"), the bag (right-click) or /lootmode. A gear cache is always a choice.
-- 0 = Always choose, the default, on top (owner: "par defaut c'est always choose tout en haut"); no Sell mode (owner:
-- "retire la derniere option"). 3 = Auto Disenchant (owner, 2026-12-01, a player's request: dungeons and raids).
local lootMode = 0
local MODE_COUNT = 4
local MODE_NAMES = {
    [0] = L["Always choose"],
    [1] = L["Choose in raids, automatic in dungeons"],
    [2] = L["Automatic: the best piece goes to my bags"],
    -- boss loot only: trash and the open world are the Scavenger's Eye's Disenchant column (players, 2026-12-08)
    [3] = L["Automatic, and disenchant what is no upgrade (boss loot only, needs Enchanting)"],
}
local modeMenu

-- The loot specialization (owner, 2026-12-08, like retail's): the specialization the gear caches roll for, kept by the
-- server (PlayerLootCards::lootSpec, "S<n>" on REQUEST_LOOT_CARDS_MODE, answered "SPEC|<n>"). 0 = automatic, the talent
-- tree with the most points (the default); 1..3 = a talent tree. The trees' names are the client's own.
local lootSpec = 0
local SPEC_COUNT = 3

-- the tree the server reads in automatic: the most points in the active talent group, the first one on a tie
local function AutoSpecName()
    local group = GetActiveTalentGroup and GetActiveTalentGroup() or 1
    local best, bestPoints = nil, 0
    for i = 1, SPEC_COUNT do
        local name, _, points = GetTalentTabInfo(i, false, false, group)
        if name and (points or 0) > bestPoints then best, bestPoints = name, points end
    end
    return best
end

local function SpecName(i)
    if i == 0 then
        local auto = AutoSpecName()
        return auto and T("Automatic ({spec})", { spec = auto }) or L["Automatic (from your talents)"]
    end
    return (GetTalentTabInfo(i)) or tostring(i)
end

local function SetLootSpec(i)
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_MODE, "S" .. i)
end

local function ShowModeMenu(anchor)
    if not modeMenu then
        modeMenu = CreateFrame("Frame", "EbonholdLootCardsModeMenu", UIParent, "UIDropDownMenuTemplate")
    end
    local list = { { text = L["Card Loot Setting"], isTitle = true, notCheckable = true } }
    for i = 0, MODE_COUNT - 1 do
        table.insert(list, {
            text = MODE_NAMES[i],
            checked = lootMode == i,
            func = function() ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_MODE, tostring(i)) end,
        })
    end
    table.insert(list, { text = L["Loot Specialization"], isTitle = true, notCheckable = true })
    for i = 0, SPEC_COUNT do
        table.insert(list, {
            text = SpecName(i),
            checked = lootSpec == i,
            tooltipTitle = L["Loot Specialization"],
            tooltipText = L["The specialization your gear caches (Hero's Call Board, Dungeon Finder) roll their pieces for."],
            tooltipOnButton = true,
            func = function() SetLootSpec(i) end,
        })
    end
    EasyMenu(list, modeMenu, anchor or "cursor", 0, 0, "MENU")
end

-- The player portrait's right-click menu ("SELF" unit popup, as modules/options/xp_bonus.lua does): "Card Loot Setting"
-- above Cancel, with an arrow to the modes (owner: "Card Loot Mode ->", named "Card Loot Setting"), a nested menu like the stock Loot Method.
-- Only an add-on message is sent, nothing protected.
local MODE_BUTTON = "EBONHOLD_LOOT_MODE"
local SPEC_BUTTON = "EBONHOLD_LOOT_SPEC"
if type(UnitPopupButtons) == "table" and type(UnitPopupMenus) == "table" and UnitPopupMenus["SELF"] then
    UnitPopupButtons[MODE_BUTTON] = { text = L["Card Loot Setting"], dist = 0, nested = 1 }
    local sub = {}
    for i = 0, MODE_COUNT - 1 do
        UnitPopupButtons[MODE_BUTTON .. "_" .. i] = { text = MODE_NAMES[i], dist = 0 }
        sub[#sub + 1] = MODE_BUTTON .. "_" .. i
    end
    UnitPopupMenus[MODE_BUTTON] = sub
    local menu = UnitPopupMenus["SELF"]
    local at = #menu + 1
    for i, value in ipairs(menu) do
        if value == "CANCEL" then
            at = i
            break
        end
    end
    table.insert(menu, at, MODE_BUTTON)

    -- "Loot Specialization" right under it, the same way (owner, 2026-12-08). The entries' texts are the talent trees'
    -- names and the automatic tree of the moment: refreshed at login and on every talent change, before a menu opens.
    UnitPopupButtons[SPEC_BUTTON] = { text = L["Loot Specialization"], dist = 0, nested = 1 }
    local specSub = {}
    for i = 0, SPEC_COUNT do
        UnitPopupButtons[SPEC_BUTTON .. "_" .. i] = { text = SpecName(i), dist = 0 }
        specSub[#specSub + 1] = SPEC_BUTTON .. "_" .. i
    end
    UnitPopupMenus[SPEC_BUTTON] = specSub
    table.insert(menu, at + 1, SPEC_BUTTON)
    local specTexts = CreateFrame("Frame")
    specTexts:RegisterEvent("PLAYER_ENTERING_WORLD")
    specTexts:RegisterEvent("PLAYER_TALENT_UPDATE")
    specTexts:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    specTexts:SetScript("OnEvent", function()
        for i = 0, SPEC_COUNT do UnitPopupButtons[SPEC_BUTTON .. "_" .. i].text = SpecName(i) end
    end)

    hooksecurefunc("UnitPopup_OnClick", function(self)
        if type(self.value) ~= "string" then return end
        local mode = tonumber(self.value:match("^" .. MODE_BUTTON .. "_(%d)$"))
        if mode then ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_MODE, tostring(mode)) end
        local spec = tonumber(self.value:match("^" .. SPEC_BUTTON .. "_(%d)$"))
        if spec then SetLootSpec(spec) end
    end)
    -- the stock menu checks only its own entries: the mode and the loot specialization in use get their check here
    hooksecurefunc("UnitPopup_ShowMenu", function()
        if UIDROPDOWNMENU_MENU_LEVEL ~= 2 then return end
        local parent, current
        if UIDROPDOWNMENU_MENU_VALUE == MODE_BUTTON then
            parent, current = MODE_BUTTON, lootMode
        elseif UIDROPDOWNMENU_MENU_VALUE == SPEC_BUTTON then
            parent, current = SPEC_BUTTON, lootSpec
        else
            return
        end
        for i = 1, UIDROPDOWNMENU_MAXBUTTONS do
            local button = _G["DropDownList2Button" .. i]
            local check = _G["DropDownList2Button" .. i .. "Check"]
            if button and check and button:IsShown() and type(button.value) == "string" and button.value:find("^" .. parent .. "_") then
                if button.value == parent .. "_" .. current then check:Show() else check:Hide() end
            end
        end
    end)
end

local function ShowBag(count)
    if not bag then
        bag = CreateFrame("Button", "EbonholdLootCardsBag", UIParent)
        bag:SetSize(BAG_SIZE, BAG_SIZE)
        bag:SetFrameStrata("MEDIUM")
        bag:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
        -- the turning glow behind the button, larger than it, so the eye finds it
        local glow = bag:CreateTexture(nil, "BACKGROUND", nil, -1)
        glow:SetSize(BAG_SIZE * 2, BAG_SIZE * 2)
        glow:SetPoint("CENTER")
        glow:SetTexture(BAG_GLOW)
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(1, 0.82, 0.3, 0.9)
        local spin = glow:CreateAnimationGroup()
        local turn = spin:CreateAnimation("Rotation")
        turn:SetDegrees(-360)
        turn:SetDuration(BAG_GLOW_SEC)
        turn:SetOrigin("CENTER", 0, 0)
        turn:SetSmoothing("NONE")
        spin:SetLooping("REPEAT")
        bag.spin = spin
        -- the Echo Journal's round icon (echo_journal.lua CreateGridButton): quality disc, portrait-cropped icon,
        -- rounded quality ring, at the same proportions (owner: "un border le meme que celui de l'echo journal")
        local disc = bag:CreateTexture(nil, "BORDER")
        disc:SetSize(BAG_SIZE * 1.2, BAG_SIZE * 1.2)
        disc:SetPoint("CENTER")
        disc:SetTexture(EBH_ASSETS .. "perk_quality_" .. BAG_QUALITY)
        local icon = bag:CreateTexture(nil, "ARTWORK")
        icon:SetSize(BAG_SIZE * 0.8, BAG_SIZE * 0.8)
        icon:SetPoint("CENTER")
        SetPortraitToTexture(icon, BAG_ICON)
        local ring = bag:CreateTexture(nil, "OVERLAY", nil, 2)
        ring:SetSize(110 * BAG_SIZE / 32, 110 * BAG_SIZE / 32)
        ring:SetPoint("CENTER", bag, "CENTER", 0, 2)
        ring:SetTexture(EBH_ASSETS .. "perk_border_quality_" .. BAG_QUALITY)
        bag.count = bag:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        bag.count:SetPoint("BOTTOMRIGHT", bag, "BOTTOMRIGHT", 2, -2)
        bag:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        bag:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                GameTooltip:Hide()
                return ShowModeMenu(self)
            end
            PlaySound("igMainMenuOpen")
            self:Hide()
            GameTooltip:Hide()
            dismissed, quietUntil = false, nil
            ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_OFFER, "")
        end)
        bag:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(L["Loot cards"])
            GameTooltip:AddLine(L["Click to see your waiting choices."], 1, 1, 1)
            GameTooltip:AddLine(L["Right-click: Card Loot Setting."], 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end)
        bag:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    end
    if count then bag.count:SetText(count > 1 and count or "") end
    -- on the portrait's lower right edge (ElvUI's player frame: just right of it)
    local elv = _G["ElvUF_Player"]
    bag:ClearAllPoints()
    if elv and elv:IsShown() then
        bag:SetFrameLevel(elv:GetFrameLevel() + 10)
        bag:SetPoint("CENTER", elv, "RIGHT", 18, 0)
    else
        local anchor = (PlayerPortrait and PlayerPortrait:IsShown()) and PlayerPortrait or PlayerFrame
        bag:SetFrameLevel(PlayerFrame:GetFrameLevel() + 10)
        bag:SetPoint("CENTER", anchor, "BOTTOMRIGHT", -4, 6)
    end
    bag:Show()
    bag.spin:Play()
end

local function HideBag()
    if bag then
        bag.spin:Stop()
        bag:Hide()
    end
end

local function CreateOnce()
    if frame then return end
    frame = CreateFrame("Frame", FRAME_NAME, UIParent)
    frame:SetAllPoints(UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:Hide()
    local sub = Font(frame, "Fonts\\FRIZQT__.TTF", 15)   -- placed over the row in ShowOffer
    sub:SetTextColor(0.95, 0.9, 0.8)
    frame.sub = sub
    sub:SetText(L["Choose one. The others are lost."])
    local more = Font(frame, "Fonts\\FRIZQT__.TTF", 12)
    more:SetPoint("TOP", sub, "BOTTOM", 0, -4)
    more:SetTextColor(0.72, 0.66, 0.55)
    frame.more = more
    -- Close ("later"): the retail red close button of DragonUI's sheet, above the top-right corner of the last card
    -- (owner, 2026-11-28: "en haut a droite avec une croix stylisee"). Placed in ShowOffer, the card count moves it.
    local close = CreateFrame("Button", nil, frame)
    close:SetSize(CLOSE_W, CLOSE_H)
    close:SetFrameLevel(frame:GetFrameLevel() + 70)
    for _, part in ipairs({ { "SetNormalTexture", CLOSE_COORDS.normal }, { "SetPushedTexture", CLOSE_COORDS.pushed },
                            { "SetHighlightTexture", CLOSE_COORDS.highlight } }) do
        close[part[1]](close, CLOSE_TEX)
        local t = (part[1] == "SetNormalTexture" and close:GetNormalTexture()) or (part[1] == "SetPushedTexture" and close:GetPushedTexture())
            or close:GetHighlightTexture()
        t:SetTexCoord(part[2][1], part[2][2], part[2][3], part[2][4])
    end
    close:GetHighlightTexture():SetBlendMode("ADD")
    close:SetScript("OnClick", function() PlaySound("igMainMenuClose"); frame:Hide() end)
    close:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Later"])
        GameTooltip:Show()
    end)
    close:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    frame.close = close
    -- Pass (owner, 2026-11-30: "add a way to skip a loot"): none of the cards, for a hand nobody needs or full bags.
    -- Sends "skip"; the server drops the choice (a cache's bonus stays) and answers "SKIP|<waiting>".
    local pass = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    pass:SetSize(130, 24)
    pass:SetText(PASS or L["Pass"])
    pass:SetFrameLevel(frame:GetFrameLevel() + 65)   -- placed under the middle card in ShowOffer
    pass:SetScript("OnClick", function()
        if state ~= "dealt" or waitingPick then return end
        GameTooltip:Hide()
        if offer.cache then
            ConfirmDestroy(L["Pass on this cache? None of its pieces will be yours, and this cannot be undone."], PASS or L["Pass"], "skip")
            return
        end
        SendDestroy("skip")
    end)
    pass:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(PASS or L["Pass"])
        GameTooltip:AddLine(L["Take none of these cards. They are lost."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    pass:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    pass:Hide()   -- shown by OnUpdate once the cards are dealt
    frame.pass = pass
    -- "Skip Card Animations", the twin of the echo cards' box (same setting): right of Pass, its child, shown with it
    local skip = CreateFrame("CheckButton", "EbonholdLootCardsSkipAnimCheck", pass, "ChatConfigCheckButtonTemplate")
    skip:SetPoint("LEFT", pass, "RIGHT", 14, 0)
    _G[skip:GetName() .. "Text"]:SetText(L["Skip Card Animations"])
    skip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Skip Card Animations"])
        GameTooltip:AddLine(L["Echo and loot cards appear at once, and a pick takes them away at once."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    skip:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    skip:SetChecked(SkipAnimations() and true or false)
    skip:SetScript("OnShow", function(self) self:SetChecked(SkipAnimations() and true or false) end)
    skip:SetScript("OnClick", function(self)
        if ProjectEbonholdOptionsService then
            ProjectEbonholdOptionsService:SetSetting("skipCardAnimations", self:GetChecked() and true or false)
        end
    end)
    for i = 1, 3 do cards[i] = BuildCard(i) end
    frame:SetScript("OnUpdate", OnUpdate)
    frame:SetScript("OnHide", function()
        GameTooltip:Hide()
        StaticPopup_Hide(CONFIRM)
        if yieldingToEcho then
            state = "hidden"   -- an echo choice took the screen: not closed by the player, it comes back after
        elseif state ~= "hidden" and state ~= "picked" then
            state = "hidden"
            DEFAULT_CHAT_FRAME:AddMessage(L["Your loot cards are waiting: click the bag at the top of your player frame, or type /cache."])
            dismissed = true
            ShowBag(offer and (offer.waiting + 1))
        end
    end)
    tinsert(UISpecialFrames, FRAME_NAME)
end

local pendingBody   -- a choice held back (a fight, an echo choice): shown when that ends
local shownBody     -- the choice on screen, kept to bring it back after an echo choice

-- Echo choices always come first (owner, 2026-11-29: "les choix de perk passent toujours devant les choix de loot"): the
-- loot cards wait while an echo choice is open (Perks.currentChoice, perks_service.lua), and step aside when one comes.
-- Only while its cards are ON SCREEN (or a pick is in flight): an echo choice folded behind "Select an Echo" / "Show"
-- (Auto Show Echoes off, or the player's Hide) waits as long as the player likes, and held every loot card with it, no
-- bag, no message, relog included (bug 4765). perks.lua calls YieldToEcho / EchoDone when its cards open or fold.
local function EchoChoiceOpen()
    local perks = ProjectEbonhold.Perks
    if not perks then return false end
    if perks.pendingSelectSpellId ~= nil then return true end
    if perks.currentChoice == nil then return false end
    local echo = _G["ProjectEbonholdPerkFrame"]
    return echo ~= nil and echo:IsShown() and not echo.perksHidden
end

local function ShowOffer(body)
    local list, bonus, waiting = body:match("^OFFER|([^|]*)|(%d)|?(%d*)")
    if not list then return end
    -- never in combat: the cards would cover the fight; they come once it ends
    if InCombatLockdown() or UnitAffectingCombat("player") then
        pendingBody = body
        return
    end
    -- never over an echo choice: the cards come once it is made
    if EchoChoiceOpen() then
        pendingBody = body
        return
    end
    pendingBody = nil
    shownBody = body
    CreateOnce()
    StaticPopup_Hide(CONFIRM)   -- a question about the choice before is no longer the right one
    -- the field after <de>: 1 = a gear cache, Pass and Disenchant ask first (an older server sends none)
    offer = { cards = {}, bonus = bonus == "1", waiting = tonumber(waiting) or 0,
              cache = body:match("^OFFER|[^|]*|%d|%d*|[01]*|([01])") == "1" }
    -- one 0/1 per card (an older server sends none: no Disenchant button)
    local disenchant = body:match("^OFFER|[^|]*|%d|%d*|([01]*)") or ""
    for part in list:gmatch("[^;]+") do
        local entry, map, mapName, count, affix = part:match("^(%d+)~(%d+)~([^~]*)~?(%d*)~?(%-?%d*)$")
        if entry and #offer.cards < 3 then
            affix = tonumber(affix) or 0
            -- the item string carries the affix (the loot window's random property): stats and tooltip show it
            local item = affix ~= 0 and ("item:" .. entry .. ":0:0:0:0:0:" .. affix) or ("item:" .. entry)
            local n = #offer.cards + 1
            table.insert(offer.cards, { entry = tonumber(entry), item = item, map = tonumber(map), mapName = mapName,
                count = tonumber(count) or 1, de = disenchant:sub(n, n) == "1" })
            if not GetItemInfo(item) then   -- ask the server for the item now, so it is cached when dealt
                GameTooltip:SetOwner(UIParent, "ANCHOR_NONE"); GameTooltip:SetHyperlink(item); GameTooltip:Hide()
            end
        end
    end
    if #offer.cards == 0 then return end
    if offer.waiting > 0 then
        frame.more:SetText(T("{count} more choice(s) waiting", { count = offer.waiting }))
        frame.more:Show()
    else
        frame.more:Hide()
    end
    -- the echo cards' size on the whole screen, the row on the Loot Choice anchor (the echo cards' spot until Edit Mode
    -- moves it): its centre is the row's, ROW_Y above the point the slots are counted from
    -- Never off the screen (bugs 4806, 4819: a hand dealt half outside, its first card out of reach, from a moved echo
    -- frame or a Loot Choice spot saved for another window size): a spot that does not hold the whole hand gives way to
    -- the echo cards' default one, for this hand; Edit Mode can place it again.
    local s = FitScale()
    frame:SetScale(s)
    local a = LootAnchor(s)
    if not RowOnScreen(a, s) then
        if a.ebhEditModePlaced and a:GetNumPoints() > 0 then a.ebhSetAsidePoint = { a:GetPoint(1) } end
        a:ClearAllPoints()
        a:SetPoint("CENTER", UIParent, "CENTER", 0, (ECHO_FRAME_Y + ROW_Y) * s)
    end
    if a:GetCenter() then anchor, anchorY = a, -ROW_Y else anchor, anchorY = UIParent, ECHO_FRAME_Y end
    MeasurePixel()
    -- a picked card flies to the bottom-right corner of the screen, 80 from each edge (in this frame's units, from the anchor)
    do
        local s, as = frame:GetEffectiveScale(), anchor:GetEffectiveScale()
        local ax, ay = anchor:GetCenter()
        flyX = UIParent:GetWidth() * UIParent:GetEffectiveScale() / s - 80 - ax * as / s
        flyY = 80 - ay * as / s - anchorY
    end
    local n = #offer.cards
    local function SlotY(i) return ROW_Y - math.abs((i - 1) - (n - 1) / 2) * ARC end
    frame.sub:ClearAllPoints()
    frame.sub:SetPoint("CENTER", anchor, "CENTER", 0, anchorY + ROW_Y + 215)
    frame.pass:ClearAllPoints()
    frame.pass:SetPoint("CENTER", anchor, "CENTER", 0, anchorY + ROW_Y - CARD_H / 2 - 62)
    -- the close cross sits on the top-right corner of the last card, overhanging it a little
    frame.close:ClearAllPoints()
    frame.close:SetPoint("CENTER", anchor, "CENTER", Snap((n - (n + 1) / 2) * PITCH + CARD_W / 2 - 4), anchorY + Snap(SlotY(n) + CARD_H / 2 - 4))
    for i, c in ipairs(cards) do
        c.h, c.hover, c.shineAt, c.entry = 0, false, nil, nil
        c.x, c.y, c.alpha, c.textA, c.turned = nil, nil, 0, nil, false
        c.root:SetAlpha(0)                              -- nothing shows while the items load
        -- the hit area is placed once, where the card rests: moved each frame, it made the mouse leave and enter again
        c.slotX, c.slotY = Snap((i - (n + 1) / 2) * PITCH), Snap(SlotY(i))
        c.hit:ClearAllPoints()
        c.hit:SetPoint("CENTER", anchor, "CENTER", c.slotX, anchorY + c.slotY)
        if offer.cards[i] then c.root:Show(); c.hit:Show() else c.root:Hide(); c.hit:Hide() end
        c.de:Hide()
    end
    waitingPick, pickedIndex = nil, nil
    waitingDisenchant, pickedDisenchant = false, false
    state, stateAt = "loading", GetTime()
    HideBag()
    frame:Show()
end

ProjectEbonhold.onEventReceived(ProjectEbonhold.SS.SEND_LOOT_CARDS_OFFER, function(body)
    body = body or ""
    local kind = body:match("^(%u+)|")
    if kind == "OFFER" then
        -- a new choice while one is being taken waits for that pick (the next one is asked for after it)
        if frame and frame:IsShown() and (state == "picked" or waitingPick) then return end
        -- closed with the cross, or the login's waiting choice: the bag only, the player opens them
        if not (frame and frame:IsShown()) and (dismissed or (quietUntil and GetTime() < quietUntil)) then
            dismissed = true
            ShowBag((tonumber(body:match("^OFFER|[^|]*|%d|(%d+)")) or 0) + 1)
            return
        end
        ShowOffer(body)
    elseif kind == "MODE" then
        local mode = tonumber(body:match("^MODE|(%d+)"))
        if mode and MODE_NAMES[mode] then lootMode = mode end
    elseif kind == "SPEC" then
        local spec = tonumber(body:match("^SPEC|(%d+)"))
        if spec and spec <= SPEC_COUNT then lootSpec = spec end
    elseif kind == "TAKEN" then
        -- Auto mode put a boss's pieces in the bags: the Toolbelt's automatic sale (if owned and on) gets them
        local toolbelt = ProjectEbonhold.ToolbeltService
        if toolbelt and toolbelt.AutoSellSoon then toolbelt.AutoSellSoon() end
    elseif kind == "OPENED" then
        -- the player opened a Hero's Call cache: he asked for its cards, so they come on screen even after the cross or
        -- in the quiet seconds after login (bug 4787: the cache was gone and only the bag lit up)
        if not (frame and frame:IsShown()) then
            HideBag()
            dismissed, quietUntil = false, nil
            ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_OFFER, "")
        end
    elseif kind == "WAITING" then
        -- Auto mode, a hand the bags could not take: it waits in the bag
        if not (frame and frame:IsShown()) then ShowBag(tonumber(body:match("^WAITING|(%d+)")) or 1) end
    elseif kind == "SKIP" then
        -- passed on the whole choice: the cards go, and the next waiting choice (if any) comes at once
        waitingPick, waitingDisenchant = nil, false
        if frame and frame:IsShown() then
            state = "hidden"   -- not the cross: no "your cards are waiting" bag for a choice that is gone
            frame:Hide()
        end
        if (tonumber(body:match("^SKIP|(%d+)")) or 0) > 0 then
            ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_OFFER, "")
        else
            HideBag()
        end
    elseif kind == "OK" then
        if frame and frame:IsShown() and waitingPick then
            PlaySound("igQuestListComplete")
            if SkipAnimations() then
                -- no rise, no flight: the cards go now and the next waiting choice is asked at once
                waitingPick, waitingDisenchant = nil, false
                state = "hidden"   -- not the cross: no "your cards are waiting" bag
                frame:Hide()
                ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_OFFER, "")
            else
                pickedIndex, waitingPick = waitingPick, nil
                pickedDisenchant, waitingDisenchant = waitingDisenchant, false
                state, stateAt = "picked", GetTime()
            end
        end
        -- a card taken out of combat: no combat end follows to run the Toolbelt's automatic sale, so it runs now
        local toolbelt = ProjectEbonhold.ToolbeltService
        if toolbelt and toolbelt.AutoSellSoon then toolbelt.AutoSellSoon() end
    elseif kind == "FAIL" then
        waitingPick, waitingDisenchant = nil, false
        -- no room in the bags: the server said so ("Inventory is full."), the cards stay for another click
        if body:match("^FAIL|bags") then return end
        -- not enough Enchanting any more (a skill unlearned since the cards came): the cards stay, to take one
        if body:match("^FAIL|disenchant") then
            UIErrorsFrame:AddMessage(SPELL_FAILED_CANT_BE_DISENCHANTED or L["This item cannot be disenchanted."], 1, 0.3, 0.3, 1)
            return
        end
        UIErrorsFrame:AddMessage(L["This choice is no longer open."], 1, 0.3, 0.3, 1)
        if frame then frame:Hide() end
    end
end)

-- the first waiting choice comes back after a login or a /reload, and on demand; one held back by a fight, at its end
local asker = CreateFrame("Frame")
asker:RegisterEvent("PLAYER_ENTERING_WORLD")
asker:RegisterEvent("PLAYER_REGEN_ENABLED")
asker:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if pendingBody then ShowOffer(pendingBody) end
        return
    end
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    local wait = 3
    self:SetScript("OnUpdate", function(s, elapsed)
        wait = wait - elapsed
        if wait > 0 then return end
        s:SetScript("OnUpdate", nil)
        quietUntil = GetTime() + QUIET_LOGIN_SEC
        ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_MODE, "")
        ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_OFFER, "")
    end)
end)

SLASH_EBONHOLDCACHECARDS1 = "/cache"
SlashCmdList.EBONHOLDCACHECARDS = function()
    HideBag()
    dismissed, quietUntil = false, nil
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_OFFER, "")
end

SLASH_EBONHOLDLOOTMODE1 = "/lootmode"
SlashCmdList.EBONHOLDLOOTMODE = function() ShowModeMenu("cursor") end

-- Echo choices first (perks_service.lua calls these): an echo choice that comes in puts the cards on screen aside, kept
-- (a pick under way finishes first); once no echo choice is left, the cards held back come.
ProjectEbonhold.LootCards = ProjectEbonhold.LootCards or {}

-- edit_mode.lua's "Loot Choice" box (refreshed to the echo scale and spot each time Edit Mode asks)
ProjectEbonhold.LootCards.Anchor = LootAnchor

function ProjectEbonhold.LootCards.YieldToEcho()
    if not (frame and frame:IsShown()) or state == "picked" or waitingPick then return end
    if not EchoChoiceOpen() then return end   -- a choice that comes folded leaves the cards; its reveal calls this again
    yieldingToEcho = true
    frame:Hide()
    yieldingToEcho = false
    pendingBody = shownBody
end

function ProjectEbonhold.LootCards.EchoDone()
    if pendingBody and not EchoChoiceOpen() and not (InCombatLockdown() or UnitAffectingCombat("player")) then
        ShowOffer(pendingBody)
    end
end
