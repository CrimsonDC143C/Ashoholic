local L, T = ProjectEbonhold.L, ProjectEbonhold.T
local addonName, addon = ...

------------------------------------------------------------
-- Unknown-affix loot alert + bag marks
--
-- An alert pops when an item the player just looted / created carries a V2 affix
-- (random property 10000+) the player does not know: no rank of that family at or above
-- the looted one, like ExtractionMgr::CanLearnAffix. A known affix pops nothing (player
-- request, 2026-11-28); /affixtoast <link> still shows any of them, to check the look.
-- The affix list (family, rank, learned) comes from ExtractionService
-- (SEND_LEARNED_AFFIXES), the affix carried by the item from the 8th field of its link,
-- like the anvil UI does.
--
-- Redesign 2026-11-28 (owner's pick, "Affix toast redesign" canvas): three lines - what
-- happened (UNKNOWN AFFIX / BETTER RANK), which affix (icon, name, value), what to do
-- (extract at the Enchanted Anvil). It drops in, one light burst / flash / streak, holds
-- HOLD_TIME while a bar empties (paused under the mouse), then fades. Edit Mode moves,
-- scales or hides it ("Affix Toasts" = EbonholdAffixToastAnchor). Frames in affix_toast.xml.
--
-- And, as Diablo 4 does with aspects, the item itself stays marked until the affix is
-- learned: an anvil badge + orange glow on its bag / bank slot (Blizzard bags, DragonUI
-- Bagster, ElvUI), and two orange lines at the end of its tooltip.
--
-- Looting an affix does NOT learn it: only extracting the item at the Enchanted Anvil
-- does (ExtractionMgr::LearnAffix; the item is destroyed). The first alert runs a
-- one-time tour that says so.
------------------------------------------------------------

AffixToast = AffixToast or {}

local ASSETS      = "Interface\\AddOns\\ProjectEbonhold\\assets\\loottoast\\"
local SOUND_NEW   = ASSETS .. "ui_legendary_item_toast.ogg"
local SOUND_KNOWN = ASSETS .. "ui_epicloot_toast_01.ogg"
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local MARK_ICON   = "Interface\\Icons\\Trade_BlackSmithing"   -- the anvil: same icon on the alert's tooltip and the bag mark
local MARK_GLOW   = "Interface\\Buttons\\UI-ActionButton-Border"

local NUM_TOASTS    = 4      -- alerts shown at once (buttons declared in the xml)
local SHOW_INTERVAL = 0.3    -- seconds between two alerts leaving the queue
local TOAST_SPACING = 4      -- vertical gap between stacked alerts
local HOLD_TIME     = 6      -- seconds an alert stays before it fades (not counting hover)
local FADE_TIME     = 0.8    -- seconds of the fade that follows (by hand in OnUpdate, see there)
local TIMER_WIDTH   = 186    -- full width of the time bar (affix_toast.xml)
local PLAY_SOUND    = true

local ORANGE = { 1, 0.5, 0.25 }   -- never learned
local BLUE   = { 0.4, 0.8, 1 }    -- a higher rank than the one known
local GREY   = { 0.62, 0.62, 0.62 }
local ROMAN = { "I", "II", "III", "IV", "V" }

------------------------------------------------------------
-- Chat message parsing
------------------------------------------------------------

-- Only the messages about the player's own loot. Each global is "<prefix>%s..." ; we keep the
-- localized prefix and match on it, so no pattern building on translated text is needed.
local SELF_LOOT_GLOBALS = {
    "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE",
    "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE",
    "LOOT_ITEM_CREATED_SELF", "LOOT_ITEM_CREATED_SELF_MULTIPLE",
}
local selfLootPrefixes = {}
for _, name in ipairs(SELF_LOOT_GLOBALS) do
    local fmt = _G[name]
    local prefix = fmt and fmt:match("^(.-)%%s")
    -- an empty prefix would match everyone's loot lines ("%s receives loot: %s")
    if prefix and prefix ~= "" then
        selfLootPrefixes[prefix] = true
    end
end

local function IsSelfLootMessage(msg)
    for prefix in pairs(selfLootPrefixes) do
        if msg:find(prefix, 1, true) == 1 then
            return true
        end
    end
    return false
end

local function ExtractItemLink(msg)
    local link = msg:match("|c%x%x%x%x%x%x%x%x|Hitem:[-%d:]+|h%[.-%]|h|r")
    if not link then return nil end
    local count = tonumber(msg:match("|h|rx(%d+)")) or 1
    return link, count
end

------------------------------------------------------------
-- Affix lookups
------------------------------------------------------------

-- The affix carried by an item link: its random property id (8th link field) is the
-- ItemRandomProperties id the server sent with the affix list.
-- (one pattern instead of strsplit: this runs on every item tooltip and every bag slot)
local function FindAffixInLink(link)
    -- the 7th number after "item:" = the 8th ":" field of the full link
    local randomProp = link:match("item:%-?%d+:%-?%d+:%-?%d+:%-?%d+:%-?%d+:%-?%d+:(%-?%d+)")
    randomProp = randomProp and tonumber(randomProp)
    if not randomProp or randomProp <= 0 then return nil end
    local byEnchant = ExtractionService and ExtractionService.affixByEnchant
    return byEnchant and byEnchant[randomProp] or nil
end

-- Highest rank known per family, built once per affix list / spellbook change (every bag slot
-- asks). The spellbook is the fresher source: the learn spell is a real known spell, there
-- before the server sends the list again.
local knownByFamily, knownFrom
local function InvalidateKnown() knownByFamily = nil end

local function GetKnownRank(familyId)
    local list = ExtractionService and ExtractionService.learnedAffixes or {}
    if not knownByFamily or knownFrom ~= list then
        knownByFamily, knownFrom = {}, list
        for _, affix in ipairs(list) do
            local known = affix.learned or (IsSpellKnown and IsSpellKnown(affix.id))
            local rank = affix.rank or 0
            if known and rank > (knownByFamily[affix.familyId] or 0) then
                knownByFamily[affix.familyId] = rank
            end
        end
    end
    return knownByFamily[familyId] or 0
end

-- nil = known (at this rank or higher), else "new" (no rank known) or "better"
local function AffixState(affix)
    local known = GetKnownRank(affix.familyId)
    if known >= (affix.rank or 1) then return nil, known end
    return known > 0 and "better" or "new", known
end

-- The family's entry at another rank (the one the player knows), for its value
local function AffixAtRank(familyId, rank)
    for _, a in ipairs(ExtractionService and ExtractionService.learnedAffixes or {}) do
        if a.familyId == familyId and a.rank == rank then return a end
    end
end

-- The number inside @value@ of an affix template, doubled like the anvil's tooltip for a
-- two-handed weapon (ExtractionUI.RenderAffixText knows Titan's Grip)
local function AffixValue(affix, twoHanded)
    local template = affix and (ExtractionService.DisplayText(affix) or affix.text)
    local v = template and template:match("@value@(.-)@value@")
    if not v then return nil end
    local r = ExtractionUI and ExtractionUI.RenderAffixText and ExtractionUI.RenderAffixText("@value@" .. v .. "@value@", twoHanded)
    if r then v = r:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
    return v
end

-- The affix sentence without its markers, its [range] and its closing "(Does not stack)",
-- the value in gold: what the alert's second line says
local function AffixSentence(affix, twoHanded)
    local template = affix and (ExtractionService.DisplayText(affix) or affix.text)
    if not template then return "" end
    local value = AffixValue(affix, twoHanded)
    local shown = value and ("|cffffd100" .. value .. "|r") or ""
    local text = template:gsub("%s*@range@.-@range@", "")
    -- a function, not a string: the value holds "%", special in a gsub replacement
    text = text:gsub("@value@.-@value@", function() return shown end)
    text = text:gsub("%s*%b()%s*$", "")
    return text
end

local function IsTwoHanded(link)
    if ExtractionUI and ExtractionUI.IsTwoHandedForAffix then return ExtractionUI.IsTwoHandedForAffix(link) end
    local equipLoc = select(9, GetItemInfo(link))
    return equipLoc == "INVTYPE_2HWEAPON"
end

------------------------------------------------------------
-- Tooltip: every item carrying an affix the player has not learned says so
------------------------------------------------------------

local function AddNotLearnedLines(tooltip)
    local _, link = tooltip:GetItem()
    if not link then return end
    local affix = FindAffixInLink(link)
    if not affix then return end
    local state, known = AffixState(affix)
    if not state then return end
    local name = ExtractionService.DisplayName(affix) or affix.name
    tooltip:AddLine(" ")
    -- the anvil icon stays outside the key (two keys starting with it got the same store id)
    local icon = "|T" .. MARK_ICON .. ":16|t "
    if state == "new" then
        tooltip:AddLine(icon .. T("Unknown affix: {name}", { name = name }), ORANGE[1], ORANGE[2], ORANGE[3])
    else
        tooltip:AddLine(icon .. T("Better rank: {name} (you know rank {rank})",
            { name = name, rank = ROMAN[known] or known }), BLUE[1], BLUE[2], BLUE[3])
    end
    tooltip:AddLine(L["Extract this item at the Enchanted Anvil in Dalaran to learn it on all your characters. The item is destroyed."], 1, 0.7, 0.5, true)
    tooltip:Show()
end

for _, n in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
                     "ShoppingTooltip3", "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2" }) do
    local tooltip = _G[n]
    if tooltip and tooltip.HookScript then
        tooltip:HookScript("OnTooltipSetItem", AddNotLearnedLines)
    end
