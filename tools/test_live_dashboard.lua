-- Focused live dashboard smoke test; run from the repository root with Lua 5.1.
local env = setmetatable({}, { __index = _G })
env._G = env
local objects, methods = {}, {}
local function Noop() end
local function NewObject(kind, name, parent)
    local index = methods
    if kind == "FontString" and arg[1] == "--items-search" then
        index = function(_, key)
            if key == "EnableMouse" or key == "SetScript" or key == "HookScript" then return nil end
            return methods[key]
        end
    end
    local object = setmetatable({
        kind = kind, name = name, parent = parent, frameParent = parent, shown = true, scripts = {},
        width = 100, height = 100, value = 0, scale = 1, font = { "font", 12 },
    }, { __index = index })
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
function methods:GetParent() return self.frameParent end
function methods:SetParent(parent) self.parent, self.frameParent = parent, parent end
function methods:SetPoint(...)
    self.points = { ... }
    self.anchors = self.anchors or {}
    self.anchors[self.points[1]] = true
end
function methods:GetPoint() return unpack(self.points or { "CENTER", env.UIParent, "CENTER", 0, 0 }) end
function methods:ClearAllPoints() self.points, self.anchors = {}, {} end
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
function methods:GetRight() return self:GetWidth() end
function methods:GetBottom() return 0 end
function methods:GetTop()
    local point = self.points
    if not point or not point[1] then return self.frameParent and self.frameParent:GetTop() or 1000 end
    local relative, relativePoint, y = self.frameParent, point[1], 0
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
function methods:GetFrameLevel() return self.frameLevel or 1 end
function methods:SetFrameLevel(value) self.frameLevel = value end
function methods:SetFrameStrata(value) self.frameStrata = value end
function methods:SetToplevel(value) self.toplevel = value end
function methods:Raise() self.raiseCount = (self.raiseCount or 0) + 1 end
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
function methods:IsVisible() return self.shown and (not self.frameParent or self.frameParent:IsVisible()) end
function methods:CreateTexture(name, layer)
    local texture = NewObject("Texture", name, self)
    texture.layer = layer
    return texture
end
function methods:CreateFontString(name) return NewObject("FontString", name, self) end
function methods:SetHighlightTexture() self.highlight = NewObject("Texture", nil, self) end
function methods:GetHighlightTexture() return self.highlight end
function methods:SetThumbTexture() self.thumb = NewObject("Texture", nil, self) end
function methods:GetThumbTexture() return self.thumb end
function methods:SetFont(path, size) self.font = { path, size }; return true end
function methods:SetTexture(value) self.texture = value end
function methods:SetDesaturated(value) self.desaturated = value end
function methods:SetBackdrop(value) self.backdrop = value end
function methods:SetTexCoord(...) self.texCoord = { ... } end
function methods:SetBackdropColor(...) self.backdropColor = { ... } end
function methods:SetBackdropBorderColor(...) self.backdropBorderColor = { ... } end
function methods:SetVertexColor(...) self.vertexColor = { ... } end
function methods:SetTextColor(...) self.textColor = { ... } end
function methods:SetJustifyH(value) self.justifyH = value end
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
function methods:GetItem() return "Item", self.itemLink end
function methods:SetHyperlink(link)
    self.itemLink = link
    if self.scripts.OnTooltipSetItem then self.scripts.OnTooltipSetItem(self) end
end
function methods:NumLines() return #(self.lines or {}) end
function methods:SetFocus() self.focused = true end
function methods:ClearFocus() self.focused = false end
function methods:HasFocus() return self.focused end
function methods:SetMultiLine(value) self.multiline = value end
function methods:HighlightText() self.highlighted = true end
function methods:EnableMouse(value) self.mouseEnabled = value end
function methods:RegisterForClicks(...) self.registeredClicks = { ... } end
function methods:RegisterForDrag(...) self.registeredDrag = { ... } end
function methods:SetAlpha(value) self.alpha = value end
function methods:SetHitRectInsets(...) self.hitInsets = { ... } end
function methods:SetAllPoints(target) self.allPoints = target or self.parent end
function methods:EnableKeyboard(value) self.keyboardEnabled = value end
function methods:Enable() self.disabled = false end
function methods:Disable() self.disabled = true end
for _, name in ipairs({
    "SetShadowColor", "SetShadowOffset",
    "SetWordWrap", "SetFontObject", "SetClampedToScreen",
    "EnableMouseWheel", "SetMovable",
    "SetOrientation", "SetValueStep", "StartMoving",
    "SetAutoFocus", "SetMaxLetters", "SetNumeric", "SetBlendMode", "SetTextInsets",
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
function env.GetInventorySlotInfo(name) return 1, "empty-slot:" .. name end
function env.geterrorhandler() return function(problem) error(problem) end end
env.tinsert, env.UISpecialFrames = table.insert, {}
env.UIParent = NewObject("Frame")
env.UIParent:SetSize(1920, 1080)
env.GameTooltip = NewObject("Tooltip")
env.ItemRefTooltip = NewObject("Tooltip")
env.ChatFontNormal = { GetFont = function() return "Fonts\\ARIALN.TTF", 12, "" end }
env.DEFAULT_CHAT_FRAME = { AddMessage = Noop }
env.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })
env.LibStub = function(name, silent)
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
local settingsGeometry, rosterGeometry, itemGeometry
if arg[1] == "--settings-resize" then
    settingsGeometry = { width = 1040, height = 720, point = "TOPLEFT", relativePoint = "TOPLEFT", x = 48, y = -40 }
end
local Data = {}
local liveDungeon, dungeonHistory
local currentInstanceName, currentInstanceType
function Data.GetCurrentInstance() return currentInstanceName, currentInstanceType end
function Data.GetLiveDungeonName()
    if liveDungeon then return liveDungeon.name, liveDungeon.zone end
end
function Data.IsLiveDungeonBossSlayed(name)
    return liveDungeon ~= nil and liveDungeon.bosses[name] == true
end
function Data.IsLiveDungeonBossObserved(name)
    return liveDungeon ~= nil and liveDungeon.bosses[name] ~= nil
end
function Data.GetDungeonBossLastSeen(instanceName, name, alias)
    local history = dungeonHistory and (dungeonHistory[instanceName] or dungeonHistory[alias])
    return history and history[name]
end
function Data.GetRoster() return roster end
function Data.GetCachedItemDetails() return nil end
function Data.IsAccountVisible(id) return visible[id] ~= false end
function Data.SetAccountVisible(id, value) visible[id] = value; if listener then listener() end end
function Data.OnRosterChanged(callback) listener = callback end
function Data.GetProgressionRules() return { prestigeGate = 1000, tormentLadderTop = 2, tierNames = { "Normal", "Torment I" } } end
function Data.GetCurrentCharacterKey() return "guid" end
function Data.NeedsSetup() return false end
function Data.GetLanguage() return nil end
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
function Data.GetItemWindow(kind)
    return itemGeometry and itemGeometry[kind] and env.Ashoholic.UI.Clone(itemGeometry[kind])
end
function Data.SaveItemWindow(kind, value)
    assert(type(value) == "table")
    itemGeometry = itemGeometry or {}
    itemGeometry[kind] = env.Ashoholic.UI.Clone(value)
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
local minimapSettings = { angle = 225, hidden = false }
function Data.GetMinimapSettings() return { angle = minimapSettings.angle, hidden = minimapSettings.hidden } end
function Data.SaveMinimapSettings(angle, hidden) minimapSettings = { angle = angle, hidden = hidden } end
local trustedPeers, onlinePeers, responsivePeers, syncTargets = {}, {}, {}, {}
local presenceChecks, presenceCancels = 0, 0
local syncTransfers, cancelledTarget, fallbackTarget = {}, nil, nil
function Data.GetTrustedPeers() return trustedPeers end
function Data.IsSyncPeerOnline(key) return onlinePeers[key] == true end
function Data.IsSyncPeerResponsive(key) return responsivePeers[key] == true end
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
    Collectors = {
        Currencies = { RequestBalancesIfNeeded = Noop },
        Items = {
            MAX_DETAIL_BATCH = 20,
            ResolveItemHyperlink = function() return nil end,
            RequestItemDetails = function(links) return #links end,
            IsItemDetailsLoading = function() return false end,
            CancelItemDetails = function() return false end,
            SetBankDetailSessionEnabled = function(value) env.bankSessionEnabled = value end,
            IsBankDetailSessionEnabled = function() return env.bankSessionEnabled == true end,
        },
    },
    Integrations = {
        FastSwap = { Swap = Noop, GetStatus = function()
            return "Loaded.", "Marker not detected; the hook may still work."
        end },
        ProjectEbonhold = { GetEncounterWaystone = Noop, GetCurrentZone = Noop, GetContractWaystone = Noop,
            RefreshCallBoard = Noop },
    },
    Sync = { PeerKey = PeerKey, DisplayPeer = function(name) return name:match("^[^%-]+") or name end,
        CheckPresence = function() presenceChecks = presenceChecks + 1; return true end,
        CancelPresenceChecks = function() presenceCancels = presenceCancels + 1 end,
        Trust = function(name) trustedPeers[PeerKey(name)] = name end,
        Untrust = function(name) trustedPeers[PeerKey(name)] = nil end,
        Start = function(name, selection)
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
        StateLabel = function(state) return state end, WaitLabel = function(kind) return kind end,
        GetStatus = function() return "Idle" end, Codec = { Encode = function() return "00" end } },
    Minimap = { SetIcon = Noop, Refresh = Noop },
    CloseColorPicker = Noop,
}
function Data.GetAuctionCategories()
    return { { name = "Armor", subclasses = { "Cloth", "Plate" } },
        { name = "Trade Goods", subclasses = { "Materials" } } }
end
env.Ashoholic = addon
for _, name in ipairs({ "Locale", "enUS", "deDE", "esES", "frFR", "ruRU" }) do
    setfenv(assert(loadfile("AddOns/Ashoholic/Localization/" .. name .. ".lua")), env)("Ashoholic")
end
setfenv(assert(loadfile("AddOns/Ashoholic/Data/Schema.lua")), env)("Ashoholic")
if arg[1] == "--item-groups" or arg[1] == "--widget-opacity" or arg[1] == "--profile-sharing" then
    setfenv(assert(loadfile("AddOns/Ashoholic/Sync/Codec.lua")), env)("Ashoholic")
end

local function Load(name)
    setfenv(assert(loadfile("AddOns/Ashoholic/UI/" .. name .. ".lua")), env)("Ashoholic")
end
for _, name in ipairs({ "Widgets", "ItemGroups", "ItemGroupSharing", "Theme", "Model", "Alerts", "Roster", "Progression", "Raids",
    "ContractLists", "Activities", "Trials", "Items", "Settings", "SettingsAppearance", "SettingsGeneral", "SettingsItemGroups",
    "Setup", "Window", "Dashboard" }) do
    Load(name)
end
local UI = addon.UI
if arg[1] == "--localized-dashboard" then
    addon.Locale.Activate("deDE")
    UI.ShowWindow()
    local ash, settings
    for _, object in ipairs(objects) do
        if object.definition and object.definition.field == "ash" then ash = object end
        if object.kind == "Button" and object.text and object.text:GetText() == "Einstellungen" then settings = object end
    end
    assert(ash and ash.title:GetText() == "SEELENASCHE" and ash.value:GetText() == "100")
    assert(settings and UI.state.tab == "Roster", "Display language must not change the active tab key")
    local printed, section
    env.SlashCmdList = {}
    env.print = function(message) printed = message end
    UI.ToggleSettings = function() section = "settings" end
    setfenv(assert(loadfile("AddOns/Ashoholic/Core/Commands.lua")), env)("Ashoholic")
    env.SlashCmdList.ASHOHOLIC("help")
    assert(printed:find("Charakterübersicht öffnen oder schließen", 1, true))
    assert(printed:find("/ash settings", 1, true) and printed:find("[all|Charakter]", 1, true))
    env.SlashCmdList.ASHOHOLIC("settings")
    assert(section == "settings")
    print("Localized dashboard passed")
    return
