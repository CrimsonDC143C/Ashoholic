--[[
    UI/Theme.lua - themes, appearance, profiles and saving local preferences.

    Everything here is LOCAL to this WoW installation: themes, fonts, column
    choices and profiles are saved through Data.SaveDashboardSettings and
    Data.SaveUIProfiles. None of it is part of an account snapshot, so it is
    never sent by Sync.

    How the pieces fit together:

      UI.LoadSettings()    - once per session, after login: reads the saved
                             preferences, then applies the active profile.
      UI.ApplyPreset(t)    - restores a built-in theme's colors and defaults.
      UI.ApplyAppearance() - repaints every registered widget with the current
                             colors, fonts and border size, then redraws.
      UI.SaveSettings()    - writes preferences back to Data. It runs when a
                             window closes and on logout, never every frame.

    Profiles bundle an appearance plus some layout options. A profile applies
    to the whole WoW account, or to one character (bound by character GUID).
]]

local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local UI = addon.UI
local Text = addon.Locale.Text

if not Data or not UI or not UI.Label then
    error("Ashoholic UI/Theme.lua loaded before UI/Widgets.lua.")
end

local state = UI.state
local Copy, Clone = UI.Copy, UI.Clone
local GOLD, TEXT, MUTED, TEAL = UI.GOLD, UI.TEXT, UI.MUTED, UI.TEAL
local PANEL, BORDER, BACKGROUND = UI.PANEL, UI.BORDER, UI.BACKGROUND
local BUTTON_BG, BUTTON_BORDER, STYLE = UI.BUTTON_BG, UI.BUTTON_BORDER, UI.STYLE

-------------------------------------------------------------------------------
-- Built-in presets, logos and Settings sections
-------------------------------------------------------------------------------

-- Text colors used when a preset does not define its own.
local DEFAULT_TEXT = { 0.88, 0.88, 0.90, 1 }
local DEFAULT_MUTED = { 0.58, 0.61, 0.67, 1 }
local DEFAULT_TEAL = { 0.40, 0.86, 0.78, 1 }
local DEFAULT_BADGE_TEXT = { 0.035, 0.025, 0.02, 1 }
-- Older custom themes and theme strings used these fixed badge colors.
local LEGACY_BADGE = { 0.545, 0.306, 0.208, 1 }
local LEGACY_BADGE_TEXT = { 1, 0.89, 0.71, 1 }

UI.THEMES = {
    { name = "Ember & Ash", description = "themeEmber",
      background = { 0.035, 0.042, 0.058 }, panel = { 0.075, 0.083, 0.105 },
      border = { 0.19, 0.21, 0.26 }, accent = { 1, 0.79, 0.39 }, badge = { 0.80, 0.49, 0.20 } },
    { name = "Frostbound", description = "themeFrost",
      background = { 0.025, 0.05, 0.085 }, panel = { 0.05, 0.09, 0.14 },
      border = { 0.16, 0.27, 0.38 }, accent = { 0.45, 0.8, 1 }, badge = { 0.32, 0.67, 0.85 } },
    { name = "Void Walker", description = "themeVoid",
      background = { 0.05, 0.02, 0.08 }, panel = { 0.09, 0.05, 0.13 },
      border = { 0.27, 0.17, 0.36 }, accent = { 0.8, 0.55, 1 }, badge = { 0.68, 0.43, 0.85 } },
    { name = "Fel Ember", description = "themeFel",
      background = { 0.03, 0.05, 0.025 }, panel = { 0.06, 0.09, 0.05 },
      border = { 0.2, 0.32, 0.14 }, accent = { 0.55, 1, 0.3 }, badge = { 0.48, 0.72, 0.24 } },
    { name = "Blood Crimson", description = "themeBlood",
      background = { 0.06, 0.015, 0.02 }, panel = { 0.11, 0.03, 0.04 },
      border = { 0.36, 0.1, 0.12 }, accent = { 1, 0.35, 0.35 }, badge = { 0.86, 0.32, 0.35 } },
    { name = "Holy Light", description = "themeHoly",
      background = { 0.08, 0.075, 0.06 }, panel = { 0.13, 0.12, 0.09 },
      border = { 0.5, 0.44, 0.26 }, accent = { 1, 0.92, 0.55 }, badge = { 0.82, 0.70, 0.36 } },
    { name = "Old Parchment", description = "themeParchment",
      background = { 0.1, 0.078, 0.05 }, panel = { 0.15, 0.12, 0.08 },
      border = { 0.45, 0.34, 0.2 }, accent = { 0.94, 0.85, 0.63 },
      text = { 0.95, 0.91, 0.82 }, muted = { 0.63, 0.56, 0.45 }, badge = { 0.76, 0.62, 0.40 } },
    { name = "Terminal", description = "themeTerminal",
      background = { 0, 0, 0 }, panel = { 0.02, 0.05, 0.02 },
      border = { 0.12, 0.56, 0.25 }, accent = { 0.2, 1, 0.4 },
      text = { 0.67, 1, 0.73 }, muted = { 0.12, 0.56, 0.25 }, teal = { 0.4, 1, 0.67 },
      badge = { 0.22, 0.74, 0.38 } },
}

UI.LOGOS = {
    "Interface\\Icons\\inv_soulash", "Interface\\Icons\\inv_misc_supersoulash",
    "Interface\\Icons\\inv_10_jewelcrafting3_soulcage_frost", "Interface\\Icons\\ability_argus_soulbombdebufflarge",
    "Interface\\Icons\\Spell_Shadow_SoulGem", "Interface\\Icons\\Spell_Fire_Fire",
    "Interface\\Icons\\Achievement_Boss_LichKing", "Interface\\Icons\\INV_Misc_Coin_02",
    "Interface\\Icons\\INV_Misc_Bag_10", "Interface\\Icons\\Spell_Shadow_DeathCoil",
    "Interface\\Icons\\Spell_Frost_FrostShock", "Interface\\Icons\\INV_Misc_Book_09",
}

