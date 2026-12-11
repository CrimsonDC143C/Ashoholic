--[[
    UI/Settings.lua - the Settings window: frame, navigation, shared controls
    and the "Unsaved theme changes" prompt.

    The window follows the approved preview design: the section list on the
    left, the chosen section on the right, and "Reset section" / "Close" at
    the bottom. The controls of each section live in their own files:

      UI/SettingsAppearance.lua  Themes, Customize Theme, Icons
      UI/SettingsGeneral.lua     Roster Columns, Numbers & Currency, Tabs & Views, Accounts,
                                 Alerts, Profiles & Sharing, Sync, Help

    Those files register a section like this:

      UI.Settings.sections["Icons"] = {
          build = function(body) ... end, -- creates the controls, once
          reset = function() ... end,     -- optional, for "Reset section"
      }

    A section may also set body.Refresh = function() ... end, to redraw
    lists, and body.Layout(width, height), to adapt its scroll areas. Both
    run when that page is shown or the Settings window changes size.

    Everything in Settings is a LOCAL preference of this WoW installation
    (see UI/Theme.lua). None of it is part of an account snapshot, so Sync
    never sends it.

    Memory: the window, each section body and every control are created
    once, the first time they are needed, and reused afterwards. Lists that
    can grow (custom presets, accounts) reuse pooled rows.

    Unsaved theme edits: UI.RememberTheme() stores the look before editing
    starts (the "checkpoint"). Closing Settings while the look differs from
    the checkpoint shows a prompt: save a new custom preset, update the
    selected one, or discard the edits.
]]

local addonName = ...
local addon = _G[addonName]
local UI, Data = addon.UI, addon.Data

if not UI or not UI.Profiles then
    error("Ashoholic UI/Settings.lua loaded before UI/Theme.lua.")
end

local state = UI.state
local GOLD, MUTED, TEAL = UI.GOLD, UI.MUTED, UI.TEAL
local BORDER, BUTTON_BORDER, STYLE = UI.BORDER, UI.BUTTON_BORDER, UI.STYLE

local Settings = {
    sections = {}, -- [section name] = { build, reset (optional), search (option labels and keywords) }
    groups = {},   -- controls with an Update() method (see Settings.AddGroup)
    bodies = {},   -- [section name] = body frame, created on the first visit
    current = nil, -- name of the section shown now
}
UI.Settings = Settings

local frame              -- the Settings window, created on first open
local maximizeButton
local closePrompt        -- the "Unsaved theme changes" window
local closing = false    -- true while FinishClose hides the windows itself
local closeWindow = false -- also close the main window once Settings closes
local MIN_WIDTH = Data.Schema.SETTINGS_WINDOW_WIDTH
local MIN_HEIGHT = Data.Schema.SETTINGS_WINDOW_HEIGHT
local DEFAULT_WIDTH = MIN_WIDTH
-- These pages keep the same control widths as the minimum-size window.
local COMPACT_SECTIONS = {
    ["Roster Columns"] = true, ["Accounts"] = true, ["Sync"] = true, ["Customize Theme"] = true,
}
local NAV_GROUPS = {
    { name = "Appearance", sections = { "Themes", "Customize Theme", "Icons" } },
    { name = "Dashboard", sections = { "Roster Columns", "Numbers & Currency", "Tabs & Views" } },
    { name = "Inventory", sections = { "Inventory", "Item Groups" } },
    { name = "Alerts", sections = { "Alerts" } },
    { name = "Accounts & Sharing", sections = { "Accounts", "Profiles & Sharing", "Sync" } },
    { name = "Help", sections = { "Help" } },
}
-- These stay compact as the window grows, with extra room for longer labels.
local SECTION_TAB_WIDTHS = {
    ["Themes"] = 130, ["Customize Theme"] = 170, ["Icons"] = 110,
    ["Roster Columns"] = 150, ["Numbers & Currency"] = 185, ["Tabs & Views"] = 140,
    ["Inventory"] = 130, ["Item Groups"] = 140,
    ["Accounts"] = 130, ["Profiles & Sharing"] = 175, ["Sync"] = 110,
}
local sectionGroups = {}
for _, group in ipairs(NAV_GROUPS) do
    for _, name in ipairs(group.sections) do sectionGroups[name] = group end