end
-- Smoke test one display language: build every tab, every Settings section and
-- every hover tooltip. A missing translation key raises an error immediately.
-- Pass "--report" as the third argument to list visible plain-ASCII text that
-- may still be untranslated English.
if arg[1] == "--locales" then
    local code = assert(arg[2], "Usage: --locales <enUS|deDE|esES|frFR|ruRU> [--report]")
    addon.Locale.Activate(code)
    UI.ShowWindow()
    for _, tab in ipairs(UI.TAB_NAMES) do
        UI.state.tab = tab
        UI.Refresh()
    end
    for _, section in ipairs({ "Themes", "Customize Theme", "Icons", "Roster Columns", "Numbers & Currency",
        "Tabs & Views", "Inventory", "Item Groups", "Alerts", "Accounts", "Profiles & Sharing", "Sync",
        "Language", "Help" }) do
        UI.ShowSettings(section)
    end
    -- Hovering runs tooltip builders, which hold many translated lines.
    local shown, tooltipText = 0, {}
    env.GameTooltip.AddLine = function(_, text) tooltipText[#tooltipText + 1] = text end
    env.GameTooltip.AddDoubleLine = function(_, left, right)
        tooltipText[#tooltipText + 1] = left
        tooltipText[#tooltipText + 1] = right
    end
    env.GameTooltip.SetText = env.GameTooltip.AddLine
    for index = 1, #objects do
        local object = objects[index]
        local enter = object.scripts and object.scripts.OnEnter
        if enter then
            enter(object)
            shown = shown + 1
            if object.scripts.OnLeave then object.scripts.OnLeave(object) end
        end
    end
    if arg[3] == "--report" then
        local seen, lines = {}, {}
        local function Note(text)
            text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
            if text:find("%a%a%a") and not text:find("[\128-\255]") and not seen[text] then
                seen[text] = true
                lines[#lines + 1] = text
            end
        end
        for _, object in ipairs(objects) do
            if object.kind == "FontString" and object.textValue then Note(object.textValue) end
        end
        for _, text in ipairs(tooltipText) do Note(text) end
        table.sort(lines)
        for _, text in ipairs(lines) do print("ASCII", text) end
    end
    print("Locale smoke test passed for " .. code .. " (" .. shown .. " tooltips).")
    return
end
if arg[1] == "--russian-font" then
    local bundledFont = "Interface\\AddOns\\Ashoholic\\Fonts\\PTSansNarrow.ttf"
    local originalSetFont = methods.SetFont
    methods.SetFont = function(self, path, size)
        if path:find("Interface\\AddOns\\ProjectEbonhold\\", 1, true) then return false end
        return originalSetFont(self, path, size)
    end
    addon.Locale.Activate("ruRU")
    UI.ShowWindow()
    local label = UI.Label(UI.frame, "Русский", 0, 0, 200, 12, UI.TEXT, "body")
    assert(label.font[1] == bundledFont,
        "Russian must render without any font installed by the companion")
    UI.state.font = "Fonts\\MORPHEUS.TTF"
    UI.state.fontRoles.body = { font = "Fonts\\ARIALN.TTF", delta = 2 }
    UI.ApplyAppearance()
    assert(label.font[1] == bundledFont and label.font[2] == 14,
        "Theme font overrides must preserve Cyrillic while retaining text sizing")
    UI.ApplyPreset(UI.THEMES[2])
    assert(label.font[1] == bundledFont, "Changing presets must preserve the Russian font")
    addon.Locale.Activate("enUS")
    UI.SetLabelLocale(label, "ruRU")
    UI.ApplyAppearance()
    assert(label.font[1] == bundledFont,
        "A Russian setup preview must retain its font while the dashboard uses English")
    local latin = UI.Label(UI.frame, "English", 0, 0, 200, 12)
    assert(latin.font[1] == UI.state.font, "Other languages must keep their theme font")
    methods.SetFont = function(self, path, size)
        if path == bundledFont then return false end
        return originalSetFont(self, path, size)
    end
    local ok, problem = pcall(UI.ApplyFont, label, "body", 12)
    assert(not ok and problem:find("Reinstall the complete Ashoholic folder", 1, true),
        "A missing bundled font must report the installation error, not silently show question marks")
    methods.SetFont = originalSetFont
    -- Tooltip lines use the client font, which lacks Cyrillic on other clients.
    addon.Locale.Activate("ruRU")
    methods.GetFont = function(self) return self.font[1], self.font[2], "" end
    local tooltip = env.CreateFrame("GameTooltip", "AshoholicTestTooltip")
    local left = NewObject("FontString", "AshoholicTestTooltipTextLeft1")
    left.font = { "Fonts\\FRIZQT__.TTF", 13 }
    tooltip:SetOwner(UI.frame)
    tooltip:AddLine("Русский")
    UI.ApplyTooltipFont(tooltip)
    assert(left.font[1] == bundledFont and left.font[2] == 13,
        "Russian tooltip lines must use the bundled font at their original size")
    tooltip:Hide()
    assert(left.font[1] == "Fonts\\FRIZQT__.TTF", "Hiding the tooltip must restore the client font")
    assert(addon.Locale.Message("Ashoholic: Choose a valid class.") == addon.Locale.Text("errChooseValidClass"),
        "Known English problem messages must be translated")
    assert(addon.Locale.Message("Something unexpected.") == "Something unexpected.",
        "Unknown messages must stay unchanged")
    -- Center-screen reminders share Blizzard's raid-warning lines, which use
    -- Friz Quadrata (no Cyrillic). This copies the 3.3.5 RaidWarning.lua slot
    -- logic, including moving the second line up, so the hook sees the same
    -- calls as in the game.
    methods.SetTextHeight = function(self, height) self.textHeight = height end
    env.hooksecurefunc = function(name, hook)
        local original = env[name]
        env[name] = function(...) original(...); hook(...) end
    end
    local warning = NewObject("Frame", "RaidWarningFrame")
    warning.slot1 = NewObject("FontString", "RaidWarningFrameSlot1", warning)
    warning.slot2 = NewObject("FontString", "RaidWarningFrameSlot2", warning)
    for _, line in ipairs({ warning.slot1, warning.slot2 }) do
        line.font = { "Fonts\\FRIZQT__.TTF", 20 }
        line:Hide()
    end
    env.RaidWarningFrame = warning
    env.ChatTypeInfo = { RAID_WARNING = { r = 1, g = 0.28, b = 0 } }
    function env.RaidNotice_SetSlot(line, text, _, minHeight)
        line:SetText(text)
        line:SetTextHeight(minHeight)
        line:Show()
    end
    function env.RaidNotice_AddMessage(frame, text, color)
        if not frame.slot1:IsShown() then
            frame.slot1_text = text
            env.RaidNotice_SetSlot(frame.slot1, text, color, 20)
        else
            if frame.slot2:IsShown() then
                frame.slot1_text = frame.slot2_text
                env.RaidNotice_SetSlot(frame.slot1, frame.slot1_text, color, 20)
            end
            frame.slot2_text = text
            env.RaidNotice_SetSlot(frame.slot2, text, color, 20)
        end
    end
    UI.state.alertStyle = "center"
    UI.TestAlert()
    local first, second = warning.slot1, warning.slot2
    assert(first:GetText():find(addon.Locale.Text("alertTestMessage"), 1, true)
        and first.font[1] == bundledFont and first.font[2] == 20 and first.textHeight == 20,
        "A Russian center-screen reminder must use the bundled font at the raid-warning size")
    env.RaidNotice_AddMessage(warning, "Pull in 10", env.ChatTypeInfo.RAID_WARNING)
    assert(first.font[1] == bundledFont and second.font[1] == "Fonts\\FRIZQT__.TTF",
        "A real raid warning below a reminder must keep the client font")
    env.RaidNotice_AddMessage(warning, "Pull in 5", env.ChatTypeInfo.RAID_WARNING)
    assert(first:GetText() == "Pull in 10" and first.font[1] == "Fonts\\FRIZQT__.TTF"
        and first.font[2] == 20 and first.textHeight == 20,
        "A raid warning moving onto a reminder's line must get the client font back")
    UI.TestAlert()
    assert(first:GetText() == "Pull in 5" and first.font[1] == "Fonts\\FRIZQT__.TTF"
        and second.font[1] == bundledFont,
        "A reminder on the second line must use the bundled font without touching the first")
    env.RaidNotice_AddMessage(warning, "Pull now", env.ChatTypeInfo.RAID_WARNING)
    assert(first.font[1] == bundledFont and second.font[1] == "Fonts\\FRIZQT__.TTF",
        "A reminder moving up to the first line must keep the bundled font")
    methods.SetTextHeight = nil
    methods.GetFont = nil
    print("Russian font checks passed.")
    return
end
if arg[1] == "--setup" then
    local savedLanguage, reloaded
    Data.CompleteSetup = function(code) savedLanguage = code end
    env.ReloadUI = function() reloaded = true end
    env.GetLocale = function() return "deDE" end
    UI.LoadSettings()
    local function Click(label)
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.text and object.text:GetText() == label and object:IsVisible() then
                object:GetScript("OnClick")(object)
                return
            end
        end
        error("Setup button not visible: " .. label)
    end
    UI.ShowSetup()
    local russianLabel
    for _, object in ipairs(objects) do
        if object.kind == "FontString" and object:GetText() == "Русский" then
            russianLabel = object
        end
    end
    assert(russianLabel and russianLabel.font[1] == "Interface\\AddOns\\Ashoholic\\Fonts\\PTSansNarrow.ttf",
        "The Russian choice needs a Cyrillic font even on a German client")
    Click("Русский")
    Click("Далее")
    Click("Frostbound")
    assert(not savedLanguage and not reloaded and UI.state.theme ~= "Frostbound")
    Click("< Назад")
    Click("Далее")
    Click("X")
    UI.ShowSetup()
    Click("Weiter")
    Click("Installieren")
    assert(savedLanguage == "deDE" and reloaded and dashboard.state.theme == "Ember & Ash",
        "Closing setup must discard both draft choices")
    print("First-login setup UI passed")
    return
end
if arg[1] == "--items-search" then
    local hero, alt = roster[1].characters[1], roster[2].characters[1]
    hero.guid, alt.guid = "hero-guid", "alt-guid"
    local sharedStack = {
        itemId = 100, link = "item:100", name = "Ash Shard", icon = "item-icon",
        count = 5, maxStack = 20, quality = 2, itemType = "Trade Goods",
        itemSubType = "Materials", itemInfoUpdatedAt = 90000, itemLevel = 40,
    }
    local secondStack = UI.Clone(sharedStack)
    secondStack.slot, secondStack.count = 2, 3
    sharedStack.slot = 1
    hero.bags = { updatedAt = 90000, containers = {
        { bag = 0, slots = 3, freeSlots = 1, items = { sharedStack, secondStack } },
    } }
    hero.keyring = { updatedAt = 89000, containers = {
        { bag = -2, slots = 1, freeSlots = 0, items = {
            { itemId = 200, link = "item:200", name = "Old Key", icon = "key-icon",
                count = 1, maxStack = 1, itemType = "Consumable", slot = 1 },
        } },
    } }
    hero.extendedBank = { updatedAt = 87000, containers = {
        { bag = 0, slots = 4, freeSlots = 2, items = {
            { slot = 1, itemId = 300, link = "item:300", name = "Uncertain Variant",
                icon = "variant-icon", count = 5, maxStack = 20, variantComplete = false },
            { slot = 2, itemId = 300, link = "item:300:1", name = "Uncertain Variant",
                icon = "variant-icon", count = 3, variantComplete = false },
        } },
    } }
    hero.gear = { updatedAt = 88000, slots = {
        { slot = 1, itemId = 100, link = "item:100", name = "Ash Shard",
            icon = "item-icon", quality = 2, itemType = "Armor", itemSubType = "Cloth",
            itemLevel = 80, maxStack = 1 },
    } }
end
if arg[1] == "--dungeon-counter-restore" then
    dashboard = { raidView = { dungeonCounter = { shown = true, locked = true, compact = true, x = 50, y = 80 } } }
end
if arg[1] == "--widget-opacity" then
    roster[1].characters[1].guid = "hero-guid"
    roster[2].characters[1].guid = "alt-guid"
end
if arg[1] == "--encounter-tracker-restore" then
    dashboard = { raidView = { encounterTracker = {
        shown = true, locked = true, filter = "Dungeons", focusInstance = true, x = 80, y = 40,
        collapsed = { Dungeons = true }, expanded = { [dungeonInstance.key] = true },
    } } }
end
if arg[1] == "--swap-visibility" or arg[1] == "--remove-character" then
    local alt = UI.Clone(roster[1].characters[1])
    alt.name, alt.isPlayer, alt.guid = "Second", false, "second-guid"
    roster[1].characters[#roster[1].characters + 1] = alt
end
local rosterScrollCheck = arg[1] == "--roster-scroll" or arg[1] == "--roster-scroll-late"
if rosterScrollCheck or arg[1] == "--roster-refresh" then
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
if arg[1] == "--encounter-journal" then
    local opened, available, warning = {}, true
    addon.Integrations.ProjectEbonhold.OpenEncounterJournal = function(instance, boss, alias)
        opened[#opened + 1] = { instance, boss, alias }
        return available
    end
    env.print = function(message) warning = message end
    roster[1].characters[1].dungeons = { updatedAt = 99990, entries = {} }
    UI.ReadModel(true)
    UI.state.tab = "Raids"
    UI.raidView.encounterTracker.shown = true
    UI.raidView.encounterTracker.expanded[dungeonInstance.key] = true
    UI.Refresh()
    UI.StartEncounterTracker()
    local tracker = assert(env.AshoholicEncounterTracker)
    local header, widgetBoss, matrixBoss
    for _, row in ipairs(tracker.rows) do
        if row.instance == dungeonInstance and not row.boss then header = row end
        if row.boss == dungeonBoss then widgetBoss = row end
    end
    assert(header and widgetBoss, "The dungeon header and boss must be visible.")
    header.scripts.OnEnter(header)
    assert(env.GameTooltip.lines[1] == dungeonInstance.name,
        "Widget instance tooltips must not prepend the character name.")
    widgetBoss.scripts.OnEnter(widgetBoss)
    local tooltip = table.concat(env.GameTooltip.lines, "\n")
    assert(env.GameTooltip.lines[1] == dungeonBoss.name
        and tooltip:find("Status: Tracked", 1, true)
        and tooltip:find("Click to open Adventure Journal.", 1, true)
        and not tooltip:find("No live death observation", 1, true),
        "The widget boss tooltip must show the name, status and journal action.")
    widgetBoss.scripts.OnClick(widgetBoss, "LeftButton")
    assert(#opened == 1 and opened[1][1] == dungeonInstance and opened[1][2] == dungeonBoss)
    available = false
    widgetBoss.scripts.OnClick(widgetBoss, "LeftButton")
    assert(warning and warning:find("No unambiguous Adventure Journal entry", 1, true),
        "An unavailable journal entry must be reported.")
    available = true
    for _, object in ipairs(objects) do
        if object.instance == dungeonInstance and object.boss == dungeonBoss
            and object.cells and object:IsVisible() then matrixBoss = object end
    end
    assert(matrixBoss, "The watched boss must be visible in the matrix.")
    cursorX = 0
    matrixBoss.scripts.OnEnter(matrixBoss)
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Click to open Adventure Journal.", 1, true))
    matrixBoss.scripts.OnClick(matrixBoss, "LeftButton")
    assert(#opened == 3 and opened[3][2] == dungeonBoss)
    cursorX = 211
    matrixBoss.scripts.OnEnter(matrixBoss)
    tooltip = table.concat(env.GameTooltip.lines, "\n")
    assert(env.GameTooltip.lines[1] == "Hero - " .. dungeonBoss.name
        and tooltip:find("No live death observation", 1, true),
        "Character-specific matrix tooltips must retain their context.")
    matrixBoss.scripts.OnClick(matrixBoss, "LeftButton")
    assert(#opened == 3, "Clicking a character status must not open the journal.")
    print("Encounter journal and tooltip checks passed.")
    return
end
if arg[1] == "--card-tooltips" then
    local shifted = false
    env.IsShiftKeyDown = function() return shifted end
    local Text = addon.Locale.Text
    local function Lines()
        local lines = {}
        for _, line in ipairs(env.GameTooltip.lines) do lines[line] = true end
        return lines
    end
    local count = 0
    for _, card in ipairs(objects) do
        if card.definition then
            count = count + 1
            card.scripts.OnEnter(card)
            local normal = Lines()
            assert(normal[Text("cardHoldShift")], "Every card must explain the Shift gesture.")
            for _, line in ipairs(env.GameTooltip.lines) do
                assert(line ~= Text("cardAccountScope") and line ~= Text("cardTotalScope")
                    and line ~= Text("partialBalances") and line ~= Text("partialGold")
                    and line ~= Text("runSeparate")
                    and not line:find("  " .. Text("balanceUpdated") .. ":", 1, true)
                    and not line:find("  " .. Text("updated") .. ":", 1, true),
                    "Normal hover must hide explanations and timestamps.")
            end
            shifted = true
            UI.frame.scripts.OnEvent(UI.frame, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
            local detailed = Lines()
            assert(detailed[Text("cardAccountScope")] and detailed[Text("cardTotalScope")]
                and not detailed[Text("cardHoldShift")], "Pressing Shift must expand the open tooltip.")
            for line in pairs(normal) do
                if line ~= Text("cardHoldShift") then
                    assert(detailed[line], "Shift must retain all balance rows and partial markers.")
                end
            end
            if card.definition.field == "ash" then
                assert(detailed["  " .. Text("balanceUpdated") .. ": " .. UI.FormatLastSeen(90000)])
                assert(detailed[Text("partialBalances")])
                assert(detailed[Text("cardIncludesRun", { currency = Text(card.definition.runLabel) })])
            elseif not card.definition.field then
                assert(detailed["  " .. Text("updated") .. ": " .. UI.FormatLastSeen(90000)])
                assert(detailed[Text("partialGold")])
            end
            shifted = false
            UI.frame.scripts.OnEvent(UI.frame, "MODIFIER_STATE_CHANGED", "LSHIFT", 0)
            assert(UI.SameTheme(Lines(), normal), "Releasing Shift must restore the compact tooltip.")
            shifted = true
            UI.frame.scripts.OnEvent(UI.frame, "MODIFIER_STATE_CHANGED", "RSHIFT", 1)
            assert(UI.SameTheme(Lines(), detailed), "Either Shift key must show the same details.")
            card.scripts.OnLeave(card)
            shifted = false
        end
    end
    assert(count == 5, "All five currency cards must be checked.")
    print("Currency card Shift tooltip checks passed.")
    return
end
if arg[1] == "--profile-sharing" then
    local function Button(parent, text)
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.parent == parent and object.text
                and object.text:GetText() == text then return object end
        end
        error("Missing button: " .. text)
    end
    local function Click(button) button.scripts.OnClick(button) end
    UI.state.sidebarSide = "right"
    UI.state.showKeyringItems = false
    UI.state.alerts.cache = false
    UI.state.numberFormats.ash = "full"
    UI.state.itemCustomGroups = { Crafting = true }
    UI.state.itemCategoryOverrides = { [12345] = "Crafting" }
    UI.state.itemGroupConfig = { order = { "Crafting" }, parents = {}, rules = {} }
    Data.SaveMinimapSettings(135, true)
    UI.SaveSettings()
    UI.ShowSettings("Profiles & Sharing")
    local body = UI.Settings.bodies["Profiles & Sharing"]
    Click(Button(body, "Export profile..."))
    local dialog = assert(env.AshoholicLiveDialog)
    local code = dialog.box:GetText()
    assert(code:sub(1, 6) == "ASHP1:")
    local decoded = UI.Profiles.DecodeShare(code)
    assert(decoded.profile.options.sidebarSide == "right" and decoded.profile.minimapHidden
        and not decoded.profile.options.showKeyringItems and not decoded.profile.options.alerts.cache
        and decoded.profile.options.itemCategoryOverrides[12345] == "Crafting")
    assert(decoded.profile.window == nil and decoded.profile.account == nil)
    UI.HideDialog()
    local bad = addon.Sync.Codec.Decode(code:sub(7))
    bad.profile.options.sidebarSide = "invalid"
    assert(not pcall(UI.Profiles.DecodeShare, "ASHP1:" .. addon.Sync.Codec.Encode(bad)))
    bad.profile.options.sidebarSide = "right"
    bad.profile.columnOrder = { "level", "level" }
    assert(not pcall(UI.Profiles.DecodeShare, "ASHP1:" .. addon.Sync.Codec.Encode(bad)))
    assert(not pcall(UI.Profiles.DecodeShare, "ASHP1:broken"))
    UI.state.sidebarSide = "left"
    Data.SaveMinimapSettings(135, false)
    UI.SaveSettings()
    Click(Button(body, "Import profile..."))
    dialog.box:SetText(code)
    Click(dialog.primary)
    assert(dialog.title:GetText() == "Name imported profile")
    Click(dialog.primary)
    assert(dialog:IsShown(), "A duplicate name must not overwrite an existing profile")
    dialog.box:SetText("Imported")
    Click(dialog.primary)
    assert(UI.state.profile == "Imported" and UI.state.sidebarSide == "right"
        and not UI.state.showKeyringItems and not UI.state.alerts.cache
        and UI.state.numberFormats.ash == "full" and Data.GetMinimapSettings().hidden
        and Data.GetMinimapSettings().angle == 135
        and UI.state.itemCategoryOverrides[12345] == "Crafting")
    UI.Profiles.Use("Default")
    assert(UI.state.sidebarSide == "left" and not Data.GetMinimapSettings().hidden)
    UI.Profiles.Use("Imported")
    assert(UI.state.sidebarSide == "right" and Data.GetMinimapSettings().hidden
        and Data.GetMinimapSettings().angle == 135)
    UI.SaveSettings()
    UI.state.sidebarSide = "left"
    Data.SaveMinimapSettings(135, false)
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.state.profile == "Imported" and UI.state.sidebarSide == "right"
        and Data.GetMinimapSettings().hidden and Data.GetMinimapSettings().angle == 135,
        "Imported profile choices must survive a settings reload")
    local originalPrint, warning = env.print
    env.print = function(message) warning = message end
    dashboard.state.itemGroupConfig = { order = "not a list", parents = {}, rules = {} }
    UI.state.profile, UI.loaded = nil, false
    UI.LoadSettings()
    env.print = originalPrint
    assert(UI.state.profile == "Imported" and UI.state.itemGroupConfig.order[1] == "Crafting"
        and warning == "Ashoholic: " .. addon.Locale.Text("itemGroupSettingsIgnored"),
        "A malformed dashboard layout must be reported without preventing the profile from loading.")
    local legacy = UI.Profiles.Capture()
    legacy.options.sidebarSide, legacy.minimapHidden = nil, nil
    UI.Profiles.store.saved.Legacy = legacy
    UI.state.sidebarSide = "left"
    Data.SaveMinimapSettings(135, false)
    UI.Profiles.Use("Legacy")
    assert(UI.state.sidebarSide == "left" and not Data.GetMinimapSettings().hidden,
        "Legacy profiles must retain existing local choices")
    print("Profile sharing and legacy preference checks passed.")
    return
end
if arg[1] == "--focus-all-tabs" then
    local focus = UI.frame.focusButton
    local card, lastCard, close
    for _, object in ipairs(objects) do
        if object.definition then card, lastCard = card or object, object end
        if object.parent == UI.frame and object.text and object.text:GetText() == "X" then close = object end
    end
    assert(card and lastCard and close)
    for _, side in ipairs({ "left", "right" }) do
        UI.state.sidebarSide = side
        UI.Refresh()
        assert(math.abs(close.points[4] - lastCard.points[2] - lastCard:GetWidth()) < 0.00001,
            "The close button must align with the currency card edge on either sidebar side")
    end
    UI.state.sidebarSide = "left"
    UI.Refresh()
    local keys = { Roster = "rosterFocus", Raids = "raidsFocus", Activities = "activitiesFocus",
        Progression = "progressionFocus", Trials = "trialsFocus", Items = "itemsFocus" }
    local x
    for _, tab in ipairs(UI.TAB_NAMES) do
        UI.state.tab = tab
        UI.Refresh()
        assert(not UI.state[keys[tab]] and card:IsShown())
        x = x or focus.points[2]
        assert(focus.points[2] == x, "Focus control must have the same horizontal position on every tab")
        focus.scripts.OnClick(focus)
        assert(UI.state[keys[tab]] and not card:IsShown())
    end
    UI.state.tab = "Roster"
    UI.Refresh()
    focus.scripts.OnClick(focus)
    UI.state.tab = "Activities"
    UI.Refresh()
    assert(not card:IsShown() and UI.state.activitiesFocus and not UI.state.rosterFocus)
    UI.SaveSettings()
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.state.activitiesFocus and not UI.state.rosterFocus and UI.state.itemsFocus,
        "Each tab's focus choice must survive a settings reload")
    print("Independent tab focus checks passed.")
    return
end
if arg[1] == "--model-time-refresh" then
    local now, reads, messages = 1000000, 0, {}
    env.time = function() return now end
    env.DEFAULT_CHAT_FRAME.AddMessage = function(_, message) messages[#messages + 1] = message end
    local hero, alt = roster[1].characters[1], roster[2].characters[1]
    hero.lastSeen, alt.lastSeen = now - 30, now - UI.STALE_SECONDS + 30
    hero.raids.lockedUntil[123], hero.raids.updatedAt = now + 30, now
    hero.activities.dailyResetAt, hero.activities.weeklyResetAt = now + 30, now + 1000
    hero.bags = { containers = { { items = { { count = 1 } } } } }
    local other = UI.Clone(hero)
    other.name, other.isPlayer, other.lastSeen = "Other", false, now - 120
    other.raids, other.activities = nil, nil
    roster[1].characters[#roster[1].characters + 1] = other
    local recent = UI.Clone(other)
    recent.name, recent.lastSeen = "Recent", now - 30
    roster[1].characters[#roster[1].characters + 1] = recent
    local unknown = UI.Clone(other)
    unknown.name, unknown.lastSeen = "Unknown age", nil
    roster[1].characters[#roster[1].characters + 1] = unknown
    function Data.GetRoster()
        reads = reads + 1
        return UI.Clone(roster)
    end
    UI.MarkModelDirty()
    UI.frame:Hide()

    local timer
    for _, object in ipairs(objects) do
        if object.events and object.events.PLAYER_REGEN_DISABLED and object.scripts.OnUpdate then
            timer = object
            break
        end
    end
    assert(timer, "The dashboard timer must exist.")
    local function RunQueuedWork()
        local finished = false
        UI.NextFrame(function() finished = true end)
        for _, object in ipairs(objects) do
            if object ~= timer and not object.parent and object:IsShown() and object.scripts.OnUpdate then
                object.scripts.OnUpdate(object, 0)
                if finished then break end
            end
        end
        assert(finished, "Queued dashboard work must run on the next frame.")
    end
    timer.scripts.OnEvent(timer, "PLAYER_LOGIN")
    RunQueuedWork()
    for _, option in ipairs(UI.ALERT_OPTIONS) do UI.state.alerts[option.key] = false end
    UI.state.alerts.stale, UI.state.alerts.reset, UI.state.alerts.cache = true, true, true
    UI.state.alertStyle = "chat"
    UI.UpdateAlerts()
    assert(UI.badges.Activities == 1, "The free activity must count before its daily reset.")
    local modelHero = UI.model.accounts[1].characters[1]
    local modelAlt = UI.model.accounts[2].characters[1]
    local modelRecent = UI.model.accounts[1].characters[3]
    local modelUnknown = UI.model.accounts[1].characters[4]
    assert(modelHero.values.seen == "Playing now" and modelRecent.values.seen == "Just now"
        and modelUnknown.values.seen == "Unknown",
        "Only the current character must show Playing now; other characters retain their recorded age.")
    local bags, beforeReads = modelHero.source.bags, reads

    now = now + 29
    timer.scripts.OnUpdate(timer, 29)
    assert(reads == beforeReads and #messages == 0 and not modelAlt.stale,
        "Reminders must not run early or copy the roster before the 30-second tick.")
    now = now + 1
    timer.scripts.OnUpdate(timer, 1)
    assert(reads == beforeReads and modelHero.source.bags == bags,
        "An unchanged timer tick must reuse the inventory snapshot.")
    assert(modelHero.values.seen == "Playing now" and modelHero.seen == modelHero.values.seen
        and modelRecent.values.seen == "1 min ago" and modelUnknown.values.seen == "Unknown"
        and modelHero.sortValues.seen == 60 and modelAlt.stale
        and modelAlt.action == "Snapshot over 7 days old; log in to refresh.",
        "The timer must update age text, sorting, stale status and action.")
    assert(UI.badges.Roster == 1 and UI.badges.Raids == 1 and not UI.badges.Activities and #messages == 2,
        "Stale and raid reminders must fire, and the Call Board reset must clear, while the dashboard is closed.")
    local stamp = UI.model.stamp
    now = now + 1
    UI.RefreshModelTime()
    assert(UI.model.stamp == stamp and modelHero.sortValues.seen == 61,
        "Unchanged age labels must keep cached widths while sort ages remain current.")
    now = now + 29
    timer.scripts.OnUpdate(timer, 30)
    assert(reads == beforeReads and #messages == 2,
        "An existing reminder must not be announced again on the next tick.")

    hero.bags.containers[1].items[1].count = 2
    listener()
    RunQueuedWork()
    assert(reads == beforeReads + 1 and UI.model.accounts[1].characters[1].source.bags.containers[1].items[1].count == 2,
        "A saved-data notification must rebuild the model on the next frame.")
    beforeReads = reads
    hero.bags.containers[1].items[1].count = 3
    listener()
    now = now + 30
    timer.scripts.OnUpdate(timer, 30)
    RunQueuedWork()
    assert(reads == beforeReads + 1 and UI.model.accounts[1].characters[1].source.bags.containers[1].items[1].count == 3,
        "A timer encountering dirty data must rebuild once, even with a queued refresh.")

    UI.state.tab = "Roster"
    UI.SetColumnOrder({ "seen" })
    UI.state.rosterSort = { { key = "seen", ascending = true } }
    beforeReads = reads
    now = now + 20
    UI.ShowWindow()
    assert(reads == beforeReads and UI.model.accounts[1].characters[1].sortValues.seen == now - hero.lastSeen,
        "Opening the window must bring ages current without copying unchanged data.")
    local page = env.AshoholicLiveRosterScroll.parent
    local rows = {}
    for _, row in ipairs(page.rows) do
        if row:IsShown() and row.character then rows[row.character.name] = row end
    end
    assert(rows.Hero.points[3] > rows.Other.points[3], "Last-seen sorting must remain correct.")

    -- Cross a label-width boundary to exercise the roster's measurement cache.
    now = 200000000
    hero.isPlayer = false
    hero.lastSeen, other.lastSeen, alt.lastSeen = now - 999 * 86400, now - 999 * 86400, nil
    recent.lastSeen = nil
    listener()
    RunQueuedWork()
    local grip = page.grips[2]
    assert(grip.key == "seen" and UI.model.accounts[1].characters[1].values.seen == "999 days ago")
    local oldMinimum = grip.minimum
    beforeReads = reads
    now = now + 86400
    timer.scripts.OnUpdate(timer, 30)
    assert(reads == beforeReads and UI.model.accounts[1].characters[1].values.seen == "1000 days ago"
        and grip.minimum > oldMinimum, "Longer age labels must invalidate cached column measurements.")
    hero.isPlayer, hero.lastSeen = true, nil
    listener()
    RunQueuedWork()
    assert(UI.model.accounts[1].characters[1].values.seen == "Playing now"
        and UI.model.accounts[1].characters[1].sortValues.seen == nil,
        "The current character remains playing without inventing a missing timestamp.")
    print("Lightweight model timer, alerts, data updates, sorting and roster width checks passed.")
    return
end
if arg[1] == "--minimap-shortcuts" then
    env.Minimap = NewObject("Frame")
    env.Minimap.GetCenter = function() return 0, 0 end
    roster[1].characters[1].guid, roster[2].characters[1].guid = "hero-guid", "alt-guid"
    local alt, shift, rosterClicks, saves = false, false, 0, 0
    env.IsAltKeyDown = function() return alt end
    env.IsShiftKeyDown = function() return shift end
    addon.ToggleRosterUI = function() rosterClicks = rosterClicks + 1 end
    Data.SaveMinimapSettings = function() saves = saves + 1 end
    local first = #objects
    Load("Minimap")
    local login = objects[first + 1]
    login.scripts.OnEvent(login, "PLAYER_LOGIN")
    local button = assert(env.AshoholicMinimapButton)
    assert(button.registeredClicks[1] == "LeftButtonUp" and button.registeredClicks[2] == "RightButtonUp"
        and button.registeredDrag[1] == "LeftButton")
    button.scripts.OnMouseDown(button)
    button.scripts.OnClick(button, "LeftButton")
    button.scripts.OnClick(button, "RightButton")
    assert(UI.settingsFrame:IsShown(), "Right-click must open Settings.")
    button.scripts.OnClick(button, "RightButton")
    assert(not UI.settingsFrame:IsShown(), "Right-clicking again must close Settings.")
    button.scripts.OnClick(button, "RightButton")
    local originalGold = UI.GOLD[1]
    UI.GOLD[1] = originalGold / 2
    button.scripts.OnClick(button, "RightButton")
    local prompt = assert(env.AshoholicUnsavedTheme)
    assert(UI.settingsFrame:IsShown() and prompt:IsShown(),
        "Closing Settings from the minimap must still prompt about unsaved theme changes.")
    for _, object in ipairs(objects) do
        if object.parent == prompt and object.text and object.text:GetText() == "Discard changes and close" then
            object.scripts.OnClick(object)
            break
        end
    end
    assert(not UI.settingsFrame:IsShown() and UI.GOLD[1] == originalGold,
        "The unsaved-changes prompt must retain its normal discard behavior.")
    shift = true
    button.scripts.OnClick(button, "LeftButton")
    local inventory = assert(env.AshoholicInventoryFrame)
    assert(inventory:IsShown() and inventory.searchMode, "Shift-left-click must open Search All.")
    button.scripts.OnClick(button, "LeftButton")
    assert(not inventory:IsShown(), "Shift-left-clicking again must close Search All.")
    UI.ToggleItemsWindow("inventory")
    button.scripts.OnClick(button, "LeftButton")
    assert(inventory:IsShown() and inventory.searchMode,
        "Shift-left-click must switch an open Inventory to Search All instead of closing it.")
    button.scripts.OnClick(button, "LeftButton")
    assert(not inventory:IsShown(), "The shortcut must also close Search All after switching from Inventory.")
    button.scripts.OnClick(button, "RightButton")
    local equipment = assert(env.AshoholicEquipmentFrame)
    assert(equipment:IsShown(), "Shift-right-click must open Equipment.")
    button.scripts.OnClick(button, "RightButton")
    assert(not equipment:IsShown(), "Shift-right-clicking again must close Equipment.")
    shift = false
    assert(rosterClicks == 1, "The item and Settings shortcuts must not open the roster.")
    button.scripts.OnEnter(button)
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Shift-right-click: open Equipment", 1, true),
        "The minimap tooltip must describe the Equipment shortcut.")
    button.scripts.OnDragStart(button)
    button.scripts.OnDragStop(button)
    assert(not button.scripts.OnUpdate and saves == 0, "Dragging without Alt must not move or save the icon.")
    alt = true
    button.scripts.OnMouseDown(button)
    button.scripts.OnDragStart(button)
    assert(button.scripts.OnUpdate, "Alt-left-drag must start moving the icon.")
    cursorX, cursorY = 20, 40
    button.scripts.OnUpdate(button)
    button.scripts.OnDragStop(button)
    alt = false
    button.scripts.OnClick(button, "LeftButton")
    assert(saves == 1 and rosterClicks == 1, "Finishing a drag must save without opening the roster.")
    button.scripts.OnMouseDown(button)
    button.scripts.OnClick(button, "LeftButton")
    assert(rosterClicks == 2, "A later normal click must still open the roster.")
    print("Minimap click shortcuts and Alt-drag checks passed.")
    return
end
if arg[1] == "--item-groups" then
    local Groups = UI.ItemGroups
    local function Reject(action)
        local ok = pcall(action)
        assert(not ok, "Invalid group configuration must be rejected.")
    end
    local function Fallback() return "Trade Goods" end
    local old = { itemCustomGroups = { Favorites = true }, itemCategoryOverrides = { [100] = "Favorites" } }
    local migrated = Groups.Read(old)
    assert(migrated.config.order[1] == "Favorites" and migrated.overrides[100] == "Favorites",
        "Flat legacy groups must keep their names and assignments without a migration.")
    local retired = Groups.Read({ itemCustomGroups = { Favorites = true },
        itemCategoryOverrides = { [101] = "Projectiles (automatic)", [102] = "Ammunition" },
        itemGroupConfig = { order = { "Favorites" }, rules = {}, parents = { Favorites = "Ammunition" },
            layout = { "Ammunition", "Projectiles (automatic)", "Favorites" },
            hidden = { Ammunition = true } } })
    assert(retired.overrides[101] == "Miscellaneous" and retired.overrides[102] == "Miscellaneous"
        and not retired.parents.Favorites and not retired.config.hidden.Ammunition,
        "Retired groups must preserve assignments and promote custom children.")
    for _, name in ipairs(retired.layout) do
        assert(not Groups.IsRetired(name), "Retired ammunition groups must not appear in the layout.")
    end
    local oldCatchAll = Groups.Read({ itemCustomGroups = { Other = true },
        itemCategoryOverrides = { [103] = "Unresolved" },
        itemGroupConfig = { order = { "Other" }, rules = {}, parents = { Unresolved = "Other" },
            layout = { "Other", "Unresolved" }, hidden = { Unresolved = true } } })
    assert(oldCatchAll.groups.Other and oldCatchAll.parents["Other (automatic)"] == "Other"
        and oldCatchAll.overrides[103] == "Other (automatic)" and oldCatchAll.config.hidden["Other (automatic)"],
        "The old catch-all must retain its settings without replacing an existing custom Other.")
    assert(Groups.DefaultCategory({ itemId = 104 }) == "Other (automatic)",
        "Items with unknown details must use the new catch-all.")
    assert(Groups.DefaultCategory({ itemId = 105, itemType = "Armor", equipLoc = "INVTYPE_BODY" })
        ~= "Other (automatic)", "Recognized items must keep their specific categories.")
    local oldCatchAllPacket = { version = 1, layout = true,
        groups = { { name = "Unresolved", parent = false, hidden = true } },
        assignments = { [103] = "Unresolved" } }
    local catchAllImport, catchAllConflicts = Groups.PlanImport(oldCatchAllPacket)
    assert(#catchAllConflicts == 0 and catchAllImport.overrides[103] == "Other (automatic)"
        and catchAllImport.config.hidden["Other (automatic)"],
        "Older group exports must import the catch-all into Other.")
    local oldPacket = { version = 1, layout = true, groups = {
        { name = "Ammunition", parent = false },
        { name = "Projectiles (automatic)", parent = "Ammunition" },
        { name = "Old child", parent = "Ammunition" },
    }, assignments = { [101] = "Projectiles (automatic)" } }
    local importValue, importConflicts = Groups.PlanImport(oldPacket)
    assert(#importConflicts == 0 and importValue.groups["Old child"]
        and importValue.config.parents["Old child"] == false and importValue.overrides[101] == "Miscellaneous",
        "Older exports must retain child categories and ammunition assignments.")
    Groups.Commit(migrated)
    Groups.Create("Crafting")
    Groups.Create("Enchanting")
    Groups.Create("Other")
    Groups.Move("Enchanting", "Crafting", nil)
    local item = { itemId = 100, name = "Eternal Dust", itemType = "Trade Goods",
        itemSubType = "Enchanting", quality = 3, itemLevel = 150, count = 5 }
    local rule = Groups.RuleFromInputs({
        names = "eternal, dust", classes = "Trade Goods/Enchanting, Armor/Cloth",
        qualities = "Rare, Epic", minLevel = "100", maxLevel = "200", ids = "100, 200",
    }, true)
    assert(Groups.Matches(rule, item))
    local unknown = UI.Clone(item); unknown.itemLevel = nil
    assert(not Groups.Matches(rule, unknown), "Unknown required metadata must not match.")
    unknown = UI.Clone(item); unknown.itemSubType = "Materials"
    assert(not Groups.Matches(rule, unknown), "A subclass must match its own class criterion.")
    unknown = UI.Clone(item); unknown.quality = 2
    assert(not Groups.Matches(rule, unknown), "All populated rule criteria must match.")
    Reject(function() Groups.RuleFromInputs({
        names = "", classes = "", qualities = "", minLevel = "", maxLevel = "", ids = "",
    }, true) end)
    Reject(function() Groups.ValidateRule({ enabled = true, minLevel = 200, maxLevel = 100 }) end)
    Groups.SetRule("Crafting", 1, { enabled = true, classes = { { name = "Trade Goods" } } })
    Groups.SetRule("Enchanting", 1, rule)
    assert(Groups.Category(item, Fallback) == "Favorites", "Manual assignments must win over every rule.")
    Groups.Assign(100, nil)
    assert(Groups.Category(item, Fallback) == "Enchanting", "Subgroups must match before their broad parent.")
    Groups.SetRule("Enchanting", 1, { enabled = false, ids = { 100 } })
    assert(Groups.Category(item, Fallback) == "Crafting", "Disabled rules must not match.")
    Groups.SetRule("Enchanting", 2, { enabled = true, ids = { 100 } })
    assert(Groups.Category(item, Fallback) == "Enchanting", "Any enabled alternative rule may match.")
    Groups.SetRule("Other", 1, { enabled = true, ids = { 100 } })
    Groups.Move("Other", nil, "Crafting")
    assert(Groups.Category(item, Fallback) == "Other", "Ordered sibling groups determine rule priority.")
    local before = UI.Clone(UI.state.itemGroupConfig)
    Reject(function() Groups.Move("Crafting", "Enchanting", nil) end)
    assert(UI.SameTheme(before, UI.state.itemGroupConfig), "A cyclic move must not partially apply.")
    Groups.Assign(100, "Enchanting")
    Groups.Rename("Enchanting", "Materials")
    assert(UI.state.itemCategoryOverrides[100] == "Materials"
        and UI.state.itemGroupConfig.parents.Materials == "Crafting"
        and #UI.state.itemGroupConfig.rules.Materials == 2, "Renaming must preserve rules and assignments.")
    Groups.Create("Child")
    Groups.Move("Child", "Materials", nil)
    UI.state.itemCollapsedCategories.Crafting = true
    assert(Groups.Hidden("Child"), "A collapsed ancestor must hide its nested contents.")
    UI.state.itemCollapsedCategories.Crafting = nil
    Groups.Delete("Materials")
    assert(UI.state.itemGroupConfig.parents.Child == "Crafting" and not UI.state.itemCategoryOverrides[100],
        "Deleting a parent must promote its children and clear its manual assignments.")
    Reject(function() Groups.Create("crafting") end)
    Reject(function() Groups.Create("Trade Goods") end)
    local profile = UI.Profiles.Capture()
    assert(profile.options.itemGroupConfig.parents.Child == "Crafting", "Hierarchy and rules belong to profiles.")
    UI.Profiles.store.saved.GroupTest = profile
    UI.Profiles.store.saved.LegacyGroups = UI.Clone(profile)
    UI.Profiles.store.saved.LegacyGroups.options.itemGroupConfig = nil
    UI.Profiles.Use("LegacyGroups")
    assert(UI.state.itemCustomGroups.Child and not UI.state.itemGroupConfig.parents.Child,
        "An older profile must not inherit another profile's hierarchy.")
    UI.Profiles.Use("GroupTest")
    assert(UI.state.itemGroupConfig.parents.Child == "Crafting", "Switching profiles must restore the hierarchy.")
    local unchanged = UI.Clone(UI.state)
    UI.Profiles.store.saved.InvalidGroups = UI.Clone(profile)
    UI.Profiles.store.saved.InvalidGroups.options.itemGroupConfig.parents.Child = "Missing"
    UI.Profiles.store.saved.InvalidGroups.options.fontDelta = 2
    Reject(function() UI.Profiles.Use("InvalidGroups") end)
    assert(UI.SameTheme(unchanged, UI.state), "An invalid group profile must not partially change other settings.")
    local limited = { itemCustomGroups = {}, itemCategoryOverrides = {} }
    for index = 1, 64 do limited.itemCustomGroups["Group " .. index] = true end
    Groups.Read(limited)
    limited.itemCustomGroups["Too many"] = true
    Reject(function() Groups.Read(limited) end)
    limited = { itemCustomGroups = {}, itemCategoryOverrides = {},
        itemGroupConfig = { order = {}, parents = {}, rules = {} } }
    for index = 1, 8 do
        local name = "Level " .. index
        limited.itemCustomGroups[name] = true
        if index > 1 then limited.itemGroupConfig.parents[name] = "Level " .. (index - 1) end
    end
    Groups.Read(limited)
    limited.itemCustomGroups["Level 9"] = true
    limited.itemGroupConfig.parents["Level 9"] = "Level 8"
    Reject(function() Groups.Read(limited) end)
    limited = { itemCategoryOverrides = {} }
    for index = 1, 1001 do limited.itemCategoryOverrides[index] = "Keys" end
    Reject(function() Groups.Read(limited) end)

    Groups.Assign(100, "Child")
    local hero = roster[1].characters[1]
    hero.guid = "hero-guid"
    roster[2].characters[1].guid = "alt-guid"
    hero.bags = { updatedAt = 90000, containers = { { bag = 0, slots = 2, freeSlots = 0,
        items = { UI.Clone(item), UI.Clone(item) } } } }
    roster[1].warbandItems = { updatedAt = 90000, containers = { { bag = 0, slots = 1, freeSlots = 0,
        items = { UI.Clone(item) } } } }
    hero.bags.containers[1].items[1].slot = 1
    hero.bags.containers[1].items[2].slot = 2
    roster[1].warbandItems.containers[1].items[1].slot = 1
    local alt = UI.Clone(hero); alt.name, alt.guid, alt.isPlayer = hero.name, "second-guid", false
    table.insert(roster[1].characters, alt)
    local preview = Groups.Preview("Child", true, nil, Fallback)
    assert(#preview == 3, "Preview must keep identically named characters separate and show the shared bank once.")
    local shared, quantity = 0, 0
    for _, row in ipairs(preview) do
        if row.location == "warbandItems" then shared = shared + 1 end
        quantity = quantity + row.count
    end
    assert(shared == 1 and quantity == 25, "Preview quantities must not duplicate the account bank.")
    preview = Groups.Preview("Child", false, "one\031hero-guid", Fallback)
    assert(#preview == 2, "Selected-character preview includes its account bank.")
    Data.SetAccountVisible("one", false)
    assert(#Groups.Preview("Child", true, nil, Fallback) == 3,
        "All-saved-character previews must include saved accounts hidden in the dashboard.")
    Data.SetAccountVisible("one", true)
    assert(hero.bags.containers[1].items[1].count == 5, "Previews must not mutate observations.")
    local exported = Groups.Export("Crafting", "branch")
    local packet = Groups.DecodeImport(exported)
    assert(#packet.groups == 2 and packet.assignments[100] == "Child",
        "Branch exports include descendants and assignments without character snapshots.")
    local wrapped = exported:gsub(string.rep(".", 24), "%0 \n")
    assert(UI.SameTheme(Groups.DecodeImport(wrapped), packet), "Wrapped group codes must import without changes.")
    local single = Groups.DecodeImport(Groups.Export("Child", "single"))
    assert(#single.groups == 1 and not single.groups[1].parent, "A single exported child is detached from its parent.")
    local saved = UI.Clone(UI.state.itemGroupConfig)
    local _, conflicts = Groups.PlanImport(packet)
    assert(#conflicts == 2 and UI.SameTheme(saved, UI.state.itemGroupConfig),
        "Import preview must report name conflicts without changing live settings.")
    Reject(function() Groups.ApplyImport(packet) end)
    local decisions = { groups = {
        Crafting = { action = "rename", name = "Imported Crafting" },
        Child = { action = "rename", name = "Imported Child" },
    }, items = {} }
    local _, itemConflicts = Groups.PlanImport(packet, decisions)
    assert(#itemConflicts == 1 and itemConflicts[1].kind == "item", "Renamed imports must review item-assignment conflicts.")
    decisions.items[100] = "replace"
    Groups.ApplyImport(packet, decisions)
    assert(UI.state.itemCategoryOverrides[100] == "Imported Child"
        and UI.state.itemGroupConfig.parents["Imported Child"] == "Imported Crafting",
        "Confirmed imports must remap parents and assignments to renamed groups.")
    local bad = UI.Clone(packet); bad.inventory = {}
    Reject(function() Groups.PlanImport(bad) end)
    bad = UI.Clone(packet); bad.groups[2].parent = "Missing"
    Reject(function() Groups.PlanImport(bad) end)
    Reject(function() Groups.DecodeImport(exported .. "junk") end)
    Reject(function() Groups.DecodeImport("ASHG1:" .. string.rep("a", Groups.MAX_CODE)) end)
    local original = Groups.Read()
    Groups.Commit({ groups = { Alpha = true, Beta = true }, overrides = {},
        config = { order = { "Alpha", "Beta" }, parents = { Beta = "Alpha" }, rules = {} } })
    local inverted = { version = 1, groups = { { name = "Alpha", parent = "Beta" }, { name = "Beta" } },
        assignments = {} }
    local pending = { groups = { Alpha = { action = "replace" } }, items = {} }
    local _, remaining = Groups.PlanImport(inverted, pending)
    assert(#remaining == 1, "A pending parent conflict must not prevent finishing the review.")
    pending.groups.Beta = { action = "keep" }
    Reject(function() Groups.ApplyImport(inverted, pending) end)
    assert(UI.state.itemGroupConfig.parents.Beta == "Alpha" and not UI.state.itemGroupConfig.parents.Alpha,
        "An invalid replacement hierarchy must not partially apply.")
    pending.groups.Beta.action = "replace"
    Groups.ApplyImport(inverted, pending)
    assert(UI.state.itemGroupConfig.parents.Alpha == "Beta" and not UI.state.itemGroupConfig.parents.Beta)
    local incoming = { version = 1, groups = { { name = "Alpha" }, { name = "Fresh" } }, assignments = {} }
    Reject(function() Groups.PlanImport(incoming,
        { groups = { Alpha = { action = "rename", name = "Fresh" } }, items = {} }) end)
    Groups.Commit(original)
    local builtinPacket = Groups.DecodeImport(Groups.Export("Keys", "single"))
    assert(#builtinPacket.groups == 1 and not builtinPacket.groups[1].rules)
    Reject(function() Groups.Delete("Keys") end)

    Groups.Create("Supplies", true)
    Groups.Move("Reagents (automatic)", "Supplies", nil)
    Reject(function() Groups.Assign(400, "Supplies") end)
    Reject(function() Groups.SetRule("Supplies", 1, { enabled = true, ids = { 400 } }) end)
    Reject(function() Groups.Move("Supplies", "Reagents (automatic)", nil) end)
    local folderPacket = Groups.DecodeImport(Groups.Export("Supplies", "branch"))
    assert(#folderPacket.groups == 2 and folderPacket.groups[1].folder
        and folderPacket.groups[2].parent == "Supplies", "Folder exports must retain built-in child placement.")
    Groups.Delete("Supplies")
    assert(not Groups.Read().parents["Reagents (automatic)"],
        "Deleting a folder must promote built-in children instead of restoring their old default parent.")
    Groups.ApplyImport(folderPacket)
    assert(Groups.IsFolder("Supplies") and Groups.Read().parents["Reagents (automatic)"] == "Supplies")
    Groups.Delete("Supplies")
    Groups.Move("Reagents (automatic)", "Crafting (automatic)", nil)
    local hearthstone = { itemId = 6948, name = "Hearthstone", itemType = "Consumable", unique = true, soulbound = true }
    assert(Groups.DefaultCategory(hearthstone) == "Hearthstone (automatic)")
    hearthstone.soulbound = false
    assert(Groups.DefaultCategory(hearthstone) == "Consumables", "A known unbound item must fail the exact ALL expression.")
    hearthstone.soulbound = nil
    assert(not Groups.MatchesBuiltin("Hearthstone (automatic)", hearthstone),
        "Unknown binding must not be inferred from a familiar item name or ID.")
    assert(Groups.MatchesBuiltin("Miscellaneous", { itemType = "Miscellaneous" })
        and not Groups.MatchesBuiltin("Miscellaneous", { itemType = "Armor" })
        and Groups.MatchesBuiltin("Miscellaneous", {}) == nil, "NOT gear must preserve unknown metadata.")
    for _, example in ipairs({
        { "Reagent", "Reagents (automatic)" }, { "Quiver", "Quiver (automatic)" },
        { "Container", "Bags" }, { "Trade Goods", "Trade Goods" }, { "Recipe", "Recipes" },
    }) do
        assert(Groups.DefaultCategory({ itemType = example[1] }) == example[2])
    end
    assert(Groups.DefaultCategory({ itemType = "Miscellaneous", quality = 0 }) == "Junk",
        "Specific built-ins must precede the broad NOT gear fallback.")
    env.GetCursorInfo = function() return nil end
    env.IsControlKeyDown = function() return false end
    UI.ShowSettings("Item Groups")
    local body = assert(UI.Settings.bodies["Item Groups"])
    assert(body.treeRows[1]:IsShown() and body.title:GetText() ~= "", "The editor must show existing groups.")
    for _, label in ipairs(UI.Settings.sections["Item Groups"].search) do
        assert(body.SearchTarget(label), "Every Item Groups search result must have a target.")
    end
    body.export.scripts.OnClick(body.export)
    local exportOptions = assert(env.AshoholicItemGroupExport)
    exportOptions.choices[3].scripts.OnClick(exportOptions.choices[3])
    local exportDialog = assert(env.AshoholicLiveDialog)
    assert(not exportOptions:IsShown() and #Groups.DecodeImport(exportDialog.box:GetText()).groups > 0,
        "Export scope buttons must produce a complete configuration code.")
    exportDialog:Hide()
    body.selected = "Child"; body:Refresh()
    assert(#body.itemButtons == 0, "The editor must distinguish assignments from matching items.")
    body.itemInput:SetText("item:200")
    body.addItem.scripts.OnClick(body.addItem)
    assert(UI.state.itemCategoryOverrides[200] == "Child" and body.itemButtons[1].item.itemId == 200
        and body.itemButtons[1].count:GetText() == "",
        "The editor must accept uncached item IDs/links.")
    local manualButton = body.itemButtons[1]
    manualButton.scripts.OnEnter(manualButton)
    assert(env.GameTooltip.itemLink == manualButton.item.link
        and manualButton.iconHighlight.allPoints == manualButton.icon, "Manual icons use the native tooltip and aligned highlight.")
    manualButton.scripts.OnLeave(manualButton)
    local originalRequest, originalCache = addon.Collectors.Items.RequestItemDetails, Data.GetCachedItemDetails
    Data.GetCachedItemDetails = function() return { name = "Cached manual item", icon = "manual-icon", unique = false } end
    addon.Collectors.Items.RequestItemDetails = function(_, _, callback)
        callback({ done = true, unresolved = 0 })
    end
    manualButton.scripts.OnClick(manualButton, "LeftButton")
    assert(body.itemButtons[1].icon.texture == "manual-icon" and body.itemButtons[1].item.soulbound == nil,
        "An explicitly loaded manual item must refresh its icon even without a saved occurrence.")
    addon.Collectors.Items.RequestItemDetails, Data.GetCachedItemDetails = originalRequest, originalCache
    body.itemButtons[1].scripts.OnClick(body.itemButtons[1], "RightButton")
    assert(not UI.state.itemCategoryOverrides[200], "Removing a manual assignment restores automatic grouping.")
    body.addRule.scripts.OnClick(body.addRule)
    local editor = assert(env.AshoholicItemRuleEditor)
    editor.fields.ids:SetText("100, 200")
    editor.save.scripts.OnClick(editor.save)
    assert(UI.state.itemGroupConfig.rules.Child[1].ids[2] == 200, "The rule editor must save alternative IDs.")
    body.ruleRows[1].choice.scripts.OnClick(body.ruleRows[1].choice)
    assert(not UI.state.itemGroupConfig.rules.Child[1].enabled, "Rules can be individually disabled.")
    body.addRule.scripts.OnClick(body.addRule)
    editor.fields.ids:SetText("invalid")
    editor.save.scripts.OnClick(editor.save)
    assert(editor:IsShown() and editor.problem:GetText() ~= "", "Rule errors must remain visible in the popup.")
    editor.cancel.scripts.OnClick(editor.cancel)

    local function TreeRow(name)
        for _, row in ipairs(body.treeRows) do if row:IsShown() and row.group == name then return row end end
        error("Missing group row: " .. name)
    end
    body.selected = "Child"; body.Refresh()
    body.parent.scripts.OnClick(body.parent)
    body.menu.rows[1].scripts.OnClick(body.menu.rows[1])
    assert(not Groups.Read().parents.Child, "The parent dropdown can move a category back to the root.")
    local source, target = TreeRow("Child"), TreeRow("Crafting")
    env.MouseIsOver = function(widget) return widget == body.treeScroll or widget == target end
    env.IsShiftKeyDown = function() return true end
    source.move.scripts.OnClick(source.move)
    target.scripts.OnClick(target)
    assert(UI.state.itemGroupConfig.parents.Child == "Crafting", "Click-to-place supports nesting under an existing mixed parent.")
    assert(not TreeRow("Child").fold:IsShown()
        and TreeRow("Child").text.points[2] > TreeRow("Crafting").text.points[2],
        "A nested leaf keeps a reserved folder-icon slot and indents beneath a custom parent.")
    source = TreeRow("Child")
    target = TreeRow("Crafting")
    env.IsShiftKeyDown = function() return false end
    source.move.scripts.OnClick(source.move)
    target.scripts.OnClick(target)
    local positions = {}
    for index, group in ipairs(Groups.Tree()) do positions[group.name] = index end
    assert(not UI.state.itemGroupConfig.parents.Child
        and positions.Child + 1 == positions.Crafting, "A normal drop moves a group before its target.")
    Groups.Move("Child", "Crafting", nil)
    local kind, cursorId = "item", 300
    env.GetCursorInfo = function() return kind, cursorId end
    env.ClearCursor = function() kind, cursorId = nil, nil end
    body.selected = "Keys"; body.Refresh()
    body.scripts.OnUpdate(body, 0.1)
    assert(body.plus:IsShown(), "Holding a real item must show the plus before hovering Items.")
    assert(body.plus.points[1] == "CENTER" and body.plus.points[2] == body.items
        and body.itemsTitle:GetParent() == body.editor and not body.rename:IsShown() and not body.delete:IsShown(),
        "The drop marker must be centered, the title above the grid, and built-in edit buttons hidden.")
    body.items.scripts.OnReceiveDrag(body.items)
    assert(UI.state.itemCategoryOverrides[300] == "Keys" and kind == nil and cursorId == nil,
        "A successful assignment must return the real item by clearing the cursor.")
    kind, cursorId = "item", 0
    body.items.scripts.OnReceiveDrag(body.items)
    assert(kind == "item" and cursorId == 0, "A failed assignment must leave the cursor untouched.")
    kind, cursorId = nil, nil
    body.scripts.OnUpdate(body, 0.1)
    assert(not body.plus:IsShown(), "Putting the item down must hide the drop affordance.")
    body.insert.scripts.OnClick(body.insert)
    assert(body.menu:IsShown())
    body.insert.scripts.OnClick(body.insert)
    assert(not body.menu:IsShown(), "Clicking an open Insert dropdown must close it.")
    body.insert.scripts.OnClick(body.insert)
    body.menu.rows[2].scripts.OnClick(body.menu.rows[2])
    local newFolder = env.AshoholicLiveDialog
    newFolder.box:SetText("Folder only"); newFolder.primary.scripts.OnClick(newFolder.primary)
    assert(body.selected == "Folder only" and Groups.IsFolder("Folder only"),
        "Insert must create and select a real parent-only folder.")
    assert(not body.itemsPanel:IsShown() and not body.rulePanel:IsShown(),
        "New parent folders have the simplified editor without Items or rules.")
    Groups.Delete("Folder only")
    source = TreeRow("Child"); target = TreeRow("Crafting")
    source.move.scripts.OnClick(source.move)
    target.scripts.OnEnter(target)
    assert(body.placement:IsShown() and body.indicator:IsShown())
    body.placement:Hide()
    assert(not body.moving and not body.indicator:IsShown() and not body.endPlacement:IsShown(),
        "Escape/hiding placement must release the ghost and insertion indicator.")
    local pooled = #objects
    for index = 1, 5 do body.Refresh() end
    assert(#objects == pooled, "Repeated refreshes must reuse editor frames and tooltip hooks.")

    body.import.scripts.OnClick(body.import)
    local dialog = assert(env.AshoholicLiveDialog)
    dialog.box:SetText(exported)
    dialog.primary.scripts.OnClick(dialog.primary)
    local review = assert(env.AshoholicItemGroupImport)
    assert(review:IsShown() and review.apply.disabled and review.rows[1]:IsShown(),
        "Import review must require conflict decisions.")
    local beforeCancel = Groups.Read()
    review.cancel.scripts.OnClick(review.cancel)
    assert(UI.SameTheme(beforeCancel, Groups.Read()), "Cancelling import review must not change settings.")
    body.import.scripts.OnClick(body.import)
    dialog.box:SetText(exported); dialog.primary.scripts.OnClick(dialog.primary)
    review.keep.scripts.OnClick(review.keep)
    assert(not review.apply.disabled and review.status:GetText():find("0 unresolved", 1, true))
    local choice
    for _, row in ipairs(review.rows) do if row:IsShown() and row.conflict then choice = row.choice; break end end
    choice.scripts.OnClick(choice)
    review.replace.scripts.OnClick(review.replace)
    assert(not review.apply.disabled, "Individual and bulk import choices must remain reversible.")
    review.apply.scripts.OnClick(review.apply)
    assert(not review:IsShown(), "A confirmed import must close its review.")

    local settingsFrame = UI.settingsFrame
    settingsFrame:SetSize(900, 600)
    body.Layout(body:GetWidth(), body:GetHeight())
    assert(body.itemsPanel:GetWidth() == body.editor:GetWidth()
        and body.insert:GetWidth() <= body.treeScroll:GetWidth() + UI.SCROLLBAR_WIDTH,
        "Both editor panels must fit the small Settings window.")
    for _, entry in ipairs({ { body.treeScroll, body.tree, body.treeAvailable },
        { body.editorScroll, body.editor, body.editorAvailable } }) do
        local scroll, child, available = unpack(entry)
        local gutter = child:GetHeight() > scroll:GetHeight() and 16 or 0
        assert(scroll:GetWidth() == available - gutter and child:GetWidth() == scroll:GetWidth(),
            "Each Item Groups panel must reserve a scrollbar lane only when needed.")
    end
    local nav = settingsFrame.navScroll
    local bottom = math.max(0, settingsFrame.navList:GetHeight() - nav:GetHeight())
    nav:SetVerticalScroll(bottom); settingsFrame.ClipNavigation()
    assert(settingsFrame.nav[UI.SECTIONS[#UI.SECTIONS].name].mouseEnabled,
        "The last Settings section must remain accessible by scrolling at minimum size.")
    UI.ToggleItemsWindow("inventory")
    local inventory = env.AshoholicInventoryFrame
    inventory.locationButtons.all.scripts.OnClick(inventory.locationButtons.all)
    UI.state.itemOneBag, UI.state.itemBagByBag = false, false
    inventory:Refresh()
    assert(inventory.manageGroups:IsShown(), "Categories view must link directly to the manager.")
    local headings = {}
    for _, heading in ipairs(inventory.categoryHeadings) do if heading:IsShown() then headings[heading.category] = heading end end
    assert(headings.Child.points[2] > headings.Crafting.points[2]
        and headings.Child:GetWidth() < headings.Crafting:GetWidth(), "Nested heading bars must be indented.")
    for _, object in ipairs(objects) do
        if object.parent == inventory.list and object:IsShown() and object.item and object.item.itemId == 100 then
            assert(object.points[2] == headings.Child.points[2], "Nested items must align with their heading.")
        end
    end
    local bagItems = hero.bags.containers[1].items
    for index = 1, 30 do
        local extra = UI.Clone(item)
        extra.itemId, extra.slot, extra.link, extra.name = 2000 + index, index + 2, "item:" .. (2000 + index), "Extra " .. index
        bagItems[#bagItems + 1] = extra
        UI.state.itemCategoryOverrides[extra.itemId] = "Child"
    end
    inventory:Refresh()
    local childHeading, firstY, wrapped = nil, nil, false
    for _, heading in ipairs(inventory.categoryHeadings) do
        if heading:IsShown() and heading.category == "Child" then childHeading = heading end
    end
    for _, object in ipairs(objects) do
        if object.parent == inventory.list and object:IsShown() and object.item
            and object.item.itemId >= 2001 and object.item.itemId <= 2030 then
            assert(object.points[2] >= childHeading.points[2]
                and object.points[2] + object:GetWidth() <= childHeading.points[2] + childHeading:GetWidth(),
                "Indented item grids must fit within their headings.")
            if firstY and firstY ~= object.points[3] then wrapped = true end
            firstY = firstY or object.points[3]
        end
    end
    assert(wrapped, "Indented item grids must wrap when the available width is exhausted.")
    for index = 1, 30 do
        table.remove(bagItems)
        UI.state.itemCategoryOverrides[2000 + index] = nil
    end
    inventory:Refresh()
    headings = {}
    for _, heading in ipairs(inventory.categoryHeadings) do if heading:IsShown() then headings[heading.category] = heading end end
    assert(UI.surfaces[inventory] == UI.BACKGROUND and UI.surfaces[inventory.minLevel],
        "The inventory window and item-level inputs must participate in theme repainting.")
    Groups.Create("Empty folder", true)
    Groups.Create("Empty child", false)
    Groups.Move("Empty child", "Empty folder", nil)
    for _, heading in ipairs(inventory.categoryHeadings) do
        assert(not heading:IsShown() or (heading.category ~= "Empty folder" and heading.category ~= "Empty child"),
            "Empty custom folders and their empty children must not be shown.")
    end
    Groups.Delete("Empty child")
    Groups.Delete("Empty folder")
    inventory:Refresh()
    headings = {}
    for _, heading in ipairs(inventory.categoryHeadings) do if heading:IsShown() then headings[heading.category] = heading end end
    headings.Crafting.scripts.OnClick(headings.Crafting, "LeftButton")
    local hidden = true
    for _, heading in ipairs(inventory.categoryHeadings) do if heading:IsShown() and heading.category == "Child" then hidden = false end end
    assert(hidden, "Collapsing a parent must hide its subgroup headings.")
    UI.state.itemCollapsedCategories.Crafting = nil
    inventory:Refresh()
    local function HasHeading(name)
        for _, heading in ipairs(inventory.categoryHeadings) do
            if heading:IsShown() and heading.category == name then return true end
        end
        return false
    end
    local function HasItem(id)
        for _, object in ipairs(objects) do
            if object.parent == inventory.list and object:IsShown() and object.item and object.item.itemId == id then return true end
        end
        return false
    end
    assert(HasItem(100) and HasHeading("Child"))
    TreeRow("Child").visibility.scripts.OnClick(TreeRow("Child").visibility)
    assert(not HasItem(100), "A hidden category must not leave a stale item icon.")
    assert(not HasHeading("Child"), "A hidden category must not leave a heading.")
    assert(TreeRow("Child").hiddenText:GetText() == "Hidden" and TreeRow("Child").visibility.slash:IsShown(),
        "A hidden category remains editable and visibly marked in Settings.")
    assert(UI.state.itemCategoryOverrides[100] == "Child" and hero.bags.containers[1].items[1].count == 5,
        "Hidden groups must not reassign items or mutate observations.")
    UI.state.itemOneBag = true; inventory:Refresh()
    assert(HasItem(100), "Category visibility must not affect One bag.")
    UI.state.itemOneBag, UI.state.itemBagByBag = false, true; inventory:Refresh()
    assert(HasItem(100), "Category visibility must not affect By bag.")
    inventory.searchAll.scripts.OnClick(inventory.searchAll)
    assert(inventory.searchMode and HasItem(100), "Category visibility must not affect Search All.")
    inventory.searchAll.scripts.OnClick(inventory.searchAll)
    UI.state.itemBagByBag = false; inventory:Refresh()
    Groups.ToggleHidden("Crafting")
    Groups.ToggleHidden("Child")
    assert(not HasHeading("Crafting") and not HasItem(100)
        and TreeRow("Child").hiddenText:GetText() == "Parent hidden" and not TreeRow("Child").visibility.slash:IsShown(),
        "An independently visible child stays hidden until its parent is shown.")
    Groups.ToggleHidden("Crafting")
    assert(HasItem(100) and HasHeading("Child"), "Showing a parent restores its visible descendants.")
    Groups.ToggleHidden("Child")
    UI.Profiles.store.saved.CategoryVisibility = UI.Profiles.Capture()
    Groups.ToggleHidden("Child")
    UI.Profiles.Use("CategoryVisibility")
    assert(Groups.IsInventoryHidden("Child"), "Visibility must survive switching profiles.")
    Groups.ToggleHidden("Child")
    Groups.Create("Visibility demo", false)
    Groups.ToggleHidden("Visibility demo")
    Groups.Rename("Visibility demo", "Visibility renamed")
    assert(UI.state.itemGroupConfig.hidden["Visibility renamed"] and not UI.state.itemGroupConfig.hidden["Visibility demo"])
    local visibilityPacket = Groups.DecodeImport(Groups.Export("Visibility renamed", "single"))
    assert(visibilityPacket.groups[1].hidden == true)
    Groups.Delete("Visibility renamed")
    assert(not UI.state.itemGroupConfig.hidden["Visibility renamed"], "Deleting a category must remove its visibility setting.")
    Groups.ApplyImport(visibilityPacket)
    assert(Groups.IsInventoryHidden("Visibility renamed"), "Group import must retain explicitly exported visibility.")
    local oldVisibilityPacket = UI.Clone(visibilityPacket); oldVisibilityPacket.groups[1].hidden = nil
    Groups.ApplyImport(oldVisibilityPacket, { groups = { ["Visibility renamed"] = { action = "replace" } }, items = {} })
    assert(Groups.IsInventoryHidden("Visibility renamed"), "Legacy imports must not silently clear local visibility.")
    local invalidVisibility = UI.Clone(visibilityPacket); invalidVisibility.groups[1].hidden = "yes"
    Reject(function() Groups.PlanImport(invalidVisibility) end)
    invalidVisibility = UI.Clone(UI.state); invalidVisibility.itemGroupConfig.hidden.Missing = true
    Reject(function() Groups.Read(invalidVisibility) end)
    Groups.Delete("Visibility renamed")
    body:Show()
    body.Hide(body)
    assert(not body.placement:IsShown() and not body.menu:IsShown() and not body.plus:IsShown(),
        "Leaving Settings must release every floating placement/drop state.")
    UI.Settings.ShowSection("Inventory")
    local settingsBody, counts = UI.Settings.bodies.Inventory, {}
    for _, object in ipairs(objects) do
        if object.parent == settingsBody and object.text then
            counts[object.text:GetText()] = object
        end
    end
    for _, setting in ipairs({ { "Ashoholic tooltip counts", "itemTooltipOwnership" },
        { "Game tooltip counts", "gameTooltipOwnership" } }) do
        local control, before = counts[setting[1]], UI.state[setting[2]]
        assert(control and settingsBody.SearchTarget(setting[1]), "Tooltip setting must be visible and searchable.")
        control.scripts.OnClick(control)
        assert(UI.state[setting[2]] ~= before, "Tooltip setting must change its existing shared preference.")
        control.scripts.OnClick(control)
    end
    print("Item group rules, hierarchy, profiles, preview, sharing and editor checks passed.")
    return
end
if arg[1] == "--alert-guidance" then
    local tabs = {}
    for _, object in ipairs(objects) do
        if object.title and object.badgeFrame then tabs[object.title] = object end
    end
    local function Tip(widget)
        widget.scripts.OnEnter(widget)
        local text = table.concat(env.GameTooltip.lines, "\n")
        widget.scripts.OnLeave(widget)
        return text
    end
    local function Row(name)
        for _, row in ipairs(env.AshoholicLiveRosterScroll.parent.rows) do
            if row.character and row.character.name == name then return row end
        end
        error("Missing roster row: " .. name)
    end
    for _, option in ipairs(UI.ALERT_OPTIONS) do UI.state.alerts[option.key] = true end
    UI.Refresh()
    assert(Tip(tabs.Activities):find("1 character can fill its Call Board cache.", 1, true))
    assert(not Tip(tabs.Activities):find("Check cache progress and finished activities.", 1, true))
    assert(not Tip(tabs.Progression):find("Check the account's Prestige section.", 1, true))

    env.time = function() return 1000000 end
    local hero, alt = roster[1].characters[1], roster[2].characters[1]
    hero.lastSeen = env.time() - UI.STALE_SECONDS
    alt.lastSeen = hero.lastSeen + 1
    UI.MarkModelDirty()
    UI.Refresh()
    assert(UI.badges.Roster == 1 and Row("Hero").seenAlert:IsShown()
        and not Row("Alt").seenAlert:IsShown(), "The marker must start at exactly seven days")
    local rosterTip = Tip(tabs.Roster)
    assert(rosterTip:find("Alerts:\n1 character's saved information", 1, true)
        and not rosterTip:find("Look for", 1, true),
        "Roster tooltips should use a plain Alerts heading without the Last seen guidance")
    assert(not Tip(Row("Hero").seenHit):find("Log in to this character to refresh.", 1, true))
    assert(Tip(Row("Hero").nameHit):find("at least 7 days old", 1, true)
        and not Tip(Row("Hero").nameHit):find("Log in to this character to refresh.", 1, true))
    assert(not Tip(tabs["Raids & Dungeons"]):find("Alerts", 1, true),
        "Raid reminders must still omit sidebar badges and alert explanations")

    alt.lastSeen = hero.lastSeen
    UI.MarkModelDirty()
    UI.state.sidebarCollapsed = true
    UI.Refresh()
    assert(UI.badges.Roster == 2 and Row("Alt").seenAlert:IsShown())
    assert(Tip(tabs.Roster):find("2 characters' saved information", 1, true),
        "Collapsed sidebar tooltips must explain all counted characters")
    Data.SetAccountVisible("two", false)
    UI.Refresh()
    assert(UI.badges.Roster == 1 and Tip(tabs.Roster):find("1 character's", 1, true),
        "Explanations must respect the same account filter as badges")
    Data.SetAccountVisible("two", true)
    UI.Refresh()

    UI.state.alertStyle = "silent"
    UI.TestAlert()
    UI.Refresh()
    assert(UI.badges.Roster == 3 and Tip(tabs.Roster):find("Test alert - clears after /reload.", 1, true))
    UI.state.alerts.stale = false
    UI.Refresh()
    local testOnly = Tip(tabs.Roster)
    assert(UI.badges.Roster == 1 and testOnly:find("Test alert", 1, true)
        and not testOnly:find("7 days", 1, true) and not Row("Hero").seenAlert:IsShown()
        and not Row("Hero").seenHit:IsShown(), "Disabled reminders must leave only the distinct test alert")
    UI.state.alerts.stale = true
    hero.lastSeen, alt.lastSeen = env.time(), nil
    UI.MarkModelDirty()
    UI.Refresh()
    assert(UI.badges.Roster == 1 and not Row("Hero").seenAlert:IsShown()
        and not Row("Alt").seenAlert:IsShown(), "Fresh or unknown observations must not retain pooled markers")

    UI.ShowSettings("Alerts")
    local body = UI.Settings.bodies.Alerts
    local headings = {}
    for _, object in ipairs(objects) do
        if object.parent == body and object.kind == "FontString" then
            headings[object:GetText()] = -object.points[3]
        end
    end
    for _, option in ipairs(UI.ALERT_OPTIONS) do
        local heading = addon.Locale.Text(string.lower(option.tab))
        local target = assert(body.SearchTarget(addon.Locale.Text(option.label)))
        local top = assert(headings[heading])
        assert(target.y > top)
        for _, otherTop in pairs(headings) do
            assert(otherTop <= top or otherTop > target.y, "Each toggle must remain below its own heading")
        end
    end
    local style, test = body.SearchTarget("Show alerts as"), body.SearchTarget("Send test alert")
    assert(style.y > body.SearchTarget(addon.Locale.Text(UI.ALERT_OPTIONS[4].label)).y
        and test.y > style.y and test.y + 52 <= body:GetHeight(),
        "Notification controls and test help must fit below the grouped toggles")
    print("Alert guidance checks passed.")
    return
end
if arg[1] == "--items-search" then
UI.ToggleItemsWindow("inventory")
local frame = assert(env.AshoholicInventoryFrame)
local function CycleChoice(button)
    button.scripts.OnClick(button)
    local menu = assert(frame.choiceMenu)
    local selected = 0
    for index, option in ipairs(menu.options) do
        if menu.rows[index] and menu.rows[index].text:GetText():sub(1, 2) == "* " then selected = index end
    end
    local nextIndex = selected % #menu.options + 1
    menu.rows[nextIndex].scripts.OnClick(menu.rows[nextIndex])
end
local function ClickChoice(button, value)
    if not frame.choiceMenu or not frame.choiceMenu:IsShown() or frame.choiceMenu.anchor ~= button then
        button.scripts.OnClick(button)
    end
    local menu = assert(frame.choiceMenu)
    for index, option in ipairs(menu.options) do
        if not option.heading and option.value == value then
            assert(menu.rows[index], "Choice must be visible in the menu.")
            menu.rows[index].scripts.OnClick(menu.rows[index])
            return
        end
    end
    error("Missing choice: " .. tostring(value))
end
local width, height = frame:GetWidth(), frame:GetHeight()
assert(#frame.resizeHandles == 4, "Inventory must offer four resize corners like the dashboard.")
for index, handle in ipairs(frame.resizeHandles) do
    handle.scripts.OnEnter(handle)
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Resize inventory", 1, true)
        and table.concat(env.GameTooltip.lines, "\n"):find("Right-click to reset size.", 1, true),
        "Each resize corner must explain dragging and size reset.")
    cursorX, cursorY, mouseDown = 300, 300, true
    handle.scripts.OnMouseDown(handle, "LeftButton")
    frame.scripts.OnUpdate(frame, 0.1)
    assert(frame:GetWidth() == width and frame:GetHeight() == height,
        "Pressing a resize corner without moving must not change the window size.")
    cursorX, cursorY = 320, 310
    frame.scripts.OnUpdate(frame, 0.1)
    local left, top = index == 1 or index == 3, index <= 2
    assert(frame:GetWidth() == width + (left and -20 or 20)
        and frame:GetHeight() == height + (top and 10 or -10),
        "Each resize corner must follow mouse movement from its original size.")
    assert(frame.points[1] == ({ "BOTTOMRIGHT", "BOTTOMLEFT", "TOPRIGHT", "TOPLEFT" })[index],
        "Resizing must keep the opposite corner anchored.")
    mouseDown = false
    handle.scripts.OnMouseUp(handle, "LeftButton")
    assert(itemGeometry.inventory.width == frame:GetWidth() and itemGeometry.inventory.height == frame:GetHeight(),
        "Releasing a resize corner must save the new dimensions.")
    frame:SetSize(width, height)
end
local corner = frame.resizeHandles[4]
cursorX, cursorY, mouseDown = 300, 300, true
corner.scripts.OnMouseDown(corner, "LeftButton")
cursorX, cursorY = -3000, 3000
frame.scripts.OnUpdate(frame, 0.1)
assert(frame:GetWidth() == 900 and frame:GetHeight() == 480,
    "Dragging a corner inward must respect the minimum Inventory size.")
mouseDown = false
frame.scripts.OnUpdate(frame, 0.1)
assert(itemGeometry.inventory.width == 900 and itemGeometry.inventory.height == 480,
    "A missed mouse-up must still stop resizing and save the result.")
frame:SetSize(width, height)
frame:SetScale(0.5)
cursorX, cursorY, mouseDown = 300, 300, true
corner.scripts.OnMouseDown(corner, "LeftButton")
cursorX, cursorY = 310, 295
frame.scripts.OnUpdate(frame, 0.1)
assert(frame:GetWidth() == width + 20 and frame:GetHeight() == height + 10,
    "Mouse deltas must account for the Inventory window's effective scale.")
mouseDown = false
corner.scripts.OnMouseUp(corner, "LeftButton")
frame:SetScale(1)
frame:SetSize(width, height)
frame:SetSize(width + 80, height + 40)
frame.resizeHandles[1].scripts.OnMouseDown(frame.resizeHandles[1], "RightButton")
assert(frame:GetWidth() == width and frame:GetHeight() == height, "Right-click must restore Inventory's default size.")
frame.maximizeButton.scripts.OnClick(frame.maximizeButton)
assert(frame.maximizeButton.IsMaximized() and frame:GetWidth() == env.UIParent:GetWidth() - 32,
    "Inventory maximize must use the viewport without scaling the text.")
for _, handle in ipairs(frame.resizeHandles) do
    assert(not handle.mouseEnabled, "Maximized windows must disable all resize corners.")
end
frame.maximizeButton.scripts.OnClick(frame.maximizeButton)
assert(frame:GetWidth() == width and frame:GetHeight() == height, "Restore must recover the normal dimensions.")
for _, handle in ipairs(frame.resizeHandles) do
    assert(handle.mouseEnabled, "Restoring must re-enable all resize corners.")
end
assert(frame.closeButton.text:GetText() == "X" and frame.closeButton.text:GetWidth() >= 11,
    "Close must have room for a visible X.")
assert(frame:GetWidth() > frame:GetHeight() and frame.resizable and frame.resizeHandle,
    "Inventory should open in a wide, resizable window.")
assert(frame.title:GetText() == "INVENTORY" and frame.characterLabel:GetText() == "Account one / Hero",
    "Inventory must display its title and character without the realm.")
assert(frame.equipmentButton.text:GetText() == "Equipment"
    and frame.equipmentButton.points[2] == frame.searchAll,
    "Equipment must be positioned immediately left of Search All.")
frame.equipmentButton.scripts.OnClick(frame.equipmentButton)
local openedEquipment = assert(env.AshoholicEquipmentFrame)
assert(openedEquipment:IsShown() and openedEquipment.selectedCharacter.guid == "hero-guid",
    "Opening Equipment from Inventory must select the displayed character.")
local originalClassCoords = env.CLASS_ICON_TCOORDS
env.CLASS_ICON_TCOORDS = { MAGE = { 0, 0.25, 0, 0.25 } }
openedEquipment:Refresh()
assert(openedEquipment.classIcon:IsShown() and openedEquipment.classIcon.texCoord[2] == 0.25
    and openedEquipment.classIcon.alpha < 1 and openedEquipment.classIcon.layer == "ARTWORK",
    "Equipment should show its faded class icon above the slot panel backdrop.")
env.CLASS_ICON_TCOORDS = {}
openedEquipment:Refresh()
assert(not openedEquipment.classIcon:IsShown(),
    "An unavailable class icon must not leave the previous character's icon visible.")
env.CLASS_ICON_TCOORDS = originalClassCoords
openedEquipment:Refresh()
frame.characterButton.scripts.OnClick(frame.characterButton)
openedEquipment.characterButton.scripts.OnClick(openedEquipment.characterButton)
local inventoryChoices, equipmentChoices = frame.choiceMenu, openedEquipment.choiceMenu
assert(inventoryChoices:IsShown() and equipmentChoices:IsShown()
    and openedEquipment.characterButton:GetWidth() == frame.characterButton:GetWidth(),
    "Equipment and Inventory must use the same character picker layout.")
assert(#inventoryChoices.options == #equipmentChoices.options)
local altIndex
for index, option in ipairs(inventoryChoices.options) do
    local other = equipmentChoices.options[index]
    assert(option.label == other.label and option.value == other.value and option.heading == other.heading,
        "Equipment and Inventory must group and order the same character choices.")
    if option.value == "two\031alt-guid" then altIndex = index end
end
assert(altIndex and equipmentChoices.rows[altIndex], "Equipment must list characters from other accounts.")
equipmentChoices.rows[altIndex].scripts.OnClick(equipmentChoices.rows[altIndex])
assert(not equipmentChoices:IsShown() and openedEquipment.selectedCharacter.guid == "alt-guid"
    and openedEquipment.characterLabel:GetText() == "Account two / Alt",
    "Selecting an Equipment character must use the same account/character label and close the picker.")
frame.characterButton.scripts.OnClick(frame.characterButton)
frame.equipmentButton.scripts.OnClick(frame.equipmentButton)
assert(openedEquipment:IsShown() and openedEquipment.selectedCharacter.guid == "hero-guid",
    "The Equipment button must bring an open window forward and select Inventory's character.")
openedEquipment:Hide()
frame.characterButton.scripts.OnClick(frame.characterButton)
assert(frame.choiceMenu:IsShown(), "A dropdown click must open its menu.")
for _, option in ipairs(frame.choiceMenu.options) do
    assert(not option.label:find("Realm", 1, true), "Character choices must not show realm names.")
end
frame.characterButton.scripts.OnClick(frame.characterButton)
assert(not frame.choiceMenu:IsShown(), "Clicking an open dropdown must close it.")
local originalScrollWidth = frame.scroll:GetWidth()
frame:SetSize(frame:GetWidth() + 100, frame:GetHeight())
assert(frame.scroll:GetWidth() > originalScrollWidth, "Resizing inventory must relayout the item viewport.")
local visibleStacks, visibleCount = 0, 0
for _, object in ipairs(objects) do
    if object.parent == frame.list and object.item and object.item.name == "Ash Shard" then
        visibleStacks = visibleStacks + 1
        visibleCount = visibleCount + object.item.count
    end
end
assert(visibleStacks == 1 and visibleCount == 8,
    "Compatible inventory stacks must become one icon with the combined count.")
local categoryHeading, craftingHeading
for _, heading in ipairs(frame.categoryHeadings) do
    if heading:IsShown() and heading.category == "Trade Goods" then categoryHeading = heading end
    if heading:IsShown() and heading.category == "Crafting (automatic)" then craftingHeading = heading end
end
assert(categoryHeading and craftingHeading and craftingHeading.text:GetText():find("Crafting  %(8%)"),
    "Parent headings must include their descendants' quantities.")
assert(categoryHeading.text.justifyV == "MIDDLE" and categoryHeading.text.points[1] == "LEFT",
    "Category heading text must be vertically centered.")
assert(categoryHeading.text:GetText():find("Trade Goods  %(8%)"),
    "Category headings should show the total stack count in that category.")
categoryHeading.scripts.OnClick(categoryHeading)
local collapsedStacks = 0
for _, object in ipairs(objects) do
    if object.parent == frame.list and object.item and object.item.name == "Ash Shard" then
        collapsedStacks = collapsedStacks + 1
    end
end
assert(collapsedStacks == 0 and UI.state.itemCollapsedCategories["Trade Goods"]
    and dashboard.state.itemCollapsedCategories["Trade Goods"],
    "Category headings should collapse and remember the choice in local settings.")
local categoryProfile = UI.Profiles.Capture()
assert(categoryProfile.options.itemCollapsedCategories["Trade Goods"],
    "Inventory category layout should be included in saved profiles.")
UI.Profiles.store.saved["Inventory layout"] = categoryProfile
UI.state.itemCollapsedCategories = {}
UI.Profiles.Use("Inventory layout")
assert(UI.state.itemCollapsedCategories["Trade Goods"],
    "Saved profiles should restore Inventory category layout.")
categoryHeading.scripts.OnClick(categoryHeading)
assert(not UI.state.itemCollapsedCategories["Trade Goods"],
    "Collapsed categories should expand when their heading is clicked again.")
CycleChoice(frame.layoutButton)
assert(frame.oneBag and UI.state.itemOneBag and dashboard.state.itemOneBag,
    "The one-bag layout choice should be remembered in local settings.")
CycleChoice(frame.layoutButton)
assert(frame.bagByBag and UI.state.itemBagByBag, "The third layout should show individual physical bags.")
local physicalStacks, emptySlots = 0, 0
for _, object in ipairs(objects) do
    if object.parent == frame.list and object:IsShown() then
        if object.item and object.item.itemId == 100 then physicalStacks = physicalStacks + 1 end
        if object.icon and object.icon.texture == "Interface\\PaperDoll\\UI-Backpack-EmptySlot" then
            emptySlots = emptySlots + 1
        end
    end
end
assert(physicalStacks == 2 and emptySlots == 0, "Physical bag layout must retain stacks without empty-slot icons.")
assert(frame.bagHeadings[1].text:GetText() == "1"
    and frame.bagHeadings[1].text.font[2] <= 12, "Bag rows must show compact free-slot counts.")
frame.bagHeadings[1].scripts.OnEnter(frame.bagHeadings[1])
assert(table.concat(env.GameTooltip.lines, "\n"):find("Backpack", 1, true)
    and table.concat(env.GameTooltip.lines, "\n"):find("1 free / 3 slots", 1, true),
    "Container hover must show its name and capacity.")
assert(frame.bagSections.bags.text:GetText():find("2 / 3 slots used", 1, true),
    "Carried-bag headers must count physical slots and exclude keyring capacity.")
roster[1].characters[1].bags.containers[1].freeSlots = -0
frame:Refresh()
assert(frame.bagHeadings[1].text:GetText() == "0"
    and not frame.bagHeadings[1].tipBody:find("-0", 1, true),
    "Full containers must show zero without its negative sign.")
roster[1].characters[1].bags.containers[1].freeSlots = nil
frame:Refresh()
assert(frame.bagHeadings[1].text:GetText() == "?" and frame.bagHeadings[1].tipBody:find("Free: unknown", 1, true),
    "Older snapshots must not invent free-slot counts.")
roster[1].characters[1].bags.containers[1].freeSlots = 1
roster[1].characters[1].bags.containers[2] = {
    bag = 1, slots = 2, freeSlots = 2, bagIcon = "observed-bag-icon", items = {},
}
roster[1].characters[1].bags.containers[3] = { bag = 3, slots = 0, freeSlots = 0, items = {} }
roster[1].characters[1].bags.containers[4] = { bag = 4, slots = 0, freeSlots = 0, items = {} }
frame:Refresh()
roster[1].characters[1].personalBank = { updatedAt = 88000, containers = {
    { bag = -1, slots = 2, freeSlots = 2, items = {} },
} }
roster[1].warbandItems = { updatedAt = 86000, containers = {
    { bag = 0, slots = 1, freeSlots = 1, items = {} },
} }
frame.locationButtons.all.scripts.OnClick(frame.locationButtons.all)
local expectedRows = { "Backpack", "Container 1", "Keyring", "Bank", "Extended Bank", "Warband Bank" }
for index, expected in ipairs(expectedRows) do
    assert(frame.bagHeadings[index].containerName:find(expected, 1, true), "All bags must keep the agreed location order.")
end
local sectionOrder = { "bags", "personalBank", "extendedBank", "warbandItems" }
local previousTop = -1
for _, key in ipairs(sectionOrder) do
    local section = assert(frame.bagSections[key])
    assert(section:IsShown() and section.scrollTop > previousTop,
        "Storage sections must appear expanded in the agreed order.")
    previousTop = section.scrollTop
end
assert(not frame.status:GetText():find("ago", 1, true),
    "By bag status must not concatenate every observation time.")
local expandedHeight = frame.bagContentHeight
frame.bagSections.bags.scripts.OnClick(frame.bagSections.bags)
assert(frame.collapsedBagSections.bags and frame.bagContentHeight < expandedHeight
    and frame.bagHeadings[1].containerName == "Bank",
    "Collapsing carried bags must hide their rows without hiding other sections.")
for _, object in ipairs(objects) do
    assert(not (object.parent == frame.list and object:IsShown() and object.item and object.item.itemId == 100),
        "Collapsed sections must hide their item buttons.")
end
frame.bagSections.bags.scripts.OnClick(frame.bagSections.bags)
assert(not frame.collapsedBagSections.bags and frame.bagContentHeight == expandedHeight,
    "Expanding must restore physical rows and their space.")
frame.locationButtons.bags.scripts.OnClick(frame.locationButtons.bags)
assert(frame.bagHeadings[2].icon.texture == "observed-bag-icon"
    and frame.bagHeadings[3].containerName == "Keyring" and not frame.bagHeadings[4]:IsShown()
    and not frame.locationButtons.keyring,
    "Bags must include the keyring row below carried containers without a top-level keyring button.")
UI.state.showKeyringItems = false
UI.RefreshItems()
assert(not frame.bagHeadings[3]:IsShown(), "The keyring visibility option must hide its physical row.")
UI.state.showKeyringItems = true
UI.RefreshItems()
roster[1].characters[1].bags.containers[2] = nil
roster[1].characters[1].bags.containers[3], roster[1].characters[1].bags.containers[4] = nil, nil
roster[1].characters[1].personalBank, roster[1].warbandItems = nil, nil
CycleChoice(frame.layoutButton)
local hero = roster[1].characters[1]
local originalBags, originalExtended = hero.bags, hero.extendedBank
hero.bags = UI.Clone(originalBags)
hero.bags.containers[1].slots = 5
for slot = 3, 4 do
    table.insert(hero.bags.containers[1].items, {
        slot = slot, itemId = 801, link = "item:801:" .. slot, count = 1,
        maxStack = 1, name = "Different armor variants", itemType = "Armor",
    })
end
local function ObservedStack(slot, count, link)
    return { slot = slot, itemId = 100, link = link, count = count,
        variantComplete = false, name = "Ash Shard", itemType = "Trade Goods" }
end
hero.personalBank = { updatedAt = 88000, containers = {
    { bag = -1, slots = 1, freeSlots = 0, items = { ObservedStack(1, 11, "item:100") } },
} }
hero.extendedBank = { updatedAt = 87000, containers = {
    { bag = 0, slots = 2, freeSlots = 0, items = {
        ObservedStack(1, 4, "item:100:0"), ObservedStack(2, 6, "item:100:0"),
    } },
} }
roster[1].warbandItems = { updatedAt = 86000, containers = {
    { bag = 0, slots = 2, freeSlots = 0, items = {
        ObservedStack(1, 7, "item:100:0"), ObservedStack(2, 2, "item:100:0"),
    } },
} }
frame.locationButtons.all.scripts.OnClick(frame.locationButtons.all)
local function CheckCombinedCounts()
    local totals, rows = {}, {}
    for _, object in ipairs(objects) do
        if object.parent == frame.list and object:IsShown() and object.item then
            local id = object.item.itemId
            assert(not totals[id], "Each item ID must appear only once in combined inventory layouts.")
            totals[id], rows[id] = object.item.count, object
        end
    end
    assert(totals[100] == 38 and totals[801] == 2,
        "Combined counts must include all bank types and non-stackable items.")
    assert(#rows[100].item.sources == 7 and rows[100].item.variantComplete == false
        and rows[801].item.variantComplete == false,
        "Combined totals must retain source observations without claiming exact variants.")
    assert(rows[100].item.sources[1].item.count == 5,
        "Source item quantities must not change when the displayed total changes.")
    local ownershipEnabled = UI.state.itemTooltipOwnership
    UI.state.itemTooltipOwnership = false
    rows[801].scripts.OnEnter(rows[801])
    assert(env.GameTooltip.itemLink == "item:801", "Mixed variants must use a base-item tooltip.")
    UI.state.itemTooltipOwnership = ownershipEnabled
    for location, expected in pairs({ extendedBank = 10, warbandItems = 9 }) do
        frame.locationButtons[location].scripts.OnClick(frame.locationButtons[location])
        local count, total = 0, 0
        for _, object in ipairs(objects) do
            if object.parent == frame.list and object:IsShown() and object.item and object.item.itemId == 100 then
                count, total = count + 1, total + object.item.count
            end
        end
        assert(count == 1 and total == expected,
            "Each individual companion-bank view must combine its item-ID quantities too.")
    end
    frame.locationButtons.all.scripts.OnClick(frame.locationButtons.all)
end
CheckCombinedCounts()
CycleChoice(frame.layoutButton)
CheckCombinedCounts()
CycleChoice(frame.layoutButton)
local physicalCount = 0
for _, object in ipairs(objects) do
    if object.parent == frame.list and object:IsShown() and object.item and object.item.itemId == 100 then
        physicalCount = physicalCount + 1
    end
end
assert(physicalCount == 7, "By bag must retain all seven physical stacks across storage locations.")
assert(originalBags.containers[1].items[1].count == 5
    and hero.personalBank.containers[1].items[1].count == 11, "UI totals must not mutate saved observations.")
hero.bags, hero.extendedBank, hero.personalBank, roster[1].warbandItems = originalBags, originalExtended, nil, nil
CycleChoice(frame.layoutButton)
frame.locationButtons.all.scripts.OnClick(frame.locationButtons.all)
local foundKeys
for _, heading in ipairs(frame.categoryHeadings) do
    if heading:IsShown() and heading.category == "Keys" then foundKeys = true end
end
assert(foundKeys,
    "A consumable stored in the keyring must use the Keys category.")
frame.locationButtons.bags.scripts.OnClick(frame.locationButtons.bags)
local bagItems = roster[1].characters[1].bags.containers[1].items
bagItems[#bagItems + 1] = {
    slot = 3, itemId = 555, link = "item:555", name = "Portable Bag",
    count = 1, maxStack = 1, quality = 2, itemType = "Container",
}
frame:Refresh()
local foundBagsCategory
for _, heading in ipairs(frame.categoryHeadings) do
    if heading:IsShown() and heading.category == "Bags" then foundBagsCategory = true end
end
assert(foundBagsCategory, "Known Container items must not be classified as unresolved.")
bagItems[#bagItems] = nil
frame:Refresh()
UI.state.itemCustomGroups["Favorites"] = true
frame:Refresh()
local group
for _, heading in ipairs(frame.categoryHeadings) do
    if heading:IsShown() and heading.category == "Favorites" then group = heading end
end
assert(not group, "An empty custom group must not appear in Inventory.")
bagItems[#bagItems + 1] = {
    slot = 3, itemId = 555, link = "item:555", name = "Portable Bag",
    count = 1, maxStack = 1, quality = 2, itemType = "Container",
}
UI.state.itemCategoryOverrides[555] = "Favorites"
frame:Refresh()
for _, heading in ipairs(frame.categoryHeadings) do
    if heading:IsShown() and heading.category == "Favorites" then group = heading end
end
assert(group, "A custom group with items must remain available as a drop target.")
local savedIcon
for _, object in ipairs(objects) do
    if object.parent == frame.list and object.item and object.item.itemId == 100 then savedIcon = object end
end
assert(savedIcon and not savedIcon.iconFrame and savedIcon.iconHighlight,
    "Saved icons must retain their highlight without an inner quickslot overlay.")
env.MouseIsOver = function(heading) return heading == group or heading == frame.scroll end
mouseDown = true
savedIcon.scripts.OnDragStart(savedIcon)
local dragPreview
for _, object in ipairs(objects) do
    if object.parent == env.UIParent and object.icon and object.icon.texture == "item-icon"
        and object.scripts.OnUpdate and object:IsShown() then dragPreview = object end
end
assert(dragPreview, "A saved-icon drag must show a visible drag preview.")
mouseDown = false
dragPreview.scripts.OnUpdate(dragPreview)
assert(not dragPreview:IsShown() and UI.state.itemCategoryOverrides[100] == "Favorites",
    "Releasing a saved-icon drag must assign the item ID.")
UI.state.itemCategoryOverrides[100] = nil
frame:Refresh()
for _, heading in ipairs(frame.categoryHeadings) do
    if heading:IsShown() and heading.category == "Favorites" then group = heading end
end
local cursorKind, cursorItem = "item", 100
env.GetCursorInfo = function() return cursorKind, cursorItem end
group.scripts.OnClick(group, "LeftButton")
assert(cursorKind == "item" and cursorItem == 100 and UI.state.itemCategoryOverrides[100] == "Favorites",
    "Clicking a group with a game-cursor item must assign it without changing the cursor.")
UI.state.itemCategoryOverrides[100] = nil
frame:Refresh()
for _, heading in ipairs(frame.categoryHeadings) do
    if heading:IsShown() and heading.category == "Favorites" then group = heading end
end
group.scripts.OnReceiveDrag(group)
assert(cursorKind == "item" and cursorItem == 100 and UI.state.itemCategoryOverrides[100] == "Favorites",
    "A game-cursor drop must assign the item without modifying the cursor.")
assert(UI.Profiles.Capture().options.itemCategoryOverrides[100] == "Favorites",
    "Item category overrides must belong to local profiles.")
for _, heading in ipairs(frame.categoryHeadings) do
    if heading:IsShown() and heading.category == "Favorites" then group = heading end
end
group.scripts.OnClick(group, "RightButton")
local dialog = assert(env.AshoholicLiveDialog)
dialog.box:SetText("Keepsakes")
dialog.primary.scripts.OnClick(dialog.primary)
assert(UI.state.itemCustomGroups.Keepsakes and UI.state.itemCategoryOverrides[100] == "Keepsakes",
    "Renaming a group must preserve its item overrides.")
for _, object in ipairs(objects) do
    if object.parent == frame.list and object.item and object.item.itemId == 100 then savedIcon = object end
end
savedIcon.scripts.OnClick(savedIcon, "RightButton")
dialog.primary.scripts.OnClick(dialog.primary)
assert(UI.state.itemCategoryOverrides[100] == nil, "Resetting an item must restore its automatic category.")
for _, heading in ipairs(frame.categoryHeadings) do
    if heading:IsShown() and heading.category == "Keepsakes" then group = heading end
end
group.scripts.OnClick(group, "RightButton")
dialog.box:SetText("DELETE")
dialog.primary.scripts.OnClick(dialog.primary)
dialog.primary.scripts.OnClick(dialog.primary)
assert(not UI.state.itemCustomGroups.Keepsakes, "Deleting a group must remove its definition.")
bagItems[#bagItems] = nil
CycleChoice(frame.equipmentCategoriesButton)
assert(UI.state.combineEquipmentCategories and dashboard.state.combineEquipmentCategories,
    "The combined Equipment category option should be remembered.")
CycleChoice(frame.equipmentCategoriesButton)
    roster[1].characters[#roster[1].characters + 1] = {
        name = "Other", realm = "Realm", guid = "other-guid",
    }
    roster[1].warbandItems = { updatedAt = 86000, containers = {
        { bag = 0, slots = 1, freeSlots = 0, items = {
            { slot = 1, itemId = 400, link = "item:400", name = "Shared material",
                count = 6, maxStack = 20, quality = 2, itemType = "Trade Goods" },
        } },
    } }
    roster[#roster + 1] = {
        id = "empty-account", name = "Empty account", characters = {},
        warbandItems = UI.Clone(roster[1].warbandItems),
    }
    UI.ToggleItemsWindow("search")
frame = assert(env.AshoholicInventoryFrame)
    for _, button in ipairs(frame.classButtons) do
        assert(button:GetWidth() <= frame.classScroll:GetWidth()
            and button.text:GetWidth() <= button:GetWidth() - 18,
            "Search class buttons and labels must fit their scroll viewport.")
    end
    UI.state.showKeyringItems = false
    UI.RefreshItems()
    for _, object in ipairs(objects) do
        assert(not (object.parent == frame.list and object.item and object.item.locationKey == "keyring"),
            "Keyring visibility must also filter Search All.")
    end
    UI.state.showKeyringItems = true
    UI.RefreshItems()
    assert(frame.queryLabel:IsShown() and frame.queryLabel:GetText() == "Name:",
        "Search must clearly label the auction-style name field.")
    assert(frame.title:GetText() == "SEARCH ALL" and frame.searchAll.text:GetText() == "Inventory",
        "Search must identify its view and offer an Inventory button.")
    assert(frame.equipmentButton:IsShown() and frame.equipmentButton.points[2] == frame.searchAll,
        "Search must keep Equipment next to its Inventory button.")
    frame.equipmentButton.scripts.OnClick(frame.equipmentButton)
    assert(openedEquipment:IsShown() and frame.searchMode,
        "Opening Equipment from Search must preserve the Search view.")
    openedEquipment:Hide()
    local originalCharacters = #roster[1].characters
    for index = 1, 12 do
        roster[1].characters[#roster[1].characters + 1] = {
            name = string.format("Scroll test %02d", index), realm = "Realm", guid = "scroll-" .. index,
        }
    end
    openedEquipment:Show()
    openedEquipment.characterButton.scripts.OnClick(openedEquipment.characterButton)
    local equipmentMenu = openedEquipment.choiceMenu
    assert(equipmentMenu:IsShown() and equipmentMenu.slider:IsShown(),
        "Long Equipment character lists must show the shared scrollbar.")
    equipmentMenu.rows[1].scripts.OnMouseWheel(equipmentMenu.rows[1], -1)
    assert(equipmentMenu.offset == 3 and equipmentMenu.slider:GetValue() == 3,
        "Equipment character scrolling must update its scrollbar and choices.")
    equipmentMenu.slider:SetValue(100)
    local equipmentMaximum = #equipmentMenu.options - 10
    openedEquipment:Refresh()
    assert(equipmentMenu:IsShown() and equipmentMenu.offset == equipmentMaximum,
        "Refreshing Equipment must not close or reset its open character menu.")
    frame:Refresh()
    frame.characterButton.scripts.OnClick(frame.characterButton)
    local characterMenu = frame.choiceMenu
    assert(characterMenu:IsShown() and characterMenu.slider:IsShown(),
        "Long character lists must show a scrollbar.")
    characterMenu.rows[1].scripts.OnMouseWheel(characterMenu.rows[1], -1)
    assert(characterMenu.offset == 3 and characterMenu.slider:GetValue() == 3,
        "Mouse-wheel scrolling must move the scrollbar and visible choices together.")
    characterMenu.slider:SetValue(100)
    local maximum = #characterMenu.options - 10
    assert(characterMenu.offset == maximum
        and characterMenu.rows[10].text:GetText():find(characterMenu.options[#characterMenu.options].label, 1, true),
        "Dragging the scrollbar must reach the final character.")
    frame:Refresh()
    assert(characterMenu:IsShown() and characterMenu.offset == maximum,
        "Inventory refreshes must not close or reset an open character dropdown.")
    local lastRow = characterMenu.rows[10]
    lastRow.scripts.OnClick(lastRow)
    assert(characterMenu:IsShown() and characterMenu.offset == maximum
        and lastRow.text:GetText():sub(1, 3) == "[ ]",
        "Selecting a scrolled character must update the checkbox and keep the dropdown open.")
    lastRow.scripts.OnClick(lastRow)
    assert(frame.characterLabel:GetText() == "Characters: All",
        "Selecting the character again must restore the full selection.")
    while #roster[1].characters > originalCharacters do table.remove(roster[1].characters) end
    openedEquipment:Refresh()
    assert(equipmentMenu:IsShown() and equipmentMenu.offset == 0 and not equipmentMenu.slider:IsShown(),
        "Equipment must update and clamp an open menu when characters disappear.")
    openedEquipment:Hide()
    assert(not equipmentMenu:IsShown(), "Closing Equipment must close its character menu.")
    frame:Refresh()
    assert(characterMenu:IsShown() and characterMenu.offset == 0 and not characterMenu.slider:IsShown(),
        "A refreshed shorter roster must clamp the position and hide the scrollbar.")
    frame.characterButton.scripts.OnClick(frame.characterButton)
    for _, button in ipairs({ frame.filterButtons.location, frame.filterButtons.quality,
        frame.filterButtons.slot, frame.resultModeButton }) do
        button.scripts.OnClick(button)
        local menu = assert(frame.choiceMenu)
        frame:Refresh()
        assert(menu:IsShown() and menu.anchor == button,
            "A Search All refresh must not close an open filter.")
        button.scripts.OnClick(button)
    end
    assert(frame.clearFilters:GetHeight() == frame.filterButtons.location:GetHeight()
        and frame.clearFilters.points[3] == frame.filterButtons.location.points[3],
        "Clear filters must align with the adjacent filter buttons.")
    assert(frame.status:GetText():find("3 details unresolved", 1, true),
        "Search status should summarize unresolved item metadata: " .. tostring(frame.status:GetText()))
    local unresolvedLinks = {}
    for _, link in ipairs(frame.unresolvedLinks) do unresolvedLinks[link] = true end
    assert(unresolvedLinks["item:300"] and unresolvedLinks["item:300:1"],
        "Combined search rows must retain every unresolved source link for detail loading.")
    local function SearchRows()
        local rows = {}
        local list = frame.scroll:GetScrollChild()
        for _, object in ipairs(objects) do
            if object.parent == list and object.item then rows[#rows + 1] = object end
        end
        return rows
    end
    local rows = SearchRows()
    assert(#rows == 6, "Search must include gear and each account bank once, including accounts without characters.")
    ClickChoice(frame.characterButton, "all")
    assert(#SearchRows() == 0 and frame.status:GetText() == "Select at least one character to search.",
        "All characters must clear the full selection and explain the empty results.")
    ClickChoice(frame.characterButton, "all")
    assert(#SearchRows() == 6, "All characters must restore every character and account-only bank.")
    ClickChoice(frame.filterButtons.location, "all")
    assert(#SearchRows() == 0 and frame.status:GetText() == "Select at least one location to search.",
        "All locations must clear the full selection and explain the empty results.")
    ClickChoice(frame.filterButtons.location, "all")
    assert(#SearchRows() == 6, "All locations must restore every location.")
    assert(frame.characterButton.dropdownArrow and frame.filterButtons.location.dropdownArrow
        and frame.layoutButton.dropdownArrow and frame.resultModeButton.dropdownArrow,
        "Inventory dropdowns must use the shared disclosure marker.")
    assert(not frame.filterButtons.realm and not frame.filterButtons.accountId
        and not frame.filterButtons.characterGuid and not frame.previous and not frame.next,
        "Search must not retain the old selectors or character step buttons.")
    assert(frame.settingsButton and frame.searchAll.points[2] == frame.settingsButton,
        "Settings and current-location controls must share the title bar.")
    for _, box in ipairs({ frame.query, frame.minLevel, frame.maxLevel }) do
        local previous = box:GetText()
        box:SetText("12")
        box:SetFocus()
        box.scripts.OnEscapePressed(box)
        assert(not box:HasFocus() and box:GetText() == "12",
            "Escape must leave Search All input unchanged and release focus.")
        box:SetText(previous)
    end
    frame.query:SetFocus()
    frame.query.scripts.OnTabPressed(frame.query)
    assert(frame.minLevel:HasFocus() and not frame.query:HasFocus(), "Tab must focus minimum item level.")
    frame.minLevel.scripts.OnTabPressed(frame.minLevel)
    assert(frame.maxLevel:HasFocus(), "Tab must focus maximum item level.")
    env.IsShiftKeyDown = function() return true end
    frame.maxLevel.scripts.OnTabPressed(frame.maxLevel)
    assert(frame.minLevel:HasFocus(), "Shift+Tab must reverse the focus order.")
    env.IsShiftKeyDown = function() return false end
    ClickChoice(frame.characterButton, "one\031other-guid")
    rows = SearchRows()
    for _, row in ipairs(rows) do
        assert(row.item.accountId == "one" and row.item.characterGuid ~= "other-guid",
            "Selecting a character subset must include its account bank once, not unrelated accounts.")
    end
    ClickChoice(frame.characterButton, "one\031hero-guid")
    ClickChoice(frame.characterButton, "two\031alt-guid")
    assert(#SearchRows() == 0 and frame.characterLabel:GetText() == "Characters: 0 selected",
        "An empty character selection must show no results.")
    ClickChoice(frame.characterButton, "all")
    assert(#SearchRows() == 6, "All characters must restore account-only banks.")
    roster[2].warbandItems = UI.Clone(roster[1].warbandItems)
    roster[2].characters[1].bags = UI.Clone(roster[1].characters[1].bags)
    roster[2].characters[1].guid = "hero-guid"
    frame:Refresh()
    local bagAccounts = {}
    for _, row in ipairs(SearchRows()) do
        if row.item.itemId == 100 and row.item.locationKey == "bags" then
            bagAccounts[row.item.accountId] = row.item.count
        end
    end
    assert(bagAccounts.one == 8 and bagAccounts.two == 8,
        "Search must not merge equal character GUIDs from separate accounts.")
    roster[2].characters[1].guid = "alt-guid"
    frame:Refresh()
    ClickChoice(frame.characterButton, "one\031other-guid")
    local accounts, banks = {}, {}
    for _, row in ipairs(SearchRows()) do
        accounts[row.item.accountId] = true
        if row.item.locationKey == "warbandItems" then
            banks[row.item.accountId] = (banks[row.item.accountId] or 0) + 1
        end
    end
    assert(accounts.one and accounts.two and not accounts["empty-account"]
        and banks.one == 1 and banks.two == 1,
        "A multi-account selection must include each selected account bank exactly once.")
    ClickChoice(frame.filterButtons.location, "bags")
    ClickChoice(frame.filterButtons.location, "gear")
    for _, row in ipairs(SearchRows()) do
        assert(row.item.locationKey ~= "bags" and row.item.locationKey ~= "gear",
            "The location checklist must combine exclusions.")
    end
    frame.clearFilters.scripts.OnClick(frame.clearFilters)
    assert(frame.characterLabel:GetText() == "Characters: All"
        and frame.filterButtons.location.text:GetText() == "Location: All",
        "Clear filters must restore all characters and locations.")
    roster[2].warbandItems, roster[2].characters[1].bags = nil, nil
    frame:Refresh()
    visible["empty-account"] = false
    frame:Refresh()
    for _, row in ipairs(SearchRows()) do
        assert(row.item.accountId ~= "empty-account", "Hidden accounts must not appear in item search.")
    end
    visible["empty-account"] = nil
    frame:Refresh()
    rows = SearchRows()
    frame.classButtons[2].scripts.OnClick(frame.classButtons[2])
    assert(frame.classButtons[2].text:GetText() == "[-] Armor"
        and frame.classButtons[3].text:GetText() == "Cloth"
        and frame.classButtons[3].text.points[4] == 26
        and frame.classButtons[3].text.justifyV == "MIDDLE",
        "Expanded classes must have disclosure markers and distinctly indented children.")
    frame.classButtons[3].scripts.OnEnter(frame.classButtons[3])
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Item class: Armor", 1, true),
        "Subclass hover must show its full name and parent class.")
    rows = SearchRows()
    local armor, unresolved = 0, 0
    for _, row in ipairs(rows) do
        if row.item.searchUnresolved then unresolved = unresolved + 1
        elseif row.item.locationKey == "gear" then armor = armor + 1 end
    end
    assert(armor == 1 and unresolved == 1 and frame.unresolvedHeading:IsShown(),
        "Class filters must retain unknown classes in a separate unresolved group.")
    local plate = UI.Clone(roster[1].characters[1].gear.slots[1])
    plate.slot, plate.itemId, plate.itemSubType, plate.link = 2, 901, "Plate", "item:901"
    table.insert(roster[1].characters[1].gear.slots, plate)
    frame:Refresh()
    frame.classButtons[3].scripts.OnClick(frame.classButtons[3])
    env.IsControlKeyDown = function() return true end
    frame.classButtons[4].scripts.OnClick(frame.classButtons[4])
    local cloth, plateFound, trade = false, false, false
    for _, row in ipairs(SearchRows()) do
        if row.item.itemType == "Armor" and row.item.itemSubType == "Cloth" then cloth = true end
        if row.item.itemType == "Armor" and row.item.itemSubType == "Plate" then plateFound = true end
        if row.item.itemType == "Trade Goods" then trade = true end
    end
    assert(cloth and plateFound and not trade,
        "Ctrl-click must combine subclasses without including unrelated known classes.")
    local tradeButton
    for _, button in ipairs(frame.classButtons) do
        if button:IsShown() and button.text:GetText():find("Trade Goods", 1, true) then tradeButton = button end
    end
    assert(tradeButton)
    tradeButton.scripts.OnClick(tradeButton)
    trade = false
    for _, row in ipairs(SearchRows()) do if row.item.itemType == "Trade Goods" then trade = true end end
    assert(trade, "Ctrl-click must also combine different parent classes.")
    env.IsControlKeyDown = function() return false end
    frame.classButtons[3].scripts.OnClick(frame.classButtons[3])
    for _, row in ipairs(SearchRows()) do
        assert(row.item.itemType ~= "Trade Goods" and row.item.itemSubType ~= "Plate",
            "A normal click must replace all other class selections.")
    end
    env.IsControlKeyDown = function() return true end
    frame.classButtons[3].scripts.OnClick(frame.classButtons[3])
    env.IsControlKeyDown = function() return false end
    assert(#SearchRows() == 0 and frame.status:GetText() == "Select at least one item class to search.",
        "Ctrl-clicking the final class off must show the empty selection prompt.")
    table.remove(roster[1].characters[1].gear.slots)
    frame.classButtons[1].scripts.OnClick(frame.classButtons[1])
    frame.minLevel:SetText("50")
    frame.minLevel.scripts.OnTextChanged(frame.minLevel)
    rows = SearchRows()
    local foundGear, foundBag, foundUnknown = false, false, false
    for _, row in ipairs(rows) do
        if row.item.locationKey == "gear" then foundGear = true end
        if row.item.locationKey == "bags" then foundBag = true end
        if row.item.searchUnresolved then foundUnknown = true end
    end
    assert(foundGear and not foundBag and foundUnknown,
        "Item-level filters must use item level and retain unknown item levels.")
    frame.maxLevel:SetText("70")
    frame.maxLevel.scripts.OnTextChanged(frame.maxLevel)
    for _, row in ipairs(SearchRows()) do
        assert(row.item.itemLevel == nil or row.item.itemLevel <= 70,
            "Maximum item level must exclude higher-level items.")
    end
    assert(frame.levelLabel:GetText() == "Item level:", "The level range must be labeled as item level.")
    CycleChoice(frame.resultModeButton)
    assert(frame.resultModeButton.text:GetText() == "Sort: Character"
        and frame.resultModeButton:GetWidth() >= 150,
        "The sort dropdown must show the selected order without opening it.")
    frame.clearFilters.scripts.OnClick(frame.clearFilters)
    for _ = 1, 3 do CycleChoice(frame.filterButtons.quality) end
    rows = SearchRows()
    for _, row in ipairs(rows) do
        assert(row.item.quality == nil and row.item.searchUnresolved or row.item.quality >= 2,
            "The quality filter must be a minimum and preserve unknown quality separately.")
    end
    frame.clearFilters.scripts.OnClick(frame.clearFilters)
    rows = SearchRows()
    UI.state.gameTooltipOwnership = true
    env.GameTooltip.scripts.OnTooltipCleared(env.GameTooltip)
    env.GameTooltip.lines = {}
    env.GameTooltip.itemLink = "item:100"
    env.GameTooltip.scripts.OnTooltipSetItem(env.GameTooltip)
    local tooltipCount = #env.GameTooltip.lines
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Observed total: 9", 1, true),
        "Ownership must combine bags and equipped gear for the character.")
    assert(not table.concat(env.GameTooltip.lines, "\n"):find("Saved observations may", 1, true),
        "Ownership totals must not add the removed coverage sentence.")
    env.GameTooltip.scripts.OnTooltipSetItem(env.GameTooltip)
    assert(#env.GameTooltip.lines == tooltipCount, "Repeated tooltip events must not duplicate ownership lines.")
    env.ItemRefTooltip.itemLink = "item:100"
    env.ItemRefTooltip.scripts.OnTooltipSetItem(env.ItemRefTooltip)
    assert(table.concat(env.ItemRefTooltip.lines, "\n"):find("Observed total: 9", 1, true),
        "Game-wide ownership must also work on standard linked-item tooltips.")
    local link = "|cffffffff|Hitem:100:0:0:0:0:0:0:0:80|h[Ash Shard]|h|r"
    local itemRow
    for _, row in ipairs(rows) do
        if row.item.itemId == 100 and row.item.locationKey == "bags" then itemRow = row end
    end
    itemRow.item.link = link
    UI.state.itemTooltipOwnership = false
    itemRow.scripts.OnEnter(itemRow)
    assert(not table.concat(env.GameTooltip.lines, "\n"):find("Observed total:", 1, true),
        "Game-wide ownership must not override the independent Ashoholic tooltip setting.")
    UI.state.itemTooltipOwnership, UI.state.gameTooltipOwnership = true, false
    itemRow.scripts.OnEnter(itemRow)
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Observed total: 9", 1, true),
        "Ashoholic ownership must work independently of the game-wide setting.")
    local linked, dressed
    env.IsShiftKeyDown = function() return true end
    env.ChatEdit_InsertLink = function(value) linked = value; return true end
    itemRow.scripts.OnClick(itemRow, "LeftButton")
    assert(linked == link, "Shift-click must insert the complete saved item link.")
    env.IsShiftKeyDown = function() return false end
    env.IsControlKeyDown = function() return true end
    env.DressUpItemLink = function(value) dressed = value end
    itemRow.scripts.OnClick(itemRow, "LeftButton")
    assert(dressed == link, "Control-click must preview the complete saved item link.")
    env.IsControlKeyDown = function() return false end
    local bankRow
    for _, row in ipairs(rows) do
        if row.item.locationKey == "warbandItems" and row.item.accountId == "one" then bankRow = row end
        if row.item.accountId == "empty-account" then
            assert(not row.openButton:IsShown(), "A bank without a saved character cannot navigate to a character.")
        end
    end
    assert(bankRow and bankRow.item.characterName == "Account-wide" and bankRow.item.count == 6,
        "Shared-bank search results must be labeled as account-wide.")
    table.remove(roster)
    bankRow.openButton.scripts.OnClick(bankRow.openButton)
    assert(frame.status:GetText():find("slots used", 1, true))
    ClickChoice(frame.characterButton, "one\031other-guid")
    assert(frame.status:GetText():find("slots used", 1, true),
        "Another character on the account must see the same shared bank.")
    frame.searchAll.scripts.OnClick(frame.searchAll)
    ClickChoice(frame.characterButton, "one\031other-guid")
    ClickChoice(frame.characterButton, "two\031alt-guid")
    for _, location in ipairs({ "keyring", "personalBank", "extendedBank", "gear", "warbandItems" }) do
        ClickChoice(frame.filterButtons.location, location)
    end
    rows = SearchRows()
    assert(#rows == 1 and rows[1].item.locationKey == "bags" and rows[1].item.count == 8,
        "Search should filter by location and combine compatible bag stacks.")
    rows[1].scripts.OnClick(rows[1])
    assert(rows[1].detailLabel and rows[1].detailLabel:IsShown(),
        "Search results should expand to show saved item details.")
    rows[1].openButton.scripts.OnClick(rows[1].openButton)
    assert(not frame.searchMode and frame.returnToSearch
        and frame.searchAll.text:GetText() == "Back to results",
        "Opening a location should preserve a route back to search results.")
    frame.searchAll.scripts.OnClick(frame.searchAll)
    assert(frame.searchMode, "Search results should be restorable after opening a location.")
    for _, row in ipairs(SearchRows()) do
        assert(not row.detailLabel or not row.detailLabel:IsShown(),
            "Opening a location must collapse expanded search details.")
    end
    assert(frame.filterButtons.location.text:GetText() == "Location: Bags",
        "Returning from a result must preserve the location selection.")
    assert(frame.characterLabel:GetText() == "Characters: 1 selected",
        "Returning from a result must preserve the independent character selection.")
    rows = SearchRows()
    rows[1].scripts.OnClick(rows[1])
    frame.searchAll.scripts.OnClick(frame.searchAll)
    assert(frame.title:GetText() == "INVENTORY", "Leaving search must restore the Inventory title.")
    frame.searchAll.scripts.OnClick(frame.searchAll)
    for _, row in ipairs(SearchRows()) do
        assert(not row.detailLabel or not row.detailLabel:IsShown(),
            "Switching to Inventory must collapse expanded search details.")
    end
    rows = SearchRows()
    rows[1].scripts.OnClick(rows[1])
    frame:Hide()
    UI.ToggleItemsWindow("search")
    for _, row in ipairs(SearchRows()) do
        assert(not row.detailLabel or not row.detailLabel:IsShown(),
            "Closing the window must collapse expanded search details.")
    end
    ClickChoice(frame.filterButtons.location, "extendedBank")
    ClickChoice(frame.filterButtons.location, "bags")
    rows = SearchRows()
    assert(#rows == 1 and rows[1].item.count == 8 and #rows[1].item.sources == 2
        and rows[1].item.variantComplete == false and rows[1].item.summaryMixedVariants,
        "Incomplete and differently linked stacks must combine by item ID without claiming an exact variant.")
    rows[1].scripts.OnEnter(rows[1])
    assert(env.GameTooltip.itemLink == "item:300",
        "A combined mixed-variant result must use a base-item tooltip.")
    assert(not table.concat(env.GameTooltip.lines, "\n"):find("Item variant details are incomplete", 1, true),
        "Incomplete bank variants should not add the removed tooltip warning.")
    ClickChoice(frame.filterButtons.location, "extendedBank")
    assert(#SearchRows() == 0 and frame.status:GetText() == "Select at least one location to search.",
        "The last location can be deselected and must show a prompt.")
    ClickChoice(frame.filterButtons.location, "gear")
    rows = SearchRows()
    assert(#rows == 1 and rows[1].item.locationKey == "gear",
        "The Equipment location filter should include equipped gear.")
    CycleChoice(frame.filterButtons.slot)
    rows = SearchRows()
    assert(#rows == 1 and rows[1].item.slotName == "Head",
        "The equipment slot filter should narrow search results.")
    rows[1].openButton.scripts.OnClick(rows[1].openButton)
    assert(env.AshoholicEquipmentFrame and env.AshoholicEquipmentFrame:IsShown(),
        "Opening equipped search results should open the Equipment window.")
    local equipment = env.AshoholicEquipmentFrame
    for _, object in ipairs(objects) do
        if object.parent == equipment.slotPanel and object.slot then
            for _, texture in ipairs(objects) do
                assert(not (texture.parent == object and texture.texture == "Interface\\Buttons\\UI-Quickslot2"),
                    "Equipment icons must not have an inner quickslot overlay.")
            end
        end
    end
    assert(equipment.statsPanel:IsShown() and equipment.statsToggle.text:GetText() == ">",
        "Equipment should open with the agreed expandable stats panel visible.")
    assert(equipment.statsToggle.points[1] == "BOTTOMRIGHT"
        and equipment.statsToggle.points[2] == equipment.slotPanel
        and equipment.statsToggle.points[3] == "TOPRIGHT"
        and equipment.inventoryButton.points[2] == equipment.settingsButton,
        "The stats chevron must sit above the equipment panel, separate from the header buttons.")
    local statsCharacter = equipment.selectedCharacter
    local oldLevel, oldSource, oldTime = statsCharacter.itemLevel, statsCharacter.itemLevelSource,
        statsCharacter.itemLevelUpdatedAt
    statsCharacter.itemLevel, statsCharacter.itemLevelSource, statsCharacter.itemLevelUpdatedAt =
        259, "Call Board", 90000
    equipment:Refresh()
    assert(equipment.itemLevelLabel:GetText() == "Equipped item level: 259"
        and equipment.gearUpdated:GetText():find("Gear last observed", 1, true),
        "Equipment should show the gear observation and item level without inline item-level details.")
    equipment.itemLevelTip.scripts.OnEnter(equipment.itemLevelTip)
    local itemLevelTip = table.concat(env.GameTooltip.lines, "\n")
    assert(itemLevelTip:find("Call Board", 1, true)
        and itemLevelTip:find(UI.FormatLastSeen(90000), 1, true),
        "The item-level tooltip must show its own source and observation time.")
    statsCharacter.itemLevel, statsCharacter.itemLevelSource, statsCharacter.itemLevelUpdatedAt = nil, nil, nil
    equipment:Refresh()
    assert(equipment.itemLevelLabel:GetText() == "Equipped item level: Unknown"
        and table.concat(env.GameTooltip.lines, "\n"):find("No item level has been observed", 1, true),
        "Refreshing an open item-level tooltip must replace stale details for unknown values.")
    equipment.itemLevelTip.scripts.OnLeave(equipment.itemLevelTip)
    statsCharacter.itemLevel, statsCharacter.itemLevelSource, statsCharacter.itemLevelUpdatedAt =
        oldLevel, oldSource, oldTime
    equipment:Refresh()
    local previousStats = statsCharacter.stats
    statsCharacter.stats = { kind = "latest", updatedAt = 90000, values = {
        Base = { Strength = 123 }, Defenses = { Versatility = 296, Mastery = 263 },
    } }
    UI.RefreshItems()
    assert(equipment.statsUpdated:GetText():find("Latest observed", 1, true)
        and equipment.statsValueLabels["Base:Strength"].value:GetText() == "~ 123"
        and equipment.statsValueLabels["Base:Agility"].value:GetText() == "Unknown",
        "Equipment refresh must display observed stats while preserving unknown fields.")
    assert(equipment.statsValueLabels["Defenses:Versatility"].value:GetText() == "~ 296"
        and equipment.statsValueLabels["Defenses:Mastery"].value:GetText() == "~ 263",
        "Equipment must display the Ebonhold ratings under their correct labels.")
    statsCharacter.stats.values.Base.Strength = 456
    UI.RefreshItems()
    assert(equipment.statsValueLabels["Base:Strength"].value:GetText() == "~ 456",
        "A new stats observation must update the visible value without clicking a header.")
    equipment.statsButtons.Base.scripts.OnClick(equipment.statsButtons.Base)
    equipment.statsButtons.Base.scripts.OnClick(equipment.statsButtons.Base)
    assert(equipment.statsValueLabels["Base:Strength"].value:GetText() == "~ 456",
        "Expanding a stats section must retain the selected character's values.")
    statsCharacter.stats = previousStats
    UI.RefreshItems()
    equipment.statsUpdatedTip.scripts.OnEnter(equipment.statsUpdatedTip)
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Latest observed stats", 1, true),
        "The stats timestamp must expose its explanation through a mouse-enabled frame.")
    local visibleStat
    for _, pair in pairs(equipment.statsValueLabels) do
        if pair.tip:IsShown() and pair.scrollTop < equipment.statsScroll:GetHeight() then
            visibleStat = pair
            break
        end
    end
    assert(visibleStat and visibleStat.tip.mouseEnabled)
    visibleStat.tip.scripts.OnEnter(visibleStat.tip)
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Latest observed stat", 1, true),
        "Individual stat explanations must remain available.")
    equipment.statsScroll:SetVerticalScroll(10000)
    equipment.statsScroll.scripts.OnVerticalScroll(equipment.statsScroll, 10000)
    assert(not visibleStat.tip.mouseEnabled, "Offscreen stat tooltips must not capture mouse input.")
    equipment.statsScroll:SetVerticalScroll(0)
    equipment.statsScroll.scripts.OnVerticalScroll(equipment.statsScroll, 0)
    assert(visibleStat.tip.mouseEnabled, "Scrolling back must restore visible stat tooltips.")
    assert(equipment.characterButton.text:GetText():find(" / ", 1, true)
        and not equipment.characterButton.text:GetText():find(" - ", 1, true),
        "Equipment should show account and character in the same format as Inventory.")
    local equipmentSlots = {}
    for _, object in ipairs(objects) do
        if object.parent == equipment.slotPanel and object.slot then equipmentSlots[object.slot] = object end
    end
    local emptySlotNames = {
        "HeadSlot", "NeckSlot", "ShoulderSlot", "ShirtSlot", "ChestSlot", "WaistSlot",
        "LegsSlot", "FeetSlot", "WristSlot", "HandsSlot", "Finger0Slot", "Finger1Slot",
        "Trinket0Slot", "Trinket1Slot", "BackSlot", "MainHandSlot", "SecondaryHandSlot",
        "RangedSlot", "TabardSlot",
    }
    assert(equipmentSlots[1].icon.texture == "item-icon" and equipmentSlots[1].icon.texCoord[1] == 0.07,
        "An equipped item must keep its saved icon and item texture coordinates.")
    local collector = addon.Collectors.Items
    local originalRequest, originalLoading = collector.RequestItemDetails, collector.IsItemDetailsLoading
    local originalShift, originalControl = env.IsShiftKeyDown, env.IsControlKeyDown
    local originalDressUp, originalChat = env.DressUpItemLink, env.ChatEdit_InsertLink
    local requests, busy, shifted, controlled, dressed, linked = 0, false, false, false, 0, 0
    collector.IsItemDetailsLoading = function() return busy end
    collector.RequestItemDetails = function(links, owner, callback)
        assert(links[1] == "item:100" and owner == equipmentSlots[1])
        requests = requests + 1
        callback({ done = true, unresolved = 0 })
    end
    env.IsShiftKeyDown = function() return shifted end
    env.IsControlKeyDown = function() return controlled end
    env.DressUpItemLink = function() dressed = dressed + 1 end
    env.ChatEdit_InsertLink = function() linked = linked + 1; return true end
    equipmentSlots[1].scripts.OnClick(equipmentSlots[1], "LeftButton")
    assert(requests == 0, "Complete gear must not request details just because it has no stack size.")
    local gearItem = equipment.selectedCharacter.gear.slots[1]
    local savedName, savedLink = gearItem.name, gearItem.link
    gearItem.name = nil
    equipment:Refresh()
    equipmentSlots[1].scripts.OnClick(equipmentSlots[1], "RightButton")
    assert(requests == 0, "Right-clicking equipment must not start a lookup.")
    equipmentSlots[1].scripts.OnClick(equipmentSlots[1], "LeftButton")
    assert(requests == 1, "An ordinary click on unresolved gear must request its details.")
    busy = true
    equipmentSlots[1].scripts.OnClick(equipmentSlots[1], "LeftButton")
    assert(requests == 1, "Another active lookup must not start a conflicting request.")
    busy = false
    gearItem.link = "|Hitem:100:0:0:0|h[Test]|h"
    shifted = true
    equipmentSlots[1].scripts.OnClick(equipmentSlots[1], "LeftButton")
    shifted, controlled = false, true
    equipmentSlots[1].scripts.OnClick(equipmentSlots[1], "LeftButton")
    assert(linked == 1 and dressed == 1 and requests == 1,
        "Shift-click and Ctrl-click must keep their item-link behavior without starting a lookup.")
    gearItem.name, gearItem.link = savedName, savedLink
    collector.RequestItemDetails, collector.IsItemDetailsLoading = originalRequest, originalLoading
    env.IsShiftKeyDown, env.IsControlKeyDown = originalShift, originalControl
    env.DressUpItemLink, env.ChatEdit_InsertLink = originalDressUp, originalChat
    equipment:Refresh()
    for slot = 2, 19 do
        assert(equipmentSlots[slot].icon.texture == "empty-slot:" .. emptySlotNames[slot]
            and equipmentSlots[slot].icon.texCoord[1] == 0 and equipmentSlots[slot].icon.texCoord[2] == 1,
            "Observed empty equipment slots must use the matching full native slot artwork.")
    end
    local savedGear = equipment.selectedCharacter.gear
    equipment.selectedCharacter.gear = nil
    equipment:Refresh()
    assert(equipmentSlots[1].icon.texture == "Interface\\Icons\\INV_Misc_QuestionMark"
        and equipmentSlots[2].icon.texture == "Interface\\Icons\\INV_Misc_QuestionMark",
        "Unobserved equipment must remain distinct from observed empty slots.")
    equipment.selectedCharacter.gear = savedGear
    equipment:Refresh()
    assert(equipmentSlots[1].icon.texture == "item-icon"
        and equipmentSlots[2].icon.texture == "empty-slot:NeckSlot",
        "Restoring a snapshot must restore equipped and empty slot artwork.")
    local leftSlots, rightSlots, bottomSlots = { 1, 2, 3, 15, 5, 4, 19, 9 },
        { 10, 6, 7, 8, 11, 12, 13, 14 }, { 16, 17, 18 }
    for index = 1, 8 do
        assert(equipmentSlots[leftSlots[index]].points[2] == 8
            and equipmentSlots[leftSlots[index]].points[3] == -(8 + (index - 1) * 43),
            "Left equipment slots must follow the Character Pane order.")
        assert(equipmentSlots[rightSlots[index]].points[3] == -(8 + (index - 1) * 43),
            "Right equipment slots must follow the Character Pane order.")
    end
    assert(equipmentSlots[bottomSlots[1]].points[2] < equipmentSlots[bottomSlots[2]].points[2]
        and equipmentSlots[bottomSlots[2]].points[2] < equipmentSlots[bottomSlots[3]].points[2],
        "Main hand, off hand and ranged must appear in order along the bottom.")
    local function CheckBottomColumns()
        local panelWidth, panelHeight = equipment.slotPanel:GetWidth(), equipment.slotPanel:GetHeight()
        local previousRight = 0
        for _, slot in ipairs(bottomSlots) do
            local button = equipmentSlots[slot]
            local label = button.affixLabel
            local left, top = label.points[2], -label.points[3]
            local center = button.points[2] + button:GetWidth() / 2
            assert(left >= previousRight and left + label:GetWidth() <= panelWidth,
                "Bottom affixes must remain in separate columns inside the panel.")
            assert(math.abs(center - (left + label:GetWidth() / 2)) < 0.001,
                "Each bottom affix must stay centered below its own item.")
            assert(top + label:GetHeight() <= panelHeight and button.points[3] <= -352,
                "Bottom items and bounded labels must stay below side slots and inside the panel.")
            previousRight = left + label:GetWidth()
        end
    end
    CheckBottomColumns()
    local widthBeforeColumns, heightBeforeColumns = equipment:GetWidth(), equipment:GetHeight()
    equipment:SetSize(900, 560)
    CheckBottomColumns()
    equipment:SetSize(1500, 900)
    CheckBottomColumns()
    equipment:SetSize(widthBeforeColumns, heightBeforeColumns)
    assert(equipment.classIcon.points[5] == 40, "The faded class icon must sit above the bottom item row.")
    local fullHighlight
    for _, object in ipairs(objects) do
        if object.parent == equipmentSlots[1] and object.allPoints == equipmentSlots[1].icon
            and object.texture == UI.WHITE then fullHighlight = object end
    end
    assert(fullHighlight, "Equipment hover highlight must cover the complete icon.")
    local equipmentWidth, equipmentHeight = equipment:GetWidth(), equipment:GetHeight()
    local oldRightX = equipmentSlots[10].points[2]
    local corner = equipment.resizeHandles[4]
    cursorX, cursorY, mouseDown = 300, 300, true
    corner.scripts.OnMouseDown(corner, "LeftButton")
    cursorX, cursorY = 360, 260
    equipment.scripts.OnUpdate(equipment, 0.1)
    mouseDown = false
    corner.scripts.OnMouseUp(corner, "LeftButton")
    assert(equipment:GetWidth() == equipmentWidth + 60 and equipment:GetHeight() == equipmentHeight + 40
        and equipmentSlots[10].points[2] == oldRightX + 60,
        "Resizing Equipment must move the right slots and persist the new dimensions.")
    equipmentWidth, equipmentHeight = equipment:GetWidth(), equipment:GetHeight()
    equipment.maximizeButton.scripts.OnClick(equipment.maximizeButton)
    assert(equipment.maximizeButton.IsMaximized() and not corner.mouseEnabled,
        "Maximizing Equipment must disable its resize handles.")
    local maximizedPanelWidth = equipment.slotPanel:GetWidth()
    equipment.statsToggle.scripts.OnClick(equipment.statsToggle)
    assert(itemGeometry.equipment.width == equipmentWidth - 420 and not itemGeometry.equipment.statsVisible
        and equipment.slotPanel:GetWidth() == maximizedPanelWidth,
        "Maximized collapse must retain the equipment layout and save the collapsed normal width.")
    equipment.maximizeButton.scripts.OnClick(equipment.maximizeButton)
    assert(equipment:GetWidth() == equipmentWidth - 420 and equipment:GetHeight() == equipmentHeight
        and corner.mouseEnabled, "Restoring Equipment must recover its collapsed size and resize handles.")
    local panelWidth, rightSlot = equipment.slotPanel:GetWidth(), equipmentSlots[10].points[2]
    equipment.statsToggle.scripts.OnClick(equipment.statsToggle)
    assert(equipment:GetWidth() == equipmentWidth and equipment.slotPanel:GetWidth() == panelWidth
        and equipmentSlots[10].points[2] == rightSlot,
        "Expanding stats must grow the window without moving equipment slots.")
    equipment.statsToggle.scripts.OnClick(equipment.statsToggle)
    assert(not equipment.statsPanel:IsShown() and equipment.statsToggle.text:GetText() == "<"
        and equipment:GetWidth() == equipmentWidth - 420 and equipment.slotPanel:GetWidth() == panelWidth
        and equipmentSlots[10].points[2] == rightSlot, "Collapsing stats must keep the equipment layout.")
    equipment.statsToggle.scripts.OnClick(equipment.statsToggle)
    assert(equipment.statsPanel:IsShown(), "The stats panel should expand again.")
    equipment.statsToggle.scripts.OnClick(equipment.statsToggle)
    local edgePanelWidth = equipment.slotPanel:GetWidth()
    local edgeX = env.UIParent:GetWidth() - equipment:GetWidth() - 10
    equipment:ClearAllPoints()
    equipment:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", edgeX, -20)
    equipment.statsToggle.scripts.OnClick(equipment.statsToggle)
    assert(itemGeometry.equipment.x < edgeX
        and itemGeometry.equipment.x + equipment:GetWidth() <= env.UIParent:GetWidth()
        and equipment.slotPanel:GetWidth() == edgePanelWidth,
        "Expanding near the right screen edge must move the window, not resize equipment.")
    equipment.statsToggle.scripts.OnClick(equipment.statsToggle)
    equipment:SetSize(480, 560)
    local smallestPanel = equipment.slotPanel:GetWidth()
    assert(equipment.itemLevelLabel:GetWidth() <= smallestPanel - equipment.statsToggle:GetWidth() - 6,
        "The item-level label must leave room for the stats chevron.")
    equipment.statsToggle.scripts.OnClick(equipment.statsToggle)
    assert(equipment:GetWidth() == 900 and equipment.slotPanel:GetWidth() == smallestPanel,
        "The narrowest collapsed window must expand without changing the equipment panel.")
    equipment.inventoryButton.scripts.OnClick(equipment.inventoryButton)
    assert(frame:IsShown() and not frame.searchMode
        and frame.characterLabel:GetText():find(equipment.selectedCharacter.name, 1, true),
        "Equipment must open Inventory for its selected character without closing it.")
    for _, window in ipairs({ frame, env.AshoholicEquipmentFrame }) do
        assert(window.frameLevel > UI.frame:GetFrameLevel() and window.toplevel,
            "Item windows must start above the dashboard and support automatic click-to-front.")
        local raised = window.raiseCount or 0
        window.scripts.OnMouseDown(window, "LeftButton")
        assert(window.raiseCount == raised + 1, "Clicking an item window must raise it.")
        window.scripts.OnDragStart(window)
        assert(window.raiseCount == raised + 2, "Dragging an item window must raise it.")
    end
    UI.ShowSettings("Inventory")
    local inventoryBody = assert(UI.Settings.bodies.Inventory)
    local keyToggle
    for _, object in ipairs(objects) do
        if object.parent == inventoryBody and object.text and object.text:GetText() == "Show keyring items" then
            keyToggle = object
        end
    end
    assert(keyToggle, "Settings must expose the Inventory keyring visibility toggle.")
    keyToggle.scripts.OnClick(keyToggle)
    assert(not UI.state.showKeyringItems and not UI.Profiles.Capture().options.showKeyringItems,
        "Keyring visibility must persist in local UI profiles.")
    keyToggle.scripts.OnClick(keyToggle)
    assert(UI.state.showKeyringItems, "The keyring visibility toggle must restore its default.")
    frame.detailLoading = false
    frame.unresolvedLinks = { "item:300:0" }
    frame.loadDetails.scripts.OnClick(frame.loadDetails)
    assert(env.bankSessionEnabled, "An explicit Load details click must authorize the bank detail session.")
    frame.loadDetails.scripts.OnClick(frame.loadDetails)
    assert(not env.bankSessionEnabled, "Cancel loading must revoke bank-session authorization.")
    print("Inventory search filters, stack aggregation and navigation checks passed.")
    return
end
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
    assert(accountButton.points[1] == "TOPRIGHT" and accountButton.points[2] == UI.frame
        and accountButton.points[3] == "TOPLEFT"
        and accountButton.points[4] == UI.frame:GetWidth() - 24 - 202 and accountButton.points[5] == -14)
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
    assert(env.GameTooltip.lines[2] == "Alerts:")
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
    assert(accountButton.points[4] == frame:GetWidth() - sidebar:GetWidth() - 24 - 202
        and accountMenu.points[2] == accountButton)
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
    assert(cacheLine and -cacheLine.rail.points[3] >= -cacheLine.track.points[3] + cacheLine.track:GetHeight()
        and -cacheLine.rail.points[3] + cacheLine.rail:GetHeight() <= cacheLine:GetHeight(),
        "The rail text must fit below the progress bar.")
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
if arg[1] == "--widget-opacity" then
    UI.state.dungeonWidgetOpacity = 0.37
    UI.StartDungeonCounter()
    UI.StartEncounterTracker()
    local counter = assert(env.AshoholicDungeonCounter)
    local tracker = assert(env.AshoholicEncounterTracker)
    assert(counter.backdropColor[4] == (UI.PANEL[4] or 1) * 0.37,
        "A newly created widget must use the current theme opacity")
    assert(counter.backdropBorderColor[4] == (UI.BORDER[4] or 1) * 0.37)
    UI.ToggleItemsWindow("inventory")
    UI.ToggleItemsWindow("equipment")
    local inventory, equipment = assert(env.AshoholicInventoryFrame), assert(env.AshoholicEquipmentFrame)
    UI.NextFrame = function(work) work() end
    UI.ShowSettings("Customize Theme")
    local settings = assert(UI.settingsFrame)
    local function FindSlider(title)
        local label
        for _, object in ipairs(objects) do
            if object.kind == "FontString" and object:GetText() == string.upper(title) then
                label = object
                break
            end
        end
        assert(label, "Missing opacity control: " .. title)
        for _, object in ipairs(objects) do
            if object.kind == "Slider" and object.parent == label.parent and object.points
                and object.points[3] == label.points[3] - 24 then return object end
        end
        error("Missing slider: " .. title)
    end
    local textColor = UI.Clone(counter.count.textColor)
    local panel = UI.Clone(UI.PANEL)
    local slider = FindSlider("Dungeon widget opacity")
    assert(slider.low == 0 and slider.high == 1)
    slider:SetValue(0)
    assert(counter.backdropColor[4] == 0 and counter.backdropBorderColor[4] == 0)
    assert(UI.SameTheme(counter.count.textColor, textColor))
    local unsaved = false
    for _, object in ipairs(objects) do
        if object.kind == "FontString" and object:IsVisible()
            and object:GetText():find("Unsaved changes", 1, true) then unsaved = true end
    end
    assert(unsaved, "Editing a layout slider must update the unsaved status")
    assert(tracker.backdropColor[4] == (UI.PANEL[4] or 1), "The two widget sliders must be independent")
    assert(UI.SameTheme(UI.PANEL, panel), "Widget opacity must not change the shared panel color")
    slider:SetValue(0.42)
    assert(counter.backdropColor[4] == (UI.PANEL[4] or 1) * 0.42)
    FindSlider("Encounter widget opacity"):SetValue(0.73)
    assert(tracker.backdropColor[4] == (UI.PANEL[4] or 1) * 0.73
        and tracker.backdropBorderColor[4] == (UI.BORDER[4] or 1) * 0.73)
    FindSlider("Settings window background opacity"):SetValue(0.21)
    FindSlider("Main window border opacity"):SetValue(0.11)
    FindSlider("Settings window border opacity"):SetValue(0.31)
    FindSlider("Inventory window background opacity"):SetValue(0.41)
    FindSlider("Inventory window border opacity"):SetValue(0.51)
    FindSlider("Equipment window background opacity"):SetValue(0.61)
    FindSlider("Equipment window border opacity"):SetValue(0.71)
    assert(settings.backdropColor[4] == 0.21 and settings.backdropBorderColor[4] == 0.31)
    assert(inventory.backdropColor[4] == 0.41 and inventory.backdropBorderColor[4] == 0.51)
    assert(equipment.backdropColor[4] == 0.61 and equipment.backdropBorderColor[4] == 0.71)
    assert(UI.frame.backdropBorderColor[4] == 0.11)
    FindSlider("Window border thickness"):SetValue(4)
    FindSlider("Panel border thickness"):SetValue(3)
    FindSlider("Button border thickness"):SetValue(2)
    assert(UI.frame.backdrop.edgeSize == 4 and settings.backdrop.edgeSize == 4
        and inventory.backdrop.edgeSize == 4 and equipment.backdrop.edgeSize == 4
        and counter.backdrop.edgeSize == 4 and tracker.backdrop.edgeSize == 4)
    assert(slider.backdrop.edgeSize == 3, "Slider tracks must follow panel border thickness")
    assert(settings.navigation.backdrop.edgeSize == 3 and settings.nav.Appearance.backdrop.edgeSize == 2)

    local appearance = UI.CaptureTheme()
    local packet = addon.Sync.Codec.Decode(addon.Sync.Codec.Encode({ name = "Test", appearance = appearance }))
    local imported = UI.ValidAppearance(packet.appearance)
    assert(imported.options.dungeonWidgetOpacity == 0.42 and imported.options.encounterTrackerOpacity == 0.73
        and imported.options.inventoryBorderOpacity == 0.51 and imported.options.mainWindowBorderOpacity == 0.11
        and imported.options.windowBorderSize == 4 and imported.options.borderSize == 3
        and imported.options.buttonBorderSize == 2)
    local legacy = UI.Clone(appearance)
    for _, key in ipairs({ "dungeonWidgetOpacity", "encounterTrackerOpacity", "settingsBackgroundOpacity",
        "settingsBorderOpacity", "inventoryBackgroundOpacity", "inventoryBorderOpacity",
        "equipmentBackgroundOpacity", "equipmentBorderOpacity", "mainWindowBorderOpacity",
        "windowBorderSize", "buttonBorderSize" }) do legacy.options[key] = nil end
    legacy.options.widgetOpacity = 0.25
    local converted = UI.ValidAppearance(legacy)
    assert(converted.options.dungeonWidgetOpacity == 0.25 and converted.options.encounterTrackerOpacity == 0.25)
    assert(converted.options.inventoryBackgroundOpacity == legacy.colors[1][4])
    assert(converted.options.settingsBackgroundOpacity == 0.99 and converted.options.inventoryBorderOpacity == 1)
    assert(converted.options.mainWindowBorderOpacity == 1 and converted.options.windowBorderSize == 3
        and converted.options.buttonBorderSize == 3)
    legacy.options.widgetOpacity = 0
    converted = UI.ValidAppearance(legacy)
    assert(converted.options.dungeonWidgetOpacity == 0 and converted.options.encounterTrackerOpacity == 0)
    legacy.options.widgetOpacity = 1.01
    assert(not pcall(UI.ValidAppearance, legacy))

    UI.Profiles.store.saved.WidgetOpacity = UI.Profiles.Capture()
    UI.ApplyPreset(UI.THEMES[1])
    assert(counter.backdropColor[4] == (UI.PANEL[4] or 1))
    UI.Profiles.Use("WidgetOpacity")
    assert(UI.state.dungeonWidgetOpacity == 0.42 and counter.backdropColor[4] == (UI.PANEL[4] or 1) * 0.42)
    UI.SaveSettings()
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.state.dungeonWidgetOpacity == 0.42 and UI.state.encounterTrackerOpacity == 0.73
        and UI.state.equipmentBorderOpacity == 0.71 and UI.state.mainWindowBorderOpacity == 0.11
        and UI.state.windowBorderSize == 4 and UI.state.borderSize == 3 and UI.state.buttonBorderSize == 2,
        "Opacity and border values must survive settings reload")
    print("Widget opacity checks passed.")
    return
end
if arg[1] == "--dungeon-counter-restore" then
    UI.StartDungeonCounter()
    local counter = assert(env.AshoholicDungeonCounter)
    local point, parent, relativePoint, x, y = counter:GetPoint()
    assert(counter:IsShown() and point == "CENTER" and parent == env.UIParent
        and relativePoint == "CENTER" and x == 50 and y == 80)
    assert(counter:GetHeight() == 47 and counter.compact.text:GetText() == "+")
    counter.scripts.OnDragStart(counter)
    assert(not counter.dragging, "The saved lock must be restored")
    UI.state.tab = "Raids"
    UI.Refresh()
    local toggle
    for _, object in ipairs(objects) do
        if object.kind == "Button" and object.text and object.text:GetText() == "Dungeon widget"
            and object:IsVisible() then toggle = object end
    end
    assert(toggle and toggle.checkboxState, "The checkbox must reflect the restored widget state")
    print("Floating dungeon counter restore checks passed.")
    return
end
if arg[1] == "--encounter-tracker-restore" then
    UI.StartEncounterTracker()
    local tracker = assert(env.AshoholicEncounterTracker)
    local point, parent, relativePoint, x, y = tracker:GetPoint()
    assert(tracker:IsShown() and point == "TOPLEFT" and parent == env.UIParent
        and relativePoint == "CENTER" and x == 80 - 142 and y == 40 + tracker:GetHeight() / 2)
    assert(tracker.filter.text:GetText() == "Dungeons")
    assert(UI.raidView.encounterTracker.focusInstance, "Instance focus must survive a settings reload")
    assert(tracker.rows[1].category.key == "Dungeons" and not tracker.rows[2])
    assert(UI.raidView.encounterTracker.expanded[dungeonInstance.key])
    tracker.scripts.OnDragStart(tracker)
    assert(not tracker.dragging, "Tracker lock must be restored")
    tracker.scripts.OnClick(tracker, "RightButton")
    local originalHeight, originalWidth = tracker:GetHeight(), tracker:GetWidth()
    cursorX, cursorY, mouseDown = 300, 300, true
    tracker.resize.scripts.OnMouseDown(tracker.resize, "LeftButton")
    cursorX = 301
    tracker.scripts.OnUpdate(tracker, 0.1)
    mouseDown = false
    tracker.resize.scripts.OnMouseUp(tracker.resize, "LeftButton")
    assert(originalHeight == 71 and tracker:GetHeight() == 71 and tracker:GetWidth() == originalWidth + 1,
        "Resizing a short widget must not jump to the old minimum height")
    dashboard = UI.Clone(dashboard)
    UI.raidView.encounterTracker.height = nil
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.raidView.encounterTracker.height == 71, "Short widget heights must survive settings reload")
    print("Encounter tracker restore checks passed.")
    return
end
if arg[1] == "--encounter-focus" then
    UI.state.tab = "Raids"
    UI.raidView.encounterTracker.shown = true
    UI.raidView.encounterTracker.filter = "Dungeons"
    UI.ReadModel(true)
    UI.Refresh()
    UI.StartEncounterTracker()
    local tracker = assert(env.AshoholicEncounterTracker)
    currentInstanceName, currentInstanceType = "Test raid", "raid"
    tracker.focus.scripts.OnClick(tracker.focus)
    assert(dashboard.raidView.encounterTracker.focusInstance)
    assert(tracker.rows[1].category.key == "Raids" and tracker.rows[2].instance == raidInstance)
    assert(tracker.rows[3].boss == raidBoss and tracker.rows[4].boss == otherRaidBoss,
        "Focus must show unwatched bosses and override the selected filter.")
    assert(not tracker.rows[5] or not tracker.rows[5]:IsShown())
    assert(watchlist[raidBoss.key] and watchlist[dungeonBoss.key] and not watchlist[otherRaidBoss.key])

    UI.raidView.groupByExpansion = true
    UI.RefreshEncounterTracker()
    assert(tracker.rows[2].group == catalog[1].children[1] and tracker.rows[3].instance == raidInstance
        and tracker.rows[4].boss == raidBoss)
    tracker.rows[2].scripts.OnClick(tracker.rows[2])
    assert(not tracker.rows[3]:IsShown(), "Focused expansion headings must collapse.")
    assert(not UI.raidView.encounterTracker.collapsed[catalog[1].children[1].key],
        "Focused collapses must not alter watched-list settings.")
    tracker.rows[2].scripts.OnClick(tracker.rows[2])
    dungeonInstance.name = "Upper Blackrock Spire"
    roster[1].characters[1].dungeons = { updatedAt = 99990,
        entries = { { name = "Blackrock Spire", dead = 1, total = 4, cleared = false } } }
    liveDungeon = { name = "Blackrock Spire", zone = "Blackrock Spire",
        bosses = { [dungeonBoss.name] = true } }
    currentInstanceName, currentInstanceType = "Blackrock Spire", "party"
    UI.ReadModel(true)
    UI.RefreshEncounterTracker()
    assert(tracker.rows[1].category.key == "Dungeons" and tracker.rows[3].instance == dungeonInstance
        and tracker.rows[3].status:GetText() == "1/4"
        and tracker.rows[4].status:GetText() == "|cffff6060Slayed|r")
    local otherWingBoss = { key = "dungeon:other-wing", name = "Other wing boss" }
    dungeonInstance.bosses[2] = otherWingBoss
    watchlist[otherWingBoss.key] = true
    UI.RefreshEncounterTracker()
    assert(tracker.rows[4].boss == dungeonBoss and not tracker.rows[5]:IsShown(),
        "Current-instance focus must hide bosses absent from the live wing roster.")
    liveDungeon.bosses[dungeonBoss.name] = false
    UI.RefreshEncounterTracker()
    assert(tracker.rows[4].boss == dungeonBoss
        and tracker.rows[4].status:GetText() == "|cff6edbc7Tracked|r",
        "Alive bosses must remain visible in the focused wing.")
    liveDungeon.bosses = { [otherWingBoss.name] = true }
    UI.RefreshEncounterTracker()
    assert(tracker.rows[4].boss == otherWingBoss and not tracker.rows[5]:IsShown(),
        "A new wing roster must replace the previous wing's visible bosses.")
    liveDungeon.zone = "Different dungeon"
    UI.RefreshEncounterTracker()
    assert(tracker.rows[4].boss == dungeonBoss and tracker.rows[5].boss == otherWingBoss,
        "A mismatched live roster must not filter the current instance.")
    liveDungeon = nil
    UI.RefreshEncounterTracker()
    assert(tracker.rows[4].boss == dungeonBoss and tracker.rows[5].boss == otherWingBoss,
        "Until a live reply arrives, focus must retain the catalogue.")
    liveDungeon = { name = "Blackrock Spire", zone = "Blackrock Spire",
        bosses = { [dungeonBoss.name] = true } }
    tracker.focus.scripts.OnClick(tracker.focus)
    UI.raidView.encounterTracker.collapsed.Dungeons = nil
    UI.raidView.encounterTracker.expanded[dungeonInstance.key] = true
    UI.RefreshEncounterTracker()
    assert(tracker.rows[4].boss == dungeonBoss and tracker.rows[5].boss == otherWingBoss,
        "Turning focus off must restore the full watched list, including other wings.")
    assert(watchlist[dungeonBoss.key] and watchlist[otherWingBoss.key],
        "Live wing filtering must not change watchlist selections.")
    tracker.focus.scripts.OnClick(tracker.focus)
    dungeonInstance.bosses[2], watchlist[otherWingBoss.key] = nil, nil
    UI.raidView.encounterTracker.collapsed.Dungeons = true
    currentInstanceName = "Unrecognized dungeon"
    UI.RefreshEncounterTracker()
    assert(tracker.empty:IsShown() and tracker.empty:GetText():find("Unrecognized dungeon", 1, true))
    currentInstanceName, currentInstanceType = nil, nil
    UI.RefreshEncounterTracker()
    assert(tracker.filter.text:GetText() == "Dungeons" and tracker.rows[1].category.key == "Dungeons"
        and tracker.rows[2].group == catalog[2].children[1])
    assert(not tracker.rows[3].boss, "Leaving must restore the watched list's collapsed state.")
    tracker.focus.scripts.OnClick(tracker.focus)
    assert(not dashboard.raidView.encounterTracker.focusInstance)
    print("Encounter focus and grouping checks passed.")
    return
end
if arg[1] == "--encounter-tracker" then
    local unlocked, travels = false, 0
    addon.Integrations.ProjectEbonhold.GetEncounterWaystone = function(instance)
        if instance == dungeonInstance then return "The Deadmines", unlocked end
    end
    addon.Integrations.ProjectEbonhold.TravelToEncounterWaystone = function(instance)
        assert(instance == dungeonInstance and unlocked)
        travels = travels + 1
        return true
    end
    roster[1].characters[1].dungeons = { updatedAt = 99990, entries = {} }
    UI.ReadModel(true)
    UI.state.tab = "Raids"
    UI.Refresh()
    local toggle
    for _, object in ipairs(objects) do
        if object.kind == "Button" and object.text and object.text:GetText() == "Encounter widget"
            and object:IsVisible() then toggle = object end
    end
    assert(toggle and not toggle.checkboxState)
    toggle.scripts.OnClick(toggle)
    local tracker = assert(env.AshoholicEncounterTracker)
    local anchorX, anchorY = tracker.points[4], tracker.points[5]
    assert(toggle.checkboxState and tracker:IsShown())
    assert(tracker.rows[1].category.key == "Raids")
    assert(tracker.rows[2].instance == raidInstance and tracker.rows[2].status:GetText() == "1/2")
    assert(tracker.rows[3].category.key == "Dungeons")
    assert(tracker.rows[4].status:GetText():find("Not saved", 1, true))
    local waystone = tracker.rows[4].waystone
    assert(waystone:IsVisible() and not tracker.rows[2].waystone)
    waystone.scripts.OnEnter(waystone)
    assert(env.GameTooltip.lines[1] == "The Deadmines"
        and env.GameTooltip.lines[2]:find("Not discovered yet", 1, true))
    waystone.scripts.OnLeave(waystone)
    waystone.scripts.OnClick(waystone)
    assert(travels == 0)
    unlocked = true
    UI.RefreshEncounterTracker()
    waystone.scripts.OnClick(waystone)
    assert(travels == 1 and not UI.raidView.encounterTracker.expanded[dungeonInstance.key])
    tracker.rows[4].scripts.OnClick(tracker.rows[4])
    assert(tracker.rows[5].boss == dungeonBoss and not tracker.rows[5].waystone)
    tracker.rows[4].scripts.OnClick(tracker.rows[4])
    dungeonInstance.name = "The Deadmines"
    roster[1].characters[1].dungeons.entries = {
        { name = "Deadmines", dead = 1, total = 7, cleared = false },
    }
    UI.ReadModel(true)
    UI.Refresh()
    UI.RefreshEncounterTracker()
    assert(tracker.rows[4].status:GetText() == "1/7",
        "The encounter widget must match the server's Deadmines name to the catalogue.")
    assert(tracker.rows[4].text:GetText():find("The Deadmines", 1, true),
        "Matching a map name must not change the encounter's displayed name.")
    local dungeonHeader
    for _, object in ipairs(objects) do
        if object.instance == dungeonInstance and not object.boss and object.cells and object:IsVisible() then
            dungeonHeader = object
        end
    end
    assert(dungeonHeader and dungeonHeader.cells[1]:GetText() == "1/7",
        "The dungeon matrix must use the same observed alias.")
    roster[1].characters[1].dungeons.entries[2] = {
        name = "The Deadmines", dead = 7, total = 7, cleared = true,
    }
    UI.ReadModel(true)
    UI.Refresh()
    UI.RefreshEncounterTracker()
    assert(tracker.rows[4].status:GetText() == "Unknown" and dungeonHeader.cells[1]:GetText() == "Unknown",
        "Conflicting exact and alias entries must remain unknown.")
    for _, names in ipairs({
        { "The Stockade", "Stormwind Stockade" },
        { "Sunken Temple", "The Temple of Atal'Hakkar" },
        { "The Escape From Durnholde", "Old Hillsbrad Foothills" },
        { "The Black Morass", "Opening of the Dark Portal" },
        { "The Slave Pens", "Coilfang: The Slave Pens" },
        { "Mana-Tombs", "Auchindoun: Mana-Tombs" },
        { "The Mechanar", "Tempest Keep: The Mechanar" },
        { "The Violet Hold", "Violet Hold" },
    }) do
        dungeonInstance.name = names[1]
        roster[1].characters[1].dungeons.entries = {
            { name = names[2], dead = 1, total = 3, cleared = false },
        }
        UI.ReadModel(true)
        UI.Refresh()
        UI.RefreshEncounterTracker()
        assert(tracker.rows[4].status:GetText() == "1/3"
            and dungeonHeader.cells[1]:GetText() == "1/3",
            "Known map names must match both dungeon views: " .. names[2])
        assert(tracker.rows[4].text:GetText():find(names[1], 1, true))
    end
    dungeonInstance.name = "Lower Blackrock Spire"
    roster[1].characters[1].dungeons.entries = {
        { name = "Blackrock Spire", dead = 1, total = 3, cleared = false },
    }
    UI.ReadModel(true)
    UI.Refresh()
    UI.RefreshEncounterTracker()
    assert(tracker.rows[4].status:GetText() == "Unknown" and dungeonHeader.cells[1]:GetText() == "Unknown",
        "The Blackrock Spire map name must not be assigned to Lower.")
    dungeonInstance.name = "Upper Blackrock Spire"
    UI.Refresh()
    UI.RefreshEncounterTracker()
    assert(tracker.rows[4].status:GetText() == "1/3" and dungeonHeader.cells[1]:GetText() == "1/3",
        "Blackrock Spire must be displayed as Upper.")
    dungeonInstance.name = "Test dungeon"
    roster[1].characters[1].dungeons.entries = {}
    UI.ReadModel(true)
    UI.Refresh()
    UI.RefreshEncounterTracker()
    local normalHeight = tracker:GetHeight()
    assert(tracker.compact:GetWidth() == 24 and tracker.compact:GetHeight() == 20
        and tracker.compact.text:GetText() == "-" and tracker.filter:GetHeight() == tracker.compact:GetHeight())
    assert(tracker.compact.points[1] == "TOPRIGHT" and tracker.compact.points[2] == -32
        and tracker.focus.points[2] == tracker.compact and tracker.filter.points[2] == tracker.focus,
        "The filter and focus button must align with the compact button.")
    tracker.compact.scripts.OnClick(tracker.compact)
    assert(tracker.compact.text:GetText() == "+" and dashboard.raidView.encounterTracker.compact
        and tracker.rows[1]:GetHeight() == 20 and tracker.rows[2].offset == 21
        and tracker.rows[2].status:GetText() == "1/2" and tracker:GetHeight() < normalHeight)
    tracker.rows[2].scripts.OnClick(tracker.rows[2])
    assert(tracker.rows[3].boss == raidBoss, "Compact rows must remain expandable")
    env.time = function() return 110001 end
    UI.RefreshEncounterTracker()
    assert(tracker.rows[3].status:GetText():find("Available", 1, true),
        "Compact mode must show the full Available status")
    env.time = function() return 100000 end
    UI.RefreshEncounterTracker()
    tracker.rows[2].scripts.OnClick(tracker.rows[2])
    tracker.compact.scripts.OnClick(tracker.compact)
    assert(not dashboard.raidView.encounterTracker.compact and tracker.rows[1]:GetHeight() == 24
        and tracker.rows[2].status:GetText() == "1/2" and tracker:GetHeight() == normalHeight)
    tracker.rows[2].scripts.OnClick(tracker.rows[2])
    assert(tracker.rows[3].boss == raidBoss and tracker.rows[3].status:GetText():find("Looted", 1, true))
    assert(tracker.rows[4].category.key == "Dungeons", "Unwatched raid bosses must remain hidden")
    tracker.rows[5].scripts.OnClick(tracker.rows[5])
    assert(tracker.rows[6].boss == dungeonBoss and tracker.rows[6].status:GetText():find("Tracked", 1, true))
    local dungeonBossRow
    for _, object in ipairs(objects) do
        if object.instance == dungeonInstance and object.boss == dungeonBoss
            and object.cells and object:IsVisible() then dungeonBossRow = object end
    end
    assert(dungeonBossRow)
    liveDungeon = { name = "Test dungeon", zone = "Test dungeon", bosses = { [dungeonBoss.name] = true } }
    UI.Refresh()
    UI.RefreshEncounterTracker()
    assert(tracker.rows[6].status:GetText() == "|cffff6060Slayed|r")
    assert(dungeonBossRow.cells[1]:GetText() == "|cffff6060Slayed|r"
        and dungeonBossRow.cells[2]:GetText():find("Tracked", 1, true))
    assert(tracker.rows[3].status:GetText():find("Looted", 1, true), "Raid status must not change.")
    liveDungeon.zone = "Another dungeon"
    UI.Refresh()
    UI.RefreshEncounterTracker()
    assert(tracker.rows[6].status:GetText():find("Tracked", 1, true)
        and dungeonBossRow.cells[1]:GetText():find("Tracked", 1, true))
    dungeonInstance.name, liveDungeon.name, liveDungeon.zone = "The Deadmines", "Deadmines", "The Deadmines"
    UI.Refresh()
    UI.RefreshEncounterTracker()
    assert(tracker.rows[6].status:GetText():find("Slayed", 1, true), "Known dungeon aliases must match.")
    dungeonInstance.bosses[2] = { name = dungeonBoss.name }
    UI.Refresh()
    UI.RefreshEncounterTracker()
    assert(tracker.rows[6].status:GetText():find("Tracked", 1, true), "Ambiguous catalogue names must not claim a kill.")
    dungeonInstance.bosses[2] = nil
    liveDungeon.bosses[dungeonBoss.name] = false
    UI.Refresh()
    UI.RefreshEncounterTracker()
    assert(tracker.rows[6].status:GetText():find("Tracked", 1, true))
    dungeonInstance.name, liveDungeon = "Test dungeon", nil
    dungeonHistory = { ["Test dungeon"] = { [dungeonBoss.name] = 99990 } }
    env.date = os.date
    UI.Refresh()
    UI.RefreshEncounterTracker()
    local historicalText = UI.DIM .. "Last seen dead|r"
    assert(tracker.rows[6].status:GetText() == historicalText
        and dungeonBossRow.cells[1]:GetText() == historicalText
        and dungeonBossRow.cells[2]:GetText():find("Tracked", 1, true),
        "Only the current character may show session history, in both widget and matrix.")
    tracker.rows[6].scripts.OnEnter(tracker.rows[6])
    local historyTip = table.concat(env.GameTooltip.lines, "\n")
    assert(historyTip:find(os.date("%H:%M:%S", 99990), 1, true)
        and historyTip:find("may not reflect the current instance", 1, true)
        and historyTip:find("until reload or logout", 1, true),
        "Historical tooltips must include the observation time, uncertainty and session lifetime.")
    for _, style in ipairs({ "words", "icons" }) do
        UI.state.statusStyle = style
        tracker.compact.scripts.OnClick(tracker.compact)
        assert(tracker.rows[6].status:GetText() == historicalText,
            "Historical deaths must remain distinct in compact and icon styles.")
        tracker.compact.scripts.OnClick(tracker.compact)
    end
    UI.state.statusStyle = "words"
    liveDungeon = { name = "Test dungeon", zone = "Test dungeon", bosses = { [dungeonBoss.name] = false } }
    UI.Refresh()
    UI.RefreshEncounterTracker()
    assert(tracker.rows[6].status:GetText():find("Tracked", 1, true),
        "Fresh alive observations must override historical kills.")
    liveDungeon.bosses = {}
    UI.RefreshEncounterTracker()
    assert(tracker.rows[6].status:GetText():find("Tracked", 1, true),
        "Historical kills from another wing must not leak into a fresh live roster.")
    liveDungeon.bosses[dungeonBoss.name] = true
    UI.RefreshEncounterTracker()
    assert(tracker.rows[6].status:GetText() == "|cffff6060Slayed|r",
        "A live kill must use Slayed, not the historical label.")
    liveDungeon, dungeonHistory = nil, nil
    UI.Refresh()
    UI.RefreshEncounterTracker()
    tracker.filter.scripts.OnClick(tracker.filter)
    assert(tracker.filter.text:GetText() == "Raids" and not tracker.rows[4]:IsShown())
    tracker.filter.scripts.OnClick(tracker.filter)
    assert(tracker.filter.text:GetText() == "Dungeons" and tracker.rows[1].category.key == "Dungeons")
    assert(tracker.points[4] == anchorX and tracker.points[5] == anchorY,
        "Changing the filter must keep the widget's top-left corner fixed")
    tracker.rows[1].scripts.OnClick(tracker.rows[1])
    assert(not tracker.rows[2]:IsShown() and dashboard.raidView.encounterTracker.collapsed.Dungeons)
    tracker.rows[1].scripts.OnClick(tracker.rows[1])
    assert(tracker.rows[3].boss == dungeonBoss)
    tracker.filter.scripts.OnClick(tracker.filter)
    UI.frame:Hide()
    assert(tracker:IsVisible(), "The tracker must remain visible when the dashboard closes")
    roster[1].characters[1].raids = nil
    UI.ReadModel(true)
    UI.RefreshEncounterTracker()
    assert(tracker.rows[2].status:GetText() == "Unknown")
    assert(tracker.rows[3].status:GetText():find("Unknown", 1, true))
    tracker.compact.scripts.OnClick(tracker.compact)
    assert(tracker.rows[2].status:GetText() == "?"
        and tracker.rows[3].status:GetText():find("?", 1, true),
        "Compact rows must abbreviate unknown statuses")
    UI.state.statusStyle = "icons"
    UI.RefreshEncounterTracker()
    assert(tracker.rows[3].status:GetText():find("ReadyCheck%-Waiting"),
        "Compact mode must preserve the selected icon status style")
    UI.state.statusStyle = "words"
    tracker.compact.scripts.OnClick(tracker.compact)
    tracker.scripts.OnClick(tracker, "RightButton")
    tracker.scripts.OnDragStart(tracker)
    assert(not tracker.dragging and dashboard.raidView.encounterTracker.locked)
    tracker.resize.scripts.OnMouseDown(tracker.resize, "LeftButton")
    assert(not tracker.resizing, "A locked widget must not be resizable")
    local lockedWidth = tracker:GetWidth()
    tracker.resize.scripts.OnMouseDown(tracker.resize, "RightButton")
    assert(tracker:GetWidth() == lockedWidth, "A locked widget must not reset its size")
    tracker.scripts.OnClick(tracker, "RightButton")
    env.UIParent.GetCenter = function() return 960, 540 end
    tracker.GetCenter = function() return 1040, 580 end
    tracker.scripts.OnDragStart(tracker)
    tracker.scripts.OnDragStop(tracker)
    assert(dashboard.raidView.encounterTracker.x == 80 - tracker:GetWidth() / 2
        and dashboard.raidView.encounterTracker.y == 40 + tracker:GetHeight() / 2
        and dashboard.raidView.encounterTracker.anchor == "TOPLEFT")
    UI.state.encounterTrackerOpacity = 0.3
    UI.ApplyAppearance()
    assert(tracker.backdropColor[4] == (UI.PANEL[4] or 1) * 0.3)
    for index = 1, 12 do
        local boss = { key = "extra:" .. index, id = 1000 + index, name = "Boss " .. index }
        local instance = { key = "extra-instance:" .. index, kind = "Raids",
            name = "Extra raid " .. index, bosses = { boss } }
        catalog[1].children[1].children[#catalog[1].children[1].children + 1] = instance
        catalog[1].bosses[#catalog[1].bosses + 1] = boss
        watchlist[boss.key] = true
    end
    UI.RefreshEncounterTracker()
    assert(tracker.scroll:GetHeight() == 250 and tracker.body:GetHeight() > 250)
    tracker.scroll:SetVerticalScroll(75)
    tracker.scroll.scripts.OnVerticalScroll(tracker.scroll, 75)
    assert(not tracker.rows[1].mouseEnabled and tracker.rows[4].mouseEnabled)
    UI.RefreshEncounterTracker()
    assert(tracker.scroll:GetVerticalScroll() == 75, "Refresh must preserve the tracker scroll position")
    local startWidth, startHeight = tracker:GetWidth(), tracker:GetHeight()
    cursorX, cursorY, mouseDown = 300, 300, true
    tracker.resize.scripts.OnMouseDown(tracker.resize, "LeftButton")
    tracker.scripts.OnUpdate(tracker, 0.1)
    assert(tracker:GetWidth() == startWidth and tracker:GetHeight() == startHeight
        and not UI.raidView.encounterTracker.height, "Clicking without movement must not resize the widget")
    cursorX = 330
    tracker.scripts.OnUpdate(tracker, 0.1)
    cursorX = 300
    tracker.scripts.OnUpdate(tracker, 0.1)
    tracker.resize.scripts.OnMouseUp(tracker.resize, "LeftButton")
    assert(tracker:GetWidth() == startWidth and tracker:GetHeight() == startHeight
        and not UI.raidView.encounterTracker.height, "Returning to the start must preserve automatic sizing")
    tracker.resize.scripts.OnMouseDown(tracker.resize, "LeftButton")
    cursorX, cursorY = 300 + 400 - startWidth, 300 - (350 - startHeight)
    tracker.scripts.OnUpdate(tracker, 0.1)
    mouseDown = false
    tracker.resize.scripts.OnMouseUp(tracker.resize, "LeftButton")
    assert(dashboard.raidView.encounterTracker.width == 400
        and dashboard.raidView.encounterTracker.height == 350 and tracker.scroll:GetHeight() == 304)
    assert(tracker.rows[1]:GetWidth() == tracker.scroll:GetWidth() - 8)
    tracker.compact.scripts.OnClick(tracker.compact)
    assert(tracker:GetHeight() == 350 and tracker.scroll:GetHeight() == 304
        and tracker.rows[1]:GetHeight() == 20,
        "Compact mode must retain a manually resized viewport")
    dashboard = UI.Clone(dashboard)
    UI.raidView.encounterTracker.width, UI.raidView.encounterTracker.height = nil, nil
    UI.raidView.encounterTracker.compact = false
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.raidView.encounterTracker.width == 400 and UI.raidView.encounterTracker.height == 350
        and UI.raidView.encounterTracker.anchor == "TOPLEFT" and UI.raidView.encounterTracker.compact,
        "Widget dimensions, anchor and compact choice must survive a settings reload")
    local pointX, pointY = tracker.points[4], tracker.points[5]
    tracker.resize.scripts.OnMouseDown(tracker.resize, "RightButton")
    assert(tracker:GetWidth() == 284 and tracker.scroll:GetHeight() == 250
        and UI.raidView.encounterTracker.width == nil and UI.raidView.encounterTracker.height == nil
        and tracker.points[4] == pointX and tracker.points[5] == pointY,
        "Reset must restore default width and automatic height without moving the widget")
    dashboard = UI.Clone(dashboard)
    UI.raidView.encounterTracker.width, UI.raidView.encounterTracker.height = 400, 350
    UI.loaded = false
    UI.LoadSettings()
    assert(not UI.raidView.encounterTracker.width and not UI.raidView.encounterTracker.height,
        "Default automatic sizing must survive a settings reload")
    print("Encounter tracker checks passed.")
    return
end
if arg[1] == "--raid-expansion-controls" then
    UI.state.tab = "Raids"
    UI.raidView.groupByExpansion = true
    UI.Refresh()
    local function Button(text)
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.text and object.text:GetText() == text
                and object:IsVisible() then return object end
        end
        error("Missing button: " .. text)
    end
    local function Group(node)
        for _, object in ipairs(objects) do
            if object.group == node and object:IsVisible() then return object end
        end
        error("Missing expansion: " .. node.name)
    end
    local raids = Group(catalog[1].children[1])
    assert(raids.cells[1]:GetText() == "1/2",
        "A watched raid's expansion must include its unwatched bosses")
    assert(raids.cells[2]:GetText() == "Unknown", "Missing raid snapshots must not look like zero")
    local dungeons = Group(catalog[2].children[1])
    assert(not dungeons.cells[1] or not dungeons.cells[1]:IsShown(), "Dungeon groups must not claim loot")
    raids.scripts.OnClick(raids)
    assert(Group(catalog[1].children[1]).cells[1]:GetText() == "1/2")
    env.time = function() return 110001 end
    UI.Refresh()
    assert(Group(catalog[1].children[1]).cells[1]:GetText() == "0/2", "Expired loot locks must stop counting")

    local groupButton, sort = Button("Group by expansion"), Button("Sort: Name")
    local scroll = assert(env.AshoholicLiveRaidMatrix)
    local function CheckAlignment()
        assert(groupButton.points[2] + groupButton:GetWidth() == scroll:GetWidth(),
            "The controls must end at the watched-character header's right edge")
    end
    assert(groupButton.checkboxState and sort:GetWidth() < 152 and #sort.arrow == 6)
    for index, strip in ipairs(sort.arrow) do
        assert(strip.points[1] == "CENTER" and strip:GetWidth() == index * 2 - 1,
            "The sort arrow must be a centered, filled triangle")
    end
    local nameY = sort.arrow[1].points[5]
    sort.scripts.OnClick(sort)
    assert(sort.text:GetText() == "Sort: iLvl" and sort.arrow[1].points[5] ~= nameY)
    sort.scripts.OnClick(sort)
    assert(sort.arrow[1].points[5] == nameY)
    CheckAlignment()
    Button("Hide selection").scripts.OnClick(Button("Hide selection"))
    CheckAlignment()
    UI.frame:SetSize(1520, 920)
    CheckAlignment()
    groupButton.scripts.OnClick(groupButton)
    assert(not groupButton.checkboxState)
    local focus = UI.frame.focusButton
    local initialY = focus.chevron[1].points[5]
    focus.scripts.OnClick(focus)
    assert(UI.state.raidsFocus and focus.chevron[1].points[5] ~= initialY,
        "The compact focus control must change direction when cards are hidden")
    focus.scripts.OnEnter(focus)
    assert(table.concat(env.GameTooltip.lines, " "):find("Show currency cards", 1, true))
    focus.scripts.OnClick(focus)
    assert(not UI.state.raidsFocus and focus.chevron[1].points[5] == initialY)
    print("Raid expansion and control checks passed.")
    return
end
if arg[1] == "--dungeon-counter" then
    local now = 100000
    env.time = function() return now end
    roster[1].dungeonHour = {
        cap = 10, updatedAt = now - 20,
        entries = { { endsAt = now + 245, cleared = true }, { endsAt = now + 65, cleared = true },
            { endsAt = now + 185, cleared = true }, { endsAt = now + 125, cleared = true },
            { endsAt = now - 1, cleared = true } },
    }
    roster[2].dungeonHour = { cap = 5, updatedAt = now, entries = {} }
    roster[1].characters[1].dungeons = { updatedAt = now - 10, entries = {
        { name = "Stormwind Stockade", dead = 1, total = 5, cleared = false },
        { name = "Gnomeregan", dead = 4, total = 4, cleared = true },
    } }
    UI.state.tab = "Raids"
    UI.ReadModel(true)
    UI.Refresh()
    local toggle
    for _, object in ipairs(objects) do
        if object.kind == "Button" and object.text and object.text:GetText() == "Dungeon widget"
            and object:IsVisible() then toggle = object end
    end
    assert(toggle, "The Raids tab must offer the counter")
    assert(toggle.checkbox and not toggle.checkboxState and toggle.parent.subtitle:GetText() == "",
        "The widget toggle must show its disabled state without a subtitle")
    local function CheckControls()
        local names = { "Encounter widget", "Dungeon widget", "Compact columns", "Hide selection" }
        local controls = {}
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.text and object:IsVisible() then
                for index, name in ipairs(names) do
                    if object.text:GetText() == name then controls[index] = object end
                end
            end
        end
        for index = 1, #names do
            local button = assert(controls[index], names[index] .. " must be visible")
            assert(button:GetWidth() == 164 and button.text:GetStringWidth() <= button.text:GetWidth(),
                names[index] .. " must fit inside the shared button width")
            if index > 1 then
                assert(button.points[2] == controls[index - 1].points[2] + 172,
                    "Raid controls must follow the requested order with equal spacing")
            end
        end
        assert(toggle.parent.heading:GetStringWidth() <= controls[1].points[2] - 8,
            "The heading must not overlap the controls")
        local focus = UI.frame.focusButton
        assert(focus:IsVisible() and focus:GetWidth() == 26
            and focus.points[2] == toggle.parent.points[2] + controls[4].points[2] + 172)
    end
    CheckControls()
    UI.state.fontDelta = 20
    UI.ApplyAppearance()
    UI.Refresh()
    CheckControls()
    UI.frame:SetSize(1520, 920)
    CheckControls()
    UI.state.sidebarCollapsed = true
    UI.Refresh()
    CheckControls()
    UI.state.sidebarCollapsed = false
    UI.frame:SetSize(1320, 720)
    UI.state.fontDelta = 0
    UI.ApplyAppearance()
    UI.Refresh()
    toggle.scripts.OnClick(toggle)
    assert(toggle.checkboxState, "The widget toggle must show its enabled state")
    local counter = assert(env.AshoholicDungeonCounter)
    assert(counter:IsShown() and counter.count:GetText() == "Dungeons: 4/10*")
    assert(counter.nextSlot:GetText() == "Next slots: 1m, 2m, 3m")
    assert(counter.bossRows[1]:GetText() == "The Stockade - 1/5")
    assert(counter.bossRows[2]:GetText() == "Gnomeregan - Cleared")
    roster[1].characters[1].dungeons.entries[1].name = "Deadmines"
    UI.ReadModel(true)
    UI.RefreshDungeonCounter()
    assert(counter.bossRows[1]:GetText() == "The Deadmines - 1/5",
        "The dungeon widget must show the familiar catalogue name for a known map name.")
    roster[1].characters[1].dungeons.entries[1].name = "Sunken Temple"
    UI.ReadModel(true)
    UI.RefreshDungeonCounter()
    assert(counter.bossRows[1]:GetText() == "Sunken Temple - 1/5")
    roster[1].characters[1].dungeons.entries[1].name = "The Escape From Durnholde"
    UI.ReadModel(true)
    UI.RefreshDungeonCounter()
    assert(counter.bossRows[1]:GetText() == "The Escape From Durnholde - 1/5")
    roster[1].characters[1].dungeons.entries[1].name = "Stormwind Stockade"
    UI.ReadModel(true)
    UI.RefreshDungeonCounter()
    assert(counter:GetHeight() == 81)
    counter.scripts.OnEnter(counter)
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Slot 4: 4m", 1, true))
    counter.compact.scripts.OnClick(counter.compact)
    assert(not counter.bossRows[1]:IsShown() and counter:GetHeight() == 47)
    assert(dashboard.raidView.dungeonCounter.compact)
    counter.compact.scripts.OnClick(counter.compact)
    assert(counter.bossRows[1]:IsShown() and counter:GetHeight() == 81)
    UI.frame:Hide()
    assert(counter:IsVisible(), "The counter must remain visible after closing the dashboard")
    now = now + 246
    counter.scripts.OnUpdate(counter, 1)
    assert(counter.count:GetText() == "Dungeons: 0/10*" and counter.nextSlot:GetText() == "Next slots: --")
    counter.scripts.OnEnter(counter)
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Dungeon saves received", 1, true))
    counter.scripts.OnClick(counter, "RightButton")
    counter.scripts.OnDragStart(counter)
    assert(not counter.dragging and dashboard.raidView.dungeonCounter.locked)
    counter.scripts.OnClick(counter, "RightButton")
    env.UIParent.GetCenter = function() return 960, 540 end
    counter.GetCenter = function() return 1010, 620 end
    counter.scripts.OnDragStart(counter)
    assert(counter.dragging)
    counter.scripts.OnDragStop(counter)
    assert(dashboard.raidView.dungeonCounter.x == 50 and dashboard.raidView.dungeonCounter.y == 80)
    assert(dashboard.raidView.dungeonCounter.shown)
    roster[1].dungeonHour = nil
    roster[1].characters[1].dungeons.entries = {}
    UI.ReadModel(true)
    UI.RefreshDungeonCounter()
    assert(counter.count:GetText() == "Dungeons: Unknown")
    assert(counter.bossRows[1]:GetText() == "None" and not counter.bossRows[2]:IsShown())
    assert(counter:GetHeight() == 64)
    roster[1].characters[1].dungeons = nil
    UI.ReadModel(true)
    UI.RefreshDungeonCounter()
    assert(counter.bossRows[1]:GetText() == "Unknown")
    toggle.scripts.OnClick(toggle)
    assert(not counter:IsShown() and not dashboard.raidView.dungeonCounter.shown and not toggle.checkboxState)
    print("Floating dungeon counter checks passed.")
    return
end
if arg[1] == "--dungeon-info" then
    roster[1].dungeonHour = {
        cap = 10, updatedAt = 99900,
        entries = { { name = "Test dungeon", endsAt = 100060, cleared = false },
            { name = "Old dungeon", endsAt = 99999, cleared = true } },
    }
    roster[1].characters[1].dungeons = {
        updatedAt = 99900, held = true,
        entries = { { name = "Test dungeon", dead = 2, total = 4, cleared = false } },
    }
    UI.state.tab = "Raids"
    UI.ReadModel(true)
    UI.Refresh()
    local header, boss, summary
    for _, object in ipairs(objects) do
        if object.instance == dungeonInstance and object:IsVisible() then
            if object.boss then boss = object else header = object end
        end
        if object.kind == "FontString" and object:GetText() == "Dng: 1/10*" and object:IsVisible() then
            summary = object
        end
    end
    assert(summary and header and header.cells[1]:GetText() == "2/4")
    assert(boss and boss.cells[1]:GetText():find("Tracked", 1, true))
    roster[1].characters[1].dungeons.entries[2] = {
        name = "Test dungeon", dead = 4, total = 4, cleared = true,
    }
    UI.ReadModel(true)
    UI.Refresh()
    assert(header.cells[1]:GetText() == "Unknown", "Ambiguous names must not claim dungeon progress")
    roster[1].characters[1].dungeons.entries = {}
    UI.ReadModel(true)
    UI.Refresh()
    assert(header.cells[1]:GetText() == UI.GREEN .. "Not saved|r",
        "A complete empty list must show Not saved in green")
    local group = UI.EncounterCatalog()[2].children[1]
    group.children[2] = { key = "Dungeons:stockade", name = "The Stockade", kind = "Dungeons", bosses = {} }
    roster[1].characters[1].dungeons.entries = {
        { name = "Stormwind Stockade", dead = 1, total = 5, cleared = false },
    }
    UI.ReadModel(true)
    UI.Refresh()
    assert(header.cells[1]:GetText() == UI.GREEN .. "Not saved|r",
        "A dungeon missing from a fully recognised list is not saved")
    group.children[2] = nil
    roster[1].characters[1].dungeons.entries = {
        { name = "Another dungeon", dead = 1, total = 3, cleared = false },
        { dead = 0, total = 3, cleared = false },
    }
    UI.ReadModel(true)
    UI.Refresh()
    assert(header.cells[1]:GetText() == "Unknown", "An unmatched or unnamed save must remain unknown")
    roster[1].characters[1].dungeons = nil
    UI.ReadModel(true)
    UI.Refresh()
    assert(header.cells[1]:GetText() == "Unknown", "Missing observations must remain unknown")
    print("Dungeon account and character display checks passed.")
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
if arg[1] == "--roster-refresh" then
    local page = env.AshoholicLiveRosterScroll.parent
    local function CheckRows()
        local expected, count = {}, 0
        for _, account in ipairs(UI.model.accounts) do
            if account.visible and not account.collapsed then
                for _, character in ipairs(account.characters) do expected[character] = true end
            end
        end
        for _, row in ipairs(page.rows) do
            if row:IsShown() and row.character then
                assert(expected[row.character], "Every visible row must show a distinct expected character.")
                expected[row.character] = nil
                count = count + 1
            end
        end
        assert(next(expected) == nil, "Overlapping refreshes must not lose characters from expanded accounts.")
        assert(count == 14, "The regression must retain the full multi-account roster.")
    end
    CheckRows()
    local originalRefreshTip = UI.RefreshTip
    for _, refreshFrom in ipairs({ "first", "last" }) do
        UI.frame.maximizeButton.scripts.OnClick(UI.frame.maximizeButton)
        local nested = false
        UI.RefreshTip = function(widget)
            local character = widget.parent and widget.parent.character
            if not nested and character and character.account == UI.model.accounts[1]
                and (refreshFrom == "first" or character.name == "Alt12") then
                nested = true
                UI.Refresh()
            end
            return originalRefreshTip(widget)
        end
        UI.Refresh()
        UI.RefreshTip = originalRefreshTip
        assert(nested, "The maximize/restore regression must trigger an overlapping row refresh.")
        CheckRows()
    end
    print("Overlapping roster refresh and maximize/restore checks passed.")
    return
end
if arg[1] == "--roster-detail-resize" then
    UI.state.tab = "Roster"
    UI.Refresh()
    UI.frame:SetSize(1520, 920)
    local detailButtons = {}
    for _, object in ipairs(objects) do
        if object.kind == "Button" and object.text and object.parent and object.parent:GetWidth() == 332 then
            local label = object.text:GetText()
            if label == "Inventory" or label == "Equipment" then detailButtons[label] = object end
        end
    end
    for _, label in ipairs({ "Inventory", "Equipment" }) do
        local button = assert(detailButtons[label], "Roster detail must include " .. label)
        assert(button:GetHeight() == 25 and button.anchors.BOTTOMLEFT and not button.anchors.TOPLEFT,
            label .. " must retain one bottom anchor and its normal height after resizing.")
    end
    local detail = detailButtons.Inventory.parent
    local scroll = env.AshoholicLiveRosterScroll
    local bar = env.AshoholicLiveRosterScrollScrollBar
    local page = scroll.parent
    local contentHeight = 0
    for _, account in ipairs(UI.model.accounts) do
        if account.visible then
            contentHeight = contentHeight + 28
            if not account.collapsed then
                contentHeight = contentHeight + #account.characters * (page.rows[1]:GetHeight() + UI.state.rowGap)
            end
        end
    end
    page:SetHeight(84 - UI.PAGE_CONTENT_BOTTOM + contentHeight)
    page.Refresh()
    assert(detail:GetWidth() == 332 and scroll:GetWidth() + 6 + bar:GetWidth() == detail.points[2] - 12,
        "The detail panel must retain scrollbar clearance even when the content exactly fits.")
    page:SetHeight(page:GetHeight() - 1)
    page.Refresh()
    assert(detail:GetWidth() == 332 and scroll:GetWidth() + 6 + bar:GetWidth() == detail.points[2] - 12,
        "With scrolling, the scrollbar should end 12 pixels before the unchanged detail panel.")
    print("Roster detail button resize checks passed.")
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
    assert(env.AshoholicLiveRosterScroll:GetWidth() == 924)
    local viewports = {
        { "Activities", "AshoholicActivityScroll", 711, 986 },
        { "Progression", "AshoholicProgressionScroll", 711, 619 },
        { "Raids", "AshoholicLiveRaidMatrix", 609, 902 },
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
    assert(env.AshoholicLiveRaidMatrix:GetHeight() == 661, "Focus must retain its extra height")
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
    local main = UI.frame
    assert(main.frameStrata == "DIALOG" and frame.frameStrata == "DIALOG"
        and main.toplevel and frame.toplevel,
        "The dashboard and Settings must share a layer and raise on interaction.")
    local title
    for _, object in ipairs(objects) do
        if object.parent == main and object.scripts.OnDragStart and object.scripts.OnDragStop then
            title = object
            break
        end
    end
    assert(title, "The dashboard title drag handle must exist.")
    for _, entry in ipairs({ { main, title }, { frame, frame.dragHandle } }) do
        local window, drag = entry[1], entry[2]
        local raised = window.raiseCount or 0
        window.scripts.OnMouseDown(window)
        drag.scripts.OnMouseDown(drag)
        drag.scripts.OnDragStart(drag)
        assert(window.raiseCount == raised + 3, "Clicking or dragging a window must raise it.")
        drag.scripts.OnDragStop(drag)
    end
    local navigationBar = env.AshoholicSettingsNavigationScrollBar
    local _, relative, relativePoint, barX = navigationBar:GetPoint()
    assert(relative == frame.navScroll and (relativePoint == "TOPRIGHT" or relativePoint == "BOTTOMRIGHT"))
    local searchRight = frame.searchBackground.points[2] + frame.searchBackground:GetWidth()
    local buttonRight = frame.navScroll.points[2] + frame.nav.Appearance:GetWidth()
    Near(searchRight, buttonRight)
    local clearLeft = searchRight - 1 - frame.searchClear:GetWidth()
    assert(frame.search.points[2] + frame.search:GetWidth() <= clearLeft,
        "The narrower search field must still leave room for its clear button.")
    assert(frame:GetWidth() == 1040 and frame:GetHeight() == 720,
        "Settings must load its saved normal dimensions")
    assert(not navigationBar:IsShown() and frame.navScroll:GetWidth() == frame.navigation:GetWidth() - 16,
        "When scrolling is unnecessary, navigation controls must fill the sidebar with equal padding.")
    frame:SetSize(1040, 600)
    assert(not navigationBar:IsShown()
        and frame.navScroll:GetWidth() == frame.navigation:GetWidth() - 16
        and frame.nav.Appearance:GetWidth() == frame.navScroll:GetWidth()
        and frame.nav.Appearance.text:GetWidth() == frame.navScroll:GetWidth() - 18
        and frame.searchBackground:GetWidth() == frame.navScroll:GetWidth(),
        "The shorter grouped navigation must fit even at minimum height.")
    frame:SetSize(1040, 720)
    assert(not navigationBar:IsShown() and frame.nav.Appearance:GetWidth() == frame.navigation:GetWidth() - 16
        and frame.searchBackground:GetWidth() == frame.nav.Appearance:GetWidth(),
        "The search and buttons must expand again after the scrollbar disappears.")
    local point, _, relativePoint, x, y = frame:GetPoint()
    assert(point == "TOPLEFT" and relativePoint == "TOPLEFT" and x == 48 and y == -40)
    local corner = frame.resizeHandles[4]
    local tabWidths, nextTabX = {}, 222
    for index, tab in ipairs(frame.sectionTabs) do
        tabWidths[index] = tab:GetWidth()
        assert(tab.points[2] == nextTabX, "Primary tabs must start at the content edge with even spacing.")
        nextTabX = nextTabX + tab:GetWidth() + 8
    end
    assert(tabWidths[2] > tabWidths[1] and tabWidths[2] > tabWidths[3],
        "Longer primary tab labels must have more room.")
    local theme, fontSize = UI.CaptureTheme(), UI.state.fontDelta
    local scale = frame:GetScale()
    corner.scripts.OnMouseDown(corner, "LeftButton")
    assert(frame.sizingCorner == "BOTTOMRIGHT")
    frame:SetSize(1220, 820)
    local accounts = env.AshoholicSettingsAccounts
    assert(accounts:GetHeight() == 550 and accounts:GetWidth() == 664,
        "Resizing must keep account rows compact while expanding the viewport vertically")
    nextTabX = 222
    for index, tab in ipairs(frame.sectionTabs) do
        assert(tab:GetWidth() == tabWidths[index] and tab.points[2] == nextTabX,
            "Resizing must keep primary tabs fixed and left-aligned.")
        nextTabX = nextTabX + tab:GetWidth() + 8
    end
    local current
    for _, object in ipairs(objects) do
        if object.account and object.account.isCurrent and object.characters then current = object end
    end
    assert(current and current:GetWidth() == 664 and current.name:GetWidth() == 181)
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
    assert(gallery:GetHeight() == frame:GetHeight() - 260)
    local thirdCard
    for _, object in ipairs(objects) do
        if object.value == UI.THEMES[3].name and object.parent == gallery.child then thirdCard = object end
    end
    local columns = math.max(2, math.floor((gallery:GetWidth() + 10) / 320))
    assert(thirdCard and math.abs(thirdCard.points[2] - 2 * (gallery:GetWidth() + 10) / columns) < 0.001,
        "A wider gallery must use more than the original two columns")
    Click(maximize)
    assert(frame:GetWidth() == 1220 and frame:GetHeight() == 820)
    point, _, relativePoint, x, y = frame:GetPoint()
    assert(point == "TOPLEFT" and relativePoint == "TOPLEFT" and x == 48 and y == -40)

    UI.ShowSettings("Customize Theme")
    local customizeBody = UI.Settings.bodies["Customize Theme"]
    assert(frame.sectionTabs[1].points[2] == customizeBody.points[2]
        and frame.sectionTabs[2]:GetWidth() > frame.sectionTabs[1]:GetWidth(),
        "Appearance tabs must align with the editor and leave room for Customize Theme.")
    local secondaryTabs = 0
    for _, object in ipairs(objects) do
        if object.parent == customizeBody and object.text
            and (object.text:GetText() == "Colors" or object.text:GetText() == "Fonts"
                or object.text:GetText() == "Layout") then
            secondaryTabs = secondaryTabs + 1
            assert(object:GetWidth() < frame.sectionTabs[1]:GetWidth() and object:GetHeight() == 24,
                "Appearance sub-tabs must be smaller than the primary tabs.")
        end
    end
    assert(secondaryTabs == 3, "All three Appearance sub-tabs must remain available.")
    assert(UI.Settings.bodies["Customize Theme"].points[3] == -136,
        "Tabbed settings content must have space below the tabs")
    UI.UpdateScrollBarVisibility(gallery, 100)
    assert(not env.AshoholicThemeGalleryScrollBar:IsShown(),
        "A hidden section's scrollbar must not intercept clicks")
    assert(env.AshoholicThemeEditor:GetHeight() == 506)
    UI.state.fontDelta = 2
    UI.ApplyAppearance()
    assert(env.AshoholicThemeEditor:GetHeight() == 504,
        "Larger footer text must reserve space instead of overlapping the editor buttons")
    UI.state.fontDelta = fontSize
    UI.ApplyAppearance()
    UI.ShowSettings("Help")
    for _, tab in ipairs(frame.sectionTabs) do assert(not tab:IsShown()) end
    assert(env.AshoholicSettingsHelp:GetHeight() == 640)
    assert(env.AshoholicSettingsHelp.child:GetWidth() == 984)
    UI.ShowSettings("Themes")
    frame:SetSize(900, 600)
    assert(gallery.child:GetHeight() > gallery:GetHeight()
        and gallery:GetWidth() == frame:GetWidth() - 236 - 16
        and env.AshoholicThemeGalleryScrollBar:IsShown(),
        "A scrolling gallery must reserve space for its right-aligned scrollbar.")
    local appearance = UI.CaptureTheme()
    for index = 1, 12 do
        UI.customThemes[index] = { id = index, name = "Test " .. index, appearance = UI.Clone(appearance) }
    end
    UI.Settings.bodies.Themes.Refresh()
    local customCard
    for _, object in ipairs(objects) do
        if object.parent == gallery.child and object.theme and object.theme.id == 1 then customCard = object end
    end
    assert(customCard and not customCard.mouseEnabled and not customCard.star.mouseEnabled,
        "Off-screen theme cards and their action buttons must not capture clicks.")
    gallery:SetVerticalScroll(customCard.scrollTop + 50)
    gallery.scripts.OnVerticalScroll(gallery, gallery:GetVerticalScroll())
    assert(customCard.mouseEnabled and customCard.hitInsets[3] == 50
        and customCard.star.mouseEnabled and customCard.star.hitInsets[3] == 8,
        "Partially visible cards and their actions must clip independently.")
    assert(not thirdCard.mouseEnabled, "Default cards scrolled out of view must not capture clicks.")
    gallery:SetVerticalScroll(0)
    gallery.scripts.OnVerticalScroll(gallery, 0)
    assert(thirdCard.mouseEnabled and not customCard.star.mouseEnabled,
        "Scrolling back must restore visible card interaction.")
    for index = 1, 12 do UI.customThemes[index] = nil end
    UI.Settings.bodies.Themes.Refresh()
    frame:SetSize(900, 1200)
    assert(gallery.child:GetHeight() <= gallery:GetHeight()
        and gallery:GetWidth() == frame:GetWidth() - 236
        and not env.AshoholicThemeGalleryScrollBar:IsShown(),
        "The gallery must reclaim the scrollbar lane when all cards fit.")
    frame:SetSize(1220, 820)
    UI.ShowSettings("Roster Columns")
    local columnsScroll = env.AshoholicRosterColumnsScroll
    local needsScroll = columnsScroll.child:GetHeight() > columnsScroll:GetHeight()
    assert(columnsScroll:GetWidth() == 664 - (needsScroll and 16 or 0),
        "The roster column list must retain its compact width.")
    UI.ShowSettings("Alerts")
    for _, tab in ipairs(frame.sectionTabs) do assert(not tab:IsShown()) end
    UI.ShowSettings("Sync")
    assert(env.AshoholicSyncPage:GetHeight() == 630)
    assert(env.AshoholicSyncPage:GetWidth() + 16 == 664,
        "A scrolling Sync page must retain its compact width and reserve the scrollbar lane.")
    for _, section in ipairs({ "Roster Columns", "Accounts", "Sync", "Customize Theme" }) do
        frame:SetSize(900, 820)
        UI.ShowSettings(section)
        local body = UI.Settings.bodies[section]
        assert(body:GetWidth() == 664, section .. " must use the minimum-window content width.")
        local scroll = section == "Roster Columns" and env.AshoholicRosterColumnsScroll
            or section == "Accounts" and env.AshoholicSettingsAccounts
            or section == "Sync" and env.AshoholicSyncPage
            or env.AshoholicThemeEditor
        local compactWidth = scroll:GetWidth()
        frame:SetSize(1220, 820)
        assert(body:GetWidth() == 664 and scroll:GetWidth() == compactWidth,
            section .. " must not widen its controls when Settings gets wider.")
    end
    UI.ShowSettings("Sync")
    frame.search:SetText("font")
    frame.search.scripts.OnTextChanged(frame.search)
    assert(frame.searchResults:GetHeight() == 640
        and frame.searchResults.rows[1]:GetWidth() == frame.searchResults:GetWidth())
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
    local defaultHeight = math.max(600, 6 * 38 + 180)
    assert(frame:GetWidth() == 900 and frame:GetHeight() == defaultHeight)
    assert(settingsGeometry.width == 900 and settingsGeometry.height == defaultHeight)
    assert(frame.navScroll:GetHeight() >= frame.navList:GetHeight(),
        "The default Settings height must fit every sidebar entry.")
    Near(frame:GetScale(), scale)
    point, _, relativePoint, x, y = frame:GetPoint()
    assert(point == "TOPLEFT" and relativePoint == "TOPLEFT" and x == 48 and y == -40,
        "Reset size must preserve normal placement")
    frame:SetSize(900, 600)
    frame.minimumSizeDrift = true
    corner.scripts.OnMouseDown(corner, "LeftButton")
    corner.scripts.OnMouseUp(corner, "LeftButton")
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
    for _, key in ipairs({ "ash", "shard", "essence", "artisan", "gold" }) do
        assert(UI.state.numberFormats[key] == "compact")
    end
    assert(UI.state.goldDenominations == "icons" and not UI.state.rosterGoldDenominations)
    UI.state.numberFormats = { ash = "full", shard = "full", essence = "full", artisan = "full", gold = "full" }
    UI.state.goldDenominations = "letters"
    UI.state.rosterGoldDenominations = true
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
    assert(UI.FormatCopper(123456789, false, true) == "12.345Kg")
    UI.state.goldDenominations = "icons"
    assert(UI.FormatCopper(9999, false, true):find("UI%-GoldIcon"))
    toggle.scripts.OnClick(toggle)
    assert(UI.state.rosterGoldDenominations)
    toggle.scripts.OnClick(toggle)
    assert(not UI.state.rosterGoldDenominations)
    UI.Settings.sections["Numbers & Currency"].reset()
    for _, key in ipairs({ "ash", "shard", "essence", "artisan", "gold" }) do
        assert(UI.state.numberFormats[key] == "compact")
    end
    assert(UI.state.goldDenominations == "icons" and not UI.state.rosterGoldDenominations)
    assert(UI.FormatCurrency(23106000000, "ash") == "23.106B")
    assert(UI.FormatCurrency(999999, "ash") == "999.999K")
    assert(UI.FormatCurrency(999999.9, "ash") == "1.000M")
    assert(UI.FormatCurrency(-999999, "ash") == "-999.999K")
    assert(UI.FormatCurrency(999, "ash") == "999")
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
        if object.text and object.text:GetText() == "Custom" then custom = object end
    end
    assert(first and second and custom)
    local equipmentDescription, identityHelp, reviewHeading, fullButton
    for _, object in ipairs(objects) do
        if object.textValue == "Last-observed equipped items and character stats" then equipmentDescription = object end
        if object.textValue and object.textValue:find("Character exchanges include identity", 1, true) then identityHelp = object end
        if object.textValue == "5. REVIEW AND START" then reviewHeading = object end
        if object.text and object.text:GetText() == "Full sync" then fullButton = object end
    end
    assert(equipmentDescription and identityHelp and reviewHeading and fullButton)
    local customPanel = equipmentDescription.parent
    local function CheckCustomLayout()
        assert(-identityHelp.points[3] >= -equipmentDescription.points[3] + equipmentDescription:GetHeight(),
            "Identity explanation must follow the Equipment description")
        assert(customPanel:GetHeight() >= -identityHelp.points[3] + identityHelp:GetHeight(),
            "Custom panel must contain the identity explanation")
        assert(-reviewHeading.points[3] >= -customPanel.points[3] + customPanel:GetHeight(),
            "Review heading must follow the Custom panel")
    end
    custom.scripts.OnClick(custom)
    CheckCustomLayout()
    local originalHeight = equipmentDescription.GetStringHeight
    equipmentDescription.GetStringHeight = function() return 54 end
    UI.Settings.bodies.Sync.Refresh()
    CheckCustomLayout()
    equipmentDescription.GetStringHeight = originalHeight
    fullButton.scripts.OnClick(fullButton)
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
    local helpScroll = env.AshoholicSettingsHelp
    local generateTop = helpScroll.child:GetTop() - generate:GetTop()
    helpScroll:SetVerticalScroll(generateTop + 8)
    helpScroll.scripts.OnVerticalScroll(helpScroll, helpScroll:GetVerticalScroll())
    assert(generate.mouseEnabled and generate.hitInsets[3] == 8,
        "A partly visible diagnostics button must clip only its hidden portion.")
    helpScroll:SetVerticalScroll(generateTop - 20)
    helpScroll.scripts.OnVerticalScroll(helpScroll, helpScroll:GetVerticalScroll())
    assert(generate.mouseEnabled and generate.hitInsets[3] == 0,
        "Scrolling the diagnostics button fully into view must restore its hit area.")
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
    assert(presenceChecks == 1, "Opening the recipient picker must start availability checks.")
    picker.scripts.OnUpdate(picker, 0.5)
    assert(presenceChecks == 1, "Availability checks should not run every frame.")
    picker.scripts.OnUpdate(picker, 0.5)
    assert(presenceChecks == 2)
    picker.scripts.OnUpdate(picker, 9)
    assert(presenceChecks == 3, "The open picker must keep checking availability.")
    assert(Row("Alt").peerAccount == "Account two")
    assert(Row("Ambiguous").peerAccount == "Unknown account")
    assert(Row("Stranger").peerAccount == "Unknown account")
    assert(not Row("Untrusted-Realm"), "Only trusted characters can be selected")
    assert(not Row("Alt").onlineBadge:IsShown(), "Unknown presence must not be presented as online")
    onlinePeers[PeerKey("Alt")] = true
    UI.Settings.bodies.Sync.Refresh()
    assert(Row("Alt").onlineBadge:IsShown() and Row("Alt").onlineText:GetText() == "Online")
    assert(not Row("Stranger").onlineBadge:IsShown(), "Online status must use the complete peer identity")
    local badge = Row("Alt").onlineBadge
    UI.ApplyAppearance()
    assert(badge.backdropColor[2] == 0.11 and badge.backdropBorderColor[2] == 0.75,
        "Theme repaint must preserve the contrasting presence badge")
    onlinePeers[PeerKey("Alt")] = nil
    responsivePeers[PeerKey("Alt")] = true
    UI.Settings.bodies.Sync.Refresh()
    assert(Row("Alt").onlineBadge:IsShown() and Row("Alt").onlineText:GetText() == "Online",
        "A recent addon reply must show an Online badge.")
    Row("Alt").scripts.OnEnter(Row("Alt"))
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Replied since this window opened", 1, true),
        "The tooltip must explain that the online status can be stale.")
    Row("Alt").scripts.OnLeave(Row("Alt"))
    responsivePeers[PeerKey("Alt")] = nil
    UI.Settings.bodies.Sync.Refresh()
    assert(not Row("Alt").onlineBadge:IsShown(), "A departed peer must lose its online badge")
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
    assert(presenceCancels == 1, "Closing the picker must cancel unsent availability checks.")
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
    local choose, manage, start, openMonitor, trustInstruction, reciprocalInstruction
    for _, object in ipairs(objects) do
        if object:IsVisible() then
            assert(object:GetText() ~= "OFFLINE MERGE", "The retired offline merge should not appear")
            if object:GetText() == "Enter the online character's name, then click Trust." then
                trustInstruction = object
            end
            if object:GetText() == "On the other account, open Settings > Accounts & Sharing > Sync, enter Hero and click Trust. Both must stay online." then
                reciprocalInstruction = object
            end
            if object.text and object.text:GetText() == "Choose characters..." then choose = object end
            if object.text and object.text:GetText() == "Manage sync characters..." then manage = object end
            if object.text and object.text:GetText() == "Start sync" then start = object end
            if object.text and object.text:GetText() == "Open monitor" then openMonitor = object end
        end
    end
    assert(choose and manage and start and openMonitor and start.disabled)
    local outer = env.AshoholicSyncPage
    local function ScrollToButton(button, clippedTop)
        local top = outer.child:GetTop() - button:GetTop()
        outer:SetVerticalScroll(top + (clippedTop or -40))
        outer.scripts.OnVerticalScroll(outer, outer:GetVerticalScroll())
    end
    assert(not start.mouseEnabled and not openMonitor.mouseEnabled,
        "Sync actions below the viewport must not intercept clicks.")
    ScrollToButton(openMonitor)
    assert(openMonitor.mouseEnabled and openMonitor.hitInsets[3] == 0
        and openMonitor.hitInsets[4] == 0, "A visible Monitor button must accept mouse input after scrolling.")
    openMonitor.scripts.OnClick(openMonitor)
    assert(env.AshoholicSyncMonitor:IsShown(), "The monitor must open even with no exchanges.")
    env.AshoholicSyncMonitor:Hide()
    outer:SetVerticalScroll(0)
    outer.scripts.OnVerticalScroll(outer, 0)
    assert(trustInstruction and reciprocalInstruction, "Sync instructions should show character names without realms")
    local trustInput, trustButton
    for _, object in ipairs(objects) do
        if object.kind == "EditBox" and object.parent and object.parent.parent == env.AshoholicSyncPage.child then
            trustInput = object
        elseif object.text and object.text:GetText() == "Trust" and object.parent == env.AshoholicSyncPage.child then
            trustButton = object
        end
    end
    assert(trustInput and trustButton and trustInput.scripts.OnEnterPressed)
    trustInput:SetText("Newfriend")
    trustInput:SetFocus()
    trustInput.scripts.OnEnterPressed(trustInput)
    assert(trustedPeers["newfriend-realm"] == "Newfriend" and not trustInput:HasFocus(),
        "Enter must trust the typed character and clear focus just like the button.")
    local oldTrust = addon.Sync.Trust
    addon.Sync.Trust = function() error("Invalid test character") end
    trustInput:SetFocus()
    trustInput.scripts.OnEnterPressed(trustInput)
    assert(trustInput:HasFocus() and UI.settingsFrame.status:GetText():find("Invalid test character", 1, true),
        "Enter must retain focus and show the same trust errors.")
    addon.Sync.Trust = oldTrust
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
    assert(row.peerTarget == "Friend" and row.text:GetText() == "Friend",
        "The sync picker must hide realm names without changing the saved peer key.")
    row.scripts.OnEnter(row)
    assert(not table.concat(env.GameTooltip.lines, "\n"):find("OtherRealm", 1, true),
        "The sync recipient tooltip must not show the realm.")
    row.scripts.OnLeave(row)
    row.scripts.OnClick(row)
    apply.scripts.OnClick(apply)
    assert(not start.disabled, "Selecting a trusted peer must enable start")
    ScrollToButton(start, 8)
    assert(start.mouseEnabled and start.hitInsets[3] == 8,
        "A partly visible Start button must clip only the hidden portion.")
    ScrollToButton(start)
    assert(start.mouseEnabled and start.hitInsets[3] == 0 and start.hitInsets[4] == 0,
        "A selected peer's visible Start button must accept mouse input after scrolling.")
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
    assert(not reviewRow.sync and reviewRow.action.text:GetText() == "Remove",
        "The manager should offer trust controls, not a separate sync button.")
    env.AshoholicSyncReview:Hide()
    local function Button(text)
        for _, object in ipairs(objects) do
            if object.text and object.text:GetText() == text and object.scripts.OnClick and object:IsVisible() then
                return object
            end
        end
        error("Missing sync button: " .. text)
    end
    local fullOption, customOption = Button("Full sync"), Button("Custom")
    assert(UI.labels[fullOption.text].color == UI.GOLD and UI.labels[customOption.text].color == UI.STYLE.buttonText,
        "Full sync must use the standard selected-choice colors.")
    customOption.scripts.OnClick()
    assert(UI.labels[fullOption.text].color == UI.STYLE.buttonText and UI.labels[customOption.text].color == UI.GOLD,
        "Custom must use the standard selected-choice colors.")
    UI.ApplyAppearance()
    assert(UI.labels[customOption.text].color == UI.GOLD,
        "Theme repaint must preserve the selected Sync choice.")
    Button("Clear selection").scripts.OnClick()
    assert(Button("Start sync").disabled, "An empty Custom selection must not start")
    local notesButton = Button("Character notes")
    assert(not notesButton.checkboxState)
    notesButton.scripts.OnClick()
    Button("Start sync").scripts.OnClick()
    assert(lastSelection == "00000001" .. string.rep("0", #Data.Schema.SYNC_CATEGORIES - 8),
        "The page must pass its exact category selection")
    local hasNames, excludedNames = false, false
    for _, object in ipairs(objects) do
        if object:IsVisible() then
            if object:GetText() == "Main, Gathering" or object:GetText() == "Gathering, Main" then hasNames = true end
            if object:GetText() == "Not included" then excludedNames = true end
        end
    end
    assert(not hasNames and excludedNames, "Unchecked account names must be shown as excluded")
    Button("Full sync").scripts.OnClick()
    Button("Start sync").scripts.OnClick()
    assert(lastSelection == nil, "Full sync must retain the full export path")
    print("In-game sync settings checks passed.")
    return
end
if arg[1] == "--soul-ash-card" then
    local card
    for _, object in ipairs(objects) do
        if object.definition and object.definition.field == "ash" then card = object end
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
if arg[1] == "--soul-shards-card" then
    local card
    for _, object in ipairs(objects) do
        if object.definition and addon.Locale.Text(object.definition.title) == "SOUL SHARDS" then card = object end
    end
    assert(card, "Soul Shards card not found")
    local account, other = roster[1], roster[2]
    local first = account.characters[1]
    local second, unknown = UI.Clone(first), UI.Clone(first)
    first.runShards, second.runShards, unknown.runShards = 24, 7, nil
    second.name, second.isPlayer = "Second", false
    unknown.name, unknown.isPlayer = "Unknown", false
    account.characters = { first, second, unknown }
    account.currencies = { shardSpendable = 100, shardBanked = 200, updatedAt = 90000 }
    other.characters[1].runShards = 900
    other.currencies = { shardSpendable = 1000, shardBanked = 1000, updatedAt = 90000 }
    local function Refresh()
        UI.ReadModel(true)
        UI.Refresh()
    end
    Refresh()
    assert(card.value:GetText() == "131", "Card must add current account Run Shards and spendable Shards")
    card.scripts.OnEnter(card)
    local lines = table.concat(env.GameTooltip.lines, "\n")
    assert(lines:find("  Run Shards: 31 *", 1, true), "Tooltip must mark unknown run observations")
    assert(lines:find("  Run Shards: 900", 1, true), "Tooltip must show each visible account's runs")
    assert(lines:find("All accounts / Spendable: 1,100", 1, true),
        "Tooltip spendable totals must exclude run and banked balances")
    account.currencies = nil
    Refresh()
    assert(card.value:GetText() == "31", "Known runs must show without a partial marker")
    second.runShards = nil
    first.runShards = nil
    Refresh()
    assert(card.value:GetText() == "Unknown", "Missing observations must not become zero")
    first.runShards = 0
    Refresh()
    assert(card.value:GetText() == "0", "An observed zero must remain known")
    first.runShards = nil
    account.currencies = { shardSpendable = 0, shardBanked = 200, updatedAt = 90000 }
    Refresh()
    assert(card.value:GetText() == "0", "A known spendable zero must remain known")
    print("Soul Shards card balances, account scope, tooltip and unknown checks passed.")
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
    local ambiguous = UI.Clone(roster[2].characters[1])
    ambiguous.name = "Ambiguous"
    roster[1].characters[#roster[1].characters + 1] = UI.Clone(ambiguous)
    roster[2].characters[#roster[2].characters + 1] = ambiguous
    trustedPeers[PeerKey("Alt")] = "Alt"
    trustedPeers[PeerKey("Ambiguous")] = "Ambiguous"
    trustedPeers[PeerKey("Stranger")] = "Stranger"
    UI.ReadModel(true)
    UI.Settings.ShowSection("Accounts")
    local removedId
    function Data.RemoveAccount(id)
        removedId = id
        for index, account in ipairs(roster) do
            if account.id == id then table.remove(roster, index); break end
        end
        if listener then listener() end
    end
    AccountRow("two").remove.scripts.OnClick()
    dialog.primary.scripts.OnClick(dialog.primary)
    assert(removedId == "two" and not trustedPeers[PeerKey("Alt")],
        "Removing an account must revoke trust for its uniquely associated characters.")
    assert(trustedPeers[PeerKey("Ambiguous")] and trustedPeers[PeerKey("Stranger")],
        "Removing an account must preserve ambiguous and unknown trust.")
    print("Account card rename, restore, removal and layout checks passed.")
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
if arg[1] == "--roster-views" then
    UI.SetColumnOrder({ "gold", "level", "location" })
    UI.state.columnWidths = { gold = 140, level = 90, location = 180 }
    UI.state.rosterSort = { { key = "gold", ascending = false } }
    local captured = UI.CaptureRosterView()
    assert(captured.columnOrder[1] == "gold" and captured.columnWidths.location == 180
        and captured.rosterSort[1].key == "gold",
        "Roster view capture must retain columns, widths and sort")
    UI.state.rosterViews = {
        [ "Custom Gold"] = captured,
    }
    assert(UI.ApplyRosterView(UI.state.rosterViews["Custom Gold"]),
        "A saved Roster view must apply")
    assert(UI.columnOrder[1] == "gold" and UI.state.columnWidths.location == 180
        and UI.state.rosterSort[1].ascending == false,
        "Applying a Roster view must restore every layout setting")
    local gear = UI.FindBuiltinRosterView("Gear")
    assert(gear and gear.columns[1] == "ilvl", "The Gear built-in Roster view must exist")
    UI.SetColumnOrder(gear.columns)
    assert(UI.columnOrder[1] == "ilvl" and UI.columnOrder[2] == "level",
        "Built-in Roster views must expose their intended column order")
    print("Roster saved-view checks passed.")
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
    local hoverGrip = page.grips[2]
    hoverGrip.scripts.OnEnter(hoverGrip)
    assert(hoverGrip.line:GetWidth() == 2 and hoverGrip.line.vertexColor[1] == UI.GOLD[1],
        "Hovering a column divider must highlight it")
    assert(env.GameTooltip:IsOwned(hoverGrip) and env.GameTooltip:NumLines() > 0,
        "The resize tooltip must still appear")
    UI.Refresh()
    assert(hoverGrip.line:GetWidth() == 2 and hoverGrip.line.vertexColor[1] == UI.GOLD[1],
        "Refreshing while hovering must preserve the highlight")
    hoverGrip.scripts.OnLeave(hoverGrip)
    assert(hoverGrip.line:GetWidth() == 1 and hoverGrip.line.vertexColor[1] == UI.MUTED[1]
        and not env.GameTooltip:IsShown(), "Leaving must restore the divider and hide its tooltip")
    env.GameTooltip:SetOwner(nil)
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
    local scroll = env.AshoholicLiveRosterScroll
    local scrollBar = env.AshoholicLiveRosterScrollScrollBar
    local oldDetail, oldSide = UI.state.detail, UI.state.sidebarSide
    UI.state.detail = false
    for _, side in ipairs({ "left", "right" }) do
        UI.state.sidebarSide = side
        UI.Refresh()
        assert(scroll:GetWidth() == page:GetWidth() and player:GetWidth() == page:GetWidth()
            and page.accountLabels[1]:GetWidth() == page:GetWidth()
            and page.headerScroll:GetWidth() == page:GetWidth()
            and page.horizontalBar:GetWidth() == page:GetWidth(),
            "Without vertical scrolling, roster rows and headers must reach the content's right edge.")
        local contentHeight = 0
        for _, account in ipairs(UI.model.accounts) do
            if account.visible then
                contentHeight = contentHeight + 28
                if not account.collapsed then
                    contentHeight = contentHeight + #account.characters * (player:GetHeight() + UI.state.rowGap)
                end
            end
        end
        page:SetHeight(84 - UI.PAGE_CONTENT_BOTTOM + contentHeight)
        page.Refresh()
        assert(scroll:GetWidth() == page:GetWidth(),
            "Rows should use the full width when the content exactly fits.")
        page:SetHeight(page:GetHeight() - 1)
        page.Refresh()
        local expectedWidth = page:GetWidth() - 6 - scrollBar:GetWidth()
        assert(scroll:GetWidth() == expectedWidth and player:GetWidth() == expectedWidth
            and page.accountLabels[1]:GetWidth() == expectedWidth
            and page.headerScroll:GetWidth() == expectedWidth
            and page.horizontalBar:GetWidth() == expectedWidth,
            "When scrolling is needed, rows must leave room for the scrollbar at the content edge.")
        assert(scrollBar.points[2] == scroll and scrollBar.points[3] == "BOTTOMRIGHT"
            and scrollBar.points[4] == 6 and expectedWidth + 6 + scrollBar:GetWidth() == page:GetWidth(),
            "The roster scrollbar's right edge must align with the content on either sidebar side.")
    end
    UI.state.detail, UI.state.sidebarSide = oldDetail, oldSide
    UI.Refresh()
    local nameWidth = player.cells[1]:GetWidth()
    local originalWidth = player:GetWidth()
    UI.ShowSettings("Tabs & Views")
    local toggle
    for _, object in ipairs(objects) do
        if object.text and object.text:GetText() == "Indent character rows" then toggle = object end
    end
    assert(toggle and not UI.state.indentRoster)
    toggle.scripts.OnClick(toggle)
    assert(UI.state.indentRoster and player.points[2] == 12
        and player.points[2] + player:GetWidth() == scroll.child:GetWidth(),
        "Indented rows must still reach the content's right edge.")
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
    local initialClassSize = ":" .. UI.state.classIconSize .. ":" .. UI.state.classIconSize .. ":"
    assert(classButton and classButton.text:GetText():find(initialClassSize, 1, true),
        "The class picker must use the current class icon size.")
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
    assert(minimapToggle:GetWidth() == 200 and body.SearchTarget("Show minimap icon").width == 200,
        "The minimap toggle and its search highlight must use the compact width.")
    local scheduled = UI.NextFrame
    UI.NextFrame = function(work) work() end
    local valueTop, titleTop, height = cards[1].value.points[3], cards[1].title.points[3], cards[1]:GetHeight()
    for size = 10, 24 do
        slider:SetValue(size)
        assert(UI.state.currencyIconSize == size)
        for _, card in ipairs(cards) do
            assert(card.icon:IsShown() and card.icon:GetWidth() == size and card.icon:GetHeight() == size
                and card.icon.texture == "Interface\\Icons\\" .. card.definition.icon)
            assert(card.title:GetText() == addon.Locale.Text(card.definition.title) and card.title.points[2] == 40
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
                elseif tab == "Activities" and object.parent.status then
                    assert(object:GetHeight() <= object.parent:GetHeight())
                elseif tab == "Trials" and object.parent.cells then
                    assert(-object.points[3] + object:GetHeight() <= object.parent:GetHeight())
                end
                found = true
            end
        end
        assert(found, tab .. " must show the selected class icon size")
    end
    local raidScroll = assert(env.AshoholicLiveRaidMatrix)
    local raidHeader
    for _, object in ipairs(objects) do
        if object.parent and object.parent.parent == raidScroll.parent
            and object:GetText() == addon.Locale.Text("encounter") then
            raidHeader = object.parent
            break
        end
    end
    assert(raidHeader and -raidScroll.points[3] >= -raidHeader.points[3] + raidHeader:GetHeight(),
        "The raid matrix must sit below the encounter header.")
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
if arg[1] == "--theme-import" then
    local function Button(parent, text)
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.parent == parent and object.text
                and object.text:GetText() == text and object:IsVisible() then return object end
        end
        error("Missing button: " .. text)
    end
    local function Click(button) button.scripts.OnClick(button) end
    local codec, encoded = addon.Sync.Codec, {}
    local originalEncode, originalDecode = codec.Encode, codec.Decode
    local sequence = 0
    codec.Encode = function(packet)
        sequence = sequence + 1
        encoded[tostring(sequence)] = packet
        return tostring(sequence)
    end
    codec.Decode = function(value) return encoded[value] end
    local function Import(name)
        Click(Button(UI.Settings.bodies["Profiles & Sharing"], addon.Locale.Text("importTheme") .. "..."))
        local dialog = assert(env.AshoholicLiveDialog)
        dialog.box:SetText("ASHT1:" .. addon.Sync.Codec.Encode({
            name = name, appearance = UI.CaptureTheme(),
        }))
        Click(dialog.primary)
        return dialog
    end
    UI.ShowSettings("Profiles & Sharing")
    local customCount = #UI.customThemes
    local dialog = Import("Ember & Ash")
    assert(dialog:IsShown() and #UI.customThemes == customCount
        and dialog.text:GetText():find(addon.Locale.Text("themeNameDefaultConflict"), 1, true),
        "Import must reject built-in theme names: shown=" .. tostring(dialog:IsShown())
            .. " count=" .. #UI.customThemes .. "/" .. customCount .. " text=" .. dialog.text:GetText())
    dialog = Import("  Imported test  ")
    assert(not dialog:IsShown() and #UI.customThemes == customCount + 1
        and UI.customThemes[#UI.customThemes].name == "Imported test",
        "Import must trim a valid custom theme name.")
    dialog = Import("imported TEST")
    assert(dialog:IsShown() and #UI.customThemes == customCount + 1
        and dialog.text:GetText():find(addon.Locale.Text("themeNameCustomConflict"), 1, true),
        "Import must reject case-insensitive duplicate custom names.")
    codec.Encode, codec.Decode = originalEncode, originalDecode
    print("Theme import name validation checks passed.")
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
    assert(frame.nav["Accounts & Sharing"] and frame.sectionTabs[2].section == "Profiles & Sharing")
    Click(frame.nav.Inventory)
    assert(UI.Settings.current == "Inventory" and frame.sectionTabs[2].section == "Item Groups")
    Click(frame.sectionTabs[2])
    assert(UI.Settings.current == "Item Groups" and UI.Settings.bodies["Item Groups"]:IsShown())
    local groupsBefore = UI.Clone(UI.ItemGroups.Read().config)
    Click(frame.sectionTabs[1])
    UI.state.showKeyringItems = false
    Click(frame.resetButton)
    env.AshoholicLiveDialog.primary.scripts.OnClick(env.AshoholicLiveDialog.primary)
    assert(UI.state.showKeyringItems and UI.SameTheme(UI.ItemGroups.Read().config, groupsBefore),
        "Reset section must reset only the active tab")
    UI.ShowSettings("Profiles & Sharing")
    assert(frame.searchHint:GetParent() == frame.search and frame.searchHint:IsVisible(),
        "The empty-input hint must render above the search background")
    local clearText, originalDelta = frame.searchClear.text, UI.state.fontDelta
    for _, delta in ipairs({ -1, 0, 1, 2 }) do
        UI.state.fontDelta = delta
        UI.ApplyAppearance()
        assert(clearText.points[1] == "CENTER" and clearText.justifyH == "CENTER"
            and clearText:GetStringWidth() <= clearText:GetWidth() and clearText.font[2] <= 20,
            "The clear-search X must remain centered and fit at every text size.")
    end
    UI.state.fontDelta = originalDelta
    UI.ApplyAppearance()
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
    local results = Search("color")
    assert(results.count > 8, "The color search must provide enough results to scroll")
    frame.search:SetFocus()
    frame.search.scripts.OnEscapePressed(frame.search)
    assert(not frame.search:HasFocus() and frame.search:GetText() == "color" and results:IsShown(),
        "Escape must release Settings search focus without clearing the search.")
    local first, last = results.rows[1], results.rows[results.count]
    assert(first.mouseEnabled and not last.mouseEnabled,
        "Only search results inside the viewport should accept mouse input")
    results:SetVerticalScroll(20)
    results.scripts.OnVerticalScroll(results, 20)
    assert(first.mouseEnabled and first.hitInsets[3] == 20,
        "Partially visible search results must clip their mouse area")
    results:SetVerticalScroll(58)
    results.scripts.OnVerticalScroll(results, 58)
    assert(not first.mouseEnabled and results.rows[2].mouseEnabled,
        "Scrolling must disable hidden results and keep visible results interactive")
    Search("color")
    assert(first.mouseEnabled and first.hitInsets[3] == 0,
        "A new search must restore mouse interaction to visible reused results")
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
    assert(env.AshoholicThemeEditor:GetVerticalScroll() == 0, "Global font is at the top of its own tab")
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
    local appearance = UI.Settings.bodies["Customize Theme"]
    local colorBody = appearance.SearchTarget("Window background color").parent:GetParent()
    local headings, previousY = {}, -1
    for _, name in ipairs({ "WINDOWS & PANELS", "BUTTONS", "TEXT & ACCENTS", "ROSTER", "TABS", "ALERTS" }) do
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.parent == colorBody and object.text
                and object.text:GetText():find(name, 1, true) then
                headings[name] = -object.points[3]
                break
            end
        end
        assert(headings[name] and headings[name] > previousY, "Color groups must appear in the intended order.")
        previousY = headings[name]
    end
    local colors = 0
    for _, label in ipairs(UI.Settings.sections["Customize Theme"].search) do
        if label:match(" color$") then
            colors = colors + 1
            local target = assert(appearance.SearchTarget(label))
            local row = target.parent
            local found
            for _, object in ipairs(objects) do
                if object.kind == "FontString" and object.parent == row
                    and object:GetText() .. " color" == label then found = true; break end
            end
            assert(found, "Each searchable color must target its own grouped row: " .. label)
        end
    end
    assert(colors == 26, "Grouping must retain all existing color options.")
    Search("alert badge number color")
    Click(Result("Alert badge number color"))
    RunNextFrame()
    assert(Highlight().parent:GetParent() == colorBody and editorBar:GetValue() > 0,
        "Searching for a grouped color must scroll to and highlight its row.")
    local scaleTarget = appearance.SearchTarget("Window scale")
    Search("window scale")
    Click(Result("Window scale"))
    editorBar:SetMinMaxValues(0, 0)
    RunNextFrame()
    local editor = env.AshoholicThemeEditor
    local expected = editor.child:GetTop() - scaleTarget.parent:GetTop() + scaleTarget.y - 12
    assert(math.abs(editor:GetVerticalScroll() - math.min(expected, editor.child:GetHeight() - editor:GetHeight())) < 0.001,
        "Window scale must be brought into view regardless of the previous scroll position")
    assert(editorBar:GetValue() == editor:GetVerticalScroll(), "The thumb must match the Window scale position")
    Search("character notes")
    Click(Result("Character notes"))
    RunNextFrame()
    assert(frame.status:GetText():find("Choose Custom", 1, true), "Hidden sync categories must explain the next step")
    local custom = UI.Settings.bodies.Sync.SearchTarget("Character notes").parent
    assert(custom.text:GetText() == "Custom",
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
    local settingsHeight = frame:GetHeight()
    frame:SetHeight(Data.Schema.SETTINGS_WINDOW_HEIGHT)
    Search("soul anchor column")
    Click(Result("Soul anchor column"))
    RunNextFrame()
    local columnsScroll = env.AshoholicRosterColumnsScroll
    assert(columnsScroll:GetVerticalScroll() > 0 and Highlight().parent == columnsScroll.child,
        "Column search must scroll and highlight the reordered list")
    frame:SetHeight(settingsHeight)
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
            -- Translated labels are built when searched, after the language loads.
            if type(label) == "function" then label = label() end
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
    local alignedButton = UI.Button(UI.frame, "Action", 0, 0, 120, 24)
    assert(alignedButton.text.points[1] == "LEFT" and alignedButton.text.points[3] == "LEFT"
        and alignedButton.text.points[4] == 9 and alignedButton.text.points[5] == 0
        and alignedButton.text.justifyH == "LEFT" and alignedButton.text.justifyV == "MIDDLE",
        "Button labels must be vertically centered without changing horizontal alignment.")
    UI.ApplyAppearance()
    assert(alignedButton.text.points[1] == "LEFT" and alignedButton.text.points[5] == 0,
        "Theme and font changes must preserve vertical alignment.")
    local code = "ASHT1:" .. string.rep("a1", 10000)
    UI.Dialog("Export theme", "Copy this string.", {
        box = code, onCancel = function() cancelled = cancelled + 1 end,
    })
    local dialog = assert(env.AshoholicLiveDialog)
    local function CheckButtonAlignment()
        local left = dialog.boxBg.points[2]
        local right = left + dialog.boxBg:GetWidth()
        assert(dialog.primary.points[2] == left
            and dialog.secondary.points[2] + dialog.secondary:GetWidth() == right,
            "Dialog buttons must align with the input area's outer edges.")
    end
    CheckButtonAlignment()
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
    CheckButtonAlignment()
    assert(dialog.boxScroll:GetWidth() == 670 and dialog.boxScroll:GetHeight() == 308)
    assert(dialog.box:GetText() == code and dialog.box.focused and dialog.box.highlighted)
    UI.Dialog("New profile", "Enter a name.", { box = "Example" })
    assert(dialog:GetWidth() == 460 and dialog.boxScroll:GetHeight() == 62,
        "Ordinary dialogs must return to the compact layout")
    UI.Dialog("New profile", "Enter a name.", {
        box = "", singleLine = true, primary = "Create",
        validate = function(value) if value == "" then return "Name required" end end,
        onAccept = function(value) accepted = value end,
    })
    assert(not dialog.box.multiline and dialog.box.scripts.OnEnterPressed)
    dialog.box.scripts.OnEnterPressed(dialog.box)
    assert(dialog:IsShown() and dialog.text:GetText() == "Name required" and dialog.box:HasFocus(),
        "Enter must honor validation and keep an invalid dialog open.")
    dialog.box:SetText("Example")
    dialog.box.scripts.OnEnterPressed(dialog.box)
    assert(not dialog:IsShown() and accepted == "Example",
        "Enter must accept a valid short-name dialog.")
    UI.Dialog("Edit note", "Enter a note.", { box = "", primary = "Save" })
    assert(dialog.box.multiline and not dialog.box.scripts.OnEnterPressed,
        "Reused multiline dialogs must keep their normal Enter behavior.")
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
    local settingsWidth, settingsHeight = settings:GetWidth(), settings:GetHeight()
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
    assert(settings:GetWidth() == settingsWidth and settings:GetHeight() == settingsHeight)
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
    assert(first.points[2] == 0 and first.points[3] == second.points[3])
    Near(second.points[2], first:GetWidth() + 10)
    Near(second:GetWidth(), first:GetWidth())
    assert(third.points[3] < first.points[3])
    assert(first.swatches[1].vertexColor[1] == 0.1 and first.swatches[4].vertexColor[1] == 0.7)
    assert(second.star.text:GetText() == "" and second.star.icon.vertexColor[4] == 0.3,
        "Unstarred presets must show a dim star icon rather than text.")
    second.star.scripts.OnClick()
    assert(Card(2).theme.starred and Card(2).points[2] == 0)
    assert(Card(2).star.icon.vertexColor[4] == 1, "Starred presets must show a bright star.")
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
if arg[1] == "--fonts" or arg[1] == "--fonts-no-media" then
    UI.ShowSettings("Customize Theme")
    UI.Settings.bodies["Customize Theme"].SearchTarget("Titles font")
    local function FindFontButton(text)
        for _, object in ipairs(objects) do
            if object.kind == "Button" and object.text and object.text:GetText() == text
                and object:IsVisible() then return object end
        end
    end
    local globalFont = assert(FindFontButton("Friz Quadrata"))
    globalFont.scripts.OnClick(globalFont)
    local morpheus = assert(FindFontButton("Morpheus"))
    assert(morpheus.text.font[1] == "Fonts\\MORPHEUS.TTF")
    local menu = morpheus.parent
    assert(#menu.options == 4, "The font menu must offer the four built-in fonts")
    assert(menu:GetHeight() == 4 * 24 + 8 and not menu.slider:IsShown()
        and not menu.rows[5]:IsShown(), "The font menu must not reserve blank rows or scrollbar space.")
    local originalGet = menu.get
    menu.get = function() return string.lower("Fonts\\FRIZQT__.TTF") end
    menu.SetOffset(0)
    assert(UI.SameTheme(menu.rows[2].text.textColor, UI.GOLD),
        "The active font row must match font paths case-insensitively.")
    menu.get = originalGet
    menu.SetOffset(0)
    UI.RefreshSettings()
    assert(menu:IsVisible(), "A data refresh must not close an open font dropdown")
    local editorScroll = assert(env.AshoholicThemeEditor)
    local realHeight = editorScroll.GetHeight
    editorScroll.GetHeight = function(self) return realHeight(self) - 0.0001 end
    UI.RefreshSettings()
    editorScroll.GetHeight = realHeight
    assert(menu:IsVisible(), "Rounded frame dimensions must not close an open font dropdown")
    local offset = editorScroll:GetVerticalScroll()
    editorScroll.scripts.OnVerticalScroll(editorScroll, offset)
    assert(menu:IsVisible(), "A scroll notification without movement must not close the font dropdown")
    editorScroll:SetVerticalScroll(offset + 1)
    editorScroll.scripts.OnVerticalScroll(editorScroll, offset + 1)
    assert(not menu:IsVisible(), "Moving the editor must close the font dropdown")
    editorScroll:SetVerticalScroll(offset)
    editorScroll.scripts.OnVerticalScroll(editorScroll, offset)
    globalFont.scripts.OnClick(globalFont)
    morpheus.scripts.OnClick(morpheus)
    assert(UI.state.font == "Fonts\\MORPHEUS.TTF")
    assert(globalFont.text:GetText() == "Morpheus" and globalFont.text.font[1] == "Fonts\\MORPHEUS.TTF")
    local inheritFont = assert(FindFontButton("Global font"))
    assert(inheritFont.text.font[1] == "Fonts\\MORPHEUS.TTF")
    inheritFont.scripts.OnClick(inheritFont)
    local override = assert(FindFontButton("Skurri"))
    override.scripts.OnClick(override)
    assert(UI.state.fontRoles.title.font == "Fonts\\skurri.ttf")
    assert(inheritFont.text.font[1] == "Fonts\\skurri.ttf")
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
    assert(not UI.state.fontRoles.title and inheritFont.text.font[1] == "Fonts\\MORPHEUS.TTF")
    print("Font dropdown checks passed.")
    return
end
if arg[1] == "--items-tab-settings" then
    UI.ShowSettings("Tabs & Views")
    local body = UI.Settings.bodies["Tabs & Views"]
    local itemsToggle, itemsChoice
    for _, object in ipairs(objects) do
        if object.parent == body and object.value == "Items" then
            itemsChoice = object
        elseif object.parent == body and object.text and object.text:GetText() == addon.Locale.Text("items") then
            itemsToggle = object
        end
    end
    assert(itemsToggle and itemsChoice,
        "Items tab controls not found: toggle=" .. tostring(itemsToggle) .. " choice=" .. tostring(itemsChoice))
    itemsToggle.scripts.OnClick(itemsToggle)
    assert(UI.state.hiddenTabs.Items == true, "The Items tab visibility setting must be saved in state.")
    itemsToggle.scripts.OnClick(itemsToggle)
    itemsChoice.scripts.OnClick(itemsChoice)
    assert(UI.state.openTab == "Items", "Items must be selectable as the tab opened with the window.")
    UI.SaveSettings()
    UI.loaded = false
    UI.LoadSettings()
    assert(UI.state.openTab == "Items", "The Items open-tab choice must survive settings reload.")
    print("Items tab settings checks passed.")
    return
end
if arg[1] == "--escape-special-frame" then
    local specialFrames = env.UISpecialFrames
    local otherFrame = env.CreateFrame("Frame", "OtherSpecialFrame", env.UIParent)
    local function CheckEscape(dashboardCloses)
        UI.ShowWindow()
        otherFrame:Show()
        for _, name in pairs(specialFrames) do
            if env[name]:IsShown() then env[name]:Hide() end
        end
        assert(not otherFrame:IsShown(), "Escape must still close other special frames.")
        assert(UI.frame:IsShown() ~= dashboardCloses, "Escape must honor the applied dashboard setting.")
    end
    UI.state.window.escClose = true
    UI.Refresh()
    local index = #specialFrames + 1
    specialFrames[index] = otherFrame:GetName()
    CheckEscape(true)
    env.InCombatLockdown = function() return true end
    UI.state.window.escClose = false
    UI.Refresh()
    CheckEscape(true)
    env.InCombatLockdown = function() return false end
    UI.frame.scripts.OnEvent(UI.frame, "PLAYER_REGEN_ENABLED")
    assert(specialFrames[index] == otherFrame:GetName(), "Disabling Escape must not shift other entries.")
    CheckEscape(false)
    UI.state.window.escClose = true
    UI.Refresh()
    CheckEscape(true)
    print("Escape frame registration checks passed.")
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
if arg[1] == "--activities" then
    UI.ReadModel(true)
    UI.Refresh()

    local function ListRow(name)
        for _, object in ipairs(objects) do
            if object.status and object.key and object:IsVisible()
                and object.text:GetText():find(name, 1, true) then return object end
        end
    end
    local function ActivityRows()
        local rows = {}
        for _, object in ipairs(objects) do
            if object.entry and object:IsVisible() then rows[object.entry.quest.title] = object end
        end
        return rows
    end
    local function Hover(widget)
        env.GameTooltip:SetOwner(widget)
        widget.tipProvider(widget)
        return table.concat(env.GameTooltip.lines, "\n")
    end
    local function Reload()
        UI.ReadModel(true)
        UI.Refresh()
    end
    local function Button(prefix)
        for _, object in ipairs(objects) do
            if object.text and object.text.GetText and object.scripts.OnClick and object:IsVisible()
                and (object.text:GetText() or ""):find(prefix, 1, true) == 1 then return object end
        end
    end
    local function OverviewRow(name)
        for _, object in ipairs(objects) do
            if object.columns and object.character and object.character.name == name and object:IsVisible() then
                return object
            end
        end
    end
    local function Click(button) button.scripts.OnClick(button) end

    -- The logged-in character is selected without a click.
    assert(ListRow("Hero").status:GetText():find("1 ready", 1, true))
    assert(ListRow("Alt").status:GetText():find("no board", 1, true))
    local heroBoard = roster[1].characters[1].activities
    local firstReward = heroBoard.rail[1].items[1]
    firstReward.icon = "Interface\\Icons\\INV_Potion_1"
    heroBoard.rail[1].items[2] = { id = 600941, name = "Elixir of Shards", icon = "Interface\\Icons\\INV_Potion_2" }
    roster[1].characters[2] = { name = "Friend", realm = "Realm", class = "MAGE", level = 80, lastSeen = 90000 }
    roster[1].characters[3] = { name = "Runner", realm = "Realm", class = "MAGE", level = 80, lastSeen = 90000,
        activities = UI.Clone(heroBoard) }
    roster[1].characters[3].activities.weeklyClaims = 0
    Reload()
    Click(ListRow("Overview"))
    local heroOverview, altOverview = OverviewRow("Hero"), OverviewRow("Alt")
    local friendOverview = OverviewRow("Friend")
    assert(heroOverview and altOverview, "Overview shows characters from visible accounts")
    assert(friendOverview and heroOverview.background.allPoints == heroOverview
        and -friendOverview.points[3] >= -heroOverview.points[3] + heroOverview:GetHeight() + 6,
        "Each character and its rewards must be grouped with space before the next character")
    assert(heroOverview.items[1].offset + heroOverview.items[1]:GetHeight() <= heroOverview:GetHeight())
    local originalRowColor = UI.STYLE.rowOdd[1]
    UI.STYLE.rowOdd[1] = 0.123
    UI.ApplyAppearance()
    assert(heroOverview.background.vertexColor[1] == 0.123,
        "Overview backgrounds must follow theme changes")
    UI.STYLE.rowOdd[1] = originalRowColor
    UI.ApplyAppearance()
    assert(heroOverview.columns[2]:GetText() == "1 / 2" and heroOverview.columns[3]:GetText() == "1 / 2")
    assert(altOverview.columns[2]:GetText() == "Unknown" and altOverview.columns[3]:GetText() == "Unknown")
    assert(heroOverview.columns[5]:GetText() == UI.FormatLastSeen(roster[1].characters[1].activities.updatedAt))
    assert(heroOverview.columns[4]:GetText():find("ready", 1, true)
        and altOverview.columns[4]:GetText() == "Unknown", "Ready counts finished quests; no board is unknown")
    assert(Hover(heroOverview):find("Free quest", 1, true), "Overview tooltip names the finished quests")
    env.GameTooltip:SetOwner(nil)
    local readyHeader = assert(Button("Ready"))
    Click(readyHeader)
    assert(OverviewRow("Hero").scrollTop < OverviewRow("Friend").scrollTop, "Unknown quest counts sort last")
    Click(readyHeader)
    Click(readyHeader)
    assert(heroOverview.nextLabel:GetText() == "Next at 2 claims:" and heroOverview.nextLabel:IsShown())
    assert(heroOverview.items[1].name:GetText() == "Elixir of Ashes"
        and heroOverview.items[1].icon.texture == firstReward.icon
        and heroOverview.items[2].name:GetText() == "Elixir of Shards"
        and heroOverview.items[2].icon.texture == "Interface\\Icons\\INV_Potion_2")
    assert(not altOverview.nextLabel:IsShown(), "A character with no board has no invented rewards")
    env.GameTooltip:SetOwner(heroOverview.items[1])
    heroOverview.items[1].tipProvider(heroOverview.items[1])
    assert(env.GameTooltip.itemLink == "item:600940", "Overview reward icons show the item tooltip")
    local overviewScroll = env.AshoholicActivitiesOverviewScroll
    overviewScroll:SetVerticalScroll(heroOverview.scrollTop + heroOverview.items[1].offset + 26)
    overviewScroll.scripts.OnVerticalScroll(overviewScroll)
    assert(not heroOverview.items[1].mouseEnabled, "Scrolled-out rewards must not capture the mouse")
    overviewScroll:SetVerticalScroll(0)
    overviewScroll.scripts.OnVerticalScroll(overviewScroll)
    assert(heroOverview.items[1].mouseEnabled, "Visible rewards must accept mouse input")
    assert(Hover(heroOverview):find("Elixir of Ashes", 1, true), "Overview tooltip shows rail rewards")
    env.GameTooltip:SetOwner(nil)
    local sortHeader = assert(Button("Weekly rail"))
    sortHeader.scripts.OnEnter(sortHeader)
    assert(env.GameTooltip:IsOwned(sortHeader) and env.GameTooltip:NumLines() > 0,
        "The weekly heading must explain its sorting")
    sortHeader.scripts.OnLeave(sortHeader)
    env.GameTooltip:SetOwner(nil)
    Click(sortHeader)
    assert(sortHeader.text:GetText():find(" v", 1, true)
        and OverviewRow("Hero").scrollTop < OverviewRow("Runner").scrollTop
        and OverviewRow("Runner").scrollTop < OverviewRow("Friend").scrollTop,
        "Descending sorting must place the highest claims first and unknown last")
    assert(UI.model.accounts[1].characters[1].name == "Hero"
        and UI.model.accounts[1].characters[2].name == "Friend",
        "Overview sorting must not reorder the underlying roster")
    Click(sortHeader)
    assert(sortHeader.text:GetText():find(" ^", 1, true)
        and OverviewRow("Runner").scrollTop < OverviewRow("Hero").scrollTop
        and OverviewRow("Hero").scrollTop < OverviewRow("Friend").scrollTop,
        "Ascending sorting must place zero before higher claims and unknown last")
    local currentReset = heroBoard.weeklyResetAt
    heroBoard.weeklyResetAt = env.time() - 1
    Reload()
    assert(OverviewRow("Runner").scrollTop < OverviewRow("Hero").scrollTop
        and OverviewRow("Hero").columns[3]:GetText() == "Unknown",
        "After reset an old weekly value must sort as unknown")
    heroBoard.weeklyResetAt = currentReset
    Reload()
    Click(sortHeader)
    assert(OverviewRow("Hero").scrollTop < OverviewRow("Friend").scrollTop
        and OverviewRow("Friend").scrollTop < OverviewRow("Runner").scrollTop,
        "The third click must restore the original character order")
    heroOverview = OverviewRow("Hero")
    local weeklyReset = heroBoard.weeklyResetAt
    heroBoard.weeklyResetAt = env.time() - 1
    Reload()
    heroOverview = OverviewRow("Hero")
    assert(heroOverview.columns[3]:GetText() == "Unknown"
        and heroOverview.columns[5]:GetText():find("Before weekly reset", 1, true),
        "A weekly reset must not show stale progress as current")
    assert(not heroOverview.nextLabel:IsShown() and not heroOverview.items[1]:IsShown(),
        "After a weekly reset the old next reward must be hidden")
    heroBoard.weeklyResetAt = weeklyReset
    local originalClaims = heroBoard.weeklyClaims
    heroBoard.weeklyClaims = 2
    Reload()
    assert(not OverviewRow("Hero").nextLabel:IsShown() and not OverviewRow("Hero").items[1]:IsShown(),
        "A completed rail has no next reward")
    heroBoard.weeklyClaims = 0
    Reload()
    assert(OverviewRow("Hero").columns[3]:GetText() == "0 / 2", "A reported zero is not unknown")
    heroBoard.weeklyClaims = originalClaims
    firstReward.icon = nil
    heroBoard.rail[1].items[2] = nil
    Reload()
    local secondAccount = UI.model.accounts[2]
    secondAccount.visible = false
    UI.Refresh()
    assert(OverviewRow("Hero") and not OverviewRow("Alt"), "Overview respects the account filter")
    secondAccount.visible = true
    UI.Refresh()
    assert(OverviewRow("Alt"), "Restoring the account filter restores its characters")
    roster[1].characters[2] = nil
    roster[1].characters[3] = nil
    Reload()
    -- A quest in the log is only a reminder inside its reset window.
    local dailyReset = heroBoard.dailyResetAt
    local function Expiring()
        UI.state.alerts.expiring = true
        UI.UpdateAlerts()
        env.GameTooltip:SetOwner(env.UIParent)
        UI.AlertTip("Activities")
        local text = table.concat(env.GameTooltip.lines, "\n")
        env.GameTooltip:SetOwner(nil)
        return text:find("close to", 1, true) ~= nil
    end
    heroBoard.dailyResetAt, heroBoard.weeklyResetAt = env.time() + 90000, env.time() + 200000
    Reload()
    assert(not Expiring(), "A distant reset needs no reminder")
    heroBoard.dailyResetAt, heroBoard.weeklyResetAt = env.time() + 600, env.time() + 600
    Reload()
    assert(Expiring(), "A finished quest close to its reset must be reminded")
    heroBoard.dailyResetAt, heroBoard.weeklyResetAt = dailyReset, weeklyReset
    Reload()
    Click(ListRow("Hero"))
    assert(not OverviewRow("Hero"), "Overview hides when a character is selected")
    local allTab, favoritesTab = Button("All ("), Button("Favorites (")
    assert(allTab.selectionLine:IsShown() and not favoritesTab.selectionLine:IsShown())
    assert(favoritesTab.backdropBorderColor[4] < allTab.backdropBorderColor[4],
        "Inactive tabs should have quieter borders")
    local originalAccent = UI.STYLE.selectedBorder[1]
    UI.STYLE.selectedBorder[1] = 0.123
    UI.ApplyAppearance()
    assert(allTab.backdropBorderColor[1] == 0.123 and allTab.selectionLine.vertexColor[1] == 0.123,
        "Activity tabs must repaint with the selected theme")
    UI.STYLE.selectedBorder[1] = originalAccent
    UI.ApplyAppearance()
    local rows = ActivityRows()
    assert(rows["Free quest"] and rows["Paid quest"], "Hero's activities must show on open")
    assert(-rows["Free quest"].points[3] < -rows["Paid quest"].points[3], "Free claims come first")
    assert(VisibleText("READY TO CLAIM") and not VisibleText("IN PROGRESS"))
    assert(Hover(rows["Paid quest"]):find(UI.FormatCopper(20123, true), 1, true), "Paid claim exact cost")

    local itemRow
    for _, object in ipairs(objects) do
        if object.item and object:IsVisible() then itemRow = object end
    end
    assert(itemRow, "The next weekly reward must be listed")
    assert(Hover(itemRow):find("Elixir of Ashes", 1, true))
    assert(env.GameTooltip.itemLink == "item:600940", "Hovering a reward must ask for the item tooltip")
    env.GameTooltip:SetOwner(nil)

    -- Clicking a row opens its details; one at a time, clicking again closes.
    heroBoard.quests[1].description = "Sweep the camp."
    heroBoard.quests[1].minLevel, heroBoard.quests[1].maxLevel = 19, 28
    Reload()
    local free = ActivityRows()["Free quest"]
    assert(free.title:GetText():find("[19-28]", 1, true), "Rows show the level range")
    assert(Hover(free):find("Click to show or hide details.", 1, true))
    env.GameTooltip:SetOwner(nil)
    Click(free)
    assert(free.expanded and VisibleText("Sweep the camp."))
    assert(not VisibleText("Claimed today: ") and not VisibleText("Board saved: "))
    local function RewardSlots()
        local shown = {}
        for _, object in ipairs(objects) do
            if object.count and (object.reward or object.item) and object:IsVisible() then
                shown[object.item and "item" or object.reward.field] = object
            end
        end
        return shown
    end
    heroBoard.quests[1].rewards = { ash = 11700, orbs = 1, xp = 950, copper = 50000,
        item = { id = 600940, name = "Elixir of Ashes", count = 2 } }
    Reload()
    local slots = RewardSlots()
    assert(slots.ash.count:GetText() == "11.7k" and slots.orbs.count:GetText() == "1"
        and slots.xp.count:GetText() == "950" and slots.item.count:GetText() == "2")
    assert(slots.xp.icon.texture == "Interface\\Icons\\XP_Icon"
        and slots.orbs.icon.texture == "Interface\\Icons\\inv_112_arcane_orb")
    assert(Hover(slots.ash):find("11" .. ",700 Soul Ash", 1, true), "Reward icons give the exact amount")
    env.GameTooltip:SetOwner(nil)
    assert(Hover(slots.item):find("Elixir of Ashes", 1, true))
    assert(env.GameTooltip.itemLink == "item:600940")
    env.GameTooltip:SetOwner(nil)
    free = ActivityRows()["Free quest"]
    assert(Hover(free) == "", "An open row needs no tooltip")
    env.GameTooltip:SetOwner(nil)
    Click(ActivityRows()["Paid quest"])
    assert(not free.expanded and not VisibleText("Sweep the camp."))
    Click(ActivityRows()["Free quest"])
    Click(ActivityRows()["Free quest"])
    assert(not VisibleText("Sweep the camp.") and not next(RewardSlots()))
    heroBoard.quests[1].description = nil
    heroBoard.quests[1].minLevel, heroBoard.quests[1].maxLevel = nil, nil
    Reload()

    local alt = ListRow("Alt")
    alt.scripts.OnClick(alt)
    assert(not next(ActivityRows()) and VisibleText("A board is saved when the Call Board is opened"))
    local hero = ListRow("Hero")
    hero.scripts.OnClick(hero)

    local board = roster[1].characters[1].activities
    board.quests[1].state = 1
    board.dailyResetAt = env.time() + 3600
    Reload()
    assert(ListRow("Hero").status:GetText():find("expires", 1, true))
    assert(VisibleText("IN PROGRESS") and VisibleText("left"))

    -- Keep the weekly far away so only the passed daily reset decides the status.
    board.dailyResetAt, board.weeklyResetAt = env.time() - 1, env.time() + 3 * 86400
    Reload()
    assert(ListRow("Hero").status:GetText():find("board old", 1, true))
    assert(VisibleText("SAVED BEFORE THE RESET") and VisibleText("Before daily reset"))

    board.quests[3] = { title = "Shared quest", cadence = "weekly", done = 1, max = 1,
        state = 2, accountWide = true }
    Reload()
    assert(not ListRow("Shared"), "Account contracts have no row of their own")
    assert(ActivityRows()["Shared quest"], "Account contracts are character rows")

    -- One claim or quest log entry counts for the whole account.
    local twin = { name = "Twin", realm = "Realm", class = "PRIEST", level = 80, gold = 0,
        lastSeen = 90000 }
    twin.activities = { updatedAt = env.time(), dailyResetAt = env.time() + 86400,
        weeklyResetAt = env.time() + 86400, cacheProgress = 0, cacheRequired = 2,
        quests = { [3] = { title = "Shared quest", cadence = "weekly", done = 0, max = 1,
            state = 1, accountWide = true } } }
    table.insert(roster[1].characters, twin)
    local own = board.quests[3]
    own.state, own.done = 0, 0
    board.weeklyResetAt = env.time() + 86400
    Reload()
    local heldRow = ActivityRows()["Shared quest"]
    assert(heldRow.status:GetText():find("On Twin", 1, true))
    assert(not heldRow.action:IsShown(), "A contract held by another character has no Accept")
    twin.activities.quests[3].state, twin.activities.quests[3].done = 3, 1
    Reload()
    assert(not ActivityRows()["Shared quest"], "Claimed on another character is done here")
    table.remove(roster[1].characters)

    -- The live quest log makes an accepted contract Ready without the board.
    board.dailyResetAt = env.time() + 86400
    board.quests[1].state, board.quests[3] = 1, nil
    local logged = roster[1].characters[1]
    logged.questLog = { updatedAt = board.updatedAt, quests = {
        [1] = { complete = false, objectives = { { text = "Laborer slain: 4/6" } } },
    } }
    Reload()
    hero = ListRow("Hero")
    hero.scripts.OnClick(hero)
    assert(ActivityRows()["Free quest"].status:GetText():find("4/6", 1, true))
    assert(ActivityRows()["Free quest"].objectives:GetText():find("Laborer slain: 4/6", 1, true),
        "Accepted rows show their objectives")
    logged.questLog.quests[1].complete = true
    Reload()
    assert(hero.status:GetText():find("1 ready", 1, true) and VisibleText("READY TO CLAIM"))

    -- Contracts not accepted yet are listed by default and can be hidden.
    board.quests[4] = { title = "Offered quest", cadence = "daily", done = 0, max = 1,
        state = 0, accountWide = false }
    Reload()
    assert(ActivityRows()["Offered quest"] and VisibleText("Other (1)"))
    local toggle
    for _, object in ipairs(objects) do
        if object.checkbox and object:IsVisible()
            and object.text:GetText() == "Show contracts not accepted yet" then toggle = object end
    end
    toggle.scripts.OnClick(toggle)
    assert(not ActivityRows()["Offered quest"])
    toggle.scripts.OnClick(toggle)
    assert(ActivityRows()["Offered quest"])

    -- Accept, Claim and Claim all act for the logged-in character only.
    local requests = {}
    addon.Integrations.ProjectEbonhold.RequestCallBoard = function(action, questId)
        requests[#requests + 1] = action .. " " .. questId
        return true
    end
    local offered = ActivityRows()["Offered quest"].action
    assert(offered:IsShown() and offered.text:GetText() == "Accept")
    Click(offered)
    Click(ActivityRows()["Free quest"].action)
    local claimAll
    for _, object in ipairs(objects) do
        if object.text and object.text.GetText and object:IsVisible()
            and object.text:GetText() == "Claim all (1)" then claimAll = object end
    end
    Click(claimAll)
    assert(table.concat(requests, ",") == "accept 4,claim 1,claim 0", table.concat(requests, ","))

    -- A heading with several offered quests can accept them all, and asks
    -- first when there are more than five.
    local function AddOffered(id)
        board.quests[id] = { title = "Bulk " .. id, cadence = "daily", done = 0, max = 1,
            state = 0, accountWide = false }
    end
    local bulkIds
    addon.Integrations.ProjectEbonhold.AcceptContracts = function(ids, onUpdate)
        bulkIds = #ids
        onUpdate({ total = #ids, accepted = #ids, skipped = 0, done = true })
        return true
    end
    local function AcceptAll(count)
        for _, object in ipairs(objects) do
            if object.text and object.text.GetText and object:IsVisible()
                and object.text:GetText() == "Accept all (" .. count .. ")" then return object end
        end
    end
    AddOffered(20)
    Reload()
    assert(AcceptAll(2), "Category headings on All have Accept all too")
    Click(Button("Other ("))
    Click(AcceptAll(2))
    assert(bulkIds == 2 and VisibleText("Accepted 2 of 2."))
    for id = 21, 24 do AddOffered(id) end
    Reload()
    bulkIds = nil
    Click(AcceptAll(6))
    assert(not bulkIds, "More than five must be confirmed first")
    for _, object in ipairs(objects) do
        if object.primary and object:IsVisible() then Click(object.primary) break end
    end
    assert(bulkIds == 6)
    for id = 20, 24 do board.quests[id] = nil end
    Reload()
    assert(not AcceptAll(2), "A single quest keeps only its own Accept button")
    Click(Button("All ("))
    board.quests[5] = { title = "Costly quest", cadence = "daily", done = 0, max = 1,
        state = 2, accountWide = false, cost = 5000 }
    Reload()
    Click(ActivityRows()["Costly quest"].action)
    assert(#requests == 3, "Paying must be confirmed first")
    local confirm
    for _, object in ipairs(objects) do
        if object.primary and object:IsVisible() then confirm = object end
    end
    Click(confirm.primary)
    assert(requests[4] == "claim 5")
    board.quests[5] = nil
    Click(ListRow("Alt"))
    for _, row in pairs(ActivityRows()) do assert(not row.action:IsShown(), "Alts have no buttons") end
    Click(ListRow("Hero"))

    -- Searching filters the rows and also finds contracts not accepted yet.
    toggle.scripts.OnClick(toggle)
    local search
    for _, object in ipairs(objects) do
        if object.textValue == "Search contracts..." and object.frameParent then search = object.frameParent end
    end
    local function Search(text)
        search:SetText(text)
        search.scripts.OnTextChanged(search)
    end
    Search("offered")
    assert(ActivityRows()["Offered quest"] and not ActivityRows()["Free quest"])
    Search("zzz")
    assert(not next(ActivityRows()) and VisibleText("No contracts match your search."))
    Search("")
    assert(ActivityRows()["Free quest"] and not ActivityRows()["Offered quest"])
    toggle.scripts.OnClick(toggle)
    assert(ActivityRows()["Offered quest"])
    logged.questLog = nil

    -- Open World is grouped by zone; only the zone you stand in starts open.
    addon.Integrations.ProjectEbonhold.GetCurrentZone = function() return "Westfall" end
    board.quests[1].state, board.quests[2] = 1, nil
    board.quests[4] = { title = "Far quest", cadence = "daily", done = 0, max = 1,
        state = 0, accountWide = false, category = 3, zone = "Westfall", level = 15 }
    board.quests[6] = { title = "Lake quest", cadence = "daily", done = 0, max = 1,
        state = 0, accountWide = false, category = 3, zone = "Loch Modan", level = 19,
        waystoneId = 7, waystoneName = "Thelsamar" }
    UI.state.contractSections = {}
    Reload()
    assert(ActivityRows()["Far quest"] and not ActivityRows()["Lake quest"])
    assert(Button("- Westfall (15) (1)"))
    -- The zones are indented under one Open World heading that hides them.
    assert(Button("- Westfall (15) (1)").points[2] > Button("- Open World (2)").points[2])
    Click(Button("- Open World (2)"))
    assert(not ActivityRows()["Far quest"] and not Button("- Westfall"))
    Click(Button("+ Open World (2)"))
    Click(Button("+ Loch Modan (19) (1)"))
    assert(ActivityRows()["Lake quest"] and UI.state.contractSections["zone:Loch Modan"] == true)
    Click(Button("Collapse all"))
    assert(not next(ActivityRows()))
    Click(Button("Expand all"))

    -- Waystone icon as on the Encounter widget; Abandon asks first.
    assert(not ActivityRows()["Lake quest"].travel:IsShown())
    local travelled
    addon.Integrations.ProjectEbonhold.TravelToContractWaystone = function(id) travelled = id end
    addon.Integrations.ProjectEbonhold.GetContractWaystone = function() return "Thelsamar", false end
    Reload()
    Click(ActivityRows()["Lake quest"].travel)
    assert(ActivityRows()["Lake quest"].travel:IsShown() and not travelled,
        "An undiscovered waystone is shown but cannot be used")
    addon.Integrations.ProjectEbonhold.GetContractWaystone = function() return "Thelsamar", true end
    Reload()
    Click(ActivityRows()["Lake quest"].travel)
    assert(travelled == 6)
    local abandon = ActivityRows()["Free quest"].action
    assert(abandon.text:GetText() == "Abandon")
    assert(Hover(abandon):find("Shift-click to abandon without confirmation.", 1, true))
    env.GameTooltip:SetOwner(nil)
    requests = {}
    Click(abandon)
    assert(#requests == 0, "Abandoning must be confirmed first")
    for _, object in ipairs(objects) do
        if object.primary and object:IsVisible() then confirm = object end
    end
    Click(confirm.primary)
    assert(requests[1] == "abandon 1")
    requests = {}
    env.IsShiftKeyDown = function() return true end
    Click(abandon)
    env.IsShiftKeyDown = function() return false end
    assert(requests[1] == "abandon 1" and #requests == 1, "Shift-click must abandon immediately")
    assert(not confirm:IsShown(), "Shift-click must not open the confirmation")

    -- Favorites are starred, listed on their own tab and can be removed.
    Click(ActivityRows()["Lake quest"].star)
    assert(UI.state.favoriteContracts[6])
    Click(Button("Favorites (1)"))
    assert(Button("Favorites (1)").selectionLine:IsShown() and not Button("All (").selectionLine:IsShown())
    assert(ActivityRows()["Lake quest"] and not ActivityRows()["Far quest"])
    Click(ActivityRows()["Lake quest"].star)
    assert(not UI.state.favoriteContracts[6] and VisibleText("No favorites yet."))
    Click(Button("Open World (2)"))
    assert(UI.state.contractTab == "3" and ActivityRows()["Far quest"]
        and not ActivityRows()["Free quest"])
    -- Empty categories keep their tab; empty event categories do not.
    assert(not Button("Frostveil ("))
    Click(Button("Raid (0)"))
    assert(not next(ActivityRows()) and VisibleText("No contracts here right now."))
    Click(Button("All ("))

    -- Contracts are saved to named lists with the + on their row.
    local function Dialog()
        for _, object in ipairs(objects) do
            if object.primary and object:IsVisible() then return object end
        end
    end
    Click(Button("Lists (0)"))
    assert(VisibleText("No lists yet."))
    Click(Button("+ New list"))
    local dialog = Dialog()
    dialog.box:SetText("Route")
    Click(dialog.primary)
    assert(Button("Route (0)") and VisibleText("This list is empty."))
    assert(Button("Route (0)").selectionLine:IsShown(), "The selected list should be marked")
    Click(Button("All ("))
    local add = ActivityRows()["Lake quest"].list
    assert(add.text:GetText() == "+")
    Click(add)
    local menu = env.AshoholicContractListMenu
    assert(menu:IsShown())
    Click(menu.rows[1])
    Click(ActivityRows()["Lake quest"].list)
    assert(not menu:IsShown(), "The + button closes its menu")
    Click(ActivityRows()["Free quest"].list)
    Click(menu.rows[1])
    local saved = UI.state.contractLists[1]
    assert(saved.quests[1].id == 6 and saved.quests[2].id == 1)
    saved.quests[3] = { id = 99, title = "Gone quest" }

    -- The list says what can be done and accepts only what it can.
    local asked
    addon.Integrations.ProjectEbonhold.AcceptContracts = function(ids, onUpdate)
        asked = table.concat(ids, ",")
        onUpdate({ total = #ids, accepted = #ids, skipped = 0, done = true })
        return true
    end
    Click(Button("Lists (1)"))
    assert(VisibleText("1 can be accepted") and VisibleText("1 already accepted")
        and VisibleText("1 not offered"))
    assert(ActivityRows()["Lake quest"].title:GetText():find(UI.GREEN, 1, true))
    assert(ActivityRows()["Gone quest"].title:GetText():find(UI.RED, 1, true))
    assert(Hover(ActivityRows()["Gone quest"]):find("does not offer", 1, true))
    Click(Button("Accept list (1)"))
    assert(asked == "6" and VisibleText("Accepted 1 of 1."))
    Click(ActivityRows()["Gone quest"].list)
    assert(#saved.quests == 2 and not ActivityRows()["Gone quest"])
    Click(ListRow("Alt"))
    assert(not Button("Accept list") and ActivityRows()["Lake quest"], "Alts can view lists only")
    Click(ListRow("Hero"))
    Click(Button("Delete"))
    Click(Dialog().primary)
    assert(Button("Lists (0)") and VisibleText("No lists yet."))
    Click(Button("All ("))
    print("Activity page checks passed.")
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
local groupButton = ButtonWithText("Group by expansion")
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
        if object.definition and addon.Locale.Text(object.definition.title) == title then return object end
    end
    error("Card not found: " .. title)
end
do
    -- Normalize coin icons without dropping the denominations or partial marker.
    local function CoinText(text)
        text = text:gsub("|TInterface\\MoneyFrame\\UI%-GoldIcon[^|]*|t", "g")
        text = text:gsub("|TInterface\\MoneyFrame\\UI%-SilverIcon[^|]*|t", "s")
        return (text:gsub("|TInterface\\MoneyFrame\\UI%-CopperIcon[^|]*|t", "c"))
    end
    local goldCard = Card("TOTAL GOLD")
    local function CheckCards(visiblePockets)
        assert(Card("SOUL ASH").value:GetText() == "100")
        assert(CoinText(goldCard.value:GetText()) == "15g",
            "The gold card must show the current account regardless of the visibility filter.")
        goldCard.scripts.OnEnter(goldCard)
        local tooltip = {}
        for _, line in ipairs(env.GameTooltip.lines) do tooltip[CoinText(line)] = true end
        assert(tooltip["All accounts / Total: 17g 0s 0c *"],
            "The all-account tooltip total must include hidden accounts and mark unknown banks.")
        assert(tooltip["Character pockets: " .. visiblePockets],
            "The tooltip's pocket breakdown must use only visible accounts.")
        goldCard.scripts.OnLeave(goldCard)
    end
    CheckCards("12g 0s 0c")
    UI.SetAccountVisible(UI.model.accounts[2], false)
    UI.Refresh()
    CheckCards("10g 0s 0c")
    UI.SetAccountVisible(UI.model.accounts[1], false)
    UI.Refresh()
    CheckCards("Unknown")
    UI.SetAccountVisible(UI.model.accounts[1], true)
    UI.SetAccountVisible(UI.model.accounts[2], true)
    UI.Refresh()
end

-- The Soul Ash tooltip sums last-observed run earnings separately per account,
-- marking a partial total rather than treating an unknown character as zero.
local originalCharacters = roster[1].characters
local originalAshFormat = UI.state.numberFormats.ash
UI.state.numberFormats.ash = "full"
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
UI.state.numberFormats.ash = originalAshFormat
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
        if object.action and object.displayTarget and object.target == target and object:IsVisible() then return object end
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
assert(row and not row.sync and row.action.text:GetText() == "Trust")
row.action.scripts.OnClick(row.action)
row = SyncRow("Beta-Realm")
assert(row.trusted and not row.sync and row.action.text:GetText() == "Remove")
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
UI.state.numberFormats.shard = "full"
UI.state.goldDenominations = "letters"
for _, object in ipairs(objects) do
    if object.parent == numbersBody and object.text and object.text:GetText() == "Compact"
        and object.points and object.points[3] == -52 then
        object.scripts.OnClick(object)
        break
    end
end
assert(UI.state.numberFormats.ash == "compact")
assert(UI.FormatCurrency(3698381, "ash") == "3.698M")
assert(UI.FormatCurrency(999999, "ash") == "999.999K")
assert(UI.FormatCurrency(3698381, "shard") == "3,698,381")
assert(UI.FormatCurrency(nil, "ash") == "Unknown")
local hero = roster[1].characters[1]
local originalRunAsh = hero.runAsh
hero.runAsh = 3698381
UI.state.tab = "Roster"
UI.ReadModel(true)
UI.Refresh()
assert(UI.model.accounts[1].characters[1].values.runAsh == "3.698M")
local heroRow
for _, object in ipairs(objects) do
    if object.swap and object.character and object.character.name == "Hero" and object:IsShown() then
        heroRow = object
        break
    end
end
assert(heroRow and heroRow.nameHit)
heroRow.nameHit.scripts.OnEnter(heroRow.nameHit)
assert(TooltipHas("Run Ash: 3,698,381"))
heroRow.nameHit.scripts.OnLeave(heroRow.nameHit)
hero.runAsh = originalRunAsh
UI.state.numberFormats.gold = "compact"
assert(UI.FormatCopper(294911763) == "29.491Kg")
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