end

------------------------------------------------------------
-- Bag marks: an anvil badge + orange glow on every slot holding such an item
------------------------------------------------------------

local tracked = setmetatable({}, { __mode = "k" })   -- slot button -> link it shows (for a refresh)

local function GetMark(button)
    local m = button.ebhAffixMark
    if m then return m end
    m = CreateFrame("Frame", nil, button)
    m:SetAllPoints(button)
    m:SetFrameLevel(button:GetFrameLevel() + 3)
    -- all three draw over the slot (m sits above the button); glow < edge < badge
    m.glow = m:CreateTexture(nil, "BACKGROUND")
    m.glow:SetTexture(MARK_GLOW)
    m.glow:SetBlendMode("ADD")
    m.glow:SetVertexColor(ORANGE[1], ORANGE[2], ORANGE[3], 0.9)
    m.glow:SetPoint("CENTER")
    m.edge = m:CreateTexture(nil, "ARTWORK")
    m.edge:SetTexture("Interface\\Buttons\\WHITE8X8")
    m.badge = m:CreateTexture(nil, "OVERLAY")
    m.badge:SetTexture(MARK_ICON)
    m.badge:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    m.badge:SetPoint("TOPRIGHT", m, "TOPRIGHT", 3, 3)
    m.edge:SetPoint("TOPLEFT", m.badge, "TOPLEFT", -1, 1)
    m.edge:SetPoint("BOTTOMRIGHT", m.badge, "BOTTOMRIGHT", 1, -1)
    button.ebhAffixMark = m
    return m
