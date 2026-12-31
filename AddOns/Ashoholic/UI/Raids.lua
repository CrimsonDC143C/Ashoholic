--[[
    UI/Raids.lua - the Raids & Dungeons tab.

    Left: the watched-encounter matrix. One row per watched boss and one
    column per character of the visible accounts. Raid cells show the saved
    weekly loot status. Dungeon headers can show an observed Normal dungeon
    save; live dungeon boss deaths are shown only for the current character.

    Right: the tracking selection tree (category > expansion > instance >
    boss). The choices are saved through Data as the encounter watchlist.

    Everything shown comes from UI.model and the encounter helpers in
    UI/Model.lua; this file never reads game data or saved variables.

    Memory: matrix rows, header cells and selection rows are pooled and
    reused on every refresh. Cell tooltips need no frames of their own: a
    row works out which character column the mouse is over.
]]

local addonName = ...
local addon = _G[addonName]
local Text = addon.Locale.Text
local UI, Data = addon.UI, addon.Data
local state = UI.state
-- Theme.lua changes the fields of this table in place when settings load.
local view = UI.raidView

local GOLD, MUTED, BORDER = UI.GOLD, UI.MUTED, UI.BORDER
local STYLE = UI.STYLE
local PAGE_HEIGHT, CONTENT_WIDTH = UI.PAGE_HEIGHT, UI.CONTENT_WIDTH

-- Layout from the approved preview.
local MATRIX_FIRST = 210                    -- x of the first character column
local MATRIX_HEIGHT = PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM - 151
local PICKER_WIDTH = 332
local PICKER_X = CONTENT_WIDTH - PICKER_WIDTH
local PICKER_HEIGHT = PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM - 190
local PICKER_ROW_WIDTH = PICKER_WIDTH - UI.SCROLLBAR_WIDTH
local MATRIX_WITH_PICKER = PICKER_X - 24 - UI.SCROLLBAR_WIDTH
local raidSearchBox, raidPage

function UI.OpenEncounterSearch(query)
    UI.ShowTab("Raids")
    view.showPicker = true
    if raidSearchBox then
        raidSearchBox:SetText(query or "")
        if raidPage and raidPage.Refresh then raidPage.Refresh() end
        raidSearchBox:SetFocus()
    end
end

-- Cell text for every status (see UI.RaidStatus), in the two styles that
-- Settings > Icons offers. Dungeon cells use text in both styles.
-- These are built when a page is drawn, not when the file loads: the saved
-- language is activated only after every file has loaded, so load-time text
-- would always be English. The tables are cached until the language changes.
local statusTextLocale, STATUS_TEXT, COMPACT_STATUS_TEXT
local function StatusTexts()
    local locale = addon.Locale.Active()
    if statusTextLocale ~= locale then
        statusTextLocale = locale
        local tracked = "|cff6edbc7" .. Text("raidStatusTracked") .. "|r"
        local slayed = "|cffff6060" .. Text("raidStatusSlayed") .. "|r"
        local lastSeenDead = UI.DIM .. Text("raidStatusLastSeenDead") .. "|r"
        STATUS_TEXT = {
            words = {
                Tracked = tracked,
                Slayed = slayed,
                LastSeenDead = lastSeenDead,
                Unknown = UI.DIM .. Text("raidStatusUnknown") .. "|r",
                Looted = UI.DIM .. Text("raidStatusLooted") .. "|r",
                Available = UI.GREEN .. Text("raidStatusAvailable") .. "|r",
            },
            icons = {
                Tracked = tracked,
                Slayed = slayed,
                LastSeenDead = lastSeenDead,
                Unknown = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t",
                Looted = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14|t",
                Available = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t",
            },
        }
        COMPACT_STATUS_TEXT = {
            Tracked = tracked,
            Slayed = slayed,
            LastSeenDead = lastSeenDead,
            Unknown = UI.DIM .. "?|r",
            Looted = UI.DIM .. Text("raidStatusLooted") .. "|r",
            Available = UI.GREEN .. Text("raidStatusAvailable") .. "|r",
        }
    end
    return STATUS_TEXT, COMPACT_STATUS_TEXT
end
local STATUS_LABELS = {
    Tracked = "raidStatusTracked", Slayed = "raidStatusSlayed",
    LastSeenDead = "raidStatusLastSeenDead",
    Unknown = "raidStatusUnknown", Looted = "raidStatusLooted",
    Available = "raidStatusAvailable", Cleared = "raidStatusCleared",
    Saved = "raidStatusSaved", ["Not saved"] = "raidStatusNotSaved",
}
local function StatusLabel(status)
    local key = STATUS_LABELS[status]
    return key and Text(key) or status
end
local FILTER_LABELS = { Both = "raidFilterBoth", Raids = "raidFilterRaids", Dungeons = "raidFilterDungeons" }
local function FilterLabel(filter)
    local key = FILTER_LABELS[filter]
    return key and Text(key) or filter
end

-- The catalogue's item level is for Normal difficulty.
local function RaidMetadata(instance)
    if instance.kind == "Raids" and instance.ilvl then
        return "ilvl " .. instance.ilvl
    end
end

local SORT_LABELS = { "sortNameValue", "sortItemLevel", "sortItemLevel" }
local SORT_DESCRIPTIONS = { "sortNameValue", "sortHighToLow", "sortLowToHigh" }
local CATALOG_LABELS = {
    Raids = "catalogRaids", Dungeons = "catalogDungeons",
    ["Wrath of the Lich King"] = "expansionWotlk",
    ["The Burning Crusade"] = "expansionTbc", Vanilla = "expansionVanilla",
}

local function CatalogLabel(name)
    local key = CATALOG_LABELS[name]
    return key and Text(key) or name
end

-- How many bosses of a catalogue group are on the watchlist.
local function WatchedCount(node, watched)
    local count = 0
    for _, boss in ipairs(node.bosses) do
        if watched[boss.key] then
            count = count + 1
        end
    end
    return count
end

-- Tooltip for one matrix cell: one character and one boss.
local EncounterStatus
local function CellTip(character, boss, instance, widget)
    local source, now = character.source, time()
    local status, endsAt = EncounterStatus(character, instance, boss, now)
    UI.TipTitle(widget and boss.name or character.name .. " - " .. boss.name)
    if status == "Tracked" then
        if not widget then UI.TipLine(Text("raidTipNoLiveDeath")) end
    elseif status == "Slayed" then
        UI.TipLine(Text("raidTipLiveDeath"))
        UI.TipLine(Text("raidTipTemporary"))
    elseif status == "LastSeenDead" then
        UI.TipLine(Text("raidTipLastSeenDead", { time = date("%H:%M:%S", endsAt) }))
        UI.TipLine(Text("raidTipHistoricalDeath"))
        UI.TipLine(Text("raidTipSessionHistory"))
    elseif status == "Unknown" then
        UI.TipLine(Text("raidTipNoRaidUpdate"))
        UI.TipLine(Text("raidTipLoginRaidInfo"))
    else
        if status == "Looted" then
            UI.TipLine(Text("raidTipLootLockEnds"), UI.RemainingTime(endsAt - now))
            UI.TipLine(Text("raidTipLootedNoPrevent"))
        else
            UI.TipLine(Text(endsAt and "raidTipLockExpired" or "raidTipNoLockReported"))
            UI.TipLine(Text("raidTipAvailableNoGuarantee"))
        end
        UI.TipLine(Text("raidTipLastReceived"), UI.FormatLastSeen(source.raids.updatedAt), MUTED)
    end
    UI.TipLine(Text((status == "Slayed" or status == "Tracked" or status == "LastSeenDead")
        and "raidTooltipStatus" or "raidTooltipSavedStatus"), StatusLabel(status))
    if widget then UI.TipLine(Text("raidTipOpenJournal")) end
end

-- Map.dbc names can differ from the catalogue's familiar display names.
local DUNGEON_SERVER_NAMES = {
    ["The Deadmines"] = "Deadmines",
    ["The Stockade"] = "Stormwind Stockade",
    ["Sunken Temple"] = "The Temple of Atal'Hakkar",
    ["The Black Morass"] = "Opening of the Dark Portal",
    ["The Escape From Durnholde"] = "Old Hillsbrad Foothills",
    ["Magisters' Terrace"] = "Magister's Terrace",
    ["The Violet Hold"] = "Violet Hold",
    ["Hellfire Ramparts"] = "Hellfire Citadel: Ramparts",
    ["The Blood Furnace"] = "Hellfire Citadel: The Blood Furnace",
    ["The Shattered Halls"] = "Hellfire Citadel: The Shattered Halls",
    ["The Slave Pens"] = "Coilfang: The Slave Pens",
    ["The Underbog"] = "Coilfang: The Underbog",
    ["The Steamvault"] = "Coilfang: The Steamvault",
    ["Auchenai Crypts"] = "Auchindoun: Auchenai Crypts",
    ["Mana-Tombs"] = "Auchindoun: Mana-Tombs",
    ["Sethekk Halls"] = "Auchindoun: Sethekk Halls",
    ["Shadow Labyrinth"] = "Auchindoun: Shadow Labyrinth",
    ["The Arcatraz"] = "Tempest Keep: The Arcatraz",
    ["The Botanica"] = "Tempest Keep: The Botanica",
    ["The Mechanar"] = "Tempest Keep: The Mechanar",
    ["Upper Blackrock Spire"] = "Blackrock Spire",
}
local DUNGEON_DISPLAY_NAMES = {}
for display, server in pairs(DUNGEON_SERVER_NAMES) do DUNGEON_DISPLAY_NAMES[server] = display end

-- The companion's raid catalogue and the client may use different map names.
local RAID_SERVER_NAMES = {
    ["Serpentshrine Cavern"] = "Coilfang: Serpentshrine Cavern",
}

local function HasLiveDungeonRoster(instance)
    if instance.kind ~= "Dungeons" then return false end
    local name, zone = Data.GetLiveDungeonName()
    local alias = DUNGEON_SERVER_NAMES[instance.name]
    return name ~= nil and zone ~= nil and (name == instance.name or name == alias)
        and (zone == instance.name or zone == alias)
end

EncounterStatus = function(character, instance, boss, now)
    if boss.id then return UI.RaidStatus(character.source, boss.id, now) end
    if character.isPlayer and instance and instance.kind == "Dungeons" then
        local matches = 0
        for _, candidate in ipairs(instance.bosses) do
            if candidate.name == boss.name then matches = matches + 1 end
        end
        if matches ~= 1 then return "Tracked" end
        -- A fresh live roster always wins, including alive or absent bosses.
        if HasLiveDungeonRoster(instance) then
            return Data.IsLiveDungeonBossSlayed(boss.name) and "Slayed" or "Tracked"
        end
        local lastSeen = Data.GetDungeonBossLastSeen(instance.name, boss.name, DUNGEON_SERVER_NAMES[instance.name])
        if lastSeen then return "LastSeenDead", lastSeen end
    end
    return "Tracked"
end

-- Conflicting matches remain unknown rather than guessing.
local function DungeonObservation(character, instance)
    local snapshot = character.source.dungeons
    if not snapshot then return nil end
    local match, alias = nil, DUNGEON_SERVER_NAMES[instance.name]
    for _, entry in ipairs(snapshot.entries) do
        if entry.name == instance.name or (alias and entry.name == alias) then
            if match then return nil end
            match = entry
        end
    end
    return match
end

local function DungeonEntrySummary(entry)
    if not entry then return "Unknown" end
    if entry.cleared then return "Cleared" end
    if entry.total > 0 then return entry.dead .. "/" .. entry.total end
    return "Saved"