UI.SECTIONS = {
    { name = "Language", text = "" },
    { name = "Themes", text = "Pick a complete look. Every preset recolors the whole window instantly." },
    { name = "Customize Theme", text = "Adjust colors, fonts and layout." },
    { name = "Icons", text = "Currency icons, class icons, raid status symbols and the Ashoholic logo." },
    { name = "Roster Columns", text = "Choose which character details become columns, and in which order." },
    { name = "Numbers & Currency", text = "Choose full or compact currency values and gold denominations." },
    { name = "Tabs & Views", text = "Hide tabs you never use and choose what opens first." },
    { name = "Inventory", text = "Keyring visibility and bank item details." },
    { name = "Item Groups", text = "Organize items with manual assignments, nested groups and automatic rules." },
    { name = "Accounts", text = "Optional aliases, account colors and default grouping." },
    { name = "Alerts", text = "Reminders for resets, caches, Prestige and watched bosses." },
    { name = "Profiles & Sharing", text = "Keep different setups and share themes with friends." },
    { name = "Sync", text = "Combine several WoW accounts into one roster." },
    { name = "Help", text = "What the data means and how to sync accounts." },
}
UI.SECTION_TEXT_KEYS = {
    ["Themes"] = "settingsThemesHelp", ["Customize Theme"] = "settingsCustomizeHelp",
    ["Icons"] = "settingsIconsHelp", ["Roster Columns"] = "settingsColumnsHelp",
    ["Numbers & Currency"] = "settingsNumbersHelp", ["Tabs & Views"] = "settingsTabsHelp",
    ["Inventory"] = "settingsInventoryHelp", ["Item Groups"] = "settingsGroupsHelp",
    ["Accounts"] = "settingsAccountsHelp", ["Alerts"] = "settingsAlertsHelp",
    ["Profiles & Sharing"] = "settingsProfilesHelp", ["Sync"] = "settingsSyncHelp",
    ["Help"] = "settingsHelpHelp", ["Language"] = "settingsLanguageHelp",
}

