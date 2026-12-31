--[[
    UI/Widgets.lua - shared building blocks for every Ashoholic window.

    This is the first UI file in the .toc. It creates the addon.UI namespace
    and everything the other UI files share:

      * layout sizes and theme colors (the approved preview design),
      * UI.state: the local window preferences (theme, fonts, tabs ...),
      * widget constructors (Label, Surface, Button, Scroll, Progress ...),
      * one tooltip system used by every page,
      * text formatters (numbers, gold, ages, remaining time),
      * the small popup and dialog windows used by Settings.

    Data flow reminder: Game -> Collectors -> Data -> UI. Nothing in the UI
    folder calls game data APIs or reads AshoholicDB. The UI only reads the
    display-safe copies returned by addon.Data (see UI/Dashboard.lua).

    Two rules keep the theme system simple and leak-free:

      1. Color tables (UI.GOLD, UI.PANEL, UI.STYLE.rowOdd ...) are created once
         and only ever changed IN PLACE. Widgets keep references to them, so a
         theme change only has to repaint, never to rebuild.
      2. Widgets are created once and reused (pooled). WoW never frees frames,
         so creating new frames on every refresh would grow memory forever.
         The registries below therefore stay bounded by the pool sizes.
]]

local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local Text = addon.Locale.Text

if not Data then
    error("Ashoholic UI/Widgets.lua loaded before Data/Store.lua.")
end

local UI = addon.UI or {}
addon.UI = UI

-------------------------------------------------------------------------------
-- Layout sizes (pixels, before the window scale is applied)
-------------------------------------------------------------------------------

UI.WHITE = "Interface\\Buttons\\WHITE8X8"
UI.FONT = "Fonts\\FRIZQT__.TTF"
UI.WINDOW_WIDTH = Data.Schema.ROSTER_WINDOW_WIDTH
UI.WINDOW_HEIGHT = Data.Schema.ROSTER_WINDOW_HEIGHT
UI.CONTENT_WIDTH = UI.WINDOW_WIDTH - 48
UI.SCROLLBAR_WIDTH = 26
UI.SCROLL_WIDTH = UI.CONTENT_WIDTH - UI.SCROLLBAR_WIDTH
UI.PANEL_GAP = 20
UI.HALF_PANEL_WIDTH = (UI.SCROLL_WIDTH - UI.PANEL_GAP) / 2
UI.PAGE_TOP = 112
UI.PAGE_HEIGHT = 560
UI.FOCUS_PAGE_TOP = 60
UI.FOCUS_HEIGHT_GAIN = UI.PAGE_TOP - UI.FOCUS_PAGE_TOP
UI.TAB_TOP = 60
UI.SIDEBAR_BOTTOM = 40
-- The page's content viewport ends at the same height as the sidebar.
UI.PAGE_CONTENT_BOTTOM = UI.WINDOW_HEIGHT - UI.PAGE_TOP - UI.PAGE_HEIGHT - UI.SIDEBAR_BOTTOM

-- A saved character snapshot this old is shown as stale (log in to refresh).
UI.STALE_SECONDS = 7 * 86400

-------------------------------------------------------------------------------
-- Theme colors. Remember rule 1: change these tables in place only.
-------------------------------------------------------------------------------

UI.GOLD = { 1, 0.79, 0.39, 1 }
UI.TEXT = { 0.88, 0.88, 0.90, 1 }
UI.MUTED = { 0.58, 0.61, 0.67, 1 }
UI.TEAL = { 0.40, 0.86, 0.78, 1 }
UI.PANEL = { 0.075, 0.083, 0.105, 1 }
UI.BORDER = { 0.19, 0.21, 0.26, 1 }
UI.BUTTON_BG = { 0.10, 0.115, 0.145, 1 }
UI.BUTTON_BORDER = { 0.24, 0.26, 0.31, 1 }
UI.DEFAULT_BACKGROUND_OPACITY = 0.99
UI.BACKGROUND = { 0.035, 0.042, 0.058, UI.DEFAULT_BACKGROUND_OPACITY }

-- Per-element colors that Customize Theme can change one by one.
UI.STYLE = {
    titleText = { 1, 0.79, 0.39, 1 },
    headerText = { 0.58, 0.61, 0.67, 1 },
    rowText = { 0.88, 0.88, 0.90, 1 },
    accountText = { 0.88, 0.88, 0.90, 1 },
    rowOdd = { 0.10, 0.115, 0.145, 1 },
    rowEven = { 0.12, 0.135, 0.165, 1 },
    rowAccount = { 0.075, 0.083, 0.105, 1 },
    rowHover = { 1, 0.8, 0.4, 0.09 },
    selectedBorder = { 1, 0.79, 0.39, 1 },
    buttonText = { 0.88, 0.88, 0.90, 1 },
    buttonHover = { 1, 0.8, 0.4, 0.09 },
    tabBg = { 0.10, 0.115, 0.145, 1 },
    tabActiveBg = { 0.075, 0.083, 0.105, 1 },
    tabText = { 0.58, 0.61, 0.67, 1 },
    tabActiveText = { 1, 0.79, 0.39, 1 },
    alertBadge = { 0.80, 0.49, 0.20, 1 },
    alertBadgeText = { 0.035, 0.025, 0.02, 1 },
}

-- Fixed status colors used inside text with WoW color escapes (|cff...|r).
UI.GREEN = "|cff7edba0"
UI.DIM = "|cff939baa"
UI.AMBER = "|cffffca63"
UI.RED = "|cffff7366"

-- Fixed colors with a meaning that must not change with the theme.
UI.LOOTED_COLOR = { 1, 0.45, 0.40, 1 }
UI.UNLOCKED_COLOR = { 0.16, 0.36, 0.31, 1 }
UI.TRACK_COLOR = { 0.16, 0.18, 0.22, 1 }

local GOLD, TEXT, MUTED, TEAL = UI.GOLD, UI.TEXT, UI.MUTED, UI.TEAL
local PANEL, BORDER = UI.PANEL, UI.BORDER
local BUTTON_BG, BUTTON_BORDER = UI.BUTTON_BG, UI.BUTTON_BORDER
local STYLE = UI.STYLE
local WHITE = UI.WHITE

-------------------------------------------------------------------------------
-- Small table helpers
-------------------------------------------------------------------------------

-- Copy the numbered part of one table into another (used for colors).
function UI.Copy(target, source)
    for index = 1, #source do
        target[index] = source[index]
    end
end

-- Deep copy, so saved settings never share tables with the live state.
function UI.Clone(source)
    if type(source) ~= "table" then
        return source
    end
    local result = {}
    for key, value in pairs(source) do
        result[key] = UI.Clone(value)
    end
    return result
end

-------------------------------------------------------------------------------
-- UI.state: local preferences for this installation
--
-- Settings, Theme and Dashboard all read and change this one table. It is
-- never replaced, only filled, so other files may keep a local reference.
-- Optional fields that may be nil: theme, customTheme, lastPreset, profile,
-- profileScope, rowHeight and selectedKey.
-------------------------------------------------------------------------------