end

local function UpdateMark(button, link)
    if not button then return end
    tracked[button] = link or false
    local state
    if link then
        local affix = FindAffixInLink(link)
        state = affix and AffixState(affix)
    end
    if not state then
        if button.ebhAffixMark then button.ebhAffixMark:Hide() end
        return
    end
    local m = GetMark(button)
    local color = state == "new" and ORANGE or BLUE
    local w = button:GetWidth()
    if not w or w <= 0 then w = 37 end
    m.glow:SetSize(w * 1.8, w * 1.8)
    m.glow:SetVertexColor(color[1], color[2], color[3], 0.9)
    m.badge:SetSize(w * 0.42, w * 0.42)
    m.edge:SetVertexColor(color[1], color[2], color[3], 1)
    m:Show()
end

function AffixToast.RefreshMarks()
    InvalidateKnown()
    for button, link in pairs(tracked) do
        UpdateMark(button, link or nil)
    end
end

-- SPELLS_CHANGED comes in bursts (login, forms, talents): one refresh half a second after the last
local refresher = CreateFrame("Frame")
refresher:Hide()
refresher:SetScript("OnUpdate", function(self, elapsed)
    self.wait = self.wait - elapsed
    if self.wait <= 0 then
        self:Hide()
        AffixToast.RefreshMarks()
    end
end)
local function ScheduleRefresh()
    refresher.wait = 0.5
    refresher:Show()
end

-- Blizzard bags and bank bags
hooksecurefunc("ContainerFrame_Update", function(frame)
    local bag, name = frame:GetID(), frame:GetName()
    for i = 1, frame.size or 0 do
        local button = _G[name .. "Item" .. i]
        -- bag items render in reverse order: the button's own ID is the real slot
        if button then UpdateMark(button, GetContainerItemLink(bag, button:GetID())) end
    end
end)