end

-- Every dungeon name a save can be recognised by: catalogue and server names.
local knownDungeonNames
local function KnownDungeonNames()
    if knownDungeonNames then return knownDungeonNames end
    knownDungeonNames = {}
    for _, category in ipairs(UI.EncounterCatalog()) do
        if category.key == "Dungeons" then
            for _, group in ipairs(category.children) do
                for _, instance in ipairs(group.children) do
                    knownDungeonNames[instance.name] = true
                    local alias = DUNGEON_SERVER_NAMES[instance.name]
                    if alias then knownDungeonNames[alias] = true end
                end
            end
        end
    end
    return knownDungeonNames
end

local function DungeonSummary(character, instance)
    local snapshot = character.source.dungeons
    if not snapshot then return "Unknown" end
    -- The reply lists only saved dungeons. One that is missing is not saved,
    -- unless an unrecognised name in the list could be this very dungeon.
    local alias, listed, unrecognised = DUNGEON_SERVER_NAMES[instance.name], false, false
    for _, entry in ipairs(snapshot.entries) do
        if entry.name == instance.name or (alias and entry.name == alias) then
            listed = true
        elseif not entry.name or not KnownDungeonNames()[entry.name] then
            unrecognised = true
        end
    end
    if not listed and not unrecognised then return "Not saved" end
    return DungeonEntrySummary(DungeonObservation(character, instance))
end

local function DungeonSummaryTip(character, instance, widget)
    UI.TipTitle(widget and instance.name or character.name .. " - " .. instance.name)
    local status = DungeonSummary(character, instance)
    UI.TipLine(Text("raidTipNormalDungeon"), StatusLabel(status))
    UI.TipLine(Text("raidTipLastReceived"), UI.FormatLastSeen(character.source.dungeons
        and character.source.dungeons.updatedAt), MUTED)
    if status == "Not saved" then
        UI.TipLine(Text("raidTipNoSavedDungeon"))
    end
    UI.TipLine(Text("raidTipDungeonReset"))
    UI.TipLine(Text("raidTipLiveDungeonKills"))
end