UI.STATE_DEFAULTS = {
    tab = "Roster",
    detail = true,
    showSwap = true,
    indentRoster = false,
    rosterFocus = false,
    raidsFocus = false,
    activitiesFocus = false,
    progressionFocus = false,
    trialsFocus = false,
    itemsFocus = false,
    font = UI.FONT,
    fontDelta = 0,
    density = "comfortable",
    currencyIcons = true,
    currencyIconSize = 24,
    classIcons = true,
    classIconSize = 22,
    statusStyle = "words",
    hiddenTabs = {},
    sidebarSide = "left",
    sidebarCollapsed = false,
    showAvailableContracts = true,
    contractTab = "all",
    contractSort = "recommended",
    contractSections = {},
    favoriteContracts = {},
    contractLists = {},
    selectedContractList = 1,
    includeKeyring = false,
    itemCollapsedCategories = {},
    itemOneBag = false,
    itemBagByBag = false,
    showKeyringItems = true,
    combineEquipmentCategories = false,
    itemTooltipOwnership = true,
    gameTooltipOwnership = false,
    itemCustomGroups = {},
    itemCategoryOverrides = {},
    itemGroupConfig = { order = {}, parents = {}, rules = {} },
    logo = "Interface\\Icons\\inv_soulash",
    scale = 1,
    opacity = 1,
    settingsBackgroundOpacity = 0.99,
    settingsBorderOpacity = 1,
    inventoryBackgroundOpacity = UI.DEFAULT_BACKGROUND_OPACITY,
    inventoryBorderOpacity = 1,
    equipmentBackgroundOpacity = UI.DEFAULT_BACKGROUND_OPACITY,
    equipmentBorderOpacity = 1,
    dungeonWidgetOpacity = 1,
    encounterTrackerOpacity = 1,
    columnWidths = {},
    rosterOffset = 0,
    fontRoles = {},
    rowGap = 3,
    borderSize = 1,
    windowBorderSize = 1,
    buttonBorderSize = 1,
    mainWindowBorderOpacity = 1,
    rosterSort = {},
    rosterView = "Overview",
    rosterViews = {},
    openTab = "last",
    window = { openLogin = false, combatHide = false, lockWindow = false, escClose = true },
    alerts = { reset = true, cache = true, expiring = true, boss = true, prestige = false, stale = true },
    alertStyle = "chat",
    numberFormats = { ash = "compact", shard = "compact", essence = "compact", artisan = "compact", gold = "compact" },
    goldDenominations = "icons",
    rosterGoldDenominations = false,
}

UI.state = {}
for key, value in pairs(UI.STATE_DEFAULTS) do
    UI.state[key] = UI.Clone(value)
end

-- Every column the roster can show. Settings > Roster Columns chooses which
-- ones are visible and in which order (UI.columnOrder).
UI.COLUMNS = {
    { key = "level", title = "Level", localeKey = "columnLevel" },
    { key = "ilvl", title = "Item level", localeKey = "columnIlvl" },
    { key = "runAsh", title = "Run Ash", localeKey = "columnRunAsh" },
    { key = "runShards", title = "Run Shards", localeKey = "columnRunShards" },
    { key = "gold", title = "Gold", localeKey = "columnGold" },
    { key = "seen", title = "Last played", localeKey = "columnSeen" },
    { key = "bonus", title = "Offering bonus", localeKey = "columnBonus" },
    { key = "offerings", title = "Offerings left", localeKey = "columnOfferings" },
    { key = "build", title = "Echo build", localeKey = "columnBuild" },
    { key = "anchor", title = "Soul anchor", localeKey = "columnAnchor" },
    { key = "location", title = "Location", localeKey = "columnLocation" },
    { key = "note", title = "Notes", localeKey = "columnNote" },
}
UI.COLUMN_TITLES = {}
UI.COLUMN_LOCALE_KEYS = {}
for _, column in ipairs(UI.COLUMNS) do
    UI.COLUMN_TITLES[column.key] = column.title
    UI.COLUMN_LOCALE_KEYS[column.key] = column.localeKey
end
function UI.ColumnLabel(key)
    local localeKey = UI.COLUMN_LOCALE_KEYS[key]
    return localeKey and addon.Locale.Text(localeKey) or UI.COLUMN_TITLES[key]
end
UI.DEFAULT_COLUMN_ORDER = { "level", "ilvl", "runAsh", "runShards", "gold", "note", "location", "seen" }

-- Named Roster layouts are local display preferences. They are never exported
-- in character sync. Built-in views provide useful starting layouts and do
-- not need to be copied into the saved view table.
UI.BUILTIN_ROSTER_VIEWS = {
    { name = "Overview", columns = { "level", "ilvl", "runAsh", "runShards", "gold", "note", "location", "seen" } },
    { name = "Gold", columns = { "gold", "level", "location", "seen" } },
    { name = "Progression", columns = { "level", "runAsh", "runShards", "bonus", "offerings", "anchor" } },
    { name = "Gear", columns = { "ilvl", "level", "build" } },
}

function UI.FindBuiltinRosterView(name)
    for _, view in ipairs(UI.BUILTIN_ROSTER_VIEWS) do
        if view.name == name then return view end
    end
end

function UI.CaptureRosterView()
    local widths = {}
    for key, width in pairs(UI.state.columnWidths) do
        widths[key] = width
    end
    local sorts = {}
    for index, sort in ipairs(UI.state.rosterSort) do
        sorts[index] = { key = sort.key, ascending = sort.ascending }
    end
    return {
        columnOrder = UI.Clone(UI.columnOrder),
        columnWidths = widths,
        rosterSort = sorts,
    }
end

