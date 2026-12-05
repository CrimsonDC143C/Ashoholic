-- Focused live dashboard smoke test; run from the repository root with Lua 5.1.
local env = setmetatable({}, { __index = _G })
env._G = env
local objects, methods = {}, {}
local function Noop() end
local function NewObject(kind, name, parent)
    local object = setmetatable({
        kind = kind, name = name, parent = parent, shown = true, scripts = {},
        width = 100, height = 100, value = 0, scale = 1, font = { "font", 12 },
    }, { __index = methods })
    objects[#objects + 1] = object
    if name then env[name] = object end
    return object
end
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:GetScript(event) return self.scripts[event] end
function methods:HookScript(event, callback)
    local old = self.scripts[event]
    self.scripts[event] = function(...) if old then old(...) end; callback(...) end
end
function methods:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
function methods:UnregisterEvent(event) if self.events then self.events[event] = nil end end
function methods:GetName() return self.name end
function methods:GetParent() return self.parent end
function methods:SetParent(parent) self.parent = parent end
function methods:SetPoint(...) self.points = { ... } end
function methods:GetPoint() return unpack(self.points or { "CENTER", env.UIParent, "CENTER", 0, 0 }) end
function methods:ClearAllPoints() self.points = {} end
function methods:SetWidth(value) self:SetSize(value, self.height) end
function methods:SetHeight(value) self:SetSize(self.width, value) end
function methods:SetSize(width, height)
    local changed = width ~= self.width or height ~= self.height
    self.width, self.height = width, height
    if changed and self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, width, height) end
end
function methods:SetResizable(value) self.resizable = value end
function methods:SetMinResize(width, height) self.minWidth, self.minHeight = width, height end
function methods:SetMaxResize(width, height) self.maxWidth, self.maxHeight = width, height end
function methods:StartSizing(corner) self.sizingCorner = corner end
function methods:StopMovingOrSizing() self.sizingCorner = nil end
function methods:GetWidth()
    if self.allPoints then return self.allPoints:GetWidth() end
    if self.minimumSizeDrift and self.width == 900 then return 899.999986049 end
    if self.minimumSizeDrift and self.width == 1320 then return 1319.999986049 end
    return self.width
end
function methods:GetHeight()
    if self.allPoints then return self.allPoints:GetHeight() end
    if self.minimumSizeDrift and self.height == 600 then return 599.99999069934 end
    if self.minimumSizeDrift and self.height == 720 then return 719.99999069934 end
    return self.height
end
function methods:GetLeft() return 0 end
function methods:GetBottom() return 0 end
function methods:GetTop()
    local point = self.points
    if not point or not point[1] then return self.parent and self.parent:GetTop() or 1000 end
    local relative, relativePoint, y = self.parent, point[1], 0
    if type(point[2]) == "table" then
        relative, relativePoint, y = point[2], point[3], point[5] or 0
    elseif type(point[2]) == "number" then
        y = point[3] or 0
    end
    local top = relative and relative:GetTop() or 1000
    if relativePoint and relativePoint:find("BOTTOM") then top = top - relative:GetHeight() end
    if point[1]:find("BOTTOM") then top = top + self:GetHeight() end
    return top + y
end
function methods:SetScale(value) self.scale = value end
function methods:GetScale() return self.scale end
function methods:GetEffectiveScale() return self.scale end
function methods:GetFrameLevel() return 1 end
function methods:Show()
    local changed = not self.shown
    self.shown = true
    if changed and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide()
    local changed = self.shown
    self.shown = false
    if changed and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:CreateTexture(name) return NewObject("Texture", name, self) end
function methods:CreateFontString(name) return NewObject("FontString", name, self) end
function methods:SetHighlightTexture() self.highlight = NewObject("Texture", nil, self) end
function methods:GetHighlightTexture() return self.highlight end
function methods:SetThumbTexture() self.thumb = NewObject("Texture", nil, self) end
function methods:GetThumbTexture() return self.thumb end
function methods:SetFont(path, size) self.font = { path, size } end
function methods:SetTexture(value) self.texture = value end
function methods:SetTexCoord(...) self.texCoord = { ... } end
function methods:SetBackdropColor(...) self.backdropColor = { ... } end
function methods:SetBackdropBorderColor(...) self.backdropBorderColor = { ... } end
function methods:SetVertexColor(...) self.vertexColor = { ... } end
function methods:SetTextColor(...) self.textColor = { ... } end
function methods:SetJustifyV(value) self.justifyV = value end
function methods:SetText(text) self.textValue = text end
function methods:GetText() return self.textValue or "" end
function methods:GetStringWidth() return #tostring(self.textValue or "") * self.font[2] * 0.6 end
function methods:GetStringHeight() return self.font[2] end
function methods:SetMinMaxValues(low, high) self.low, self.high = low, high end
function methods:SetValue(value)
    value = math.max(self.low or value, math.min(self.high or value, value))
    local changed = value ~= self.value
    self.value = value
    if changed and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
end
function methods:GetValue() return self.value end
function methods:GetMinMaxValues() return self.low, self.high end
function methods:SetScrollChild(child) self.child = child end
function methods:GetScrollChild() return self.child end
function methods:GetVerticalScroll() return self.vertical or 0 end
function methods:GetVerticalScrollRange() return self.verticalRange or 0 end
function methods:SetVerticalScroll(value) self.vertical = value end
function methods:SetHorizontalScroll(value) self.horizontal = value end
function methods:SetChecked(value) self.checked = value end
function methods:GetChecked() return self.checked end
function methods:SetOwner(owner) self.owner, self.lines = owner, {} end
function methods:IsOwned(owner) return self.owner == owner end
function methods:AddLine(text) self.lines = self.lines or {}; self.lines[#self.lines + 1] = text end
function methods:AddDoubleLine(left, right) self:AddLine(left .. ": " .. right) end
function methods:NumLines() return #(self.lines or {}) end
function methods:SetFocus() self.focused = true end
function methods:ClearFocus() self.focused = false end
function methods:HasFocus() return self.focused end
function methods:SetMultiLine(value) self.multiline = value end
function methods:HighlightText() self.highlighted = true end
function methods:EnableMouse(value) self.mouseEnabled = value end
function methods:SetAlpha(value) self.alpha = value end
function methods:SetHitRectInsets(...) self.hitInsets = { ... } end
function methods:SetAllPoints(target) self.allPoints = target or self.parent end
function methods:EnableKeyboard(value) self.keyboardEnabled = value end
function methods:Enable() self.disabled = false end
function methods:Disable() self.disabled = true end
for _, name in ipairs({
    "SetBackdrop", "SetJustifyH",
    "SetWordWrap", "SetFontObject", "SetFrameStrata", "SetFrameLevel", "SetClampedToScreen",
    "EnableMouseWheel", "SetMovable", "RegisterForDrag", "RegisterForClicks",
    "SetOrientation", "SetValueStep", "StartMoving", "SetToplevel",
    "Raise", "SetAutoFocus", "SetMaxLetters",
    "UpdateScrollChildRect",
}) do methods[name] = Noop end

function env.CreateFrame(kind, name, parent, template)
    local object = NewObject(kind, name, parent)
    if template == "UIPanelScrollFrameTemplate" then
        local bar = NewObject("Slider", name .. "ScrollBar", object)
        bar.thumb = NewObject("Texture", name .. "ScrollBarThumbTexture", bar)
        NewObject("Button", name .. "ScrollBarScrollUpButton", bar)
        NewObject("Button", name .. "ScrollBarScrollDownButton", bar)
        bar:SetScript("OnValueChanged", function(_, value) object:SetVerticalScroll(value) end)
    end
    return object
end
function env.ScrollFrame_OnScrollRangeChanged(scroll, _, range)
    env[scroll:GetName() .. "ScrollBar"]:SetMinMaxValues(0, range)
end
function env.wipe(value) for key in pairs(value) do value[key] = nil end end
function env.time() return 100000 end
function env.GetTime() return 100 end
local cursorX, cursorY, mouseDown = 0, 0, false
function env.GetCursorPosition() return cursorX, cursorY end
function env.IsMouseButtonDown(button) return button == "LeftButton" and mouseDown end
function env.IsShiftKeyDown() return false end
function env.geterrorhandler() return function(problem) error(problem) end end
env.tinsert, env.UISpecialFrames = table.insert, {}
env.UIParent = NewObject("Frame")
env.UIParent:SetSize(1920, 1080)
env.GameTooltip = NewObject("Tooltip")
env.ChatFontNormal = {}
env.DEFAULT_CHAT_FRAME = { AddMessage = Noop }
env.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })
local sharedFonts = {}
for index = 1, 12 do
    sharedFonts[string.format("Shared %02d", index)] = string.format("Fonts\\shared%02d.ttf", index)
end
if arg[1] == "--fonts" then
    for _, name in ipairs({ "SWF!T", "Taurus", "Tellural Alt", "TGL" }) do
        sharedFonts[name] = "Fonts\\" .. name .. ".ttf"
    end
end
env.LibStub = function(name, silent)
    if name == "LibSharedMedia-3.0" then
        if arg[1] == "--fonts-no-media" then return nil end
        return { HashTable = function(_, kind) return kind == "font" and sharedFonts or nil end }
    end
    if not silent then error("Unknown library: " .. name) end
end

local roster = {
    { id = "one", name = "Account one", isCurrent = true,
        currencies = { ashSpendable = 100, ashBanked = 200, updatedAt = 90000 },
        warband = { gold = 50000, updatedAt = 90000 },
        prestige = { count = 2, gateProgress = 1000, pendingShards = 50, pendingEssence = 1, updatedAt = 90000 },
        torment = { highestUnlocked = 2, unlockedTiers = { [1] = true, [2] = true }, accessUpdatedAt = 90000 },
        characters = { { name = "Hero", realm = "Realm", location = "Stormwind City", class = "MAGE", level = 80,
            gold = 100000, lastSeen = 90000, isPlayer = true,
            torment = { currentTier = 2, highestUnlocked = 2, updatedAt = 90000, accessUpdatedAt = 90000 },
            raids = { lockedUntil = { [123] = 110000 }, updatedAt = 90000 },
            activities = {
                cacheProgress = 1, cacheRequired = 2, cachesOpened = 1, equippedItemLevel = 200,
                updatedAt = 90000, dailyResetAt = 110000, weeklyResetAt = 120000, weeklyClaims = 1,
                rail = { { count = 2, items = { { id = 600940, name = "Elixir of Ashes" } } } },
                quests = {
                    [1] = { title = "Free quest", cadence = "daily", done = 1, max = 1,
                        state = 2, accountWide = false, rewards = { ash = 10 } },
                    [2] = { title = "Paid quest", cadence = "weekly", done = 1, max = 1,
                        state = 2, accountWide = false, category = 8, cost = 20123, rewards = { ash = 20 } },
                },
            },
            trials = { champion = { best = 1000, rank = 2, total = 20, updatedAt = 90000 },
                crusader = { best = 299999899, teamSize = 2, updatedAt = 90000 } },
        } } },
    { id = "two", name = "Account two", isCurrent = false, characters = {
        { name = "Alt", realm = "Realm", class = "WARRIOR", level = 40, gold = 20000, lastSeen = 90000 },
    } },
}
local visible, dashboard, profiles, listener = {}, nil, nil, nil
local settingsGeometry, rosterGeometry
if arg[1] == "--settings-resize" then
    settingsGeometry = { width = 1040, height = 720, point = "TOPLEFT", relativePoint = "TOPLEFT", x = 48, y = -40 }
end
local Data = {}
function Data.GetRoster() return roster end
function Data.IsAccountVisible(id) return visible[id] ~= false end
function Data.SetAccountVisible(id, value) visible[id] = value; if listener then listener() end end
function Data.OnRosterChanged(callback) listener = callback end
function Data.GetProgressionRules() return { prestigeGate = 1000, tormentLadderTop = 2, tierNames = { "Normal", "Torment I" } } end
function Data.GetCurrentCharacterKey() return "guid" end
function Data.GetDashboardSettings() return dashboard end
function Data.SaveDashboardSettings(value) dashboard = value end
function Data.GetUIProfiles() return profiles or { saved = {}, characters = {} } end
function Data.SaveUIProfiles(value) profiles = value end
function Data.GetRosterPosition() return nil end
function Data.SaveRosterPosition() end
function Data.GetRosterWindow() return rosterGeometry and env.Ashoholic.UI.Clone(rosterGeometry) end
function Data.SaveRosterWindow(value)
    assert(value.width >= 1320 and value.height >= 720, "Invalid dashboard window geometry")
    rosterGeometry = env.Ashoholic.UI.Clone(value)
end
function Data.GetSettingsWindow() return settingsGeometry and env.Ashoholic.UI.Clone(settingsGeometry) end
function Data.SaveSettingsWindow(value)
    assert(value.width >= 900 and value.height >= 600, "Invalid Settings window geometry")
    settingsGeometry = env.Ashoholic.UI.Clone(value)
end
local raidBoss = { key = "raid:123", id = 123, name = "Test raid boss" }
local otherRaidBoss = { key = "raid:124", id = 124, name = "Unwatched raid boss" }
local dungeonBoss = { key = "dungeon:test", name = "Test dungeon boss" }
local raidInstance = { key = "Raids:map:1", name = "Test raid", kind = "Raids", bosses = { raidBoss, otherRaidBoss } }
local dungeonInstance = { key = "Dungeons:test", name = "Test dungeon", kind = "Dungeons", bosses = { dungeonBoss } }
local catalog = {
    { key = "Raids", name = "Raids", bosses = { raidBoss, otherRaidBoss },
        children = { { key = "Raids:exp:3", name = "Wrath", bosses = { raidBoss, otherRaidBoss }, children = { raidInstance } } } },
    { key = "Dungeons", name = "Dungeons", bosses = { dungeonBoss },
        children = { { key = "Dungeons:exp:3", name = "Wrath", bosses = { dungeonBoss }, children = { dungeonInstance } } } },
}
local watchlist = { [raidBoss.key] = true, [dungeonBoss.key] = true }
function Data.GetEncounterCatalog() return catalog end
function Data.GetEncounterWatchlist() return watchlist end
function Data.SaveEncounterWatchlist(value) watchlist = value end
local encounterPresets = {}
function Data.GetEncounterPresets() return encounterPresets end
function Data.SaveEncounterPresets(value) encounterPresets = value end
function Data.GetMinimapSettings() return { angle = 225, hidden = false } end
function Data.SaveMinimapSettings() end
local trustedPeers, syncTargets, syncFailure = {}, {}, false
local syncTransfers, cancelledTarget, fallbackTarget = {}, nil, nil
function Data.GetTrustedPeers() return trustedPeers end
function Data.GetSharedAccountNames()
    return { one = { name = "Main" }, two = { name = "Gathering" } }
end
function Data.SetTrustedPeer(key, name) trustedPeers[key] = name end
function Data.SetAccountName(id, name)
    for _, account in ipairs(roster) do if account.id == id then account.name = name end end
    if listener then listener() end
end
Data.RestoreAccountName = Data.SetAccountName
local function PeerKey(name)
    if not name:find("-", 1, true) then name = name .. "-Realm" end
    return string.lower(name)