end
local DEFAULT_HEIGHT = math.max(MIN_HEIGHT, #NAV_GROUPS * 38 + 180)
local searchHighlight
local searchGeneration = 0

-------------------------------------------------------------------------------
-- Small helpers used by every section
-------------------------------------------------------------------------------

-- Remove spaces (and line breaks) from both ends of a text.
function Settings.Trim(text)
    return (tostring(text or ""):match("^%s*(.-)%s*$"))
end

-- Errors raised with error("text") start with "Path\File.lua:123: ".
-- Players only need the text itself.
function Settings.CleanError(problem)
    return (tostring(problem):gsub("^.-:%d+: ", ""))
end

-- Write all local preferences now. Used after single clicks; sliders save
-- later (when the section changes or Settings closes), because a drag
-- changes the value many times per second.
function Settings.Persist()
    UI.SaveSettings()
end

-- Show a short message on the status line at the bottom of Settings.
function Settings.Say(text)
    if frame then
        frame.status:SetText(text or "")
    end
end

-- Register a control (or a list of controls) that has an Update() method.
-- Update() redraws it from UI.state. Settings calls every Update() when a
-- section is shown and after any choice, so related controls stay in step
-- (for example the row-height slider after choosing another density).
function Settings.AddGroup(group)
    Settings.groups[#Settings.groups + 1] = group
    return group
end

function Settings.UpdateAll()
    for _, group in ipairs(Settings.groups) do
        group.Update()
    end
end

function Settings.BodySize()
    local group = sectionGroups[Settings.current]
    local hasTabs = not frame.searching and group and #group.sections > 1
    return frame:GetWidth() - 236, frame:GetHeight() - (hasTabs and 190 or 180)
end

-- The scrollbar sits six pixels outside the viewport and is ten pixels wide.
function Settings.ScrollWidth(width, contentHeight, viewportHeight)
    return width - (contentHeight > viewportHeight and 16 or 0)
end

function Settings.SearchArea(parent, x, y, width, height, scroll, message)
    return { parent = parent, x = x, y = y, width = width, height = height, scroll = scroll, message = message }
end

local function LayoutSearch()
    local results = frame.searchResults
    if not results then return end
    local width, height = Settings.BodySize()
    local contentHeight = (results.count or 0) * 58
    local scrollWidth = Settings.ScrollWidth(width, contentHeight, height)
    results:SetSize(scrollWidth, height)
    results.list:SetWidth(scrollWidth)
    results.empty:SetWidth(scrollWidth - 18)
    for _, row in ipairs(results.rows) do
        row:SetWidth(scrollWidth)
        row.text:SetWidth(scrollWidth - 18)
        row.sectionText:SetWidth(scrollWidth - 18)
    end
    results.list:SetHeight(math.max(height, contentHeight))
    UI.ClampScroll(results, contentHeight, height)
    results.ClipRows()
end

-- Only the visible page needs reflowing during a drag. Hidden pages adopt
-- the current dimensions when opened; their controls are never rebuilt.
function Settings.Layout()
    if not frame or not frame.navigation then return end
    local width, height = Settings.BodySize()
    frame.navigation:SetHeight(frame:GetHeight() - 124)
    frame.navScroll:SetHeight(frame.navigation:GetHeight() - 56)
    -- Reserve the scrollbar lane only when the navigation needs to scroll.
    local navWidth = frame.navigation:GetWidth() - 16
    if frame.navList:GetHeight() > frame.navScroll:GetHeight() then
        local bar = _G[frame.navScroll:GetName() .. "ScrollBar"]
        navWidth = navWidth - 6 - bar:GetWidth()
    end
    frame.navScroll:SetWidth(navWidth)
    frame.navList:SetWidth(navWidth)
    frame.searchBackground:SetWidth(navWidth)
    frame.search:SetWidth(navWidth - 38)
    frame.searchHint:SetWidth(frame.search:GetWidth())
    UI.FitFooter(frame.searchClear.text, 20)
    for _, button in pairs(frame.nav) do
        button:SetWidth(navWidth)
        button.text:SetWidth(navWidth - 18)
    end
    UI.ClampScroll(frame.navScroll, frame.navList:GetHeight(), frame.navScroll:GetHeight())
    frame.ClipNavigation()
    frame.dragHandle:SetWidth(frame:GetWidth() - 100)
    frame.sectionTitle:SetWidth(width)
    frame.sectionText:SetWidth(width)
    frame.status:SetWidth(frame:GetWidth() - 560)
    local group = sectionGroups[Settings.current]
    if group and #group.sections > 1 and not frame.searching then
        local x = 222
        for index = 1, #group.sections do
            local tab = frame.sectionTabs[index]
            local tabWidth = SECTION_TAB_WIDTHS[group.sections[index]]
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", x, -96)
            tab:SetWidth(tabWidth)
            tab.text:SetWidth(tabWidth - 18)
            x = x + tabWidth + 8
            local active = tab.section == Settings.current
            tab:SetBackdropBorderColor(unpack(active and GOLD or BUTTON_BORDER))
            UI.Paint(tab.text, active and GOLD or STYLE.buttonText)
            UI.FitFooter(tab.text, 14)
        end
    end
    LayoutSearch()
    local body = Settings.current and Settings.bodies[Settings.current]
    if body then
        local bodyWidth = COMPACT_SECTIONS[Settings.current] and math.min(width, MIN_WIDTH - 236) or width
        body:SetSize(bodyWidth, height)
        if body.Layout then body.Layout(bodyWidth, height) end
        if not frame.searching and body.Refresh then body.Refresh() end
    end
    for _, handle in ipairs(frame.resizeHandles) do
        handle:EnableMouse(not maximizeButton.IsMaximized())
        handle:SetAlpha(maximizeButton.IsMaximized() and 0.3 or 1)
        if maximizeButton.IsMaximized() and handle.resizeGripHovered then
            handle.resizeGripHovered = false
            handle.PaintResizeGrip()
        end
    end
end

-- Scaled WoW frames can report a tiny fraction below their minimum size.
-- Normalize only that rounding error; Data still rejects invalid geometry.
local function SavedDimension(value, minimum)
    if value < minimum and value >= minimum - 0.001 then return minimum end
    return value
end

local function SaveWindowGeometry()
    if maximizeButton.IsMaximized() then return end
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    if relative and relative ~= UIParent then
        error("Ashoholic Settings must be positioned relative to UIParent.")
    end
    Data.SaveSettingsWindow({
        width = SavedDimension(frame:GetWidth(), MIN_WIDTH),
        height = SavedDimension(frame:GetHeight(), MIN_HEIGHT),
        point = point, relativePoint = relativePoint or point, x = x or 0, y = y or 0,
    })
end

local function FitWindow()
    maximizeButton.ApplyScale()
    local scale = frame:GetScale()
    local width = math.max(MIN_WIDTH, (UIParent:GetWidth() - 32) / scale)
    local height = math.max(MIN_HEIGHT, (UIParent:GetHeight() - 32) / scale)
    frame:SetMaxResize(width, height)
    if not maximizeButton.IsMaximized() then
        frame:SetSize(math.max(MIN_WIDTH, math.min(width, frame:GetWidth())),
            math.max(MIN_HEIGHT, math.min(height, frame:GetHeight())))
    end
end

local function StopSizing()
    if not frame.sizing then return end
    frame.sizing = false
    frame:StopMovingOrSizing()
    FitWindow()
    Settings.Layout()
    SaveWindowGeometry()
end

-------------------------------------------------------------------------------
-- Shared controls
-------------------------------------------------------------------------------

-- A checkbox row that switches one true/false preference.
--   get()      returns the current value
--   set(value) stores the new value and redraws whatever it affects
function Settings.Toggle(parent, text, x, y, width, get, set)
    local button = UI.Button(parent, "", x, y, width, 28)
    UI.AddCheckbox(button)
    button:SetScript("OnClick", function()
        set(not get())
        Settings.UpdateAll()
        Settings.Persist()
    end)
    button.Update = function()
        button.text:SetText(text)
        UI.SetCheckbox(button, get())
    end
    button.Update()
    return Settings.AddGroup(button)
end

-- A set of buttons where exactly one is selected (gold border and text).
--   options   { { value, label }, ... }
--   perRow    buttons per row; rows are 34 pixels apart
function Settings.Choices(parent, options, x, y, width, perRow, get, set)
    local group = {}
    for index, option in ipairs(options) do
        local value = option[1]
        local column, row = (index - 1) % perRow, math.floor((index - 1) / perRow)
        local button = UI.Button(parent, option[2], x + column * (width + 8), y + row * 34, width, 28, function()
            set(value)
            Settings.UpdateAll()
            Settings.Persist()
        end)
        button.value = value
        group[index] = button
    end
    group.Update = function()
        local current = get()
        for _, button in ipairs(group) do
            local selected = current == button.value
            button:SetBackdropBorderColor(unpack(selected and GOLD or BUTTON_BORDER))
            UI.Paint(button.text, selected and GOLD or STYLE.buttonText)
        end
    end
    group.Update()
    return Settings.AddGroup(group)
end

-- A titled slider with its value shown on the right.
--   low, high, step  the range; values are rounded to whole steps
--   format(value)    returns the text shown beside the slider
-- set(value) runs only when the rounded value really changed. Expensive
-- setters should use UI.NextFrame, so a fast drag redraws once per frame.
function Settings.SliderRow(parent, title, x, y, low, high, step, get, set, format)
    UI.Label(parent, title, x, y, 300, 11, GOLD)
    local slider = CreateFrame("Slider", nil, parent)
    slider:SetPoint("TOPLEFT", x, -(y + 24))
    slider:SetSize(400, 14)
    slider:SetOrientation("HORIZONTAL")
    slider:SetBackdrop(UI.Backdrop(1))
    slider:SetBackdropColor(unpack(UI.BUTTON_BG))
    UI.surfaces[slider] = UI.BUTTON_BG
    slider:SetThumbTexture(UI.WHITE)
    local thumb = slider:GetThumbTexture()
    thumb:SetSize(14, 14)
    slider:SetMinMaxValues(low, high)
    slider:SetValueStep(step)
    local valueText = UI.Label(parent, "", x + 416, y + 24, 120, 11)

    -- True while Update() moves the slider, so that move is not treated
    -- as the player changing the value.
    local updating = false

    -- Round to the nearest step. string.format removes tiny floating point
    -- errors, so 0.7 + 3 * 0.05 is stored as 0.85, not 0.85000000000001.
    local function Round(value)
        local steps = math.floor((value - low) / step + 0.5)
        return tonumber(string.format("%.4f", steps * step + low))
    end

    slider:SetScript("OnValueChanged", function(_, value)
        if updating then
            return
        end
        value = Round(value)
        valueText:SetText(format(value))
        if value ~= get() then
            set(value)
        end
    end)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(math.max(low, math.min(high, self:GetValue() + delta * step)))
    end)

    Settings.AddGroup({ Update = function()
        local value = get()
        updating = true
        slider:SetValue(value)
        updating = false
        valueText:SetText(format(value))
        thumb:SetVertexColor(unpack(GOLD))
        slider:SetBackdropBorderColor(unpack(BORDER))
    end })
    return slider
end

-------------------------------------------------------------------------------
-- Custom presets (used by Themes, Customize Theme and the close prompt)
-------------------------------------------------------------------------------

-- Checks a custom preset name. Returns the trimmed name, or nil and the
-- reason it cannot be used. exceptId skips the preset being renamed.
function Settings.CheckThemeName(name, exceptId)
    name = Settings.Trim(name)
    if name == "" or #name > 40 or name:find("[%c|]") then
        return nil, "Use a plain-text name of 1-40 characters, without control codes or |."
    end
    local lower = string.lower(name)
    for _, preset in ipairs(UI.THEMES) do
        if string.lower(preset.name) == lower then
            return nil, "That name belongs to a default preset."
        end
    end
    for _, theme in ipairs(UI.customThemes) do
        if theme.id ~= exceptId and string.lower(theme.name) == lower then
            return nil, "A custom preset already has that name."
        end
    end
    return name
end

-- Ask for a name and save the current look as a new custom preset.
-- onSaved (optional) runs after a successful save; the close prompt uses it
-- to finish closing.
function Settings.SaveCustomTheme(onSaved)
    UI.Dialog("Save custom preset", "Save colors, fonts and row layout as a custom preset on this installation.", {
        box = "My Ashoholic theme", singleLine = true,
        primary = "Save",
        validate = function(value)
            local _, problem = Settings.CheckThemeName(value)
            return problem
        end,
        onCancel = function()
            -- Not saved: Settings stays open, so the main window stays too.
            closeWindow = false
        end,
        onAccept = function(value)
            local name = Settings.CheckThemeName(value)
            UI.nextThemeId = UI.nextThemeId + 1
            local theme = { id = UI.nextThemeId, name = name, appearance = UI.CaptureTheme() }
            UI.customThemes[#UI.customThemes + 1] = theme
            state.theme, state.customTheme = name, theme.id
            UI.RememberTheme()
            Settings.ShowSection("Themes")
            Settings.Say("Saved '" .. name .. "' on this installation.")
            if onSaved then
                onSaved()
            end
        end,
    })
end

-- Overwrite the selected custom preset with the current look.
-- Returns true when a preset was updated.
function Settings.UpdateCustomTheme()
    local theme = state.customTheme and UI.FindCustomTheme(state.customTheme)
    if not theme then
        Settings.Say("Apply or edit a custom preset first, or use Save as new.")
        return false
    end
    theme.appearance = UI.CaptureTheme()
    state.theme = theme.name
    UI.RememberTheme()
    Settings.Say("Updated '" .. theme.name .. "' on this installation.")
    Settings.Persist()
    UI.RefreshSettings()
    return true
end

-------------------------------------------------------------------------------
-- Showing a section
-------------------------------------------------------------------------------

-- Gold border and text for the section shown now.
local function PaintNav()
    for _, group in ipairs(NAV_GROUPS) do
        local button = frame.nav[group.name]
        local active = not frame.searching and sectionGroups[Settings.current] == group
        button:SetBackdropBorderColor(unpack(active and GOLD or BUTTON_BORDER))
        UI.Paint(button.text, active and GOLD or STYLE.buttonText)
    end
end

function Settings.ShowSection(name)
    searchGeneration = searchGeneration + 1
    if searchHighlight then searchHighlight:Hide() end
    if not Settings.sections[name] then
        name = "Themes"
    end
    Settings.current = name
    frame.searching = false
    local group = sectionGroups[name]
    if group then group.last = name end
    frame.updatingSearch = true
    frame.search:SetText("")
    frame.updatingSearch = false
    frame.searchHint:Show()
    frame.searchClear:Hide()
    if frame.searchResults then frame.searchResults:Hide() end
    frame.resetButton:Enable()

    -- Build the section the first time it is shown. The body is stored
    -- before building, so a building error is reported once instead of
    -- creating new frames on every click.
    local body = Settings.bodies[name]
    if not body then
        body = CreateFrame("Frame", nil, frame)
        Settings.bodies[name] = body
        body:SetPoint("TOPLEFT", 222, group and #group.sections > 1 and -136 or -126)
        local width, height = Settings.BodySize()
        if COMPACT_SECTIONS[name] then width = math.min(width, MIN_WIDTH - 236) end
        body:SetSize(width, height)
        Settings.sections[name].build(body)
    end
    for sectionName, sectionBody in pairs(Settings.bodies) do
        UI.SetVisible(sectionBody, sectionName == name)
    end
    for index, tab in ipairs(frame.sectionTabs) do
        local tabName = group and #group.sections > 1 and group.sections[index]
        tab.section = tabName
        UI.SetVisible(tab, type(tabName) == "string")
        if tabName then
            tab.text:SetText(tabName)
            tab:SetBackdropBorderColor(unpack(tabName == name and GOLD or BUTTON_BORDER))
            UI.Paint(tab.text, tabName == name and GOLD or STYLE.buttonText)
        end
    end
    UI.SetVisible(frame.sectionText, not group or #group.sections == 1)

    PaintNav()
    for _, entry in ipairs(UI.SECTIONS) do
        if entry.name == name then
            frame.sectionTitle:SetText(string.upper(name))
            frame.sectionText:SetText(entry.text)
        end
    end
    Settings.UpdateAll()
    Settings.Layout()
    Settings.Persist()
end

-- Each page resolves its own search labels after it has built and refreshed.
-- The marker is mouse-transparent and lives inside the relevant scroll child,
-- so it moves and clips together with the control it points to.
local function RevealSearchResult(section, label)
    local generation = searchGeneration
    UI.NextFrame(function()
        if generation ~= searchGeneration or not frame:IsShown() or frame.searching then return end
        local body = Settings.bodies[section]
        local target = body and body.SearchTarget and body.SearchTarget(label)
        if not target then
            Settings.Say("This option is not currently available on this page.")
            return
        end
        if target.scroll then
            local child = target.scroll:GetScrollChild()
            local childTop, parentTop = child:GetTop(), target.parent:GetTop()
            if not childTop or not parentTop then
                Settings.Say("Unable to locate this option. Please scroll to it manually.")
                return
            end
            local top = childTop - parentTop + target.y
            local maximum = math.max(0, child:GetHeight() - target.scroll:GetHeight())
            local offset = math.max(0, math.min(maximum, top - 12))
            local bar = _G[target.scroll:GetName() .. "ScrollBar"]
            if bar then
                -- A newly built page can still have the template's initial
                -- zero range, even though its content is already scrollable.
                target.scroll:UpdateScrollChildRect()
                ScrollFrame_OnScrollRangeChanged(target.scroll, nil, maximum)
                UI.UpdateScrollBarVisibility(target.scroll, maximum)
                bar:SetValue(offset)
            end
            target.scroll:SetVerticalScroll(offset)
        end
        if not searchHighlight then
            searchHighlight = CreateFrame("Frame", nil, frame)
            searchHighlight:EnableMouse(false)
            searchHighlight:SetBackdrop(UI.Backdrop(2))
            searchHighlight:SetBackdropColor(0, 0, 0, 0)
            searchHighlight:SetScript("OnUpdate", function(self, elapsed)
                self.remaining = self.remaining - elapsed
                if self.remaining <= 0 then self:Hide(); return end
                self:SetAlpha(math.min(1, self.remaining))
            end)
        end
        searchHighlight:SetParent(target.parent)
        searchHighlight:SetFrameLevel(target.parent:GetFrameLevel() + 10)
        searchHighlight:ClearAllPoints()
        searchHighlight:SetPoint("TOPLEFT", target.parent, "TOPLEFT", target.x, -target.y)
        searchHighlight:SetSize(target.width, target.height)
        searchHighlight:SetBackdropBorderColor(unpack(GOLD))
        searchHighlight.remaining = 3
        searchHighlight:SetAlpha(1)
        searchHighlight:Show()
        if target.message then Settings.Say(target.message) end
    end)
end

-- Search metadata is available before a section is built. Searching must
-- not construct every hidden page or run its refresh/save side effects.
local function SearchSettings(query)
    query = string.lower(Settings.Trim(query))
    UI.SetVisible(frame.searchHint, query == "")
    UI.SetVisible(frame.searchClear, frame.search:GetText() ~= "")
    if query == "" then
        Settings.ShowSection(Settings.current or "Themes")
        return
    end
    local words, matches = {}, {}
    for word in query:gmatch("%S+") do words[#words + 1] = word end
    for _, entry in ipairs(UI.SECTIONS) do
        local section = Settings.sections[entry.name]
        for _, option in ipairs(section.search or {}) do
            local label = type(option) == "table" and option[1] or option
            local keywords = type(option) == "table" and option[2] or ""
            local text = string.lower(entry.name .. " " .. label .. " " .. keywords)
            local match = true
            for _, word in ipairs(words) do
                if not text:find(word, 1, true) then match = false; break end
            end
            if match then matches[#matches + 1] = { label = label, section = entry.name } end
        end
    end
    if not frame.searchResults then
        local scroll, list = UI.Scroll(frame, "AshoholicSettingsSearch", 222, 126, 664, 420)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", UI.ScrollBy)
        scroll.list, scroll.rows = list, {}
        -- Scroll frames hide drawing outside the viewport, but in 3.3.5
        -- hidden parts of child buttons can otherwise still receive clicks.
        scroll.ClipRows = function()
            local top = scroll:GetVerticalScroll()
            for index, row in ipairs(scroll.rows) do
                if row:IsShown() then
                    UI.ClipScrollMouse(row, (index - 1) * 58, 52, top, top + scroll:GetHeight())
                end
            end
        end
        scroll:HookScript("OnVerticalScroll", scroll.ClipRows)
        scroll.empty = UI.Label(list, "No matching options. Try another word, such as font, gold or profile.",
            8, 12, 620, 11, MUTED)
        frame.searchResults = scroll
    end
    local results = frame.searchResults
    for index, match in ipairs(matches) do
        local row = results.rows[index]
        if not row then
            row = UI.Button(results.list, "", 0, (index - 1) * 58, 630, 52)
            -- The result's section is a second line below its title.
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", row, "TOPLEFT", 9, -14)
            row.text:SetWidth(610)
            UI.NoWrap(row.text)
            row.sectionText = UI.Label(row, "", 9, 31, 610, 10, MUTED)
            row:SetScript("OnClick", function(self)
                frame.search:ClearFocus()
                Settings.Say("")
                Settings.ShowSection(self.section)
                RevealSearchResult(self.section, self.label)
            end)
            results.rows[index] = row
        end
        row.section = match.section
        row.label = match.label
        row.text:SetText(match.label)
        local group = sectionGroups[match.section]
        row.sectionText:SetText("Settings > " .. (group and #group.sections > 1 and (group.name .. " > ") or "")
            .. match.section)
        row:Show()
    end
    for index = #matches + 1, #results.rows do
        results.rows[index].section = nil
        results.rows[index].label = nil
        results.rows[index]:Hide()
    end
    UI.SetVisible(results.empty, #matches == 0)
    results.count = #matches
    results:SetVerticalScroll(0)
    frame.searching = true
    for _, tab in ipairs(frame.sectionTabs) do tab:Hide() end
    frame.sectionText:Show()
    LayoutSearch()
    for _, body in pairs(Settings.bodies) do body:Hide() end
    frame.resetButton:Disable()
    frame.sectionTitle:SetText("SEARCH RESULTS")
    frame.sectionText:SetText(#matches .. " matching options. Select a result to open its section.")
    results:Show()
    PaintNav()
end

-- "Reset section": ask first, then restore the section's defaults.
local function ResetSection()
    local name = Settings.current
    local section = name and Settings.sections[name]
    if not section or not section.reset then
        Settings.Say("This section has no resettable preferences.")
        return
    end
    local message = name == "Customize Theme"
        and "Reset the entire theme to Ember & Ash, including colors, fonts and layout?"
        or ("Restore the default settings for '" .. name .. "'?")
    UI.Dialog("Reset " .. name, message, {
        primary = "Reset",
        onAccept = function()
            section.reset()
            UI.Refresh()
            Settings.ShowSection(name)
            Settings.Say(name .. " reset.")
        end,
    })
end

-------------------------------------------------------------------------------
-- Closing, with the "Unsaved theme changes" prompt
-------------------------------------------------------------------------------

-- Hide Settings (and the main window when that was asked for) without
-- asking again.
local function FinishClose()
    closing = true
    if closePrompt then
        closePrompt:Hide()
    end
    frame:Hide()
    if closeWindow and UI.frame then
        UI.frame:Hide()
    end
    closing, closeWindow = false, false
end

local function BuildClosePrompt()
    closePrompt = UI.Popup("AshoholicUnsavedTheme", 520, 232)
    closePrompt:SetScript("OnHide", function()
        -- Closed without a choice (for example with Escape): keep editing,
        -- and forget any request to close the main window too.
        if not closing then
            closeWindow = false
        end
    end)
    UI.Label(closePrompt, "Unsaved theme changes", 18, 16, 484, 16, GOLD)
    closePrompt.text = UI.Label(closePrompt, "", 18, 48, 484, 11)
    UI.Button(closePrompt, "Save as new...", 18, 118, 236, 30, function()
        -- Hiding the prompt clears closeWindow (see OnHide above), so the
        -- request is kept in a local and restored for after the save.
        local alsoWindow = closeWindow
        closePrompt:Hide()
        closeWindow = alsoWindow
        Settings.SaveCustomTheme(FinishClose)
    end)
    closePrompt.update = UI.Button(closePrompt, "Update current", 266, 118, 236, 30, function()
        if Settings.UpdateCustomTheme() then
            FinishClose()
        end
    end)
    UI.Button(closePrompt, "Discard changes and close", 18, 164, 236, 30, function()
        UI.RestoreThemeCheckpoint()
        FinishClose()
    end)
    UI.Button(closePrompt, "Continue editing", 266, 164, 236, 30, function()
        closeWindow = false
        closePrompt:Hide()
    end)
end

-- Close Settings, but first offer to keep unsaved theme edits.
-- withWindow: also close the main window afterwards.
function Settings.RequestClose(withWindow)
    closeWindow = closeWindow or withWindow or false
    if not UI.ThemeChanged() then
        FinishClose()
        return
    end

    -- Keep the windows on screen while the player decides, so the edited
    -- look stays visible. A main window that was closed is shown again and
    -- closed once more after the choice.
    local alsoWindow = closeWindow
    if UI.frame and not UI.frame:IsShown() then
        alsoWindow = true
        UI.frame:Show()
    end
    frame:Show()
    addon:CloseColorPicker(frame)
    UI.HideDialog()
    closeWindow = alsoWindow

    if not closePrompt then
        BuildClosePrompt()
    end
    local custom = state.customTheme and UI.FindCustomTheme(state.customTheme)
    if custom then
        closePrompt.text:SetText("Save your edits as a new custom preset, update '" .. custom.name
            .. "', or discard them. Presets are saved on this installation.")
    else
        closePrompt.text:SetText("Default presets are read-only. Save your edits as a new custom preset"
            .. " or discard them. Presets are saved on this installation.")
    end
    UI.SetVisible(closePrompt.update, custom ~= nil)
    closePrompt:SetScale(frame:GetScale())
    closePrompt:Show()
    closePrompt:Raise()
end

-- Runs one frame after Settings was hidden by Escape or by the main window
-- closing. Waiting a frame matters: WoW's Escape handler is still closing
-- every window in UISpecialFrames, and would close the prompt again at once.
local function DeferredRequestClose()
    Settings.RequestClose(not (UI.frame and UI.frame:IsShown()))
end

local function OnHide()
    StopSizing()
    frame:StopMovingOrSizing()
    SaveWindowGeometry()
    if not closing and not UI.hidingForCombat and UI.ThemeChanged() then
        UI.NextFrame(DeferredRequestClose)
        return
    end
    if closePrompt then
        closePrompt:Hide()
    end
    UI.HideDialog()
    addon:CloseColorPicker(frame)
    UI.SaveSettings()
end

-------------------------------------------------------------------------------
-- Building the window
-------------------------------------------------------------------------------

local function BuildWindow()
    frame = UI.Popup("AshoholicLiveSettings", DEFAULT_WIDTH, DEFAULT_HEIGHT)
    -- Settings and the dashboard share a layer so either can be raised.
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(40)
    frame:SetScript("OnMouseDown", function(self) self:Raise() end)
    UI.settingsFrame = frame
    UI.PaintPopup(frame)
    frame:SetResizable(true)
    frame:SetMinResize(MIN_WIDTH, MIN_HEIGHT)
    frame.resizeHandles = {}
    local saved = Data.GetSettingsWindow()
    if saved then
        frame:SetSize(saved.width, saved.height)
        frame:ClearAllPoints()
        frame:SetPoint(saved.point, UIParent, saved.relativePoint, saved.x, saved.y)
    end

    frame.logo = frame:CreateTexture(nil, "ARTWORK")
    frame.logo:SetPoint("TOPLEFT", 18, -14)
    frame.logo:SetSize(32, 32)
    frame.logo:SetTexture(state.logo)
    UI.Label(frame, "ASHOHOLIC SETTINGS", 60, 15, 500, 18, GOLD)
    maximizeButton = UI.MaximizeButton(frame, 820, 14, 26, function()
        return UI.BaseScale and UI.BaseScale() or 1
    end, function()
        StopSizing()
        SaveWindowGeometry()
    end, true)
    maximizeButton:ClearAllPoints()
    maximizeButton:SetPoint("TOPRIGHT", -52, -14)
    maximizeButton:HookScript("OnClick", function()
        FitWindow()
        Settings.Layout()
    end)
    frame.maximizeButton = maximizeButton
    -- Moving belongs to the title bar; nested sliders and corner drags
    -- must not also move the whole window.
    frame:RegisterForDrag()
    frame:SetScript("OnDragStart", nil)
    frame:SetScript("OnDragStop", nil)
    frame.dragHandle = CreateFrame("Frame", nil, frame)
    frame.dragHandle:SetPoint("TOPLEFT")
    frame.dragHandle:SetHeight(58)
    frame.dragHandle:EnableMouse(true)
    frame.dragHandle:RegisterForDrag("LeftButton")
    frame.dragHandle:SetScript("OnMouseDown", function() frame:Raise() end)
    frame.dragHandle:SetScript("OnDragStart", function()
        frame:Raise()
        if not maximizeButton.IsMaximized() then frame:StartMoving() end
    end)
    frame.dragHandle:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        SaveWindowGeometry()
    end)
    local close = UI.Button(frame, "X", 856, 14, 28, 26, function()
        Settings.RequestClose()
    end)
    close:ClearAllPoints()
    close:SetPoint("TOPRIGHT", -16, -14)
    UI.Tip(close, "Close window")

    -- Search stays above the navigation; results use the normal page area.
    local nav = UI.Surface(frame, 16, 70, 186, 476)
    frame.navigation = nav
    frame.searchBackground = UI.Surface(nav, 8, 8, 170, 28)
    frame.search = CreateFrame("EditBox", nil, nav)
    frame.search:SetPoint("TOPLEFT", 14, -9)
    frame.search:SetSize(132, 26)
    frame.search:SetFontObject(ChatFontNormal)
    frame.search:SetAutoFocus(false)
    frame.search:SetMaxLetters(100)
    -- Parent the hint to the input so the search background cannot cover it.
    frame.searchHint = UI.Label(frame.search, "Search", 0, 8, 132, 10, MUTED)
    frame.searchClear = UI.Button(nav, "X", 151, 9, 26, 26, function()
        frame.search:SetText("")
        frame.search:ClearFocus()
    end)
    frame.searchClear.text:ClearAllPoints()
    frame.searchClear.text:SetPoint("CENTER", frame.searchClear, "CENTER", 0, 0)
    frame.searchClear.text:SetWidth(22)
    frame.searchClear.text:SetJustifyH("CENTER")
    frame.search:SetScript("OnTextChanged", function(self)
        if not frame.updatingSearch then SearchSettings(self:GetText()) end
    end)
    frame.search:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    frame.nav = {}
    frame.navScroll, frame.navList = UI.Scroll(nav, "AshoholicSettingsNavigation", 8, 44, 170, 410)
    frame.searchBackground:SetWidth(frame.navList:GetWidth())
    frame.search:SetWidth(frame.searchBackground:GetWidth() - 38)
    frame.searchHint:SetWidth(frame.search:GetWidth())
    frame.searchClear:ClearAllPoints()
    frame.searchClear:SetPoint("TOPRIGHT", frame.searchBackground, "TOPRIGHT", -1, -1)
    frame.navList:SetHeight(#NAV_GROUPS * 38)
    frame.ClipNavigation = function()
        local top = frame.navScroll:GetVerticalScroll()
        for index, group in ipairs(NAV_GROUPS) do
            UI.ClipScrollMouse(frame.nav[group.name], (index - 1) * 38, 34,
                top, top + frame.navScroll:GetHeight())
        end
    end
    frame.navScroll:HookScript("OnVerticalScroll", frame.ClipNavigation)
    for index, entry in ipairs(NAV_GROUPS) do
        local group = entry
        frame.nav[group.name] = UI.Button(frame.navList, group.name, 0, (index - 1) * 38, frame.navList:GetWidth(), 34, function()
            frame.search:ClearFocus()
            Settings.Say("")
            Settings.ShowSection(group.last or group.sections[1])
        end)
    end
    frame.sectionTabs = {}
    for index = 1, 3 do
        local tab
        tab = UI.Button(frame, "", 222, 126, 180, 28, function()
            Settings.ShowSection(tab.section)
        end)
        tab:Hide()
        frame.sectionTabs[index] = tab
    end

    frame.sectionTitle = UI.Label(frame, "", 222, 74, 660, 16, GOLD)
    frame.sectionText = UI.Label(frame, "", 222, 98, 660, 10, MUTED)
    frame.status = UI.Label(frame, "", 222, 567, 340, 10, TEAL)
    frame.status:ClearAllPoints()
    frame.status:SetPoint("BOTTOMLEFT", 222, 23)
    frame.resetButton = UI.Button(frame, "Reset section", 582, 558, 140, 30, ResetSection)
    frame.resetButton:ClearAllPoints()
    frame.resetButton:SetPoint("BOTTOMRIGHT", -178, 12)
    local closeBottom = UI.Button(frame, "Close", 732, 558, 152, 30, function()
        Settings.RequestClose()
    end)
    closeBottom:ClearAllPoints()
    closeBottom:SetPoint("BOTTOMRIGHT", -16, 12)
    for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local handle = CreateFrame("Button", nil, frame)
        handle:SetSize(16, 16)
        handle:SetPoint(corner, frame, corner)
        handle:SetFrameLevel(frame:GetFrameLevel() + 5)
        handle:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        handle:SetScript("OnMouseDown", function(_, button)
            frame:Raise()
            if maximizeButton.IsMaximized() then return end
            if button == "RightButton" then
                StopSizing()
                frame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
                Settings.Layout()
                SaveWindowGeometry()
            elseif button == "LeftButton" then
                FitWindow()
                frame.sizing = true
                frame:StartSizing(corner)
            end
        end)
        handle:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then StopSizing() end
        end)
        UI.Tip(handle, "Resize Settings", "Drag to resize. Right-click to reset size.")
        UI.ResizeGrip(handle, corner)
        frame.resizeHandles[#frame.resizeHandles + 1] = handle
    end
    frame:SetScript("OnSizeChanged", Settings.Layout)
    frame:SetScript("OnHide", OnHide)
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:SetScript("OnEvent", function()
        if frame:IsShown() then FitWindow(); Settings.Layout() end
    end)
    UIParent:HookScript("OnSizeChanged", function()
        if frame:IsShown() then FitWindow(); Settings.Layout() end
    end)
end

-------------------------------------------------------------------------------
-- Public functions
-------------------------------------------------------------------------------

-- Open Settings, optionally on a given section.
function UI.ShowSettings(section)
    UI.LoadSettings()
    if UI.HideAccountMenu then
        UI.HideAccountMenu()
    end
    if not UI.themeCheckpoint then
        UI.RememberTheme()
    end
    if not frame then
        BuildWindow()
    end
    -- Settings fits the screen like the main window, but ignores the
    -- window-scale slider so its own controls never move while dragging it.
    FitWindow()
    Settings.Layout()
    if not frame:IsShown() then
        Settings.Say("")
    end
    Settings.ShowSection(section or Settings.current or "Themes")
    frame:Show()
    frame:Raise()
end

function UI.ToggleSettings(section)
    if frame and frame:IsShown() then
        Settings.RequestClose()
    else
        UI.ShowSettings(section)
    end
end

-- Close Settings at once (the OnHide handler still checks for unsaved edits).
function UI.HideSettings()
    if frame and frame:IsShown() then
        frame:Hide()
    end
end

-- Redraw Settings after the look or the data changed. Does not save.
function UI.RefreshSettings()
    if not frame then
        return
    end
    frame.logo:SetTexture(state.logo)
    if frame:IsShown() then
        PaintNav()
        Settings.UpdateAll()
        Settings.Layout()
    end
end