function UI.ApplyRosterView(view)
    if type(view) ~= "table" or type(view.columnOrder) ~= "table" then return false end
    UI.SetColumnOrder(view.columnOrder)
    wipe(UI.state.columnWidths)
    if type(view.columnWidths) == "table" then
        for key, width in pairs(view.columnWidths) do
            if (key == "character" or UI.COLUMN_TITLES[key])
                and type(width) == "number" and width >= 20 and width <= 2000 then
                UI.state.columnWidths[key] = width
            end
        end
    end
    wipe(UI.state.rosterSort)
    if type(view.rosterSort) == "table" then
        for _, sort in ipairs(view.rosterSort) do
            if #UI.state.rosterSort < 2 and type(sort) == "table" and type(sort.ascending) == "boolean"
                and (sort.key == "character" or UI.COLUMN_TITLES[sort.key]) then
                UI.state.rosterSort[#UI.state.rosterSort + 1] =
                    { key = sort.key, ascending = sort.ascending }
            end
        end
    end
    UI.state.rosterOffset = 0
    return true
end

-- Like UI.state, this array is changed in place (wipe + refill), never replaced.
UI.columnOrder = {}
UI.Copy(UI.columnOrder, UI.DEFAULT_COLUMN_ORDER)

-- Replace the column order in place after checking every entry is a known,
-- unique column. An empty order is valid (Settings can untick every column);
-- a missing or damaged saved order falls back to the default order.
function UI.SetColumnOrder(order)
    local valid = type(order) == "table"
    local seen = {}
    if valid then
        for _, key in ipairs(order) do
            if not UI.COLUMN_TITLES[key] or seen[key] then
                valid = false
                break
            end
            seen[key] = true
        end
    end
    wipe(UI.columnOrder)
    UI.Copy(UI.columnOrder, valid and order or UI.DEFAULT_COLUMN_ORDER)
end

function UI.RosterColumnIndex(key)
    for index, selected in ipairs(UI.columnOrder) do
        if selected == key then return index end
    end
end

-- Both column selectors use the same ordering and sorting rules.
function UI.ToggleRosterColumn(key)
    local selected = UI.RosterColumnIndex(key)
    if selected then
        table.remove(UI.columnOrder, selected)
        for priority = #UI.state.rosterSort, 1, -1 do
            if UI.state.rosterSort[priority].key == key then table.remove(UI.state.rosterSort, priority) end
        end
    else
        UI.columnOrder[#UI.columnOrder + 1] = key
    end
end

function UI.OrderedRosterColumns()
    local ordered, unused = {}, {}
    for _, key in ipairs(UI.columnOrder) do
        ordered[#ordered + 1] = { key = key, title = UI.COLUMN_TITLES[key] }
    end
    for _, column in ipairs(UI.COLUMNS) do
        if not UI.RosterColumnIndex(column.key) then unused[#unused + 1] = column end
    end
    table.sort(unused, function(a, b) return string.lower(a.title) < string.lower(b.title) end)
    for _, column in ipairs(unused) do ordered[#ordered + 1] = column end
    return ordered
end

-------------------------------------------------------------------------------
-- Widget registries
--
-- Theme changes repaint every registered widget. Keys are the widgets
-- themselves, so registering twice cannot create duplicates, and the tables
-- stay as small as the widget pools.
-------------------------------------------------------------------------------

UI.labels = {}        -- [fontString] = { color = table, size = number, role = string }
UI.surfaces = {}      -- [frame] = background color table
UI.widgetSurfaces = {} -- [frame] = theme option controlling background and border
UI.windowSurfaces = {} -- [frame] = { background option, border option }
UI.buttons = {}       -- [button] = true
UI.checkboxes = {}    -- [button] = true
UI.resizeGrips = {}   -- [corner handle] = true
UI.scrollBars = {}    -- [vertical slider] = true
UI.progressFills = {} -- [texture] = true
UI.themeTextures = {} -- [texture] = theme color table
UI.popups = {}        -- [frame] = true (Settings, dialogs and prompts)

-- Tab pages. Each tab file registers a builder here:
--   UI.pageBuilders.Roster = function(parent) ... return page end
-- The returned page frame has page.Refresh(), which redraws it from
-- UI.model. UI/Window.lua builds a page the first time its tab is opened,
-- so tabs that are never visited never create their frames.
UI.pageBuilders = {}

local NO_OVERRIDE = {}
local backdrops = {}
local CYRILLIC_FONT = "Interface\\AddOns\\Ashoholic\\Fonts\\PTSansNarrow.ttf"

-- One backdrop description per border size. SetBackdrop copies the values,
-- so every widget can share the same small table.
function UI.Backdrop(edgeSize)
    edgeSize = edgeSize or UI.state.borderSize or 1
    local backdrop = backdrops[edgeSize]
    if not backdrop then
        backdrop = { bgFile = WHITE, edgeFile = WHITE, edgeSize = edgeSize }
        backdrops[edgeSize] = backdrop
    end
    return backdrop
end

function UI.SetVisible(widget, visible)
    if visible then
        widget:Show()
    else
        widget:Hide()
    end
end

-- Long names must stay on one line inside table cells and buttons.
function UI.NoWrap(fontString)
    if fontString.SetWordWrap then
        fontString:SetWordWrap(false)
    end
end

-- Returns the font file and size for a text role (title, header, character,
-- account, button, hint or body). Customize Theme can override each role.
function UI.FontFor(role, size)
    local state = UI.state
    local override = state.fontRoles[role] or NO_OVERRIDE
    return override.font or state.font, math.max(8, size + state.fontDelta + (override.delta or 0))
end

-- Theme fonts start with a safe default in case an imported font is missing.
-- Russian instead requires our bundled font, since that default may lack Cyrillic.
function UI.ApplyFont(fontString, role, size)
    local font, height = UI.FontFor(role, size)
    local label = UI.labels[fontString]
    local code = (label and label.locale) or (addon.Locale and addon.Locale.Active())
    if code == "ruRU" then
        -- Bundle this font ourselves: companion versions and client fonts vary.
        -- A successful SetFont alone does not prove that a font has Cyrillic.
        if not fontString:SetFont(CYRILLIC_FONT, height) then
            error("Ashoholic could not load " .. CYRILLIC_FONT
                .. ". Reinstall the complete Ashoholic folder, then restart the game.")
        end
        return height
    end
    fontString:SetFont(UI.FONT, height)
    if font ~= UI.FONT then
        fontString:SetFont(font, height)
    end
    return height
end

function UI.ApplyEditBoxFont(editBox)
    if addon.Locale and addon.Locale.Active() == "ruRU" then
        local _, height, flags = ChatFontNormal:GetFont()
        editBox:SetFont(CYRILLIC_FONT, height or 12, flags)
    else
        editBox:SetFontObject(ChatFontNormal)
    end
end

function UI.SetLabelLocale(fontString, code)
    local label = UI.labels[fontString]
    label.locale = code
    UI.ApplyFont(fontString, label.role, label.size)
end

-- Footers below an aligned viewport have limited space. Keep the whole line
-- visible even when a theme requests a larger font than that space allows.
function UI.FitFooter(fontString, maxHeight)
    local entry = UI.labels[fontString]
    UI.NoWrap(fontString)
    local height = UI.ApplyFont(fontString, entry.role, entry.size)
    local width = fontString:GetStringWidth()
    local fitted = math.min(height, maxHeight)
    if width > fontString:GetWidth() and width > 0 then
        fitted = math.min(fitted, math.floor(height * fontString:GetWidth() / width))
    end
    fitted = math.max(8, fitted)
    if fitted < height then UI.ApplyFont(fontString, entry.role, entry.size - (height - fitted)) end
    fontString:SetHeight(maxHeight)
end

-------------------------------------------------------------------------------
-- Widget constructors. Positions use the preview's convention: x grows to
-- the right and y grows DOWNWARD from the parent's top-left corner.
-------------------------------------------------------------------------------

function UI.Label(parent, text, x, y, width, size, color, role)
    size = size or 12
    color = color or TEXT
    role = role or (size >= 17 and "title" or (color == MUTED and "hint" or "body"))
    if role == "title" and color == GOLD then
        color = STYLE.titleText
    end
    local fontString = parent:CreateFontString(nil, "OVERLAY")
    UI.ApplyFont(fontString, role, size)
    UI.labels[fontString] = { color = color, size = size, role = role }
    fontString:SetPoint("TOPLEFT", x, -y)
    fontString:SetWidth(width)
    fontString:SetJustifyH("LEFT")
    fontString:SetJustifyV("TOP")
    fontString:SetTextColor(unpack(color))
    fontString:SetText(text or "")
    return fontString
end

-- Change a label's theme color and remember it, so later theme changes keep it.
function UI.Paint(fontString, color)
    local entry = UI.labels[fontString]
    if entry then
        entry.color = color
    end
    fontString:SetTextColor(unpack(color))
end

function UI.Surface(parent, x, y, width, height, color)
    color = color or PANEL
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetPoint("TOPLEFT", x, -y)
    panel:SetSize(width, height)
    panel:SetBackdrop(UI.Backdrop())
    panel:SetBackdropColor(unpack(color))
    panel:SetBackdropBorderColor(unpack(BORDER))
    UI.surfaces[panel] = color
    return panel
end

-- Change a surface's background color and remember it for theme repaints.
function UI.SetSurfaceColor(panel, color)
    if UI.surfaces[panel] then
        UI.surfaces[panel] = color
    end
    panel:SetBackdropColor(unpack(color))
end

-- Unlike the Blizzard template, this backdrop also renders on unnamed edit boxes.
function UI.EditBox(parent, name, x, y, width, height)
    local box = CreateFrame("EditBox", name, parent)
    box:SetPoint("TOPLEFT", x, -y)
    box:SetSize(width, height)
    box:SetBackdrop(UI.Backdrop())
    box:SetBackdropColor(unpack(PANEL))
    box:SetBackdropBorderColor(unpack(BORDER))
    UI.surfaces[box] = PANEL
    UI.ApplyEditBoxFont(box)
    box:SetTextInsets(6, 6, 0, 0)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

function UI.Button(parent, text, x, y, width, height, onClick)
    height = height or 28
    local button = CreateFrame("Button", nil, parent)
    button:SetPoint("TOPLEFT", x, -y)
    button:SetSize(width, height)
    button:SetBackdrop(UI.Backdrop(UI.state.buttonBorderSize))
    button:SetBackdropColor(unpack(BUTTON_BG))
    button:SetBackdropBorderColor(unpack(BUTTON_BORDER))
    button:SetHighlightTexture(WHITE)
    button:GetHighlightTexture():SetVertexColor(unpack(STYLE.buttonHover))
    button.text = UI.Label(button, text, 9, 7, width - 18, 11, STYLE.buttonText, "button")
    button.text:ClearAllPoints()
    button.text:SetPoint("LEFT", button, "LEFT", 9, 0)
    button.text:SetHeight(14)
    button.text:SetJustifyV("MIDDLE")
    UI.NoWrap(button.text)
    if onClick then
        button:SetScript("OnClick", onClick)
    end
    UI.buttons[button] = true
    return button
end

-- Dropdown labels leave a fixed space for the themed disclosure marker.
function UI.AddDropdownArrow(button)
    if button.dropdownArrow then return end
    local arrow = UI.Label(button, "v", 0, 0, 12, 11, GOLD, "button")
    arrow:ClearAllPoints()
    arrow:SetPoint("RIGHT", button, "RIGHT", -7, 0)
    button.dropdownArrow = arrow
    local function ResizeLabel()
        button.text:SetWidth(math.max(1, button:GetWidth() - 32))
    end
    button:HookScript("OnSizeChanged", ResizeLabel)
    ResizeLabel()
end

-- Each group lists fields in visual order; hidden fields are skipped.
function UI.SetTabOrder(fields)
    for index, field in ipairs(fields) do
        field:SetScript("OnTabPressed", function()
            local direction = IsShiftKeyDown() and -1 or 1
            for step = 1, #fields do
                local nextField = fields[((index - 1 + direction * step) % #fields) + 1]
                if nextField:IsVisible() then
                    field:ClearFocus()
                    nextField:SetFocus()
                    return
                end
            end
        end)
    end
end

-- A button remains the click target; the square only displays its state.
-- Use the client's filtered checkmark rather than separate subpixel squares.
function UI.AddCheckbox(button)
    local box = CreateFrame("Frame", nil, button)
    box:SetPoint("LEFT", 9, 0)
    box:SetSize(15, 15)
    box:SetBackdrop(UI.Backdrop(1))
    box.check = {}
    local check = box:CreateTexture(nil, "OVERLAY")
    check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetSize(18, 18)
    check:SetPoint("CENTER")
    box.check[1] = check
    box.partial = box:CreateTexture(nil, "OVERLAY")
    box.partial:SetTexture(WHITE)
    box.partial:SetSize(7, 2)
    box.partial:SetPoint("CENTER")
    button.checkbox = box
    button.text:ClearAllPoints()
    button.text:SetPoint("LEFT", button, "LEFT", 30, 0)
    button.text:SetJustifyV("MIDDLE")
    local function ResizeLabel()
        button.text:SetWidth(math.max(1, button:GetWidth() - 39))
    end
    button:HookScript("OnSizeChanged", ResizeLabel)
    ResizeLabel()
    UI.checkboxes[button] = true
    UI.SetCheckbox(button, false)
end

function UI.PaintCheckbox(button)
    local box = button.checkbox
    local selected = button.checkboxState or button.checkboxPartial
    local color = selected and GOLD or BUTTON_BG
    box:SetBackdrop(UI.Backdrop(1))
    box:SetBackdropColor(unpack(color))
    box:SetBackdropBorderColor(unpack(selected and GOLD or MUTED))
    -- Choose a dark or light mark so both bright and dark theme accents work.
    local function Linear(value)
        return value <= 0.04045 and value / 12.92 or ((value + 0.055) / 1.055) ^ 2.4
    end
    local light = 0.2126 * Linear(GOLD[1]) + 0.7152 * Linear(GOLD[2]) + 0.0722 * Linear(GOLD[3])
    local mark = light > 0.179 and 0 or 1
    for _, pixel in ipairs(box.check) do
        pixel:SetVertexColor(mark, mark, mark, 1)
        UI.SetVisible(pixel, button.checkboxState and not button.checkboxPartial)
    end
    box.partial:SetVertexColor(mark, mark, mark, 1)
    UI.SetVisible(box.partial, button.checkboxPartial)
end

function UI.SetCheckbox(button, checked, partial)
    button.checkboxState = checked and true or false
    button.checkboxPartial = partial and true or false
    UI.PaintCheckbox(button)
end

-- WoW 3.3.5 does not need a rotated texture: small overlapping squares
-- form two diagonal strokes, mirrored toward the appropriate corner.
function UI.ResizeGrip(handle, corner)
    local left = corner:find("LEFT", 1, true)
    local top = corner:find("TOP", 1, true)
    handle.resizeGripParts = {}
    for _, distance in ipairs({ 6, 10 }) do
        for x = 2, distance - 2 do
            local pixel = handle:CreateTexture(nil, "ARTWORK")
            pixel:SetTexture(WHITE)
            pixel:SetSize(1.5, 1.5)
            pixel:SetPoint(corner, handle, corner, left and x or -x,
                top and -(distance - x) or (distance - x))
            handle.resizeGripParts[#handle.resizeGripParts + 1] = pixel
        end
    end
    handle.PaintResizeGrip = function()
        local hover = handle.resizeGripHovered and 0.4 or 0
        local red, green, blue = GOLD[1] * 0.6, GOLD[2] * 0.6, GOLD[3] * 0.6
        for _, pixel in ipairs(handle.resizeGripParts) do
            pixel:SetVertexColor(red + (1 - red) * hover, green + (1 - green) * hover,
                blue + (1 - blue) * hover, 1)
        end
    end
    handle:HookScript("OnEnter", function()
        handle.resizeGripHovered = true
        handle.PaintResizeGrip()
    end)
    handle:HookScript("OnLeave", function()
        handle.resizeGripHovered = false
        handle.PaintResizeGrip()
    end)
    UI.resizeGrips[handle] = true
    handle.PaintResizeGrip()
end

-- Fixed-layout windows maximize by scaling. Settings opts into resizing
-- instead, keeping text size unchanged and restoring its normal dimensions.
function UI.MaximizeButton(window, x, y, height, normalScale, beforeMaximize, resizeToFit, maxScale)
    local button = UI.Button(window, "", x, y, 28, height)
    button.windowIconParts = {}
    local function IconLine(xOffset, yOffset, width, lineHeight)
        local line = button:CreateTexture(nil, "OVERLAY")
        line:SetTexture(WHITE)
        line:SetVertexColor(unpack(STYLE.buttonText))
        line:SetPoint("CENTER", button, "CENTER", xOffset, yOffset)
        line:SetSize(width, lineHeight)
        button.windowIconParts[#button.windowIconParts + 1] = line
        return line
    end
    -- One outlined square means maximize; the extra upper/right edges form
    -- the second, overlapping square when the button restores the window.
    IconLine(0, 3.5, 8, 1)
    IconLine(0, -3.5, 8, 1)
    IconLine(-3.5, 0, 1, 8)
    IconLine(3.5, 0, 1, 8)
    local backTop = IconLine(2, 5.5, 8, 1)
    local backRight = IconLine(5.5, 2, 1, 8)
    backTop:Hide()
    backRight:Hide()
    local maximized, normalPosition, normalWidth, normalHeight = false, nil, nil, nil
    button.ApplyScale = function()
        local scale = normalScale()
        if maximized then
            if resizeToFit then
                if maxScale then scale = math.min(scale, maxScale()) end
                window:SetSize((UIParent:GetWidth() - 32) / scale, (UIParent:GetHeight() - 32) / scale)
            else
                scale = math.min((UIParent:GetWidth() - 32) / window:GetWidth(),
                    (UIParent:GetHeight() - 32) / window:GetHeight())
            end
        end
        window:SetScale(scale)
    end
    button.IsMaximized = function() return maximized end
    button.Restore = function()
        if not maximized then return end
        maximized = false
        if resizeToFit then window:SetSize(normalWidth, normalHeight) end
        button.ApplyScale()
        window:ClearAllPoints()
        window:SetPoint(unpack(normalPosition))
        normalPosition = nil
        normalWidth, normalHeight = nil, nil
        backTop:Hide()
        backRight:Hide()
    end
    button:SetScript("OnClick", function()
        if maximized then
            button.Restore()
        else
            if beforeMaximize then beforeMaximize() end
            local point, relative, relativePoint, offsetX, offsetY = window:GetPoint(1)
            if not point then error("Ashoholic cannot maximize a window without a position.") end
            normalPosition = { point, relative or UIParent, relativePoint or point, offsetX or 0, offsetY or 0 }
            if resizeToFit then normalWidth, normalHeight = window:GetWidth(), window:GetHeight() end
            maximized = true
            button.ApplyScale()
            window:ClearAllPoints()
            window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
            backTop:Show()
            backRight:Show()
        end
    end)
    UI.TipProvider(button, function()
        UI.TipTitle(maximized and Text("restoreWindow") or Text("maximizeWindow"))
    end)
    return button
end

function UI.PaintScrollBar(bar)
    bar:SetBackdropColor(unpack(UI.BUTTON_BG))
    bar:SetBackdropBorderColor(unpack(UI.BORDER))
    bar:GetThumbTexture():SetVertexColor(unpack(UI.GOLD))
end

function UI.UpdateScrollBarVisibility(scroll, range)
    local bar = _G[scroll:GetName() .. "ScrollBar"]
    local visible = range > 0 and scroll:IsVisible()
    UI.SetVisible(bar, visible)
    UI.SetVisible(bar:GetThumbTexture(), visible)
end

-- Keep the template's slider and range handlers, but replace its artwork.
-- The template may show its arrow buttons again when the range changes;
-- their OnShow hooks keep them hidden without interfering with its handlers.
function UI.SkinScrollBar(scroll)
    local name = scroll:GetName()
    local bar = _G[name .. "ScrollBar"]
    local up = _G[name .. "ScrollBarScrollUpButton"]
    local down = _G[name .. "ScrollBarScrollDownButton"]
    if not bar or not up or not down or not bar:GetThumbTexture() then
        error("Ashoholic cannot find the scrollbar parts for " .. tostring(name) .. ".")
    end
    scroll.scrollBarHideable = true
    for _, arrow in ipairs({ up, down }) do
        arrow:HookScript("OnShow", function(self) self:Hide() end)
        arrow:Hide()
    end
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 0)
    bar:SetWidth(10)
    bar:SetBackdrop(UI.Backdrop(1))
    local thumb = bar:GetThumbTexture()
    thumb:SetTexture(UI.WHITE)
    thumb:SetTexCoord(0, 1, 0, 1)
    local function SizeThumb()
        thumb:SetSize(10, math.min(70, math.max(10, scroll:GetHeight() / 3)))
    end
    SizeThumb()
    scroll:HookScript("OnSizeChanged", SizeThumb)
    scroll:HookScript("OnScrollRangeChanged", function(self, _, range)
        UI.UpdateScrollBarVisibility(self, range or self:GetVerticalScrollRange())
    end)
    scroll:HookScript("OnHide", function() bar:Hide() end)
    scroll:HookScript("OnShow", function(self)
        UI.UpdateScrollBarVisibility(self, self:GetVerticalScrollRange())
    end)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(scroll, delta) end)
    UI.scrollBars[bar] = true
    UI.PaintScrollBar(bar)
    UI.UpdateScrollBarVisibility(scroll, scroll:GetVerticalScrollRange())
end

-- The name is required by UIPanelScrollFrameTemplate, which names its slider.
function UI.Scroll(parent, name, x, y, width, height)
    local scroll = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", x, -y)
    scroll:SetSize(width - UI.SCROLLBAR_WIDTH, height)
    UI.SkinScrollBar(scroll)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width - UI.SCROLLBAR_WIDTH, height)
    scroll:SetScrollChild(child)
    return scroll, child
end

-- Move a named scroll frame by mouse-wheel steps (30 pixels per step).
function UI.ScrollBy(scroll, delta)
    local bar = _G[scroll:GetName() .. "ScrollBar"]
    if bar then
        bar:SetValue(bar:GetValue() - delta * 30)
    end
end

-- Scroll frames clip drawing in 3.3.5, but not child mouse input.
function UI.ClipScrollMouse(widget, top, height, visibleTop, visibleBottom)
    local first, last = math.max(top, visibleTop), math.min(top + height, visibleBottom)
    if last <= first then
        widget:EnableMouse(false)
        widget:SetHitRectInsets(0, 0, 0, 0)
    else
        widget:SetHitRectInsets(0, 0, first - top, top + height - last)
        widget:EnableMouse(true)
    end
end

-- Keep the current scroll position valid after the content height changed.
function UI.ClampScroll(scroll, contentHeight, viewportHeight)
    local maximum = math.max(0, contentHeight - viewportHeight)
    scroll:UpdateScrollChildRect()
    UI.UpdateScrollBarVisibility(scroll, maximum)
    if scroll:GetVerticalScroll() > maximum then
        scroll:SetVerticalScroll(maximum)
    end
end

-- A thin progress bar. Create it once, then call UI.SetProgress on refresh.
function UI.Progress(parent, x, y, width)
    local track = parent:CreateTexture(nil, "ARTWORK")
    track:SetTexture(WHITE)
    track:SetPoint("TOPLEFT", x, -y)
    track:SetSize(width, 5)
    track:SetVertexColor(unpack(UI.TRACK_COLOR))
    local fill = parent:CreateTexture(nil, "OVERLAY")
    fill:SetTexture(WHITE)
    fill:SetPoint("TOPLEFT", track, "TOPLEFT")
    fill:SetSize(1, 5)
    fill:SetVertexColor(unpack(TEAL))
    UI.progressFills[fill] = true
    track.fill = fill
    track.fullWidth = width
    return track
end

-- Unknown progress hides the fill: an empty bar would wrongly suggest zero.
function UI.SetProgress(track, value, total)
    if type(value) ~= "number" or type(total) ~= "number" or total <= 0 then
        track.fill:Hide()
        return
    end
    local fraction = math.max(0, math.min(1, value / total))
    track.fill:SetWidth(math.max(1, track.fullWidth * fraction))
    track.fill:Show()
end

-- Page frame with the gold heading and muted subtitle from the preview.
function UI.Page(parent, heading, subtitle)
    local page = CreateFrame("Frame", nil, parent)
    page:SetPoint("TOPLEFT", 24, -UI.PAGE_TOP)
    page:SetSize(UI.CONTENT_WIDTH, UI.PAGE_HEIGHT)
    page.heading = UI.Label(page, heading, 0, 0, 720, 17, GOLD)
    page.subtitle = UI.Label(page, subtitle, 0, 27, UI.CONTENT_WIDTH, 11, MUTED)
    return page
end

-- A "title ......... value" line inside a panel. Returns the value label.
function UI.DetailLine(parent, title, value, y)
    local titleLabel = UI.Label(parent, title, 16, y, 168, 11, MUTED)
    local valueLabel = UI.Label(parent, value, 184, y, parent:GetWidth() - 200, 11)
    valueLabel:SetJustifyH("RIGHT")
    valueLabel.title = titleLabel
    return valueLabel
end

-- Character name in class color, optionally with the class icon.
function UI.ClassName(character)
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[character.class]
    local r, g, b = 0.88, 0.88, 0.90
    if color then
        r, g, b = color.r, color.g, color.b
    end
    local icon = ""
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[character.class]
    if UI.state.classIcons and coords then
        icon = string.format(
            "|TInterface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes:%d:%d:0:0:256:256:%d:%d:%d:%d|t ",
            UI.state.classIconSize, UI.state.classIconSize,
            coords[1] * 256, coords[2] * 256, coords[3] * 256, coords[4] * 256)
    end
    return string.format("%s|cff%02x%02x%02x%s|r", icon, r * 255, g * 255, b * 255, character.name)
end

-------------------------------------------------------------------------------
-- Tooltips
--
-- Every widget uses the same two scripts, set only once. A widget either has
-- fixed text (UI.Tip) or a provider function (UI.TipProvider) that writes
-- fresh lines when the mouse enters. Providers read the data stored on the
-- widget at that moment, so refreshes never have to build tooltip tables.
-------------------------------------------------------------------------------

function UI.TipTitle(text)
    GameTooltip:AddLine(text, GOLD[1], GOLD[2], GOLD[3])
end

-- Adds "left .... right" when right is given, otherwise a wrapped line.
function UI.TipLine(left, right, color)
    local r, g, b = 0.85, 0.87, 0.9
    if color then
        r, g, b = color[1], color[2], color[3]
    end
    if right ~= nil then
        GameTooltip:AddDoubleLine(left, right, r, g, b, r, g, b)
    else
        GameTooltip:AddLine(left, r, g, b, true)
    end
end

-------------------------------------------------------------------------------
-- Russian text in Blizzard tooltips.
--
-- GameTooltip draws its lines with the game client's own font. On an English,
-- German, Spanish or French client that font has no Cyrillic letters, so
-- Russian Ashoholic text would show as "?". Ashoholic's own labels already use
-- the bundled font (UI.ApplyFont), but GameTooltip is shared with the game and
-- every other addon. So we switch only the lines of a tooltip Ashoholic just
-- filled, remember each line's original font, and put the originals back as
-- soon as the tooltip is cleared (next SetOwner/SetHyperlink) or hidden.
-------------------------------------------------------------------------------

local tooltipOriginalFonts = {} -- [tooltip] = { [fontString] = { file, height, flags } }

local function RestoreTooltipFonts(tooltip)
    local saved = tooltipOriginalFonts[tooltip]
    if not saved then return end
    tooltipOriginalFonts[tooltip] = nil
    for fontString, original in pairs(saved) do
        fontString:SetFont(original[1], original[2], original[3])
    end
end

-- Gives lines firstLine..last of a named tooltip the bundled Cyrillic font.
-- Call it after adding lines and before tooltip:Show(), so the tooltip sizes
-- itself with the new font. Does nothing unless Russian is active.
function UI.ApplyTooltipFont(tooltip, firstLine)
    if not (addon.Locale and addon.Locale.Active() == "ruRU") then return end
    local name = tooltip and tooltip.GetName and tooltip:GetName()
    if not name then return end
    if not tooltip.ashoholicFontRestoreHooked then
        -- OnTooltipCleared runs whenever the tooltip is reused for something
        -- else; OnHide covers a tooltip that simply closes.
        tooltip:HookScript("OnTooltipCleared", RestoreTooltipFonts)
        tooltip:HookScript("OnHide", RestoreTooltipFonts)
        tooltip.ashoholicFontRestoreHooked = true
    end
    local saved = tooltipOriginalFonts[tooltip] or {}
    tooltipOriginalFonts[tooltip] = saved
    for index = firstLine or 1, tooltip:NumLines() do
        for _, side in ipairs({ "Left", "Right" }) do
            local fontString = _G[name .. "Text" .. side .. index]
            if fontString and not saved[fontString] then
                local file, height, flags = fontString:GetFont()
                if file then
                    saved[fontString] = { file, height, flags }
                    fontString:SetFont(CYRILLIC_FONT, height, flags)
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Russian text in the center-screen raid-warning area.
--
-- Settings > Alerts > "Center of screen" shows reminders with Blizzard's
-- RaidNotice_AddMessage. Its two lines (RaidWarningFrameSlot1 and 2) use
-- GameFontNormalHuge, which is Friz Quadrata on English, German, Spanish and
-- French clients: that font has no Cyrillic letters. (Chat is fine: chat
-- windows use Arial Narrow, which has them.) The same two lines also show real
-- raid warnings, so we never change their font for good.
--
-- Blizzard writes every line through the global RaidNotice_SetSlot, also when
-- an older message moves up from the second line to the first. A hook on that
-- function gives a line the bundled font only while it shows one of our
-- reminders, and puts the line's original font back as soon as it shows
-- anything else (for example the next real raid warning).
-------------------------------------------------------------------------------

local noticeTexts = {}         -- [text] = true: Russian reminders we put on screen
local noticeOriginalFonts = {} -- [line] = { file, height, flags } while it uses our font
local noticeHooked = false

-- Runs right after Blizzard's RaidNotice_SetSlot(line, text, color, minHeight).
local function OnRaidNoticeSlotSet(line, text, _, minHeight)
    local original = noticeOriginalFonts[line]
    if noticeTexts[text] then
        if original then return end -- already uses our font
        local file, height, flags = line:GetFont()
        if not file then return end
        noticeOriginalFonts[line] = { file, height, flags }
        line:SetFont(CYRILLIC_FONT, height, flags)
    elseif original then
        noticeOriginalFonts[line] = nil
        line:SetFont(original[1], original[2], original[3])
    else
        return -- someone else's message on an unchanged line
    end
    -- SetFont resets the text size, but Blizzard had just set this starting
    -- height for its grow-and-shrink animation, so set it again.
    if minHeight then line:SetTextHeight(minHeight) end
end

-- Shows text like a raid warning, readable in every display language.
function UI.ShowCenterNotice(text)
    if addon.Locale and addon.Locale.Active() == "ruRU" and RaidNotice_SetSlot then
        if not noticeHooked then
            -- hooksecurefunc runs our function after Blizzard's, without
            -- replacing it, so real raid warnings keep working normally.
            hooksecurefunc("RaidNotice_SetSlot", OnRaidNoticeSlotSet)
            noticeHooked = true
        end
        -- Keep only our texts that are still on one of the two lines (one of
        -- them may still move up), plus the new one, so this list stays tiny.
        local kept = {}
        for _, shown in ipairs({ RaidWarningFrame.slot1_text or false, RaidWarningFrame.slot2_text or false }) do
            if shown and noticeTexts[shown] then kept[shown] = true end
        end
        kept[text] = true
        noticeTexts = kept
    end
    RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo["RAID_WARNING"])
end

local function ShowTip(owner)
    GameTooltip:SetOwner(owner, owner.tipAnchor or "ANCHOR_RIGHT")
    if owner.tipProvider then
        owner.tipProvider(owner)
    elseif owner.tipTitle then
        UI.TipTitle(owner.tipTitle)
        if owner.tipBody then
            UI.TipLine(owner.tipBody)
        end
    end
    if GameTooltip:NumLines() > 0 then
        UI.ApplyTooltipFont(GameTooltip)
        GameTooltip:Show()
    else
        GameTooltip:Hide()
    end
end

local function HideTip(owner)
    if GameTooltip:IsOwned(owner) then
        GameTooltip:Hide()
    end
end

local function HookTip(widget)
    if not widget.ashoholicTip then
        widget.ashoholicTip = true
        widget:EnableMouse(true)
        widget:SetScript("OnEnter", ShowTip)
        widget:SetScript("OnLeave", HideTip)
    end
end

-- Fixed tooltip text.
function UI.Tip(widget, title, body, anchor)
    widget.tipTitle, widget.tipBody, widget.tipAnchor = title, body, anchor
    HookTip(widget)
end

-- Tooltip written on hover by provider(widget).
function UI.TipProvider(widget, provider, anchor)
    widget.tipProvider, widget.tipAnchor = provider, anchor
    HookTip(widget)
end

-- Redraw an open tooltip after its widget's data changed.
function UI.RefreshTip(widget)
    if GameTooltip:IsOwned(widget) and widget:IsVisible() then
        ShowTip(widget)
    end
end

-------------------------------------------------------------------------------
-- Text formatters. Unknown values stay "Unknown"; they are never shown as 0.
-------------------------------------------------------------------------------

function UI.FormatNumber(value)
    if type(value) ~= "number" then
        return Text("unknown")
    end
    -- Negative zero compares equal to zero but can retain its sign in format.
    if value == 0 then return "0" end
    local text = string.format("%.0f", math.floor(value))
    local sign = ""
    if string.sub(text, 1, 1) == "-" then
        sign, text = "-", string.sub(text, 2)
    end
    local groups = {}
    while #text > 3 do
        table.insert(groups, 1, string.sub(text, -3))
        text = string.sub(text, 1, -4)
    end
    table.insert(groups, 1, text)
    return sign .. table.concat(groups, ",")
end

-- Compact display never changes the stored value. Tooltips use the full
-- formatter so rounding does not hide the exact amount.
function UI.FormatCurrency(value, currency)
    if type(value) ~= "number" then return Text("unknown") end
    if UI.state.numberFormats[currency] ~= "compact" then return UI.FormatNumber(value) end
    local amount = math.abs(value)
    local scales = { { 1000000000000, "T" }, { 1000000000, "B" }, { 1000000, "M" }, { 1000, "K" } }
    for _, scale in ipairs(scales) do
        if amount >= scale[1] or (amount >= 1000 and amount >= scale[1] - scale[1] / 2000000) then
            return string.format("%.3f", value / scale[1]) .. scale[2]
        end
    end
    return UI.FormatNumber(value)
end

local COIN_ICONS = {
    g = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:0:0|t",
    s = "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:0:0|t",
    c = "|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:0:0|t",
}

local function Denomination(letter)
    return UI.state.goldDenominations == "icons" and COIN_ICONS[letter] or letter
end

function UI.FormatCopper(copper, exact, wholeGoldOnly)
    if type(copper) ~= "number" then
        return Text("unknown")
    end
    local goldValue = math.floor(copper / 10000)
    if wholeGoldOnly and not exact then
        return UI.FormatCurrency(goldValue, "gold") .. Denomination("g")
    end
    if not exact and UI.state.numberFormats.gold == "compact" and goldValue >= 1000 then
        return UI.FormatCurrency(copper / 10000, "gold") .. Denomination("g")
    end
    local gold = UI.FormatNumber(goldValue)
    local silver = math.floor((copper % 10000) / 100)
    return gold .. Denomination("g") .. " " .. silver .. Denomination("s") .. " " .. (copper % 100) .. Denomination("c")
end

-- Whole gold only, for small spaces such as a quest cost.
function UI.FormatGold(copper)
    if type(copper) ~= "number" then
        return Text("unknown")
    end
    local gold = math.floor(copper / 10000)
    if gold > 0 then
        return UI.FormatCurrency(copper / 10000, "gold") .. Denomination("g")
    end
    local silver = math.floor((copper % 10000) / 100)
    if silver > 0 then
        return silver .. Denomination("s")
    end
    return (copper % 100) .. Denomination("c")
end

-- Ages use time() (seconds since 1970), the same clock as every saved updatedAt.
function UI.FormatLastSeen(timestamp)
    if type(timestamp) ~= "number" then
        return Text("unknown")
    end
    local elapsed = time() - timestamp
    if elapsed < 60 then
        return Text("timeJustNow")
    elseif elapsed < 3600 then
        return Text("timeMinutesAgo", { count = math.floor(elapsed / 60) })
    elseif elapsed < 86400 then
        return Text("timeHoursAgo", { count = math.floor(elapsed / 3600) })
    end
    return Text("timeDaysAgo", { count = math.floor(elapsed / 86400) })
end

function UI.RemainingTime(seconds)
    if seconds >= 86400 then
        return Text("timeRemainingDaysHours", {
            days = math.floor(seconds / 86400), hours = math.floor((seconds % 86400) / 3600),
        })
    elseif seconds >= 3600 then
        return Text("timeRemainingHoursMinutes", {
            hours = math.floor(seconds / 3600), minutes = math.floor((seconds % 3600) / 60),
        })
    elseif seconds >= 60 then
        return Text("timeRemainingMinutes", { minutes = math.floor(seconds / 60) })
    end
    return Text("timeRemainingUnderMinute")
end

-- Torment tier names come from the companion's display rules (nil when the
-- rules could not be read).
function UI.TierName(tier, rules)
    if tier == nil then
        return Text("unknown")
    end
    return rules and rules.tierNames[tier] or Text("unknownTier", { tier = tier })
end

function UI.Short(number)
    if number >= 1000000 then
        return string.format("%.1fm", number / 1000000)
    elseif number >= 1000 then
        return string.format("%.2fk", number / 1000)
    end
    return tostring(number)
end

-------------------------------------------------------------------------------
-- Popups and the shared dialog
-------------------------------------------------------------------------------

-- A movable top-level window. Adding its name to UISpecialFrames lets the
-- Escape key close it, which also runs its OnHide clean-up.
function UI.Popup(name, width, height)
    local popup = CreateFrame("Frame", name, UIParent)
    popup:SetSize(width, height)
    popup:SetPoint("CENTER")
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(120)
    popup:SetToplevel(true)
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    popup:SetMovable(true)
    popup:RegisterForDrag("LeftButton")
    popup:SetScript("OnDragStart", popup.StartMoving)
    popup:SetScript("OnDragStop", popup.StopMovingOrSizing)
    popup:SetBackdrop(UI.Backdrop(1))
    UI.PaintPopup(popup)
    popup:Hide()
    tinsert(UISpecialFrames, name)
    UI.popups[popup] = true
    return popup
end

function UI.PaintPopup(popup)
    local background = UI.BACKGROUND
    local settings = popup == UI.settingsFrame
    if settings then popup:SetBackdrop(UI.Backdrop(UI.state.windowBorderSize)) end
    popup:SetBackdropColor(background[1], background[2], background[3],
        settings and UI.state.settingsBackgroundOpacity or 0.99)
    popup:SetBackdropBorderColor(GOLD[1] * 0.6, GOLD[2] * 0.6, GOLD[3] * 0.6,
        settings and UI.state.settingsBorderOpacity or 1)
end

local dialog

local function DialogAccept()
    local options = dialog.options or NO_OVERRIDE
    local value = dialog.box:GetText()
    if options.validate then
        local errorText = options.validate(value)
        if errorText then
            dialog.text:SetText(addon.Locale.Message(errorText))
            dialog.box:SetFocus()
            dialog.box:HighlightText()
            return
        end
    end
    -- Accepted: clear the options first so OnHide does not run onCancel.
    dialog.options = nil
    dialog:Hide()
    if options.onAccept then
        options.onAccept(value)
    end
end

local function BuildDialog()
    dialog = UI.Popup("AshoholicLiveDialog", 460, 262)
    -- Only the header moves this window. Dragging a nested scrollbar must
    -- not also drag its movable parent in the opposite direction.
    dialog:RegisterForDrag()
    dialog:SetScript("OnDragStart", nil)
    dialog:SetScript("OnDragStop", nil)
    dialog.dragHandle = CreateFrame("Frame", nil, dialog)
    dialog.dragHandle:SetPoint("TOPLEFT")
    dialog.dragHandle:SetPoint("TOPRIGHT")
    dialog.dragHandle:SetHeight(40)
    dialog.dragHandle:EnableMouse(true)
    dialog.dragHandle:RegisterForDrag("LeftButton")
    dialog.dragHandle:SetScript("OnDragStart", function() dialog:StartMoving() end)
    dialog.dragHandle:SetScript("OnDragStop", function() dialog:StopMovingOrSizing() end)
    dialog.title = UI.Label(dialog, "", 18, 16, 424, 15, GOLD)
    dialog.text = UI.Label(dialog, "", 18, 46, 424, 11)
    dialog.boxBg = UI.Surface(dialog, 14, 118, 432, 78, { 0.02, 0.025, 0.035, 1 })
    -- Multiline edit boxes grow with their text, so the scroll frame must
    -- clip both the text and its selection to the dialog's input area.
    dialog.boxScroll = CreateFrame("ScrollFrame", "AshoholicDialogInputScroll", dialog.boxBg,
        "UIPanelScrollFrameTemplate")
    dialog.boxScroll:SetPoint("TOPLEFT", 8, -8)
    dialog.boxScroll:SetSize(390, 62)
    UI.SkinScrollBar(dialog.boxScroll)
    dialog.boxScroll:EnableMouseWheel(true)
    dialog.boxScroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local bar = _G[dialog.boxScroll:GetName() .. "ScrollBar"]
    bar:HookScript("OnMouseDown", function() dialog.scrolling = true end)
    bar:HookScript("OnMouseUp", function() dialog.scrolling = false end)
    dialog.box = CreateFrame("EditBox", nil, dialog.boxScroll)
    dialog.box:SetSize(390, 62)
    dialog.box:SetMultiLine(true)
    -- No length limit: exported theme strings are much longer than a name.
    dialog.box:SetMaxLetters(0)
    dialog.box:SetAutoFocus(false)
    UI.ApplyEditBoxFont(dialog.box)
    dialog.boxScroll:SetScrollChild(dialog.box)
    dialog.box:EnableMouseWheel(true)
    dialog.box:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(dialog.boxScroll, delta) end)
    dialog.box:SetScript("OnTextChanged", function()
        dialog.boxScroll:UpdateScrollChildRect()
    end)
    dialog.box:SetScript("OnCursorChanged", function(_, _, y, _, height)
        -- Scrolling can notify the focused edit box about its cursor.
        -- Revealing the caret then would fight the player's scrollbar drag.
        if dialog.scrolling then return end
        local scroll = dialog.boxScroll
        local top, offset = -y, scroll:GetVerticalScroll()
        local bottom = top + height
        if top < offset then
            scroll:SetVerticalScroll(math.max(0, top))
        elseif bottom > offset + scroll:GetHeight() then
            scroll:SetVerticalScroll(math.min(scroll:GetVerticalScrollRange(), bottom - scroll:GetHeight()))
        end
    end)
    dialog.box:SetScript("OnEscapePressed", function() dialog:Hide() end)
    dialog:SetScript("OnHide", function(self)
        self:StopMovingOrSizing()
        self.scrolling = false
        self.box:ClearFocus()
        local options = self.options
        self.options = nil
        if options and options.onCancel then
            options.onCancel()
        end
    end)
    dialog.primary = UI.Button(dialog, "", 18, 216, 200, 28, DialogAccept)
    dialog.secondary = UI.Button(dialog, addon.Locale.Text("cancel"), 242, 216, 200, 28, function()
        dialog:Hide()
    end)
end

--[[
    UI.Dialog(title, text, options) shows a message, optionally with a text box.
    options (all optional):
      box       - starting text; shows the text box when not nil
      singleLine - Enter accepts a short text input instead of adding a line
      readOnly  - display the scrollable text box without editing or focusing
      largeBox  - larger window and text area for long theme strings
      primary   - main button text; also shows a Cancel button
      validate  - function(value) returning an error text, or nil when valid
      onAccept  - function(value) called after a valid accept
      onCancel  - function() called when the dialog closes without accepting
]]
function UI.Dialog(title, text, options)
    if not dialog then
        BuildDialog()
    end
    -- Closing an older dialog first runs its onCancel, so its clean-up
    -- (for example restoring a color) is never skipped.
    if dialog:IsShown() then
        dialog:Hide()
    end
    options = options or {}
    dialog:SetScale(UI.settingsFrame and UI.settingsFrame:GetScale() or 1)
    local width, height = options.largeBox and 740 or 460, options.largeBox and 480 or 262
    local boxTop = options.largeBox and 90 or 118
    local boxHeight = height - boxTop - 66
    dialog:SetSize(width, height)
    dialog.title:SetWidth(width - 36)
    dialog.text:SetWidth(width - 36)
    dialog.text:SetHeight(options.box ~= nil and boxTop - 56 or height - 104)
    dialog.boxBg:ClearAllPoints()
    dialog.boxBg:SetPoint("TOPLEFT", 14, -boxTop)
    dialog.boxBg:SetSize(width - 28, boxHeight)
    dialog.boxScroll:SetSize(width - 70, boxHeight - 16)
    dialog.box:SetSize(width - 70, boxHeight - 16)
    dialog.primary:ClearAllPoints()
    dialog.primary:SetPoint("TOPLEFT", 14, -(height - 46))
    dialog.secondary:ClearAllPoints()
    dialog.secondary:SetPoint("TOPLEFT", width - 214, -(height - 46))
    dialog.title:SetText(title)
    dialog.text:SetText(text)
    UI.SetVisible(dialog.boxBg, options.box ~= nil)
    dialog.box:EnableMouse(not options.readOnly)
    dialog.box:EnableKeyboard(not options.readOnly)
    dialog.box:SetMultiLine(not options.singleLine)
    dialog.box:SetScript("OnEnterPressed", options.singleLine and DialogAccept or nil)
    dialog.box:SetText(options.box or "")
    dialog.boxScroll:SetVerticalScroll(0)
    dialog.primary.text:SetText(options.primary or addon.Locale.Text("okay"))
    dialog.secondary.text:SetText(options.secondary or addon.Locale.Text("cancel"))
    UI.SetVisible(dialog.secondary, options.primary ~= nil)
    dialog.options = options
    dialog:Show()
    dialog:Raise()
    if options.box and not options.readOnly then
        dialog.box:SetFocus()
        dialog.box:HighlightText()
    end
end

function UI.HideDialog()
    if dialog then
        dialog:Hide()
    end
end

-------------------------------------------------------------------------------
-- Work for the next screen frame
--
-- UI.NextFrame(fn) runs fn once, on the next frame WoW draws. It is used to
--   * redraw once after many saved-data changes arrive together, and
--   * react to a window closing only after WoW's Escape handler has
--     finished closing the other windows in UISpecialFrames.
-- Asking twice for the same function before it runs queues it only once.
-- The helper frame is hidden while the queue is empty, so it costs nothing
-- when there is no work.
-------------------------------------------------------------------------------

local pending, spare, queued = {}, {}, {}
local runner = CreateFrame("Frame")
runner:Hide()
runner:SetScript("OnUpdate", function(self)
    self:Hide()
    -- Swap the lists first: work queued while these functions run goes to
    -- the other list and runs on the following frame.
    local list = pending
    pending, spare = spare, list
    for index = 1, #list do
        local work = list[index]
        list[index] = nil
        queued[work] = nil
        -- An error in one function must not drop the rest of the queue, so
        -- it is reported through WoW's error handler instead of stopping here.
        local ok, problem = pcall(work)
        if not ok then
            geterrorhandler()(problem)
        end
    end
end)

function UI.NextFrame(work)
    if not queued[work] then
        queued[work] = true
        pending[#pending + 1] = work
        runner:Show()
    end
end
