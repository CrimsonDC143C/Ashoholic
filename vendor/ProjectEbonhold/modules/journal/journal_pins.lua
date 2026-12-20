-- ==============================================================================
-- Boss pins on the dungeon and raid maps (2026-12-09, Adventure Journal).
--
-- Every boss with a spawn shows its portrait on its instance's map, retail style: a round icon in a
-- thin gold ring (the unknown-boss placeholder when the boss has no icon of its own), grey with a small red cross once
-- looted this week (RaidLockout). No tooltip (owner); a click opens the boss in the Adventure
-- Journal. The position is generated with the journal data (journal_data.lua, pin = { floor, x, y }):
-- the map is keyed by its WorldMapArea file (GetMapInfo) and the floor by GetCurrentMapDungeonLevel,
-- minus one when the instance's first level is the terrain map (DungeonUsesTerrainMap), floor 0 = terrain.
-- The world map filter "Show Bosses" switches them off (modules\checkpoint\map_filters.lua).
-- ==============================================================================
ProjectEbonhold = ProjectEbonhold or {}
local J = ProjectEbonhold.Journal
if not J then return end

local JP = {}
ProjectEbonhold.JournalPins = JP

local PIN_SIZE = 34
local K = PIN_SIZE / 31          -- the minimap tracking button's geometry (31 px), scaled
local RING = "Interface\\Minimap\\MiniMap-TrackingBorder"
local DISC = "Interface\\Minimap\\UI-Minimap-Background"
local LOOTED_ICON = "Interface\\RaidFrame\\ReadyCheck-NotReady"

-- [map file] = { boss, ... } of the bosses with a pin
local BY_FILE = {}
for _, inst in ipairs(J.INSTANCES) do
    if inst.file then
        for _, boss in ipairs(inst.bosses) do
            if boss.pin then
                local list = BY_FILE[inst.file]
                if not list then
                    list = {}
                    BY_FILE[inst.file] = list
                end
                list[#list + 1] = boss
            end
        end
    end
end

local pins = {}

local function MakePin(parent)
    local pin = CreateFrame("Button", nil, parent)
    pin:SetSize(PIN_SIZE, PIN_SIZE)
    pin.disc = pin:CreateTexture(nil, "BACKGROUND")
    pin.disc:SetSize(20 * K, 20 * K)
    pin.disc:SetPoint("TOPLEFT", 7 * K, -5 * K)
    pin.disc:SetTexture(DISC)
    pin.icon = pin:CreateTexture(nil, "ARTWORK")
    pin.icon:SetSize(20 * K, 20 * K)
    pin.icon:SetPoint("TOPLEFT", 7 * K, -5 * K)
    pin.ring = pin:CreateTexture(nil, "OVERLAY")
    pin.ring:SetSize(53 * K, 53 * K)
    pin.ring:SetPoint("TOPLEFT", 0, 0)
    pin.ring:SetTexture(RING)
    -- the cross sits on its own child frame: drawn over the ring, whatever the texture order
    pin.cross = CreateFrame("Frame", nil, pin)
    pin.cross:SetAllPoints(pin)
    pin.cross:SetFrameLevel(pin:GetFrameLevel() + 2)
    pin.looted = pin.cross:CreateTexture(nil, "OVERLAY")
    pin.looted:SetSize(13, 13)
    pin.looted:SetPoint("BOTTOMRIGHT", pin.icon, "BOTTOMRIGHT", 4, -4)
    pin.looted:SetTexture(LOOTED_ICON)
    pin.glow = pin:CreateTexture(nil, "HIGHLIGHT")
    pin.glow:SetSize(53 * K, 53 * K)
    pin.glow:SetPoint("TOPLEFT", 0, 0)
    pin.glow:SetTexture(RING)
    pin.glow:SetBlendMode("ADD")
    pin:RegisterForClicks("LeftButtonUp")
    pin:SetScript("OnClick", function(self)
        if not self.boss or J.TryLinkBoss(self.boss) then return end
        if WorldMapFrame and WorldMapFrame:IsShown() then HideUIPanel(WorldMapFrame) end
        J.OpenBoss(self.boss)
    end)
    return pin
end

local function HidePins(from)
    for i = from, #pins do pins[i]:Hide() end
end

-- The floor of journal_data.lua for the level the map shows.
local function CurrentFloor()
    local level = GetCurrentMapDungeonLevel and GetCurrentMapDungeonLevel() or 0
    local terrain = DungeonUsesTerrainMap and DungeonUsesTerrainMap()
    if terrain and terrain ~= 0 then level = level - 1 end
    return math.max(level, 0)
end

function JP.Refresh()
    if not WorldMapDetailFrame or not WorldMapDetailFrame:IsVisible() then
        HidePins(1)
        return
    end
    local filters = ProjectEbonhold.MapFilters
    if filters and not filters.IsShown("bosses") then
        HidePins(1)
        return
    end
    local file = GetMapInfo and GetMapInfo()
    local list = file and BY_FILE[file]
    if not list then
        HidePins(1)
        return
    end
    local floor = CurrentFloor()
    local frame = WorldMapDetailFrame
    local parent = WorldMapButton or frame
    local width, height = frame:GetWidth(), frame:GetHeight()
    local count = 0
    for _, boss in ipairs(list) do
        local p = boss.pin
        if p[1] == floor then
            count = count + 1
            local pin = pins[count]
            if not pin then
                pin = MakePin(parent)
                pin:SetFrameStrata("FULLSCREEN_DIALOG")
                pins[count] = pin
            end
            pin:SetParent(parent)
            pin:SetFrameLevel(frame:GetFrameLevel() + 14)
            pin.cross:SetFrameLevel(pin:GetFrameLevel() + 2)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", frame, "TOPLEFT", p[2] * width, -p[3] * height)
            pin.boss = boss
            J.SetBossIcon(pin.icon, boss)
            if J.IsLooted(boss) then
                pin.icon:SetDesaturated(true)
                pin.icon:SetVertexColor(0.6, 0.6, 0.6)
                pin.ring:SetDesaturated(true)
                pin.looted:Show()
            else
                pin.icon:SetDesaturated(false)
                pin.icon:SetVertexColor(1, 1, 1)
                pin.ring:SetDesaturated(false)
                pin.looted:Hide()
            end
            pin:Show()
        end
    end
    HidePins(count + 1)
end

local events = CreateFrame("Frame")
events:RegisterEvent("WORLD_MAP_UPDATE")
events:SetScript("OnEvent", function() JP.Refresh() end)
if WorldMapDetailFrame then
    WorldMapDetailFrame:HookScript("OnShow", JP.Refresh)
    WorldMapDetailFrame:HookScript("OnHide", function() HidePins(1) end)
end
if ProjectEbonhold.MapFilters then
    ProjectEbonhold.MapFilters.OnChanged(function() JP.Refresh() end)
end
