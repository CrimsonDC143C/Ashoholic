-- ==============================================================================
-- Building blocks shared by the Torment frame and the Dungeon Finder panel: the title
-- banner, the validate button, the ladder rung, a section header (gold title, grey context, a
-- thin gold rule fading at both ends), a character-sheet stat row (icon, white label, green
-- value, striped background, tooltip) and a reward row (36 px icon with its count, name
-- plate, grey note).
--
-- The validate buttons and the arrows are the client's own (UIPanelButtonTemplate,
-- UI-SpellbookIcon-*Page), so they follow whatever art pack is installed; the banner, the
-- ladder rungs, the reward plate and the glow are the addon's (assets/torment_*.tga, drawn
-- by tools/torment_assets.py from the mockup).
-- ==============================================================================
local W = {}
ProjectEbonhold = ProjectEbonhold or {}
ProjectEbonhold.TormentWidgets = W

local ART = "Interface\\AddOns\\ProjectEbonhold\\assets\\"
local FONT_SERIF = "Fonts\\FRIZQT__.TTF"

W.HEADER_H = 30      -- title line + rule
W.STAT_H   = 20
W.ITEM_H   = 38
W.BANNER_H = 32
W.ICON_INSET = { 0.07, 0.93, 0.07, 0.93 }

local C_GOLD     = { 1.0, 0.82, 0.0 }
local C_RULE     = { 0.72, 0.58, 0.25 }
local C_VALUE    = { 0.1, 1.0, 0.1 }
local C_INACTIVE = { 0.5, 0.5, 0.5 }

--- Title pill: dark gradient with gold / black / brown rings. banner.text is the label
--- (FRIZQT, gold by default); the caller recolours it per tier.
function W.CreateBanner(parent, width, fontSize)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(math.min(width, 256), W.BANNER_H)
  f.tex = f:CreateTexture(nil, "ARTWORK")
  f.tex:SetAllPoints()
  f.tex:SetTexture(ART .. "torment_banner")
  f.text = f:CreateFontString(nil, "OVERLAY")
  f.text:SetFont(FONT_SERIF, fontSize or 14)
  f.text:SetShadowColor(0, 0, 0, 1)
  f.text:SetShadowOffset(0, -1)
  f.text:SetTextColor(C_GOLD[1], C_GOLD[2], C_GOLD[3])
  f.text:SetPoint("CENTER", f, "CENTER", 0, 0)
  f.text:SetWidth(f:GetWidth() - 32)
  f.text:SetJustifyH("CENTER")
  f.text:SetWordWrap(false)
  return f
end

--- The validate button (Apply, Accept, Cancel, Got it): the client's own
--- UIPanelButtonTemplate, so it is exactly the button of every other panel of this install.
function W.CreateBlizzardButton(parent, name, width, height, text)
  local btn = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
  btn:SetSize(width, height or 22)
  if text then btn:SetText(text) end
  return btn
end

--- Ladder rung: the addon's gold-bevelled face (torment_btn_*, 32 px with 3 px corners),
--- 3-sliced with 8 px ends so it reads the same at any width. The caller pins the face
--- ("Up", "Down" or "Disabled") through btn:SetRestingFace; the mouse only borrows the Down
--- face while pressed, and a locked rung keeps taking the mouse (tooltip, "look at it").
local SLICE = 8
local FACE_TEX = {
  Up       = ART .. "torment_btn_up",
  Down     = ART .. "torment_btn_down",
  Disabled = ART .. "torment_btn_disabled",
}

