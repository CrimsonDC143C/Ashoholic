local L, T = ProjectEbonhold.L, ProjectEbonhold.T
-- Spell penetration is a spell damage stat on Ashendor -- character sheet.
--
-- The server turns spell penetration into spell damage against creatures, for the player's
-- own Arcane / Fire / Frost / Nature / Shadow spells (not Holy, not echoes, not pets).
-- Same formula as the server (Player::GetSpellPenetrationDamagePct): 0.1% per point up to
-- 100, half up to 125, a quarter up to 200, nothing past 200.
--
-- It gets its own row, the 7th of the Spell category (character_stats_panel.lua calls
-- ProjectEbonhold.SetSpellPenetrationStat), and leaves the Spell Hit Rating tooltip, where the
-- stock FrameXML put it (tooltip3, "Reduces enemy resistances by X").

if type(GetSpellPenetration) ~= "function" then return end

local PCT_PER_POINT = 0.10
local SOFT_CAP      = 100
local DR_START      = 125
local HARD_CAP      = 200
local SOFT_FACTOR   = 0.50
local DR_FACTOR     = 0.25

local function SpellPenetrationPct(points)
  points = math.min(points or 0, HARD_CAP)
  if points <= 0 then return 0 end
  local effective = math.min(points, SOFT_CAP)
  if points > SOFT_CAP then effective = effective + (math.min(points, DR_START) - SOFT_CAP) * SOFT_FACTOR end
  if points > DR_START then effective = effective + (points - DR_START) * DR_FACTOR end
  return effective * PCT_PER_POINT
end

ProjectEbonhold.SpellPenetrationPct = SpellPenetrationPct

function ProjectEbonhold.SetSpellPenetrationStat(statFrame)
  local name = statFrame:GetName()
  local points = GetSpellPenetration() or 0
  local pct = SpellPenetrationPct(points)

  _G[name .. "Label"]:SetText(format(STAT_FORMAT or "%s:", L["Penetration"]))
  _G[name .. "StatText"]:SetText(HIGHLIGHT_FONT_COLOR_CODE .. string.format("%d (+%.1f%%)", points, pct) .. FONT_COLOR_CODE_CLOSE)

  statFrame.tooltip = HIGHLIGHT_FONT_COLOR_CODE .. T("Spell Penetration {points}", { points = string.format("%d", points) }) .. FONT_COLOR_CODE_CLOSE
  statFrame.tooltip2 = T("Increases the damage of your Arcane, Fire, Frost, Nature and Shadow spells against monsters by {pct}%. Does not apply to Holy spells, echoes or pets.",
    { pct = string.format("%.2f", pct) })
  statFrame.tooltip3 = L["Each point gives 0.1% up to 100 points (+10%), half as much up to 125, a quarter as much up to 200, and nothing past 200 (+13.1% at most)."]
  statFrame.capRows = nil
  statFrame.capHeader = nil
  statFrame:Show()
end

-- The Spell Hit Rating tooltip no longer talks about penetration: it has its own row now.
if type(PaperDollFrame_SetRating) == "function" then
  hooksecurefunc("PaperDollFrame_SetRating", function(statFrame, ratingIndex)
    if statFrame and ratingIndex == (CR_HIT_SPELL or 8) then
      statFrame.tooltip3 = nil
    end
  end)
end