-- The order of these colors is part of saved themes and shared theme
-- strings: never reorder them, only append (and then update ValidAppearance).
UI.STYLE_KEYS = {
    "titleText", "headerText", "rowText", "accountText", "rowOdd", "rowEven", "rowAccount",
    "rowHover", "selectedBorder", "buttonText", "buttonHover", "tabBg", "tabActiveBg", "tabText", "tabActiveText",
    "alertBadge", "alertBadgeText",
}
UI.THEME_COLORS = { BACKGROUND, PANEL, BORDER, BUTTON_BG, BUTTON_BORDER, GOLD, TEXT, MUTED, TEAL }
for _, key in ipairs(UI.STYLE_KEYS) do
    UI.THEME_COLORS[#UI.THEME_COLORS + 1] = STYLE[key]
end
local THEME_COLORS = UI.THEME_COLORS

-- UI.state fields that belong to a theme (saved with it and shared with it).
UI.THEME_OPTIONS = {
    "font", "fontDelta", "density", "opacity", "scale", "fontRoles", "rowHeight", "rowGap", "borderSize",
    "settingsBackgroundOpacity", "settingsBorderOpacity",
    "inventoryBackgroundOpacity", "inventoryBorderOpacity",
    "equipmentBackgroundOpacity", "equipmentBorderOpacity",
    "dungeonWidgetOpacity", "encounterTrackerOpacity",
    "windowBorderSize", "buttonBorderSize", "mainWindowBorderOpacity",
}
local THEME_OPTIONS = UI.THEME_OPTIONS

-- Tabs and the values they may take in saved preferences.
UI.TAB_NAMES = { "Roster", "Raids", "Activities", "Progression", "Trials", "Items" }
local KNOWN_TABS = {
    Roster = true, Raids = true, Activities = true, Progression = true, Trials = true, Items = true,
}
local FONT_ROLES = { title = true, header = true, character = true, account = true, button = true, hint = true, body = true }

-- Saved custom themes: { id = number, name = string, appearance = table, starred = true|nil }
UI.customThemes = {}
UI.nextThemeId = 0
-- Per account display preferences: [accountId] = { color, originalName, collapsed }
UI.accountConfig = {}
-- Raids page layout. The watchlist itself is saved separately through Data.
UI.raidView = { compact = true, showPicker = true, matrixOffset = 0, sort = 1,
    groupByExpansion = false, expanded = { Raids = true, Dungeons = true }, collapsed = {},
    dungeonCounter = { shown = false, locked = false, compact = false },
    encounterTracker = { shown = false, locked = false, compact = false, filter = "Both",
        focusInstance = false, collapsed = {}, expanded = {} } }

-------------------------------------------------------------------------------
-- Capturing and validating appearances
-------------------------------------------------------------------------------

-- A copy of the current colors and theme options, as saved in themes/profiles.
function UI.CaptureTheme()
    local result = { colors = {}, options = {} }
    for index, color in ipairs(THEME_COLORS) do
        result.colors[index] = { color[1], color[2], color[3], color[4] or 1 }
    end
    for _, key in ipairs(THEME_OPTIONS) do
        result.options[key] = Clone(state[key])
    end
    return result
end

local function IsNumberBetween(value, low, high)
    return type(value) == "number" and value == value and value >= low and value <= high
end

local function IsPath(value)
    return type(value) == "string" and value ~= "" and #value <= 255 and not value:find("[%c|]")
end

-- Returns a clean copy of an appearance, or raises an error describing the
-- first problem. Used for saved profiles, custom themes and imported strings,
-- because all of them may come from older versions or other players.
function UI.ValidAppearance(source, presetName)
    if type(source) ~= "table" or type(source.colors) ~= "table"
        or type(source.options) ~= "table"
        or (#source.colors ~= #THEME_COLORS and #source.colors ~= #THEME_COLORS - 2) then
        error("Unsupported theme layout.")
    end
    local legacy = #source.colors == #THEME_COLORS - 2
    local preset = legacy and UI.FindPreset(presetName)
    local result = { colors = {}, options = {} }
    for index = 1, #THEME_COLORS do
        local color = source.colors[index]
        if legacy and index == #THEME_COLORS - 1 then
            color = preset and { preset.badge[1], preset.badge[2], preset.badge[3], 1 } or LEGACY_BADGE
        elseif legacy and index == #THEME_COLORS then
            color = preset and DEFAULT_BADGE_TEXT or LEGACY_BADGE_TEXT
        end
        if type(color) ~= "table" then
            error("Missing theme color.")
        end
        result.colors[index] = {}
        for component = 1, 4 do
            if not IsNumberBetween(color[component], 0, 1) then
                error("Theme color components must be between 0 and 1.")
            end
            result.colors[index][component] = color[component]
        end
    end

    local options = source.options
    if not IsPath(options.font) then
        error("Invalid theme font.")
    end
    result.options.font = options.font
    local ranges = {
        fontDelta = { -10, 20 }, scale = { 0.1, 3 }, opacity = { 0, 1 },
        rowHeight = { 20, 120 }, rowGap = { 0, 30 }, borderSize = { 0, 10 },
        settingsBackgroundOpacity = { 0, 1 }, settingsBorderOpacity = { 0, 1 },
        inventoryBackgroundOpacity = { 0, 1 }, inventoryBorderOpacity = { 0, 1 },
        equipmentBackgroundOpacity = { 0, 1 }, equipmentBorderOpacity = { 0, 1 },
        dungeonWidgetOpacity = { 0, 1 }, encounterTrackerOpacity = { 0, 1 },
        windowBorderSize = { 0, 10 }, buttonBorderSize = { 0, 10 }, mainWindowBorderOpacity = { 0, 1 },
    }
    if options.widgetOpacity ~= nil and not IsNumberBetween(options.widgetOpacity, 0, 1) then
        error("Invalid theme widgetOpacity.")
    end
    for key, range in pairs(ranges) do
        local value = options[key]
        if value ~= nil then
            if not IsNumberBetween(value, range[1], range[2]) then
                error("Invalid theme " .. key .. ".")
            end
            result.options[key] = value
        elseif key == "dungeonWidgetOpacity" or key == "encounterTrackerOpacity" then
            result.options[key] = options.widgetOpacity or UI.STATE_DEFAULTS[key]
        elseif key == "windowBorderSize" or key == "buttonBorderSize" then
            result.options[key] = options.borderSize
        elseif key == "mainWindowBorderOpacity" then
            result.options[key] = UI.STATE_DEFAULTS[key]
        elseif key == "inventoryBackgroundOpacity" or key == "equipmentBackgroundOpacity" then
            -- Older themes used the main window's background alpha for both.
            result.options[key] = result.colors[1][4]
        elseif key == "settingsBackgroundOpacity" or key == "settingsBorderOpacity"
            or key == "inventoryBorderOpacity" or key == "equipmentBorderOpacity" then
            result.options[key] = UI.STATE_DEFAULTS[key]
        elseif key ~= "rowHeight" then
            -- rowHeight is optional: nil means "use the density's height".
            error("Missing theme " .. key .. ".")
        end
    end
    local choices = {
        density = { compact = true, comfortable = true, spacious = true },
    }
    for key, allowed in pairs(choices) do
        if type(options[key]) ~= "string" or not allowed[options[key]] then
            error("Invalid theme " .. key .. ".")
        end
        result.options[key] = options[key]
    end
    if type(options.fontRoles) ~= "table" then
        error("Invalid theme font options.")
    end
    result.options.fontRoles = {}
    for role, override in pairs(options.fontRoles) do
        if not FONT_ROLES[role] or type(override) ~= "table" then
            error("Invalid font role.")
        end
        local copy = {}
        if override.font ~= nil then
            if not IsPath(override.font) then
                error("Invalid role font.")
            end
            copy.font = override.font
        end
        if override.delta ~= nil then
            if not IsNumberBetween(override.delta, -10, 20) then
                error("Invalid role size.")
            end
            copy.delta = override.delta
        end
        -- An override without any field changes nothing, so it is dropped.
        if next(copy) then
            result.options.fontRoles[role] = copy
        end
    end
    return result
end

-- Load an already validated appearance into the live colors and state.
local function UseAppearance(appearance)
    for index, color in ipairs(THEME_COLORS) do
        Copy(color, appearance.colors[index])
    end
    for _, key in ipairs(THEME_OPTIONS) do
        state[key] = Clone(appearance.options[key])
    end
end

-- Remember the look before editing starts, so Settings can offer "Discard".
function UI.RememberTheme()
    UI.themeCheckpoint = {
        appearance = UI.CaptureTheme(), name = state.theme,
        customTheme = state.customTheme, lastPreset = state.lastPreset,
    }
end

-- Deep comparison of two plain values or tables.
function UI.SameTheme(left, right)
    if type(left) ~= type(right) then
        return false
    end
    if type(left) ~= "table" then
        return left == right
    end
    for key, value in pairs(left) do
        if not UI.SameTheme(value, right[key]) then
            return false
        end
    end
    for key in pairs(right) do
        if left[key] == nil then
            return false
        end
    end
    return true
end

-- True when the colors or options changed since UI.RememberTheme().
function UI.ThemeChanged()
    local checkpoint = UI.themeCheckpoint
    return checkpoint ~= nil and not UI.SameTheme(checkpoint.appearance, UI.CaptureTheme())
end

-- Restore the look saved by UI.RememberTheme() (Settings > Discard changes).
-- The window scale is a theme option too, so the window is rescaled.
function UI.RestoreThemeCheckpoint()
    local checkpoint = UI.themeCheckpoint
    if not checkpoint then
        return
    end
    UseAppearance(checkpoint.appearance)
    state.theme, state.customTheme, state.lastPreset = checkpoint.name, checkpoint.customTheme, checkpoint.lastPreset
    if UI.ApplyScale then
        UI.ApplyScale()
    end
    UI.ApplyAppearance()
end

function UI.Hex(color)
    return string.format("%02x%02x%02x", color[1] * 255, color[2] * 255, color[3] * 255)
end

-------------------------------------------------------------------------------
-- Applying a look
-------------------------------------------------------------------------------

-- Repaint every registered widget. Safe to call before any window exists.
function UI.PaintSurface(panel)
    local color = UI.surfaces[panel]
    local widgetOption, windowOptions = UI.widgetSurfaces[panel], UI.windowSurfaces[panel]
    local backgroundAlpha, borderAlpha = color[4] or 1, BORDER[4] or 1
    if widgetOption then
        backgroundAlpha = backgroundAlpha * state[widgetOption]
        borderAlpha = borderAlpha * state[widgetOption]
    elseif windowOptions then
        backgroundAlpha, borderAlpha = state[windowOptions[1]], state[windowOptions[2]]
    end
    panel:SetBackdrop(UI.Backdrop((widgetOption or windowOptions) and state.windowBorderSize or state.borderSize))
    panel:SetBackdropColor(color[1], color[2], color[3], backgroundAlpha)
    panel:SetBackdropBorderColor(BORDER[1], BORDER[2], BORDER[3], borderAlpha)
end

function UI.ApplyAppearance()
    local backdrop = UI.Backdrop(state.buttonBorderSize)
    for panel in pairs(UI.surfaces) do
        UI.PaintSurface(panel)
    end
    for button in pairs(UI.buttons) do
        button:SetBackdrop(backdrop)
        button:SetBackdropColor(unpack(BUTTON_BG))
        button:SetBackdropBorderColor(unpack(BUTTON_BORDER))
        button:GetHighlightTexture():SetVertexColor(unpack(STYLE.buttonHover))
        if button.windowIconParts then
            for _, line in ipairs(button.windowIconParts) do
                line:SetVertexColor(unpack(STYLE.buttonText))
            end
        end
    end
    for button in pairs(UI.checkboxes) do
        UI.PaintCheckbox(button)
    end
    for handle in pairs(UI.resizeGrips) do
        handle.PaintResizeGrip()
    end
    for bar in pairs(UI.scrollBars) do
        UI.PaintScrollBar(bar)
    end
    for fontString, entry in pairs(UI.labels) do
        local height = UI.ApplyFont(fontString, entry.role, entry.size)
        if entry.role == "button" or entry.role == "header" or entry.role == "character" then
            fontString:SetHeight(height + 3)
        end
        fontString:SetTextColor(unpack(entry.color))
    end
    for fill in pairs(UI.progressFills) do
        fill:SetVertexColor(unpack(TEAL))
    end
    for texture, color in pairs(UI.themeTextures) do
        texture:SetVertexColor(unpack(color))
    end
    for popup in pairs(UI.popups) do
        UI.PaintPopup(popup)
    end
    -- Fonts may have changed size, so cached column widths must be measured again.
    UI.measureStamp = (UI.measureStamp or 0) + 1
    if UI.PaintWindow then
        UI.PaintWindow()
    end
    if addon.Minimap then
        addon.Minimap.SetIcon(state.logo)
    end
    if UI.Refresh then
        UI.Refresh()
    end
    if UI.RefreshSettings then
        UI.RefreshSettings()
    end
    if UI.RefreshItems then
        UI.RefreshItems()
    end
end

-- Built-in presets supply colors; their other theme options use the shared
-- defaults. Reset only theme fields, leaving icons and other preferences alone.
function UI.ApplyPreset(preset)
    for _, key in ipairs(THEME_OPTIONS) do
        state[key] = Clone(UI.STATE_DEFAULTS[key])
    end
    Copy(BACKGROUND, preset.background)
    Copy(PANEL, preset.panel)
    Copy(BORDER, preset.border)
    Copy(GOLD, preset.accent)
    Copy(TEXT, preset.text or DEFAULT_TEXT)
    Copy(MUTED, preset.muted or DEFAULT_MUTED)
    Copy(TEAL, preset.teal or DEFAULT_TEAL)
    -- Preset colors have three components, so reset their alpha separately.
    BACKGROUND[4] = UI.DEFAULT_BACKGROUND_OPACITY
    for _, color in ipairs({ PANEL, BORDER, BUTTON_BG, BUTTON_BORDER, GOLD, TEXT, MUTED, TEAL }) do
        color[4] = 1
    end
    for index = 1, 3 do
        BUTTON_BG[index] = math.min(1, preset.panel[index] * 1.3 + 0.02)
        BUTTON_BORDER[index] = math.min(1, preset.border[index] * 1.25)
    end
    for _, key in ipairs(UI.STYLE_KEYS) do
        local source = TEXT
        if key == "alertBadge" then
            source = preset.badge
        elseif key == "alertBadgeText" then
            source = DEFAULT_BADGE_TEXT
        elseif key == "titleText" or key == "selectedBorder" or key == "tabActiveText" then
            source = GOLD
        elseif key == "headerText" or key == "tabText" then
            source = MUTED
        elseif key == "rowAccount" or key == "tabActiveBg" then
            source = PANEL
        elseif key == "rowOdd" or key == "rowEven" or key == "tabBg" then
            source = BUTTON_BG
        end
        local target = STYLE[key]
        if key == "rowHover" or key == "buttonHover" then
            target[1], target[2], target[3], target[4] = GOLD[1], GOLD[2], GOLD[3], 0.09
        else
            Copy(target, source)
            target[4] = source[4] or 1
        end
        if key == "rowEven" then
            for index = 1, 3 do
                target[index] = math.min(1, target[index] + 0.02)
            end
        end
    end
    state.theme = preset.name
    state.lastPreset = preset.name
    state.customTheme = nil
    UI.RememberTheme()
    if UI.ApplyScale then
        UI.ApplyScale()
    end
    UI.ApplyAppearance()
end

function UI.FindPreset(name)
    for _, preset in ipairs(UI.THEMES) do
        if preset.name == name then
            return preset
        end
    end
    return nil
end

-- Settings and first-login setup use the same default-preset card.
function UI.DefaultPresetCard(parent, preset, x, y, onClick)
    local card = UI.Button(parent, preset.name, x, y, 310, 72, onClick)
    card.text:ClearAllPoints()
    card.text:SetPoint("LEFT", card, "TOPLEFT", 9, -14)
    card.description = UI.Label(card, addon.Locale.Text(preset.description), 9, 27, 200, 10, MUTED)
    card.swatches = {}
    for index, color in ipairs({ preset.background, preset.panel, preset.border, preset.accent }) do
        local swatch = card:CreateTexture(nil, "OVERLAY")
        swatch:SetTexture(UI.WHITE)
        swatch:SetVertexColor(color[1], color[2], color[3], 1)
        swatch:SetPoint("TOPRIGHT", card, "TOPRIGHT", -76 + (index - 1) * 24, -22)
        swatch:SetSize(20, 28)
        card.swatches[index] = swatch
    end
    card.value = preset.name
    return card
end

function UI.FindCustomTheme(id)
    for index, theme in ipairs(UI.customThemes) do
        if theme.id == id then
            return theme, index
        end
    end
    return nil
end

function UI.ApplyCustomTheme(theme)
    UseAppearance(theme.appearance)
    state.theme, state.customTheme = theme.name, theme.id
    UI.RememberTheme()
    if UI.ApplyScale then
        UI.ApplyScale()
    end
    UI.ApplyAppearance()
end

-- Opens the shared color picker. Cancel restores the original color.
function UI.PickColor(onPick, current, onCancel)
    local original, originalTheme = Clone(current or TEXT), state.theme
    local classColor
    for _, character in ipairs(UI.ReadModel().characters) do
        if character.isPlayer then
            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[character.class]
            if color then classColor = { color.r, color.g, color.b } end
            break
        end
    end
    addon:OpenColorPicker(original, function(r, g, b, a)
        onPick({ r, g, b, a })
    end, function()
        if onCancel then onCancel() else onPick(original) end
        state.theme = originalTheme
        UI.ApplyAppearance()
    end, UI.settingsFrame, nil, nil, classColor)
end

-------------------------------------------------------------------------------
-- Cleaning saved preferences
--
-- Saved settings may come from an older Ashoholic version. Each value is
-- checked; anything unexpected keeps its default instead of breaking the UI.
-------------------------------------------------------------------------------

local CHOICES = {
    density = { compact = true, comfortable = true, spacious = true },
    statusStyle = { words = true, icons = true },
    alertStyle = { chat = true, center = true, silent = true },
    openTab = { last = true, Roster = true, Raids = true, Activities = true, Progression = true,
        Trials = true, Items = true },
    sidebarSide = { left = true, right = true },
    tab = KNOWN_TABS,
    profileScope = { character = true, account = true },
    goldDenominations = { letters = true, icons = true },
    contractSort = { recommended = true, level = true, reward = true },
    contractTab = { all = true, favorites = true, lists = true, ["1"] = true, ["2"] = true, ["3"] = true,
        ["4"] = true, ["6"] = true, ["7"] = true, ["8"] = true, ["9"] = true },
}
local NUMBER_RANGES = {
    fontDelta = { -10, 20 }, scale = { 0.1, 3 }, opacity = { 0, 1 }, rowGap = { 0, 30 },
    settingsBackgroundOpacity = { 0, 1 }, settingsBorderOpacity = { 0, 1 },
    inventoryBackgroundOpacity = { 0, 1 }, inventoryBorderOpacity = { 0, 1 },
    equipmentBackgroundOpacity = { 0, 1 }, equipmentBorderOpacity = { 0, 1 },
    dungeonWidgetOpacity = { 0, 1 }, encounterTrackerOpacity = { 0, 1 },
    borderSize = { 0, 10 }, rowHeight = { 20, 120 }, rosterOffset = { 0, 100000 },
    windowBorderSize = { 0, 10 }, buttonBorderSize = { 0, 10 }, mainWindowBorderOpacity = { 0, 1 },
    classIconSize = { 10, 24 }, currencyIconSize = { 10, 24 },
    selectedContractList = { 1, 12 },
}
local OPTIONAL_STRINGS = { theme = true, lastPreset = true, profile = true, selectedKey = true, rosterView = true }

-- Saved settings and profiles may still refer to the old built-in name.
local function CurrentPresetName(name)
    if name == "Blood Moon" then return "Blood Crimson" end
    return name
end

-- Returns a clean copy of one saved state value, or nil when it is unusable.
local function CleanStateValue(key, value)
    if CHOICES[key] then
        return CHOICES[key][value] and value or nil
    elseif NUMBER_RANGES[key] then
        local range = NUMBER_RANGES[key]
        return IsNumberBetween(value, range[1], range[2])
            and ((key ~= "classIconSize" and key ~= "currencyIconSize") or value == math.floor(value))
            and value or nil
    elseif OPTIONAL_STRINGS[key] then
        return type(value) == "string" and value ~= "" and value or nil
    elseif key == "customTheme" then
        return type(value) == "number" and value or nil
    elseif key == "font" or key == "logo" then
        return IsPath(value) and value or nil
    elseif key == "window" or key == "alerts" then
        if type(value) ~= "table" then
            return nil
        end
        local result = {}
        for name, default in pairs(UI.STATE_DEFAULTS[key]) do
            if type(value[name]) == "boolean" then
                result[name] = value[name]
            else
                result[name] = default
            end
        end
        return result
    elseif key == "numberFormats" then
        if type(value) ~= "table" then return nil end
        local result = {}
        for currency, default in pairs(UI.STATE_DEFAULTS.numberFormats) do
            result[currency] = (value[currency] == "full" or value[currency] == "compact") and value[currency] or default
        end
        return result
    elseif key == "hiddenTabs" then
        if type(value) ~= "table" then
            return nil
        end
        local result = {}
        for name, hidden in pairs(value) do
            -- The Roster tab can never be hidden.
            if KNOWN_TABS[name] and name ~= "Roster" and hidden == true then
                result[name] = true
            end
        end
        return result
    elseif key == "itemCollapsedCategories" then
        if type(value) ~= "table" then
            return nil
        end
        local result = {}
        for category, collapsed in pairs(value) do
            if type(category) == "string" and category ~= "" and #category <= 64
                and collapsed == true then
                result[category] = true
            end
        end
        return result
    elseif key == "favoriteContracts" then
        if type(value) ~= "table" then return nil end
        local result, count = {}, 0
        for questId, favorite in pairs(value) do
            if type(questId) == "number" and questId > 0 and questId == math.floor(questId)
                and favorite == true and count < 1000 then
                count = count + 1
                result[questId] = true
            end
        end
        return result
    elseif key == "contractLists" then
        -- Saved quest lists (see ContractLists.lua): at most 12 named lists of
        -- 100 contracts. Broken entries are dropped.
        if type(value) ~= "table" then return nil end
        local result = {}
        for _, list in ipairs(value) do
            if #result < 12 and type(list) == "table" and type(list.name) == "string"
                and list.name ~= "" and #list.name <= 32 and not string.find(list.name, "[%c|]")
                and type(list.quests) == "table" then
                local quests, seen = {}, {}
                for _, quest in ipairs(list.quests) do
                    local questId = type(quest) == "table" and quest.id
                    if #quests < 100 and type(questId) == "number" and questId > 0
                        and questId == math.floor(questId) and not seen[questId]
                        and type(quest.title) == "string" and #quest.title <= 256 then
                        seen[questId] = true
                        quests[#quests + 1] = { id = questId, title = quest.title }
                    end
                end
                result[#result + 1] = { name = list.name, quests = quests }
            end
        end
        return result
    elseif key == "contractSections" then
        if type(value) ~= "table" then return nil end
        local result, count = {}, 0
        for section, expanded in pairs(value) do
            if type(section) == "string" and #section <= 80 and type(expanded) == "boolean"
                and count < 500 then
                count = count + 1
                result[section] = expanded
            end
        end
        return result
    elseif key == "itemGroupConfig" then
        return value ~= nil and UI.ItemGroups.CleanConfig(value) or nil
    elseif key == "itemCustomGroups" then
        if type(value) ~= "table" then return nil end
        local result, count = {}, 0
        for name, enabled in pairs(value) do
            if type(name) == "string" and name ~= "" and #name <= 64
                and not string.find(name, "[%c|]") and enabled == true then
                count = count + 1
                if count <= 64 then result[name] = true end
            end
        end
        return result
    elseif key == "itemCategoryOverrides" then
        if type(value) ~= "table" then return nil end
        local result, count = {}, 0
        for itemId, category in pairs(value) do
            if type(itemId) == "number" and itemId > 0 and itemId <= 2147483647
                and itemId == math.floor(itemId)
                and type(category) == "string" and category ~= "" and #category <= 64
                and not string.find(category, "[%c|]") then
                count = count + 1
                if count <= 1000 then result[itemId] = category end
            end
        end
        return result
    elseif key == "columnWidths" then
        if type(value) ~= "table" then
            return nil
        end
        local result = {}
        for column, width in pairs(value) do
            if (column == "character" or UI.COLUMN_TITLES[column]) and IsNumberBetween(width, 20, 2000) then
                result[column] = width
            end
        end
        return result
    elseif key == "rosterSort" then
        if type(value) ~= "table" then
            return nil
        end
        local result = {}
        for _, sort in ipairs(value) do
            if #result < 2 and type(sort) == "table" and type(sort.ascending) == "boolean"
                and (sort.key == "character" or UI.COLUMN_TITLES[sort.key]) then
                result[#result + 1] = { key = sort.key, ascending = sort.ascending }
            end
        end
        return result
    elseif key == "rosterViews" then
        if type(value) ~= "table" then return nil end
        local result, count = {}, 0
        for name, view in pairs(value) do
            if count < 50 and type(name) == "string" and name ~= ""
                and #name <= 32 and not string.find(name, "[%c|]")
                and not UI.FindBuiltinRosterView(name) and type(view) == "table" then
                local cleaned = { columnWidths = {}, rosterSort = {} }
                if type(view.columnOrder) == "table" then
                    local valid, seen, order = true, {}, {}
                    for _, column in ipairs(view.columnOrder) do
                        if not UI.COLUMN_TITLES[column] or seen[column] then valid = false; break end
                        seen[column] = true
                        order[#order + 1] = column
                    end
                    if valid then cleaned.columnOrder = order end
                end
                if type(view.columnWidths) == "table" then
                    for column, width in pairs(view.columnWidths) do
                        if (column == "character" or UI.COLUMN_TITLES[column])
                            and IsNumberBetween(width, 20, 2000) then
                            cleaned.columnWidths[column] = width
                        end
                    end
                end
                if type(view.rosterSort) == "table" then
                    for _, sort in ipairs(view.rosterSort) do
                        if #cleaned.rosterSort < 2 and type(sort) == "table"
                            and type(sort.ascending) == "boolean"
                            and (sort.key == "character" or UI.COLUMN_TITLES[sort.key]) then
                            cleaned.rosterSort[#cleaned.rosterSort + 1] =
                                { key = sort.key, ascending = sort.ascending }
                        end
                    end
                end
                if cleaned.columnOrder then
                    count = count + 1
                    result[name] = cleaned
                end
            end
        end
        return result
    elseif key == "fontRoles" then
        if type(value) ~= "table" then
            return nil
        end
        local result = {}
        for role, override in pairs(value) do
            if FONT_ROLES[role] and type(override) == "table" then
                local copy = {}
                if IsPath(override.font) then
                    copy.font = override.font
                end
                if IsNumberBetween(override.delta, -10, 20) then
                    copy.delta = override.delta
                end
                if next(copy) then
                    result[role] = copy
                end
            end
        end
        return result
    end
    local default = UI.STATE_DEFAULTS[key]
    if default ~= nil and type(value) == type(default) and type(value) ~= "table" then
        return value
    end
    return nil
end

-- Copy a saved state table into UI.state, key by key.
local function LoadState(saved)
    if type(saved) ~= "table" then
        return
    end
    for key, value in pairs(saved) do
        local clean
        if key == "itemGroupConfig" then
            -- A damaged dashboard layout must not prevent the saved profile from loading.
            local ok, result = pcall(UI.ItemGroups.CleanConfig, value)
            if ok then
                clean = result
            else
                print("Ashoholic: " .. Text("itemGroupSettingsIgnored"))
            end
        else
            clean = CleanStateValue(key, value)
        end
        if clean ~= nil then
            state[key] = clean
        end
    end
    state.lastPreset = CurrentPresetName(state.lastPreset)
    if saved.customTheme == nil then
        state.theme = CurrentPresetName(state.theme)
    end
    if not UI.FindBuiltinRosterView(state.rosterView)
        and not state.rosterViews[state.rosterView] then
        state.rosterView = "Overview"
    end
end

local function IsColor(value)
    if type(value) ~= "table" then
        return false
    end
    for component = 1, 4 do
        if not IsNumberBetween(value[component], 0, 1) then
            return false
        end
    end
    return true
end

local function LoadAccountConfig(saved)
    wipe(UI.accountConfig)
    if type(saved) ~= "table" then
        return
    end
    for accountId, config in pairs(saved) do
        if type(accountId) == "string" and type(config) == "table" then
            UI.accountConfig[accountId] = {
                color = IsColor(config.color) and { config.color[1], config.color[2], config.color[3], config.color[4] } or nil,
                originalName = type(config.originalName) == "string" and config.originalName ~= "" and config.originalName or nil,
                collapsed = config.collapsed == true or nil,
            }
        end
    end
end

local function LoadKeySet(source)
    local result = {}
    if type(source) == "table" then
        for key, value in pairs(source) do
            if type(key) == "string" and value == true then
                result[key] = true
            end
        end
    end
    return result
end

local function LoadRaidView(saved)
    if type(saved) ~= "table" then
        return
    end
    local view = UI.raidView
    if type(saved.compact) == "boolean" then
        view.compact = saved.compact
    end
    if type(saved.showPicker) == "boolean" then
        view.showPicker = saved.showPicker
    end
    if type(saved.sort) == "number" and saved.sort == math.floor(saved.sort)
        and saved.sort >= 1 and saved.sort <= 3 then
        view.sort = saved.sort
    end
    if type(saved.groupByExpansion) == "boolean" then
        view.groupByExpansion = saved.groupByExpansion
    end
    local counter = saved.dungeonCounter
    if type(counter) == "table" then
        view.dungeonCounter.shown = counter.shown == true
        view.dungeonCounter.locked = counter.locked == true
        view.dungeonCounter.compact = counter.compact == true
        if IsNumberBetween(counter.x, -10000, 10000) and IsNumberBetween(counter.y, -10000, 10000) then
            view.dungeonCounter.x, view.dungeonCounter.y = counter.x, counter.y
        end
    end
    local tracker = saved.encounterTracker
    if type(tracker) == "table" then
        view.encounterTracker.shown = tracker.shown == true
        view.encounterTracker.locked = tracker.locked == true
        view.encounterTracker.compact = tracker.compact == true
        view.encounterTracker.focusInstance = tracker.focusInstance == true
        if tracker.filter == "Both" or tracker.filter == "Raids" or tracker.filter == "Dungeons" then
            view.encounterTracker.filter = tracker.filter
        end
        view.encounterTracker.collapsed = LoadKeySet(tracker.collapsed)
        view.encounterTracker.expanded = LoadKeySet(tracker.expanded)
        if IsNumberBetween(tracker.x, -10000, 10000) and IsNumberBetween(tracker.y, -10000, 10000) then
            view.encounterTracker.x, view.encounterTracker.y = tracker.x, tracker.y
            if tracker.anchor == "TOPLEFT" then view.encounterTracker.anchor = "TOPLEFT" end
        end
        view.encounterTracker.width = IsNumberBetween(tracker.width, 220, 700) and tracker.width or nil
        view.encounterTracker.height = IsNumberBetween(tracker.height, 71, 900) and tracker.height or nil
    end
    if IsNumberBetween(saved.matrixOffset, 0, 10000) then
        view.matrixOffset = math.floor(saved.matrixOffset)
    end
    if type(saved.expanded) == "table" then
        view.expanded = LoadKeySet(saved.expanded)
    end
    view.collapsed = LoadKeySet(saved.collapsed)
end

local function LoadCustomThemes(saved, savedNextId)
    wipe(UI.customThemes)
    local highestId = 0
    if type(saved) == "table" then
        for _, theme in ipairs(saved) do
            local ok, appearance = pcall(UI.ValidAppearance, type(theme) == "table" and theme.appearance)
            if ok and type(theme.id) == "number" and type(theme.name) == "string"
                and theme.name ~= "" and #theme.name <= 40 and not UI.FindCustomTheme(theme.id) then
                UI.customThemes[#UI.customThemes + 1] = {
                    id = theme.id, name = theme.name, appearance = appearance, starred = theme.starred == true or nil,
                }
                highestId = math.max(highestId, theme.id)
            end
        end
    end
    UI.nextThemeId = math.max(highestId, type(savedNextId) == "number" and savedNextId or 0)
end

-------------------------------------------------------------------------------
-- Profiles
-------------------------------------------------------------------------------

local Profiles = { store = { saved = {}, characters = {} } }
UI.Profiles = Profiles

-- Non-theme options that also belong to a profile.
local PROFILE_OPTIONS = {
    "hiddenTabs", "openTab", "detail", "showSwap", "indentRoster", "columnWidths", "rosterSort",
    "window", "alerts", "alertStyle", "numberFormats", "goldDenominations", "rosterGoldDenominations",
    "currencyIcons", "currencyIconSize", "classIcons", "classIconSize", "statusStyle", "logo",
    "includeKeyring", "itemCollapsedCategories", "itemOneBag", "itemBagByBag", "combineEquipmentCategories",
    "itemTooltipOwnership", "gameTooltipOwnership", "itemCustomGroups", "itemCategoryOverrides", "showKeyringItems",
    "itemGroupConfig", "sidebarSide",
}

-- Older profiles kept these preferences inside their appearance.
local LEGACY_ICON_OPTIONS = {
    classIcons = true, classIconSize = true, statusStyle = true, logo = true,
}

function Profiles.Capture()
    local profile = { appearance = UI.CaptureTheme(), columnOrder = Clone(UI.columnOrder), options = {} }
    for _, key in ipairs(PROFILE_OPTIONS) do
        profile.options[key] = Clone(state[key])
    end
    profile.minimapHidden = Data.GetMinimapSettings().hidden
    profile.theme, profile.customTheme = state.theme, state.customTheme
    return profile
end

-- Profile strings contain configuration only. Validate every option before
-- changing the active profile, including the relationships between item groups.
function Profiles.ValidateShare(packet)
    if type(packet) ~= "table" or type(packet.name) ~= "string" or packet.name == ""
        or #packet.name > 40 or packet.name:find("[%c|]") then
        error("Invalid profile name.")
    end
    local source = packet.profile
    if type(source) ~= "table" or type(source.options) ~= "table"
        or type(source.minimapHidden) ~= "boolean" or type(source.columnOrder) ~= "table" then
        error("Invalid profile layout.")
    end
    local result = { appearance = UI.ValidAppearance(source.appearance), options = {},
        columnOrder = {}, minimapHidden = source.minimapHidden, theme = "Custom" }
    local seen, count = {}, 0
    for key in pairs(source.columnOrder) do
        if type(key) ~= "number" or key < 1 or key ~= math.floor(key) then
            error("Invalid profile column order.")
        end
        count = count + 1
    end
    for index = 1, count do
        local column = source.columnOrder[index]
        if not UI.COLUMN_TITLES[column] or seen[column] then error("Invalid profile column order.") end
        seen[column], result.columnOrder[index] = true, column
    end
    local allowed = {}
    for _, key in ipairs(PROFILE_OPTIONS) do
        allowed[key] = true
        local clean = CleanStateValue(key, source.options[key])
        if clean == nil or not UI.SameTheme(clean, source.options[key]) then
            error("Invalid profile option " .. key .. ".")
        end
        result.options[key] = clean
    end
    for key in pairs(source.options) do
        if not allowed[key] then error("Unsupported profile option " .. tostring(key) .. ".") end
    end
    UI.ItemGroups.Read(result.options)
    return { name = packet.name, profile = result }
end

function Profiles.Export()
    local profile = Profiles.Capture()
    -- Clean the live settings into the canonical form expected by imports.
    for _, key in ipairs(PROFILE_OPTIONS) do
        local clean = CleanStateValue(key, profile.options[key])
        if clean == nil then error("Cannot export invalid profile option " .. key .. ".") end
        profile.options[key] = clean
    end
    profile.theme, profile.customTheme = nil, nil
    local packet = Profiles.ValidateShare({ name = state.profile, profile = profile })
    packet.profile.theme = nil
    return "ASHP1:" .. addon.Sync.Codec.Encode(packet)
end

function Profiles.DecodeShare(code)
    if type(code) ~= "string" then error("Expected an ASHP1 profile string.") end
    code = code:gsub("%s+", "")
    if code:sub(1, 6) ~= "ASHP1:" then error("Expected an ASHP1 profile string.") end
    return Profiles.ValidateShare(addon.Sync.Codec.Decode(code:sub(7)))
end

-- Record where the active profile applies: this character, or the account.
function Profiles.Bind(name)
    local characterKey = Data.GetCurrentCharacterKey()
    if state.profileScope == "character" then
        if characterKey then
            Profiles.store.characters[characterKey] = name
        end
    else
        Profiles.store.account = name
        if characterKey then
            Profiles.store.characters[characterKey] = nil
        end
    end
end

-- Switch to a saved profile. Raises an error if it is missing or invalid,
-- before anything is changed.
function Profiles.Use(name)
    local profile = Profiles.store.saved[name]
    if type(profile) ~= "table" then
        error("Unknown Ashoholic profile " .. tostring(name) .. ".")
    end
    local appearance = UI.ValidAppearance(profile.appearance, not profile.customTheme and profile.theme or nil)
    local options = type(profile.options) == "table" and profile.options or {}
    UI.ItemGroups.Read({
        itemCustomGroups = CleanStateValue("itemCustomGroups", options.itemCustomGroups) or {},
        itemCategoryOverrides = CleanStateValue("itemCategoryOverrides", options.itemCategoryOverrides) or {},
        itemGroupConfig = CleanStateValue("itemGroupConfig", options.itemGroupConfig)
            or { order = {}, parents = {}, rules = {} },
    })
    UseAppearance(appearance)
    -- Profiles from before version 22 may still carry the old choice inside
    -- their appearance (or be supplied by an older local profile).
    local oldStyle = options.iconStyle or profile.appearance.options.iconStyle
    for _, key in ipairs(PROFILE_OPTIONS) do
        local value = options[key]
        if value == nil and (oldStyle == "icons" or oldStyle == "large" or oldStyle == "text") then
            if key == "currencyIcons" then value = oldStyle ~= "text" end
            if key == "currencyIconSize" then value = oldStyle == "large" and 22 or 16 end
        end
        if value == nil and LEGACY_ICON_OPTIONS[key] then
            value = profile.appearance.options[key]
        end
        local clean = CleanStateValue(key, value)
        if clean ~= nil then
            state[key] = clean
        elseif key ~= "sidebarSide" or value ~= nil then
            state[key] = Clone(UI.STATE_DEFAULTS[key])
        end
    end
    -- Legacy profiles did not own these choices; keep the installation's
    -- current values until that profile is saved with the new fields.
    if type(profile.minimapHidden) == "boolean" then
        local minimap = Data.GetMinimapSettings()
        Data.SaveMinimapSettings(minimap.angle, profile.minimapHidden)
        if addon.Minimap then addon.Minimap.Refresh() end
    end
    UI.SetColumnOrder(profile.columnOrder)
    state.profile = name
    state.theme = type(profile.theme) == "string" and profile.theme or nil
    -- A profile may still name a custom preset that was deleted later.
    local customId = profile.customTheme
    state.customTheme = type(customId) == "number" and UI.FindCustomTheme(customId) and customId or nil
    if customId == nil then
        state.theme = CurrentPresetName(state.theme)
    end
    Profiles.Bind(name)
    UI.RememberTheme()
    if UI.ApplyScale then
        UI.ApplyScale()
    end
    -- Currency display values are cached in the roster model.
    if UI.frame and UI.frame:IsShown() then
        UI.ReadModel(true)
    end
    -- Safe before any window exists; it also updates the minimap icon.
    UI.ApplyAppearance()
end

function Profiles.SaveActive()
    if not state.profile then
        return
    end
    Profiles.store.saved[state.profile] = Profiles.Capture()
    Profiles.Bind(state.profile)
    Data.SaveUIProfiles(Profiles.store)
end

function Profiles.Names()
    local names = {}
    for name in pairs(Profiles.store.saved) do
        names[#names + 1] = name
    end
    table.sort(names)
    return names
end

-------------------------------------------------------------------------------
-- Loading and saving all local preferences
-------------------------------------------------------------------------------

UI.loaded = false

-- Reads saved preferences once per session. The active profile is chosen
-- from the current character's GUID, which is known shortly after login.
function UI.LoadSettings()
    if UI.loaded then
        return
    end
    UI.loaded = true

    local saved = Data.GetDashboardSettings()
    if type(saved) == "table" then
        LoadState(saved.state)
        UI.SetColumnOrder(saved.columnOrder)
        if saved.appearance then
            local ok, appearance = pcall(UI.ValidAppearance, saved.appearance,
                not state.customTheme and state.theme or nil)
            if ok then
                UseAppearance(appearance)
            end
        end
        LoadCustomThemes(saved.customThemes, saved.nextThemeId)
        LoadAccountConfig(saved.accountConfig)
        LoadRaidView(saved.raidView)
    end

    local store = Data.GetUIProfiles()
    if type(store) ~= "table" then
        -- Damaged saved profiles: start again with an empty store.
        store = {}
    end
    if type(store.saved) ~= "table" then
        store.saved = {}
    end
    if type(store.characters) ~= "table" then
        store.characters = {}
    end
    Profiles.store = store
    if type(store.saved.Default) ~= "table" then
        store.saved.Default = Profiles.Capture()
    end

    local key = Data.GetCurrentCharacterKey()
    local assigned = key and store.characters[key]
    state.profileScope = assigned and "character" or "account"
    local ok = pcall(Profiles.Use, assigned or store.account or "Default")
    if not ok then
        -- The chosen profile is missing or damaged. Fall back to Default,
        -- and rebuild Default itself from the current look if necessary.
        state.profileScope = "account"
        if not pcall(Profiles.Use, "Default") then
            store.saved.Default = Profiles.Capture()
            Profiles.Use("Default")
        end
        print("|cffffca63Ashoholic:|r " .. Text("profileLoadFailed"))
    end
end

-- Writes all local preferences. Called when a window closes and on logout.
function UI.SaveSettings()
    if not UI.loaded then
        return
    end
    Data.SaveDashboardSettings({
        state = state,
        columnOrder = UI.columnOrder,
        appearance = UI.CaptureTheme(),
        customThemes = UI.customThemes,
        nextThemeId = UI.nextThemeId,
        accountConfig = UI.accountConfig,
        raidView = UI.raidView,
    })
    Profiles.SaveActive()
end