function W.CreateRungButton(parent, width, height)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(width, height or 22)
  local ends = math.min(SLICE, math.floor(width / 2))
  local l = btn:CreateTexture(nil, "BACKGROUND")
  l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMLEFT"); l:SetWidth(ends)
  l:SetTexCoord(0, 0.25, 0, 1)
  local r = btn:CreateTexture(nil, "BACKGROUND")
  r:SetPoint("TOPRIGHT"); r:SetPoint("BOTTOMRIGHT"); r:SetWidth(ends)
  r:SetTexCoord(0.75, 1, 0, 1)
  local m = btn:CreateTexture(nil, "BACKGROUND")
  m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
  m:SetTexCoord(0.25, 0.75, 0, 1)
  btn.slices = { l, m, r }

  local hl = btn:CreateTexture(nil, "HIGHLIGHT")
  hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
  hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 2)
  hl:SetTexture(1, 1, 1, 0.12)

  local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  fs:SetPoint("CENTER", btn, "CENTER", 0, 1)
  btn:SetFontString(fs)
  btn:SetNormalFontObject(GameFontNormalSmall)
  btn:SetHighlightFontObject(GameFontHighlightSmall)
  btn:SetDisabledFontObject(GameFontDisableSmall)
  btn:SetPushedTextOffset(1, -1)

  local function Paint(face)
    local tex = FACE_TEX[face] or FACE_TEX.Up
    for _, t in ipairs(btn.slices) do t:SetTexture(tex) end
  end
  btn.restingFace = "Up"
  function btn:SetRestingFace(face)
    self.restingFace = face
    Paint(self:IsEnabled() and face or "Disabled")
  end
  btn:SetScript("OnMouseDown", function(self) if self:IsEnabled() then Paint("Down") end end)
  btn:SetScript("OnMouseUp", function(self) if self:IsEnabled() then Paint(self.restingFace) end end)
  btn:SetScript("OnEnable", function(self) Paint(self.restingFace) end)
  btn:SetScript("OnDisable", function() Paint("Disabled") end)
  Paint("Up")
  return btn
end

--- Gold title on the left, optional grey context on the right, a 1 px gold rule fading out
--- at both ends under them (two gradient textures, no art).
function W.CreateSectionHeader(parent, width, title, context)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(width, W.HEADER_H)
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -2)
  f.title:SetText(title)
  f.context = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.context:SetPoint("BOTTOMRIGHT", f.title, "BOTTOMRIGHT", 0, 0)
  f.context:SetPoint("RIGHT", f, "RIGHT", -4, 0)
  f.context:SetJustifyH("RIGHT")
  f.context:SetText(context or "")
  local half = width / 2
  local left = f:CreateTexture(nil, "ARTWORK")
  left:SetSize(half, 1)
  left:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", -4, -5)
  left:SetTexture(1, 1, 1, 1)
  left:SetGradientAlpha("HORIZONTAL", C_RULE[1], C_RULE[2], C_RULE[3], 0, C_RULE[1], C_RULE[2], C_RULE[3], 1)
  local right = f:CreateTexture(nil, "ARTWORK")
  right:SetSize(half, 1)
  right:SetPoint("LEFT", left, "RIGHT", 0, 0)
  right:SetTexture(1, 1, 1, 1)
  right:SetGradientAlpha("HORIZONTAL", C_RULE[1], C_RULE[2], C_RULE[3], 1, C_RULE[1], C_RULE[2], C_RULE[3], 0)
  f.rule = { left, right }
  return f
end

--- One line of a stat block: icon, label (optional grey sub-label after it), value on the
--- right. row:SetActive(false) greys the icon and the value. row.tooltip(self) fills the
--- GameTooltip when set; the whole row is the hover target.
function W.CreateStatRow(parent, width, index)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(width, W.STAT_H)
  if index % 2 == 1 then
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(1, 1, 1, 0.05)
  end
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
  row.icon:SetTexCoord(unpack(W.ICON_INSET))
  row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
  row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  row.sub:SetPoint("LEFT", row.label, "RIGHT", 5, 0)
  row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.value:SetPoint("RIGHT", row, "RIGHT", -8, 0)
  row.value:SetJustifyH("RIGHT")

  function row:Set(icon, label, value, sub)
    self.icon:SetTexture(icon)
    self.label:SetText(label or "")
    self.sub:SetText(sub or "")
    self.value:SetText(value or "")
  end

  function row:SetActive(active)
    if active then
      self.icon:SetDesaturated(false)
      self.icon:SetAlpha(1)
      self.value:SetTextColor(C_VALUE[1], C_VALUE[2], C_VALUE[3])
    else
      self.icon:SetDesaturated(true)
      self.icon:SetAlpha(0.5)
      self.value:SetTextColor(C_INACTIVE[1], C_INACTIVE[2], C_INACTIVE[3])
    end
  end
  row:SetActive(true)

  row:EnableMouse(true)
  row:SetScript("OnEnter", function(self)
    if not self.tooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    self.tooltip(self)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:SetScale(1); GameTooltip:Hide() end)
  return row
