local L, T = ProjectEbonhold.L, ProjectEbonhold.T
-- ==============================================================================
-- Torment tier selector, shared by the Torment frame (hardmode.lua), the Dungeon Finder
-- (dungeon_finder.lua) and the Raid Finder (raid_finder.lua).
--
-- The owner's "sober" bar (2026-11-26): the shared demonic bar (demon_bar.lua - iron frame, red
-- molten fill, drifting smoke, cast-bar spark, one rested-XP tick per tier) running to the Heroic
-- skull of the Dungeon Finder, with a cracked lava disc (LAVAGROUND) turning very slowly behind it,
-- showing and reddening as the Torment climbs. In Torment the tier name is white on a shining red
-- ground. No beat, no shake, no particles, no flash on change (owner's calls).
-- Under the bar, one label per tier (N, I..X, plus "XI+" under the skull when the caller asks
-- for the cosmetic tiers): the tier on display white, the ones below it red, the ones above
-- gold, a locked one grey with the padlock; the tier in force carries a small green marker.
--
-- Contract: frame:SetValue(tier) / frame:GetValue() / frame:Redraw(). Everything the widget
-- needs to know about a tier comes from the cfg callbacks, so the callers keep their own
-- notion of "locked" and "current" (achievement gate vs. server-held queue tier).
-- ==============================================================================
local TS = {}
ProjectEbonhold = ProjectEbonhold or {}
ProjectEbonhold.TierSelector = TS

-- Torment goes up to CCLIV (tier 255): numerals are built, not listed, and cached.
local ROMAN_STEPS = { { 100, "C" }, { 90, "XC" }, { 50, "L" }, { 40, "XL" }, { 10, "X" }, { 9, "IX" },
  { 5, "V" }, { 4, "IV" }, { 1, "I" } }
local romanCache = {}
local function Roman(n)
  local s = romanCache[n]
  if s then return s end
  local parts, left = {}, n
  for _, step in ipairs(ROMAN_STEPS) do
    while left >= step[1] do
      parts[#parts + 1] = step[2]
      left = left - step[1]
    end
  end
  s = table.concat(parts)
  romanCache[n] = s
  return s
end

--- "N" for Normal, the roman numeral of the Torment otherwise.
function TS.ShortName(tier)
  if tier <= 1 then return "N" end
  return Roman(tier - 1)
end

local ART      = "Interface\\AddOns\\ProjectEbonhold\\assets\\"
local TEX_LOCK = ART .. "lock"   -- the padlock the rest of the addon uses
local TEX_SKULL  = "Interface\\LFGFrame\\UI-LFG-ICON-HEROIC"   -- 32x32, art 16x19
local TEX_LAVA   = "Spells\\LAVAGROUND"
local TEX_SHEEN  = ART .. "torment_bar_sheen"
local TEX_GLOW   = ART .. "torment_bar_edge"     -- radial glow, behind the skull
local TEX_MARKER = ART .. "torment_bar_marker"
local TEX_HALO   = ART .. "torment_bar_halo"     -- soft rounded glow, the red ground of the tier name

local ARROW    = 32   -- the page-flip buttons are 32 px art
local BANNER_Y = -4
local LADDER_Y = -48
local LADDER_H = 40   -- bar + label row
TS.HEIGHT = -LADDER_Y + LADDER_H
TS.STEPPER_HEIGHT = -BANNER_Y + 32   -- arrows + banner only
TS.RUNG_HEIGHT = LADDER_H

-- Bar geometry inside the ladder frame (x from its left edge, y from its top).
local BAR_X0    = 12     -- room for the "N" label under the first tick
local BAR_Y     = -8
local BAR_H     = 12
local LABEL_Y   = -29
local SKULL_W   = 46     -- room right of the bar for the skull
local SKULL_BOX = 32
local SHEEN_W   = 40

local C_BANNER_NORMAL  = { 0.91, 0.85, 0.69 }
local C_BANNER_TORMENT = { 1.0, 1.0, 1.0 }   -- white over the shining red ground (owner, 2026-11-26)
local C_LABEL   = { 1.0, 0.82, 0.0 }
local C_PASSED  = { 1.0, 0.54, 0.54 }
local C_VIEWED  = { 1.0, 1.0, 1.0 }
local C_LOCKED  = { 0.45, 0.42, 0.40 }

-- 8 pt variant of GameFontNormalSmall for the five-glyph numerals (XVIII) of the cosmetic
-- label; created once, on first use.
local tinyFont
local function TinyFont()
  if not tinyFont then
    tinyFont = CreateFont("ProjectEbonholdTierRungTiny")
    tinyFont:SetFontObject(GameFontNormalSmall)
    local path, _, flags = GameFontNormalSmall:GetFont()
    tinyFont:SetFont(path, 8, flags)
  end
  return tinyFont
end

local function CreateArrow(parent, dir)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(ARROW, ARROW)
  -- The client's own page-flip buttons (spellbook, quest log), so they match the rest of
  -- the UI whatever art pack is installed.
  local base = dir < 0 and "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-" or "Interface\\Buttons\\UI-SpellbookIcon-NextPage-"
  btn:SetNormalTexture(base .. "Up")
  btn:SetPushedTexture(base .. "Down")
  btn:SetDisabledTexture(base .. "Disabled")
  btn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  btn.SetEnabledLook = function(self, enabled)
    if enabled then self:Enable() else self:Disable() end
  end
  return btn
end

--- cfg:
---   width        widget width (the bar and the skull span it, arrows sit on its edges)
---   rungs        number of real tiers on the bar (11 = Normal, Torment I..X)
---   cosmetic     true adds an "XI+" label under the skull standing for every tier above `rungs`
---   GetMax()     highest tier the widget may step to
---   GetName(t)   tier name for the banner;  GetColor(t) -> r, g, b (kept for the callers' tooltips)
---   IsLocked(t)  label greyed + padlock, bar shaded from there (still browsable)
---   GetCurrent() tier in force (green marker), or nil
---   CanStep()    false greys both arrows (optional)
---   ShiftMax()   tier the shift-clicked ">" jumps to (optional, defaults to GetMax)
---   OnSelect(t)  the user picked t (arrow, wheel, bar, label); the caller decides what to do
---   noWheel      true: the mouse wheel does not change the tier (it passes to the parent)
---   OnRungEnter(btn, t)  fills GameTooltip for a tier (optional)
function TS.Create(parent, cfg)
  local width = cfg.width
  local rungs = cfg.rungs
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(width, TS.HEIGHT)
  frame.value = 1

  --------------------------------------------------------
  -- Banner + arrows
  --------------------------------------------------------
  local banner = ProjectEbonhold.TormentWidgets.CreateBanner(frame, width - 2 * (ARROW + 8), 14)
  banner:SetPoint("TOP", frame, "TOP", 0, BANNER_Y)
  frame.banner = banner
  local name = banner.text
  frame.name = name
  -- In Torment, a shining red ground behind the name (owner, 2026-11-26): a soft red glow
  -- between the pill (moved down a layer) and the text, with the bar's streak of light sliding
  -- across it.
  banner.tex:SetDrawLayer("BORDER")
  local nameGlow = banner:CreateTexture(nil, "ARTWORK")
  nameGlow:SetTexture(TEX_HALO)
  nameGlow:SetBlendMode("ADD")
  nameGlow:SetVertexColor(1, 0.08, 0.04)
  nameGlow:SetPoint("CENTER", banner, "CENTER", 0, 0)
  nameGlow:Hide()
  local nameSheen = banner:CreateTexture(nil, "ARTWORK")
  nameSheen:SetTexture(TEX_SHEEN)
  nameSheen:SetBlendMode("ADD")
  nameSheen:SetAlpha(0.6)
  nameSheen:Hide()

  local prev = CreateArrow(frame, -1)
  local nxt  = CreateArrow(frame, 1)
  prev:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, BANNER_Y)
  nxt:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, BANNER_Y)
  frame.prev, frame.next = prev, nxt

  local wheel = CreateFrame("Frame", nil, frame)
  wheel:SetPoint("TOPLEFT", prev, "TOPRIGHT", 0, 0)
  wheel:SetPoint("BOTTOMRIGHT", nxt, "BOTTOMLEFT", 0, 0)
  wheel:EnableMouse(true)
  wheel:EnableMouseWheel(not cfg.noWheel)
  wheel:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if cfg.noWheel then
      GameTooltip:SetText(L["Shift-click the arrows: Normal / highest unlocked"], 1, 1, 1)
    else
      GameTooltip:SetText(L["Mouse wheel: previous / next Torment"], 1, 1, 1)
      GameTooltip:AddLine(L["Shift-click the arrows: Normal / highest unlocked"], 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
  end)
  wheel:SetScript("OnLeave", function() GameTooltip:Hide() end)

  --------------------------------------------------------
  -- Ladder: the bar, the skull, the labels
  --------------------------------------------------------
  -- Everything sits in its own sub-frame, under the stepper by default; a caller may
  -- re-anchor frame.ladder elsewhere (the Dungeon Finder hangs it from its bottom).
  local ladder = CreateFrame("Frame", nil, frame)
  ladder:SetSize(width, LADDER_H)
  ladder:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, LADDER_Y)
  frame.ladder = ladder

  local barW  = width - BAR_X0 - SKULL_W
  local stepW = barW / (rungs - 1)
  local function NotchX(tier) return BAR_X0 + (tier - 1) * stepW end   -- tier 1..rungs
  local skullX  = BAR_X0 + barW + 12 + SKULL_BOX / 2
  local barMidY = BAR_Y - BAR_H / 2

  local bar = ProjectEbonhold.DemonBar.Create(ladder, barW, BAR_H)
  bar:SetPoint("TOPLEFT", ladder, "TOPLEFT", BAR_X0, BAR_Y)
  local tickAt = {}
  for t = 2, rungs - 1 do tickAt[#tickAt + 1] = (t - 1) / (rungs - 1) end
  bar:AddTicks(tickAt)
  local barLevel = bar:GetFrameLevel()

  -- The light of the bar also crosses the red ground of the name.
  bar:OnSheen(function(s)
    if not nameGlow:IsShown() or s >= 1 then nameSheen:Hide() return end
    local gw = nameGlow:GetWidth() - 24          -- the glow's soft edges stay dark
    local x = -SHEEN_W - 10 + s * (gw + 20 + SHEEN_W)
    local l, r = math.max(x, 0), math.min(x + SHEEN_W, gw)
    if r - l < 1 then nameSheen:Hide() return end
    nameSheen:ClearAllPoints()
    nameSheen:SetPoint("LEFT", nameGlow, "LEFT", 12 + l, 0)
    nameSheen:SetSize(r - l, nameGlow:GetHeight() - 10)
    nameSheen:SetTexCoord((l - x) / SHEEN_W, (r - x) / SHEEN_W, 0, 1)
    nameSheen:Show()
  end)

  -- The skull, the lava disc turning behind it and its red glow.
  local skullFrame = CreateFrame("Frame", nil, ladder)
  skullFrame:SetSize(SKULL_BOX, SKULL_BOX)
  skullFrame:SetPoint("CENTER", ladder, "TOPLEFT", skullX, barMidY)
  skullFrame:SetFrameLevel(barLevel + 2)
  local lava = skullFrame:CreateTexture(nil, "BACKGROUND")
  lava:SetTexture(TEX_LAVA)
  lava:SetBlendMode("ADD")
  lava:SetSize(SKULL_BOX + 12, SKULL_BOX + 12)
  lava:SetPoint("CENTER", skullFrame, "CENTER", 0, 0)
  local lavaSpin = lava:CreateAnimationGroup()
  local rot = lavaSpin:CreateAnimation("Rotation")
  rot:SetDegrees(-360)
  rot:SetDuration(40)
  lavaSpin:SetLooping("REPEAT")
  local skullGlow = skullFrame:CreateTexture(nil, "BORDER")
  skullGlow:SetTexture(TEX_GLOW)
  skullGlow:SetBlendMode("ADD")
  skullGlow:SetVertexColor(1, 0.12, 0.04)
  skullGlow:SetSize(SKULL_BOX + 6, SKULL_BOX + 6)
  skullGlow:SetPoint("CENTER", skullFrame, "CENTER", 0, 0)
  local skull = skullFrame:CreateTexture(nil, "ARTWORK")
  skull:SetTexture(TEX_SKULL)
  skull:SetTexCoord(0, 0.5, 0, 19 / 32)
  skull:SetSize(25, 30)
  skull:SetPoint("CENTER", skullFrame, "CENTER", 0, 0)
  skullFrame:SetScript("OnShow", function() lavaSpin:Play() end)
  skullFrame:SetScript("OnHide", function() lavaSpin:Stop() end)

  -- One button per tier, covering its slice of the bar and its label, so a click anywhere on
  -- the bar picks the nearest tier.
  local hits = {}
  local count = rungs + (cfg.cosmetic and 1 or 0)
  for i = 1, count do
    local btn = CreateFrame("Button", nil, ladder)
    btn:SetFrameLevel(barLevel + 5)
    btn.isCosmetic = cfg.cosmetic and i > rungs
    btn.tier = btn.isCosmetic and (rungs + 1) or i
    local w = btn.isCosmetic and SKULL_BOX or stepW
    btn:SetSize(w, LADDER_H)
    btn:SetPoint("TOP", ladder, "TOPLEFT", btn.isCosmetic and skullX or NotchX(i), 0)

    btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    btn.label:SetPoint("TOP", btn, "TOP", 0, btn.isCosmetic and (LABEL_Y - 2) or LABEL_Y)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture(1, 1, 1, 0.12)
    hl:SetPoint("CENTER", btn.label, "CENTER", 0, 0)
    hl:SetSize(math.max(16, w - 4), 13)

    btn.lock = btn:CreateTexture(nil, "OVERLAY")
    btn.lock:SetSize(9, 9)
    btn.lock:SetPoint("LEFT", btn.label, "RIGHT", 0, 0)
    btn.lock:SetTexture(TEX_LOCK)
    btn.lock:Hide()

    btn.marker = btn:CreateTexture(nil, "OVERLAY")
    btn.marker:SetTexture(TEX_MARKER)
    btn.marker:SetVertexColor(0.2, 1, 0.2)
    btn.marker:SetSize(8, 8)
    btn.marker:SetPoint("BOTTOM", btn.label, "TOP", 0, -1)
    btn.marker:Hide()

    hits[i] = btn
  end
  frame.rungs = hits

  --------------------------------------------------------
  -- Redraw
  --------------------------------------------------------
  local function RungTier(btn)
    if btn.isCosmetic then
      return frame.value > rungs and frame.value or (rungs + 1)
    end
    return btn.tier
  end

  --- animate: false snaps the fill and the ticks (panel opening, hidden panel), true or nil lets
  --- them ease (a caller's bare Redraw() right after SetValue must not cut the motion short).
  function frame:Redraw(animate)
    local tier = self.value
    local p = (math.min(tier, rungs) - 1) / (rungs - 1)
    local snap = animate == false

    -- Banner
    local c = tier > 1 and C_BANNER_TORMENT or C_BANNER_NORMAL
    name:SetTextColor(c[1], c[2], c[3])
    name:SetText(cfg.GetName(tier))
    if tier > 1 then
      nameGlow:SetSize(math.min(banner:GetWidth() - 8, name:GetStringWidth() + 70), 30)
      nameGlow:SetAlpha(math.min(0.95, 0.45 + 0.05 * (tier - 1)))
      nameGlow:Show()
    else
      nameGlow:Hide()
    end
    local canStep = (not cfg.CanStep) or cfg.CanStep()
    prev:SetEnabledLook(canStep and tier > 1)
    nxt:SetEnabledLook(canStep and tier < cfg.GetMax())

    -- Bar
    bar:SetProgress(p, snap)
    for i = 1, #tickAt do bar:SetTickLit(i, tier > i + 1, snap) end
    local firstLocked
    for t = 2, rungs do
      if cfg.IsLocked(t) then firstLocked = t break end
    end
    bar:SetLockFrom(firstLocked and (firstLocked - 2) / (rungs - 1) or nil)

    -- Skull: the lava disc shows and the glow reddens with the Torment; beyond the bar's last
    -- tier, both at full strength.
    local k = (tier > rungs) and 1 or p
    lava:SetAlpha(0.1 + 0.9 * k)
    skullGlow:SetAlpha(0.3 + 0.6 * k)

    -- Labels
    local current = cfg.GetCurrent and cfg.GetCurrent() or nil
    for _, btn in ipairs(hits) do
      local rungTier = RungTier(btn)
      local viewed, locked, isCurrent, passed
      if btn.isCosmetic then
        viewed    = tier > rungs
        isCurrent = current and current > rungs
        locked    = viewed and cfg.IsLocked(tier)
        passed    = false
        local short = viewed and TS.ShortName(tier) or "XI+"
        btn.label:SetFontObject(#short > 3 and TinyFont() or GameFontNormalSmall)
        btn.label:SetText(short)
      else
        viewed    = tier == rungTier
        isCurrent = current == rungTier
        locked    = cfg.IsLocked(rungTier)
        passed    = rungTier < tier
        btn.label:SetFontObject(GameFontNormalSmall)
        btn.label:SetText(TS.ShortName(rungTier))
      end
      local col = (viewed and C_VIEWED) or (locked and C_LOCKED) or (passed and C_PASSED) or C_LABEL
      btn.label:SetTextColor(col[1], col[2], col[3])
      if locked then btn.lock:Show() else btn.lock:Hide() end
      if isCurrent then btn.marker:Show() else btn.marker:Hide() end
    end
  end

  function frame:SetValue(tier)
    tier = math.floor((tonumber(tier) or 1) + 0.5)
    self.value = math.max(1, math.min(cfg.GetMax(), tier))
    self:Redraw(self:IsVisible() and true or false)
  end

  function frame:GetValue()
    return self.value
  end

  --------------------------------------------------------
  -- Input
  --------------------------------------------------------
  local function Pick(tier)
    tier = math.max(1, math.min(cfg.GetMax(), tier))
    cfg.OnSelect(tier)
  end

  prev:SetScript("OnClick", function() Pick(IsShiftKeyDown() and 1 or frame.value - 1) end)
  nxt:SetScript("OnClick", function()
    Pick(IsShiftKeyDown() and ((cfg.ShiftMax and cfg.ShiftMax()) or cfg.GetMax()) or frame.value + 1)
  end)
  local function OnWheel(_, delta) Pick(frame.value + (delta > 0 and 1 or -1)) end
  if not cfg.noWheel then wheel:SetScript("OnMouseWheel", OnWheel) end

  for _, btn in ipairs(hits) do
    if not cfg.noWheel then
      btn:EnableMouseWheel(true)
      btn:SetScript("OnMouseWheel", OnWheel)
    end
    btn:SetScript("OnClick", function(self) Pick(RungTier(self)) end)
    btn:SetScript("OnEnter", function(self)
      if cfg.OnRungEnter then cfg.OnRungEnter(self, RungTier(self)) end
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end

  frame:SetScript("OnShow", function(self) self:Redraw(false) end)
  return frame
end