-- Blizzard bank (the 28 base slots; its bag slots are not items)
if BankFrameItemButton_Update then
    hooksecurefunc("BankFrameItemButton_Update", function(button)
        if button and not button.isBag then
            UpdateMark(button, GetContainerItemLink(BANK_CONTAINER or -1, button:GetID()))
        end
    end)
end

-- DragonUI Bagster and ElvUI bags exist only once every addon is loaded (DragonUI loads after
-- this file, ElvUI is another addon): hooked at login.
local function HookBagAddons()
    local dui = _G.DragonUI
    local bagster = dui and dui.BagsterModule
    if bagster and bagster.ItemSlot and not bagster.ebhAffixHooked then
        bagster.ebhAffixHooked = true
        hooksecurefunc(bagster.ItemSlot, "Update", function(self)
            UpdateMark(self, self.GetItem and self:GetItem() or nil)
        end)
    end
    local E = type(_G.ElvUI) == "table" and _G.ElvUI[1]
    local B = E and E.GetModule and E:GetModule("Bags", true)
    if B and B.UpdateSlot and not B.ebhAffixHooked then
        B.ebhAffixHooked = true
        hooksecurefunc(B, "UpdateSlot", function(_, frame, bagID, slotID)
            local bag = frame and frame.Bags and frame.Bags[bagID]
            local slot = bag and bag[slotID]
            if slot then UpdateMark(slot, GetContainerItemLink(bagID, slotID)) end
        end)
    end
end

------------------------------------------------------------
-- First alert: one-time tour
------------------------------------------------------------

-- The alert it points at stays on screen (holdForTour stops its timer) until the tour ends
local tourToast

local affixTour = ProjectEbonhold.GuidedTour.Create({
    dbKey = "seenAffixLootTour",
    steps = {
        {
            title = L["Affix not learned yet"],
            text = L["This item carries an affix. You get it while you wear the item, but looting it does |cffff8040not|r teach it to you."],
            zone = function() return tourToast end,
            boxAnchor = { "RIGHT", "LEFT", -14, 0 },
        },
        {
            title = L["Learn it at the Enchanted Anvil"],
            text = L["Extract the item at the |cffffd700Enchanted Anvil in Dalaran|r, or with the |cffffd700Portable Affix-Anvil|r of your Toolbelt, to learn its affix on all your characters. Extraction |cffff4040destroys the item|r."],
            zone = function() return tourToast end,
            boxAnchor = { "RIGHT", "LEFT", -14, 0 },
        },
        {
            title = L["Engrave it"],
            text = L["Once learned, engrave the affix at the anvil onto other items."],
            zone = function() return tourToast end,
            boxAnchor = { "RIGHT", "LEFT", -14, 0 },
        },
    },
    onEnd = function()
        local toast = tourToast
        tourToast = nil
        if toast then toast.holdForTour = nil end   -- its timer runs again
    end,
})

local function MaybeStartAffixTour(toast)
    if tourToast or affixTour:HasSeen() then return end
    tourToast = toast
    toast.holdForTour = true
    if not affixTour:MaybeStart() then
        tourToast = nil
        toast.holdForTour = nil
    end
end

------------------------------------------------------------
-- Queue
------------------------------------------------------------

local alertQueue  = {}
local alertButtons = {}

-- Hidden in Edit Mode: the anchor is parked under its hider (edit_mode.lua ApplyHideAll)
local function ToastsHidden()
    local anchor = EbonholdAffixToastAnchor
    return not anchor or anchor.ebhParked ~= nil
end

local function QueueToast(link, count, affix, force)
    local state, known = AffixState(affix)
    if not force and (not state or ToastsHidden()) then return end

    local _, _, quality, _, _, _, _, _, _, texture = GetItemInfo(link)
    table.insert(alertQueue, {
        link      = link,
        quality   = quality or 1,
        icon      = affix.icon or texture or FALLBACK_ICON,
        count     = count,
        affix     = affix,
        rank      = affix.rank or 1,
        knownRank = known,
        state     = state or "known",
        twoHanded = IsTwoHanded(link),
    })
    if EbonholdAffixToastFrame then EbonholdAffixToastFrame:Show() end
end

local function TakeFreeButton()
    if #alertQueue == 0 then return nil end
    for i = 1, NUM_TOASTS do
        local button = alertButtons[i]
        if button and not button:IsShown() then
            button.data = table.remove(alertQueue, 1)
            return button
        end
    end
    return nil
end