end

--- A reward line: icon with the count in its corner, name plate with the item name and a
--- grey note on the right. row:SetClaimed(true) greys it out the way a daily already done
--- reads.
function W.CreateItemRow(parent, width)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(width, W.ITEM_H)

  local iconFrame = CreateFrame("Frame", nil, row)
  iconFrame:SetSize(36, 36)
  iconFrame:SetPoint("LEFT", row, "LEFT", 2, 0)
  local iconBg = iconFrame:CreateTexture(nil, "BACKGROUND")
  iconBg:SetAllPoints()
  iconBg:SetTexture(0, 0, 0, 1)
  row.icon = iconFrame:CreateTexture(nil, "ARTWORK")
  row.icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 1, -1)
  row.icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -1, 1)
  row.icon:SetTexCoord(unpack(W.ICON_INSET))
  row.count = iconFrame:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  row.count:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -3, 3)
  row.count:SetJustifyH("RIGHT")
  row.iconFrame = iconFrame

  -- The plate tucks 4 px under the icon so the two read as one object.
  row.plate = row:CreateTexture(nil, "BORDER")
  row.plate:SetTexture(ART .. "torment_plate")
  row.plate:SetPoint("LEFT", iconFrame, "RIGHT", -4, 0)
  row.plate:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  row.plate:SetHeight(32)

  row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.name:SetPoint("LEFT", iconFrame, "RIGHT", 8, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.note = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  row.note:SetPoint("RIGHT", row, "RIGHT", -10, 0)
  row.note:SetJustifyH("RIGHT")
  row.name:SetPoint("RIGHT", row.note, "LEFT", -6, 0)

  function row:Set(icon, count, name, note)
    self.icon:SetTexture(icon)
    self.count:SetText(count and tostring(count) or "")
    self.name:SetText(name or "")
    self.note:SetText(note or "")
  end

  function row:SetClaimed(claimed)
    if claimed then
      self.icon:SetDesaturated(true)
      self.icon:SetAlpha(0.5)
      self.name:SetTextColor(0.5, 0.5, 0.5)
      self.count:SetTextColor(0.6, 0.6, 0.6)
    else
      self.icon:SetDesaturated(false)
      self.icon:SetAlpha(1)
      self.name:SetTextColor(1, 1, 1)
      self.count:SetTextColor(1, 1, 1)
    end
  end
  row:SetClaimed(false)

  row:EnableMouse(true)
  row:SetScript("OnEnter", function(self)
    if not self.tooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    self.tooltip(self)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return row
end

-- ==============================================================================
-- The demonic progress bar, shared by the Torment tier selector (tier_selector.lua) and the
-- Skill Tree's Soul Ashes milestone bar (skillTree.lua). The owner's "sober" pick (2026-11-26),
-- drawn with the CLIENT's own textures so it reads Blizzlike (hand-drawn art "faisait trop AI"):
--   * the frame is the achievement progress bar's dark iron border,
--   * the fill is the unit-frame status bar tinted red, a streaked spell texture (Streak2) flowing
--     slowly through it like molten metal, a streak of light sliding across it,
--   * the empty part has a faint smoke (T_VFX_Smoke) drifting at the back,
--   * the cast bar's red spark rides the fill's edge,
--   * optional rested-XP ticks, turning red with a small glow once the fill passes them.
-- No beat, no shake, no particles, no flash on change (owner's calls, one by one).
--
--   local bar = ProjectEbonhold.DemonBar.Create(parent, width, height)
--   bar:SetPoint(...)              -- the bar's inner channel; the iron frame overhangs it by 7 px
--   bar:SetProgress(p, snap)       -- 0..1, eases unless snap
--   bar:AddTicks({ f1, f2, ... })  -- tick positions as fractions of the width
--   bar:SetTickLit(i, lit, snap)
--   bar:SetLockFrom(f)             -- shade the bar from fraction f to the end (nil = none)
--   bar:XAt(f)                     -- x offset of fraction f from the bar's left edge
--   bar.overlay                    -- frame above everything, for the caller's markers
--   bar:OnSheen(fn)                -- fn(s) each frame, s = 0..1 position of the light (>= 1 resting)
-- Runs its OnUpdate only while shown.
-- ==============================================================================
-- Lives in this file (already in the .toc) so a /reload picks it up: a new .toc entry needs a
-- client restart.
local DB = {}
ProjectEbonhold.DemonBar = DB

local TEX_FRAME  = "Interface\\AchievementFrame\\UI-Achievement-ProgressBar-Border"   -- 256x32, art 224x25
local TEX_FILL    = "Interface\\TargetingFrame\\UI-StatusBar"
local TEX_STREAK  = "Spells\\Streak2"
local TEX_SMOKE   = "Spells\\T_VFX_Smoke"
local TEX_TICK    = "Interface\\MainMenuBar\\UI-ExhaustionTickNormal"                  -- 32x32, art 8-24 x 4-28
local TEX_TICK_HL = "Interface\\MainMenuBar\\UI-ExhaustionTickHighlight"
local TEX_SHEEN   = ART .. "torment_bar_sheen"

-- Colour themes: red for the Torment, blue for the Soul Ashes (owner, 2026-11-26: the Skill Tree
-- bar "doit être en bleu"). The spark is the cast bar's red one, or its plain one tinted.
DB.THEMES = {
  red = {
    well = { 0.055, 0.016, 0.016 }, fill = { 0.95, 0.12, 0.08 }, streak = { 1, 0.55, 0.35 },
    smoke = { 0.55, 0.5, 0.5 }, spark = "Interface\\CastingBar\\UI-CastingBar-SparkRed",
    tick = { 1, 0.45, 0.35 }, tickGlow = { 1, 0.16, 0.06 },
  },
  blue = {
    well = { 0.012, 0.03, 0.065 }, fill = { 0.12, 0.42, 1 }, streak = { 0.45, 0.75, 1 },
    smoke = { 0.45, 0.5, 0.6 }, spark = "Interface\\CastingBar\\UI-CastingBar-Spark", sparkColor = { 0.5, 0.8, 1 },
    tick = { 0.45, 0.75, 1 }, tickGlow = { 0.1, 0.45, 1 },
  },
}

local FRAME_OUT = 7                     -- the iron frame overhangs the channel by this much
local SHEEN_W, SHEEN_PERIOD, SHEEN_RUN = 40, 3.2, 0.55
local STREAK_TILE, STREAK_SPEED = 128, 14   -- px per texture repeat, px per second (flows left)
local SMOKE_TILE, SMOKE_SPEED   = 90, 7

--- The achievement border 3-sliced around the channel: 10 px caps.
local function IronFrame(parent, w, h)
  local box = { 0, 224 / 256, 0, 25 / 32 }
  local capU = 10 / 256
  local fw, fh = w + 2 * FRAME_OUT, h + 2 * FRAME_OUT
  local parts = {
    { box[1], box[1] + capU, 0, 10 },
    { box[1] + capU, box[2] - capU, 10, fw - 20 },
    { box[2] - capU, box[2], fw - 10, 10 },
  }
  for _, p in ipairs(parts) do
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetTexture(TEX_FRAME)
    t:SetTexCoord(p[1], p[2], box[3], box[4])
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", -FRAME_OUT + p[3], FRAME_OUT)
    t:SetSize(p[4], fh)
  end
end

--- theme: "red" (default) or "blue", see DB.THEMES.
function DB.Create(parent, width, height, theme)
  local C = DB.THEMES[theme or "red"] or DB.THEMES.red
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetSize(width, height)
  local level = bar:GetFrameLevel()

  -- Level 0: the dark well, the smoke drifting through the empty part.
  local well = bar:CreateTexture(nil, "BACKGROUND")
  well:SetTexture(C.well[1], C.well[2], C.well[3], 1)
  well:SetAllPoints(bar)
  local smoke = {}
  for i = 1, math.ceil(width / SMOKE_TILE) + 1 do
    local t = bar:CreateTexture(nil, "ARTWORK")
    t:SetTexture(TEX_SMOKE)
    t:SetBlendMode("ADD")
    t:SetVertexColor(C.smoke[1], C.smoke[2], C.smoke[3])
    t:SetAlpha(0.35)
    t:SetHeight(height)
    smoke[i] = t
  end

  -- Level 1: the fill, the molten streaks, the light, the locked shade.
  local fillFrame = CreateFrame("Frame", nil, bar)
  fillFrame:SetAllPoints(bar)
  fillFrame:SetFrameLevel(level + 1)
  local fill = fillFrame:CreateTexture(nil, "BACKGROUND")
  fill:SetTexture(TEX_FILL)
  fill:SetVertexColor(C.fill[1], C.fill[2], C.fill[3])
  fill:SetPoint("TOPLEFT", fillFrame, "TOPLEFT", 0, 0)
  fill:SetHeight(height)
  fill:Hide()
  local streaks = {}
  for i = 1, math.ceil(width / STREAK_TILE) + 1 do
    local t = fillFrame:CreateTexture(nil, "BORDER")
    t:SetTexture(TEX_STREAK)
    t:SetBlendMode("ADD")
    t:SetVertexColor(C.streak[1], C.streak[2], C.streak[3])
    t:SetAlpha(0.55)
    t:SetHeight(height)
    streaks[i] = t
  end
  local sheen = fillFrame:CreateTexture(nil, "ARTWORK")
  sheen:SetTexture(TEX_SHEEN)
  sheen:SetBlendMode("ADD")
  sheen:SetHeight(height)
  sheen:Hide()
  local lockShade = fillFrame:CreateTexture(nil, "OVERLAY")
  lockShade:SetTexture(0, 0, 0, 0.6)
  lockShade:SetHeight(height)
  lockShade:Hide()

  -- Level 2: the spark and the iron frame.
  local fxFrame = CreateFrame("Frame", nil, bar)
  fxFrame:SetAllPoints(bar)
  fxFrame:SetFrameLevel(level + 2)
  local spark = fxFrame:CreateTexture(nil, "ARTWORK")
  spark:SetTexture(C.spark)
  spark:SetBlendMode("ADD")
  if C.sparkColor then spark:SetVertexColor(C.sparkColor[1], C.sparkColor[2], C.sparkColor[3]) end
  spark:SetSize(22, height + 14)
  spark:Hide()
  IronFrame(fxFrame, width, height)

  -- Level 3: the ticks and the caller's markers, on top of the frame (under it, its inner
  -- channel dimmed them).
  local overlay = CreateFrame("Frame", nil, bar)
  overlay:SetAllPoints(bar)
  overlay:SetFrameLevel(level + 3)
  bar.overlay = overlay

  local shown, target = 0, 0
  local sheenT, streakPhase, smokePhase = 0, 0, 0
  local ticks = {}
  local onSheen

  function bar:XAt(f) return f * width end

  -- Lays the `pool` textures side by side over [left, left + w) of the bar, the texture repeating
  -- every `period` px and shifted by `phase` px (3.3.5 has no texture wrap nor clipping for this).
  local function LayTiles(pool, owner, left, w, phase, period, v0, v1)
    local used, x = 0, 0
    local u = (phase % period) / period
    while w - x >= 0.5 and used < #pool do
      local seg = math.min((1 - u) * period, w - x)
      used = used + 1
      local t = pool[used]
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", owner, "TOPLEFT", left + x, 0)
      t:SetWidth(seg)
      t:SetTexCoord(u, u + seg / period, v0, v1)
      t:Show()
      x, u = x + seg, 0
    end
    for i = used + 1, #pool do pool[i]:Hide() end
  end

  local function Place()
    local fw = shown * width
    if fw < 1 then
      fill:Hide(); spark:Hide()
      fw = 0
    else
      fill:SetWidth(fw); fill:Show()
      spark:ClearAllPoints()
      spark:SetPoint("CENTER", fxFrame, "LEFT", fw, 0)
      spark:Show()
    end
    LayTiles(streaks, fillFrame, 0, fw, streakPhase, STREAK_TILE, 0.25, 0.75)
    LayTiles(smoke, bar, fw, width - fw, smokePhase, SMOKE_TILE, 0.3, 0.7)
    return fw
  end

  local function PaintTick(k)
    k.lit:SetAlpha(k.level)
    k.glow:SetAlpha(0.8 * k.level)
  end

  bar:SetScript("OnUpdate", function(_, elapsed)
    if shown ~= target then
      local d = target - shown
      if math.abs(d) < 0.002 then shown = target else shown = shown + d * math.min(1, elapsed * 6) end
    end
    streakPhase = (streakPhase + elapsed * STREAK_SPEED) % STREAK_TILE
    smokePhase  = (smokePhase + elapsed * SMOKE_SPEED) % SMOKE_TILE
    local fw = Place()

    for _, k in ipairs(ticks) do
      if k.level ~= k.target then
        local step = elapsed * 2
        if math.abs(k.target - k.level) <= step then k.level = k.target
        elseif k.target > k.level then k.level = k.level + step else k.level = k.level - step end
        PaintTick(k)
      end
    end

    sheenT = (sheenT + elapsed) % SHEEN_PERIOD
    local s = sheenT / (SHEEN_PERIOD * SHEEN_RUN)
    if s < 1 then s = (s < 0.5) and (2 * s * s) or (1 - (2 - 2 * s) ^ 2 / 2) end   -- ease in-out
    if onSheen then onSheen(s) end
    if fw < 2 or s >= 1 then sheen:Hide() return end
    local x = -SHEEN_W - 20 + s * (fw + 40 + SHEEN_W)
    local l, r = math.max(x, 0), math.min(x + SHEEN_W, fw)
    if r - l < 1 then sheen:Hide() return end
    sheen:ClearAllPoints()
    sheen:SetPoint("TOPLEFT", fillFrame, "TOPLEFT", l, 0)
    sheen:SetWidth(r - l)
    sheen:SetTexCoord((l - x) / SHEEN_W, (r - x) / SHEEN_W, 0, 1)
    sheen:Show()
  end)

  function bar:SetProgress(p, snap)
    target = math.max(0, math.min(1, p or 0))
    if snap then shown = target end
    Place()
  end

  function bar:AddTicks(fractions)
    for _, f in ipairs(fractions) do
      local base = overlay:CreateTexture(nil, "BACKGROUND")
      base:SetTexture(TEX_TICK)
      base:SetTexCoord(0.25, 0.75, 0.125, 0.875)
      base:SetSize(10, height + 3)
      base:SetPoint("TOP", overlay, "TOPLEFT", f * width, 3)
      local lit = overlay:CreateTexture(nil, "ARTWORK")
      lit:SetTexture(TEX_TICK)
      lit:SetTexCoord(0.25, 0.75, 0.125, 0.875)
      lit:SetVertexColor(C.tick[1], C.tick[2], C.tick[3])
      lit:SetAllPoints(base)
      local glow = overlay:CreateTexture(nil, "BORDER")
      glow:SetTexture(TEX_TICK_HL)
      glow:SetTexCoord(0.25, 0.75, 0.125, 0.875)
      glow:SetBlendMode("ADD")
      glow:SetVertexColor(C.tickGlow[1], C.tickGlow[2], C.tickGlow[3])
      glow:SetSize(14, height + 7)
      glow:SetPoint("CENTER", base, "CENTER", 0, 0)
      local k = { lit = lit, glow = glow, level = 0, target = 0 }
      PaintTick(k)
      ticks[#ticks + 1] = k
    end
  end

  function bar:SetTickLit(i, lit, snap)
    local k = ticks[i]
    if not k then return end
    k.target = lit and 1 or 0
    if snap then k.level = k.target end
    PaintTick(k)
  end

  function bar:SetLockFrom(f)
    if not f or f >= 1 then lockShade:Hide() return end
    lockShade:ClearAllPoints()
    lockShade:SetPoint("TOPLEFT", fillFrame, "TOPLEFT", f * width, 0)
    lockShade:SetWidth((1 - f) * width)
    lockShade:Show()
  end

  function bar:OnSheen(fn) onSheen = fn end

  return bar
end
