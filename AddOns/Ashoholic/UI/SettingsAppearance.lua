--[[
    UI/SettingsAppearance.lua - the appearance sections of Settings:
    Themes, Customize Theme and Icons.

    Each section registers two functions with UI/Settings.lua:
      build(body)  creates the section's controls, once, on the first visit
      reset()      restores the section's defaults ("Reset section")

    Everything here changes the LOCAL look of Ashoholic on this WoW
    installation; it is never part of an account snapshot or Sync.

    How theme editing works:
      1. The player picks a default preset (Themes) or one of their own
         custom presets.
      2. They change colors, fonts or layout (Customize Theme). Every change
         shows at once, because the color tables (UI.GOLD, UI.STYLE ...) are
         changed in place and UI.ApplyAppearance() repaints every widget.
      3. They save the result as a custom preset, update the selected custom
         preset, or discard the edits when Settings closes (UI/Settings.lua).
]]

local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local UI = addon.UI

if not UI or not UI.Settings then
    error("Ashoholic UI/SettingsAppearance.lua loaded before UI/Settings.lua.")
end

local Settings = UI.Settings
local state = UI.state
local GOLD, MUTED, BUTTON_BORDER, STYLE = UI.GOLD, UI.MUTED, UI.BUTTON_BORDER, UI.STYLE
local Text = addon.Locale.Text
local Upper = addon.Locale.Upper

-- Value texts shown beside the sliders.
local function Pixels(value)
    return string.format("%d px", value)
end

local function Percent(value)
    return string.format("%.0f%%", value * 100)
end

-------------------------------------------------------------------------------
-- Themes: the default presets and the player's custom presets
-------------------------------------------------------------------------------

-- Ask for a new name for a custom preset.
local function RenameTheme(target)
    UI.Dialog(Text("renamePresetTitle"), Text("renamePresetPrompt"), {
        box = target.name, singleLine = true,
        primary = Text("rename"),
        validate = function(value)
            local _, problem = Settings.CheckThemeName(value, target.id)
            return problem
        end,
        onAccept = function(value)
            local name = Settings.CheckThemeName(value, target.id)
            target.name = name
            if state.customTheme == target.id then
                state.theme = name
            end
            -- The "Discard changes" checkpoint keeps the preset's name too.
            local checkpoint = UI.themeCheckpoint
            if checkpoint and checkpoint.customTheme == target.id then
                checkpoint.name = name
            end
            Settings.ShowSection("Themes")
        end,
    })
end

-- Ask, then delete a custom preset. The current look stays applied; it
-- simply no longer belongs to a saved preset.
local function DeleteTheme(target)
    UI.Dialog(Text("deleteCustomPresetTitle"), Text("deleteCustomPresetPrompt", { name = target.name }), {
        primary = Text("delete"),
        onAccept = function()
            local _, index = UI.FindCustomTheme(target.id)
            if index then
                table.remove(UI.customThemes, index)
            end
            if state.customTheme == target.id then
                state.customTheme, state.theme = nil, "Custom"
            end
            local checkpoint = UI.themeCheckpoint
            if checkpoint and checkpoint.customTheme == target.id then
                checkpoint.customTheme, checkpoint.name = nil, "Custom"
            end
            Settings.ShowSection("Themes")
        end,
    })
end

-- Sort order of the custom preset list: starred first, then oldest first.
local function StarredFirst(left, right)
    if (left.starred == true) ~= (right.starred == true) then
        return left.starred == true
    end
    return left.id < right.id
end