-- The first alert sits on EbonholdAffixToastAnchor, the next ones stack away from the screen
-- edge it is nearest to (up from the bottom half, down from the top half). Left on its stock
-- spot, it also steps over a dungeon-completion alert.
local function AdjustAnchors()
    local anchor = EbonholdAffixToastAnchor
    local _, cy = anchor:GetCenter()
    local down = cy and cy > UIParent:GetHeight() / 2
    local near, far, gap = "BOTTOM", "TOP", TOAST_SPACING
    if down then near, far, gap = "TOP", "BOTTOM", -TOAST_SPACING end
    local dungeon = DungeonCompletionAlertFrame1
    local previous
    for i = 1, NUM_TOASTS do
        local button = alertButtons[i]
        if button then
            button:ClearAllPoints()
            if button:IsShown() then
                if previous then
                    button:SetPoint(near, previous, far, 0, gap)
                elseif not anchor.ebhEditModePlaced and dungeon and dungeon:IsShown() then
                    button:SetPoint("BOTTOM", dungeon, "TOP", 0, TOAST_SPACING)
                else
                    button:SetPoint(near, anchor, near, 0, 0)
                end
                previous = button
            end
        end
    end
end

------------------------------------------------------------
-- Frame handlers (referenced from affix_toast.xml)
------------------------------------------------------------

function EbonholdAffixToastFrame_OnLoad(self)
    self.updateTime = SHOW_INTERVAL
    self:RegisterEvent("CHAT_MSG_LOOT")
    self:RegisterEvent("PLAYER_LOGIN")
    self:RegisterEvent("SPELLS_CHANGED")
end

function EbonholdAffixToastFrame_OnEvent(self, event, ...)
    if event == "PLAYER_LOGIN" then
        HookBagAddons()
        return
    elseif event == "SPELLS_CHANGED" then
        -- an affix just learned at the anvil is a new known spell: its marks go away
        ScheduleRefresh()
        return
    end
    local msg = ...
    if not msg or not IsSelfLootMessage(msg) then return end

    local link, count = ExtractItemLink(msg)
    if not link then return end

    local affix = FindAffixInLink(link)
    if not affix then return end

    QueueToast(link, count, affix)
end

function EbonholdAffixToastFrame_OnUpdate(self, elapsed)
    self.updateTime = self.updateTime - elapsed
    if self.updateTime > 0 then return end
    self.updateTime = SHOW_INTERVAL

    local button = TakeFreeButton()
    if button then
        button:ClearAllPoints()
        button:Show()
        AdjustAnchors()
    end
    -- nothing left to show: stop ticking until QueueToast shows the frame again
    -- (the alerts are parented to the anchor, not to this frame)
    if #alertQueue == 0 then self:Hide() end
end

function EbonholdAffixToast_OnLoad(self)
    self:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    self.Label:SetFont(font, 10, "OUTLINE")
    self.AffixName:SetFont(font, 17, "OUTLINE")
    self.Value:SetFont(font, 10)
    self.Value:SetShadowOffset(1, -1)
    self.Value:SetWordWrap(true)
    self.Hint:SetFont(font, 12, "OUTLINE")
    table.insert(alertButtons, self)
end

function EbonholdAffixToast_OnShow(self)
    local data = self.data
    if not data then
        self:Hide()
        return
    end

    local affix = data.affix
    local color = (data.state == "new" and ORANGE) or (data.state == "better" and BLUE) or GREY
    -- display-only name in the player's language; affix.name stays English
    local affixName = ExtractionService.DisplayName(affix) or affix.name

    self.Icon:SetTexture(data.icon)
    self.AffixName:SetText(affixName)
    self.AffixName:SetTextColor(1, 0.82, 0)
    self.Label:SetTextColor(color[1], color[2], color[3])
    self.Timer:SetVertexColor(color[1], color[2], color[3], 0.9)
    self.Timer:SetWidth(TIMER_WIDTH)
    self.Hint:SetText(L["Extract the item at the |cffffd700Enchanted Anvil|r to learn it"])

    if data.state == "new" then
        self.Label:SetText(ProjectEbonhold.Upper(L["Unknown affix"]))
        self.Value:SetText(AffixSentence(affix, data.twoHanded))
    elseif data.state == "better" then
        self.Label:SetText(ProjectEbonhold.Upper(L["Better rank"]))
        local old = AffixValue(AffixAtRank(affix.familyId, data.knownRank), data.twoHanded)
        local new = AffixValue(affix, data.twoHanded)
        local rank = ROMAN[data.knownRank] or data.knownRank
        if old and new then
            self.Value:SetText(T("You know rank {rank}: {old} -> |cffffd100{new}|r", { rank = rank, old = old, new = new }))
        else
            self.Value:SetText(T("You know rank {rank}", { rank = rank }))
        end
    else
        self.Label:SetText(ProjectEbonhold.Upper(L["Already known"]))
        self.Value:SetText(AffixSentence(affix, data.twoHanded))
        self.Hint:SetText("")
    end

    self.remaining = HOLD_TIME
    self.fading = nil
    self.fadeLeft = nil
    self:SetAlpha(1)
    self.animIn:Play()
    self.flare.animIn:Play()
    self.glow.animIn:Play()
    self.shine.animIn:Play()
    if PLAY_SOUND then
        PlaySoundFile(data.state == "known" and SOUND_KNOWN or SOUND_NEW)
    end

    if data.state ~= "known" then
        MaybeStartAffixTour(self)
    end