end
local lastSelection
local addon = {
    Data = Data,
    Collectors = { Currencies = { RequestBalancesIfNeeded = Noop } },
    Integrations = { FastSwap = { Swap = Noop, GetStatus = function()
        return "Loaded.", "Marker not detected; the hook may still work."
    end } },
    Sync = { PeerKey = PeerKey, DisplayPeer = function(name) return name:match("^[^%-]+") or name end,
        Trust = function(name) trustedPeers[PeerKey(name)] = name end,
        Untrust = function(name) trustedPeers[PeerKey(name)] = nil end,
        Start = function(name, selection)
            if syncFailure then error("Cannot start sync") end
            lastSelection = selection
            syncTargets[#syncTargets + 1] = name
        end,
        StartAll = Noop,
        Cancel = function(name) cancelledTarget = name end,
        StartWithoutReply = function(name) fallbackTarget = name end,
        GetTransfers = function()
            local result = {}
            for index, transfer in ipairs(syncTransfers) do
                result[index] = {}
                for key, value in pairs(transfer) do result[index][key] = value end
                result[index].key = PeerKey(transfer.target)
            end
            return result
        end,
        GetStatus = function() return "Idle" end, Codec = { Encode = function() return "00" end } },
    Minimap = { SetIcon = Noop, Refresh = Noop },
    CloseColorPicker = Noop,
}
env.Ashoholic = addon
setfenv(assert(loadfile("AddOns\\Ashoholic\\Data\\Schema.lua")), env)("Ashoholic")

local function Load(name)
    setfenv(assert(loadfile("AddOns\\Ashoholic\\UI\\" .. name .. ".lua")), env)("Ashoholic")
end
for _, name in ipairs({ "Widgets", "Theme", "Model", "Alerts", "Roster", "Progression", "Raids",
    "Activities", "Trials", "Settings", "SettingsAppearance", "SettingsGeneral", "Window", "Dashboard" }) do
    Load(name)
end
local UI = addon.UI
if arg[1] == "--swap-visibility" or arg[1] == "--remove-character" then
    local alt = UI.Clone(roster[1].characters[1])
    alt.name, alt.isPlayer, alt.guid = "Second", false, "second-guid"
    roster[1].characters[#roster[1].characters + 1] = alt
end
local rosterScrollCheck = arg[1] == "--roster-scroll" or arg[1] == "--roster-scroll-late"
if rosterScrollCheck then
    local characters = roster[1].characters
    local player = characters[1]
    for index = 1, 12 do
        local character = UI.Clone(player)
        character.name, character.isPlayer = "Alt" .. index, false
        characters[#characters + 1] = character
    end
    if arg[1] == "--roster-scroll-late" then
        table.remove(characters, 1)
        characters[#characters + 1] = player
    end
end
UI.ShowWindow()
assert(UI.frame:IsShown())
assert(UI.model.accounts[1].characters[1].values.location == "Stormwind City")
assert(UI.model.accounts[1].characters[1].location == "Stormwind City")
assert(UI.model.accounts[2].characters[1].values.location == "Unknown")
if arg[1] == "--negative-zero" then
    local negativeZero = -1 / math.huge
    assert(negativeZero == 0 and 1 / negativeZero == -math.huge)
    local character = roster[1].characters[1]
    character.runAsh, character.runShards = negativeZero, negativeZero
    for _, format in ipairs({ "full", "compact" }) do
        UI.state.numberFormats.ash, UI.state.numberFormats.shard = format, format
        UI.ReadModel(true)
        local values = UI.model.accounts[1].characters[1].values
        assert(values.runAsh == "0" and values.runShards == "0")
    end
    assert(UI.FormatNumber(-1234) == "-1,234")
    assert(UI.FormatNumber(nil) == "Unknown")
    character.activities.cacheProgress = negativeZero
    character.activities.weeklyClaims = negativeZero
    UI.state.tab = "Activities"
    UI.Refresh()
    local cacheLine
    for _, object in ipairs(objects) do
        if object.rail and object.track and object.character and object.character.isPlayer then cacheLine = object end
    end
    assert(cacheLine and cacheLine.value:GetText() == "0 / 2 contracts")
    assert(cacheLine.rail:GetText() == "Weekly rail 0 / 2")
    cacheLine.scripts.OnEnter(cacheLine)
    local tooltip = table.concat(env.GameTooltip.lines, "\n")
    assert(tooltip:find("Contracts toward the next cache: 0 / 2", 1, true))
    assert(tooltip:find("Contracts claimed this week: 0", 1, true))
    print("Negative zero formatting checks passed.")
    return
end
if arg[1] == "--sidebar" then
    local tabs, collapse, card, accountButton = {}, nil, nil, nil
    for _, object in ipairs(objects) do
        if object.title and object.icon and object.badge then tabs[object.title] = object end
        if object.tipTitle == "Collapse sidebar" then collapse = object end
        if object.tipTitle == "Accounts to display" then accountButton = object end
        if object.definition and object.definition.field == "ash" then card = object end
    end
    assert(collapse and card and accountButton and tabs.Roster and tabs["Raids & Dungeons"])
    local heroRow
    for _, object in ipairs(objects) do
        if object.nameHit and object.character and object.character.name == "Hero" then heroRow = object end
        assert(not (object.kind == "FontString"
            and object:GetText() == "Saved observations / Hover for freshness."), "The footer hint should be removed")
    end
    assert(heroRow and not heroRow.scripts.OnEnter and heroRow.nameHit.scripts.OnEnter,
        "The roster observation tooltip must be limited to the character name")
    heroRow.character.source.itemLevelSource = "Equipped gear"
    heroRow.character.source.itemLevelUpdatedAt = 90000
    heroRow.nameHit.scripts.OnEnter(heroRow.nameHit)
    assert(env.GameTooltip.lines[1] == "Hero / observation ages")
    local itemLevelFreshness
    for _, line in ipairs(env.GameTooltip.lines) do
        if line == "Equipped item level: " .. UI.FormatLastSeen(90000) then itemLevelFreshness = true end
        assert(not line:find("Item level source", 1, true), "Roster tooltips should not show the item level source")
    end
    assert(itemLevelFreshness, "Roster tooltips should show item level freshness")
    heroRow.nameHit.scripts.OnLeave(heroRow.nameHit)
    heroRow.nameHit.scripts.OnClick(heroRow.nameHit)
    assert(UI.SelectedCharacter().name == "Hero", "Clicking the name must still select the character")
    assert(accountButton.points[1] == "TOPRIGHT" and accountButton.points[2] == -218
        and accountButton.points[3] == -14)
    accountButton.scripts.OnClick(accountButton)
    local accountMenu
    for _, object in ipairs(objects) do
        if object.points and object.points[2] == accountButton then accountMenu = object end
    end
    assert(accountMenu and accountMenu:IsShown() and accountMenu.points[3] == "BOTTOMRIGHT")
    accountButton.scripts.OnClick(accountButton)
    local frame = UI.frame
    local sidebar = collapse.parent
    local page = env.AshoholicLiveRosterScroll.parent
    local originalWidth, originalHeight = frame:GetWidth(), frame:GetHeight()
    assert(UI.state.sidebarSide == "left" and not UI.state.sidebarCollapsed)
    assert(sidebar:GetWidth() == 188 and page:GetWidth() == 1084)
    assert(page.points[2] == 212 and card:GetHeight() == 42)
    local expandedCardWidth = card:GetWidth()

    collapse.scripts.OnClick(collapse)
    assert(UI.state.sidebarCollapsed and sidebar:GetWidth() == 62)
    assert(page:GetWidth() == 1210 and page.points[2] == 86)
    assert(frame:GetWidth() == originalWidth and frame:GetHeight() == originalHeight)
    assert(card:GetWidth() > expandedCardWidth and not tabs.Roster.text:IsShown())
    assert(dashboard.state.sidebarCollapsed)

    UI.UpdateAlerts = function() UI.badges.Raids, UI.badges.Activities = 7, 3 end
    UI.Refresh()
    assert(tabs["Raids & Dungeons"].badge:GetText() == "" and tabs.Activities.badge:GetText() == "3")
    local activityBadge = tabs.Activities.badgeFrame
    assert(activityBadge:IsShown() and activityBadge.points[1] == "TOPRIGHT"
        and not tabs["Raids & Dungeons"].badgeFrame:IsShown(),
        "Collapsed alerts must show a badge on the icon, except for raids")
    tabs.Activities.scripts.OnEnter(tabs.Activities)
    assert(env.GameTooltip.lines[2] == "Alerts: 3")
    tabs.Activities.scripts.OnLeave(tabs.Activities)
    local smallWidth = activityBadge:GetWidth()
    UI.UpdateAlerts = function() UI.badges.Raids, UI.badges.Activities = 7, 123 end
    UI.Refresh()
    assert(activityBadge.text:GetText() == "123" and activityBadge:GetWidth() > smallWidth,
        "A larger alert count must fit inside the rounded badge")
    UI.UpdateAlerts = function() UI.badges.Raids, UI.badges.Activities = 7, 0 end
    UI.Refresh()
    assert(not activityBadge:IsShown(), "A zero alert count must hide the badge")
    UI.UpdateAlerts = function() UI.badges.Raids, UI.badges.Activities = 7, 3 end
    UI.Refresh()
    tabs["Raids & Dungeons"].scripts.OnEnter(tabs["Raids & Dungeons"])
    assert(env.GameTooltip.lines[1] == "Raids & Dungeons" and not env.GameTooltip.lines[2])
    tabs["Raids & Dungeons"].scripts.OnLeave(tabs["Raids & Dungeons"])

    UI.ShowSettings("Tabs & Views")
    local right
    for _, object in ipairs(objects) do
        if object.parent == UI.Settings.bodies["Tabs & Views"] and object.value == "right" then right = object end
    end
    assert(right)
    right.scripts.OnClick(right)
    assert(UI.state.sidebarSide == "right" and sidebar.points[1] == "TOPRIGHT")
    assert(page.points[2] == 24 and frame:GetWidth() == originalWidth)
    assert(accountButton.points[2] == -218 and accountMenu.points[2] == accountButton)
    assert(dashboard.state.sidebarSide == "right")
    UI.Profiles.Use("Default")
    assert(UI.state.sidebarSide == "right" and UI.state.sidebarCollapsed)

    dashboard = UI.Clone(dashboard)
    UI.state.sidebarSide, UI.state.sidebarCollapsed = "left", false
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.state.sidebarSide == "right" and UI.state.sidebarCollapsed)
    collapse.scripts.OnClick(collapse)
    assert(not UI.state.sidebarCollapsed and sidebar:GetWidth() == 188)
    assert(page:GetWidth() == 1084 and page.points[2] == 24)
    assert(activityBadge:IsShown() and activityBadge.points[1] == "RIGHT",
        "Expanded alerts must sit at the right of the tab label")

    local cardValueTop = card.value.points[3]
    UI.state.currencyIconSize = 22
    UI.Refresh()
    assert(card:GetHeight() == 42 and card.value.points[3] == cardValueTop)
    assert(page.points[3] == -112, "Changing icon size must not move the page")
    UI.state.currencyIconSize = 16
    UI.Refresh()
    assert(card:GetHeight() == 42 and page.points[3] == -112)

    UI.state.tab = "Activities"
    UI.Refresh()
    local cacheLine
    for _, object in ipairs(objects) do
        if object.rail and object.track and object.character then cacheLine = object; break end
    end
    assert(cacheLine and cacheLine.rail.points[3] == -18,
        "Narrow account panels must put the rail on a separate line")
    assert(cacheLine.track.points[3] == -38)
    frame:SetSize(1520, 720)
    assert(cacheLine.rail.points[3] == -1 and cacheLine.track.points[3] == -20,
        "Wider panels must restore the single-line cache layout")
    frame:SetSize(originalWidth, originalHeight)

    UI.state.hiddenTabs.Activities = true
    UI.Refresh()
    assert(not tabs.Activities:IsShown())
    UI.state.tab = "Raids"
    UI.Refresh()
    assert(env.AshoholicLiveRaidMatrix:GetWidth() > 0)
    UI.state.raidsFocus = true
    UI.Refresh()
    assert(not card:IsShown())
    UI.state.raidsFocus = false
    UI.Refresh()
    assert(card:IsShown())
    print("Sidebar layout, badges, preferences and focus checks passed.")
    return
end
if arg[1] == "--scrollbars" then
    local function Near(a, b) assert(math.abs(a - b) < 0.00001) end
    local function Check(scroll)
        local name = scroll:GetName()
        local bar = env[name .. "ScrollBar"]
        local up, down = env[name .. "ScrollBarScrollUpButton"], env[name .. "ScrollBarScrollDownButton"]
        assert(bar and bar:GetThumbTexture().texture == UI.WHITE)
        assert(not up:IsShown() and not down:IsShown())
        scroll.scripts.OnScrollRangeChanged(scroll, 0, 0)
        assert(not bar:IsShown() and not bar:GetThumbTexture():IsShown())
        scroll.scripts.OnScrollRangeChanged(scroll, 0, 0.5)
        assert(bar:IsShown() and bar:GetThumbTexture():IsShown(), "A fractional scroll range must remain usable")
        scroll.scripts.OnScrollRangeChanged(scroll, 0, 0)
        env.ScrollFrame_OnScrollRangeChanged(scroll, nil, 200)
        up:Show()
        down:Show()
        scroll.scripts.OnScrollRangeChanged(scroll, 0, 200)
        assert(bar:IsShown() and not up:IsShown() and not down:IsShown())
        bar:SetValue(100)
        assert(scroll:GetVerticalScroll() == 100)
        bar.scripts.OnMouseWheel(bar, 1)
        assert(bar:GetValue() == 70 and scroll:GetVerticalScroll() == 70)
        scroll.scripts.OnScrollRangeChanged(scroll, 0, 0)
        assert(not bar:IsShown())
        return bar
    end
    local rosterBar = Check(env.AshoholicLiveRosterScroll)
    UI.ShowSettings("Themes")
    local settingsBar = Check(env.AshoholicThemeGallery)
    UI.Dialog("Scrollbar test", "Long text", { box = "Example" })
    local dialogBar = Check(env.AshoholicDialogInputScroll)
    UI.GOLD[1], UI.GOLD[2], UI.GOLD[3] = 0.2, 0.5, 0.9
    UI.ApplyAppearance()
    for _, bar in ipairs({ rosterBar, settingsBar, dialogBar }) do
        Near(bar:GetThumbTexture().vertexColor[1], 0.2)
        Near(bar:GetThumbTexture().vertexColor[2], 0.5)
        Near(bar:GetThumbTexture().vertexColor[3], 0.9)
    end
    print("Vertical scrollbar skin, visibility, scrolling and repaint checks passed.")
    return
end
if arg[1] == "--resize-grips" then
    UI.ShowSettings("Themes")
    local function Near(a, b) assert(math.abs(a - b) < 0.00001) end
    for _, frame in ipairs({ UI.frame, UI.settingsFrame }) do
        for _, handle in ipairs(frame.resizeHandles) do
            local pixel = assert(handle.resizeGripParts[1])
            Near(pixel.vertexColor[1], UI.GOLD[1] * 0.6)
            handle.scripts.OnEnter(handle)
            assert(env.GameTooltip:IsOwned(handle), "Grip must retain its tooltip")
            Near(pixel.vertexColor[1], UI.GOLD[1] * 0.6 + (1 - UI.GOLD[1] * 0.6) * 0.4)
            handle.scripts.OnLeave(handle)
            Near(pixel.vertexColor[1], UI.GOLD[1] * 0.6)
        end
    end
    UI.GOLD[1], UI.GOLD[2], UI.GOLD[3] = 0.2, 0.5, 0.9
    UI.ApplyAppearance()
    for _, frame in ipairs({ UI.frame, UI.settingsFrame }) do
        local handle = frame.resizeHandles[1]
        local pixel = handle.resizeGripParts[1]
        Near(pixel.vertexColor[1], 0.12)
        Near(pixel.vertexColor[2], 0.3)
        Near(pixel.vertexColor[3], 0.54)
        handle.scripts.OnEnter(handle)
        frame.maximizeButton.scripts.OnClick(frame.maximizeButton)
        assert(not handle.mouseEnabled and not handle.resizeGripHovered)
        Near(pixel.vertexColor[1], 0.12)
        frame.maximizeButton.scripts.OnClick(frame.maximizeButton)
        assert(handle.mouseEnabled)
    end
    print("Resize grips follow theme colors and preserve hover/disabled behavior.")
    return
end
if arg[1] == "--dashboard-alignment" then
    local frame = UI.frame
    local sidebar
    for _, object in ipairs(objects) do
        if object.tipTitle == "Collapse sidebar" then sidebar = object.parent; break end
    end
    assert(sidebar, "The dashboard sidebar must exist")
    local function Bottom(widget) return widget:GetTop() - widget:GetHeight() end
    local function Check(tab, name)
        UI.state.tab = tab
        UI.Refresh()
        local scroll = assert(env[name])
        assert(math.abs(Bottom(scroll) - Bottom(sidebar)) < 0.001,
            tab .. " content must align with the sidebar bottom")
        return scroll
    end
    local function CheckFooter(scroll, prefix)
        local footer
        for label in pairs(UI.labels) do
            if label.parent == scroll.parent and label:GetText():find(prefix, 1, true) == 1 then
                footer = label
                break
            end
        end
        assert(footer and footer:GetTop() < Bottom(sidebar)
            and footer:GetTop() - footer:GetStringHeight() >= Bottom(frame)
            and footer:GetStringWidth() <= footer:GetWidth(),
            prefix .. " footer must remain visible below the aligned content")
    end
    local function CheckAll()
        local rosterScroll = Check("Roster", "AshoholicLiveRosterScroll")
        local rosterBar = rosterScroll.parent.horizontalBar
        assert(rosterBar:GetTop() <= Bottom(sidebar)
            and Bottom(rosterBar) >= Bottom(frame), "The roster horizontal bar must remain below the viewport")
        local raid = Check("Raids", "AshoholicLiveRaidMatrix")
        CheckFooter(raid, "Raids: saved weekly loot status")
        assert(math.abs(Bottom(env.AshoholicLiveRaidPicker) - Bottom(sidebar)) < 0.001,
            "The raid selection viewport must align too")
        local activities = Check("Activities", "AshoholicActivityScroll")
        local activityFooter
        for label in pairs(UI.labels) do
            if label.parent == activities.parent and (label:GetText():find("Daily reset", 1, true) == 1
                or label:GetText():find("Reset times appear", 1, true) == 1) then activityFooter = label end
        end
        assert(activityFooter and activityFooter:GetTop() < Bottom(sidebar)
            and activityFooter:GetTop() - activityFooter:GetStringHeight() >= Bottom(frame)
            and activityFooter:GetStringWidth() <= activityFooter:GetWidth(),
            "The activity footer must remain visible below the aligned content")
        local progression = Check("Progression", "AshoholicProgressionScroll")
        CheckFooter(progression, "Informational only.")
        local ladder
        for surface in pairs(UI.surfaces) do
            if surface.parent == progression.parent and surface.points[2] == 0
                and surface.points[3] == -57 then ladder = surface end
        end
        assert(ladder and math.abs(Bottom(ladder) - Bottom(sidebar)) < 0.001,
            "The Torment ladder must align with the Prestige viewport")
        local trials = Check("Trials", "AshoholicTrialScroll")
        CheckFooter(trials, "Season:")
    end
    CheckAll()
    frame:SetSize(1520, 920)
    CheckAll()
    UI.state.sidebarSide, UI.state.sidebarCollapsed = "right", true
    UI.state.classIcons, UI.state.classIconSize = true, 24
    UI.state.fontDelta = 6
    UI.ApplyAppearance()
    CheckAll()
    frame:SetSize(1320, 720)
    UI.state.fontDelta = 20
    UI.state.fontRoles = { hint = { delta = 20 }, body = { delta = 20 } }
    UI.ApplyAppearance()
    CheckAll()
    UI.state.rosterFocus = true
    Check("Roster", "AshoholicLiveRosterScroll")
    UI.state.rosterFocus, UI.state.raidsFocus = false, true
    Check("Raids", "AshoholicLiveRaidMatrix")
    print("Dashboard content and sidebar bottom alignment checks passed.")
    return
end
if arg[1] == "--raid-indent" then
    raidBoss.name = string.rep("Long boss name ", 15)
    UI.state.tab = "Raids"
    local function FindRow(instance, boss)
        for _, object in ipairs(objects) do
            if object.instance == instance and object.boss == boss and object:IsVisible() then
                return object
            end
        end
        error("Encounter row not found")
    end
    for _, grouped in ipairs({ false, true, false }) do
        UI.raidView.groupByExpansion = grouped
        UI.Refresh()
        for _, entry in ipairs({ { raidInstance, raidBoss }, { dungeonInstance, dungeonBoss } }) do
            local parent = FindRow(entry[1], nil)
            local boss = FindRow(entry[1], entry[2])
            assert(boss.name.points[2] == parent.name.points[2] + 14)
            assert(boss.name.points[2] + boss.name:GetWidth() < boss.cells[1].points[2],
                "Boss names must stay inside the encounter column")
            assert(parent.metadata.points[2] + parent.metadata:GetWidth() < boss.cells[1].points[2])
        end
    end
    print("Raid and dungeon boss indentation checks passed.")
    return
end
if arg[1] == "--dashboard-resize" then
    local frame = UI.frame
    local corner = frame.resizeHandles[4]
    local scale = frame:GetScale()
    frame:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 25, -30)
    corner.scripts.OnMouseDown(corner, "LeftButton")
    assert(frame.sizingCorner == "BOTTOMRIGHT")
    frame:SetSize(1520, 920)
    corner.scripts.OnMouseUp(corner, "LeftButton")
    assert(rosterGeometry.width == 1520 and rosterGeometry.height == 920)
    assert(frame:GetScale() == scale)
    assert(env.AshoholicLiveRosterScroll:GetHeight() == 684)
    assert(env.AshoholicLiveRosterScroll:GetWidth() == 902)

    local viewports = {
        { "Activities", "AshoholicActivityScroll", 677, 1258 },
        { "Progression", "AshoholicProgressionScroll", 711, 619 },
        { "Raids", "AshoholicLiveRaidMatrix", 633, 902 },
        { "Trials", "AshoholicTrialScroll", 670, 1258 },
    }
    for _, item in ipairs(viewports) do
        UI.state.tab = item[1]
        UI.Refresh()
        assert(env[item[2]]:GetHeight() == item[3], item[1] .. " viewport must grow")
        assert(env[item[2]]:GetWidth() == item[4], item[1] .. " viewport must widen")
    end
    UI.state.tab = "Raids"
    UI.state.raidsFocus = true
    UI.Refresh()
    assert(env.AshoholicLiveRaidMatrix:GetHeight() == 685, "Focus must retain its extra height")
    UI.state.raidsFocus = false

    local maximize = frame.maximizeButton
    maximize.scripts.OnClick(maximize)
    assert(maximize.IsMaximized())
    assert(math.abs(frame:GetWidth() * frame:GetScale() - (env.UIParent:GetWidth() - 32)) < 0.001)
    assert(rosterGeometry.width == 1520 and rosterGeometry.height == 920)
    for _, handle in ipairs(frame.resizeHandles) do assert(handle.mouseEnabled == false) end
    maximize.scripts.OnClick(maximize)
    assert(frame:GetWidth() == 1520 and frame:GetHeight() == 920)
    local point, _, relativePoint, x, y = frame:GetPoint()
    assert(point == "TOPLEFT" and relativePoint == "TOPLEFT" and x == 25 and y == -30)
    frame:Hide()
    UI.ShowWindow()
    assert(frame:GetWidth() == 1520 and frame:GetHeight() == 920)
    corner.scripts.OnMouseDown(corner, "RightButton")
    assert(frame:GetWidth() == 1320 and frame:GetHeight() == 720)
    assert(rosterGeometry.width == 1320 and rosterGeometry.height == 720)
    frame.minimumSizeDrift = true
    maximize.scripts.OnClick(maximize)
    assert(maximize.IsMaximized() and rosterGeometry.width == 1320 and rosterGeometry.height == 720)
    maximize.scripts.OnClick(maximize)
    frame.minimumSizeDrift = false
    for _, handle in ipairs(frame.resizeHandles) do
        handle.scripts.OnMouseDown(handle, "LeftButton")
        assert(frame.sizingCorner == handle.points[1])
        handle.scripts.OnMouseUp(handle, "LeftButton")
    end
    UI.state.scale = 1.5
    UI.ApplyScale()
    maximize.scripts.OnClick(maximize)
    assert(frame:GetWidth() >= 1320 and frame:GetHeight() >= 720)
    assert(math.abs(frame:GetWidth() * frame:GetScale() - 1888) < 0.001)
    assert(math.abs(frame:GetHeight() * frame:GetScale() - 1048) < 0.001)
    maximize.scripts.OnClick(maximize)
    assert(frame:GetScale() == 1.5, "Restore must retain the user's normal scale")

    local detachCount = 0
    addon.Integrations.Nexus = { Detach = function(restore)
        assert(restore, "Resizing and maximizing must restore the free position first")
        detachCount = detachCount + 1
        frame:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 25, -30)
    end }
    frame:SetPoint("TOPLEFT", env.UIParent, "BOTTOMLEFT", 500, 500)
    corner.scripts.OnMouseDown(corner, "RightButton")
    assert(detachCount == 1 and rosterGeometry.relativePoint == "TOPLEFT" and rosterGeometry.x == 25)
    maximize.scripts.OnClick(maximize)
    assert(detachCount == 2 and rosterGeometry.relativePoint == "TOPLEFT")
    UI.RestoreRosterWindow()
    for _, handle in ipairs(frame.resizeHandles) do assert(handle.mouseEnabled == true) end
    print("Dashboard resizing, tab viewports and maximize/restore checks passed.")
    return
end
if arg[1] == "--settings-resize" then
    local function Click(button) button.scripts.OnClick(button) end
    local function Near(a, b) assert(math.abs(a - b) < 0.00001) end
    UI.ShowSettings("Accounts")
    local frame = UI.settingsFrame
    assert(frame:GetWidth() == 1040 and frame:GetHeight() == 720,
        "Settings must load its saved normal dimensions")
    local point, _, relativePoint, x, y = frame:GetPoint()
    assert(point == "TOPLEFT" and relativePoint == "TOPLEFT" and x == 48 and y == -40)
    local corner = frame.resizeHandles[4]
    local theme, fontSize = UI.CaptureTheme(), UI.state.fontDelta
    local scale = frame:GetScale()
    corner.scripts.OnMouseDown(corner, "LeftButton")
    assert(frame.sizingCorner == "BOTTOMRIGHT")
    frame:SetSize(1220, 820)
    local accounts = env.AshoholicSettingsAccounts
    assert(accounts:GetHeight() == 560 and accounts:GetWidth() == 954,
        "Resizing must expand the account viewport in both dimensions")
    local current
    for _, object in ipairs(objects) do
        if object.account and object.account.isCurrent and object.characters then current = object end
    end
    assert(current and current:GetWidth() == 948 and current.name:GetWidth() == 465)
    corner.scripts.OnMouseUp(corner, "LeftButton")
    assert(not frame.sizing and not frame.sizingCorner)
    assert(settingsGeometry.width == 1220 and settingsGeometry.height == 820)
    Near(frame:GetScale(), scale)
    assert(UI.state.fontDelta == fontSize and UI.SameTheme(theme, UI.CaptureTheme()))

    local maximize = frame.maximizeButton
    Click(maximize)
    Near(frame:GetScale(), scale)
    Near(frame:GetWidth() * scale, env.UIParent:GetWidth() - 32)
    Near(frame:GetHeight() * scale, env.UIParent:GetHeight() - 32)
    for _, handle in ipairs(frame.resizeHandles) do assert(handle.mouseEnabled == false) end
    corner.scripts.OnMouseDown(corner, "RightButton")
    assert(maximize.IsMaximized() and settingsGeometry.width == 1220)
    UI.HideSettings()
    assert(settingsGeometry.width == 1220 and settingsGeometry.height == 820,
        "Closing maximized Settings must not save its temporary dimensions")
    UI.ShowSettings("Themes")
    assert(maximize.IsMaximized())
    local gallery = env.AshoholicThemeGallery
    assert(gallery:GetHeight() == frame:GetHeight() - 250)
    local thirdCard
    for _, object in ipairs(objects) do
        if object.value == UI.THEMES[3].name and object.parent == gallery.child then thirdCard = object end
    end
    assert(thirdCard and thirdCard.points[2] == 640,
        "A wider gallery must use more than the original two columns")
    Click(maximize)
    assert(frame:GetWidth() == 1220 and frame:GetHeight() == 820)
    point, _, relativePoint, x, y = frame:GetPoint()
    assert(point == "TOPLEFT" and relativePoint == "TOPLEFT" and x == 48 and y == -40)

    UI.ShowSettings("Customize Theme")
    assert(env.AshoholicThemeEditor:GetHeight() == 536)
    UI.state.fontDelta = 2
    UI.ApplyAppearance()
    assert(env.AshoholicThemeEditor:GetHeight() == 534,
        "Larger footer text must reserve space instead of overlapping the editor buttons")
    UI.state.fontDelta = fontSize
    UI.ApplyAppearance()
    UI.ShowSettings("Help")
    assert(env.AshoholicSettingsHelp:GetHeight() == 640)
    assert(env.AshoholicSettingsHelp.child:GetWidth() == 954)
    UI.ShowSettings("Sync")
    assert(env.AshoholicSyncPage:GetHeight() == 640)
    frame.search:SetText("font")
    frame.search.scripts.OnTextChanged(frame.search)
    assert(frame.searchResults:GetHeight() == 640 and frame.searchResults.rows[1]:GetWidth() == 950)
    local pooled = #objects
    frame:SetSize(1320, 900)
    frame:SetSize(1220, 820)
    assert(#objects == pooled, "Dragging must reuse page and search controls")
    assert(frame.search:GetText() == "font" and frame.searchResults:IsShown())

    UI.ApplyPreset(UI.THEMES[2])
    assert(frame:GetWidth() == 1220 and frame:GetHeight() == 820)
    assert(settingsGeometry.width == 1220, "Applying a theme must not replace window geometry")
    UI.RememberTheme()
    corner.scripts.OnMouseDown(corner, "RightButton")
    assert(frame:GetWidth() == 900 and frame:GetHeight() == 600)
    assert(settingsGeometry.width == 900 and settingsGeometry.height == 600)
    Near(frame:GetScale(), scale)
    point, _, relativePoint, x, y = frame:GetPoint()
    assert(point == "TOPLEFT" and relativePoint == "TOPLEFT" and x == 48 and y == -40,
        "Reset size must preserve normal placement")
    frame.minimumSizeDrift = true
    corner.scripts.OnMouseDown(corner, "RightButton")
    assert(settingsGeometry.width == 900 and settingsGeometry.height == 600,
        "Frame rounding at minimum size must save valid dimensions")
    Click(maximize)
    assert(maximize.IsMaximized(), "Frame rounding at minimum size must not block maximizing")
    Click(maximize)
    frame.minimumSizeDrift = false
    for _, handle in ipairs(frame.resizeHandles) do
        handle.scripts.OnMouseDown(handle, "LeftButton")
        assert(frame.sizingCorner == handle.points[1], "Each corner must resize from its own edge")
        handle.scripts.OnMouseUp(handle, "LeftButton")
    end

    corner.scripts.OnMouseDown(corner, "LeftButton")
    frame:SetSize(4000, 3000)
    corner.scripts.OnMouseUp(corner, "LeftButton")
    assert(frame:GetWidth() * frame:GetScale() <= env.UIParent:GetWidth() - 32 + 0.001)
    assert(frame:GetHeight() * frame:GetScale() <= env.UIParent:GetHeight() - 32 + 0.001)
    env.UIParent:SetSize(1024, 768)
    assert(frame:GetWidth() * frame:GetScale() <= 992.001)
    assert(frame:GetHeight() * frame:GetScale() <= 736.001)
    assert(frame.minWidth == 900 and frame.minHeight == 600)
    corner.scripts.OnMouseDown(corner, "LeftButton")
    UI.HideSettings()
    assert(not frame.sizing and not frame.sizingCorner, "Closing during a resize must stop and save it")
    UI.ShowSettings("Accounts")
    assert(frame:GetWidth() == settingsGeometry.width and frame:GetHeight() == settingsGeometry.height)
    assert(UI.frame:GetWidth() == 1320 and UI.frame:GetHeight() == 720,
        "This pilot must not resize the dashboard")
    print("Resizable Settings geometry, maximize/restore and reflow checks passed.")
    return
end
if arg[1] == "--roster-gold" then
    UI.ShowSettings("Numbers & Currency")
    local body = UI.Settings.bodies["Numbers & Currency"]
    local toggle
    for _, object in ipairs(objects) do
        if object.parent == body and object.text
            and object.text:GetText() == "Show silver and copper in Roster" and object.checkboxState then
            toggle = object
            break
        end
    end
    assert(toggle)
    local hero = roster[1].characters[1]
    hero.gold = 123456789
    toggle.scripts.OnClick(toggle)
    assert(not UI.state.rosterGoldDenominations)
    local heroView = UI.model.accounts[1].characters[1]
    assert(heroView.values.gold == "12,345g" and heroView.sortValues.gold == 123456789)
    local heroRow
    for _, object in ipairs(objects) do
        if object.swap and object.character and object.character.name == "Hero" and object:IsShown() then
            heroRow = object
            break
        end
    end
    assert(heroRow)
    heroRow.nameHit.scripts.OnEnter(heroRow.nameHit)
    local exactGold
    for _, line in ipairs(env.GameTooltip.lines) do
        if line == "Gold: 12,345g 67s 89c" then exactGold = true end
    end
    assert(exactGold)
    heroRow.nameHit.scripts.OnLeave(heroRow.nameHit)
    assert(UI.FormatCopper(9999, false, true) == "0g")
    assert(UI.FormatCopper(nil, false, true) == "Unknown")
    assert(UI.FormatCopper(123456789) == "12,345g 67s 89c")
    assert(UI.Profiles.Capture().options.rosterGoldDenominations == false)
    UI.state.rosterGoldDenominations = true
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.state.rosterGoldDenominations == false)
    UI.state.numberFormats.gold = "compact"
    assert(UI.FormatCopper(123456789, false, true) == "12.35Kg")
    UI.state.goldDenominations = "icons"
    assert(UI.FormatCopper(9999, false, true):find("UI%-GoldIcon"))
    toggle.scripts.OnClick(toggle)
    assert(UI.state.rosterGoldDenominations)
    toggle.scripts.OnClick(toggle)
    assert(not UI.state.rosterGoldDenominations)
    UI.Settings.sections["Numbers & Currency"].reset()
    assert(UI.state.rosterGoldDenominations)
    print("Roster gold display checks passed.")
    return
end
if arg[1] == "--sync-order" then
    syncTransfers[1] = { target = "Alpha", send = "No reply", receive = "No reply", canRetry = true }
    syncTransfers[2] = { target = "Bravo", send = "Checking peer", receive = "Waiting for peer", active = true }
    syncTransfers[3] = { target = "Zulu", send = "Queued", receive = "Receiving", active = true, progressOrder = 1 }
    syncTransfers[4] = { target = "Charlie", send = "Sending", receive = "Stalled - no progress", active = true,
        progressOrder = 2 }
    syncTransfers[5] = { target = "Delta", send = "Queued", receive = "Waiting for account", active = true }
    UI.ShowSettings("Sync")
    local inner = env.AshoholicSyncTransfers
    local open
    for _, object in ipairs(objects) do
        if object.text and object.text:GetText() == "Open monitor" then open = object end
    end
    assert(open)
    open.scripts.OnClick(open)
    local monitor = env.AshoholicSyncMonitor
    local monitorScroll = env.AshoholicSyncMonitorScroll
    local function CheckOrder(parent, expected)
        local found = {}
        for _, object in ipairs(objects) do
            if object.parent == parent and object.target and object.sendBar and object:IsShown() then
                found[#found + 1] = object
            end
        end
        table.sort(found, function(left, right) return left.points[3] > right.points[3] end)
        assert(#found == #expected)
        for index, name in ipairs(expected) do
            assert(found[index].target == name, "Wrong sync order at position " .. index)
        end
        return found
    end
    local expected = { "Charlie", "Zulu", "Delta", "Alpha", "Bravo" }
    local compact = CheckOrder(inner.child, expected)
    local expanded = CheckOrder(monitorScroll.child, expected)
    expanded[1].cancel.scripts.OnClick()
    assert(cancelledTarget == "Charlie", "Reordered actions must target the displayed peer")
    syncTransfers[3].receive = "Stalled - no progress"
    syncTransfers[4].send = "Waiting for import confirmation"
    monitor.scripts.OnUpdate(monitor, 0.5)
    expected = { "Zulu", "Delta", "Charlie", "Alpha", "Bravo" }
    CheckOrder(inner.child, expected)
    CheckOrder(monitorScroll.child, expected)
    syncTransfers[2].send = "Sending"
    syncTransfers[2].progressOrder = 3
    monitor.scripts.OnUpdate(monitor, 0.5)
    expected = { "Bravo", "Zulu", "Delta", "Charlie", "Alpha" }
    compact = CheckOrder(inner.child, expected)
    expanded = CheckOrder(monitorScroll.child, expected)
    compact[1].cancel.scripts.OnClick()
    assert(cancelledTarget == "Bravo", "Pooled rows must use their current peer after reordering")
    syncTransfers[3].send, syncTransfers[3].progressOrder = "Sending", 4
    monitor.scripts.OnUpdate(monitor, 0.5)
    expected = { "Zulu", "Bravo", "Delta", "Charlie", "Alpha" }
    CheckOrder(inner.child, expected)
    CheckOrder(monitorScroll.child, expected)
    print("Active, queued and recent sync ordering in both views checks passed.")
    return
end
if arg[1] == "--sync-scroll" then
    syncTransfers[1] = { target = "First", send = "No reply", receive = "No reply",
        canRetry = true, canFallback = true }
    syncTransfers[2] = { target = "Second", send = "Waiting for reply", receive = "Waiting for account", active = true }
    UI.ShowSettings("Sync")
    local outer, inner = env.AshoholicSyncPage, env.AshoholicSyncTransfers
    local first, second, custom
    for _, object in ipairs(objects) do
        if object.target == "First" and object.sendBar then first = object end
        if object.target == "Second" and object.sendBar then second = object end
        if object.text and object.text:GetText() == "( ) Custom" then custom = object end
    end
    assert(first and second and custom)
    syncTransfers[1].elapsedSeconds = 12
    syncTransfers[1].probeQueuePosition = 3
    syncTransfers[2].elapsedSeconds = 65
    syncTransfers[2].sendWaitSeconds, syncTransfers[2].sendWaitKind = 8.2, "reply timeout"
    syncTransfers[2].receiveWaitSeconds, syncTransfers[2].receiveWaitKind = 119.2, "idle timeout"
    UI.Settings.bodies.Sync.Refresh()
    assert(first.detail:GetText():find("Elapsed 0:12", 1, true))
    assert(first.detail:GetText():find("queued (#3)", 1, true))
    assert(second.send:GetText():find("reply timeout in 0:09", 1, true))
    assert(not second.detail:GetText():find("Receive idle timeout", 1, true),
        "Receive timeout should be hidden while progress is normal")
    assert(custom.points[2] + custom:GetWidth() <= outer:GetWidth(), "Custom card must fit inside the page viewport")
    assert(inner:GetWidth() + UI.SCROLLBAR_WIDTH <= outer:GetWidth(), "Progress scrollbar needs a separate visible gutter")
    assert(not first.mouseEnabled and not first.retry.mouseEnabled, "Off-page progress rows must not capture input")
    local transferTop = -inner.points[3]
    outer:SetVerticalScroll(transferTop - 200)
    outer.scripts.OnVerticalScroll(outer, outer:GetVerticalScroll())
    assert(first.mouseEnabled and first.retry.mouseEnabled, "A visible row and button must accept input")
    inner:SetVerticalScroll(60)
    inner.scripts.OnVerticalScroll(inner, 60)
    assert(first.mouseEnabled and first.hitInsets[3] == 60, "Partially visible row must clip its top hit area")
    assert(not first.retry.mouseEnabled and second.cancel.mouseEnabled, "Clipped buttons must not capture clicks")
    env.GameTooltip:SetOwner(first)
    inner:SetVerticalScroll(116)
    inner.scripts.OnVerticalScroll(inner, 116)
    assert(not first.mouseEnabled and not env.GameTooltip:IsShown(), "Scrolling away must hide the old tooltip")
    assert(second.mouseEnabled and second.cancel.mouseEnabled, "Visible rows must remain interactive")
    inner:SetVerticalScroll(0)
    outer:SetVerticalScroll(transferTop + 100)
    outer.scripts.OnVerticalScroll(outer, outer:GetVerticalScroll())
    assert(first.mouseEnabled and first.hitInsets[3] == 100, "Outer viewport must also clip row hit areas")
    assert(not first.retry.mouseEnabled, "A button outside the outer page must not capture input")
    local openMonitor
    for _, object in ipairs(objects) do
        if object.text and object.text:GetText() == "Open monitor" then openMonitor = object end
    end
    assert(openMonitor)
    openMonitor.scripts.OnClick(openMonitor)
    local monitor = assert(env.AshoholicSyncMonitor)
    local monitorScroll = assert(env.AshoholicSyncMonitorScroll)
    local monitorFirst, monitorSecond
    for _, object in ipairs(objects) do
        if object.parent == monitorScroll.child then
            if object.target == "First" then monitorFirst = object end
            if object.target == "Second" then monitorSecond = object end
        end
    end
    assert(monitorFirst and monitorSecond and monitor:IsShown())
    assert(monitorSecond.detail:GetText():find("Elapsed 1:05", 1, true))
    assert(monitorSecond.send:GetText():find("reply timeout in 0:09", 1, true))
    monitorFirst.retry.scripts.OnClick()
    assert(syncTargets[#syncTargets] == "First")
    monitorSecond.cancel.scripts.OnClick()
    assert(cancelledTarget == "Second")
    UI.HideSettings()
    syncTransfers[2].sent, syncTransfers[2].sendTotal = 3, 10
    syncTransfers[2].elapsedSeconds, syncTransfers[2].sendWaitSeconds = 66, 7.2
    monitor.scripts.OnUpdate(monitor, 0.5)
    assert(monitorSecond.send:GetText():find("3/10 chunks", 1, true),
        "Monitor must keep refreshing after Settings closes")
    assert(monitorSecond.send:GetText():find("reply timeout in 0:08", 1, true))
    assert(monitorSecond.detail:GetText():find("Elapsed 1:06", 1, true))
    syncTransfers[2].receive = "Stalled - no progress"
    syncTransfers[2].receiveStalledSeconds, syncTransfers[2].receiveWaitSeconds = 30, 90
    monitor.scripts.OnUpdate(monitor, 0.5)
    assert(second.receive:GetText():find("Stalled - no progress", 1, true))
    assert(monitorSecond.receive:GetText():find("Stalled - no progress", 1, true))
    assert(monitorSecond.detail:GetText():find("No new chunks for 0:30.", 1, true))
    assert(monitorSecond.detail:GetText():find("Receive idle timeout in 1:30", 1, true))
    assert(second.detail:GetText():find("Receive idle timeout in 1:30", 1, true))
    syncTransfers[2].send = "Peer not responding"
    syncTransfers[2].sendWaitSeconds, syncTransfers[2].sendWaitKind = 120, "paused send timeout"
    monitor.scripts.OnUpdate(monitor, 0.5)
    assert(monitorSecond.send:GetText():find("Peer not responding", 1, true))
    assert(monitorSecond.send:GetText():find("paused send timeout in 2:00", 1, true))
    assert(second.send:GetText():find("Peer not responding", 1, true))
    syncTransfers[2].receive, syncTransfers[2].canRetry = "Transfer timed out", true
    syncTransfers[2].receiveStalledSeconds, syncTransfers[2].receiveWaitSeconds = nil, nil
    syncTransfers[2].receiveWaitKind = nil
    monitor.scripts.OnUpdate(monitor, 0.5)
    assert(not monitorSecond.retry:IsShown(), "Retry must wait for the other direction to finish")
    syncTransfers[2].active = false
    monitor.scripts.OnUpdate(monitor, 0.5)
    assert(monitorSecond.retry:IsShown() and second.retry:IsShown())
    monitor:SetSize(1100, 700)
    assert(math.abs(monitorSecond.sendBar.fill:GetWidth()
        - monitorSecond.sendBar.fullWidth * 0.3) < 0.001)
    for _, handle in ipairs(monitor.resizeHandles) do
        handle.scripts.OnMouseDown(handle, "LeftButton")
        assert(monitor.sizingCorner == handle.points[1])
        handle.scripts.OnMouseUp(handle, "LeftButton")
    end
    print("Sync nested scrollbar layout and clipped mouse interaction checks passed.")
    return
end
if arg[1] == "--diagnostics" then
    local generated = 0
    addon.Integrations.Diagnostics = { BuildReport = function()
        generated = generated + 1
        return "Approved report " .. generated .. "\nNo identifying data."
    end }
    UI.ShowSettings("Help")
    local generate
    for _, object in ipairs(objects) do
        if object.text and object.text:GetText() == "Generate diagnostics report..." then generate = object end
    end
    assert(generate and generated == 0, "Opening Help must not generate a report automatically")
    generate.scripts.OnClick()
    local window, box = env.AshoholicDiagnosticsReport, env.AshoholicDiagnosticsScroll.child
    assert(window:IsShown() and box:GetText() == "Approved report 1\nNo identifying data.")
    local selectAll
    for _, object in ipairs(objects) do
        if object.parent == window and object.text and object.text:GetText() == "Select all" then selectAll = object end
    end
    selectAll.scripts.OnClick()
    assert(box.focused and box.highlighted, "Report text must be selectable for Ctrl+C")
    box:SetText("Accidental edit")
    box.scripts.OnTextChanged(box, true)
    assert(box:GetText() == "Approved report 1\nNo identifying data.", "Editing must not alter the generated report")
    local count = #objects
    window:Hide()
    assert(box:GetText() == "" and not box.focused, "Closing must clear the report")
    generate.scripts.OnClick()
    assert(generated == 2 and box:GetText() == "Approved report 2\nNo identifying data.")
    assert(#objects == count, "The report window must reuse frames")
    print("Diagnostics report window and copy controls checks passed.")
    return
end
if arg[1] == "--sync-picker" then
    local other = roster[2].characters[1]
    local duplicate = UI.Clone(other)
    duplicate.isPlayer = false
    duplicate.name = "Ambiguous"
    local otherDuplicate = UI.Clone(duplicate)
    roster[1].characters[#roster[1].characters + 1] = duplicate
    roster[2].characters[#roster[2].characters + 1] = otherDuplicate
    local untrusted = UI.Clone(other)
    untrusted.name = "Untrusted"
    roster[2].characters[#roster[2].characters + 1] = untrusted
    trustedPeers[PeerKey("Alt")] = "Alt"
    trustedPeers[PeerKey("Ambiguous")] = "Ambiguous"
    trustedPeers[PeerKey("Stranger")] = "Stranger"
    trustedPeers[PeerKey("Fourth")] = "Fourth"
    UI.ReadModel(true)
    UI.ShowSettings("Sync")
    local function Button(text, parent)
        for _, object in ipairs(objects) do
            if object.text and object.text:GetText() == text and object.scripts.OnClick
                and object:IsVisible() and (not parent or object.parent == parent) then return object end
        end
        error("Missing button: " .. text)
    end
    local function Row(name)
        for _, object in ipairs(objects) do
            if object.peerTarget == name and object:IsVisible() then return object end
        end
    end
    local function HasText(text)
        for _, object in ipairs(objects) do
            if object:IsVisible() and object:GetText() == text then return true end
        end
        return false
    end
    local start = Button("Start sync")
    assert(start.disabled, "No recipient must be selected by default")
    Button("Choose characters...").scripts.OnClick()
    local picker = assert(env.AshoholicSyncPicker)
    assert(Row("Alt").peerAccount == "Account two")
    assert(Row("Ambiguous").peerAccount == "Unknown account")
    assert(Row("Stranger").peerAccount == "Unknown account")
    assert(not Row("Untrusted-Realm"), "Only trusted characters can be selected")
    local accountHeader
    for _, object in ipairs(objects) do
        if object.groupKey == "two" and object.parent == env.AshoholicSyncPickerScroll.child
            and object:IsVisible() then accountHeader = object end
    end
    assert(accountHeader)
    accountHeader.scripts.OnClick(accountHeader)
    assert(not Row("Alt"), "Account groups must be collapsible")
    accountHeader.scripts.OnClick(accountHeader)
    Row("Alt").scripts.OnClick(Row("Alt"))
    Row("Stranger").scripts.OnClick(Row("Stranger"))
    Button("Apply", picker).scripts.OnClick()
    assert(not start.disabled and HasText("Alt, Stranger"))
    start.scripts.OnClick(start)
    assert(#syncTargets == 2 and syncTargets[1] == "Alt" and syncTargets[2] == "Stranger")
    Button("Choose characters...").scripts.OnClick()
    Button("Clear selection", picker).scripts.OnClick()
    Button("Cancel", picker).scripts.OnClick()
    assert(not start.disabled and HasText("Alt, Stranger"), "Cancel must preserve the applied selection")
    Button("Choose characters...").scripts.OnClick()
    Button("Select all", picker).scripts.OnClick()
    Button("Apply", picker).scripts.OnClick()
    assert(HasText("4 characters selected"))
    Button("Show selected characters").scripts.OnClick()
    assert(HasText("Alt, Ambiguous, Fourth, Stranger"))
    trustedPeers[PeerKey("Stranger")] = nil
    local before = #syncTargets
    start.scripts.OnClick(start)
    assert(#syncTargets == before, "A stale selection must not silently start a partial exchange")
    UI.Settings.bodies.Sync.Refresh()
    assert(HasText("Alt, Ambiguous, Fourth"), "Removing trust must remove the recipient")
    before = #syncTargets
    start.scripts.OnClick(start)
    assert(#syncTargets == before + 3, "Only still-trusted selected characters may start")
    local originalStart = addon.Sync.Start
    addon.Sync.Start = function(name, selection)
        if name == "Ambiguous" then error("Peer start failed") end
        originalStart(name, selection)
    end
    before = #syncTargets
    start.scripts.OnClick(start)
    assert(#syncTargets == before + 2, "A failing peer must not prevent other starts")
    local reported = false
    for _, object in ipairs(objects) do
        if object:IsVisible() and object:GetText():find("Peer start failed", 1, true) then reported = true end
    end
    assert(reported, "A failed peer start must be reported")
    addon.Sync.Start = originalStart
    Button("Choose characters...").scripts.OnClick()
    for index = 1, 12 do
        local name = "Zed" .. index
        trustedPeers[PeerKey(name)] = name
    end
    UI.Settings.bodies.Sync.Refresh()
    local scroll = env.AshoholicSyncPickerScroll
    local clipped = assert(Row("Zed9"))
    assert(not clipped.mouseEnabled, "Rows below the picker viewport must not receive clicks")
    scroll:SetVerticalScroll(clipped.pickerTop)
    scroll.scripts.OnVerticalScroll(scroll, clipped.pickerTop)
    assert(clipped.mouseEnabled, "Scrolling a row into view must restore mouse interaction")
    Button("Clear selection", picker).scripts.OnClick()
    Button("Apply", picker).scripts.OnClick()
    assert(start.disabled, "Clearing the applied selection must disable start")
    print("Grouped sync picker, review, selection and trust checks passed.")
    return
end
if arg[1] == "--sync-settings" then
    trustedPeers["friend-otherrealm"] = "Friend-OtherRealm"
    UI.ShowSettings("Sync")
    local choose, manage, start, trustInstruction, reciprocalInstruction
    for _, object in ipairs(objects) do
        if object:IsVisible() then
            assert(object:GetText() ~= "OFFLINE MERGE", "The retired offline merge should not appear")
            if object:GetText() == "Enter the online character's name, then click Trust." then
                trustInstruction = object
            end
            if object:GetText() == "On the other account, open Settings > Sync, enter Hero and click Trust. Both must stay online." then
                reciprocalInstruction = object
            end
            if object.text and object.text:GetText() == "Choose characters..." then choose = object end
            if object.text and object.text:GetText() == "Manage sync characters..." then manage = object end
            if object.text and object.text:GetText() == "Start sync" then start = object end
        end
    end
    assert(choose and manage and start and start.disabled)
    assert(trustInstruction and reciprocalInstruction, "Sync instructions should show character names without realms")
    syncTransfers[1] = { target = "Friend-OtherRealm", send = "Sending", sent = 2, sendTotal = 4,
        receive = "Receiving", received = 1, receiveTotal = 3, active = true,
        diagnostic = "Peer reported matching protocol and data schema." }
    UI.Settings.bodies.Sync.Refresh()
    local cancel
    for _, object in ipairs(objects) do
        if object.text and object.text:GetText() == "Cancel" and object:IsVisible()
            and object.parent.target == "Friend-OtherRealm" then cancel = object end
    end
    assert(cancel and cancel.parent.send:GetText():find("2/4 chunks", 1, true))
    assert(cancel.parent.name:GetText() == "Friend  /  Full sync")
    assert(cancel.parent.receive:GetText():find("1/3 chunks", 1, true))
    cancel.scripts.OnClick(cancel)
    assert(cancelledTarget == "Friend-OtherRealm")
    syncTransfers[1] = { target = "Friend-OtherRealm", send = "No reply", receive = "No reply",
        canRetry = true, canFallback = true }
    UI.Settings.bodies.Sync.Refresh()
    local retry, fallback
    for _, object in ipairs(objects) do
        if object.text and object.parent and object.parent.target == "Friend-OtherRealm" and object:IsVisible() then
            if object.text:GetText() == "Retry" then retry = object end
            if object.text:GetText() == "Send anyway" then fallback = object end
        end
    end
    assert(retry and fallback)
    retry.scripts.OnClick(retry)
    assert(syncTargets[#syncTargets] == "Friend-OtherRealm")
    fallback.scripts.OnClick(fallback)
    assert(not fallbackTarget and env.AshoholicLiveDialog:IsShown())
    assert(env.AshoholicLiveDialog.text:GetText():find("Friend did not reply", 1, true))
    assert(not env.AshoholicLiveDialog.text:GetText():find("OtherRealm", 1, true))
    env.AshoholicLiveDialog.options.onAccept()
    assert(fallbackTarget == "Friend-OtherRealm")
    UI.HideDialog()
    choose.scripts.OnClick(choose)
    local picker = assert(env.AshoholicSyncPicker)
    local row, apply
    for _, object in ipairs(objects) do
        if object.peerKey == "friend-otherrealm" and object:IsVisible() then row = object end
        if object.parent == picker and object.text and object.text:GetText() == "Apply" then apply = object end
    end
    assert(row and apply)
    row.scripts.OnClick(row)
    apply.scripts.OnClick(apply)
    assert(not start.disabled, "Selecting a trusted peer must enable start")
    start.scripts.OnClick(start)
    assert(syncTargets[#syncTargets] == "Friend-OtherRealm", "Start must use the chosen peer")
    manage.scripts.OnClick(manage)
    assert(env.AshoholicSyncReview and env.AshoholicSyncReview:IsShown())
    local reviewRow
    for _, object in ipairs(objects) do
        if object.target == "Friend-OtherRealm" and object.displayTarget and object:IsVisible() then
            reviewRow = object
        end
    end
    assert(reviewRow and reviewRow.displayTarget == "Friend")
    reviewRow.sync.scripts.OnClick()
    assert(syncTargets[#syncTargets] == "Friend-OtherRealm")
    assert(not env.AshoholicSyncReview:IsShown(), "Selecting a peer should reveal the exchange page")
    local function Button(text)
        for _, object in ipairs(objects) do
            if object.text and object.text:GetText() == text and object.scripts.OnClick and object:IsVisible() then
                return object
            end
        end
        error("Missing sync button: " .. text)
    end
    Button("( ) Custom").scripts.OnClick()
    Button("Clear selection").scripts.OnClick()
    assert(Button("Start sync").disabled, "An empty Custom selection must not start")
    local notesButton = Button("Character notes")
    assert(not notesButton.checkboxState)
    notesButton.scripts.OnClick()
    Button("Start sync").scripts.OnClick()
    assert(lastSelection == "000000010", "The page must pass its exact category selection")
    local hasNames, excludedNames = false, false
    for _, object in ipairs(objects) do
        if object:IsVisible() then
            if object:GetText() == "Main, Gathering" or object:GetText() == "Gathering, Main" then hasNames = true end
            if object:GetText() == "Not included" then excludedNames = true end
        end
    end
    assert(not hasNames and excludedNames, "Unchecked account names must be shown as excluded")
    Button("( ) Full sync").scripts.OnClick()
    Button("Start sync").scripts.OnClick()
    assert(lastSelection == nil, "Full sync must retain the full export path")
    print("In-game sync settings checks passed.")
    return
end
if arg[1] == "--soul-ash-card" then
    local card
    for _, object in ipairs(objects) do
        if object.definition and object.definition.title == "SOUL ASH" then card = object end
    end
    assert(card, "Soul Ash card not found")
    local account, other = roster[1], roster[2]
    local first = account.characters[1]
    local second, unknown = UI.Clone(first), UI.Clone(first)
    second.name, second.isPlayer, second.runAsh = "Second", false, 7
    unknown.name, unknown.isPlayer, unknown.runAsh = "Unknown", false, nil
    first.runAsh = 24
    account.characters = { first, second, unknown }
    other.characters[1].runAsh = 900
    other.currencies = { ashSpendable = 1000, ashBanked = 1000, updatedAt = 90000 }
    local function Refresh()
        UI.ReadModel(true)
        UI.Refresh()
    end
    Refresh()
    assert(card.value:GetText() == "131", "Card must add current account Run Ash and spendable Ash")
    account.currencies = nil
    Refresh()
    assert(card.value:GetText() == "31", "Known Run Ash must show without a partial marker")
    second.runAsh = nil
    Refresh()
    assert(card.value:GetText() == "24", "A single observed run must be shown")
    first.runAsh = nil
    Refresh()
    assert(card.value:GetText() == "Unknown", "Missing observations must not become zero")
    first.runAsh = 0
    Refresh()
    assert(card.value:GetText() == "0", "An observed zero must remain known")
    first.runAsh = nil
    account.currencies = { ashSpendable = 0, ashBanked = 0, updatedAt = 90000 }
    Refresh()
    assert(card.value:GetText() == "0", "A known spendable zero must remain known")
    print("Soul Ash card known balances, account scope and unknown checks passed.")
    return
end
if arg[1] == "--account-cards" then
    UI.ShowSettings("Accounts")
    local body, scroll = UI.Settings.bodies.Accounts, env.AshoholicSettingsAccounts
    local function AccountRow(id)
        for _, object in ipairs(objects) do
            if object.account and object.account.id == id and object.characters and object:IsVisible() then
                return object
            end
        end
        error("Account row not found: " .. id)
    end
    local function Button(parent, text)
        for _, object in ipairs(objects) do
            if object.parent == parent and object.text and object.text:GetText() == text then return object end
        end
        error("Button not found: " .. text)
    end
    local current, other = AccountRow("one"), AccountRow("two")
    assert(current.restore:IsVisible() and not current.remove:IsShown())
    assert(other.remove:IsVisible() and not other.restore:IsShown())
    assert(current.name:GetText():find("(current)", 1, true))
    assert(scroll:GetHeight() > 270 and -scroll.points[3] < 104,
        "Removing the duplicate form must free space for the account list")
    assert(current.restore.points[2] >= current.characters.points[2] + current.characters:GetWidth(),
        "Restore default must not overlap Characters")
    for _, object in ipairs(objects) do
        assert(not (object.parent == body and object.kind == "EditBox"),
            "The duplicate current-account input must be removed")
    end
    local original = current.account.name
    Button(current, "Rename").scripts.OnClick()
    local dialog = assert(env.AshoholicLiveDialog)
    dialog.box:SetText("My renamed account")
    dialog.primary.scripts.OnClick(dialog.primary)
    assert(AccountRow("one").account.name == "My renamed account")
    local restored, restore = nil, Data.RestoreAccountName
    Data.RestoreAccountName = function(id, name)
        restored = { id, name }
        restore(id, name)
    end
    AccountRow("one").restore.scripts.OnClick()
    assert(restored[1] == "one" and restored[2] == original,
        "The card must use the dedicated default-name restore API")
    assert(AccountRow("one").account.name == original)
    AccountRow("one").characters.scripts.OnClick()
    assert(not current:IsVisible())
    Button(body, "Back to accounts").scripts.OnClick()
    assert(AccountRow("one").restore:IsVisible() and not AccountRow("two").restore:IsShown())
    local count = #objects
    UI.Settings.ShowSection("Accounts")
    assert(#objects == count, "Refreshing Accounts must reuse its cards")
    print("Account card rename, restore and layout checks passed.")
    return
end
if arg[1] == "--character-notes" then
    local hero, other = roster[1].characters[1], roster[2].characters[1]
    hero.guid, other.guid = "hero-guid", "other-guid"
    local letter = string.char(195, 164)
    hero.note, other.note = string.rep(letter, 40) .. "|end", "Other | note"
    UI.ReadModel(true)
    UI.Refresh()
    assert(UI.model.accounts[1].characters[1].values.note == string.rep(letter, 32) .. "...")
    UI.SetColumnOrder({ "note" })
    UI.Refresh()
    local heroRow
    for _, object in ipairs(objects) do
        if object.swap and object.character and object.character.name == "Hero" and object:IsVisible() then
            heroRow = object
            break
        end
    end
    assert(heroRow)
    assert(heroRow.cells[2]:GetText() == string.rep(letter, 32) .. "...")
    heroRow.nameHit.scripts.OnEnter(heroRow.nameHit)
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Note: " .. string.rep(letter, 40) .. "||end", 1, true))
    heroRow.nameHit.scripts.OnLeave(heroRow.nameHit)

    UI.ShowSettings("Accounts")
    local function AccountRow(id)
        for _, object in ipairs(objects) do
            if object.account and object.account.id == id and object.characters and object:IsVisible() then
                return object
            end
        end
        error("Account row not found")
    end
    local function CharacterRow(name)
        for _, object in ipairs(objects) do
            if object.character and object.character.name == name and object.note and object:IsVisible() then
                return object
            end
        end
        error("Character row not found")
    end
    AccountRow("two").characters.scripts.OnClick()
    assert(CharacterRow("Alt").name:GetText() == "Alt")
    CharacterRow("Alt").note.scripts.OnClick()
    local dialog = assert(env.AshoholicLiveDialog)
    assert(dialog.title:GetText() == "Character note" and dialog.boxBg:IsShown() and not dialog.box.focused)
    assert(dialog.box.mouseEnabled == false and dialog.box.keyboardEnabled == false)
    assert(dialog.box:GetText() == "Other || note")
    dialog.primary.scripts.OnClick()
    for _, object in ipairs(objects) do
        if object.text and object.text:GetText() == "Back to accounts" and object:IsVisible() then
            object.scripts.OnClick()
            break
        end
    end
    AccountRow("one").characters.scripts.OnClick()
    local saved
    function Data.ValidateCharacterNote(text)
        if #text > 256 then return "Too long" end
    end
    function Data.SaveCharacterNote(id, realm, name, guid, text)
        saved = { id, realm, name, guid, text }
        hero.note = text ~= "" and text or nil
        listener()
    end
    CharacterRow("Hero").note.scripts.OnClick()
    assert(dialog.title:GetText() == "Edit character note" and dialog.boxBg:IsShown())
    assert(dialog.box.mouseEnabled and dialog.box.keyboardEnabled)
    dialog.box:SetText(string.rep("x", 257))
    dialog.primary.scripts.OnClick()
    assert(dialog:IsShown() and not saved and dialog.text:GetText() == "Too long")
    dialog.box:SetText("New note")
    dialog.primary.scripts.OnClick()
    assert(saved[1] == "one" and saved[2] == "Realm" and saved[3] == "Hero")
    assert(saved[4] == "hero-guid" and saved[5] == "New note")
    assert(UI.model.accounts[1].characters[1].values.note == "New note")
    UI.HideSettings()
    heroRow.noteHit.scripts.OnClick(heroRow.noteHit, "RightButton")
    assert(dialog:IsShown() and dialog.box:GetText() == "New note")
    heroRow.character = UI.model.accounts[2].characters[1]
    dialog.box:SetText("")
    dialog.primary.scripts.OnClick()
    assert(saved[1] == "one" and saved[3] == "Hero" and saved[5] == "",
        "Saving must retain the character captured before a pooled row changes")
    heroRow.noteHit.scripts.OnClick(heroRow.noteHit, "RightButton")
    assert(dialog:IsShown() and dialog.box:GetText() == "",
        "Empty Notes cells must open the editor")
    UI.HideDialog()
    local otherRow
    for _, object in ipairs(objects) do
        if object.noteHit and object.character and object.character.name == "Alt" then otherRow = object end
    end
    otherRow.noteHit.scripts.OnClick(otherRow.noteHit, "RightButton")
    assert(dialog.title:GetText() == "Character note" and not dialog.box.mouseEnabled)
    UI.HideDialog()
    heroRow.noteHit.scripts.OnClick(heroRow.noteHit, "LeftButton")
    assert(UI.state.selectedKey == heroRow.character.key and not dialog:IsShown())
    UI.SetColumnOrder({ "note", "gold" })
    UI.Refresh()
    UI.SetColumnOrder({ "gold", "note" })
    UI.Refresh()
    assert(heroRow.noteHit:IsShown(), "Moving Notes must keep its click target visible")
    UI.SetColumnOrder({ "note" })
    UI.Refresh()
    assert(heroRow.noteHit:IsShown(), "Removing an earlier column must keep Notes clickable")
    UI.SetColumnOrder({ "gold" })
    UI.Refresh()
    assert(not heroRow.noteHit:IsShown(), "Hiding Notes must remove its click target")
    print("Character note UI checks passed.")
    return
end
if arg[1] == "--remove-character" then
    for _, object in ipairs(objects) do
        if object.swap and object.character then
            assert(not object.remove, "Roster rows must not have a removal button")
        end
    end
    UI.ShowSettings("Accounts")
    local function FindAccountRow(id)
        for _, object in ipairs(objects) do
            if object.account and object.account.id == id and object.characters
                and object.characters.text and object:IsVisible() then return object end
        end
        error("Account row not found: " .. id)
    end
    local function FindCharacterRow(name)
        for _, object in ipairs(objects) do
            if object.character and object.character.name == name and object.remove
                and object:IsVisible() then return object end
        end
        error("Character settings row not found: " .. name)
    end
    local function Back()
        for _, object in ipairs(objects) do
            if object.text and object.text:GetText() == "Back to accounts" and object:IsVisible() then
                object.scripts.OnClick(object)
                return
            end
        end
        error("Back button not found")
    end
    FindAccountRow("two").characters.scripts.OnClick()
    assert(not FindCharacterRow("Alt").remove:IsShown())
    Back()
    FindAccountRow("one").characters.scripts.OnClick()
    local own, player = FindCharacterRow("Second"), FindCharacterRow("Hero")
    assert(own.remove:IsShown() and not player.remove:IsShown())
    local removed
    function Data.RemoveCharacter(accountId, realm, name, guid)
        removed = { accountId, realm, name, guid }
        table.remove(roster[1].characters, 2)
        listener()
    end
    own.remove.scripts.OnClick(own.remove)
    local dialog = assert(env.AshoholicLiveDialog)
    assert(dialog:IsShown() and dialog.title:GetText() == "Remove character")
    dialog.secondary.scripts.OnClick(dialog.secondary)
    assert(not removed)
    own.remove.scripts.OnClick(own.remove)
    dialog.primary.scripts.OnClick(dialog.primary)
    assert(removed[1] == "one" and removed[2] == "Realm")
    assert(removed[3] == "Second" and removed[4] == "second-guid")
    assert(not own:IsShown(), "Removed character must disappear from the list")
    print("Account character removal checks passed.")
    return
end
if arg[1] == "--checkboxes" then
    local function FindButton(text)
        for _, object in ipairs(objects) do
            if object.text and object.text:GetText() == text and object.checkbox and object:IsVisible() then
                return object
            end
        end
        error("Checkbox not found: " .. text)
    end
    UI.ShowSettings("Tabs & Views")
    local toggle = FindButton("Indent character rows")
    assert(not toggle.checkboxState and not toggle.checkboxPartial and not toggle.checkbox.check[1]:IsShown())
    toggle.scripts.OnClick(toggle)
    assert(toggle.checkboxState and toggle.checkbox.check[1]:IsShown() and UI.state.indentRoster)
    UI.Copy(UI.GOLD, { 0.01, 0.01, 0.01, 1 })
    UI.ApplyAppearance()
    assert(toggle.checkbox.check[1].vertexColor[1] == 1, "Dark accents need a light checkmark")
    UI.Copy(UI.GOLD, { 1, 0.8, 0.4, 1 })
    UI.ApplyAppearance()
    assert(toggle.checkbox.check[1].vertexColor[1] == 0, "Light accents need a dark checkmark")

    UI.ShowSettings("Roster Columns")
    local level = FindButton("1. Level")
    assert(level.checkboxState)
    level.scripts.OnClick(level)
    assert(not FindButton("Level").checkboxState, "Column selection must still toggle")

    UI.HideSettings()
    local accountButton
    for _, object in ipairs(objects) do
        if object.tipTitle == "Accounts to display" then accountButton = object end
    end
    accountButton.scripts.OnClick(accountButton)
    local all = FindButton("All Accounts")
    assert(all.checkboxState)
    local other = FindButton("Account two")
    other.scripts.OnClick(other)
    assert(not other.checkboxState and all.checkboxPartial and all.checkbox.partial:IsShown()
        and not all.checkbox.check[1]:IsShown(), "A partial account selection must display a dash")
    all.scripts.OnClick(all)
    assert(all.checkboxState and not all.checkboxPartial and other.checkboxState)
    UI.HideAccountMenu()
    UI.state.tab = "Raids"
    UI.Refresh()
    local raidGroup
    for _, object in ipairs(objects) do
        if object.node == catalog[1] and object.select and object:IsVisible() then raidGroup = object.select end
    end
    assert(raidGroup and raidGroup.checkboxPartial and raidGroup.checkbox.partial:IsShown())
    raidGroup.scripts.OnClick(raidGroup)
    assert(raidGroup.checkboxState and watchlist[raidBoss.key] and watchlist[otherRaidBoss.key],
        "A partial raid group must still select all of its bosses")
    raidGroup.scripts.OnClick(raidGroup)
    assert(not raidGroup.checkboxState and not raidGroup.checkboxPartial
        and not watchlist[raidBoss.key] and not watchlist[otherRaidBoss.key])
    print("Themed checkbox state, repaint, and selection checks passed.")
    return
end
if arg[1] == "--badge-theme" then
    local function Luminance(color)
        local linear = {}
        for index = 1, 3 do
            local value = color[index]
            linear[index] = value <= 0.04045 and value / 12.92 or ((value + 0.055) / 1.055) ^ 2.4
        end
        return 0.2126 * linear[1] + 0.7152 * linear[2] + 0.0722 * linear[3]
    end
    local function Contrast(first, second)
        local a, b = Luminance(first), Luminance(second)
        return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
    end
    local tab
    for _, object in ipairs(objects) do
        if object.title == "Activities" and object.badgeFrame then tab = object end
    end
    assert(tab)
    UI.UpdateAlerts = function() UI.badges.Activities = 3 end
    for _, preset in ipairs(UI.THEMES) do
        UI.ApplyPreset(preset)
        assert(Contrast(UI.STYLE.alertBadge, UI.STYLE.alertBadgeText) >= 4.5,
            preset.name .. " badge number must contrast with its background")
        assert(Contrast(UI.STYLE.alertBadge, UI.STYLE.tabBg) >= 3
            and Contrast(UI.STYLE.alertBadge, UI.STYLE.tabActiveBg) >= 3,
            preset.name .. " badge must contrast with both tab backgrounds")
        assert(UI.SameTheme(tab.badgeFrame.strips[1].vertexColor, UI.STYLE.alertBadge))
        assert(UI.SameTheme(tab.badge.textColor, UI.STYLE.alertBadgeText))
    end
    UI.state.sidebarCollapsed = true
    UI.Refresh()
    assert(tab.badgeFrame:IsShown() and UI.SameTheme(tab.badgeFrame.strips[1].vertexColor, UI.STYLE.alertBadge))

    local legacy = UI.CaptureTheme()
    table.remove(legacy.colors)
    table.remove(legacy.colors)
    local imported = UI.ValidAppearance(legacy)
    assert(UI.SameTheme(imported.colors[#imported.colors - 1], { 0.545, 0.306, 0.208, 1 }))
    assert(UI.SameTheme(imported.colors[#imported.colors], { 1, 0.89, 0.71, 1 }))
    local oldProfile = UI.Profiles.Capture()
    oldProfile.appearance, oldProfile.theme, oldProfile.customTheme = legacy, "Blood Crimson", nil
    UI.Profiles.store.saved.Legacy = oldProfile
    UI.Profiles.Use("Legacy")
    assert(UI.SameTheme(UI.STYLE.alertBadge, { 0.86, 0.32, 0.35, 1 }),
        "An existing built-in profile should use its preset's badge color")
    local malformed = UI.Clone(legacy)
    table.remove(malformed.colors)
    assert(not pcall(UI.ValidAppearance, malformed), "Incomplete old theme strings must still be rejected")

    UI.ShowSettings("Customize Theme")
    local nextColor
    function addon:OpenColorPicker(_, onPick)
        onPick(unpack(nextColor))
    end
    local function ChangeColor(label)
        local row
        for _, object in ipairs(objects) do
            if object.kind == "FontString" and object:GetText() == label then row = object.parent end
        end
        assert(row, "Missing color control: " .. label)
        for _, object in ipairs(objects) do
            if object.parent == row and object.text and object.text:GetText() == "Change" then
                object.scripts.OnClick(object)
                return
            end
        end
        error("Missing Change button: " .. label)
    end
    nextColor = { 0.20, 0.40, 0.60, 1 }
    ChangeColor("Alert badge background")
    nextColor = { 0.90, 0.80, 0.70, 1 }
    ChangeColor("Alert badge number")
    UI.ApplyAppearance()
    assert(UI.SameTheme(tab.badgeFrame.strips[1].vertexColor, { 0.20, 0.40, 0.60, 1 }))
    assert(UI.SameTheme(tab.badge.textColor, { 0.90, 0.80, 0.70, 1 }))
    UI.SaveSettings()
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.SameTheme(UI.STYLE.alertBadge, { 0.20, 0.40, 0.60, 1 }))
    assert(UI.SameTheme(UI.STYLE.alertBadgeText, { 0.90, 0.80, 0.70, 1 }))
    print("Alert badge theme and compatibility checks passed.")
    return
end
if arg[1] == "--builtin-themes" then
    UI.ShowSettings("Themes")
    UI.state.currencyIcons = false
    UI.state.classIcons = false
    UI.state.numberFormats.ash = "compact"
    UI.SetColumnOrder({ "gold", "location" })

    local customAppearance
    for _, preset in ipairs(UI.THEMES) do
        UI.ApplyPreset(preset)
        local expected = UI.CaptureTheme()

        UI.state.font = "Fonts\\ARIALN.TTF"
        UI.state.fontDelta = 2
        UI.state.fontRoles = { title = { font = "Fonts\\MORPHEUS.TTF", delta = 2 } }
        UI.state.density, UI.state.rowHeight, UI.state.rowGap = "spacious", 62, 9
        UI.state.scale, UI.state.opacity, UI.state.borderSize = 1.2, 0.4, 4
        for _, color in ipairs(UI.THEME_COLORS) do
            color[1], color[4] = 0.4, 0.3
        end
        UI.ApplyScale()
        customAppearance = UI.CaptureTheme()

        local card
        for _, object in ipairs(objects) do
            if object.value == preset.name and object.text and object.text:GetText() == preset.name then
                card = object
                break
            end
        end
        assert(card, "Built-in theme card not found: " .. preset.name)
        card.scripts.OnClick(card)
        assert(UI.SameTheme(UI.CaptureTheme(), expected), preset.name .. " must restore all theme defaults")
        assert(not UI.ThemeChanged())
        assert(math.abs(UI.frame:GetScale() - UI.BaseScale()) < 0.0001)
        assert(not UI.state.currencyIcons and UI.state.classIcons == false)
        assert(UI.state.numberFormats.ash == "compact")
        assert(UI.columnOrder[1] == "gold" and UI.columnOrder[2] == "location")
    end
    UI.ApplyCustomTheme({ id = 100, name = "Custom", appearance = customAppearance })
    assert(UI.SameTheme(UI.CaptureTheme(), customAppearance), "Custom themes must retain their saved options")
    print("Built-in theme reset checks passed.")
    return
end
if arg[1] == "--roster-column-menu" then
    UI.SetColumnOrder({ "gold", "level", "ilvl" })
    UI.state.rosterSort = { { key = "gold", ascending = true }, { key = "level", ascending = false } }
    UI.Refresh()
    UI.ShowSettings("Roster Columns")
    local page = env.AshoholicLiveRosterScroll.parent
    local menu, dismiss, scroll, buttons = page.columnMenu, page.columnMenuDismiss,
        page.columnMenuScroll, page.columnMenuButtons
    cursorX, cursorY = env.UIParent:GetWidth() - 3, 5
    page.headerButtons[1].scripts.OnClick(page.headerButtons[1], "RightButton")
    assert(dismiss:IsShown() and dismiss.keyboardEnabled and buttons.character.disabled
        and buttons.character.checkboxState, "Right-clicking Character must open the menu with Character fixed")
    assert(menu.points[4] + menu:GetWidth() <= env.UIParent:GetWidth()
        and menu.points[5] >= menu:GetHeight(), "The menu must fit within the screen")
    assert(buttons.gold.checkboxState and not buttons.anchor.checkboxState)
    assert(buttons.gold.points[3] > buttons.level.points[3]
        and buttons.ilvl.points[3] > buttons.build.points[3]
        and buttons.build.points[3] > buttons.anchor.points[3],
        "Selected columns must precede alphabetically ordered unselected columns")
    buttons.character.scripts.OnClick(buttons.character)
    assert(#UI.columnOrder == 3, "The Character column must not be toggleable")
    buttons.gold.scripts.OnClick(buttons.gold)
    assert(dismiss:IsShown() and not buttons.gold.checkboxState
        and UI.columnOrder[1] == "level" and #UI.state.rosterSort == 1
        and UI.state.rosterSort[1].key == "level",
        "Hiding a sorted column must clear its sort and keep the menu open")
    assert(dashboard.columnOrder[1] == "level" and profiles.saved.Default.columnOrder[1] == "level",
        "Menu selections must save to the active profile")
    assert(UI.Settings.bodies["Roster Columns"].SearchTarget("Gold column").y > 32,
        "Settings must reflect the menu selection")
    buttons.gold.scripts.OnClick(buttons.gold)
    assert(buttons.gold.checkboxState and UI.columnOrder[3] == "gold",
        "Re-enabled columns must be appended")
    local settingsList = env.AshoholicRosterColumnsScroll.child
    local settingsIlvl
    for _, object in ipairs(objects) do
        if object.parent == settingsList and object.columnKey == "ilvl" then settingsIlvl = object end
    end
    settingsIlvl.scripts.OnClick(settingsIlvl)
    assert(not buttons.ilvl.checkboxState, "Settings changes must also refresh the open menu")
    settingsIlvl.scripts.OnClick(settingsIlvl)
    assert(buttons.ilvl.checkboxState and UI.columnOrder[3] == "ilvl",
        "Re-enabling through Settings must refresh the menu and append the column")
    scroll:SetVerticalScroll(31)
    scroll.scripts.OnVerticalScroll(scroll, 31)
    assert(not buttons.character.mouseEnabled and buttons.level.hitInsets[3] == 1,
        "Menu rows must not receive mouse input outside the scroll viewport")
    dismiss.scripts.OnKeyDown(dismiss, "ESCAPE")
    assert(not dismiss:IsShown() and not dismiss.keyboardEnabled, "Escape must dismiss the menu")
    page.headerButtons[2].scripts.OnClick(page.headerButtons[2], "RightButton")
    assert(dismiss:IsShown() and scroll:GetVerticalScroll() == 0)
    dismiss.scripts.OnClick(dismiss)
    assert(not dismiss:IsShown(), "Outside clicks must dismiss the menu")
    page.headerButtons[1].scripts.OnClick(page.headerButtons[1], "RightButton")
    page:Hide()
    assert(not dismiss:IsShown() and not dismiss.keyboardEnabled, "Hiding the roster must dismiss the menu")
    page:Show()
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.columnOrder[3] == "ilvl", "The chosen columns must survive settings reload")
    print("Roster column menu checks passed.")
    return
end
if arg[1] == "--roster-column-drag" then
    UI.state.classIcons = false
    UI.SetColumnOrder({ "gold", "level", "ilvl", "location" })
    UI.state.columnWidths = { gold = 105, level = 105, ilvl = 105, location = 105 }
    UI.Refresh()
    UI.ShowSettings("Roster Columns")
    local page = env.AshoholicLiveRosterScroll.parent
    local scroll, watch, marker = page.headerScroll, page.dragWatch, page.dragMarker
    local function Y() return scroll:GetTop() - 10 end
    local function Press(index)
        local header = page.headerButtons[index]
        cursorX, cursorY = header.points[2] + 20 - UI.state.rosterOffset, Y()
        mouseDown = true
        header.scripts.OnMouseDown(header, "LeftButton")
        return header
    end
    local function Move(x, y, elapsed)
        cursorX, cursorY = x, y or Y()
        watch.scripts.OnUpdate(watch, elapsed or 0)
    end
    local function Release(header)
        mouseDown = false
        header.scripts.OnMouseUp(header, "LeftButton")
        header.scripts.OnClick(header)
    end
    assert(not page.headerButtons[1].scripts.OnMouseDown, "The character column must stay fixed")
    local header = Press(2)
    cursorX = cursorX + 2
    Release(header)
    assert(UI.state.rosterSort[1].key == "gold" and UI.state.rosterSort[1].ascending,
        "A click with small movement must still sort")
    local sort = UI.Clone(UI.state.rosterSort)
    header = Press(2)
    local boundary = page.grips[4].points[2] + 4
    Move(boundary, Y())
    assert(marker:IsShown() and math.abs(marker.points[2] + 1.5 - boundary) < 0.001,
        "The insertion marker must align with the resize divider")
    assert(page.dragGhost:IsShown() and page.headers[2].alpha == 0.4)
    Release(header)
    assert(UI.columnOrder[1] == "level" and UI.columnOrder[2] == "ilvl" and UI.columnOrder[3] == "gold")
    assert(UI.SameTheme(UI.state.rosterSort, sort) and UI.state.columnWidths.gold == 105)
    assert(not marker:IsShown() and not page.dragGhost:IsShown() and not watch.keyboardEnabled)
    assert(dashboard.columnOrder[3] == "gold" and profiles.saved.Default.columnOrder[3] == "gold")
    local columnsBody = UI.Settings.bodies["Roster Columns"]
    assert(columnsBody.SearchTarget("Gold column").y == 64, "Settings must reflect the new order")

    header = Press(4)
    Move(page.grips[1].points[2] + 4, Y())
    Release(header)
    assert(UI.columnOrder[1] == "gold", "A column must be movable to the first optional position")
    header = Press(2)
    Move(page.grips[4].points[2] + 4, Y() - scroll:GetHeight())
    assert(not marker:IsShown(), "A drop outside the headers must not show a target")
    Release(header)
    assert(UI.columnOrder[1] == "gold", "Dropping outside the headers must cancel")
    header = Press(2)
    Move(page.grips[4].points[2] + 4, Y())
    watch.scripts.OnKeyDown(watch, "ESCAPE")
    mouseDown = false
    header.scripts.OnMouseUp(header, "LeftButton")
    header.scripts.OnClick(header)
    assert(UI.columnOrder[1] == "gold" and UI.SameTheme(UI.state.rosterSort, sort)
        and not watch.keyboardEnabled, "Escape must cancel without sorting")

    scroll.scale, env.UIParent.scale = 0.8, 1.25
    header = page.headerButtons[2]
    cursorX, cursorY = (header.points[2] + 20) * scroll.scale, Y() * scroll.scale
    mouseDown = true
    header.scripts.OnMouseDown(header, "LeftButton")
    local scaledBoundary = page.grips[4].points[2] + 4
    cursorX = scaledBoundary * scroll.scale
    watch.scripts.OnUpdate(watch, 0)
    assert(marker:IsShown() and math.abs(marker.points[2] + 1.5 - scaledBoundary) < 0.001
        and math.abs(page.dragGhost.points[4] - (cursorX / env.UIParent.scale + 12)) < 0.001,
        "Drop targeting and the ghost must use their respective effective scales")
    watch.scripts.OnKeyDown(watch, "ESCAPE")
    mouseDown = false
    header.scripts.OnClick(header)
    scroll.scale, env.UIParent.scale = 1, 1

    header = Press(2)
    Move(page.grips[2].points[2] + 4, Y())
    Release(header)
    assert(UI.columnOrder[1] == "gold" and UI.SameTheme(UI.state.rosterSort, sort),
        "Dropping in the original position must not reorder or sort")
    header = Press(2)
    Move(page.grips[4].points[2] + 4, Y())
    page:Hide()
    assert(not watch.scripts.OnUpdate and not marker:IsShown() and not page.dragGhost:IsShown()
        and not watch.keyboardEnabled and page.headers[2].alpha == 1,
        "Hiding the page must cancel and clean up a drag")
    mouseDown = false
    page:Show()
    UI.Refresh()

    UI.state.columnWidths = { gold = 350, level = 350, ilvl = 350, location = 350 }
    UI.Refresh()
    header = Press(2)
    Move(scroll:GetWidth() - 4, Y(), 1)
    assert(UI.state.rosterOffset > 0 and marker:IsShown(),
        "Dragging near the edge must scroll the header and roster together")
    assert(scroll.horizontal == UI.state.rosterOffset
        and env.AshoholicLiveRosterScroll.horizontal == UI.state.rosterOffset)
    assert(not page.headerButtons[1].mouseEnabled and not page.grips[1].mouseEnabled
        and page.headerButtons[2].hitInsets[1] > 0,
        "Offscreen headers and grips must not accept mouse input")
    assert(math.abs(marker.points[2] + 1.5 - (page.grips[3].points[2] + 4)) < 0.001,
        "The marker must remain aligned with a divider while scrolled")
    mouseDown = false
    watch.scripts.OnUpdate(watch, 0)
    assert(not watch.scripts.OnUpdate and not marker:IsShown(), "A release outside the source must finish the drag")
    local grip = page.grips[2]
    cursorX, mouseDown = 300, true
    grip.scripts.OnMouseDown(grip, "LeftButton")
    cursorX = cursorX + 30
    grip.scripts.OnUpdate(grip)
    assert(UI.state.columnWidths[grip.key] == 380, "Dragging the grip must still resize the column")
    mouseDown = false
    grip.scripts.OnUpdate(grip)
    assert(not grip.scripts.OnUpdate, "Resizing must stop even if the grip misses mouse-up")
    grip.scripts.OnMouseDown(grip, "RightButton")
    assert(UI.state.columnWidths[grip.key] == nil, "Right-clicking the grip must reset its width")
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.columnOrder[1] ~= nil and UI.columnOrder[1] == dashboard.columnOrder[1])
    print("Roster header drag, sorting, cancellation and scrolling checks passed.")
    return
end
if arg[1] == "--roster-columns" then
    UI.SetColumnOrder({ "gold", "level", "note" })
    UI.state.rosterSort = { { key = "gold", ascending = true } }
    UI.ShowSettings("Roster Columns")
    local body, scroll = UI.Settings.bodies["Roster Columns"], env.AshoholicRosterColumnsScroll
    local rows = {}
    for _, object in ipairs(objects) do
        if object.parent == scroll.child and object.columnKey then rows[object.columnKey] = object end
    end
    local function Position(key)
        return -rows[key].points[3]
    end
    assert(Position("gold") == 0 and Position("level") == 32 and Position("note") == 64)
    assert(Position("build") == 96 and Position("ilvl") == 128
        and Position("seen") == 160, "Unchecked columns must follow alphabetically")
    assert(rows.gold.text:GetText() == "1. Gold" and rows.level.text:GetText() == "2. Level")
    assert(rows.gold.moveUp.disabled and rows.note.moveDown.disabled)
    assert(not rows.build.moveUp:IsShown() and not rows.build.moveDown:IsShown())
    rows.level.moveUp.scripts.OnClick()
    assert(UI.columnOrder[1] == "level" and UI.columnOrder[2] == "gold"
        and Position("level") == 0 and Position("gold") == 32)
    rows.gold.scripts.OnClick()
    assert(#UI.state.rosterSort == 0 and Position("gold") > Position("build"),
        "Removing a column must clear its sort and move it into the alphabetical section")
    rows.build.scripts.OnClick()
    assert(UI.columnOrder[3] == "build" and Position("build") == 64,
        "Re-enabled columns must be appended to the selected section")
    local target = body.SearchTarget("Offering bonus column")
    assert(target.scroll == scroll and target.parent == scroll.child and target.y == Position("bonus"))
    assert(scroll.child:GetHeight() > scroll:GetHeight(), "The minimum Settings size must allow scrolling")
    scroll:SetVerticalScroll(33)
    scroll.scripts.OnVerticalScroll(scroll, 33)
    assert(not rows.level.mouseEnabled and rows.note.mouseEnabled
        and rows.note.hitInsets[3] == 1, "Mouse input must be clipped to the scroll viewport")
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.columnOrder[1] == "level" and UI.columnOrder[3] == "build", "Column order must persist")
    print("Roster column order, scrolling, search and persistence checks passed.")
    return
end
if arg[1] == "--roster-defaults" then
    local expected = { "level", "ilvl", "runAsh", "runShards", "gold", "note", "location", "seen" }
    local function HasLocation()
        for _, key in ipairs(UI.columnOrder) do
            if key == "location" then return true end
        end
        return false
    end
    assert(UI.SameTheme(UI.columnOrder, expected), "First-time users must get the default column selection and order")
    UI.SetColumnOrder({ "gold" })
    UI.SaveSettings()
    UI.loaded = false
    UI.LoadSettings()
    assert(not HasLocation(), "A saved column selection must remain unchanged")

    UI.ShowSettings("Roster Columns")
    local reset
    for _, object in ipairs(objects) do
        if object.parent == UI.settingsFrame and object.text and object.text:GetText() == "Reset section" then
            reset = object
            break
        end
    end
    assert(reset)
    reset.scripts.OnClick(reset)
    local dialog = assert(env.AshoholicLiveDialog)
    assert(dialog:IsShown())
    dialog.primary.scripts.OnClick(dialog.primary)
    assert(UI.SameTheme(UI.columnOrder, expected), "Resetting roster columns should restore the default order")
    UI.loaded = false
    UI.LoadSettings()
    assert(HasLocation(), "The reset column selection should be saved")
    print("Roster default column checks passed.")
    return
end
if arg[1] == "--roster-hints" then
    local function FindRow(name)
        for _, object in ipairs(objects) do
            if object.character and object.character.name == name and object.cells then return object end
        end
        error("Roster row not found: " .. name)
    end
    local player, alt = FindRow("Hero"), FindRow("Alt")
    local function AssertCentered(row)
        for _, cell in ipairs(row.cells) do
            if cell:IsShown() then
                assert(math.abs(-cell.points[3] + cell:GetHeight() / 2 - row:GetHeight() / 2) < 0.001,
                    "Roster values must be vertically centered")
            end
        end
        assert(not row.hint, "Character rows must not show secondary hints")
    end
    for _, density in ipairs({ "compact", "comfortable", "spacious" }) do
        UI.state.density = density
        UI.Refresh()
        AssertCentered(player)
        AssertCentered(alt)
    end
    UI.state.rowHeight, UI.state.classIconSize, UI.state.classIcons, UI.state.fontDelta = 84, 24, true, 6
    UI.Refresh()
    AssertCentered(player)
    UI.state.rosterFocus = true
    UI.Refresh()
    AssertCentered(player)
    UI.state.rosterFocus = false
    env.time = function() return 1000000 end
    UI.MarkModelDirty()
    UI.Refresh()
    AssertCentered(alt)
    env.time = function() return 100000 end
    UI.MarkModelDirty()
    UI.SetColumnOrder({ "gold", "note" })
    UI.state.columnWidths.character = 150
    UI.Refresh()
    local page = player:GetParent():GetParent():GetParent()
    local nameWidth = player.cells[1]:GetWidth()
    local originalWidth = player:GetWidth()
    UI.ShowSettings("Tabs & Views")
    local toggle
    for _, object in ipairs(objects) do
        if object.text and object.text:GetText() == "Indent character rows" then toggle = object end
    end
    assert(toggle and not UI.state.indentRoster)
    toggle.scripts.OnClick(toggle)
    assert(UI.state.indentRoster and player.points[2] == 12 and player:GetWidth() == originalWidth - 12)
    assert(player.points[2] + player.cells[2].points[2] == page.headers[2].points[2],
        "Indenting the row must keep its other columns aligned with their headers")
    assert(player.points[2] + player.noteHit.points[2] == page.headers[3].points[2],
        "Indenting the row must keep the note click target aligned")
    assert(player.nameHit.points[2] == player.cells[1].points[2],
        "The name click target must follow the indented name")
    assert(player.cells[1]:GetWidth() >= nameWidth,
        "Indenting must preserve space for a name in a minimum-width column")
    assert(UI.Profiles.Capture().options.indentRoster)
    UI.Profiles.store.saved.Indented = UI.Profiles.Capture()
    UI.loaded = false
    UI.LoadSettings()
    UI.Refresh()
    assert(UI.state.indentRoster and player.points[2] == 12, "Indentation must survive a settings reload")
    toggle.scripts.OnClick(toggle)
    assert(not UI.state.indentRoster and player.points[2] == 0 and player:GetWidth() == originalWidth)
    UI.Profiles.store.saved.Indented = UI.Profiles.Capture()
    UI.Profiles.store.saved.Indented.options.indentRoster = true
    UI.Profiles.Use("Indented")
    UI.Refresh()
    assert(UI.state.indentRoster and player.points[2] == 12, "Profiles must restore indentation")
    print("Roster alignment and indentation checks passed.")
    return
end
if arg[1] == "--swap-visibility" then
    local altRow
    for _, object in ipairs(objects) do
        if object.character and object.character.name == "Second" and object.swap then altRow = object; break end
    end
    assert(altRow and altRow.swap:IsShown())
    for _, density in ipairs({ "compact", "comfortable", "spacious" }) do
        UI.state.density = density
        UI.Refresh()
        assert(altRow.swap.points[1] == "RIGHT" and altRow.swap.points[3] == 0)
    end
    altRow.scripts.OnClick(altRow)
    local detailSwap
    for _, object in ipairs(objects) do
        if object.kind == "Button" and object.text and object.text:GetText() == "Swap"
            and object ~= altRow.swap and object:IsVisible() then
            detailSwap = object
            break
        end
    end
    assert(detailSwap)
    UI.ShowSettings("Tabs & Views")
    local toggle
    for _, object in ipairs(objects) do
        if object.text and object.text:GetText() == "Show Swap buttons" and object.checkboxState then toggle = object; break end
    end
    assert(toggle)
    toggle.scripts.OnClick(toggle)
    assert(not UI.state.showSwap and not altRow.swap:IsShown() and not detailSwap:IsShown())
    UI.state.showSwap = true
    UI.loaded = false
    UI.LoadSettings()
    assert(not UI.state.showSwap and not altRow.swap:IsShown() and not detailSwap:IsShown())
    toggle.scripts.OnClick(toggle)
    assert(UI.state.showSwap and altRow.swap:IsShown() and detailSwap:IsShown())
    print("Swap visibility and persistence checks passed.")
    return
end
if rosterScrollCheck then
    local scroll = assert(env.AshoholicLiveRosterScroll)
    if arg[1] == "--roster-scroll" then
        assert(scroll:GetVerticalScroll() == 0, "A visible player must not scroll the account header away")
    else
        local playerRow
        for _, object in ipairs(objects) do
            if object.character and object.character.isPlayer and object.cells then playerRow = object; break end
        end
        assert(playerRow and scroll:GetVerticalScroll() > 0)
        local top = -playerRow.points[3]
        assert(top >= scroll:GetVerticalScroll())
        assert(top + playerRow:GetHeight() <= scroll:GetVerticalScroll() + scroll:GetHeight())
    end
    scroll:SetVerticalScroll(10)
    UI.Refresh()
    assert(scroll:GetVerticalScroll() == 10, "Later refreshes must preserve manual scrolling")
    print("Roster initial scrolling checks passed.")
    return
end
for _, name in ipairs(UI.TAB_NAMES) do
    UI.state.tab = name
    UI.Refresh()
end
if arg[1] ~= "--settings-search-profiles" then
    for _, section in ipairs(UI.SECTIONS) do UI.ShowSettings(section.name) end
end
if arg[1] == "--trial-leaderboard" then
    local observe, requests = nil, {}
    env.CLASS_ICON_TCOORDS = { MAGE = { 0, 0.25, 0, 0.25 }, WARRIOR = { 0.25, 0.5, 0, 0.25 } }
    addon.Integrations.ProjectEbonhold = {
        TrialBoardOptions = function(callback)
            observe = callback
            return { champion = 1, crusader = 3, playerClass = 8,
                classes = { { id = 1, token = "WARRIOR", name = "Warrior" },
                    { id = 8, token = "MAGE", name = "Mage" } } }
        end,
        RequestTrialBoard = function(trial, classId)
            requests[#requests + 1] = { trial, classId }
            return true
        end,
    }
    UI.state.tab = "Trials"
    UI.Refresh()
    local function Click(text)
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.text and object.text:GetText() == text
                and object:IsVisible()
                and (text ~= "Refresh" or object.parent == env.AshoholicTrialLeaderboardScroll.parent) then
                assert(object.scripts.OnClick)(object)
                return
            end
        end
        error("Button not found: " .. text)
    end
    Click("Leaderboard")
    assert(requests[1][1] == 1 and requests[1][2] == 8)
    local body = assert(env.AshoholicTrialLeaderboardScroll).child
    local panel = env.AshoholicTrialLeaderboardScroll.parent
    local classButton
    for _, object in ipairs(objects) do
        if object.kind == "Button" and object.parent == panel and object.points
            and object.points[2] == 256 and object.points[3] == -60 then classButton = object end
    end
    assert(classButton and classButton.text:GetText():find(":14:14:", 1, true))
    UI.state.classIconSize = 24
    UI.Refresh()
    assert(classButton.text:GetHeight() == 24 and classButton.text.points[3] == -2)
    UI.state.classIconSize = 14
    UI.Refresh()
    local function ChooseClass(id)
        classButton.scripts.OnClick(classButton)
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.class and object.class.id == id and object:IsVisible() then
                assert(object.text:GetText():find(":14:14:", 1, true))
                object.scripts.OnClick(object)
                return
            end
        end
        error("Class option not found")
    end
    -- Switching before the first reply queues the selected uncached board.
    ChooseClass(1)
    assert(#requests == 1)
    observe("board", { trial = 1, classFilter = 8, season = 1, seasonName = "Season One", total = 70, myRank = 70,
        rows = { { rank = 1, name = "Mage", class = 8, score = 1000 },
            { rank = 70, name = "Hero", class = 8, score = 140024 } } }, env.time())
    assert(requests[2][1] == 1 and requests[2][2] == 1)
    ChooseClass(8)
    local own
    for _, object in ipairs(objects) do
        if object.parent == body and object.entry and object.entry.name == "Hero" and object:IsShown() then own = object end
    end
    assert(own and own.mine and own.name:GetText():find("(you)", 1, true))
    assert(own:GetHeight() == 34, "Leaderboard rows should use the compact height")
    assert(own.name.justifyV == "MIDDLE" and own.rank.justifyV == "MIDDLE"
        and own.score.justifyV == "MIDDLE" and own.name.points[3] == own.rank.points[3]
        and own.name:GetHeight() == own.rank:GetHeight(),
        "Leaderboard names, ranks and scores must share a vertically centered cell")
    local sidebar
    for _, object in ipairs(objects) do
        if object.tipTitle == "Collapse sidebar" then sidebar = object.parent; break end
    end
    assert(sidebar and math.abs((env.AshoholicTrialLeaderboardScroll:GetTop()
        - env.AshoholicTrialLeaderboardScroll:GetHeight()) - (sidebar:GetTop() - sidebar:GetHeight())) < 0.001,
        "The leaderboard viewport must align with the sidebar")
    UI.frame:SetSize(1520, 920)
    UI.Refresh()
    assert(math.abs((env.AshoholicTrialLeaderboardScroll:GetTop()
        - env.AshoholicTrialLeaderboardScroll:GetHeight()) - (sidebar:GetTop() - sidebar:GetHeight())) < 0.001,
        "The leaderboard must remain aligned after resizing")
    UI.state.classIconSize = 24
    UI.Refresh()
    assert(own:GetHeight() >= 34 and own.name:GetHeight() == 24,
        "Compact rows must still fit large class icons")
    UI.state.classIconSize = 14
    UI.Refresh()
    assert(own.gap:IsShown() and own.gap:GetText() == "68 more")
    own.scripts.OnEnter(own)
    local tooltip = table.concat(env.GameTooltip.lines, "\n")
    assert(tooltip:find("Rank: #70 of 70 (top 100%)", 1, true))
    assert(tooltip:find("Damage: 140,024", 1, true))
    own.scripts.OnLeave(own)
    observe("board", { trial = 1, classFilter = 1, season = 1, seasonName = "Season One", total = 0,
        rows = {} }, env.time())
    Click("Crusader")
    assert(requests[3][1] == 3 and requests[3][2] == nil)
    observe("board", { trial = 3, season = 1, seasonName = "Season One", total = 976, myRank = 5,
        rows = { { rank = 5, name = "Other", class = 1, score = 1099999834, teamSize = 2 } } }, env.time())
    local team
    for _, object in ipairs(objects) do
        if object.parent == body and object.entry and object.entry.name == "Other" and object:IsShown() then team = object end
    end
    assert(team and team.mine and team.name:GetText():find("(your team)", 1, true))
    team.scripts.OnEnter(team)
    tooltip = table.concat(env.GameTooltip.lines, "\n")
    assert(tooltip:find("Waves cleared: 10", 1, true))
    assert(tooltip:find("Team: 2 players", 1, true))
    team.scripts.OnLeave(team)
    Click("Champion")
    assert(#requests == 3 and own:IsShown())
    Click("Crusader")
    assert(#requests == 3 and team:IsShown())
    Click("Refresh")
    assert(#requests == 4 and requests[4][1] == 3)
    observe("timeout")
    assert(team:IsShown())
    Click("Personal records")
    assert(env.AshoholicTrialScroll:IsVisible())
    local personal
    for _, object in ipairs(objects) do
        if object.parent == env.AshoholicTrialScroll.child and object.character and object.cells
            and object:IsShown() then personal = object; break end
    end
    assert(personal and personal:GetHeight() == 34, "Personal-record rows should match the compact leaderboard")
    for _, cell in ipairs(personal.cells) do
        assert(cell.justifyV == "MIDDLE" and cell.points[3] == personal.cells[1].points[3]
            and cell:GetHeight() == personal.cells[1]:GetHeight(),
            "Personal-record cells must share a vertically centered line")
    end
    UI.state.classIconSize, UI.state.fontDelta = 24, 18
    UI.ApplyAppearance()
    assert(personal:GetHeight() >= 41 and personal.cells[1]:GetHeight() >= 33,
        "Personal-record rows must grow to fit larger fonts and class icons")
    assert(personal.cells[1].font[2] == 30 and personal.cells[1].justifyV == "MIDDLE",
        "Personal-record alignment must survive a font repaint")
    print("Trial leaderboard dashboard checks passed.")
    return
end
if arg[1] == "--currency-icons" then
    UI.ShowSettings("Icons")
    local body, toggle, slider, minimapToggle = UI.Settings.bodies["Icons"]
    local cards = {}
    for _, object in ipairs(objects) do
        if object.parent == body and object.text and object.text:GetText() == "Show currency icons" then
            toggle = object
        elseif object.parent == body and object.text and object.text:GetText() == "Show minimap icon" then
            minimapToggle = object
        elseif object.parent == body and object.kind == "Slider" and object.points[3] == -80 then
            slider = object
        elseif object.definition and object.title and object.value then
            cards[#cards + 1] = object
        end
    end
    assert(toggle and slider and #cards == 5 and toggle.checkboxState and slider:GetValue() == 24)
    assert(minimapToggle and -minimapToggle.points[3] + minimapToggle:GetHeight() <= body:GetHeight(),
        "All icon controls must fit the minimum Settings window")
    local scheduled = UI.NextFrame
    UI.NextFrame = function(work) work() end
    local valueTop, titleTop, height = cards[1].value.points[3], cards[1].title.points[3], cards[1]:GetHeight()
    for size = 10, 24 do
        slider:SetValue(size)
        assert(UI.state.currencyIconSize == size)
        for _, card in ipairs(cards) do
            assert(card.icon:IsShown() and card.icon:GetWidth() == size and card.icon:GetHeight() == size
                and card.icon.texture == "Interface\\Icons\\" .. card.definition.icon)
            assert(card.title:GetText() == card.definition.title and card.title.points[2] == 40
                and card.value.points[2] == 40 and card.title.points[3] == titleTop
                and card.value.points[3] == valueTop and card:GetHeight() == height,
                "Changing icon size must not move either text line or change card height")
            assert(-card.title.points[3] + card.title:GetHeight() <= -card.value.points[3],
                "The title and value must not overlap")
        end
    end
    local windowWidth, windowHeight = UI.frame:GetWidth(), UI.frame:GetHeight()
    local cardWidth, textWidth = cards[1]:GetWidth(), cards[1].value:GetWidth()
    UI.frame:SetSize(windowWidth + 200, windowHeight)
    for _, card in ipairs(cards) do
        assert(math.abs(card:GetWidth() - cardWidth - 40) < 0.001
            and math.abs(card.value:GetWidth() - textWidth - 40) < 0.001
            and card.value.points[3] == valueTop, "Cards and their text must adapt to window width")
    end
    UI.frame:SetSize(windowWidth, windowHeight)
    toggle.scripts.OnClick(toggle)
    assert(not UI.state.currencyIcons and not toggle.checkboxState)
    for _, card in ipairs(cards) do
        assert(not card.icon:IsShown() and card.title.points[2] == 10 and card.value.points[2] == 10
            and math.abs(card.value:GetWidth() - textWidth - 30) < 0.001
            and card.value.points[3] == valueTop, "Hiding icons must reclaim space without moving the value down")
    end
    UI.SaveSettings()
    UI.loaded = false
    UI.LoadSettings()
    assert(not UI.state.currencyIcons and UI.state.currencyIconSize == 24,
        "Hidden icons must retain their size across reloads")
    toggle.scripts.OnClick(toggle)
    assert(UI.state.currencyIcons and UI.state.currencyIconSize == 24)
    assert(cards[1].icon:IsShown() and cards[1].icon:GetWidth() == 24,
        "The size must survive hiding and showing icons")
    slider:SetValue(1)
    assert(UI.state.currencyIconSize == 10 and cards[1].icon:GetWidth() == 10)
    slider:SetValue(22)
    UI.NextFrame = scheduled
    UI.SaveSettings()
    UI.state.currencyIcons, UI.state.currencyIconSize = false, 10
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.state.currencyIcons and UI.state.currencyIconSize == 22,
        "Currency icon preferences must persist in the active profile")
    assert(UI.CaptureTheme().options.currencyIcons == nil and UI.CaptureTheme().options.currencyIconSize == nil,
        "Currency icons are profile preferences, not theme data")
    local otherProfile = UI.Profiles.Capture()
    otherProfile.options.currencyIcons, otherProfile.options.currencyIconSize = false, 19
    UI.Profiles.store.saved.OtherCurrencyIcons = otherProfile
    UI.Profiles.Use("OtherCurrencyIcons")
    assert(not UI.state.currencyIcons and UI.state.currencyIconSize == 19)
    UI.Profiles.Use("Default")
    assert(UI.state.currencyIcons and UI.state.currencyIconSize == 22,
        "Switching profiles must restore each profile's currency icon settings")
    UI.state.fontDelta = 12
    UI.ApplyAppearance()
    for _, card in ipairs(cards) do
        assert(card:GetHeight() > height and card.title:GetHeight() >= 23 and card.value:GetHeight() >= 30
            and -card.title.points[3] + card.title:GetHeight() <= -card.value.points[3]
            and -card.value.points[3] + card.value:GetHeight() <= card:GetHeight(),
            "Larger fonts must expand the card without overlapping or clipping the text")
    end
    assert(body.SearchTarget("Currency icon size") and body.SearchTarget("Show currency icons"))
    UI.Settings.sections["Icons"].reset()
    assert(UI.state.currencyIcons and UI.state.currencyIconSize == 24)
    assert(UI.state.classIcons and UI.state.classIconSize == 22 and UI.state.statusStyle == "words"
        and UI.state.logo == UI.LOGOS[1] and not addon.Data.GetMinimapSettings().hidden,
        "Resetting Icons must restore all approved defaults")
    print("Currency icon controls, layout and persistence checks passed.")
    return
end
if arg[1] == "--raid-scrollbar-theme" then
    UI.state.tab = "Raids"
    UI.Refresh()
    local raidPage = env.AshoholicLiveRaidMatrix.parent
    local raidBar
    for _, object in ipairs(objects) do
        if object.parent == raidPage and object.kind == "Slider" and object.points[2] == 210
            and object:GetThumbTexture() then raidBar = object end
    end
    assert(raidBar)
    local rosterBar = env.AshoholicLiveRosterScroll.parent.horizontalBar
    UI.Copy(UI.BUTTON_BG, { 0.21, 0.12, 0.17, 1 })
    UI.Copy(UI.BORDER, { 0.4, 0.3, 0.2, 1 })
    UI.Copy(UI.GOLD, { 0.7, 0.4, 0.3, 1 })
    UI.ApplyAppearance()
    UI.state.tab = "Roster"
    UI.Refresh()
    assert(UI.SameTheme(raidBar.backdropColor, rosterBar.backdropColor)
        and UI.SameTheme(raidBar.backdropBorderColor, rosterBar.backdropBorderColor)
        and UI.SameTheme(raidBar.thumb.vertexColor, rosterBar.thumb.vertexColor),
        "The raid and roster horizontal bars must share theme colors")
    print("Raid horizontal scrollbar theme checks passed.")
    return
end
if arg[1] == "--class-icons" then
    env.CLASS_ICON_TCOORDS = { MAGE = { 0, 0.25, 0, 0.25 }, WARRIOR = { 0.25, 0.5, 0, 0.25 } }
    assert(UI.state.classIconSize == 22)

    UI.ShowSettings("Icons")
    local body, slider = UI.Settings.bodies["Icons"]
    for _, object in ipairs(objects) do
        if object.parent == body and object.kind == "Slider" and object.low == 10 and object.high == 24
            and object.points[3] == -185 then
            slider = object
            break
        end
    end
    assert(slider and slider:GetValue() == 22)
    slider:SetValue(1)
    assert(UI.state.classIconSize == 10)
    assert(UI.ClassName(UI.model.accounts[1].characters[1]):find(":10:10:", 1, true))
    slider:SetValue(24)
    assert(UI.state.classIconSize == 24)
    UI.SaveSettings()
    UI.state.classIconSize = 14
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.state.classIconSize == 24)

    local character = UI.model.accounts[1].characters[1]
    assert(UI.ClassName(character):find(":24:24:", 1, true))
    UI.state.classIcons = false
    assert(not UI.ClassName(character):find("|T", 1, true))
    UI.state.classIcons = true
    for _, tab in ipairs({ "Roster", "Raids", "Activities", "Trials" }) do
        UI.state.tab = tab
        UI.Refresh()
        local found = false
        for _, object in ipairs(objects) do
            if object.kind == "FontString" and object:IsVisible()
                and object:GetText():find(":24:24:", 1, true) then
                assert(object:GetHeight() >= 24, tab .. " class icon must fit its label")
                if tab == "Roster" and object.parent.swap and object.parent.cells then
                    assert(-object.points[3] + object:GetHeight() <= object.parent:GetHeight())
                elseif tab == "Activities" and object.parent.track then
                    assert(-object.parent.track.points[3] >= object:GetHeight())
                    assert(object.parent:GetHeight() >= -object.parent.track.points[3] + 5)
                elseif tab == "Trials" and object.parent.cells then
                    assert(-object.points[3] + object:GetHeight() <= object.parent:GetHeight())
                end
                found = true
            end
        end
        assert(found, tab .. " must show the selected class icon size")
    end
    local raidScroll = assert(env.AshoholicLiveRaidMatrix)
    assert(raidScroll.points[3] == -145)
    UI.Settings.sections["Icons"].reset()
    assert(UI.state.classIconSize == 22)
    print("Class icon size checks passed.")
    return
end
if arg[1] == "--theme-icons" then
    UI.ApplyPreset(UI.THEMES[1])
    local legacy = UI.CaptureTheme()
    legacy.options.iconStyle, legacy.options.classIcons = "large", false
    legacy.options.classIconSize, legacy.options.statusStyle = 22, "icons"
    legacy.options.logo = "Interface\\Icons\\INV_Misc_QuestionMark"
    local validated = UI.ValidAppearance(legacy)
    assert(validated.options.iconStyle == nil and validated.options.logo == nil)

    UI.ShowSettings("Icons")
    local body = UI.Settings.bodies["Icons"]
    local currencyToggle
    for _, object in ipairs(objects) do
        if object.parent == body and object.text and object.text:GetText() == "Show currency icons" then
            currencyToggle = object
            break
        end
    end
    assert(currencyToggle)
    currencyToggle.scripts.OnClick(currencyToggle)
    assert(not UI.state.currencyIcons and not UI.ThemeChanged())
    UI.Settings.RequestClose()
    assert(not UI.settingsFrame:IsShown())

    local columns = UI.Clone(UI.columnOrder)
    UI.state.numberFormats.ash = "compact"
    UI.ApplyCustomTheme({ id = 100, name = "Old theme", appearance = validated })
    assert(not UI.state.currencyIcons and UI.state.classIcons)
    assert(UI.SameTheme(UI.columnOrder, columns) and UI.state.numberFormats.ash == "compact")
    assert(UI.CaptureTheme().options.classIconSize == nil)
    UI.RememberTheme()
    UI.GOLD[1] = UI.GOLD[1] / 2
    UI.state.classIconSize = 24
    assert(UI.ThemeChanged())
    UI.RestoreThemeCheckpoint()
    assert(not UI.ThemeChanged() and UI.state.classIconSize == 24)

    local oldProfile = UI.Profiles.Capture()
    oldProfile.appearance = legacy
    for _, key in ipairs({ "currencyIcons", "currencyIconSize", "classIcons", "classIconSize", "statusStyle", "logo" }) do
        oldProfile.options[key] = nil
    end
    UI.Profiles.store.saved.LegacyIcons = oldProfile
    UI.Profiles.Use("LegacyIcons")
    assert(UI.state.currencyIcons and UI.state.currencyIconSize == 22 and UI.state.classIcons == false)
    assert(UI.state.classIconSize == 22 and UI.state.statusStyle == "icons")
    assert(UI.state.logo == "Interface\\Icons\\INV_Misc_QuestionMark")
    local newProfile = UI.Profiles.Capture()
    assert(newProfile.options.classIcons == false and newProfile.options.classIconSize == 22)
    assert(newProfile.appearance.options.classIconSize == nil)
    UI.Profiles.store.saved.NewIcons = newProfile
    UI.state.classIcons, UI.state.classIconSize = true, 14
    UI.Profiles.Use("NewIcons")
    assert(UI.state.classIcons == false and UI.state.classIconSize == 22)
    print("Theme and icon separation checks passed.")
    return
end
if arg[1] == "--settings-search-profiles" then
    local function Button(parent, text)
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.parent == parent and object.text
                and object.text:GetText() == text and object:IsVisible() then return object end
        end
        error("Missing button: " .. text)
    end
    local function Click(button) button.scripts.OnClick(button) end
    UI.ShowSettings("Profiles & Sharing")
    local frame, body = UI.settingsFrame, UI.Settings.bodies["Profiles & Sharing"]
    assert(frame.searchHint:GetParent() == frame.search and frame.searchHint:IsVisible(),
        "The empty-input hint must render above the search background")
    Click(Button(body, "Copy from..."))
    local empty
    for _, object in ipairs(objects) do
        if object.parent == env.AshoholicProfileList.child and object.kind == "FontString" then empty = object end
    end
    assert(empty and empty:IsVisible() and empty:GetText():find("No other profiles", 1, true))
    env.AshoholicProfilePicker:Hide()
    local function Search(text)
        frame.search:SetText(text)
        frame.search.scripts.OnTextChanged(frame.search)
        return frame.searchResults
    end
    local function Result(text)
        for _, row in ipairs(frame.searchResults.rows) do
            if row:IsShown() and row.text:GetText() == text then return row end
        end
        error("Missing search result: " .. text)
    end
    local function RunNextFrame()
        for _, object in ipairs(objects) do
            if object.kind == "Frame" and not object.parent and object:IsShown() and object.scripts.OnUpdate then
                object.scripts.OnUpdate(object, 0.1)
            end
        end
    end
    local function Highlight()
        for _, object in ipairs(objects) do
            if object.remaining and object:IsShown() then return object end
        end
        error("Search highlight not shown")
    end
    assert(not UI.Settings.bodies["Customize Theme"])
    local savedCount, saveProfiles = 0, Data.SaveUIProfiles
    Data.SaveUIProfiles = function(value) savedCount = savedCount + 1; saveProfiles(value) end
    Search("  GLOBAL font ")
    assert(not frame.searchHint:IsShown(), "Typing must hide the search hint")
    assert(Result("Global font").section == "Customize Theme")
    assert(not UI.Settings.bodies["Customize Theme"] and savedCount == 0,
        "Searching must not build sections or save preferences")
    assert(frame.resetButton.disabled and not body:IsShown())
    Click(Result("Global font"))
    assert(UI.Settings.current == "Customize Theme" and UI.Settings.bodies["Customize Theme"]:IsShown())
    local editorBar = env.AshoholicThemeEditorScrollBar
    editorBar:SetMinMaxValues(0, 0)
    RunNextFrame()
    assert(env.AshoholicThemeEditor:GetVerticalScroll() > 0, "A search result must scroll to its control")
    assert(editorBar:GetValue() == env.AshoholicThemeEditor:GetVerticalScroll(),
        "A newly built page must synchronize its scrollbar with the search position")
    local marker = Highlight()
    assert(not marker.mouseEnabled and marker.parent:GetParent() == env.AshoholicThemeEditor.child)
    marker.scripts.OnUpdate(marker, 2.5)
    assert(marker.alpha < 1 and marker:IsShown(), "The search highlight must fade")
    marker.scripts.OnUpdate(marker, 0.5)
    assert(not marker:IsShown(), "The search highlight must disappear")
    assert(frame.search:GetText() == "" and not frame.searchResults:IsShown())
    assert(frame.searchHint:IsVisible(), "Clearing search must restore the hint")
    Search("window scale")
    Click(Result("Window scale"))
    editorBar:SetMinMaxValues(0, 0)
    RunNextFrame()
    local editor = env.AshoholicThemeEditor
    local scaleTarget = UI.Settings.bodies["Customize Theme"].SearchTarget("Window scale")
    local expected = editor.child:GetTop() - scaleTarget.parent:GetTop() + scaleTarget.y - 12
    assert(math.abs(editor:GetVerticalScroll() - math.min(expected, editor.child:GetHeight() - editor:GetHeight())) < 0.001,
        "Window scale must be brought into view regardless of the previous scroll position")
    assert(editorBar:GetValue() == editor:GetVerticalScroll(), "The thumb must match the Window scale position")
    Search("character notes")
    Click(Result("Character notes"))
    RunNextFrame()
    assert(frame.status:GetText():find("Choose Custom", 1, true), "Hidden sync categories must explain the next step")
    local custom = UI.Settings.bodies.Sync.SearchTarget("Character notes").parent
    assert(custom.text:GetText() == "( ) Custom",
        "Searching must not change Full sync into Custom")
    Click(custom)
    Search("character notes")
    Click(Result("Character notes"))
    RunNextFrame()
    assert(Highlight().parent.text:GetText():find("Character notes", 1, true),
        "A visible sync category must highlight its own checkbox")
    assert(env.AshoholicSyncPage:GetVerticalScroll() > 0)
    Search("character note")
    Click(Result("Character note"))
    RunNextFrame()
    assert(frame.status:GetText():find("Choose an account", 1, true))
    assert(Highlight().parent.text:GetText() == "Characters")
    Search("how to sync accounts")
    Click(Result("How to sync accounts"))
    -- The mock does not measure wrapped help text; give it a scrollable height.
    env.AshoholicSettingsHelp.child:SetHeight(1300)
    RunNextFrame()
    assert(env.AshoholicSettingsHelp:GetVerticalScroll() > 0, "Help results must scroll to their text")
    Search("window scale")
    Click(Result("Window scale"))
    UI.Settings.ShowSection("Themes")
    RunNextFrame()
    assert(not marker:IsShown(), "A queued result must not highlight a page after navigating away")
    Search("compact ash")
    assert(Result("Soul Ash number format").section == "Numbers & Currency")
    Search("silver roster")
    Click(Result("Show silver and copper in Roster"))
    assert(UI.Settings.current == "Numbers & Currency")
    Search("soul anchor column")
    Click(Result("Soul anchor column"))
    RunNextFrame()
    local columnsScroll = env.AshoholicRosterColumnsScroll
    assert(columnsScroll:GetVerticalScroll() > 0 and Highlight().parent == columnsScroll.child,
        "Column search must scroll and highlight the reordered list")
    UI.Settings.ShowSection("Numbers & Currency")
    Search("%[")
    assert(frame.searchResults.empty:IsShown(), "Search punctuation must be literal, not a Lua pattern")
    local count = #objects
    Search("%[")
    assert(#objects == count, "Repeated queries must reuse search rows")
    Search("   ")
    assert(not frame.searchResults:IsShown() and not frame.resetButton.disabled)
    assert(UI.Settings.bodies["Numbers & Currency"]:IsShown())
    Data.SaveUIProfiles = saveProfiles

    -- Every advertised result must identify a location, even when it needs
    -- an account, a custom preset, or a sync choice before it can be used.
    for _, entry in ipairs(UI.SECTIONS) do
        UI.Settings.ShowSection(entry.name)
        local section = UI.Settings.sections[entry.name]
        local page = UI.Settings.bodies[entry.name]
        for _, option in ipairs(section.search or {}) do
            local label = type(option) == "table" and option[1] or option
            assert(page.SearchTarget and page.SearchTarget(label), entry.name .. ": missing search target for " .. label)
        end
    end

    UI.Settings.ShowSection("Profiles & Sharing")
    local store = UI.Profiles.store
    local source = UI.Profiles.Capture()
    source.options.numberFormats.ash = "compact"
    store.saved.Source = source
    for index = 1, 12 do store.saved["Extra" .. index] = UI.Clone(source) end
    local function ProfileRow(name)
        for _, object in ipairs(objects) do
            if object.profileName == name and object:IsVisible() then return object end
        end
        error("Missing profile: " .. name)
    end
    Click(Button(body, "Choose profile..."))
    local picker, scroll = env.AshoholicProfilePicker, env.AshoholicProfileList
    assert(scroll.child:GetHeight() > scroll:GetHeight(), "Long profile lists must scroll")
    Click(ProfileRow("Source"))
    assert(UI.state.profile == "Source" and not picker:IsShown())
    assert(store.account == "Source" and UI.state.numberFormats.ash == "compact")
    Click(Button(body, "Choose profile..."))
    Click(ProfileRow("Default"))
    Click(Button(body, "This character"))
    assert(store.characters.guid == "Default")
    local original = store.saved.Default.options.numberFormats.ash
    local sourceBeforeCopy = UI.Clone(store.saved.Source)
    Click(Button(body, "Copy from..."))
    Click(ProfileRow("Source"))
    local dialog = assert(env.AshoholicLiveDialog)
    assert(dialog:IsShown() and dialog.text:GetText():find("'Default'", 1, true))
    assert(store.saved.Default.options.numberFormats.ash == original, "Copy needs confirmation")
    Click(dialog.secondary)
    assert(store.saved.Default.options.numberFormats.ash == original, "Cancelling must preserve the target")
    Click(Button(body, "Copy from..."))
    Click(ProfileRow("Source"))
    Click(dialog.primary)
    assert(UI.state.profile == "Default" and UI.state.numberFormats.ash == "compact")
    assert(store.characters.guid == "Default" and UI.SameTheme(store.saved.Source, sourceBeforeCopy))
    store.saved.Default.options.numberFormats.ash = "full"
    assert(store.saved.Source.options.numberFormats.ash == "compact", "Copied profiles must not share nested tables")
    Click(Button(body, "Copy from..."))
    Click(ProfileRow("Source"))
    UI.Profiles.Use("Source")
    Click(dialog.primary)
    assert(store.saved.Default.options.numberFormats.ash == "full",
        "A changed active profile must not overwrite the old target")
    Click(Button(body, "Export current theme..."))
    assert(dialog:GetWidth() == 740 and dialog.boxScroll:GetHeight() == 308)
    UI.HideDialog()
    local pooled = #objects
    Click(Button(body, "Choose profile..."))
    picker:Hide()
    Click(Button(body, "Copy from..."))
    picker:Hide()
    assert(#objects == pooled, "Profile selection must reuse its window and rows")
    Click(Button(body, "Copy from..."))
    local stale = ProfileRow("Extra1")
    store.saved.Extra1 = nil
    Click(stale)
    assert(not dialog:IsShown() and UI.state.profile == "Source",
        "A stale picker row must not copy a missing profile")
    print("Settings search and profile selection checks passed.")
    return
end
if arg[1] == "--dialog" then
    local cancelled, accepted = 0, nil
    local code = "ASHT1:" .. string.rep("a1", 10000)
    UI.Dialog("Export theme", "Copy this string.", {
        box = code, onCancel = function() cancelled = cancelled + 1 end,
    })
    local dialog = assert(env.AshoholicLiveDialog)
    assert(dialog.boxScroll.child == dialog.box and dialog.box.multiline)
    assert(dialog.boxScroll:GetHeight() == 62 and dialog.box:GetText() == code)
    assert(dialog.box.focused and dialog.box.highlighted)
    dialog.boxScroll.verticalRange = 400
    dialog.box.scripts.OnCursorChanged(dialog.box, 0, -180, 1, 12)
    assert(dialog.boxScroll:GetVerticalScroll() == 130)
    local bar = assert(env.AshoholicDialogInputScrollScrollBar)
    bar.scripts.OnMouseDown(bar)
    dialog.boxScroll:SetVerticalScroll(240)
    dialog.box.scripts.OnCursorChanged(dialog.box, 0, 0, 1, 12)
    assert(dialog.boxScroll:GetVerticalScroll() == 240,
        "Caret notifications must not fight a scrollbar drag")
    bar.scripts.OnMouseUp(bar)
    dialog.box.scripts.OnCursorChanged(dialog.box, 0, 0, 1, 12)
    assert(dialog.boxScroll:GetVerticalScroll() == 0)
    assert(not dialog.scripts.OnDragStart and dialog.dragHandle.scripts.OnDragStart,
        "Only the header should move the dialog")
    dialog.box.scripts.OnEscapePressed(dialog.box)
    assert(not dialog:IsShown() and not dialog.box.focused and cancelled == 1)
    UI.Dialog("Import theme", "Paste a string.", {
        box = "", primary = "Import", onAccept = function(value) accepted = value end,
    })
    dialog.box:SetText(code)
    dialog.primary.scripts.OnClick(dialog.primary)
    assert(accepted == code and not dialog:IsShown() and cancelled == 1)
    UI.Dialog("Export theme", "Copy this string.", { box = code, largeBox = true })
    assert(dialog:GetWidth() == 740 and dialog:GetHeight() == 480)
    assert(dialog.boxScroll:GetWidth() == 670 and dialog.boxScroll:GetHeight() == 308)
    assert(dialog.box:GetText() == code and dialog.box.focused and dialog.box.highlighted)
    UI.Dialog("New profile", "Enter a name.", { box = "Example" })
    assert(dialog:GetWidth() == 460 and dialog.boxScroll:GetHeight() == 62,
        "Ordinary dialogs must return to the compact layout")
    UI.Dialog("Replace profile settings", "Confirm a longer message.", { primary = "Replace" })
    assert(dialog.text:GetHeight() == 158, "Messages without an editor need the full text area")
    UI.ShowSettings("Profiles & Sharing")
    local import
    for _, object in ipairs(objects) do
        if object.kind == "Button" and object.text and object.text:GetText() == "Import theme..."
            and object:IsVisible() then
            import = object
            break
        end
    end
    assert(import, "Theme import button not found")
    import.scripts.OnClick(import)
    assert(dialog:GetWidth() == 740 and dialog:GetHeight() == 480)
    assert(dialog.boxScroll:GetWidth() == 670 and dialog.boxScroll:GetHeight() == 308)
    print("Dialog scrolling and Escape checks passed.")
    return
end
if arg[1] == "--windows-cards" then
    local function Button(parent, text)
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.parent == parent and object.text
                and object.text:GetText() == text and object:IsVisible() then return object end
        end
        error("Button not found: " .. text)
    end
    local function Near(a, b) assert(math.abs(a - b) < 0.00001) end
    local function MaximizeButton(parent)
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.parent == parent and object.IsMaximized then return object end
        end
        error("Maximize button not found")
    end
    local roster = UI.frame
    roster:ClearAllPoints()
    roster:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 12, -34)
    local maximize = MaximizeButton(roster)
    assert(not maximize.windowIconParts[5]:IsShown() and not maximize.windowIconParts[6]:IsShown())
    maximize.scripts.OnClick(maximize)
    assert(maximize.windowIconParts[5]:IsShown() and maximize.windowIconParts[6]:IsShown())
    Near(roster:GetScale(), UI.BaseScale() * UI.state.scale)
    Near(roster:GetWidth() * roster:GetScale(), 1888)
    Near(roster:GetHeight() * roster:GetScale(), 1048)
    assert(select(1, roster:GetPoint()) == "CENTER")
    UI.ApplyScale()
    Near(roster:GetScale(), UI.BaseScale() * UI.state.scale)
    UI.RestoreRosterWindow()
    assert(not maximize.windowIconParts[5]:IsShown() and not maximize.windowIconParts[6]:IsShown())
    Near(roster:GetScale(), UI.BaseScale() * UI.state.scale)
    local point, _, _, x, y = roster:GetPoint()
    assert(point == "TOPLEFT" and x == 12 and y == -34)
    maximize.scripts.OnClick(maximize)
    roster:Hide()
    UI.ShowWindow()
    assert(maximize.IsMaximized() and select(1, roster:GetPoint()) == "CENTER")
    maximize.scripts.OnClick(maximize)

    UI.ShowSettings("Themes")
    local settings = UI.settingsFrame
    settings:ClearAllPoints()
    settings:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 22, -44)
    local settingsMax = MaximizeButton(settings)
    settingsMax.scripts.OnClick(settingsMax)
    assert(settingsMax.windowIconParts[5]:IsShown() and settingsMax.windowIconParts[6]:IsShown())
    Near(settings:GetScale(), UI.BaseScale())
    Near(settings:GetWidth(), 1888 / UI.BaseScale())
    Near(settings:GetHeight(), 1048 / UI.BaseScale())
    UI.ShowSettings("Themes")
    Near(settings:GetScale(), UI.BaseScale())
    settingsMax.scripts.OnClick(settingsMax)
    assert(not settingsMax.windowIconParts[5]:IsShown() and not settingsMax.windowIconParts[6]:IsShown())
    assert(settings:GetWidth() == 900 and settings:GetHeight() == 600)
    point, _, _, x, y = settings:GetPoint()
    assert(point == "TOPLEFT" and x == 22 and y == -44)

    local appearance = UI.CaptureTheme()
    appearance.colors[1] = { 0.1, 0.2, 0.3, 1 }
    appearance.colors[6] = { 0.7, 0.8, 0.9, 1 }
    UI.customThemes[1] = { id = 1, name = "First", appearance = appearance }
    UI.customThemes[2] = { id = 2, name = "Second", appearance = UI.Clone(appearance) }
    UI.customThemes[3] = { id = 3, name = "Third", appearance = UI.Clone(appearance) }
    UI.Settings.ShowSection("Themes")
    local function Card(id)
        for _, object in ipairs(objects) do
            if object.theme and object.theme.id == id and object:IsVisible() then return object end
        end
        error("Custom card not found: " .. id)
    end
    local first, second, third = Card(1), Card(2), Card(3)
    assert(first.points[2] == 0 and second.points[2] == 320)
    assert(third.points[3] < first.points[3])
    assert(first.swatches[1].vertexColor[1] == 0.1 and first.swatches[4].vertexColor[1] == 0.7)
    Button(second, "Star").scripts.OnClick()
    assert(Card(2).theme.starred and Card(2).points[2] == 0)
    Card(1).scripts.OnClick()
    assert(UI.state.customTheme == 1)
    assert(Button(Card(1), "Edit") and Button(Card(1), "Rename") and Button(Card(1), "Delete"))
    UI.ShowSettings("Customize Theme")
    for _, object in ipairs(objects) do
        assert(not (object.kind == "Button" and object.text and object.text:GetText() == "Hex"))
    end
    print("Window and custom preset checks passed.")
    return
end
if arg[1] == "--fonts-no-media" then
    UI.ShowSettings("Customize Theme")
    for _, object in ipairs(objects) do
        if object.kind == "Button" and object.text and object.text:GetText() == "Friz Quadrata"
            and object:IsVisible() then
            object.scripts.OnClick(object)
            UI.RefreshSettings()
            for _, row in ipairs(objects) do
                if row.kind == "Button" and row.text and row.text:GetText() == "Morpheus"
                    and row:IsVisible() then
                    assert(row.text.font[1] == "Fonts\\MORPHEUS.TTF")
                    print("Font dropdown fallback checks passed.")
                    return
                end
            end
        end
    end
    error("Built-in font choices were not shown.")
end
if arg[1] == "--fonts" then
    UI.ShowSettings("Customize Theme")
    local function FindFontButton(text)
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.text and object.text:GetText() == text
                and object:IsVisible() then return object end
        end
    end
    local globalFont = assert(FindFontButton("Friz Quadrata"))
    globalFont.scripts.OnClick(globalFont)
    local firstShared = assert(FindFontButton("Shared 01"))
    assert(firstShared.text.font[1] == sharedFonts["Shared 01"])
    local menu = firstShared.parent
    UI.RefreshSettings()
    assert(menu:IsVisible(), "A data refresh must not close an open font dropdown")
    local positions = {}
    for index, choice in ipairs(menu.options) do positions[choice[2]] = index end
    assert(positions["SWF!T"] < positions.Taurus and positions.Taurus < positions["Tellural Alt"]
        and positions["Tellural Alt"] < positions.TGL, "Font names must be sorted alphabetically")
    firstShared.parent.scripts.OnMouseWheel(firstShared.parent, -100)
    local lastShared = assert(FindFontButton("Shared 12"))
    assert(lastShared.text.font[1] == sharedFonts["Shared 12"])
    assert(menu.offset == menu.maximum and menu.slider:GetValue() == menu.maximum,
        "Scrolling down must move the scrollbar down")
    menu.rows[1].scripts.OnMouseWheel(menu.rows[1], 1)
    assert(menu.offset == menu.maximum - 3 and menu.slider:GetValue() == menu.offset,
        "Scrolling up over a row must move the scrollbar up")
    menu.slider:SetValue(0)
    assert(FindFontButton("Shared 01"))
    menu.slider:SetValue(menu.maximum)
    lastShared = assert(FindFontButton("Shared 12"))
    lastShared.scripts.OnClick(lastShared)
    assert(UI.state.font == sharedFonts["Shared 12"])
    assert(globalFont.text:GetText() == "Shared 12" and globalFont.text.font[1] == sharedFonts["Shared 12"])
    local inheritFont = assert(FindFontButton("Global font"))
    assert(inheritFont.text.font[1] == sharedFonts["Shared 12"])
    inheritFont.scripts.OnClick(inheritFont)
    local override = assert(FindFontButton("Shared 01"))
    override.scripts.OnClick(override)
    assert(UI.state.fontRoles.title.font == sharedFonts["Shared 01"])
    assert(inheritFont.text.font[1] == sharedFonts["Shared 01"])
    inheritFont.scripts.OnClick(inheritFont)
    override.parent.scripts.OnMouseWheel(override.parent, 100)
    local inheritChoice
    for _, object in ipairs(objects) do
        if object.kind == "Button" and object.text and object.text:GetText() == "Global font"
            and object:IsVisible() and object.parent ~= inheritFont.parent then
            inheritChoice = object
        end
    end
    assert(inheritChoice)
    inheritChoice.scripts.OnClick(inheritChoice)
    assert(not UI.state.fontRoles.title and inheritFont.text.font[1] == sharedFonts["Shared 12"])
    print("Font dropdown checks passed.")
    return
end
local function VisibleText(fragment)
    for _, object in ipairs(objects) do
        if object.kind == "FontString" and object:IsVisible()
            and string.find(tostring(object.textValue), fragment, 1, true) then return true end
    end
    return false
end
UI.state.tab = "Activities"
UI.Refresh()
assert(VisibleText("Claim costs 2g 1s 23c"), "Paid Call Board claim must show its exact cost")
if arg[1] == "--activities" then
    local hero = roster[1].characters[1]
    hero.activities.quests[3] = { title = "Shared quest", cadence = "weekly", done = 1, max = 1,
        state = 2, accountWide = true, rewards = { shards = 5 } }
    hero.activities.quests[5] = { title = "One-time quest", cadence = "once", done = 1, max = 1,
        state = 2, accountWide = false, rewards = { ash = 1 } }
    hero.activities.quests[2].rewards.shards = 2
    local second = UI.Clone(hero)
    second.name, second.isPlayer = "Second", false
    second.activities.updatedAt = 95000
    second.activities.quests = {
        [3] = { title = "Shared quest", cadence = "weekly", done = 1, max = 1,
            state = 3, accountWide = true, rewards = { shards = 5 } },
        [4] = { title = "Second quest", cadence = "once", done = 1, max = 1,
            state = 2, accountWide = false, rewards = { ash = 3 } },
    }
    roster[1].characters[#roster[1].characters + 1] = second
    local noBoard = UI.Clone(hero)
    noBoard.name, noBoard.isPlayer, noBoard.activities = "NoBoard", false, nil
    roster[1].characters[#roster[1].characters + 1] = noBoard
    local other = roster[2].characters[1]
    other.activities = UI.Clone(second.activities)
    other.activities.quests[3].state = 2
    other.activities.quests[4] = nil

    local function RefreshActivities()
        UI.ReadModel(true)
        UI.Refresh()
    end
    local function Button(text)
        local expected = text:match("^%[(.)%] ")
        if expected then text = text:sub(5) end
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.text and object.text:GetText() == text
                and object:IsVisible() then
                if expected then
                    assert(object.checkbox and object.checkboxState == (expected == "x")
                        and object.checkboxPartial == (expected == "-"), "Incorrect checkbox state for " .. text)
                end
                return object
            end
        end
        error("Activity button not found: " .. text)
    end
    local function CountRows(accountId, questId, rank)
        local count = 0
        for _, object in ipairs(objects) do
            local entry = object.entry
            if entry and entry.character and object:IsVisible() and entry.character.account.id == accountId
                and entry.questId == questId and (not rank or entry.rank == rank) then
                count = count + 1
            end
        end
        return count
    end
    local function Click(text)
        local button = Button(text)
        button.scripts.OnClick(button)
    end
    local function CacheLine(name)
        for _, object in ipairs(objects) do
            if object.track and object.character and object.character.name == name and object:IsVisible() then
                return object
            end
        end
    end
    local function Warning(count)
        for _, object in ipairs(objects) do
            if object.characters and object.tipProvider and object.text
                and object.text:GetText():find("outdated Call Board", 1, true)
                and object:IsVisible() and #object.characters == count then return object end
        end
        error("Activity warning not found for " .. count .. " characters")
    end
    RefreshActivities()
    assert(VisibleText("READY TO CLAIM  /  FREE") and VisibleText("COMPLETED  /  CLAIM COSTS"))
    assert(CountRows("one", 1) == 2 and CountRows("one", 2) == 2,
        "Free and paid claims should appear in both overview and activity list")
    assert(CountRows("one", 3) == 0, "A newer claimed shared quest must suppress an older complete copy")
    assert(CountRows("two", 3) == 2, "Shared quests are independent across accounts")
    Click("Character: All  v")
    Click("[ ] Hero")
    assert(CountRows("one", 3) == 0, "An unselected newer claimed copy must suppress an older shared quest")
    Click("[x] Hero")
    Click("Character: All  v")

    second.activities.quests[3].state = 2
    RefreshActivities()
    Click("Character: All  v")
    local accountRow = Button("[ ] Account one")
    accountRow.arrow.scripts.OnClick(accountRow.arrow)
    for _, object in ipairs(objects) do
        assert(not (object.choice and object.choice.label == "Second" and object:IsVisible()),
            "Collapsed accounts must hide their characters")
    end
    accountRow.arrow.scripts.OnClick(accountRow.arrow)
    Click("[ ] Second")
    assert(VisibleText("Character: Second  v"))
    assert(CountRows("one", 1) == 0 and CountRows("one", 4) == 2)
    assert(CountRows("one", 3) == 2 and CountRows("two", 3) == 0,
        "Character filtering must retain only that account's newest shared quest")
    assert(CacheLine("Second") and not CacheLine("Hero") and not CacheLine("Alt"))
    assert(not VisibleText("1 character has no saved Call Board"),
        "Unselected characters must not appear in missing-board notices")
    Click("[ ] NoBoard")
    assert(VisibleText("1 character has no saved Call Board"))
    Click("[x] Second")
    assert(VisibleText("No saved Call Board for these characters")
        and CountRows("one", 3) == 2 and not VisibleText("Reset time unknown"),
        "A selected character without a board still receives the account's shared activity and reset times")
    Click("[ ] Second")
    Click("[x] NoBoard")
    Click("[ ] Alt")
    assert(VisibleText("Character: 2 selected  v") and CacheLine("Alt"))
    assert(CountRows("one", 4) == 2 and CountRows("two", 3) == 2,
        "Selections across accounts must retain both accounts' activities")
    Click("[x] Alt")
    Click("[-] Account one")
    assert(CountRows("one", 1) == 2 and CountRows("one", 4) == 2,
        "Selecting a partially selected account must select all its characters")
    Click("[x] Account one")
    assert(VisibleText("Character: All  v") and CacheLine("Hero") and CacheLine("Alt"),
        "Clearing the last selection must show all characters")
    Click("[ ] Hero")
    assert(CountRows("one", 3) == 2,
        "Shared activities must use the newest board even when its owner is not selected")
    visible.one = false
    RefreshActivities()
    assert(VisibleText("No selected characters in visible accounts"))
    visible.one = true
    RefreshActivities()
    Click("Cadence: All cadences  v")
    Click("Daily")
    assert(CountRows("one", 3) == 0 and CountRows("one", 4) == 0)
    Click("Clear filters")
    Click("Reward: All rewards  v")
    Click("Soul Shards")
    assert(CountRows("one", 1) == 0 and CountRows("one", 2) == 2 and CountRows("one", 3) == 2)
    Click("Cost: All costs  v")
    Click("Free")
    assert(CountRows("one", 2) == 0 and CountRows("one", 3) == 2)
    Click("Cost: Free  v")
    Click("Paid")
    assert(CountRows("one", 2) == 2 and CountRows("one", 3) == 0)
    Click("Clear filters")

    hero.activities.dailyResetAt = 99999
    RefreshActivities()
    local warning = Warning(1)
    warning.scripts.OnEnter(warning)
    assert(table.concat(env.GameTooltip.lines, " "):find("Daily reset passed", 1, true))
    assert(CountRows("one", 1, 4) == 1 and CountRows("one", 2) == 2,
        "A daily reset must not expire weekly claims")
    hero.activities.dailyResetAt = 110000
    hero.activities.weeklyResetAt = 99999
    RefreshActivities()
    warning = Warning(1)
    warning.scripts.OnEnter(warning)
    assert(table.concat(env.GameTooltip.lines, " "):find("Weekly reset passed", 1, true))
    assert(CountRows("one", 1) == 2 and CountRows("one", 2, 4) == 1,
        "A weekly reset must not expire daily claims")
    hero.activities.dailyResetAt = 99999
    second.activities.weeklyResetAt = 99999
    RefreshActivities()
    warning = Warning(2)
    warning.scripts.OnEnter(warning)
    local warningText = table.concat(env.GameTooltip.lines, " ")
    assert(warningText:find("Hero", 1, true) and warningText:find("Daily and weekly reset passed", 1, true)
        and warningText:find("Second", 1, true) and warningText:find("Weekly reset passed", 1, true),
        "The combined warning must explain each character's outdated resets")
    second.activities.weeklyResetAt = 120000
    RefreshActivities()
    assert(CountRows("one", 1, 4) == 1 and CountRows("one", 2, 4) == 1,
        "Expired completed quests must remain unknown and never appear in the overview")
    assert(CountRows("one", 3) == 2 and CountRows("one", 4) == 2 and CountRows("one", 5) == 2,
        "A different fresh board and one-time quests on an expired board must remain claimable")
    Click("Character: All  v")
    Click("[ ] Second")
    assert(not VisibleText("outdated Call Board"), "Unselected characters' warnings must be hidden")
    print("Activity overview and filter checks passed.")
    return
end
UI.state.tab = "Progression"
UI.Refresh()
assert(VisibleText("Prestige 2"), "Account Prestige is missing")
UI.state.tab = "Raids"
UI.Refresh()
assert(VisibleText("Looted"), "An active raid loot lock must show Looted")
assert(VisibleText("Tracked"), "Dungeon entries must show Tracked, not a loot claim")
assert(UI.RaidStatus(roster[1].characters[1], 123, 110000) == "Available")
assert(UI.RaidStatus(roster[2].characters[1], 123, 100000) == "Unknown")
local function MatrixRow(instance, boss)
    for _, object in ipairs(objects) do
        if object.instance == instance and object.boss == boss and object:IsVisible() then
            return object
        end
    end
end
local raidRow = assert(MatrixRow(raidInstance, nil))
local categoryRow
for _, object in ipairs(objects) do
    if object.category == catalog[1] and object:IsVisible() then categoryRow = object end
end
assert(categoryRow and raidRow.name.points[2] > categoryRow.name.points[2])
local ungroupedIndent = raidRow.name.points[2]
local characterColumn = raidRow.cells[1].points[2]
assert(raidRow.cells[1]:GetText() == "1/2" and raidRow.cells[2]:GetText() == "Unknown")
cursorX = 211
env.GameTooltip:SetOwner(raidRow)
raidRow.tipProvider(raidRow)
assert(table.concat(env.GameTooltip.lines, "\n"):find("Unwatched raid boss: Available", 1, true))
env.GameTooltip:SetOwner(nil)
cursorX = 0
raidRow.scripts.OnClick(raidRow)
assert(UI.raidView.collapsed[raidInstance.key] and not MatrixRow(raidInstance, raidBoss))
assert(MatrixRow(dungeonInstance, dungeonBoss), "Collapsing a raid must not collapse a dungeon")
assert(MatrixRow(raidInstance, nil).cells[1]:GetText() == "1/2")
MatrixRow(raidInstance, nil).scripts.OnClick(MatrixRow(raidInstance, nil))
assert(MatrixRow(raidInstance, raidBoss))
local collapseAll
for _, object in ipairs(objects) do
    if object.text and object.text.GetText and object.text:GetText() == "Collapse all" then
        collapseAll = object
        break
    end
end
assert(collapseAll)
collapseAll.scripts.OnClick(collapseAll)
assert(not MatrixRow(raidInstance, raidBoss) and not MatrixRow(dungeonInstance, dungeonBoss))
assert(watchlist[raidBoss.key] and watchlist[dungeonBoss.key])
assert(MatrixRow(raidInstance, nil) and MatrixRow(dungeonInstance, nil))
MatrixRow(dungeonInstance, nil).scripts.OnClick(MatrixRow(dungeonInstance, nil))
assert(MatrixRow(dungeonInstance, dungeonBoss) and not MatrixRow(raidInstance, raidBoss))
UI.raidView.collapsed.Dungeons = true
UI.Refresh()
local expandAll
for _, object in ipairs(objects) do
    if object.text and object.text.GetText and object.text:GetText() == "Expand all" then
        expandAll = object
        break
    end
end
assert(expandAll)
expandAll.scripts.OnClick(expandAll)
assert(MatrixRow(raidInstance, raidBoss) and MatrixRow(dungeonInstance, dungeonBoss))
assert(watchlist[raidBoss.key] and watchlist[dungeonBoss.key])

-- Sorting spans expansion groups, handles ties and missing item levels, and
-- changes only the matrix rather than the tracking selection.
raidInstance.ilvl, raidInstance.release = 252, 4
local function AddWatchedInstance(category, group, key, name, ilvl)
    local boss = { key = key .. ":boss", name = name .. " boss" }
    if category.key == "Raids" then boss.id = 200 + #category.bosses end
    local instance = { key = key, name = name, kind = category.key, ilvl = ilvl, bosses = { boss } }
    group.children[#group.children + 1] = instance
    group.bosses[#group.bosses + 1] = boss
    category.bosses[#category.bosses + 1] = boss
    watchlist[boss.key] = true
    return instance
end
local raids, dungeons = catalog[1], catalog[2]
local otherGroup = { key = "Raids:exp:2", name = "Other", bosses = {}, children = {} }
raids.children[#raids.children + 1] = otherGroup
local alpha = AddWatchedInstance(raids, otherGroup, "Raids:map:2", "Alpha raid", 200)
local beta = AddWatchedInstance(raids, otherGroup, "Raids:map:3", "Beta raid", 252)
local unknown = AddWatchedInstance(raids, otherGroup, "Raids:map:4", "Unknown raid")
local earlyDungeon = AddWatchedInstance(dungeons, dungeons.children[1], "Dungeons:early", "Alpha dungeon")
UI.Refresh()
local function Before(first, second)
    return MatrixRow(first, nil).points[3] > MatrixRow(second, nil).points[3]
end
assert(Before(alpha, beta) and Before(beta, raidInstance) and Before(raidInstance, unknown))
assert(Before(earlyDungeon, dungeonInstance))
assert(MatrixRow(raidInstance, nil).metadata:GetText() == "ilvl 252")
local sortButton
for _, object in ipairs(objects) do
    if object.text and object.text.GetText and object.text:GetText() == "Sort: Name" then
        sortButton = object
        break
    end
end
assert(sortButton)
sortButton.scripts.OnClick(sortButton)
assert(Before(beta, raidInstance) and Before(raidInstance, alpha) and Before(alpha, unknown))
assert(Before(earlyDungeon, dungeonInstance))
sortButton.scripts.OnClick(sortButton)
assert(Before(alpha, beta) and Before(beta, raidInstance) and Before(raidInstance, unknown))
sortButton.scripts.OnClick(sortButton)
assert(sortButton.text:GetText() == "Sort: Name" and Before(alpha, beta))
assert(watchlist[raidBoss.key] and watchlist[dungeonBoss.key])

local function ButtonWithText(text)
    for _, object in ipairs(objects) do
        if object.kind == "Button" and object.text and object.text:GetText() == text and object:IsVisible() then
            return object
        end
    end
    error("Button not found: " .. text)
end
local groupButton = ButtonWithText("Group: Off")
groupButton.scripts.OnClick(groupButton)
assert(UI.raidView.groupByExpansion and dashboard.raidView.groupByExpansion)
assert(Before(raidInstance, alpha))
local expansionRow
for _, object in ipairs(objects) do
    if object.group == raids.children[1] and object:IsVisible() then expansionRow = object end
end
assert(expansionRow)
assert(expansionRow.name.points[2] > categoryRow.name.points[2])
assert(MatrixRow(raidInstance, nil).name.points[2] > expansionRow.name.points[2])
assert(MatrixRow(raidInstance, nil).metadata.points[2] == MatrixRow(raidInstance, nil).name.points[2])
assert(MatrixRow(raidInstance, nil).cells[1].points[2] == characterColumn)
expansionRow.scripts.OnClick(expansionRow)
assert(not MatrixRow(raidInstance, nil) and MatrixRow(alpha, nil))
expandAll.scripts.OnClick(expandAll)
assert(MatrixRow(raidInstance, nil))
sortButton.scripts.OnClick(sortButton)
assert(dashboard.raidView.sort == 2 and Before(beta, alpha))
dashboard.raidView = { sort = 2, groupByExpansion = true }
UI.raidView.sort, UI.raidView.groupByExpansion = 1, false
UI.loaded = false
UI.LoadSettings()
assert(UI.raidView.sort == 2 and UI.raidView.groupByExpansion)
UI.Refresh()
groupButton.scripts.OnClick(groupButton)
assert(not UI.raidView.groupByExpansion)
assert(MatrixRow(raidInstance, nil).name.points[2] == ungroupedIndent)
assert(MatrixRow(raidInstance, nil).cells[1].points[2] == characterColumn)
sortButton.scripts.OnClick(sortButton)
sortButton.scripts.OnClick(sortButton)

local search
for _, object in ipairs(objects) do
    if object.kind == "EditBox" and object.parent and object.parent.points
        and object.parent.points[3] == -120 and object.scripts.OnTextChanged then search = object end
end
assert(search)
UI.raidView.expanded[raids.children[1].key] = nil
search:SetText("UNWATCHED RAID BOSS")
search.scripts.OnTextChanged(search)
assert(ButtonWithText("Watch results") and MatrixRow(raidInstance, raidBoss))
assert(not watchlist[otherRaidBoss.key])
local matchingInstance
for _, object in ipairs(objects) do
    if object.node == raidInstance and not object.boss and object.select and object:IsVisible() then
        matchingInstance = object
    end
end
assert(matchingInstance)
matchingInstance.select.scripts.OnClick(matchingInstance.select)
assert(watchlist[otherRaidBoss.key] and watchlist[raidBoss.key])
local oldDialog, confirmation = UI.Dialog
UI.Dialog = function(_, text, options) confirmation = { text = text, options = options } end
ButtonWithText("Clear results").scripts.OnClick(ButtonWithText("Clear results"))
assert(confirmation and confirmation.text:find("search results", 1, true))
assert(watchlist[otherRaidBoss.key])
confirmation.options.onAccept()
UI.Dialog = oldDialog
assert(not watchlist[otherRaidBoss.key] and watchlist[raidBoss.key] and watchlist[dungeonBoss.key])
matchingInstance.expand.scripts.OnClick(matchingInstance.expand)
ButtonWithText("Watch results").scripts.OnClick(ButtonWithText("Watch results"))
assert(watchlist[otherRaidBoss.key] and watchlist[raidBoss.key])
UI.Dialog = function(_, text, options) confirmation = { text = text, options = options } end
ButtonWithText("Clear results").scripts.OnClick(ButtonWithText("Clear results"))
confirmation.options.onAccept()
UI.Dialog = oldDialog
assert(not watchlist[otherRaidBoss.key] and watchlist[raidBoss.key])
search:SetText("")
search.scripts.OnTextChanged(search)
assert(not UI.raidView.expanded[raids.children[1].key])
search:SetText("TEST RAID")
search.scripts.OnTextChanged(search)
ButtonWithText("Watch results").scripts.OnClick(ButtonWithText("Watch results"))
assert(watchlist[raidBoss.key] and watchlist[otherRaidBoss.key],
    "An instance name match must include every boss")
search:SetText("no such encounter")
search.scripts.OnTextChanged(search)
assert(VisibleText("No matching encounters."))
search:SetText("")
search.scripts.OnTextChanged(search)
watchlist[otherRaidBoss.key] = nil
UI.SaveWatchlist()
UI.Refresh()

ButtonWithText("Manage").scripts.OnClick(ButtonWithText("Manage"))
UI.Dialog = function(_, text, options) confirmation = { text = text, options = options } end
ButtonWithText("Save current").scripts.OnClick(ButtonWithText("Save current"))
assert(not confirmation.options.validate("Weekly"))
confirmation.options.onAccept("Weekly")
assert(encounterPresets.Weekly[raidBoss.key] and encounterPresets.Weekly[dungeonBoss.key])
assert(confirmation.options.validate("weekly"))
watchlist[raidBoss.key] = nil
UI.SaveWatchlist()
assert(encounterPresets.Weekly[raidBoss.key], "A saved preset must be an independent snapshot")
ButtonWithText("Load").scripts.OnClick(ButtonWithText("Load"))
assert(watchlist[raidBoss.key] and watchlist[dungeonBoss.key])
ButtonWithText("Rename").scripts.OnClick(ButtonWithText("Rename"))
confirmation.options.onAccept("Weekly raids")
assert(not encounterPresets.Weekly and encounterPresets["Weekly raids"])
ButtonWithText("Close").scripts.OnClick(ButtonWithText("Close"))
watchlist[raidBoss.key] = nil
UI.SaveWatchlist()
ButtonWithText("Preset: Weekly raids").scripts.OnClick(ButtonWithText("Preset: Weekly raids"))
ButtonWithText("Weekly raids").scripts.OnClick(ButtonWithText("Weekly raids"))
assert(watchlist[raidBoss.key], "The preset dropdown must load a snapshot")
ButtonWithText("Manage").scripts.OnClick(ButtonWithText("Manage"))
ButtonWithText("Update").scripts.OnClick(ButtonWithText("Update"))
assert(confirmation.text:find("Replace", 1, true))
confirmation.options.onAccept()
ButtonWithText("Delete").scripts.OnClick(ButtonWithText("Delete"))
assert(confirmation.text:find("Delete", 1, true))
confirmation.options.onAccept()
assert(not encounterPresets["Weekly raids"] and watchlist[raidBoss.key])
UI.Dialog = oldDialog
ButtonWithText("Close").scripts.OnClick(ButtonWithText("Close"))

local function Card(title)
    for _, object in ipairs(objects) do
        if object.definition and object.definition.title == title then return object end
    end
    error("Card not found: " .. title)
end
assert(Card("SOUL ASH").value:GetText() == "100")
assert(Card("TOTAL GOLD").value:GetText() == "17g *")
UI.SetAccountVisible(UI.model.accounts[2], false)
UI.Refresh()
assert(Card("SOUL ASH").value:GetText() == "100")
assert(Card("TOTAL GOLD").value:GetText() == "15g")
UI.SetAccountVisible(UI.model.accounts[1], false)
UI.Refresh()
assert(Card("SOUL ASH").value:GetText() == "100")
assert(Card("TOTAL GOLD").value:GetText() == "Unknown")
UI.SetAccountVisible(UI.model.accounts[1], true)
UI.SetAccountVisible(UI.model.accounts[2], true)
UI.Refresh()

-- The Soul Ash tooltip sums last-observed run earnings separately per account,
-- marking a partial total rather than treating an unknown character as zero.
local originalCharacters = roster[1].characters
local first = UI.Clone(originalCharacters[1])
local second = UI.Clone(first)
local unknownRun = UI.Clone(first)
first.runAsh, second.runAsh, unknownRun.runAsh = 3698381, 37, nil
second.name, unknownRun.name = "Second run", "Unknown run"
second.isPlayer, unknownRun.isPlayer = false, false
roster[1].characters = { first, second, unknownRun }
listener()
UI.Refresh()
local ashCard = Card("SOUL ASH")
assert(ashCard.value:GetText() == "3,698,518")
ashCard.scripts.OnEnter(ashCard)
local function TooltipHas(text)
    for _, line in ipairs(env.GameTooltip.lines) do
        if line == text then return true end
    end
    return false
end
assert(TooltipHas("  Run Ash: 3,698,418 *"))
assert(TooltipHas("  Run Ash: Unknown")) -- account two has no run observation
unknownRun.runAsh = 0
listener()
UI.Refresh()
assert(TooltipHas("  Run Ash: 3,698,418"))
UI.SetAccountVisible(UI.model.accounts[2], false)
UI.Refresh()
assert(not TooltipHas("  Run Ash: Unknown"))
local shardCard = Card("SOUL SHARDS")
shardCard.scripts.OnEnter(shardCard)
assert(not TooltipHas("  Run Ash: 3,698,418"))
shardCard.scripts.OnLeave(shardCard)
roster[1].characters = originalCharacters
UI.SetAccountVisible(UI.model.accounts[2], true)
listener()
UI.Refresh()

-- The sync manager groups known characters without inferring trust or
-- assigning an ambiguous name to either account.
local originalOtherAccount = roster[2]
local originalOtherCharacters = originalOtherAccount.characters
local alt = UI.Clone(originalOtherCharacters[1])
local beta, zed = UI.Clone(alt), UI.Clone(alt)
beta.name, zed.name = "Beta", "Zed"
originalOtherAccount.characters = { alt, zed, beta }
local otherAlt, fresh = UI.Clone(alt), UI.Clone(alt)
fresh.name = "Fresh"
roster[#roster + 1] = { id = "three", name = "Alpha", isCurrent = false, characters = { otherAlt, fresh } }
trustedPeers[PeerKey("Alt")] = "Alt"
trustedPeers[PeerKey("Stranger")] = "Stranger"
listener()
UI.ShowSettings("Sync")
local function FindVisibleButton(text)
    for _, object in ipairs(objects) do
        if object.scripts.OnClick and object.text and object.text:GetText() == text and object:IsVisible() then
            return object
        end
    end
    error("Visible button not found: " .. text)
end
local manage = FindVisibleButton("Manage sync characters...")
manage.scripts.OnClick(manage)
local function SyncRow(target)
    for _, object in ipairs(objects) do
        if object.sync and object.target == target and object:IsVisible() then return object end
    end
end
local function Header(key)
    for _, object in ipairs(objects) do
        if object.groupKey == key and object.scripts.OnClick and object:IsVisible() then return object end
    end
end
assert(Header("two") and Header("three") and Header(false))
assert(Header("two").points[3] > Header("three").points[3]) -- Account two before Alpha
assert(SyncRow("Alt").displayAccount == "Unknown account")
assert(SyncRow("Stranger").displayAccount == "Unknown account")
assert(SyncRow("Fresh-Realm").displayAccount == "Alpha" and not SyncRow("Fresh-Realm").trusted)
assert(SyncRow("Beta-Realm").points[3] > SyncRow("Zed-Realm").points[3])
local header = Header("two")
header.scripts.OnClick(header)
assert(not SyncRow("Beta-Realm"))
header.scripts.OnClick(header)
local row = SyncRow("Beta-Realm")
assert(row and not row.sync:IsShown())
row.action.scripts.OnClick(row.action)
row = SyncRow("Beta-Realm")
assert(row.trusted and row.sync:IsShown())
row.sync.scripts.OnClick(row.sync)
assert(syncTargets[#syncTargets] == "Beta-Realm")
syncFailure = true
row.sync.scripts.OnClick(row.sync)
syncFailure = false
local foundError = false
for _, object in ipairs(objects) do
    if object:GetText():find("Error: Cannot start sync", 1, true) then foundError = true end
end
assert(foundError)
row.action.scripts.OnClick(row.action)
assert(not trustedPeers[PeerKey("Beta")])
originalOtherAccount.characters = originalOtherCharacters
for index, account in ipairs(roster) do
    if account.id == "three" then table.remove(roster, index); break end
end
trustedPeers[PeerKey("Alt")], trustedPeers[PeerKey("Stranger")] = nil, nil
listener()
UI.Refresh()

UI.ShowSettings("Help")
local foundSwapStatus = false
for _, object in ipairs(objects) do
    if object:GetText():find("Hook: Marker not detected", 1, true) then foundSwapStatus = true end
end
assert(foundSwapStatus, "Help should show the FastSwap diagnostic status")

-- Closing an edited theme prompts rather than silently discarding it.
UI.ShowSettings("Customize Theme")
local originalGold = UI.GOLD[1]
UI.GOLD[1] = originalGold / 2
UI.Settings.RequestClose()
local prompt = env.AshoholicUnsavedTheme
assert(prompt and prompt:IsShown() and UI.settingsFrame:IsShown())
local function ClickChild(parent, text)
    for _, object in ipairs(objects) do
        if object.parent == parent and object.text and object.text:GetText() == text then
            assert(object.scripts.OnClick)(object)
            return
        end
    end
    error("Button not found: " .. text)
end
ClickChild(prompt, "Continue editing")
assert(not prompt:IsShown() and UI.settingsFrame:IsShown())
UI.Settings.RequestClose()
ClickChild(prompt, "Discard changes and close")
assert(not UI.settingsFrame:IsShown() and UI.GOLD[1] == originalGold)

-- Active profiles and character bindings survive a settings reload.
UI.state.profileScope = "character"
UI.Profiles.store.saved.Alternate = UI.Profiles.Capture()
UI.Profiles.Use("Alternate")
UI.state.detail = false
UI.SaveSettings()
UI.state.detail = true
UI.loaded = false
UI.LoadSettings()
assert(UI.state.profile == "Alternate" and UI.state.profileScope == "character" and not UI.state.detail)
assert(profiles.characters.guid == "Alternate")

-- Existing built-in preset selections follow the rename, including profiles
-- and the preset used by Revert. A custom preset with that name stays intact.
profiles.saved.Alternate.theme = "Blood Moon"
dashboard.state.lastPreset = "Blood Moon"
UI.loaded = false
UI.LoadSettings()
assert(UI.state.theme == "Blood Crimson" and UI.state.lastPreset == "Blood Crimson")
local custom = { id = 9999, name = "Blood Moon", appearance = UI.CaptureTheme() }
table.insert(UI.customThemes, custom)
profiles.saved.Alternate.theme, profiles.saved.Alternate.customTheme = custom.name, custom.id
UI.Profiles.Use("Alternate")
assert(UI.state.theme == "Blood Moon" and UI.state.customTheme == custom.id)
table.remove(UI.customThemes)
profiles.saved.Alternate.theme, profiles.saved.Alternate.customTheme = "Blood Crimson", nil
UI.Profiles.Use("Alternate")

-- Currency choices apply across displays without changing the saved values.
UI.ShowSettings("Numbers & Currency")
local numbersBody = UI.Settings.bodies["Numbers & Currency"]
for _, object in ipairs(objects) do
    if object.parent == numbersBody and object.text and object.text:GetText() == "Compact"
        and object.points and object.points[3] == -52 then
        object.scripts.OnClick(object)
        break
    end
end
assert(UI.state.numberFormats.ash == "compact")
assert(UI.FormatCurrency(3698381, "ash") == "3.70M")
assert(UI.FormatCurrency(999999, "ash") == "1.00M")
assert(UI.FormatCurrency(3698381, "shard") == "3,698,381")
assert(UI.FormatCurrency(nil, "ash") == "Unknown")
local hero = roster[1].characters[1]
local originalRunAsh = hero.runAsh
hero.runAsh = 3698381
UI.state.tab = "Roster"
UI.ReadModel(true)
UI.Refresh()
assert(UI.model.accounts[1].characters[1].values.runAsh == "3.70M")
local heroRow
for _, object in ipairs(objects) do
    if object.swap and object.character and object.character.name == "Hero" and object:IsShown() then
        heroRow = object
        break
    end
end
assert(heroRow)
heroRow.scripts.OnEnter(heroRow)
assert(TooltipHas("Run Soul Ash: 3,698,381"))
heroRow.scripts.OnLeave(heroRow)
hero.runAsh = originalRunAsh
UI.state.numberFormats.gold = "compact"
assert(UI.FormatCopper(294911763) == "29.49Kg")
assert(UI.FormatCopper(294911763, true) == "29,491g 17s 63c")
UI.state.goldDenominations = "icons"
assert(UI.FormatCopper(294911763, true):find("UI%-GoldIcon"))
assert(UI.FormatCopper(294911763, true):find("UI%-SilverIcon"))
assert(UI.FormatCopper(294911763, true):find("UI%-CopperIcon"))
UI.SaveSettings()
UI.loaded = false
UI.LoadSettings()
assert(UI.state.numberFormats.ash == "compact" and UI.state.numberFormats.gold == "compact"
    and UI.state.goldDenominations == "icons")
UI.state.numberFormats = UI.Clone(UI.STATE_DEFAULTS.numberFormats)
UI.state.goldDenominations = "letters"
UI.ReadModel(true)
UI.SaveSettings()

-- Trials show account headers, respect account visibility and share the
-- roster's collapse state without losing the underlying Trial data.
UI.state.tab = "Trials"
UI.Refresh()
local trialBody = env.AshoholicTrialScroll.child
local function TrialHeader(id)
    for _, object in ipairs(objects) do
        if object.parent == trialBody and object.account and object.account.id == id and object:IsShown() then
            return object
        end
    end
end
local function TrialRow(name)
    for _, object in ipairs(objects) do
        if object.parent == trialBody and object.character and object.character.name == name and object:IsShown() then
            return object
        end
    end
end
assert(TrialHeader("one") and TrialHeader("two") and TrialRow("Hero") and TrialRow("Alt"))
assert(TrialHeader("one").points[3] > TrialRow("Hero").points[3]
    and TrialRow("Hero").points[3] > TrialHeader("two").points[3]
    and TrialHeader("two").points[3] > TrialRow("Alt").points[3])
local trialHeader = TrialHeader("one")
trialHeader.scripts.OnClick(trialHeader)
assert(not TrialRow("Hero") and TrialRow("Alt"))
trialHeader.scripts.OnClick(trialHeader)
UI.SetAccountVisible(UI.model.accounts[2], false)
UI.Refresh()
assert(not TrialHeader("two") and not TrialRow("Alt"))
UI.SetAccountVisible(UI.model.accounts[2], true)
UI.Refresh()

UI.ShowSettings("Themes")
local count = #objects
for _ = 1, 3 do
    for _, name in ipairs(UI.TAB_NAMES) do UI.state.tab = name; UI.Refresh() end
    for _, section in ipairs(UI.SECTIONS) do UI.ShowSettings(section.name) end
end
assert(#objects == count, "Refreshing existing tabs or Settings created more frames")
assert(dashboard and profiles, "Settings were not saved")

local function Tick()
    for _, object in ipairs(objects) do
        if object:IsVisible() and object.scripts.OnUpdate then object.scripts.OnUpdate(object, 0.1) end
    end
end
local function Fire(event)
    for _, object in ipairs(objects) do
        if object.events and object.events[event] and object.scripts.OnEvent then object.scripts.OnEvent(object, event) end
    end
end

-- Closing the main window with a theme draft defers the prompt until Escape
-- finishes; discarding the draft then closes both windows.
UI.ShowSettings("Customize Theme")
originalGold = UI.GOLD[1]
UI.GOLD[1] = originalGold / 2
UI.frame:Hide()
Tick()
assert(prompt:IsShown() and UI.frame:IsShown() and UI.settingsFrame:IsShown())
ClickChild(prompt, "Discard changes and close")
assert(not UI.frame:IsShown() and not UI.settingsFrame:IsShown() and UI.GOLD[1] == originalGold)

UI.ShowWindow()
Fire("PLAYER_LOGIN")
Tick()
UI.state.window.combatHide = true
UI.ShowSettings("Themes")
Fire("PLAYER_REGEN_DISABLED")
assert(not UI.frame:IsShown() and not UI.settingsFrame:IsShown() and not prompt:IsShown())
print("Live dashboard smoke checks passed.")