local function BuildThemes(body)
    local scroll, gallery = UI.Scroll(body, "AshoholicThemeGallery", 0, 0, 660, 350)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    UI.Label(gallery, Text("defaultPresets"), 0, 0, 630, 11, GOLD)

    -- One card per default preset: name, description and four color swatches.
    local cards = {}
    for index, preset in ipairs(UI.THEMES) do
        local card = UI.DefaultPresetCard(gallery, preset, ((index - 1) % 2) * 320,
            24 + math.floor((index - 1) / 2) * 82, function()
                UI.ApplyPreset(preset)
                Settings.Persist()
            end)
        cards[index] = card
    end
    cards.Update = function()
        local active = state.theme or "Ember & Ash"
        for _, card in ipairs(cards) do
            card:SetBackdropBorderColor(unpack(card.value == active and GOLD or BUTTON_BORDER))
        end
    end
    Settings.AddGroup(cards)

    -- Custom cards reuse the default presets' name and four swatches, with
    -- their editing actions on a second line inside each card.
    local columns = 2
    local customY = 24 + math.ceil(#UI.THEMES / columns) * 82
    local customHeading = UI.Label(gallery, Text("customPresets"), 0, customY, 630, 11, GOLD)
    local empty = UI.Label(gallery, Text("noCustomPresets"),
        0, customY + 28, 630, 11, MUTED)
    local rows, sorted = {}, {}

    local function CreateRow()
        local card
        card = UI.Button(gallery, "", 0, 0, 310, 76, function()
            UI.ApplyCustomTheme(card.theme)
            Settings.Persist()
        end)
        card.text:ClearAllPoints()
        card.text:SetPoint("LEFT", card, "TOPLEFT", 9, -14)
        card.text:SetWidth(170)
        card.swatches = {}
        for index = 1, 4 do
            local swatch = card:CreateTexture(nil, "OVERLAY")
            swatch:SetTexture(UI.WHITE)
            swatch:SetPoint("TOPRIGHT", card, "TOPRIGHT", -76 + (index - 1) * 24, -9)
            swatch:SetSize(20, 20)
            card.swatches[index] = swatch
        end
        card.star = UI.Button(card, "", 7, 42, 60, 26, function()
            card.theme.starred = (not card.theme.starred) or nil
            Settings.ShowSection("Themes")
        end)
        card.star.icon = card.star:CreateTexture(nil, "ARTWORK")
        card.star.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
        card.star.icon:SetSize(16, 16)
        card.star.icon:SetPoint("CENTER")
        UI.TipProvider(card.star, function()
            UI.TipTitle(card.theme.starred and Text("unstarPreset") or Text("starPreset"))
            UI.TipLine(Text("starredPresetsFirst"))
        end)
        local edit = UI.Button(card, Text("edit"), 73, 42, 55, 26, function()
            UI.ApplyCustomTheme(card.theme)
            Settings.ShowSection("Customize Theme")
        end)
        local rename = UI.Button(card, Text("rename"), 134, 42, 76, 26, function()
            RenameTheme(card.theme)
        end)
        local delete = UI.Button(card, Text("delete"), 216, 42, 86, 26, function()
            DeleteTheme(card.theme)
        end)
        card.actions = { card.star, edit, rename, delete }
        return card
    end

    -- Cards and their nested action buttons need separate mouse clipping.
    local function ClipCards()
        local top = scroll:GetVerticalScroll()
        local bottom = top + scroll:GetHeight()
        for _, card in ipairs(cards) do
            if card.scrollTop then UI.ClipScrollMouse(card, card.scrollTop, 72, top, bottom) end
        end
        for _, card in ipairs(rows) do
            if card:IsShown() then
                UI.ClipScrollMouse(card, card.scrollTop, 76, top, bottom)
                for _, action in ipairs(card.actions) do
                    UI.ClipScrollMouse(action, card.scrollTop + 42, 26, top, bottom)
                end
            end
        end
    end
    scroll:HookScript("OnVerticalScroll", ClipCards)

    body.Refresh = function()
        -- First try the whole width; only reserve a lane when the gallery
        -- needs to scroll, then recalculate its columns in that narrower space.
        local width, viewport = body:GetWidth(), scroll:GetHeight()
        local function GalleryHeight(available)
            local count = math.max(2, math.floor((available + 10) / 320))
            local top = 24 + math.ceil(#UI.THEMES / count) * 82
            return top + 28 + math.max(1, math.ceil(#UI.customThemes / count)) * 86
        end
        local scrollWidth = Settings.ScrollWidth(width, GalleryHeight(width), viewport)
        scroll:SetWidth(scrollWidth)
        gallery:SetWidth(scrollWidth)
        columns = math.max(2, math.floor((scrollWidth + 10) / 320))
        local cardWidth = (scrollWidth - (columns - 1) * 10) / columns
        customY = 24 + math.ceil(#UI.THEMES / columns) * 82
        customHeading:ClearAllPoints()
        customHeading:SetPoint("TOPLEFT", 0, -customY)
        empty:ClearAllPoints()
        empty:SetPoint("TOPLEFT", 0, -(customY + 28))
        empty:SetWidth(gallery:GetWidth())
        for index, card in ipairs(cards) do
            card.scrollTop = 24 + math.floor((index - 1) / columns) * 82
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", ((index - 1) % columns) * (cardWidth + 10),
                -card.scrollTop)
            card:SetWidth(cardWidth)
            card.text:SetWidth(cardWidth - 116)
            card.description:SetWidth(cardWidth - 116)
        end
        wipe(sorted)
        for index, theme in ipairs(UI.customThemes) do
            sorted[index] = theme
        end
        table.sort(sorted, StarredFirst)
        for index, theme in ipairs(sorted) do
            local row = rows[index]
            if not row then
                row = CreateRow()
                rows[index] = row
            end
            row.theme = theme
            row.scrollTop = customY + 28 + math.floor((index - 1) / columns) * 86
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ((index - 1) % columns) * (cardWidth + 10),
                -row.scrollTop)
            row:SetWidth(cardWidth)
            row.text:SetWidth(cardWidth - 116)
            row.text:SetText(theme.name)
            row:SetBackdropBorderColor(unpack(state.customTheme == theme.id and GOLD or BUTTON_BORDER))
            row.star.icon:SetVertexColor(1, 1, 1, theme.starred and 1 or 0.3)
            for swatchIndex, colorIndex in ipairs({ 1, 2, 3, 6 }) do
                local color = theme.appearance.colors[colorIndex]
                row.swatches[swatchIndex]:SetVertexColor(color[1], color[2], color[3], 1)
            end
            row:Show()
        end
        for index = #sorted + 1, #rows do
            -- Unused rows forget their preset, so a deleted preset is not kept alive.
            rows[index].theme = nil
            rows[index]:Hide()
        end
        UI.SetVisible(empty, #sorted == 0)
        local height = customY + 28 + math.max(1, math.ceil(#sorted / columns)) * 86
        gallery:SetHeight(height)
        UI.ClampScroll(scroll, height, scroll:GetHeight())
        ClipCards()
    end

    local customize = UI.Button(body, Text("customizeTheme") .. "...", 0, 360, 180, 30, function()
        Settings.ShowSection("Customize Theme")
    end)
    local save = UI.Button(body, Text("saveAsCustom") .. "...", 188, 360, 210, 30, function()
        Settings.SaveCustomTheme()
    end)
    local import = UI.Button(body, Text("import") .. "...", 406, 360, 210, 30, function()
        Settings.ShowSection("Profiles & Sharing")
    end)
    local footer = UI.Label(body, Text("themePresetFooter"), 0, 400, 660, 10, MUTED)
    footer:ClearAllPoints()
    footer:SetPoint("BOTTOMLEFT", 0, 10)
    body.Layout = function(width, height)
        footer:SetWidth(width - 4)
        local footerHeight = math.max(10, footer:GetStringHeight())
        scroll:SetSize(width, height - footerHeight - 60)
        gallery:SetWidth(scroll:GetWidth())
        local gap = (width - 600) / 2
        for _, placement in ipairs({ { customize, 0 }, { save, 180 + gap }, { import, width - 210 } }) do
            placement[1]:ClearAllPoints()
            placement[1]:SetPoint("BOTTOMLEFT", placement[2], footerHeight + 20)
        end
    end
    body.SearchTarget = function(label)
        if label == Text("defaultPresets") then
            return Settings.SearchArea(gallery, 0, 0, 310, 96, scroll)
        elseif label == Text("customPresets") or label == Text("starCustomPreset")
            or label == Text("renameCustomPreset") or label == Text("deleteCustomPreset") then
            return Settings.SearchArea(gallery, 0, customY, 310, 100, scroll,
                #sorted == 0 and Text("saveCustomPresetFirst") or Text("chooseCustomPreset"))
        elseif label == Text("saveCustomPreset") then
            return Settings.SearchArea(save, 0, 0, save:GetWidth(), save:GetHeight())
        elseif label == Text("importTheme") then
            return Settings.SearchArea(import, 0, 0, import:GetWidth(), import:GetHeight())
        end
    end
end

-------------------------------------------------------------------------------
-- Customize Theme: colors, fonts and layout in one scrolling editor
-------------------------------------------------------------------------------

-- The editor's groups change only presentation, not saved theme color order.
-- Each entry still points directly to its existing live theme color.
local COLOR_GROUPS = {
    { "colorGroupWindows", {
        { "colorWindowBackground", UI.BACKGROUND }, { "colorPanelsRows", UI.PANEL }, { "colorBorders", UI.BORDER },
    } },
    { "colorGroupButtons", {
        { "colorButtons", UI.BUTTON_BG }, { "colorButtonBorders", UI.BUTTON_BORDER },
        { "colorButtonText", STYLE.buttonText }, { "colorButtonHover", STYLE.buttonHover },
    } },
    { "colorGroupText", {
        { "colorAccentHeadings", UI.GOLD }, { "colorBodyText", UI.TEXT }, { "colorSecondaryText", UI.MUTED },
        { "colorHighlightedValues", UI.TEAL }, { "colorTitleText", STYLE.titleText },
    } },
    { "colorGroupRoster", {
        { "colorColumnHeaderText", STYLE.headerText }, { "colorCharacterRowText", STYLE.rowText },
        { "colorAccountNameText", STYLE.accountText }, { "colorAccountRowBackground", STYLE.rowAccount },
        { "colorOddCharacterRows", STYLE.rowOdd }, { "colorEvenCharacterRows", STYLE.rowEven },
        { "colorCharacterRowHover", STYLE.rowHover }, { "colorSelectedRowBorder", STYLE.selectedBorder },
    } },
    { "colorGroupTabs", {
        { "colorTabBackground", STYLE.tabBg }, { "colorActiveTabBackground", STYLE.tabActiveBg },
        { "colorTabText", STYLE.tabText }, { "colorActiveTabText", STYLE.tabActiveText },
    } },
    { "colorGroupAlerts", {
        { "colorAlertBadgeBackground", STYLE.alertBadge }, { "colorAlertBadgeNumber", STYLE.alertBadgeText },
    } },
}

-- Fonts that exist in every 3.3.5 client.
local FONTS = {
    { "Fonts\\FRIZQT__.TTF", "Friz Quadrata" }, { "Fonts\\ARIALN.TTF", "Arial Narrow" },
    { "Fonts\\MORPHEUS.TTF", "Morpheus" }, { "Fonts\\skurri.ttf", "Skurri" },
}
local TEXT_SIZES = {
    { -1, "textSizeSmall" }, { 0, "textSizeNormal" }, { 1, "textSizeLarge" }, { 2, "textSizeLarger" },
}

local fontList, fontNames = {}, {}
local function CollectFonts()
    local list, names = {}, {}
    local function Add(path, name)
        local key = string.lower(path)
        if not names[key] then
            names[key] = name
            list[#list + 1] = { path, name }
        end
    end
    for _, font in ipairs(FONTS) do Add(font[1], font[2]) end
    table.sort(list, function(a, b)
        local left, right = string.lower(a[2]), string.lower(b[2])
        return left == right and a[1] < b[1] or left < right
    end)
    fontList, fontNames = list, names
end

local FONT_MENU_ROWS, FONT_ROW_HEIGHT = 8, 24
local fontMenu

-- These labels intentionally don't use the theme's button font: every
-- choice must remain a preview even after the rest of the UI repaints.
local function PreviewFont(label, path)
    label:SetFont(UI.FONT, 12)
    if path ~= UI.FONT then label:SetFont(path, 12) end
end

local function CloseFontMenu()
    if fontMenu then fontMenu:Hide() end
end

-- One menu is shared by all font controls. It is parented to Settings rather
-- than the scrolling editor, so the list isn't clipped by that editor.
local function FontMenu()
    if fontMenu then return fontMenu end
    local menu = UI.Surface(UI.settingsFrame, 0, 0, 310, FONT_MENU_ROWS * FONT_ROW_HEIGHT + 8)
    menu:SetFrameLevel(UI.settingsFrame:GetFrameLevel() + 10)
    menu:EnableMouse(true)
    menu:EnableMouseWheel(true)
    menu:Hide()
    menu.rows = {}
    local slider = CreateFrame("Slider", nil, menu)
    slider:SetPoint("TOPRIGHT", -5, -5)
    slider:SetSize(12, FONT_MENU_ROWS * FONT_ROW_HEIGHT - 2)
    slider:SetOrientation("VERTICAL")
    slider:SetBackdrop(UI.Backdrop(1))
    slider:SetBackdropColor(unpack(UI.BACKGROUND))
    slider:SetBackdropBorderColor(unpack(UI.BORDER))
    slider:SetThumbTexture(UI.WHITE)
    slider:GetThumbTexture():SetSize(12, 14)
    slider:GetThumbTexture():SetVertexColor(unpack(GOLD))
    slider:SetValueStep(1)
    menu.slider = slider
    for index = 1, FONT_MENU_ROWS do
        local row = UI.Button(menu, "", 4, 4 + (index - 1) * FONT_ROW_HEIGHT, 286, FONT_ROW_HEIGHT, function()
            local choice = menu.rows[index].choice
            if not choice then return end
            local set = menu.set
            CloseFontMenu()
            set(choice[1])
            Settings.UpdateAll()
            Settings.Persist()
        end)
        UI.labels[row.text] = nil
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row, "LEFT", 7, 0)
        menu.rows[index] = row
    end
    local function UpdateRows()
        for index, row in ipairs(menu.rows) do
            local choice = menu.options[menu.offset + index]
            row.choice = choice
            if choice then
                row.text:SetText(choice[2])
                PreviewFont(row.text, choice[1] == "inherit" and state.font or choice[1])
                row.text:SetTextColor(unpack(
                    string.lower(choice[1]) == string.lower(menu.get()) and GOLD or STYLE.buttonText))
                row:Show()
            else
                row:Hide()
            end
        end
    end
    local function SetOffset(offset)
        menu.offset = math.max(0, math.min(menu.maximum, math.floor(offset + 0.5)))
        menu.updating = true
        slider:SetValue(menu.offset)
        menu.updating = false
        UpdateRows()
    end
    menu.SetOffset = SetOffset
    slider:SetScript("OnValueChanged", function(_, value)
        if not menu.updating then SetOffset(value) end
    end)
    menu:SetScript("OnMouseWheel", function(_, delta) SetOffset(menu.offset - delta * 3) end)
    for _, row in ipairs(menu.rows) do
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) SetOffset(menu.offset - delta * 3) end)
    end
    menu:SetScript("OnHide", function() menu.get, menu.set = nil, nil end)
    fontMenu = menu
    return menu
end

local function FontDropdown(parent, x, y, get, set, allowInherit)
    local button = UI.Button(parent, "", x, y, 310, 28)
    UI.labels[button.text] = nil
    UI.AddDropdownArrow(button)
    button.Update = function()
        local path = get()
        local name = path == "inherit" and Text("globalFont") or fontNames[string.lower(path)]
        button.text:SetText(name or Text("customFont", { path = path }))
        PreviewFont(button.text, path == "inherit" and state.font or path)
        button.text:SetTextColor(unpack(STYLE.buttonText))
    end
    button:SetScript("OnClick", function()
        local menu = FontMenu()
        if menu:IsShown() and menu.anchor == button then CloseFontMenu(); return end
        CloseFontMenu()
        CollectFonts()
        Settings.UpdateAll()
        local options = {}
        if allowInherit then options[#options + 1] = { "inherit", Text("globalFont") } end
        for _, font in ipairs(fontList) do options[#options + 1] = font end
        menu.anchor, menu.get, menu.set, menu.options = button, get, set, options
        local visibleRows = math.min(FONT_MENU_ROWS, #options)
        menu:SetHeight(visibleRows * FONT_ROW_HEIGHT + 8)
        menu.slider:SetHeight(visibleRows * FONT_ROW_HEIGHT - 2)
        menu.maximum = #options - visibleRows
        local level = UI.settingsFrame:GetFrameLevel() + 10
        menu:SetFrameLevel(level)
        menu.slider:SetFrameLevel(level + 1)
        for _, row in ipairs(menu.rows) do
            row:SetFrameLevel(level + 1)
            row:SetWidth(menu.maximum > 0 and 286 or 302)
        end
        menu:ClearAllPoints()
        if button:GetBottom() - UI.settingsFrame:GetBottom() >= menu:GetHeight() then
            menu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
        else
            menu:SetPoint("BOTTOMLEFT", button, "TOPLEFT", 0, 2)
        end
        menu.slider:SetMinMaxValues(0, math.max(1, menu.maximum))
        UI.SetVisible(menu.slider, menu.maximum > 0)
        local selected = 1
        for index, choice in ipairs(options) do
            if string.lower(choice[1]) == string.lower(get()) then selected = index; break end
        end
        menu.SetOffset(selected - 1)
        menu:Show()
    end)
    button.Update()
    Settings.AddGroup(button)
    return button
end

-- Text roles with their own font and size adjustment (see UI.FontFor).
local FONT_ROLES = {
    { "title", "fontRoleTitles" }, { "header", "fontRoleColumnHeaders" },
    { "character", "fontRoleCharacterValues" }, { "account", "fontRoleAccountNames" },
    { "button", "fontRoleButtons" }, { "hint", "fontRoleHints" },
}

local DENSITIES = {
    { "compact", "densityCompact" }, { "comfortable", "densityComfortable" }, { "spacious", "densitySpacious" },
}

-- One font-role override field ("font" or "delta"), or nil when not set.
-- state.fontRoles is read every time, because loading a profile or a reset
-- replaces that table.
local function RoleValue(role, field)
    local override = state.fontRoles[role]
    return override and override[field]
end

-- nil removes the field. An override without any field is removed too, so
-- choosing the defaults again counts as "no change" for unsaved edits.
local function SetRoleValue(role, field, value)
    local roles = state.fontRoles
    local override = roles[role] or {}
    override[field] = value
    if next(override) then
        roles[role] = override
    else
        roles[role] = nil
    end
end

-- The density's own row height, used while no exact height is chosen.
local function DensityHeight()
    if state.density == "compact" then
        return 30
    elseif state.density == "spacious" then
        return 54
    end
    return 44
end

-- Groups can fold independently; search can open the group containing a match.
local function BuildColors(editor)
    local colorBody = CreateFrame("Frame", nil, editor)
    colorBody:SetPoint("TOPLEFT", 0, 0)
    colorBody:SetWidth(634)
    local swatches, targets, groups = {}, {}, {}
    for groupIndex, group in ipairs(COLOR_GROUPS) do
        local entry = { rows = {}, expanded = groupIndex == 1, title = group[1] }
        groups[#groups + 1] = entry
        entry.heading = UI.Button(colorBody, "", 0, 0, 630, 26, function()
            entry.expanded = not entry.expanded
            colorBody.Reflow()
            if colorBody.OnLayout then colorBody.OnLayout() end
        end)
        for index, slot in ipairs(group[2]) do
            local title, target = Text(slot[1]), slot[2]
            local row = UI.Surface(colorBody, ((index - 1) % 2) * 320, 0, 310, 44)
            entry.rows[#entry.rows + 1] = row
            targets[title .. " " .. Text("colorSuffix")] = { group = entry, row = row }
            row.label = UI.Label(row, title, 9, 15, 143, 11)
            local swatch = row:CreateTexture(nil, "OVERLAY")
            swatch:SetTexture(UI.WHITE)
            swatch:SetPoint("TOPRIGHT", row, "TOPRIGHT", -82, -9)
            swatch:SetSize(24, 26)
            swatches[#swatches + 1] = { texture = swatch, color = target }

            -- Coalesce rapid color-picker changes into one repaint per frame.
            local function SetColor(color)
                UI.Copy(target, color)
                state.theme = "Custom"
                UI.NextFrame(UI.ApplyAppearance)
                Settings.Say(Text("colorChanged", { name = title }))
            end
            row.change = UI.Button(row, Text("change"), 236, 8, 70, 28, function()
                UI.PickColor(SetColor, target)
            end)
            row.change:ClearAllPoints()
            row.change:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -8)
        end
    end
    colorBody.Reflow = function()
        local y, width = 0, colorBody:GetWidth()
        local rowWidth = (width - 10) / 2
        for _, group in ipairs(groups) do
            group.heading:ClearAllPoints()
            group.heading:SetPoint("TOPLEFT", 0, -y)
            group.heading:SetWidth(width)
            group.heading.text:SetWidth(width - 18)
            group.heading.text:SetText((group.expanded and "- " or "+ ") .. Text(group.title))
            y = y + 32
            for index, row in ipairs(group.rows) do
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", ((index - 1) % 2) * (rowWidth + 10),
                    -(y + math.floor((index - 1) / 2) * 52))
                row:SetWidth(rowWidth)
                row.label:SetWidth(rowWidth - 115)
                UI.SetVisible(row, group.expanded)
            end
            if group.expanded then y = y + math.ceil(#group.rows / 2) * 52 end
            y = y + 8
        end
        colorBody:SetHeight(y)
    end
    colorBody.RefreshHitRects = function(top, bottom)
        local y = 0
        for _, group in ipairs(groups) do
            UI.ClipScrollMouse(group.heading, y, 26, top, bottom)
            y = y + 32
            if group.expanded then
                for index, row in ipairs(group.rows) do
                    local rowTop = y + math.floor((index - 1) / 2) * 52
                    UI.ClipScrollMouse(row, rowTop, 44, top, bottom)
                    UI.ClipScrollMouse(row.change, rowTop + 8, 28, top, bottom)
                end
                y = y + math.ceil(#group.rows / 2) * 52
            end
            y = y + 8
        end
    end
    Settings.AddGroup({ Update = function()
        for _, entry in ipairs(swatches) do
            local color = entry.color
            entry.texture:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
        end
    end })

    colorBody.Reflow()
    return colorBody, targets
end

-- Font and size choices for one text role.
local function BuildRoleFont(parent, role, title, y, hitTargets, clipOffset)
    UI.Label(parent, Upper(Text("fontRoleTitle", { role = title })), 0, y, 630, 11, GOLD)
    local dropdown = FontDropdown(parent, 0, y + 22,
        function()
            return RoleValue(role, "font") or "inherit"
        end,
        function(value)
            SetRoleValue(role, "font", value ~= "inherit" and value or nil)
            UI.ApplyAppearance()
        end, true)
    local slider = Settings.SliderRow(parent, title .. " " .. Text("sizeAdjustment"), 0, y + 64, -2, 4, 1,
        function()
            return RoleValue(role, "delta") or 0
        end,
        function(value)
            SetRoleValue(role, "delta", value ~= 0 and value or nil)
            UI.NextFrame(UI.ApplyAppearance)
        end, Pixels)
    hitTargets[#hitTargets + 1] = { widget = dropdown, top = clipOffset + y + 22, height = 28 }
    hitTargets[#hitTargets + 1] = { widget = slider, top = clipOffset + y + 88, height = 14 }
end

-- Global font, text size and the six text roles. Returns the height used.
local function BuildFonts(editor)
    local textBody = CreateFrame("Frame", nil, editor)
    textBody:SetPoint("TOPLEFT", 0, 0)
    textBody:SetWidth(634)
    local hitTargets = {}
    CollectFonts()
    UI.Label(textBody, Text("globalFont"), 0, 0, 300, 11, GOLD)
    local globalFont = FontDropdown(textBody, 0, 22,
        function()
            return state.font
        end,
        function(value)
            state.font = value
            UI.ApplyAppearance()
        end)
    UI.Label(textBody, Text("textSize"), 0, 72, 300, 11, GOLD)
    local textSizes = {}
    for index, option in ipairs(TEXT_SIZES) do
        textSizes[index] = { option[1], Text(option[2]) }
    end
    local sizeChoices = Settings.Choices(textBody, textSizes, 0, 94, 152, 4,
        function()
            return state.fontDelta
        end,
        function(value)
            state.fontDelta = value
            UI.ApplyAppearance()
        end)
    hitTargets[#hitTargets + 1] = { widget = globalFont, top = 22, height = 28 }
    for index, button in ipairs(sizeChoices) do
        hitTargets[#hitTargets + 1] = { widget = button, top = 94 + math.floor((index - 1) / 4) * 34, height = 28 }
    end
    local advanced = CreateFrame("Frame", nil, textBody)
    advanced:SetPoint("TOPLEFT", 0, -190)
    advanced:SetSize(634, #FONT_ROLES * 132)
    textBody.advanced, textBody.advancedOpen = advanced, false
    local toggle = UI.Button(textBody, "", 0, 150, 630, 26, function()
        textBody.advancedOpen = not textBody.advancedOpen
        textBody.Reflow()
        if textBody.OnLayout then textBody.OnLayout() end
    end)
    textBody.toggle = toggle
    hitTargets[#hitTargets + 1] = { widget = toggle, top = 150, height = 26 }
    for index, entry in ipairs(FONT_ROLES) do
        BuildRoleFont(advanced, entry[1], Text(entry[2]), (index - 1) * 132, hitTargets, 190)
    end
    textBody.RefreshHitRects = function(top, bottom)
        if not textBody.advancedOpen then
            for index = #hitTargets, 1, -1 do
                if hitTargets[index].widget:GetParent() == advanced then
                    -- Keep hidden advanced controls from receiving input through the scroll frame.
                    UI.ClipScrollMouse(hitTargets[index].widget, 0, 1, 0, 0)
                end
            end
        end
        for _, target in ipairs(hitTargets) do
            if target.widget:GetParent() ~= advanced or textBody.advancedOpen then
                UI.ClipScrollMouse(target.widget, target.top, target.height, top, bottom)
            end
        end
    end
    textBody.Reflow = function()
        UI.SetVisible(advanced, textBody.advancedOpen)
        toggle.text:SetText((textBody.advancedOpen and "- " or "+ ") .. Text("advancedTextStyling"))
        textBody:SetHeight(textBody.advancedOpen and (190 + #FONT_ROLES * 132) or 184)
    end
    textBody.Reflow()
    textBody:HookScript("OnHide", CloseFontMenu)
    return textBody
end

-- Related settings stay together, even though all are saved with the theme.
local function BuildLayout(editor)
    local layoutBody = CreateFrame("Frame", nil, editor)
    layoutBody:SetPoint("TOPLEFT", 0, 0)
    layoutBody:SetWidth(634)
    local y, targets = 0, {}
    local hitTargets = {}
    local function Heading(title)
        UI.Label(layoutBody, Text(title), 0, y, 630, 13, GOLD)
        y = y + 28
    end
    local function Slider(title, low, high, step, get, set, format)
        title = Text(title)
        targets[title] = y
        local slider = Settings.SliderRow(layoutBody, Upper(title), 0, y, low, high, step, get, function(value)
            set(value)
            UI.NextFrame(Settings.UpdateAll)
        end, format)
        hitTargets[#hitTargets + 1] = { widget = slider, top = y + 24, height = 14 }
        y = y + 60
    end
    local function Opacity(title, key)
        Slider(title, 0, 1, 0.01,
            function() return state[key] end,
            function(value)
                state[key] = value
                UI.NextFrame(UI.ApplyAppearance)
            end, Percent)
    end
    Heading("layoutWindows")
    Slider("layoutWindowScale", 0.7, 1.2, 0.05, function() return state.scale end,
        function(value) state.scale = value; UI.ApplyScale() end, Percent)
    Slider("layoutMainWindowBackgroundOpacity", 0, 1, 0.01, function() return UI.BACKGROUND[4] end,
        function(value) UI.BACKGROUND[4] = value; UI.PaintWindow() end, Percent)
    Opacity("layoutMainWindowBorderOpacity", "mainWindowBorderOpacity")
    Opacity("layoutSettingsBackgroundOpacity", "settingsBackgroundOpacity")
    Opacity("layoutSettingsBorderOpacity", "settingsBorderOpacity")
    Opacity("layoutInventoryBackgroundOpacity", "inventoryBackgroundOpacity")
    Opacity("layoutInventoryBorderOpacity", "inventoryBorderOpacity")
    Opacity("layoutEquipmentBackgroundOpacity", "equipmentBackgroundOpacity")
    Opacity("layoutEquipmentBorderOpacity", "equipmentBorderOpacity")
    Heading("layoutRoster")
    targets[Text("layoutRosterRowDensity")] = y
    UI.Label(layoutBody, Upper(Text("layoutRosterRowDensity")), 0, y, 300, 11, GOLD)
    local densities = {}
    for index, option in ipairs(DENSITIES) do
        densities[index] = { option[1], Text(option[2]) }
    end
    local densityChoices = Settings.Choices(layoutBody, densities, 0, y + 22, 204, 3,
        function()
            return state.density
        end,
        function(value)
            -- A new density also uses that density's own row height again.
            state.density, state.rowHeight = value, nil
            UI.Refresh()
        end)
    for index, button in ipairs(densityChoices) do
        hitTargets[#hitTargets + 1] = {
            widget = button, top = y + 22 + math.floor((index - 1) / 3) * 34, height = 28,
        }
    end
    y = y + 74
    Slider("layoutRosterRowHeight", 30, 70, 1,
        function()
            return state.rowHeight or DensityHeight()
        end,
        function(value)
            state.rowHeight = value
            UI.NextFrame(UI.Refresh)
        end, Pixels)
    UI.Label(layoutBody, Text("layoutRowHeightMinimum"), 0, y, 630, 10, MUTED)
    y = y + 22
    Slider("layoutRosterRowSpacing", 0, 12, 1,
        function()
            return state.rowGap
        end,
        function(value)
            state.rowGap = value
            UI.NextFrame(UI.Refresh)
        end, Pixels)
    Heading("layoutBorders")
    for _, entry in ipairs({
        { "layoutWindowBorderThickness", "windowBorderSize" },
        { "layoutPanelBorderThickness", "borderSize" },
        { "layoutButtonBorderThickness", "buttonBorderSize" },
    }) do
        local title, key = entry[1], entry[2]
        Slider(title, 1, 4, 1, function() return state[key] end,
            function(value) state[key] = value; UI.NextFrame(UI.ApplyAppearance) end, Pixels)
    end
    Heading("layoutFloatingWidgets")
    Opacity("layoutDungeonWidgetOpacity", "dungeonWidgetOpacity")
    Opacity("layoutEncounterWidgetOpacity", "encounterTrackerOpacity")
    UI.Label(layoutBody, Text("layoutWidgetOpacityHelp"), 0, y, 630, 10, MUTED)
    y = y + 24
    layoutBody:SetHeight(y)
    layoutBody.RefreshHitRects = function(top, bottom)
        for _, target in ipairs(hitTargets) do
            UI.ClipScrollMouse(target.widget, target.top, target.height, top, bottom)
        end
    end
    return layoutBody, targets
end

-- "Revert to default": restore the default preset this look started from.
local function RevertToPreset()
    local preset = UI.FindPreset(state.lastPreset or "Ember & Ash") or UI.THEMES[1]
    UI.ApplyPreset(preset)
    Settings.Say(Text("revertedToPreset", { name = preset.name }))
    Settings.Persist()
end

local function BuildCustomize(body)
    local scroll, editor = UI.Scroll(body, "AshoholicThemeEditor", 0, 54, 660, 296)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local lastScroll = scroll:GetVerticalScroll()
    local selected, bodies
    local function RefreshHitRects()
        local top = scroll:GetVerticalScroll()
        local bottom = top + scroll:GetHeight()
        local active = bodies and bodies[selected]
        if active and active.RefreshHitRects then active.RefreshHitRects(top, bottom) end
    end
    scroll:HookScript("OnVerticalScroll", function(_, offset)
        if offset ~= lastScroll then CloseFontMenu() end
        lastScroll = offset
        RefreshHitRects()
    end)

    local colorBody, colorTargets = BuildColors(editor)
    local textBody = BuildFonts(editor)
    local layoutBody, layoutTargets = BuildLayout(editor)
    bodies = { Colors = colorBody, Fonts = textBody, Layout = layoutBody }
    local tabLabels = { Colors = "customizeColors", Fonts = "customizeFonts", Layout = "customizeLayout" }
    selected = "Colors"
    local tabs = {}
    local bar = _G[scroll:GetName() .. "ScrollBar"]
    local function UpdateLayout()
        local width = Settings.ScrollWidth(body:GetWidth(), bodies[selected]:GetHeight(), scroll:GetHeight())
        scroll:SetWidth(width)
        editor:SetWidth(width)
        colorBody:SetWidth(width)
        colorBody.Reflow()
        textBody:SetWidth(width)
        textBody.toggle:SetWidth(width)
        textBody.toggle.text:SetWidth(width - 18)
        textBody.advanced:SetWidth(width)
        editor:SetHeight(math.max(1, bodies[selected]:GetHeight()))
        UI.ClampScroll(scroll, editor:GetHeight(), scroll:GetHeight())
        RefreshHitRects()
    end
    colorBody.OnLayout, textBody.OnLayout = UpdateLayout, UpdateLayout
    local function SelectTab(name)
        if selected ~= name then CloseFontMenu() end
        selected = name
        for key, child in pairs(bodies) do UI.SetVisible(child, key == name) end
        UpdateLayout()
        bar:SetValue(0)
        scroll:SetVerticalScroll(0)
        RefreshHitRects()
        for key, button in pairs(tabs) do
            button:SetBackdropBorderColor(unpack(key == selected and GOLD or BUTTON_BORDER))
        end
    end
    for index, name in ipairs({ "Colors", "Fonts", "Layout" }) do
        tabs[name] = UI.Button(body, Text(tabLabels[name]), (index - 1) * 133, 0, 125, 24, function()
            SelectTab(name)
        end)
    end
    local status = UI.Label(body, "", 0, 34, 630, 10, MUTED)
    Settings.AddGroup({ Update = function()
        local checkpoint = UI.themeCheckpoint
        local custom = state.customTheme and UI.FindCustomTheme(state.customTheme)
        local name = custom and custom.name or (checkpoint and checkpoint.name) or state.theme or "Custom"
        -- "Custom" is the internal name of an unsaved theme; only its display is translated.
        if name == "Custom" then name = Text("customThemeName") end
        status:SetText(Text(UI.ThemeChanged() and "editingUnsavedTheme" or "editingTheme", { name = name }))
        for key, button in pairs(tabs) do
            button:SetBackdropBorderColor(unpack(key == selected and GOLD or BUTTON_BORDER))
        end
    end })
    SelectTab("Colors")

    local save = UI.Button(body, Text("saveAsNew"), 0, 360, 190, 30, function()
        Settings.SaveCustomTheme()
    end)
    local update = UI.Button(body, Text("updateSelected"), 198, 360, 210, 30, function()
        Settings.UpdateCustomTheme()
    end)
    local revert = UI.Button(body, Text("revertToBase"), 416, 360, 210, 30, RevertToPreset)
    UI.TipProvider(revert, function()
        UI.TipTitle(Text("revertToBasePreset"))
        UI.TipLine(Text("restoreBasePresetHelp", { name = state.lastPreset or "Ember & Ash" }))
    end)
    local footer = UI.Label(body, Text("themeCustomizeFooter"),
        0, 400, 660, 10, MUTED)
    footer:ClearAllPoints()
    footer:SetPoint("BOTTOMLEFT", 0, 10)
    body.Layout = function(width, height)
        footer:SetWidth(width - 4)
        local footerHeight = math.max(10, footer:GetStringHeight())
        local scrollHeight = height - footerHeight - 114
        -- Compare requested dimensions: scaled frames can report rounded sizes.
        if body.layoutScrollHeight ~= scrollHeight or body.layoutWidth ~= width then
            CloseFontMenu()
        end
        body.layoutWidth, body.layoutScrollHeight = width, scrollHeight
        scroll:SetHeight(scrollHeight)
        local gap = (width - 610) / 2
        for _, placement in ipairs({ { save, 0 }, { update, 190 + gap }, { revert, width - 210 } }) do
            placement[1]:ClearAllPoints()
            placement[1]:SetPoint("BOTTOMLEFT", placement[2], footerHeight + 20)
        end
        UpdateLayout()
    end
    body.SearchTarget = function(label)
        local colorTarget = colorTargets[label]
        if colorTarget then
            SelectTab("Colors")
            colorTarget.group.expanded = true
            colorBody.Reflow()
            UpdateLayout()
            return Settings.SearchArea(colorTarget.row, 0, 0, colorTarget.row:GetWidth(), 44, scroll)
        end
        if label == Text("globalFont") or label == Text("textSize") then
            SelectTab("Fonts")
            return Settings.SearchArea(textBody, 0, label == Text("globalFont") and 0 or 72,
                label == Text("globalFont") and 310 or 630, 50, scroll)
        end
        for index, role in ipairs(FONT_ROLES) do
            local roleTitle = Text(role[2])
            if label == roleTitle .. " " .. Text("font")
                or label == roleTitle .. " " .. Text("sizeAdjustment") then
                SelectTab("Fonts")
                textBody.advancedOpen = true
                textBody.Reflow()
                UpdateLayout()
                local y = (index - 1) * 132
                if label == roleTitle .. " " .. Text("font") then
                    return Settings.SearchArea(textBody.advanced, 0, y, 310, 50, scroll)
                end
                return Settings.SearchArea(textBody.advanced, 0, y + 64, 540, 42, scroll)
            end
        end
        local y = layoutTargets[label]
        if y then
            SelectTab("Layout")
            local isDensity = label == Text("layoutRosterRowDensity")
            return Settings.SearchArea(layoutBody, 0, y, isDensity and 630 or 540,
                isDensity and 50 or 42, scroll)
        end
        local button = label == Text("saveAsNewCustomPreset") and save
            or label == Text("updateSelectedCustomPreset") and update
            or label == Text("revertToBase") and revert
        if button then return Settings.SearchArea(button, 0, 0, button:GetWidth(), button:GetHeight()) end
    end
end

local function ResetCustomize()
    UI.ApplyPreset(UI.THEMES[1])
end

-------------------------------------------------------------------------------
-- Icons: currency icons, loot status style, class icons and the logo
-------------------------------------------------------------------------------

-- The logo is shown in both window titles and on the minimap button.
local function SetLogo(path, message)
    state.logo = path
    UI.ApplyAppearance()
    Settings.Say(message)
    Settings.Persist()
end

-- The minimap button's visibility is saved with its position through Data.
local function MinimapShown()
    return not Data.GetMinimapSettings().hidden
end

local function SetMinimapShown(shown)
    local minimap = Data.GetMinimapSettings()
    Data.SaveMinimapSettings(minimap.angle, not shown)
    addon.Minimap.Refresh()
end

local function AskCustomLogo()
    UI.Dialog(Text("customIcon"), Text("customIconPrompt"), {
        box = "Interface\\Icons\\INV_Misc_QuestionMark", singleLine = true,
        primary = Text("useIcon"),
        validate = function(value)
            local path = Settings.Trim(value)
            if path == "" or #path > 255 or path:find("[%c|]") then
                return Text("invalidIconPath")
            end
        end,
        onAccept = function(value)
            SetLogo(Settings.Trim(value), Text("customIconApplied"))
        end,
    })
end

local function BuildIcons(body)
    UI.Label(body, Text("iconCurrencyHeading"), 0, 0, 300, 11, GOLD)
    Settings.Toggle(body, Text("showCurrencyIcons"), 0, 22, 320,
        function() return state.currencyIcons end,
        function(value) state.currencyIcons = value; UI.Refresh() end)
    Settings.SliderRow(body, Upper(Text("currencyIconSize")), 0, 56, 10, 24, 1,
        function() return state.currencyIconSize end,
        function(value) state.currencyIconSize = value; UI.NextFrame(UI.Refresh) end,
        function(value) return value .. " px" end)
    UI.Label(body, Text("iconClassHeading"), 0, 105, 300, 11, GOLD)
    Settings.Toggle(body, Text("showClassIcons"), 0, 127, 320,
        function() return state.classIcons end,
        function(value) state.classIcons = value; UI.Refresh() end)
    Settings.SliderRow(body, Upper(Text("classIconSize")), 0, 161, 10, 24, 1,
        function() return state.classIconSize end,
        function(value) state.classIconSize = value; UI.NextFrame(UI.Refresh) end,
        function(value) return value .. " px" end)
    UI.Label(body, Text("iconRaidLootHeading"), 0, 213, 300, 11, GOLD)
    Settings.Choices(body, { { "words", Text("lootStatusWords") }, { "icons", Text("readyCheckSymbols") } },
        0, 235, 320, 2,
        function()
            return state.statusStyle
        end,
        function(value)
            state.statusStyle = value
            UI.Refresh()
        end)
    UI.Label(body, Text("iconLogoMinimapHeading"), 0, 273, 400, 11, GOLD)
    local logoButtons = {}
    for index, path in ipairs(UI.LOGOS) do
        local button = UI.Button(body, "", (index - 1) * 54, 297, 46, 46, function()
            SetLogo(path, Text("logoMinimapUpdated"))
        end)
        local texture = button:CreateTexture(nil, "ARTWORK")
        texture:SetPoint("TOPLEFT", 4, -4)
        texture:SetPoint("BOTTOMRIGHT", -4, 4)
        texture:SetTexture(path)
        -- Trim the icon's built-in border.
        texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        button.value = path
        logoButtons[index] = button
    end
    logoButtons.Update = function()
        for _, button in ipairs(logoButtons) do
            button:SetBackdropBorderColor(unpack(state.logo == button.value and GOLD or BUTTON_BORDER))
        end
    end
    Settings.AddGroup(logoButtons)
    UI.Button(body, Text("useCustomIconPath") .. "...", 0, 347, 240, 30, AskCustomLogo)
    Settings.Toggle(body, Text("showMinimapIcon"), 0, 381, 200, MinimapShown, SetMinimapShown)
    local targets = {
        [Text("iconCurrencyHeading")] = { 0, 0, 540, 98 }, [Text("showCurrencyIcons")] = { 0, 22, 320, 28 },
        [Text("currencyIconSize")] = { 0, 56, 540, 42 }, [Text("showClassIcons")] = { 0, 127, 320, 28 },
        [Text("classIconSize")] = { 0, 161, 540, 42 }, [Text("iconRaidLootHeading")] = { 0, 213, 640, 50 },
        [Text("iconLogoMinimapHeading")] = { 0, 273, 400, 70 },
        [Text("useCustomIconPath")] = { 0, 347, 240, 30 }, [Text("showMinimapIcon")] = { 0, 381, 200, 28 },
    }
    body.SearchTarget = function(label)
        local area = targets[label]
        if area then return Settings.SearchArea(body, unpack(area)) end
    end
end

local ICON_KEYS = { "currencyIcons", "currencyIconSize", "statusStyle", "classIcons", "classIconSize", "logo" }

local function ResetIcons()
    for _, key in ipairs(ICON_KEYS) do
        state[key] = UI.STATE_DEFAULTS[key]
    end
    SetMinimapShown(true)
    UI.ApplyAppearance()
end

-------------------------------------------------------------------------------
-- Registration
-------------------------------------------------------------------------------

Settings.sections["Themes"] = {
    build = BuildThemes,
    reset = function()
        UI.ApplyPreset(UI.THEMES[1])
    end,
}
Settings.sections["Customize Theme"] = { build = BuildCustomize, reset = ResetCustomize }
Settings.sections["Icons"] = { build = BuildIcons, reset = ResetIcons }

-- Use the same names as the controls, including dynamically listed colors
-- and text roles. No editor frames are needed to search these options.
Settings.AddSearchBuilder(function()
    Settings.sections["Themes"].search = { Text("defaultPresets"), Text("customPresets"),
        Text("starCustomPreset"), Text("renameCustomPreset"), Text("deleteCustomPreset"),
        Text("saveCustomPreset"), Text("importTheme") }
    local appearanceSearch = {
        Text("globalFont"), Text("textSize"), Text("layoutRosterRowDensity"), Text("layoutWindowScale"),
        Text("layoutMainWindowBackgroundOpacity"), Text("layoutMainWindowBorderOpacity"),
        Text("layoutSettingsBackgroundOpacity"), Text("layoutSettingsBorderOpacity"),
        Text("layoutInventoryBackgroundOpacity"), Text("layoutInventoryBorderOpacity"),
        Text("layoutEquipmentBackgroundOpacity"), Text("layoutEquipmentBorderOpacity"),
        Text("layoutDungeonWidgetOpacity"), Text("layoutEncounterWidgetOpacity"),
        Text("layoutRosterRowHeight"), Text("layoutRosterRowSpacing"),
        Text("layoutWindowBorderThickness"), Text("layoutPanelBorderThickness"), Text("layoutButtonBorderThickness"),
        Text("saveAsNewCustomPreset"), Text("updateSelectedCustomPreset"), Text("revertToBase"),
    }
    for _, group in ipairs(COLOR_GROUPS) do
        for _, slot in ipairs(group[2]) do
            appearanceSearch[#appearanceSearch + 1] = Text(slot[1]) .. " " .. Text("colorSuffix")
        end
    end
    for _, role in ipairs(FONT_ROLES) do
        local title = Text(role[2])
        appearanceSearch[#appearanceSearch + 1] = title .. " " .. Text("font")
        appearanceSearch[#appearanceSearch + 1] = title .. " " .. Text("sizeAdjustment")
    end
    Settings.sections["Customize Theme"].search = appearanceSearch
    Settings.sections.Icons.search = {
        Text("iconCurrencyHeading"), Text("showCurrencyIcons"), Text("currencyIconSize"),
        Text("showClassIcons"), Text("classIconSize"), Text("iconRaidLootHeading"),
        Text("iconLogoMinimapHeading"), Text("useCustomIconPath"), Text("showMinimapIcon"),
    }
end)