local function DungeonHourExpiries(snapshot, now)
    local expiries = {}
    if not snapshot then return expiries end
    for _, entry in ipairs(snapshot.entries) do
        if entry.endsAt > now then
            expiries[#expiries + 1] = entry.endsAt
        end
    end
    table.sort(expiries)
    return expiries
end

local function DungeonHourValues(snapshot, now)
    if not snapshot then return nil, nil end
    local expiries = DungeonHourExpiries(snapshot, now)
    return #expiries, expiries[1]
end

local function DungeonHourSummary(account, now)
    local snapshot = account.source.dungeonHour
    if not snapshot then return Text("dungeonCountUnknown") end
    local count = DungeonHourValues(snapshot, now)
    return Text("dungeonCountSummary", { count = count, cap = snapshot.cap })
end

-- This separate screen widget always uses the current account, even if the
-- dashboard is closed or that account is hidden from the roster.
local counterFrame
local function CurrentDungeonInfo()
    for _, account in ipairs(UI.model.accounts) do
        if account.isCurrent then
            for _, character in ipairs(account.characters) do
                if character.isPlayer then
                    return account.source.dungeonHour, character.source.dungeons, character
                end
            end
            return account.source.dungeonHour, nil
        end
    end
end

function UI.RefreshDungeonCounter()
    if not counterFrame or not counterFrame:IsShown() then return end
    local snapshot, saved = CurrentDungeonInfo()
    local now = time()
    local expiries = DungeonHourExpiries(snapshot, now)
    local count = #expiries
    counterFrame.count:SetText(snapshot and Text("dungeonsCount", { count = count, cap = snapshot.cap })
        or Text("dungeonsUnknown"))
    local timers = {}
    for index = 1, math.min(3, #expiries) do
        timers[#timers + 1] = UI.RemainingTime(expiries[index] - now)
    end
    counterFrame.nextSlot:SetText(#timers > 0 and (Text("nextSlots") .. " " .. table.concat(timers, ", "))
        or Text("nextSlotsUnknown"))
    UI.FitFooter(counterFrame.count, 15)
    UI.FitFooter(counterFrame.nextSlot, 13)
    local entries = saved and saved.entries
    local rowCount = not view.dungeonCounter.compact and (entries and math.max(1, #entries) or 1) or 0
    counterFrame.compact.text:SetText(view.dungeonCounter.compact and "+" or "-")
    for index = 1, rowCount do
        local row = counterFrame.bossRows[index]
        if not row then
            row = UI.Label(counterFrame, "", 8, 42 + (index - 1) * 17, 264, 10, UI.TEXT)
            counterFrame.bossRows[index] = row
        end
        local entry = entries and entries[index]
        if entry then
            local name = entry.name and (DUNGEON_DISPLAY_NAMES[entry.name] or entry.name) or Text("unknownDungeon")
            row:SetText(name .. " - " .. StatusLabel(DungeonEntrySummary(entry)))
        else
            row:SetText(saved and Text("none") or Text("unknown"))
        end
        UI.FitFooter(row, 14)
        row:Show()
    end
    for index = rowCount + 1, #counterFrame.bossRows do counterFrame.bossRows[index]:Hide() end
    counterFrame:SetHeight(47 + rowCount * 17)
    UI.RefreshTip(counterFrame)
end

function UI.StartDungeonCounter()
    if counterFrame then return end
    local counter = view.dungeonCounter
    local frame = CreateFrame("Button", "AshoholicDungeonCounter", UIParent)
    counterFrame = frame
    frame:SetSize(280, 64)
    frame:SetPoint("CENTER", UIParent, "CENTER", counter.x or 0, counter.y or 150)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForClicks("RightButtonUp")
    frame:RegisterForDrag("LeftButton")
    frame:SetBackdrop(UI.Backdrop())
    UI.surfaces[frame] = UI.PANEL
    UI.widgetSurfaces[frame] = "dungeonWidgetOpacity"
    UI.PaintSurface(frame)
    frame.count = UI.Label(frame, "", 8, 5, 230, 12, UI.TEXT)
    frame.nextSlot = UI.Label(frame, "", 8, 24, 264, 10, MUTED)
    frame.bossRows = {}
    frame.compact = UI.Button(frame, "-", 251, 3, 24, 20, function()
        counter.compact = not counter.compact
        UI.RefreshDungeonCounter()
        UI.SaveSettings()
    end)
    frame.compact.text:ClearAllPoints()
    frame.compact.text:SetPoint("CENTER", frame.compact, "CENTER", 0, 0)
    frame.compact.text:SetWidth(14)
    frame.compact.text:SetJustifyH("CENTER")
    UI.Tip(frame.compact, Text("raidCompactDungeonWidget"), Text("raidCompactDungeonWidgetTip"))
    UI.NoWrap(frame.count)
    UI.NoWrap(frame.nextSlot)
    UI.TipProvider(frame, function()
        local snapshot, saved = CurrentDungeonInfo()
        UI.TipTitle(Text("raidTipDungeonsThisHour"))
        local now = time()
        local expiries = DungeonHourExpiries(snapshot, now)
        for index, expires in ipairs(expiries) do
            UI.TipLine(Text("raidTipSlot", { index = index }), UI.RemainingTime(expires - now))
        end
        if snapshot and #expiries == 0 then UI.TipLine(Text("raidTipNoObservedSlots")) end
        UI.TipLine(Text("raidTipHourlyCountReceived"), UI.FormatLastSeen(snapshot and snapshot.updatedAt))
        UI.TipLine(Text("raidTipDungeonSavesReceived"), UI.FormatLastSeen(saved and saved.updatedAt))
        UI.TipLine(Text("raidTipLastObserved"))
        UI.TipLine(Text("raidTipDungeonUpdatesRequested"))
        UI.TipLine(Text("raidTipRaidInfoUpdate"))
        UI.TipLine(Text(counter.locked and "raidUnlockWidgetTip" or "raidMoveLockWidgetTip"))
    end, "ANCHOR_CURSOR")
    frame:SetScript("OnClick", function(_, button)
        if button ~= "RightButton" then return end
        counter.locked = not counter.locked
        UI.SaveSettings()
        UI.RefreshTip(frame)
    end)
    frame:SetScript("OnDragStart", function(self)
        if counter.locked then return end
        self.dragging = true
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        if not self.dragging then return end
        self.dragging = nil
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local parentX, parentY = UIParent:GetCenter()
        if not x or not y or not parentX or not parentY then
            error("Ashoholic could not save the dungeon counter position.")
        end
        counter.x, counter.y = x - parentX, y - parentY
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "CENTER", counter.x, counter.y)
        UI.SaveSettings()
    end)
    local elapsed = 0
    frame:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 1 then return end
        elapsed = 0
        UI.RefreshDungeonCounter()
    end)
    if counter.shown then frame:Show() else frame:Hide() end
    UI.RefreshDungeonCounter()
end

-- Summaries cover the whole raid, not just the bosses on the watchlist.
local function RaidSummary(character, instance, now)
    if not character.source.raids then
        return "Unknown"
    end
    local looted = 0
    for _, boss in ipairs(instance.bosses) do
        if UI.RaidStatus(character.source, boss.id, now) == "Looted" then
            looted = looted + 1
        end
    end
    return looted .. "/" .. #instance.bosses
end

local function RaidSummaryTip(character, instance, widget)
    local now = time()
    UI.TipTitle(widget and instance.name or character.name .. " - " .. instance.name)
    UI.TipLine(Text("raidTipLootedSummary"), StatusLabel(RaidSummary(character, instance, now)))
    for _, boss in ipairs(instance.bosses) do
        local status = UI.RaidStatus(character.source, boss.id, now)
        UI.TipLine(boss.name, StatusLabel(status))
    end
    UI.TipLine(Text("raidTipLastReceived"),
        UI.FormatLastSeen(character.source.raids and character.source.raids.updatedAt), MUTED)
end

-- Match the existing raid headers: include every boss in each watched raid.
local function ExpansionSummary(character, group, watched, now)
    if not character.source.raids then return "Unknown" end
    local looted, total = 0, 0
    for _, instance in ipairs(group.children) do
        if WatchedCount(instance, watched) > 0 then
            for _, boss in ipairs(instance.bosses) do
                total = total + 1
                if UI.RaidStatus(character.source, boss.id, now) == "Looted" then looted = looted + 1 end
            end
        end
    end
    return looted .. "/" .. total
end

-------------------------------------------------------------------------------
-- Floating watchlist: the same encounter statuses, for the current character.
-------------------------------------------------------------------------------

local trackerFrame
local WAYSTONE_BUTTON_WIDTH = 18

local function OpenEncounterJournal(instance, boss)
    if not UI.OpenEncounterJournal(instance, boss, DUNGEON_SERVER_NAMES[instance.name]) then
        print("|cffffca63Ashoholic:|r " .. Text("raidJournalUnavailable", { boss = boss.name }))
    end
end

local function TrackerClipRows()
    if not trackerFrame then return end
    local top = trackerFrame.scroll:GetVerticalScroll()
    local bottom = top + trackerFrame.scroll:GetHeight()
    for _, row in ipairs(trackerFrame.rows) do
        if row:IsShown() then
            UI.ClipScrollMouse(row, row.offset, row:GetHeight(), top, bottom)
            if row.waystone and row.waystone:IsShown() then
                UI.ClipScrollMouse(row.waystone, row.offset, row:GetHeight(), top, bottom)
            end
        end
    end
end

local function CreateWaystoneButton(row)
    local button = CreateFrame("Button", nil, row)
    button:SetPoint("RIGHT", row, "RIGHT", -3, 0)
    button:SetWidth(WAYSTONE_BUTTON_WIDTH)
    button:RegisterForClicks("LeftButtonUp")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("CENTER")
    button.icon:SetSize(16, 16)
    button.icon:SetTexture("Interface\\Minimap\\Tracking\\FlightMaster")
    button:EnableMouseWheel(true)
    button:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(trackerFrame.scroll, delta) end)
    button:SetScript("OnClick", function(self)
        if not self.unlocked then return end
        if not UI.TravelToEncounterWaystone(row.instance) then
            print("|cffffca63Ashoholic:|r " .. self.destination .. ": " .. Text("loadoutUnavailable"))
            UI.RefreshEncounterTracker()
        end
    end)
    UI.TipProvider(button, function(self)
        UI.TipTitle(self.destination)
        UI.TipLine(Text(self.unlocked and "raidTipTravelWaystone" or "raidTipWaystoneUndiscovered"))
    end, "ANCHOR_CURSOR")
    button:SetScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    return button
end

function UI.RefreshEncounterTracker()
    if not trackerFrame or not trackerFrame:IsShown() then return end
    local tracker = view.encounterTracker
    local _, _, character = CurrentDungeonInfo()
    local catalog, watched = UI.EncounterCatalog(), UI.Watchlist()
    local instanceName, instanceType = Data.GetCurrentInstance()
    local focusing = tracker.focusInstance and instanceName ~= nil
    local focusKey = focusing and (instanceType .. ":" .. instanceName) or nil
    if trackerFrame.focusKey ~= focusKey then
        trackerFrame.focusKey, trackerFrame.focusCollapsed = focusKey, {}
    end
    trackerFrame.focusActive = focusing
    local focusInstance
    if focusing and catalog then
        for _, category in ipairs(catalog) do
            if (instanceType == "raid" and category.key == "Raids")
                or (instanceType == "party" and category.key == "Dungeons") then
                for _, group in ipairs(category.children) do
                    for _, instance in ipairs(group.children) do
                        local aliases = instanceType == "raid" and RAID_SERVER_NAMES or DUNGEON_SERVER_NAMES
                        if instance.name == instanceName or aliases[instance.name] == instanceName then
                            if focusInstance then
                                focusInstance = false
                                break
                            end
                            focusInstance = instance
                        end
                    end
                    if focusInstance == false then break end
                end
            end
        end
    end
    local now, count = time(), 0
    local rowHeight = tracker.compact and 20 or 24
    local rowStep = rowHeight + 1
    local textTop = tracker.compact and 3 or 6
    local scrollWidth = trackerFrame:GetWidth() - 28
    trackerFrame.scroll:SetWidth(scrollWidth)
    trackerFrame.body:SetWidth(scrollWidth)
    trackerFrame.empty:SetWidth(scrollWidth - 10)
    trackerFrame.heading:SetWidth(math.max(1, trackerFrame:GetWidth() - 192))
    UI.FitFooter(trackerFrame.heading, 14)
    trackerFrame.compact.text:SetText(tracker.compact and "+" or "-")
    UI.Paint(trackerFrame.focus.text, tracker.focusInstance and GOLD or MUTED)

    local function AddRow(text, depth, status, category, instance, boss, group)
        count = count + 1
        local row = trackerFrame.rows[count]
        if not row then
            row = UI.Button(trackerFrame.body, "", 0, 0, 248, 24, function(self)
                if self.boss then
                    OpenEncounterJournal(self.instance, self.boss)
                    return
                end
                local settings = view.encounterTracker
                local node = self.category or self.group
                if trackerFrame.focusActive and (node or (self.instance and not self.boss)) then
                    local key = node and node.key or self.instance.key
                    trackerFrame.focusCollapsed[key] = not trackerFrame.focusCollapsed[key] or nil
                elseif node then
                    local key = node.key
                    settings.collapsed[key] = not settings.collapsed[key] or nil
                elseif self.instance and not self.boss then
                    local key = self.instance.key
                    settings.expanded[key] = not settings.expanded[key] or nil
                else
                    return
                end
                UI.SaveSettings()
                UI.RefreshEncounterTracker()
            end)
            row.status = UI.Label(row, "", 157, 6, 86, 10, UI.TEXT)
            UI.NoWrap(row.status)
            row:EnableMouseWheel(true)
            row:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(trackerFrame.scroll, delta) end)
            UI.TipProvider(row, function(self)
                local _, _, player = CurrentDungeonInfo()
                if not player then
                    UI.TipTitle(self.title)
                    UI.TipLine(Text("raidTipCurrentCharacterUnavailable"))
                    if self.boss then UI.TipLine(Text("raidTipOpenJournal")) end
                elseif self.boss then
                    CellTip(player, self.boss, self.instance, true)
                elseif self.instance then
                    if self.instance.kind == "Raids" then RaidSummaryTip(player, self.instance, true)
                    else DungeonSummaryTip(player, self.instance, true) end
                    UI.TipLine(Text("raidTipClickExpandCollapse"))
                else
                    UI.TipTitle(self.title)
                    UI.TipLine(Text("raidTipClickExpandCollapse"))
                end
            end, "ANCHOR_CURSOR")
            trackerFrame.rows[count] = row
        end
        row.offset = (count - 1) * rowStep
        row.category, row.instance, row.boss, row.group = category, instance, boss, group
        row.title = boss and boss.name or instance and instance.name
            or group and CatalogLabel(group.name) or CatalogLabel(category.name)
        local destination, unlocked
        if instance and not boss then
            destination, unlocked = UI.GetEncounterWaystone(instance)
        end
        if destination then
            row.waystone = row.waystone or CreateWaystoneButton(row)
            local button = row.waystone
            button.destination, button.unlocked = destination, unlocked
            button:SetHeight(rowHeight)
            button.icon:SetDesaturated(not unlocked)
            button.icon:SetAlpha(unlocked and 1 or 0.45)
            button:Show()
        elseif row.waystone then
            row.waystone.destination, row.waystone.unlocked = nil, nil
            row.waystone:Hide()
        end
        local rowWidth = trackerFrame.scroll:GetWidth() - 8
        local statusX = rowWidth - 91
        row:SetSize(rowWidth, rowHeight)
        row.status:ClearAllPoints()
        row.status:SetPoint("TOPLEFT", statusX, -textTop)
        row.status:SetWidth(destination and 86 - WAYSTONE_BUTTON_WIDTH or 86)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -row.offset)
        row.text:ClearAllPoints()
        row.text:SetPoint("TOPLEFT", 7 + depth * 12, -textTop)
        row.text:SetWidth(statusX - 12 - depth * 12)
        row.text:SetText(text)
        UI.FitFooter(row.text, 14)
        row.status:SetText(status or "")
        UI.FitFooter(row.status, 14)
        row:Show()
        UI.RefreshTip(row)
        if destination then UI.RefreshTip(row.waystone) end
    end

    if catalog and character then
        local function Included(instance)
            return focusing and instance == focusInstance or not focusing and WatchedCount(instance, watched) > 0
        end
        local function AddInstances(instances, depth)
            table.sort(instances, function(a, b)
                if a.name ~= b.name then return a.name < b.name end
                return a.key < b.key
            end)
            for _, instance in ipairs(instances) do
                -- A complete live roster limits focus to this wing, without editing the watchlist.
                local liveFocus = focusing and HasLiveDungeonRoster(instance)
                local expanded = focusing and not trackerFrame.focusCollapsed[instance.key]
                    or not focusing and tracker.expanded[instance.key]
                local summary = instance.kind == "Raids" and RaidSummary(character, instance, now)
                    or DungeonSummary(character, instance)
                if tracker.compact and summary == "Unknown" then
                    summary = "?"
                elseif summary == "Not saved" then
                    summary = UI.GREEN .. StatusLabel(summary) .. "|r"
                else
                    summary = StatusLabel(summary)
                end
                AddRow((expanded and "- " or "+ ") .. instance.name, depth, summary, nil, instance)
                if expanded then
                    for _, boss in ipairs(instance.bosses) do
                        if (focusing and (not liveFocus or Data.IsLiveDungeonBossObserved(boss.name)))
                            or (not focusing and watched[boss.key]) then
                            local status = EncounterStatus(character, instance, boss, now)
                            local texts = tracker.compact and state.statusStyle ~= "icons"
                                and select(2, StatusTexts()) or (StatusTexts()[state.statusStyle] or StatusTexts().words)
                            AddRow(boss.name, depth + 1, texts[status], nil, instance, boss)
                        end
                    end
                end
            end
        end
        for _, category in ipairs(catalog) do
            if focusing or tracker.filter == "Both" or tracker.filter == category.key then
                local groups, all = {}, {}
                for _, group in ipairs(category.children) do
                    local instances = {}
                    for _, instance in ipairs(group.children) do
                        if Included(instance) then
                            instances[#instances + 1] = instance
                            all[#all + 1] = instance
                        end
                    end
                    if #instances > 0 then groups[#groups + 1] = { node = group, instances = instances } end
                end
                if #all > 0 then
                    local closed = focusing and trackerFrame.focusCollapsed[category.key]
                        or not focusing and tracker.collapsed[category.key]
                    AddRow((closed and "+ " or "- ") .. CatalogLabel(category.name), 0, nil, category)
                    if not closed then
                        if view.groupByExpansion then
                            for _, entry in ipairs(groups) do
                                local group = entry.node
                                local groupClosed = focusing and trackerFrame.focusCollapsed[group.key]
                                    or not focusing and tracker.collapsed[group.key]
                                AddRow((groupClosed and "+ " or "- ") .. CatalogLabel(group.name), 1, nil, nil, nil, nil, group)
                                if not groupClosed then AddInstances(entry.instances, 2) end
                            end
                        else
                            AddInstances(all, 1)
                        end
                    end
                end
            end
        end
    end
    for index = count + 1, #trackerFrame.rows do trackerFrame.rows[index]:Hide() end
    local empty = not catalog and Text("raidEmptyCatalogue")
        or not character and Text("raidEmptyCharacter")
        or focusing and Text("raidEmptyCatalogueMatch", { instance = instanceName })
        or Text("raidEmptyNoTrackedEncounters")
    trackerFrame.empty:SetText(empty)
    UI.SetVisible(trackerFrame.empty, count == 0)
    trackerFrame.filter.text:SetText(FilterLabel(tracker.filter))
    local contentHeight = math.max(rowStep, count * rowStep)
    local viewportHeight = tracker.height and math.max(25, tracker.height - 46)
        or math.max(25, math.min(250, contentHeight))
    if trackerFrame.scroll:GetHeight() ~= viewportHeight then trackerFrame.scroll:SetHeight(viewportHeight) end
    if trackerFrame.body:GetHeight() ~= contentHeight then trackerFrame.body:SetHeight(contentHeight) end
    trackerFrame:SetHeight(38 + viewportHeight + 8)
    if trackerFrame.legacyCenter then
        -- Old positions described the center of the fully rendered widget.
        -- Convert only after its content determines its original height.
        tracker.x = trackerFrame.legacyCenter.x - trackerFrame:GetWidth() / 2
        tracker.y = trackerFrame.legacyCenter.y + trackerFrame:GetHeight() / 2
        tracker.anchor, trackerFrame.legacyCenter = "TOPLEFT", nil
        trackerFrame:ClearAllPoints()
        trackerFrame:SetPoint("TOPLEFT", UIParent, "CENTER", tracker.x, tracker.y)
    end
    UI.ClampScroll(trackerFrame.scroll, contentHeight, viewportHeight)
    TrackerClipRows()
end

function UI.StartEncounterTracker()
    if trackerFrame then return end
    local tracker = view.encounterTracker
    local frame = CreateFrame("Button", "AshoholicEncounterTracker", UIParent)
    trackerFrame = frame
    frame:SetSize(tracker.width or 284, tracker.height or 71)
    local x, y = tracker.x or 300, tracker.y or 150
    if tracker.anchor ~= "TOPLEFT" then
        frame.legacyCenter = { x = x, y = y }
        frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
    else
        frame:SetPoint("TOPLEFT", UIParent, "CENTER", x, y)
    end
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetMinResize(220, 71)
    frame:SetMaxResize(700, 900)
    frame:EnableMouse(true)
    frame:RegisterForClicks("RightButtonUp")
    frame:RegisterForDrag("LeftButton")
    frame:SetBackdrop(UI.Backdrop())
    UI.surfaces[frame], UI.widgetSurfaces[frame] = UI.PANEL, "encounterTrackerOpacity"
    UI.PaintSurface(frame)
    frame.heading = UI.Label(frame, Text("raidEncounterHeading"), 8, 10, 100, 11, GOLD)
    frame.filter = UI.Button(frame, FilterLabel(tracker.filter), 0, 0, 80, 20, function()
        tracker.filter = tracker.filter == "Both" and "Raids"
            or tracker.filter == "Raids" and "Dungeons" or "Both"
        UI.SaveSettings()
        UI.RefreshEncounterTracker()
    end)
    frame.filter.text:ClearAllPoints()
    frame.filter.text:SetPoint("LEFT", frame.filter, "LEFT", 9, 0)
    UI.Tip(frame.filter, Text("raidEncounterFilter"), Text("raidEncounterFilterTip"))
    frame.compact = UI.Button(frame, "-", 0, 0, 24, 20, function()
        tracker.compact = not tracker.compact
        UI.RefreshEncounterTracker()
        UI.SaveSettings()
    end)
    frame.compact:ClearAllPoints()
    frame.compact:SetPoint("TOPRIGHT", -32, -4)
    frame.focus = UI.Button(frame, "I", 0, 0, 24, 20, function()
        tracker.focusInstance = not tracker.focusInstance
        UI.SaveSettings()
        UI.RefreshEncounterTracker()
        UI.RefreshTip(frame.focus)
    end)
    frame.focus:ClearAllPoints()
    frame.focus:SetPoint("RIGHT", frame.compact, "LEFT", -5, 0)
    frame.focus.text:ClearAllPoints()
    frame.focus.text:SetPoint("CENTER", frame.focus, "CENTER", 0, 0)
    frame.focus.text:SetWidth(14)
    frame.focus.text:SetJustifyH("CENTER")
    UI.TipProvider(frame.focus, function()
        UI.TipTitle(Text("raidFocusCurrentInstance"))
        UI.TipLine(Text(tracker.focusInstance and "raidFocusEnabled" or "raidFocusDisabled"))
        UI.TipLine(Text("raidFocusInstanceTip"))
    end, "ANCHOR_CURSOR")
    frame.filter:ClearAllPoints()
    frame.filter:SetPoint("RIGHT", frame.focus, "LEFT", -5, 0)
    frame.compact.text:ClearAllPoints()
    frame.compact.text:SetPoint("CENTER", frame.compact, "CENTER", 0, 0)
    frame.compact.text:SetWidth(14)
    frame.compact.text:SetJustifyH("CENTER")
    UI.Tip(frame.compact, Text("raidCompactEncounterWidget"), Text("raidCompactEncounterWidgetTip"))
    frame.rows = {}
    frame.scroll, frame.body = UI.Scroll(frame, "AshoholicEncounterTrackerScroll", 4, 38, 274, 25)
    frame.scroll:EnableMouseWheel(true)
    frame.scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    frame.scroll:HookScript("OnVerticalScroll", TrackerClipRows)
    frame.empty = UI.Label(frame.body, "", 5, 6, 235, 10, MUTED)
    UI.TipProvider(frame, function()
        UI.TipTitle(Text("raidEncounterWidget"))
        UI.TipLine(Text("raidEncounterWidgetTip"))
        UI.TipLine(Text("raidEncounterStatusTip"))
        UI.TipLine(Text(tracker.locked and "raidUnlockWidgetTip" or "raidMoveLockWidgetTip"))
    end, "ANCHOR_CURSOR")
    frame:SetScript("OnClick", function(_, button)
        if button ~= "RightButton" then return end
        tracker.locked = not tracker.locked
        UI.SaveSettings()
        UI.RefreshTip(frame)
    end)
    frame:SetScript("OnDragStart", function(self)
        if tracker.locked then return end
        self.dragging = true
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        if not self.dragging then return end
        self.dragging = nil
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local parentX, parentY = UIParent:GetCenter()
        if not x or not y or not parentX or not parentY then
            error("Ashoholic could not save the encounter widget position.")
        end
        tracker.x, tracker.y = x - parentX - self:GetWidth() / 2, y - parentY + self:GetHeight() / 2
        tracker.anchor = "TOPLEFT"
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "CENTER", tracker.x, tracker.y)
        UI.SaveSettings()
    end)
    frame.resize = CreateFrame("Button", nil, frame)
    frame.resize:SetSize(16, 16)
    frame.resize:SetPoint("BOTTOMRIGHT", -2, 2)
    frame.resize:SetFrameLevel(frame:GetFrameLevel() + 5)
    UI.ResizeGrip(frame.resize, "BOTTOMRIGHT")
    UI.Tip(frame.resize, Text("raidResizeEncounterWidget"), Text("raidResizeEncounterWidgetTip"))
    local function UpdateResize()
        local resize = frame.resizing
        if not resize then return end
        local x, y = GetCursorPosition()
        local scale = frame:GetEffectiveScale()
        local dx, dy = x / scale - resize.x, y / scale - resize.y
        if dx == 0 and dy == 0 and not resize.changed then return end
        local width = math.max(220, math.min(700, resize.width + dx))
        local height = math.max(71, math.min(900, resize.height - dy))
        if width ~= frame:GetWidth() or height ~= frame:GetHeight() then
            resize.changed = true
            frame:SetSize(width, height)
        end
    end
    frame.resize:SetScript("OnMouseDown", function(_, button)
        if tracker.locked then return end
        if button == "RightButton" then
            frame.resizing = nil
            tracker.width, tracker.height = nil, nil
            frame:SetWidth(284)
            UI.RefreshEncounterTracker()
            UI.SaveSettings()
        elseif button == "LeftButton" then
            local x, y = GetCursorPosition()
            local scale = frame:GetEffectiveScale()
            frame.resizing = { x = x / scale, y = y / scale, width = frame:GetWidth(), height = frame:GetHeight(),
                savedWidth = tracker.width, savedHeight = tracker.height }
        end
    end)
    local function StopResize()
        if not frame.resizing then return end
        UpdateResize()
        local resize = frame.resizing
        frame.resizing = nil
        if resize.changed then
            if frame:GetWidth() == resize.width and frame:GetHeight() == resize.height then
                tracker.width, tracker.height = resize.savedWidth, resize.savedHeight
                UI.RefreshEncounterTracker()
            end
            UI.SaveSettings()
        end
    end
    frame.resize:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then StopResize() end
    end)
    frame:HookScript("OnHide", StopResize)
    frame:SetScript("OnSizeChanged", function(self, width, height)
        if not self.resizing then return end
        tracker.width, tracker.height = width, height
        UI.RefreshEncounterTracker()
    end)
    local elapsed = 0
    frame:SetScript("OnUpdate", function(_, delta)
        if frame.resizing then
            UpdateResize()
            if not IsMouseButtonDown("LeftButton") then StopResize() end
        end
        elapsed = elapsed + delta
        if elapsed < 1 then return end
        elapsed = 0
        UI.RefreshEncounterTracker()
    end)
    if tracker.shown then frame:Show() else frame:Hide() end
    UI.RefreshEncounterTracker()