end

-- The hold: the bar empties over HOLD_TIME, frozen under the mouse and during the tour; then the fade.
-- The fade is done here, by hand, not by an animation group: the old animOut hid the toast from its own
-- OnFinished, and OnHide then stopped that same group and re-anchored every toast inside the client's
-- animation callback - the client crashed each time an affix toast expired (players, 2026-11-29).
function EbonholdAffixToast_OnUpdate(self, elapsed)
    if self.fading then
        self.fadeLeft = (self.fadeLeft or FADE_TIME) - elapsed
        if self.fadeLeft <= 0 then
            self:Hide()
        else
            self:SetAlpha(self.fadeLeft / FADE_TIME)
        end
        return
    end
    if self.holdForTour or not self.remaining then return end
    if MouseIsOver(self) then return end
    self.remaining = self.remaining - elapsed
    if self.remaining <= 0 then
        self.Timer:SetWidth(0.01)
        self.fading = true
        self.fadeLeft = FADE_TIME
    else
        self.Timer:SetWidth(TIMER_WIDTH * self.remaining / HOLD_TIME)
    end
end

local function StopIfPlaying(group)
    if group and group:IsPlaying() then group:Stop() end
end

function EbonholdAffixToast_OnHide(self)
    -- dismissed mid-tour: pause it, it comes back with the next one
    if tourToast == self and affixTour:IsActive() then
        affixTour:Stop(false)
    end
    self.holdForTour = nil
    StopIfPlaying(self.animIn)
    StopIfPlaying(self.flare.animIn)
    StopIfPlaying(self.glow.animIn)
    StopIfPlaying(self.shine.animIn)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    self:SetAlpha(1)
    self.data = nil
    self.remaining = nil
    self.fading = nil
    self.fadeLeft = nil
    AdjustAnchors()
end

function EbonholdAffixToast_OnClick(self, button)
    if button == "RightButton" then
        self:Hide()
    elseif self.data and self.data.link then
        HandleModifiedItemClick(self.data.link)
    end
end

function EbonholdAffixToast_OnEnter(self)
    local data = self.data
    if not data then return end
    -- caught while fading: back to full, a short hold after the mouse leaves
    if self.fading then
        self.fading = nil
        self.fadeLeft = nil
        self:SetAlpha(1)
        self.remaining = 1.5
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT", -14, -6)
    -- the "unknown affix" lines come from the OnTooltipSetItem hook above
    GameTooltip:SetHyperlink(data.link)
    if data.state == "known" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Affix already known."], GREY[1], GREY[2], GREY[3], true)
    end
    GameTooltip:Show()
end

function EbonholdAffixToast_OnLeave(self)
    GameTooltip_Hide()
end

-- Manual check without waiting for a drop: /affixtoast <itemlink>
SLASH_EBONHOLDAFFIXTOAST1 = "/affixtoast"
SlashCmdList["EBONHOLDAFFIXTOAST"] = function(text)
    local link = text and text:match("|c%x%x%x%x%x%x%x%x|Hitem:[-%d:]+|h%[.-%]|h|r")
    if not link then
        DEFAULT_CHAT_FRAME:AddMessage(L["Usage: /affixtoast <item link>"])
        return
    end
    local affix = FindAffixInLink(link)
    if not affix then
        DEFAULT_CHAT_FRAME:AddMessage(T("No affix on {link}", { link = link }))
        return
    end
    QueueToast(link, 1, affix, true)
end