end

-------------------------------------------------------------------------------
-- Building the page (runs once, the first time the Raids tab is shown)
-------------------------------------------------------------------------------

local function BuildRaids(parent)
    local page = UI.Page(parent, Text("raidsPageTitle"), "")
    -- nil when ProjectEbonhold did not supply its raid list (see UI/Model.lua).
    local catalog = UI.EncounterCatalog()

    -- Worked out by Refresh; the tooltips and the mouse wheel use them too.
    local matrixWidth = MATRIX_WITH_PICKER
    local columnCount, columnWidth = 1, 95
    local visible = {}        -- character views of the visible accounts
    local shown = {}          -- the characters in the columns right now
    local refreshing = false  -- true while Refresh moves the slider itself

    local counterToggle = UI.Button(page, Text("dungeonWidget"), PICKER_X - 348, 0, 164, 26, function()
        view.dungeonCounter.shown = not view.dungeonCounter.shown
        UI.StartDungeonCounter()
        if view.dungeonCounter.shown then counterFrame:Show() else counterFrame:Hide() end
        UI.RefreshDungeonCounter()
        UI.SaveSettings()
        page.Refresh()
    end)
    UI.AddCheckbox(counterToggle)
    UI.Tip(counterToggle, Text("dungeonWidget"), Text("dungeonWidgetTip"))
    local trackerToggle = UI.Button(page, Text("encounterWidget"), PICKER_X - 520, 0, 164, 26, function()
        view.encounterTracker.shown = not view.encounterTracker.shown
        UI.StartEncounterTracker()
        if view.encounterTracker.shown then trackerFrame:Show() else trackerFrame:Hide() end
        UI.RefreshEncounterTracker()
        UI.SaveSettings()
        page.Refresh()
    end)
    UI.AddCheckbox(trackerToggle)
    UI.Tip(trackerToggle, Text("encounterWidget"), Text("encounterWidgetTip"))
    local pickerToggle = UI.Button(page, Text("hideSelection"), PICKER_X - 4, 0, 164, 26, function()
        view.showPicker = not view.showPicker
        page.Refresh()
    end)
    local compactToggle = UI.Button(page, Text("compactColumns"), PICKER_X - 176, 0, 164, 26, function()
        view.compact = not view.compact
        page.Refresh()
    end)
    UI.AddCheckbox(compactToggle)
    UI.Tip(compactToggle, Text("characterColumns"), Text("characterColumnsTip"))

    UI.Label(page, Text("watchedEncounters"), 0, 61, 360, 10, GOLD)
    local function SetWatchedCollapsed(collapsed)
        if catalog then
            local watched = UI.Watchlist()
            for _, category in ipairs(catalog) do
                -- Expanding must also reveal instances inside a folded category.
                if not collapsed and WatchedCount(category, watched) > 0 then
                    view.collapsed[category.key] = nil
                end
                for _, group in ipairs(category.children) do
                    if view.groupByExpansion and WatchedCount(group, watched) > 0 then
                        view.collapsed[group.key] = collapsed or nil
                    end
                    for _, instance in ipairs(group.children) do
                        if WatchedCount(instance, watched) > 0 then
                            view.collapsed[instance.key] = collapsed or nil
                        end
                    end
                end
            end
            page.Refresh()
        end
    end
    local collapseAll = UI.Button(page, Text("collapseAll"), 210, 54, 110, 22, function()
        SetWatchedCollapsed(true)
    end)
    UI.Tip(collapseAll, Text("collapseWatched"), Text("collapseWatchedTip"))
    local expandAll = UI.Button(page, Text("expandAll"), 328, 54, 110, 22, function()
        SetWatchedCollapsed(false)
    end)
    UI.Tip(expandAll, Text("expandWatched"), Text("expandWatchedTip"))
    local sortButton = UI.Button(page, Text("sortPrefix") .. Text(SORT_LABELS[view.sort]), 446, 54, 112, 22, function()
        view.sort = view.sort % #SORT_LABELS + 1
        UI.SaveSettings()
        page.Refresh()
    end)
    UI.TipProvider(sortButton, function()
        UI.TipTitle(Text("sortWatched"))
        UI.TipLine(Text("current"), Text(SORT_DESCRIPTIONS[view.sort]))
        UI.TipLine(Text("sortCycleTip"))
        UI.TipLine(Text("sortUnknownTip"))
    end)
    -- Centered solid strips make a filled triangle without depending on fonts.
    sortButton.arrow = {}
    for index = 1, 6 do
        local strip = sortButton:CreateTexture(nil, "OVERLAY")
        strip:SetTexture(UI.WHITE)
        strip:SetSize(index * 2 - 1, 1)
        UI.themeTextures[strip] = STYLE.buttonText
        sortButton.arrow[index] = strip
    end
    sortButton.text:SetWidth(82)
    local groupingButton = UI.Button(page, Text("groupByExpansion"), 606, 54, 160, 22, function()
        view.groupByExpansion = not view.groupByExpansion
        UI.SaveSettings()
        page.Refresh()
        UI.RefreshEncounterTracker()
    end)
    UI.AddCheckbox(groupingButton)
    UI.Tip(groupingButton, Text("groupByExpansion"), Text("groupByExpansionTip"))
    local matrixScroll, matrix = UI.Scroll(page, "AshoholicLiveRaidMatrix", 0, 151,
        MATRIX_WITH_PICKER + UI.SCROLLBAR_WIDTH, MATRIX_HEIGHT)
    local header = UI.Surface(page, 0, 84, MATRIX_WITH_PICKER, 63)
    -- The character range shares the encounter header rather than the
    -- controls row, which can be narrow beside the expanded sidebar.
    local position = UI.Label(header, "", 7, 6, 190, 9, MUTED)
    UI.Label(header, Text("encounter"), 7, 42, 198, 10, MUTED)
    local hint = UI.Label(page, "", 0, PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM + 5, 205, 9, MUTED)
    local empty = UI.Label(matrix, "", 8, 12, 670, 12, MUTED)
    local note = UI.Label(page, Text("raidsPageNote"),
        0, PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM + 20, CONTENT_WIDTH, 10, MUTED)

    ---------------------------------------------------------------------------
    -- Scrolling through characters (Shift + wheel or the slider)
    ---------------------------------------------------------------------------

    local hbar = CreateFrame("Slider", nil, page)
    hbar:SetPoint("TOPLEFT", MATRIX_FIRST, -(PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM + 4))
    hbar:SetSize(MATRIX_WITH_PICKER - MATRIX_FIRST - 6, 12)
    hbar:SetOrientation("HORIZONTAL")
    hbar:SetBackdrop(UI.Backdrop(1))
    hbar:SetBackdropColor(unpack(UI.BUTTON_BG))
    hbar:SetBackdropBorderColor(unpack(BORDER))
    hbar:SetThumbTexture(UI.WHITE)
    hbar:GetThumbTexture():SetSize(70, 10)
    hbar:SetValueStep(1)
    hbar:SetMinMaxValues(0, 0)
    hbar:SetValue(0)

    local function ScrollCharacters(delta)
        local maximum = math.max(0, #visible - columnCount)
        local offset = math.max(0, math.min(maximum, view.matrixOffset - delta))
        if offset ~= view.matrixOffset then
            view.matrixOffset = offset
            page.Refresh()
        end
    end
    hbar:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        if not refreshing and value ~= view.matrixOffset then
            view.matrixOffset = value
            page.Refresh()
        end
    end)
    local function CharacterWheel(_, delta)
        ScrollCharacters(delta)
    end
    hbar:EnableMouseWheel(true)
    hbar:SetScript("OnMouseWheel", CharacterWheel)
    header:EnableMouseWheel(true)
    header:SetScript("OnMouseWheel", CharacterWheel)
    matrixScroll:EnableMouseWheel(true)
    matrixScroll:SetScript("OnMouseWheel", function(self, delta)
        if IsShiftKeyDown() then
            ScrollCharacters(delta)
        else
            UI.ScrollBy(self, delta)
        end
    end)

    ---------------------------------------------------------------------------
    -- Tooltips that depend on the character column under the mouse
    ---------------------------------------------------------------------------

    -- Which character column (1 to columnCount) the mouse is over, or nil.
    -- GetCursorPosition uses screen pixels, so it is divided by the frame's
    -- scale to compare it with the frame's own position.
    local function HoveredColumn(frame)
        local left = frame:GetLeft()
        if not left then
            return nil
        end
        local x = GetCursorPosition() / frame:GetEffectiveScale() - left - MATRIX_FIRST
        if x < 0 then
            return nil
        end
        local column = math.floor(x / columnWidth) + 1
        if column > columnCount or not shown[column] then
            return nil
        end
        return column
    end

    -- While the mouse is over a row or the header, follow its column and
    -- redraw the tooltip when the column changes. The OnUpdate script only
    -- exists while the mouse is over that frame.
    local function FollowColumn(frame)
        local column = HoveredColumn(frame)
        if column ~= frame.hoverColumn then
            frame.hoverColumn = column
            UI.RefreshTip(frame)
        end
    end
    local function StartFollowing(frame)
        frame.hoverColumn = HoveredColumn(frame)
        frame:SetScript("OnUpdate", FollowColumn)
    end
    local function StopFollowing(frame)
        frame:SetScript("OnUpdate", nil)
        frame.hoverColumn = nil
    end
    -- Call after UI.TipProvider, which sets the OnEnter and OnLeave scripts.
    local function FollowColumns(frame)
        frame:HookScript("OnEnter", StartFollowing)
        frame:HookScript("OnLeave", StopFollowing)
        frame:HookScript("OnHide", StopFollowing)
    end

    UI.TipProvider(header, function(frame)
        local column = HoveredColumn(frame)
        local character = column and shown[column]
        if character then
            local raids = character.source.raids
            UI.TipTitle(character.name)
            UI.TipLine(Text("raidTipAccount"), character.account.name)
            UI.TipLine(Text("raidTipRaidSnapshot"), UI.FormatLastSeen(raids and raids.updatedAt))
            local hour = character.account.source.dungeonHour
            UI.TipLine(Text("raidTipDungeonsThisHour"), DungeonHourSummary(character.account, time()))
            if hour then
                local _, nextExpiry = DungeonHourValues(hour, time())
                if nextExpiry then
                    UI.TipLine(Text("raidTipNextObservedSlot"), UI.RemainingTime(nextExpiry - time()))
                end
                UI.TipLine(Text("raidTipLastReceived"), UI.FormatLastSeen(hour.updatedAt), MUTED)
                UI.TipLine(Text("raidTipLaterActivity"))
            else
                UI.TipLine(Text("raidTipDungeonInfoRequest"))
            end
            local dungeons = character.source.dungeons
            if dungeons and dungeons.held == false then
                UI.TipLine(Text("raidTipExempt"))
            end
        else
            UI.TipTitle(Text("raidTipWatchedCharacters"))
            UI.TipLine(Text("raidTipWatchedCharactersHelp"))
            UI.TipLine(Text("raidTipDngCount"))
        end
    end, "ANCHOR_CURSOR")
    FollowColumns(header)

    local function RowTip(row)
        local column = HoveredColumn(row)
        if column and row.boss then
            CellTip(shown[column], row.boss, row.instance)
            return
        elseif column and row.instance then
            if row.instance.kind == "Raids" then RaidSummaryTip(shown[column], row.instance)
            else DungeonSummaryTip(shown[column], row.instance) end
            return
        elseif column and row.group and row.groupKind == "Raids" then
            local character = shown[column]
            UI.TipTitle(character.name .. " - " .. CatalogLabel(row.group.name))
            UI.TipLine(Text("raidTipLootedSummary"),
                StatusLabel(ExpansionSummary(character, row.group, UI.Watchlist(), time())))
            UI.TipLine(Text("raidTipIncludesAllBosses"))
            UI.TipLine(Text("raidTipLastReceived"), UI.FormatLastSeen(character.source.raids
                and character.source.raids.updatedAt), MUTED)
            return
        end
        UI.TipTitle(row.title)
        if row.category then
            UI.TipLine(Text("raidTipCollapseCategory", { category = CatalogLabel(row.category.name) }))
        elseif row.group then
            UI.TipLine(Text("raidTipCollapseExpansion"))
        elseif row.instance and not row.boss then
            UI.TipLine(Text("raidTipCollapseInstance"))
            if row.instance.kind == "Dungeons" then
                UI.TipLine(Text("raidTipHoverDungeonStatus"))
            else
                UI.TipLine(Text("raidTipHoverRaidCount"))
                local metadata = RaidMetadata(row.instance)
                if metadata then
                    UI.TipLine(metadata, nil, MUTED)
                end
            end
        elseif row.instance and row.instance.kind == "Dungeons" then
            UI.TipLine(Text("raidTipDungeonWatchlist"))
            UI.TipLine(Text("raidTipOpenJournal"))
        else
            UI.TipLine(Text("raidTipRaidStatusPerCharacter"))
            if row.boss then UI.TipLine(Text("raidTipOpenJournal")) end
        end
    end

    ---------------------------------------------------------------------------
    -- Pools
    ---------------------------------------------------------------------------

    local headerCells = {}
    local function HeaderCell(index)
        local cell = headerCells[index]
        if not cell then
            cell = {
                account = UI.Label(header, "", 0, 6, 80, 9, GOLD, "account"),
                dungeon = UI.Label(header, "", 0, 22, 80, 9, MUTED),
                name = UI.Label(header, "", 0, 42, 80, 11, STYLE.rowText, "character"),
                separator = header:CreateTexture(nil, "OVERLAY"),
            }
            cell.account:SetHeight(14)
            cell.name:SetHeight(14)
            UI.NoWrap(cell.account)
            UI.NoWrap(cell.dungeon)
            UI.NoWrap(cell.name)
            cell.separator:SetTexture(UI.WHITE)
            cell.separator:SetSize(2, 55)
            headerCells[index] = cell
        end
        return cell
    end

    -- Clicking a category or instance folds it without changing the watchlist.
    local function RowClick(row)
        local node = row.category or row.group or (not row.boss and row.instance)
        if node then
            view.collapsed[node.key] = not view.collapsed[node.key] or nil
            page.Refresh()
        elseif row.boss then
            local left = row:GetLeft()
            local x = left and GetCursorPosition() / row:GetEffectiveScale() - left
            if x and x >= 0 and x < MATRIX_FIRST then OpenEncounterJournal(row.instance, row.boss) end
        end
    end

    local matrixRows = {}
    local function MatrixRow(index)
        local row = matrixRows[index]
        if not row then
            row = UI.Button(matrix, "", 0, 0, 690, 25, RowClick)
            row.name = UI.Label(row, "", 7, 7, 198, 10)
            row.name:SetHeight(13)
            UI.NoWrap(row.name)
            row.metadata = UI.Label(row, "", 7, 19, 198, 9, MUTED)
            UI.NoWrap(row.metadata)
            row.cells = {}
            UI.TipProvider(row, RowTip, "ANCHOR_CURSOR")
            FollowColumns(row)
            matrixRows[index] = row
        end
        return row
    end

    ---------------------------------------------------------------------------
    -- Tracking selection (the tree on the right)
    ---------------------------------------------------------------------------

    local pickerTitle = UI.Label(page, Text("trackingSelection"), PICKER_X, 61, PICKER_WIDTH, 10, GOLD)
    local query, matchingNodes, matchingBosses, searchExpanded = "", {}, {}, {}

    -- Matching a parent includes its descendants. Otherwise keep only
    -- matching bosses and the ancestors needed to reach them.
    local function FindMatches()
        wipe(matchingNodes)
        wipe(matchingBosses)
        wipe(searchExpanded)
        if query == "" or not catalog then return end
        local function visit(node, inherited)
            local whole = inherited or string.find(addon.Locale.Lower(node.name), query, 1, true) ~= nil
            local found = false
            if node.children then
                for _, child in ipairs(node.children) do
                    if visit(child, whole) then found = true end
                end
            else
                for _, boss in ipairs(node.bosses) do
                    if whole or string.find(addon.Locale.Lower(boss.name), query, 1, true) then
                        matchingBosses[boss.key] = true
                        found = true
                    end
                end
            end
            if found then
                matchingNodes[node.key] = true
                searchExpanded[node.key] = true
            end
            return found
        end
        for _, category in ipairs(catalog) do visit(category, false) end
    end

    local function ApplicableBoss(boss)
        return query == "" or matchingBosses[boss.key]
    end
    local watchAll = UI.Button(page, Text("watchAll"), PICKER_X, 84, 120, 28, function()
        local watched = UI.Watchlist()
        for _, category in ipairs(catalog) do
            for _, boss in ipairs(category.bosses) do
                if ApplicableBoss(boss) then watched[boss.key] = true end
            end
        end
        UI.SaveWatchlist()
        page.Refresh()
    end)
    local clear = UI.Button(page, Text("clear"), PICKER_X + 127, 84, 112, 28, function()
        -- Freeze the target set before opening the dialog: later search edits
        -- must not change what the confirmation will remove.
        local targets, count = {}, 0
        for key in pairs(UI.Watchlist()) do
            if query == "" or matchingBosses[key] then
                targets[key] = true
                count = count + 1
            end
        end
        if count == 0 then return end
        UI.Dialog(Text("clearWatchlist"), query == ""
            and Text("clearWatchedCount", { count = count })
            or Text("clearWatchedResultsCount", { count = count }), {
            primary = Text("clear"),
            onAccept = function()
                local watched = UI.Watchlist()
                for key in pairs(targets) do watched[key] = nil end
                UI.SaveWatchlist()
                page.Refresh()
            end,
        })
    end)
    local pickerHint = UI.Label(page, Text("expandHint"), PICKER_X + 247, 92, 85, 10, MUTED)
    local searchBg = UI.Surface(page, PICKER_X, 120, PICKER_WIDTH, 26)
    local search = CreateFrame("EditBox", nil, searchBg)
    raidSearchBox, raidPage = search, page
    search:SetPoint("TOPLEFT", 8, -5)
    search:SetSize(PICKER_WIDTH - 16, 16)
    search:SetAutoFocus(false)
    UI.ApplyEditBoxFont(search)
    search:SetText("")
    search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    search:SetScript("OnTextChanged", function(self)
        query = addon.Locale.Lower(self:GetText():match("^%s*(.-)%s*$"))
        FindMatches()
        if page.Refresh then page.Refresh() end
    end)
    local searchHint = UI.Label(searchBg, Text("searchEncounterHint"), 8, 6, PICKER_WIDTH - 16, 10, MUTED)
    local pickerScroll, picker = UI.Scroll(page, "AshoholicLiveRaidPicker", PICKER_X, 190, PICKER_WIDTH, PICKER_HEIGHT)
    local noMatches = UI.Label(picker, Text("noMatchingEncounters"), 8, 8, PICKER_WIDTH - 30, 10, MUTED)
    local pickerWidgets = { pickerTitle, watchAll, clear, pickerHint, searchBg, pickerScroll }

    ---------------------------------------------------------------------------
    -- Local preset snapshots. Loading copies a snapshot into the current
    -- watchlist; subsequent selection changes never mutate the saved preset.
    ---------------------------------------------------------------------------
    local presets = addon.Data.GetEncounterPresets()
    local selectedPreset, presetMenu, presetPopup
    local presetRows, manageRows = {}, {}
    local RefreshPresets
    local function RefreshPresetMenuHitRects()
        if presetMenu then
            local top = presetMenu.scroll:GetVerticalScroll()
            local bottom = top + presetMenu.scroll:GetHeight()
            for index, row in ipairs(presetRows) do
                if row:IsShown() then
                    UI.ClipScrollMouse(row, (index - 1) * 30, row:GetHeight(), top, bottom)
                end
            end
        end
        if presetPopup then
            local top = presetPopup.scroll:GetVerticalScroll()
            local bottom = top + presetPopup.scroll:GetHeight()
            for index, row in ipairs(manageRows) do
                if row:IsShown() then
                    local rowTop = (index - 1) * 36
                    UI.ClipScrollMouse(row, rowTop, row:GetHeight(), top, bottom)
                    for _, button in ipairs({ row.load, row.overwrite, row.rename, row.delete }) do
                        UI.ClipScrollMouse(button, rowTop + 3, 26, top, bottom)
                    end
                end
            end
        end
    end
    local function SavePresets()
        addon.Data.SaveEncounterPresets(presets)
        RefreshPresets()
    end
    local function ValidPresetName(value, except)
        local name = value:match("^%s*(.-)%s*$")
        if name == "" or #name > 40 or name:find("[%c|]") then
            return nil, Text("presetNameValidation")
        end
        for existing in pairs(presets) do
            if existing ~= except and string.lower(existing) == string.lower(name) then
                return nil, Text("presetNameExists")
            end
        end
        return name
    end
    local function LoadPreset(name)
        local watched = UI.Watchlist()
        wipe(watched)
        for key in pairs(presets[name]) do watched[key] = true end
        UI.SaveWatchlist()
        selectedPreset = name
        if presetMenu then presetMenu:Hide() end
        RefreshPresets()
        page.Refresh()
    end
    local function AskPresetName(title, oldName, accept)
        UI.Dialog(title, Text("enterPresetName"), {
            box = oldName or "", singleLine = true, primary = oldName and Text("rename") or Text("save"),
            validate = function(value)
                local _, problem = ValidPresetName(value, oldName)
                return problem
            end,
            onAccept = function(value)
                local name = ValidPresetName(value, oldName)
                accept(name)
            end,
        })
    end
    local presetButton = UI.Button(page, Text("choosePreset"), PICKER_X, 153, 222, 28, function()
        if not presetMenu then
            presetMenu = UI.Surface(page, PICKER_X + page:GetWidth() - CONTENT_WIDTH, 182, 222, 220)
            presetMenu:SetFrameLevel(page:GetFrameLevel() + 15)
            presetMenu:EnableMouse(true)
            presetMenu.scroll, presetMenu.body = UI.Scroll(presetMenu, "AshoholicRaidPresetMenu", 4, 4, 214, 212)
            presetMenu.scroll:EnableMouseWheel(true)
            presetMenu.scroll:SetScript("OnMouseWheel", UI.ScrollBy)
            presetMenu.scroll:HookScript("OnVerticalScroll", RefreshPresetMenuHitRects)
            presetMenu.empty = UI.Label(presetMenu.body, Text("noPresetsManage"), 6, 8, 175, 10, MUTED)
            presetMenu:Hide()
        end
        if presetMenu:IsShown() then
            presetMenu:Hide()
        else
            RefreshPresets()
            presetMenu:Show()
        end
    end)
    UI.AddDropdownArrow(presetButton)
    local manageButton = UI.Button(page, Text("manage"), PICKER_X + 230, 153, 102, 28, function()
        if presetMenu then presetMenu:Hide() end
        if not presetPopup then
            presetPopup = UI.Popup("AshoholicRaidPresets", 560, 440)
            UI.Label(presetPopup, Text("watchlistPresets"), 18, 18, 400, 15, GOLD)
            UI.Label(presetPopup, Text("presetsSavedLocally"), 18, 44, 520, 10, MUTED)
            UI.Button(presetPopup, Text("saveCurrent"), 18, 68, 160, 28, function()
                AskPresetName(Text("saveWatchlistPreset"), nil, function(name)
                    presets[name] = {}
                    for key in pairs(UI.Watchlist()) do presets[name][key] = true end
                    selectedPreset = name
                    SavePresets()
                end)
            end)
            UI.Button(presetPopup, Text("close"), 442, 68, 100, 28, function() presetPopup:Hide() end)
            presetPopup.scroll, presetPopup.body = UI.Scroll(presetPopup, "AshoholicRaidPresetManagement",
                18, 108, 524, 310)
            presetPopup.scroll:EnableMouseWheel(true)
            presetPopup.scroll:SetScript("OnMouseWheel", UI.ScrollBy)
            presetPopup.scroll:HookScript("OnVerticalScroll", RefreshPresetMenuHitRects)
        end
        RefreshPresets()
        presetPopup:Show()
        presetPopup:Raise()
    end)
    UI.Tip(presetButton, Text("watchlistPresets"), Text("watchlistPresetsTip"))
    pickerWidgets[#pickerWidgets + 1] = presetButton
    pickerWidgets[#pickerWidgets + 1] = manageButton

    RefreshPresets = function()
        presetButton.text:SetText(selectedPreset and Text("namedPreset", { name = selectedPreset })
            or Text("choosePreset"))
        local names = {}
        for name in pairs(presets) do names[#names + 1] = name end
        table.sort(names, function(a, b) return string.lower(a) < string.lower(b) end)
        if presetMenu then
            UI.SetVisible(presetMenu.empty, #names == 0)
            for index, name in ipairs(names) do
                local row = presetRows[index]
                if not row then
                    row = UI.Button(presetMenu.body, "", 0, (index - 1) * 30, 180, 28, function(self)
                        LoadPreset(self.presetName)
                    end)
                    presetRows[index] = row
                end
                row.presetName = name
                row.text:SetText(name)
                row:Show()
            end
            for index = #names + 1, #presetRows do presetRows[index]:Hide() end
            local height = #names * 30
            presetMenu.body:SetHeight(math.max(212, height))
            UI.ClampScroll(presetMenu.scroll, height, 212)
            RefreshPresetMenuHitRects()
        end
        if presetPopup then
            for index, name in ipairs(names) do
                local row = manageRows[index]
                if not row then
                    row = UI.Surface(presetPopup.body, 0, (index - 1) * 36, 490, 33)
                    row.name = UI.Label(row, "", 6, 9, 190, 10)
                    UI.NoWrap(row.name)
                    row.load = UI.Button(row, Text("load"), 196, 3, 60, 26, function(self)
                        LoadPreset(self:GetParent().presetName)
                    end)
                    row.overwrite = UI.Button(row, Text("update"), 260, 3, 70, 26, function(self)
                        local target = self:GetParent().presetName
                        UI.Dialog(Text("updatePreset"), Text("replacePresetPrompt", { name = target }), {
                            primary = Text("update"), onAccept = function()
                                local copy = {}
                                for key in pairs(UI.Watchlist()) do copy[key] = true end
                                presets[target] = copy
                                selectedPreset = target
                                SavePresets()
                            end,
                        })
                    end)
                    row.rename = UI.Button(row, Text("rename"), 334, 3, 70, 26, function(self)
                        local target = self:GetParent().presetName
                        AskPresetName(Text("renameWatchlistPreset"), target, function(newName)
                            presets[newName] = presets[target]
                            if newName ~= target then presets[target] = nil end
                            if selectedPreset == target then selectedPreset = newName end
                            SavePresets()
                        end)
                    end)
                    row.delete = UI.Button(row, Text("delete"), 408, 3, 70, 26, function(self)
                        local target = self:GetParent().presetName
                        UI.Dialog(Text("deletePreset"), Text("deletePresetPrompt", { name = target }), {
                            primary = Text("delete"), onAccept = function()
                                presets[target] = nil
                                if selectedPreset == target then selectedPreset = nil end
                                SavePresets()
                            end,
                        })
                    end)
                    manageRows[index] = row
                end
                row.presetName = name
                row.name:SetText(name)
                row:Show()
            end
            for index = #names + 1, #manageRows do manageRows[index]:Hide() end
            local height = #names * 36
            presetPopup.body:SetHeight(math.max(310, height))
            UI.ClampScroll(presetPopup.scroll, height, 310)
            RefreshPresetMenuHitRects()
        end
    end
    page:HookScript("OnHide", function()
        if presetMenu then presetMenu:Hide() end
        if presetPopup then presetPopup:Hide() end
        search:ClearFocus()
    end)

    local function ExpandClick(button)
        local key = button:GetParent().node.key
        local expanded = query == "" and view.expanded or searchExpanded
        expanded[key] = not expanded[key] or nil
        page.Refresh()
    end
    local function SelectClick(button)
        local row = button:GetParent()
        local watched = UI.Watchlist()
        if row.boss then
            watched[row.boss.key] = not watched[row.boss.key] or nil
        else
            -- An unwatched or partly watched group becomes fully watched;
            -- a fully watched group is cleared.
            local selected = false
            for _, boss in ipairs(row.node.bosses) do
                if ApplicableBoss(boss) and not watched[boss.key] then selected = true end
            end
            for _, boss in ipairs(row.node.bosses) do
                if ApplicableBoss(boss) then watched[boss.key] = selected or nil end
            end
        end
        UI.SaveWatchlist()
        page.Refresh()
    end
    local function PickerTip(button)
        local row = button:GetParent()
        if row.boss then
            UI.TipTitle(row.boss.name)
            if row.boss.id then
                UI.TipLine(Text("raidTipToggleRaidBoss"))
            else
                UI.TipLine(Text("raidTipToggleDungeonBoss"))
            end
        else
            local node = row.node
            UI.TipTitle(CatalogLabel(node.name))
            if query == "" then
                UI.TipLine(Text("raidTipBossesWatched", {
                    watched = WatchedCount(node, UI.Watchlist()), total = #node.bosses,
                }))
            else
                UI.TipLine(Text("raidTipToggleMatchingBosses"))
            end
            local metadata = RaidMetadata(node)
            if metadata then
                UI.TipLine(metadata, nil, MUTED)
            end
        end
    end

    local hitRectRefresh = {}
    local pickerRows = {}
    hitRectRefresh.picker = function()
        local top = pickerScroll:GetVerticalScroll()
        local bottom = top + pickerScroll:GetHeight()
        for _, row in ipairs(pickerRows) do
            if row:IsShown() then
                UI.ClipScrollMouse(row, row.scrollTop, row:GetHeight(), top, bottom)
                UI.ClipScrollMouse(row.expand, row.scrollTop, row.expand:GetHeight(), top, bottom)
                UI.ClipScrollMouse(row.select, row.scrollTop, row.select:GetHeight(), top, bottom)
            end
        end
    end
    pickerScroll:HookScript("OnVerticalScroll", hitRectRefresh.picker)
    local function PickerRow(index)
        local row = pickerRows[index]
        if not row then
            row = CreateFrame("Frame", nil, picker)
            row.expand = UI.Button(row, "+", 0, 0, 26, 25, ExpandClick)
            row.select = UI.Button(row, "", 30, 0, 276, 25, SelectClick)
            UI.AddCheckbox(row.select)
            UI.TipProvider(row.select, PickerTip)
            pickerRows[index] = row
        end
        return row
    end

    -- Refresh places the visible tree entries one below the other.
    local pickerY, pickerCount = 0, 0
    local function PlacePickerRow(node, boss, depth)
        pickerCount = pickerCount + 1
        local row = PickerRow(pickerCount)
        local watched = UI.Watchlist()
        local width = PICKER_ROW_WIDTH - depth * 14
        row.node, row.boss = node, boss
        row.scrollTop = pickerY
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", depth * 14, -pickerY)
        row.select:ClearAllPoints()
        if boss then
            -- A boss: one button that toggles it.
            row:SetSize(width, 23)
            row.expand:Hide()
            row.select:SetPoint("TOPLEFT", 0, 0)
            row.select:SetSize(width, 23)
            row.select.text:SetText(boss.name)
            UI.SetCheckbox(row.select, watched[boss.key])
            pickerY = pickerY + 25
        else
            -- A group: + or - folds it, the name selects all of its bosses.
            local count, total = 0, 0
            for _, item in ipairs(node.bosses) do
                if ApplicableBoss(item) then
                    total = total + 1
                    if watched[item.key] then count = count + 1 end
                end
            end
            row:SetSize(width, 28)
            row.expand:Show()
            local expanded = query == "" and view.expanded or searchExpanded
            row.expand.text:SetText(expanded[node.key] and "-" or "+")
            row.select:SetPoint("TOPLEFT", 30, 0)
            row.select:SetSize(width - 30, 25)
            row.select.text:SetText(CatalogLabel(node.name))
            UI.SetCheckbox(row.select, total > 0 and count == total, count > 0 and count < total)
            pickerY = pickerY + 28
        end
        row.select.text:SetWidth(math.max(1, row.select:GetWidth() - 39))
        row:Show()
        UI.ClipScrollMouse(row, row.scrollTop, row:GetHeight(),
            pickerScroll:GetVerticalScroll(), pickerScroll:GetVerticalScroll() + pickerScroll:GetHeight())
        UI.ClipScrollMouse(row.expand, row.scrollTop, row.expand:GetHeight(),
            pickerScroll:GetVerticalScroll(), pickerScroll:GetVerticalScroll() + pickerScroll:GetHeight())
        UI.ClipScrollMouse(row.select, row.scrollTop, row.select:GetHeight(),
            pickerScroll:GetVerticalScroll(), pickerScroll:GetVerticalScroll() + pickerScroll:GetHeight())
        UI.RefreshTip(row.select)
    end

    -- Groups without bosses (for example an expansion without raids) are skipped.
    local function PlacePickerNode(node, depth)
        if #node.bosses == 0 or (query ~= "" and not matchingNodes[node.key]) then
            return
        end
        PlacePickerRow(node, nil, depth)
        local expanded = query == "" and view.expanded or searchExpanded
        if not expanded[node.key] then
            return
        end
        if node.children then
            for _, child in ipairs(node.children) do
                PlacePickerNode(child, depth + 1)
            end
        else
            for _, boss in ipairs(node.bosses) do
                if ApplicableBoss(boss) then PlacePickerRow(node, boss, depth + 1) end
            end
        end
    end

    ---------------------------------------------------------------------------
    -- Matrix rows
    ---------------------------------------------------------------------------

    local matrixY, matrixCount = 0, 0
    local statusTexts, now = StatusTexts().words, 0
    local instances = {}
    hitRectRefresh.matrix = function()
        local top = matrixScroll:GetVerticalScroll()
        local bottom = top + matrixScroll:GetHeight()
        for _, row in ipairs(matrixRows) do
            if row:IsShown() then
                UI.ClipScrollMouse(row, row.scrollTop, row:GetHeight(), top, bottom)
            end
        end
    end
    matrixScroll:HookScript("OnVerticalScroll", hitRectRefresh.matrix)

    -- text is what the row shows; title is the plain name for its tooltip.
    local function AddMatrixRow(text, title, category, instance, boss, group, groupKind)
        matrixCount = matrixCount + 1
        local row = MatrixRow(matrixCount)
        local metadata = instance and not boss and RaidMetadata(instance)
        local height = metadata and 34 or 28
        local indent = group and 14 or (instance and ((view.groupByExpansion and 28 or 14)
            + (boss and 14 or 0)) or 0)
        row.category, row.instance, row.boss, row.group, row.groupKind, row.title =
            category, instance, boss, group, groupKind, title
        row.scrollTop = matrixY
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -matrixY)
        row:SetSize(matrixWidth, height)
        -- Reused rows must move their labels back as well as forward when
        -- grouping is toggled or a different kind of row occupies the frame.
        row.name:ClearAllPoints()
        row.name:SetPoint("TOPLEFT", 7 + indent, -7)
        -- Keep the text inside the encounter column even at the deepest
        -- indentation; the first character's status starts at MATRIX_FIRST.
        row.name:SetWidth(MATRIX_FIRST - 12 - indent)
        row.metadata:ClearAllPoints()
        row.metadata:SetPoint("TOPLEFT", 7 + indent, -19)
        row.metadata:SetWidth(MATRIX_FIRST - 12 - indent)
        row.name:SetText(text)
        row.metadata:SetText(metadata or "")
        UI.SetVisible(row.metadata, metadata)

        -- Raid headers summarize every boss; dungeon headers make no loot claim.
        -- Cell labels are pooled and reused for both headers and boss rows.
        local instanceHeader = instance and not boss
        local cellCount = (boss or instanceHeader or (group and groupKind == "Raids")) and columnCount or 0
        for index = 1, cellCount do
            local cell = row.cells[index]
            if not cell then
                cell = UI.Label(row, "", 0, 7, 80, 10, STYLE.rowText, "character")
                UI.NoWrap(cell)
                row.cells[index] = cell
            end
            local character = shown[index]
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", MATRIX_FIRST + (index - 1) * columnWidth, -7)
            cell:SetWidth(columnWidth - 8)
            local text = ""
            if character then
                if boss then
                    text = statusTexts[EncounterStatus(character, instance, boss, now)]
                elseif group then
                    text = StatusLabel(ExpansionSummary(character, group, UI.Watchlist(), now))
                elseif instance.kind == "Raids" then
                    text = StatusLabel(RaidSummary(character, instance, now))
                else
                    text = DungeonSummary(character, instance)
                    if text == "Not saved" then
                        text = UI.GREEN .. StatusLabel(text) .. "|r"
                    else
                        text = StatusLabel(text)
                    end
                end
            end
            cell:SetText(text)
            cell:Show()
        end
        for index = cellCount + 1, #row.cells do
            row.cells[index]:Hide()
        end
        row:Show()
        UI.ClipScrollMouse(row, row.scrollTop, row:GetHeight(),
            matrixScroll:GetVerticalScroll(), matrixScroll:GetVerticalScroll() + matrixScroll:GetHeight())
        UI.RefreshTip(row)
        matrixY = matrixY + height
    end

    ---------------------------------------------------------------------------
    -- Refresh: redraw everything from UI.model and the watchlist.
    ---------------------------------------------------------------------------

    local function LayoutPickerControls(pickerX)
        local function Place(widget, x, y)
            widget:ClearAllPoints()
            widget:SetPoint("TOPLEFT", x, -y)
        end
        Place(counterToggle, pickerX - 210, 0)
        Place(trackerToggle, pickerX - 382, 0)
        UI.SetCheckbox(counterToggle, view.dungeonCounter.shown)
        UI.SetCheckbox(trackerToggle, view.encounterTracker.shown)
        page.heading:SetWidth(math.max(1, pickerX - 390))
        UI.FitFooter(page.heading, 26)
        Place(compactToggle, pickerX - 38, 0)
        Place(pickerToggle, pickerX + 134, 0)
        for _, button in ipairs({ trackerToggle, counterToggle, compactToggle, pickerToggle }) do
            UI.FitFooter(button.text, 14)
        end
        Place(pickerTitle, pickerX, 61)
        Place(watchAll, pickerX, 84)
        Place(clear, pickerX + 127, 84)
        Place(pickerHint, pickerX + 247, 92)
        Place(searchBg, pickerX, 120)
        Place(presetButton, pickerX, 153)
        Place(manageButton, pickerX + 230, 153)
        Place(pickerScroll, pickerX, 190)
        if presetMenu then Place(presetMenu, pickerX, 182) end
    end

    -- Keep these controls together and stay below Lua 5.1's upvalue limit.
    local function LayoutMatrixControls(width)
        sortButton.text:SetText(Text("sortPrefix") .. Text(SORT_LABELS[view.sort]))
        for index, strip in ipairs(sortButton.arrow) do
            strip:ClearAllPoints()
            strip:SetPoint("CENTER", sortButton, "RIGHT", -12, view.sort == 2 and (index - 4) or (3 - index))
            strip:SetVertexColor(unpack(STYLE.buttonText))
        end
        UI.SetCheckbox(groupingButton, view.groupByExpansion)
        local right = width
        for _, button in ipairs({ groupingButton, sortButton, expandAll, collapseAll }) do
            right = right - button:GetWidth()
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", right, -54)
            UI.FitFooter(button.text, 14)
            right = right - 8
        end
    end

    page.Refresh = function()
        UI.RefreshEncounterTracker()
        local watched = UI.Watchlist()
        local gain = page:GetHeight() - PAGE_HEIGHT
        local extraWidth = page:GetWidth() - CONTENT_WIDTH
        local pickerX = PICKER_X + extraWidth
        local iconExtra = state.classIcons and math.max(0, state.classIconSize - 14) or 0
        local matrixHeight, pickerHeight = MATRIX_HEIGHT + gain - iconExtra, PICKER_HEIGHT + gain
        local showPicker = view.showPicker and catalog ~= nil
        statusTexts = StatusTexts()[state.statusStyle] or StatusTexts().words
        now = time()

        pickerToggle.text:SetText(Text(view.showPicker and "hideSelection" or "showSelection"))
        compactToggle.text:SetText(Text("compactColumns"))
        UI.SetCheckbox(compactToggle, view.compact)
        watchAll.text:SetText(Text(query == "" and "watchAll" or "watchResults"))
        clear.text:SetText(query == "" and Text("clear") or Text("clearResults"))
        UI.SetVisible(searchHint, search:GetText() == "")
        LayoutPickerControls(pickerX)
        note:SetWidth(page:GetWidth())
        matrixScroll:SetHeight(matrixHeight)
        matrixScroll:ClearAllPoints()
        matrixScroll:SetPoint("TOPLEFT", 0, -(151 + iconExtra))
        header:SetHeight(63 + iconExtra)
        pickerScroll:SetHeight(pickerHeight)
        hbar:ClearAllPoints()
        hbar:SetPoint("TOPLEFT", MATRIX_FIRST, -(page:GetHeight() + UI.PAGE_CONTENT_BOTTOM + 4))
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", 0, -(page:GetHeight() + UI.PAGE_CONTENT_BOTTOM + 5))
        note:ClearAllPoints()
        note:SetPoint("TOPLEFT", 0, -(page:GetHeight() + UI.PAGE_CONTENT_BOTTOM + 20))
        UI.FitFooter(note, UI.SIDEBAR_BOTTOM - 20)
        for _, widget in ipairs(pickerWidgets) do
            UI.SetVisible(widget, showPicker)
        end
        if not showPicker and presetMenu then presetMenu:Hide() end

        -- The matrix fills the space the selection tree leaves free. Columns
        -- keep a compact (80) or wide (110) minimum width.
        matrixWidth = (showPicker and MATRIX_WITH_PICKER or UI.SCROLL_WIDTH) + extraWidth
        LayoutMatrixControls(matrixWidth)
        columnCount = math.max(1, math.floor((matrixWidth - MATRIX_FIRST) / (view.compact and 80 or 110)))
        columnWidth = (matrixWidth - MATRIX_FIRST) / columnCount
        matrixScroll:SetWidth(matrixWidth)
        matrix:SetWidth(matrixWidth)
        header:SetWidth(matrixWidth)
        hbar:SetWidth(matrixWidth - MATRIX_FIRST - 6)

        -- Characters of the visible accounts, then the ones in the columns.
        wipe(visible)
        for _, character in ipairs(UI.model.characters) do
            if character.account.visible then
                visible[#visible + 1] = character
            end
        end
        local maxOffset = math.max(0, #visible - columnCount)
        view.matrixOffset = math.min(view.matrixOffset, maxOffset)
        local offset = view.matrixOffset
        wipe(shown)
        for index = 1, columnCount do
            shown[index] = visible[offset + index]
        end

        -- Character names, with each account name once above its characters.
        for index = 1, columnCount do
            local cell = HeaderCell(index)
            local character = shown[index]
            local x = MATRIX_FIRST + (index - 1) * columnWidth
            cell.name:ClearAllPoints()
            cell.name:SetPoint("TOPLEFT", x, -42)
            cell.name:SetWidth(columnWidth - 6)
            cell.name:SetHeight(14 + iconExtra)
            cell.name:SetText(character and UI.ClassName(character) or "")
            cell.name:Show()
            cell.account:ClearAllPoints()
            cell.account:SetPoint("TOPLEFT", x, -6)
            cell.account:SetText("")
            cell.account:Show()
            cell.dungeon:ClearAllPoints()
            cell.dungeon:SetPoint("TOPLEFT", x, -22)
            cell.dungeon:SetText("")
            cell.dungeon:Show()
            if character then
                local previous = visible[offset + index - 1]
                if index == 1 or previous.account ~= character.account then
                    local span = 1
                    while shown[index + span] and shown[index + span].account == character.account do
                        span = span + 1
                    end
                    -- "<" shows that earlier characters of this account are scrolled away.
                    local continued = previous and previous.account == character.account
                    cell.account:SetWidth(span * columnWidth - 10)
                    cell.account:SetText((continued and "< " or "") .. addon.Locale.Upper(character.account.name))
                    cell.dungeon:SetWidth(span * columnWidth - 10)
                    cell.dungeon:SetText(DungeonHourSummary(character.account, now))
                    UI.Paint(cell.account, character.account.color or GOLD)
                end
            end
            -- A gold line after the last character of an account.
            local nextCharacter = visible[offset + index + 1]
            cell.separator:ClearAllPoints()
            cell.separator:SetPoint("TOPLEFT", MATRIX_FIRST + index * columnWidth - 6, -4)
            cell.separator:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.7)
            UI.SetVisible(cell.separator, character and nextCharacter and nextCharacter.account ~= character.account)
        end
        for index = columnCount + 1, #headerCells do
            local cell = headerCells[index]
            cell.account:Hide()
            cell.dungeon:Hide()
            cell.name:Hide()
            cell.separator:Hide()
        end
        UI.RefreshTip(header)

        refreshing = true
        hbar:SetMinMaxValues(0, maxOffset)
        hbar:SetValue(offset)
        refreshing = false
        UI.PaintScrollBar(hbar)
        UI.SetVisible(hbar, maxOffset > 0)
        if #visible == 0 then
            position:SetText(Text("noVisibleCharacters"))
        else
            position:SetText(Text("characterRange", {
                first = offset + 1, last = math.min(#visible, offset + columnCount), total = #visible,
            }))
        end
        hint:SetText(Text(maxOffset > 0 and "shiftWheelCharacters" or "allCharactersFit"))
        UI.FitFooter(hint, 12)

        -- Matrix: category > instance > watched bosses.
        matrixY, matrixCount = 0, 0
        if catalog then
            for _, category in ipairs(catalog) do
                if WatchedCount(category, watched) > 0 then
                    local collapsed = view.collapsed[category.key]
                    AddMatrixRow((collapsed and "+ " or "- ") .. CatalogLabel(category.name), CatalogLabel(category.name), category)
                    if not collapsed then
                        local function AddInstances()
                            table.sort(instances, function(left, right)
                                if category.key == "Raids" and view.sort ~= 1 and left.ilvl ~= right.ilvl then
                                    if left.ilvl == nil then return false end
                                    if right.ilvl == nil then return true end
                                    if view.sort == 2 then return left.ilvl > right.ilvl end
                                    return left.ilvl < right.ilvl
                                end
                                if left.name ~= right.name then return left.name < right.name end
                                return left.key < right.key
                            end)
                            for _, instance in ipairs(instances) do
                                local instanceCollapsed = view.collapsed[instance.key]
                                AddMatrixRow(UI.AMBER .. (instanceCollapsed and "+ " or "- ")
                                    .. instance.name .. "|r", instance.name, nil, instance)
                                if not instanceCollapsed then
                                    for _, boss in ipairs(instance.bosses) do
                                        if watched[boss.key] then
                                            AddMatrixRow(boss.name, boss.name, nil, instance, boss)
                                        end
                                    end
                                end
                                matrixY = matrixY + 3
                            end
                        end
                        wipe(instances)
                        for _, group in ipairs(category.children) do
                            if view.groupByExpansion then
                                if WatchedCount(group, watched) > 0 then
                                    local groupCollapsed = view.collapsed[group.key]
                                    AddMatrixRow((groupCollapsed and "+ " or "- ") .. CatalogLabel(group.name),
                                        CatalogLabel(group.name), nil, nil, nil, group, category.key)
                                    if not groupCollapsed then
                                        wipe(instances)
                                        for _, instance in ipairs(group.children) do
                                            if WatchedCount(instance, watched) > 0 then
                                                instances[#instances + 1] = instance
                                            end
                                        end
                                        AddInstances()
                                    end
                                end
                            else
                                for _, instance in ipairs(group.children) do
                                    if WatchedCount(instance, watched) > 0 then
                                        instances[#instances + 1] = instance
                                    end
                                end
                            end
                        end
                        if not view.groupByExpansion then AddInstances() end
                    end
                end
            end
        end
        for index = matrixCount + 1, #matrixRows do
            local row = matrixRows[index]
            row:Hide()
            row.category, row.instance, row.boss, row.group, row.groupKind = nil, nil, nil, nil, nil
        end
        if not catalog then
            empty:SetText(Text("encounterCatalogUnavailable"))
        elseif view.showPicker then
            empty:SetText(Text("nothingSelectedShowPicker"))
        else
            empty:SetText(Text("nothingSelectedHidePicker"))
        end
        UI.SetVisible(empty, matrixCount == 0)
        matrix:SetHeight(math.max(matrixHeight, matrixY))
        UI.ClampScroll(matrixScroll, matrixY, matrixHeight)

        if showPicker then
            pickerY, pickerCount = 0, 0
            for _, category in ipairs(catalog) do
                PlacePickerNode(category, 0)
            end
            for index = pickerCount + 1, #pickerRows do
                pickerRows[index]:Hide()
            end
            UI.SetVisible(noMatches, query ~= "" and pickerCount == 0)
            picker:SetHeight(math.max(pickerHeight, pickerY))
            UI.ClampScroll(pickerScroll, pickerY, pickerHeight)
        end
    end

    return page
end

UI.pageBuilders.Raids = BuildRaids
