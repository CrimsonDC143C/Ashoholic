--[[
    UI/Roster.lua - the Roster tab.

    One row per saved character, grouped by account (current account first).
    The player chooses the columns (Settings > Roster Columns), sorts by
    clicking a column header, moves columns by dragging their headers, and
    resizes them by dragging their edges. The right panel shows parked runs.

    Everything shown comes from UI.model (UI/Model.lua); this file never
    reads game data or saved variables.

    Memory: rows and account headers are pooled. They are created the first
    time they are needed and reused on every refresh, because WoW never
    frees frames. Unused pooled rows are only hidden.
]]

local addonName = ...
local addon = _G[addonName]
local UI = addon.UI
local Text = addon.Locale.Text
local state = UI.state

local GOLD, MUTED, TEAL = UI.GOLD, UI.MUTED, UI.TEAL
local BORDER, BUTTON_BG = UI.BORDER, UI.BUTTON_BG
local STYLE = UI.STYLE
local WINDOW_WIDTH, PAGE_HEIGHT = UI.WINDOW_WIDTH, UI.PAGE_HEIGHT

-- Height of the row list while the currency cards are shown.
local NORMAL_VIEWPORT = PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM - 84
-- One cell for the character name plus one for every optional column.
local CELL_COUNT = #UI.COLUMNS + 1
-- Saved column widths stay inside the range Theme.lua accepts on load.
local MAX_COLUMN_WIDTH = 2000
local ROW_INDENT = 12
local DRAG_DISTANCE = 6
local DRAG_EDGE = 28
local DRAG_SCROLL_SPEED = 220

local DETAIL_TITLES = {
    "runAsh", "runShards", "offeringBonus", "offeringsRemaining",
    "echoBuild", "columnAnchor", "selectedTorment", "accountAccess",
}

-------------------------------------------------------------------------------
-- Sorting
-------------------------------------------------------------------------------

-- Clicking a header cycles that column: ascending -> descending -> removed.
-- Two columns can sort together; a third column starts a new sort.
local function CycleSort(key)
    local sorts = state.rosterSort
    for index, sort in ipairs(sorts) do
        if sort.key == key then
            if sort.ascending then
                sort.ascending = false
            else
                table.remove(sorts, index)
            end
            return
        end
    end
    if #sorts == 2 then
        wipe(sorts)
    end
    sorts[#sorts + 1] = { key = key, ascending = true }
end

-- Unknown values (nil) stay last in both directions. Rows that compare
-- equal keep Data's order (realm, then name), stored in character.order.
local function CompareCharacters(left, right)
    for _, sort in ipairs(state.rosterSort) do
        local a, b = left.sortValues[sort.key], right.sortValues[sort.key]
        if a ~= b then
            if a == nil then
                return false
            elseif b == nil then
                return true
            elseif sort.ascending then
                return a < b
            end
            return a > b
        end
    end
    return left.order < right.order
end

-------------------------------------------------------------------------------
-- Actions and tooltips
-------------------------------------------------------------------------------

-- FastSwap explains in chat when a swap is not possible (other account,
-- other realm, the character you are playing, or FastSwap not enabled).
local function Swap(character)
    if character then
        addon.Integrations.FastSwap.Swap(character.account.source, character.source)
    end
end

-- Row tooltip: how old each saved observation of this character is.
local function RowTip(row)
    local character = row.character
    if not character then
        return
    end
    local source = character.source
    UI.TipTitle(character.name .. " / " .. Text("observationAges"))
    UI.TipLine(Text("characterBasics"), UI.FormatLastSeen(source.lastSeen))
    if state.alerts.stale and character.stale then
        UI.TipLine(Text("staleCharacterInformation"))
    end
    UI.TipLine(Text("equippedItemLevel"), UI.FormatLastSeen(source.itemLevelUpdatedAt))
    UI.TipLine(Text("runCurrencies"), UI.FormatLastSeen(source.runUpdatedAt))
    UI.TipLine(Text("runAsh"), UI.FormatNumber(source.runAsh))
    UI.TipLine(Text("runShards"), UI.FormatNumber(source.runShards))
    UI.TipLine(Text("gold"), UI.FormatCopper(source.gold, true))
    UI.TipLine(Text("offeringsSoulAnchor"), UI.FormatLastSeen(source.contracts and source.contracts.updatedAt))
    UI.TipLine(Text("echoBuild"), UI.FormatLastSeen(source.echoBuild and source.echoBuild.updatedAt))
    UI.TipLine(Text("sharedTormentAccess"), UI.FormatLastSeen(source.torment and source.torment.accessUpdatedAt))
    if source.note then
        UI.TipLine(Text("notePrefix") .. source.note:gsub("|", "||"))
    end
end

-- Detail line tooltip: when that one value was observed.
local function DetailTip(widget)
    local character = widget.character
    if not character then
        return
    end
    UI.TipTitle(character.name .. " / " .. Text("savedDetail"))
    UI.TipLine(Text("updated"), UI.FormatLastSeen(character.detailTimes[widget.index]))
    if widget.index == 1 then
        UI.TipLine(Text("exactSoulAsh"), UI.FormatNumber(character.source.runAsh))
    elseif widget.index == 2 then
        UI.TipLine(Text("exactSoulShards"), UI.FormatNumber(character.source.runShards))
    end
    if widget.index == 8 then
        UI.TipLine(Text("accessSharedAccountWide"))
    else
        UI.TipLine(Text("offlineObservationNote"))
    end
end

-------------------------------------------------------------------------------
-- Building the page (runs once, the first time the Roster tab is shown)
-------------------------------------------------------------------------------

local function BuildRoster(parent)
    local page = UI.Page(parent, addon.Locale.Text("rosterPageTitle"), "")

    -- The page-top View control selects a saved Roster layout. A layout stores
    -- columns, widths and sort priorities, but not character or account data.
    UI.Label(page, Text("rosterView"), 530, 18, 48, 11, GOLD)
    local viewButton = UI.Button(page, state.rosterView or "Overview", 578, 10, 138, 28, function()
        if page.ShowViewMenu then page.ShowViewMenu() end
    end)
    UI.AddDropdownArrow(viewButton)
    page.viewButton = viewButton

    -- The header row scrolls sideways together with the rows below it.
    local headerScroll = CreateFrame("ScrollFrame", nil, page)
    headerScroll:SetPoint("TOPLEFT", 0, -57)
    headerScroll:SetSize(690, 23)
    local headerBody = CreateFrame("Frame", nil, headerScroll)
    headerBody:SetSize(690, 23)
    headerScroll:SetScrollChild(headerBody)
    page.headerScroll = headerScroll

    -- Layout is shared by drawing, hit testing, and the insertion indicator.
    local layout = {}
    for index = 1, CELL_COUNT do layout[index] = {} end
    local hbar, drag

    local marker = CreateFrame("Frame", nil, headerBody)
    marker:SetFrameLevel(headerScroll:GetFrameLevel() + 5)
    marker:SetSize(3, 21)
    marker.line = marker:CreateTexture(nil, "OVERLAY")
    marker.line:SetTexture(UI.WHITE)
    marker.line:SetAllPoints(marker)
    marker.top = marker:CreateTexture(nil, "OVERLAY")
    marker.top:SetTexture(UI.WHITE)
    marker.top:SetSize(9, 2)
    marker.top:SetPoint("TOP", marker, "TOP", 0, 0)
    marker.bottom = marker:CreateTexture(nil, "OVERLAY")
    marker.bottom:SetTexture(UI.WHITE)
    marker.bottom:SetSize(9, 2)
    marker.bottom:SetPoint("BOTTOM", marker, "BOTTOM", 0, 0)
    marker:Hide()
    page.dragMarker = marker

    local ghost = CreateFrame("Frame", nil, UIParent)
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetClampedToScreen(true)
    ghost:EnableMouse(false)
    ghost:SetBackdrop(UI.Backdrop(1))
    ghost.text = UI.Label(ghost, "", 9, 5, 120, 11, GOLD)
    UI.NoWrap(ghost.text)
    ghost:Hide()
    page.dragGhost = ghost

    -- This frame watches the mouse only during a press and receives Escape
    -- only while a drag is active. It is always stopped when the page hides.
    local dragWatch = CreateFrame("Frame", nil, page)
    dragWatch:SetAllPoints(page)
    dragWatch:EnableKeyboard(false)
    page.dragWatch = dragWatch

    local function StopDrag(commit)
        if not drag then return end
        local current = drag
        drag = nil
        dragWatch:SetScript("OnUpdate", nil)
        dragWatch:EnableKeyboard(false)
        marker:Hide()
        ghost:Hide()
        if current.label then current.label:SetAlpha(1) end
        if current.active then current.header.suppressClick = true end
        if commit and current.active and current.target then
            local source
            for index, key in ipairs(UI.columnOrder) do
                if key == current.key then source = index; break end
            end
            if source and source ~= current.target then
                table.remove(UI.columnOrder, source)
                table.insert(UI.columnOrder, current.target, current.key)
                UI.SaveSettings()
                UI.Refresh()
                UI.RefreshSettings()
            end
        end
    end

    local function UpdateDrag(elapsed)
        if not drag then return end
        local scale = headerScroll:GetEffectiveScale()
        local cursorX, cursorY = GetCursorPosition()
        local x, y = cursorX / scale, cursorY / scale
        if not drag.active then
            local dx, dy = x - drag.startX, y - drag.startY
            if dx * dx + dy * dy < DRAG_DISTANCE * DRAG_DISTANCE then return end
            drag.active = true
            drag.header.suppressClick = true
            drag.label:SetAlpha(0.4)
            dragWatch:EnableKeyboard(true)
            ghost.text:SetText(UI.ColumnLabel(drag.key))
            local width = math.ceil(ghost.text:GetStringWidth()) + 18
            ghost.text:SetWidth(width - 18)
            ghost:SetSize(width, 24)
            ghost:Show()
            if GameTooltip:IsOwned(drag.header) then GameTooltip:Hide() end
        end

        ghost:SetBackdropColor(unpack(BUTTON_BG))
        ghost:SetBackdropBorderColor(unpack(GOLD))
        ghost:ClearAllPoints()
        local parentScale = UIParent:GetEffectiveScale()
        ghost:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
            cursorX / parentScale + 12, cursorY / parentScale - 12)

        local left, top = headerScroll:GetLeft(), headerScroll:GetTop()
        if not left or not top then
            drag.target = nil
            marker:Hide()
            return
        end
        local right, bottom = left + headerScroll:GetWidth(), top - headerScroll:GetHeight()
        if x < left or x > right or y < bottom or y > top then
            drag.target = nil
            marker:Hide()
            return
        end

        -- Move both header and rows together before calculating the drop.
        local speed = (elapsed or 0) * DRAG_SCROLL_SPEED
        if x < left + DRAG_EDGE then
            hbar:SetValue(hbar:GetValue() - speed)
        elseif x > right - DRAG_EDGE then
            hbar:SetValue(hbar:GetValue() + speed)
        end
        local contentX, count, original = x - left + state.rosterOffset, #UI.columnOrder, nil
        local boundary = 0
        for index, key in ipairs(UI.columnOrder) do
            if key == drag.key then original = index end
            local cell = layout[index + 1]
            if contentX >= cell.x + cell.width / 2 then boundary = index end
        end
        if not original or count == 0 then
            drag.target = nil
            marker:Hide()
            return
        end
        drag.target = boundary + 1 - (original <= boundary and 1 or 0)
        local before = layout[boundary + 1]
        -- The resize grip's line is centered exactly at this column boundary.
        local lineX = before.x + before.width
        marker:ClearAllPoints()
        marker:SetPoint("TOPLEFT", lineX - 1.5, -1)
        for _, texture in ipairs({ marker.line, marker.top, marker.bottom }) do
            texture:SetVertexColor(unpack(GOLD))
        end
        marker:Show()
    end

    local function DragWatchUpdate(_, elapsed)
        UpdateDrag(elapsed)
        if not IsMouseButtonDown("LeftButton") then StopDrag(true) end
    end
    dragWatch:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" then StopDrag(false) end
    end)
    page:HookScript("OnHide", function() StopDrag(false) end)

    -- The transparent screen-sized button closes the menu on an outside click.
    -- It is only shown while the menu is open, so normal input is unaffected.
    local dismiss = CreateFrame("Button", nil, UIParent)
    dismiss:SetAllPoints(UIParent)
    dismiss:SetFrameStrata("FULLSCREEN_DIALOG")
    dismiss:SetFrameLevel(120)
    dismiss:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    dismiss:SetScript("OnClick", function(self) self:Hide() end)
    dismiss:SetScript("OnKeyDown", function(self, key) if key == "ESCAPE" then self:Hide() end end)
    dismiss:SetScript("OnHide", function(self) self:EnableKeyboard(false) end)
    dismiss:Hide()
    page:HookScript("OnHide", function() dismiss:Hide() end)

    local menu = UI.Surface(dismiss, 0, 0, 250, 340)
    menu:EnableMouse(true)
    menu:SetFrameLevel(dismiss:GetFrameLevel() + 1)
    UI.Label(menu, Text("rosterColumns"), 10, 8, 220, 11, GOLD)
    local menuScroll, menuList = UI.Scroll(menu, "AshoholicRosterColumnMenuScroll", 8, 28, 234, 300)
    menuScroll:EnableMouseWheel(true)
    menuScroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local menuButtons, menuPositions = {}, {}
    local menuRowHeight, menuRowSize = 30, 26
    local function RefreshMenuHitRects()
        local top = menuScroll:GetVerticalScroll()
        for key, button in pairs(menuButtons) do
            UI.ClipScrollMouse(button, menuPositions[key] or 0, menuRowSize, top, top + menuScroll:GetHeight())
        end
    end
    menuScroll:HookScript("OnVerticalScroll", RefreshMenuHitRects)
    local function NewMenuButton(key, title, fixed)
        local button = UI.Button(menuList, title, 0, 0, menuScroll:GetWidth(), menuRowSize, function()
            if fixed then return end
            UI.ToggleRosterColumn(key)
            UI.SaveSettings()
            UI.Refresh()
            UI.RefreshSettings()
        end)
        UI.AddCheckbox(button)
        button:EnableMouseWheel(true)
        button:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(menuScroll, delta) end)
        if fixed then
            button:Disable()
            UI.Paint(button.text, MUTED)
        end
        menuButtons[key] = button
    end
    NewMenuButton("character", Text("characterAlwaysShown"), true)
    for _, column in ipairs(UI.COLUMNS) do NewMenuButton(column.key, UI.ColumnLabel(column.key), false) end
    local function RefreshColumnMenu()
        local ordered = UI.OrderedRosterColumns()
        table.insert(ordered, 1, { key = "character", title = Text("characterAlwaysShown") })
        for position, column in ipairs(ordered) do
            local button = menuButtons[column.key]
            local y = (position - 1) * menuRowHeight
            menuPositions[column.key] = y
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", 0, -y)
            button.text:SetText(UI.ColumnLabel(column.key))
            UI.SetCheckbox(button, column.key == "character" or UI.RosterColumnIndex(column.key) ~= nil)
        end
        RefreshMenuHitRects()
    end
    local function ShowColumnMenu()
        StopDrag(false)
        if page.viewMenu then page.viewMenu:Hide() end
        local viewport = math.max(menuRowSize, math.min(300, UIParent:GetHeight() - 48))
        local contentHeight = (1 + #UI.COLUMNS) * menuRowHeight - (menuRowHeight - menuRowSize)
        menu:SetHeight(viewport + 38)
        menuScroll:SetHeight(viewport)
        menuList:SetHeight(math.max(viewport, contentHeight))
        menuScroll:SetVerticalScroll(0)
        _G[menuScroll:GetName() .. "ScrollBar"]:SetValue(0)
        UI.ClampScroll(menuScroll, contentHeight, viewport)
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        local left = math.max(0, math.min(x / scale, UIParent:GetWidth() - menu:GetWidth()))
        local top = math.max(menu:GetHeight(), math.min(y / scale, UIParent:GetHeight()))
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        RefreshColumnMenu()
        GameTooltip:Hide()
        dismiss:Show()
        dismiss:EnableKeyboard(true)
    end
    page.columnMenu, page.columnMenuDismiss = menu, dismiss
    page.columnMenuScroll, page.columnMenuButtons = menuScroll, menuButtons

    -- Saved Roster views. Views are local layouts: they store columns, widths
    -- and sorting, not character or account data. Switching a view only
    -- changes the Roster's display setup.
    local viewMenu = UI.Surface(dismiss, 0, 0, 220, 340)
    viewMenu:EnableMouse(true)
    viewMenu:SetFrameLevel(dismiss:GetFrameLevel() + 1)
    local viewScroll, viewList = UI.Scroll(viewMenu, "AshoholicRosterViewMenuScroll", 8, 8, 204, 324)
    viewScroll:EnableMouseWheel(true)
    viewScroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local viewButtons, viewPositions = {}, {}
    local viewRowHeight = 30
    local function RefreshViewHitRects()
        local top = viewScroll:GetVerticalScroll()
        for key, button in pairs(viewButtons) do
            UI.ClipScrollMouse(button, viewPositions[key] or 0, 26, top, top + viewScroll:GetHeight())
        end
    end
    viewScroll:HookScript("OnVerticalScroll", RefreshViewHitRects)
    for index = 1, 58 do
        local button = UI.Button(viewList, "", 0, 0, viewScroll:GetWidth(), 26, nil)
        viewButtons[index] = button
        viewButtons[index]:EnableMouseWheel(true)
        viewButtons[index]:SetScript("OnMouseWheel", function(_, delta)
            UI.ScrollBy(viewScroll, delta)
        end)
    end

    local function TrimViewName(name)
        if type(name) ~= "string" then return nil end
        name = name:gsub("^%s+", ""):gsub("%s+$", "")
        if name == "" or #name > 32 or string.find(name, "[%c|]") then return nil end
        return name
    end

    local function ApplyViewName(name)
        state.rosterView = name
        viewButton.text:SetText(name)
        UI.SaveSettings()
        UI.Refresh()
        UI.RefreshSettings()
    end

    local function SwitchBuiltin(view)
        UI.SetColumnOrder(view.columns)
        wipe(state.columnWidths)
        wipe(state.rosterSort)
        state.rosterOffset = 0
        ApplyViewName(view.name)
    end

    local function SwitchCustom(name)
        local view = state.rosterViews[name]
        if UI.ApplyRosterView(view) then
            ApplyViewName(name)
        end
    end

    local function SaveView(name)
        name = TrimViewName(name)
        if not name then return end
        local function Commit()
            state.rosterViews[name] = UI.CaptureRosterView()
            ApplyViewName(name)
            dismiss:Hide()
        end
        if state.rosterViews[name] then
            UI.Dialog(Text("rosterViewReplaceTitle"),
                Text("rosterViewReplacePrompt", { name = name }), {
                    primary = Text("replace"),
                    onAccept = Commit,
                })
        else
            local count = 0
            for _ in pairs(state.rosterViews) do count = count + 1 end
            if count >= 50 then
                UI.Dialog(Text("rosterViewSave"), Text("rosterViewTooMany"))
            else
                Commit()
            end
        end
    end

    local function RenameView(name)
        if not state.rosterViews[name] then return end
        UI.Dialog(Text("rosterViewRenameTitle"),
            Text("rosterViewRenamePrompt", { name = name }), {
                box = name,
                singleLine = true,
                primary = Text("rename"),
                validate = function(value)
                    value = TrimViewName(value)
                    if not value then return Text("rosterViewNameInvalid") end
                    if UI.FindBuiltinRosterView(value) then return Text("rosterViewBuiltinName") end
                    if value ~= name and state.rosterViews[value] then
                        return Text("rosterViewNameTaken")
                    end
                end,
                onAccept = function(value)
                    value = TrimViewName(value)
                    if not value or value == name then return end
                    state.rosterViews[value] = state.rosterViews[name]
                    state.rosterViews[name] = nil
                    ApplyViewName(value)
                    dismiss:Hide()
                end,
            })
    end

    local function DeleteView(name)
        if not state.rosterViews[name] then return end
        UI.Dialog(Text("rosterViewDeleteTitle"),
            Text("rosterViewDeletePrompt", { name = name }), {
                primary = Text("delete"),
                onAccept = function()
                    state.rosterViews[name] = nil
                    if state.rosterView == name then state.rosterView = "Overview" end
                    ApplyViewName(state.rosterView)
                    dismiss:Hide()
                end,
            })
    end

    local function RefreshViewMenu()
        local rows = {}
        for _, view in ipairs(UI.BUILTIN_ROSTER_VIEWS) do
            rows[#rows + 1] = { label = view.name, action = function() SwitchBuiltin(view) end }
        end
        local names = {}
        for name in pairs(state.rosterViews) do names[#names + 1] = name end
        table.sort(names)
        for _, name in ipairs(names) do
            rows[#rows + 1] = { label = name, action = function() SwitchCustom(name) end }
        end
        rows[#rows + 1] = { label = Text("rosterViewSave"), action = function()
            UI.Dialog(Text("rosterViewSave"), Text("rosterViewNamePrompt"), {
                box = "",
                singleLine = true,
                primary = Text("save"),
                validate = function(value)
                    value = TrimViewName(value)
                    if not value then return Text("rosterViewNameInvalid") end
                    if UI.FindBuiltinRosterView(value) then return Text("rosterViewBuiltinName") end
                end,
                onAccept = SaveView,
            })
        end }
        if state.rosterViews[state.rosterView] then
            rows[#rows + 1] = { label = Text("rosterViewRename"), action = function()
                RenameView(state.rosterView)
            end }
            rows[#rows + 1] = { label = Text("rosterViewDelete"), action = function()
                DeleteView(state.rosterView)
            end }
        end

        local contentHeight = #rows * viewRowHeight
        viewList:SetHeight(math.max(viewScroll:GetHeight(), contentHeight))
        viewScroll:SetVerticalScroll(0)
        local viewScrollBar = _G[viewScroll:GetName() .. "ScrollBar"]
        if viewScrollBar then viewScrollBar:SetValue(0) end
        UI.ClampScroll(viewScroll, contentHeight, viewScroll:GetHeight())
        for index, button in ipairs(viewButtons) do
            local row = rows[index]
            local y = (index - 1) * viewRowHeight
            viewPositions[index] = y
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", 0, -y)
            if row then
                button.text:SetText(row.label)
                button:SetScript("OnClick", function()
                    if row.action then row.action() end
                end)
                if row.label == state.rosterView then
                    UI.Paint(button.text, GOLD)
                else
                    UI.Paint(button.text, state and STYLE.buttonText or UI.TEXT)
                end
                button:Show()
            else
                button:Hide()
            end
        end
        RefreshViewHitRects()
    end

    local function ShowViewMenu()
        StopDrag(false)
        menu:Hide()
        RefreshViewMenu()
        dismiss:Show()
        dismiss:EnableKeyboard(true)
        local left = math.max(0, math.min(viewButton:GetLeft() or 0,
            UIParent:GetWidth() - viewMenu:GetWidth()))
        local top = math.max(viewMenu:GetHeight(),
            math.min((viewButton:GetBottom() or UIParent:GetHeight()) - 4,
                UIParent:GetHeight()))
        viewMenu:ClearAllPoints()
        viewMenu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
    page.viewMenu = viewMenu
    page.ShowViewMenu = ShowViewMenu

    -- An invisible font string used only to measure text widths.
    local measure = page:CreateFontString(nil, "OVERLAY")
    measure:Hide()
    local function MeasureText(text)
        measure:SetText(text)
        return math.ceil(measure:GetStringWidth()) + 22
    end

    -- Measuring every value is the slowest part of a refresh, so each
    -- column's minimum width is cached until the data, the fonts or the
    -- class-icon setting change.
    local minimums, minimumSignature = {}, nil
    local function ColumnMinimum(key, title)
        local signature = UI.model.stamp .. "/" .. (UI.measureStamp or 0) .. "/"
            .. tostring(state.classIcons) .. "/" .. tostring(state.classIconSize)
        if signature ~= minimumSignature then
            wipe(minimums)
            minimumSignature = signature
        end
        local minimum = minimums[key]
        if not minimum then
            UI.ApplyFont(measure, "header", 10)
            minimum = MeasureText(title .. " v2")
            UI.ApplyFont(measure, "character", 11)
            for _, character in ipairs(UI.model.characters) do
                local text = key == "character" and UI.ClassName(character) or character.values[key]
                local width = MeasureText(text)
                if key == "note" then width = math.min(width, 200) end
                minimum = math.max(minimum, width)
            end
            if key == "seen" then minimum = minimum + 14 end
            minimums[key] = minimum
        end
        return minimum
    end

    local function HeaderClick(header, button)
        if button == "RightButton" then
            ShowColumnMenu()
            return
        end
        if header.suppressClick then
            header.suppressClick = nil
            return
        end
        CycleSort(header.columnKey)
        page.Refresh()
    end

    -- Column resizing: while the left button is held, OnUpdate follows the
    -- cursor. The script is removed again on release or when hidden, so no
    -- per-frame work remains afterwards.
    local function ResizeUpdate(grip)
        -- A scrolled-out grip may no longer receive its mouse-up event.
        if not IsMouseButtonDown("LeftButton") then
            grip:SetScript("OnUpdate", nil)
            return
        end
        local cursor = GetCursorPosition() / grip:GetEffectiveScale()
        local width = math.floor(grip.startWidth + cursor - grip.startX + 0.5)
        width = math.min(MAX_COLUMN_WIDTH, math.max(grip.minimum, width))
        if width ~= state.columnWidths[grip.key] then
            state.columnWidths[grip.key] = width
            page.Refresh()
        end
    end
    local function StopResize(grip)
        grip:SetScript("OnUpdate", nil)
    end
    local function PaintColumnGrip(grip)
        grip.line:SetVertexColor(unpack(grip.hovered and GOLD or MUTED))
        grip.line:SetWidth(grip.hovered and 2 or 1)
    end
    local function GripDown(grip, button)
        if button == "RightButton" then
            StopResize(grip)
            state.columnWidths[grip.key] = nil
            page.Refresh()
        elseif button == "LeftButton" then
            grip.startX = GetCursorPosition() / grip:GetEffectiveScale()
            grip.startWidth = grip.width
            grip:SetScript("OnUpdate", ResizeUpdate)
        end
    end

    page.headers, page.headerButtons, page.grips = {}, {}, {}
    for index = 1, CELL_COUNT do
        local headerIndex = index
        local header = CreateFrame("Button", nil, headerBody)
        header:SetHeight(23)
        header:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        header:SetScript("OnClick", HeaderClick)
        if index > 1 then
            header:SetScript("OnMouseDown", function(self, button)
                if button ~= "LeftButton" or not self.columnKey then return end
                StopDrag(false)
                self.suppressClick = nil
                local x, y = GetCursorPosition()
                local scale = headerScroll:GetEffectiveScale()
                drag = { header = self, label = page.headers[headerIndex], key = self.columnKey,
                    startX = x / scale, startY = y / scale }
                dragWatch:SetScript("OnUpdate", DragWatchUpdate)
            end)
            header:SetScript("OnMouseUp", function(_, button)
                if button == "LeftButton" and drag then
                    UpdateDrag(0)
                    StopDrag(true)
                end
            end)
        end
        UI.Tip(header, Text("sortColumn"), Text("rosterSortTip")
            .. (index > 1 and " " .. Text("rosterMoveColumnTip") or ""))
        page.headerButtons[index] = header

        local label = UI.Label(headerBody, "", 0, 4, 100, 10, STYLE.headerText, "header")
        label:SetHeight(16)
        UI.NoWrap(label)
        page.headers[index] = label

        local grip = CreateFrame("Button", nil, headerBody)
        grip:SetFrameLevel(header:GetFrameLevel() + 1)
        grip:SetSize(8, 23)
        grip.line = grip:CreateTexture(nil, "OVERLAY")
        grip.line:SetTexture(UI.WHITE)
        grip.line:SetSize(1, 16)
        grip.line:SetPoint("CENTER")
        PaintColumnGrip(grip)
        UI.Tip(grip, Text("resizeColumn"), Text("rosterResizeTip"))
        grip:HookScript("OnEnter", function(self)
            self.hovered = true
            PaintColumnGrip(self)
        end)
        grip:HookScript("OnLeave", function(self)
            self.hovered = false
            PaintColumnGrip(self)
        end)
        grip:SetScript("OnMouseDown", GripDown)
        grip:SetScript("OnMouseUp", StopResize)
        grip:SetScript("OnHide", function(self)
            StopResize(self)
            self.hovered = false
            PaintColumnGrip(self)
        end)
        page.grips[index] = grip
    end

    -- ScrollFrame clips drawing, but 3.3.5 can still send mouse input to
    -- child buttons outside the visible viewport.
    local function UpdateHeaderHitRects()
        local visibleLeft = state.rosterOffset
        local visibleRight = visibleLeft + headerScroll:GetWidth()
        local function Clip(widget, x, width)
            local left, right = math.max(x, visibleLeft), math.min(x + width, visibleRight)
            if right <= left then
                widget:EnableMouse(false)
                widget:SetHitRectInsets(0, 0, 0, 0)
            else
                widget:SetHitRectInsets(left - x, x + width - right, 0, 0)
                widget:EnableMouse(true)
            end
        end
        for index, cell in ipairs(layout) do
            if cell.used then
                Clip(page.headerButtons[index], cell.x, cell.width - 4)
                Clip(page.grips[index], cell.x + cell.width - 4, 8)
            end
        end
    end

    local scroll, body = UI.Scroll(page, "AshoholicLiveRosterScroll", 0, 84, 716, NORMAL_VIEWPORT)
    local scrollBar = _G[scroll:GetName() .. "ScrollBar"]

    -- Horizontal scroll bar, shown only when the columns are wider than the list.
    hbar = CreateFrame("Slider", nil, page)
    page.horizontalBar = hbar
    hbar:SetPoint("TOPLEFT", 0, -(84 + NORMAL_VIEWPORT + 4))
    hbar:SetSize(690, 10)
    hbar:SetOrientation("HORIZONTAL")
    hbar:SetBackdrop(UI.Backdrop(1))
    hbar:SetBackdropColor(unpack(BUTTON_BG))
    hbar:SetBackdropBorderColor(unpack(BORDER))
    hbar:SetThumbTexture(UI.WHITE)
    hbar:GetThumbTexture():SetSize(70, 10)
    hbar:GetThumbTexture():SetVertexColor(unpack(GOLD))
    hbar:SetValueStep(1)
    hbar:SetMinMaxValues(0, 0)
    hbar:SetValue(0)
    hbar:SetScript("OnValueChanged", function(_, value)
        state.rosterOffset = value
        headerScroll:SetHorizontalScroll(value)
        scroll:SetHorizontalScroll(value)
        UpdateHeaderHitRects()
    end)

    -- Mouse wheel scrolls rows; Shift + wheel scrolls the columns sideways.
    local function Wheel(_, delta)
        if IsShiftKeyDown() then
            local minimum, maximum = hbar:GetMinMaxValues()
            hbar:SetValue(math.max(minimum, math.min(maximum, hbar:GetValue() - delta * 40)))
        else
            UI.ScrollBy(scroll, delta)
        end
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", Wheel)
    headerScroll:EnableMouseWheel(true)
    headerScroll:SetScript("OnMouseWheel", Wheel)

    -- Pools. row.character and label.account point at the view each pooled
    -- frame currently shows; the click handlers read them.
    page.rows, page.accountLabels = {}, {}

    local function RowClick(row)
        if row.character then
            state.selectedKey = row.character.key
            UI.Refresh()
        end
    end
    local function RowSwap(button)
        Swap(button:GetParent().character)
    end
    local function NewRow()
        local row = UI.Button(body, "", 0, 0, 690, 44, RowClick)
        row.cells = {}
        for index = 1, CELL_COUNT do
            local cell = UI.Label(row, "", 0, 8, 85, 11, STYLE.rowText, "character")
            cell:SetHeight(14)
            cell:SetJustifyV("MIDDLE")
            UI.NoWrap(cell)
            row.cells[index] = cell
        end
        row.nameHit = CreateFrame("Button", nil, row)
        row.nameHit:SetScript("OnClick", function() RowClick(row) end)
        UI.TipProvider(row.nameHit, function() RowTip(row) end, "ANCHOR_BOTTOM")
        row.seenAlert = UI.Label(row, "*", 0, 0, 12, 11, GOLD, "character")
        row.seenHit = CreateFrame("Button", nil, row)
        row.seenHit:SetScript("OnClick", function() RowClick(row) end)
        UI.TipProvider(row.seenHit, function()
            local character = row.character
            if not character then return end
            UI.TipTitle(character.name .. " / " .. Text("savedInformation"))
            UI.TipLine(Text("lastSeen"), character.seen)
            UI.TipLine(Text("staleCharacterInformation"))
        end, "ANCHOR_BOTTOM")
        row.noteHit = CreateFrame("Button", nil, row)
        row.noteHit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.noteHit:SetScript("OnClick", function(_, button)
            if button == "RightButton" then
                local character = row.character
                if character and UI.EditCharacterNote then
                    UI.EditCharacterNote(character.account, character)
                end
            else
                RowClick(row)
            end
        end)
        UI.TipProvider(row.noteHit, function()
            local character = row.character
            if not character then return end
            UI.TipTitle(Text("characterNote"))
            UI.TipLine(Text("rightClickEditNote"), nil, MUTED)
            if not character.account.isCurrent then
                UI.TipLine(Text("foreignNotesReadOnly"), nil, MUTED)
            end
        end)
        row.swap = UI.Button(row, Text("swap"), 620, 5, 60, 24, RowSwap)
        UI.Tip(row.swap, Text("swapCharacter"), Text("swapCharacterTip"))
        return row
    end

    local function AccountClick(label)
        if label.account then
            UI.SetAccountCollapsed(label.account, not label.account.collapsed)
            UI.Refresh()
        end
    end
    local function NewAccountLabel()
        local label = UI.Button(body, "", 0, 0, 690, 25, AccountClick)
        -- Account names use the "account" font role instead of the button role.
        UI.labels[label.text].role = "account"
        UI.ApplyFont(label.text, "account", 11)
        label.synced = UI.Label(label, "", 0, 0, 180, 10, MUTED)
        label.synced:ClearAllPoints()
        label.synced:SetPoint("RIGHT", -10, 0)
        label.synced:SetJustifyH("RIGHT")
        UI.NoWrap(label.synced)
        return label
    end

    local function RefreshRowHitRects()
        local top = scroll:GetVerticalScroll()
        local bottom = top + scroll:GetHeight()
        for _, label in ipairs(page.accountLabels) do
            if label:IsShown() then
                UI.ClipScrollMouse(label, label.scrollTop, label:GetHeight(), top, bottom)
            end
        end
        for _, row in ipairs(page.rows) do
            if row:IsShown() then
                UI.ClipScrollMouse(row, row.scrollTop, row:GetHeight(), top, bottom)
                UI.ClipScrollMouse(row.nameHit, row.cellTop, row.cellHeight, top, bottom)
                UI.ClipScrollMouse(row.seenHit, row.cellTop, row.cellHeight, top, bottom)
                UI.ClipScrollMouse(row.noteHit, row.cellTop, row.cellHeight, top, bottom)
                UI.ClipScrollMouse(row.swap, row.scrollTop + 5, 24, top, bottom)
            end
        end
    end
    scroll:HookScript("OnVerticalScroll", RefreshRowHitRects)

    -- Shown when there is nothing to list.
    page.empty = UI.Label(body, "", 12, 0, 660, 11, MUTED)

    -- The detail panel for the selected character.
    local detail = UI.Surface(page, WINDOW_WIDTH - 380, 56, 332, PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM - 56)
    detail.title = UI.Label(detail, "", 16, 16, 300, 17)
    detail.location = UI.Label(detail, "", 16, 42, 300, 11, MUTED)
    UI.Label(detail, Text("parkedRun"), 16, 75, 300, 10, GOLD)
    detail.values, detail.tips = {}, {}
    for index, title in ipairs(DETAIL_TITLES) do
        detail.values[index] = UI.DetailLine(detail, Text(title), "", 101 + (index - 1) * 28)
        -- An invisible frame over the line shows when the value was observed.
        local tip = CreateFrame("Frame", nil, detail)
        tip:SetPoint("TOPLEFT", 16, -(98 + (index - 1) * 28))
        tip:SetSize(300, 24)
        tip.index = index
        UI.TipProvider(tip, DetailTip, "ANCHOR_BOTTOM")
        detail.tips[index] = tip
    end
    detail.note = UI.Label(detail, "", 16, detail:GetHeight() - 76, 300, 11, TEAL)
    detail.inventory = UI.Button(detail, Text("inventory"), 16, detail:GetHeight() - 37, 90, 25, function()
        local selected = UI.SelectedCharacter()
        if selected then UI.ToggleItemsWindow("inventory", selected.source, selected.account.id) end
    end)
    detail.equipment = UI.Button(detail, Text("equipment"), 112, detail:GetHeight() - 37, 90, 25, function()
        local selected = UI.SelectedCharacter()
        if selected then UI.ToggleItemsWindow("equipment", selected.source, selected.account.id) end
    end)
    detail.swap = UI.Button(detail, Text("swap"), 208, detail:GetHeight() - 37, 108, 25, function()
        Swap(UI.SelectedCharacter())
    end)

    local function PositionCell(fontString, cell, y, offset, widthReduction)
        fontString:ClearAllPoints()
        fontString:SetPoint("TOPLEFT", cell.x + 10 - (offset or 0), -y)
        fontString:SetWidth(cell.width - 16 - (widthReduction or 0))
    end

    ---------------------------------------------------------------------------
    -- Refresh: redraw everything from UI.model. Called when the tab is shown,
    -- after data changes, sorting, resizing and selection.
    ---------------------------------------------------------------------------
    page.Refresh = function()
        -- A nested redraw must not overwrite the character list this redraw is iterating.
        viewButton.text:SetText(state.rosterView or "Overview")
        local sorted = {}
        if dismiss:IsShown() then RefreshColumnMenu() end
        local model = UI.model
        local focus = state.rosterFocus
        local viewport = page:GetHeight() + UI.PAGE_CONTENT_BOTTOM - 84
        local windowWidth = page:GetWidth() + 48
        local density = focus and "compact" or state.density
        -- Row height follows the density, unless Customize Layout set one.
        -- It always leaves room for the character font.
        local rowHeight = focus and 30 or state.rowHeight
            or (density == "compact" and 30 or (density == "spacious" and 54 or 44))
        local _, characterSize = UI.FontFor("character", 11)
        local _, accountSize = UI.FontFor("account", 11)
        local iconHeight = state.classIcons and state.classIconSize or 0
        local cellHeight = math.max(characterSize + 3, iconHeight)
        rowHeight = math.max(rowHeight, cellHeight + 8, 28)
        local cellY = (rowHeight - cellHeight) / 2
        local indent = state.indentRoster and ROW_INDENT or 0

        -- Count visible rows to decide whether the full-width list needs a scrollbar.
        local contentHeight = 0
        for _, account in ipairs(model.accounts) do
            if account.visible then
                contentHeight = contentHeight + 28
                if not account.collapsed then
                    contentHeight = contentHeight + #account.characters * (rowHeight + state.rowGap)
                end
            end
        end
        scroll:SetHeight(viewport)
        hbar:ClearAllPoints()
        hbar:SetPoint("TOPLEFT", 0, -(84 + viewport + 4))
        local selected = UI.SelectedCharacter()
        local width = state.detail and windowWidth - 380 - 12 or page:GetWidth()
        -- Keep the detail panel clear even if the client shows its scrollbar
        -- while recalculating the scroll range.
        if state.detail or contentHeight > viewport then
            width = width - 6 - scrollBar:GetWidth()
        end
        scroll:SetWidth(width)
        headerScroll:SetWidth(width)
        hbar:SetWidth(width)
        detail:ClearAllPoints()
        detail:SetPoint("TOPLEFT", windowWidth - 380, -56)
        detail:SetHeight(page:GetHeight() + UI.PAGE_CONTENT_BOTTOM - 56)
        detail.note:ClearAllPoints()
        detail.note:SetPoint("BOTTOMLEFT", 16, 65)
        detail.inventory:ClearAllPoints()
        detail.equipment:ClearAllPoints()
        detail.swap:ClearAllPoints()
        detail.inventory:SetPoint("BOTTOMLEFT", 16, 12)
        detail.equipment:SetPoint("BOTTOMLEFT", 112, 12)
        detail.swap:SetPoint("BOTTOMLEFT", 208, 12)
        UI.SetVisible(detail, state.detail and selected ~= nil)
        UI.SetVisible(detail.inventory, selected ~= nil)
        UI.SetVisible(detail.equipment, selected ~= nil)
        UI.SetVisible(detail.swap,
            state.showSwap and selected ~= nil and selected.account.isCurrent and not selected.isPlayer)

        -- Column positions: the character name first, then the chosen columns.
        local contentWidth = 0
        for index = 1, CELL_COUNT do
            local cell = layout[index]
            local key = index == 1 and "character" or UI.columnOrder[index - 1]
            cell.used = key ~= nil
            if key then
                local title = index == 1 and Text("columnCharacter") or UI.ColumnLabel(key)
                local displayTitle = title
                for priority, sort in ipairs(state.rosterSort) do
                    if sort.key == key then
                        displayTitle = title .. (sort.ascending and " ^" or " v") .. priority
                    end
                end
                local minimum = ColumnMinimum(key, title)
                -- The name moves with the indented row, so reserve that space
                -- inside its column rather than clipping a previously fitting name.
                if index == 1 and state.indentRoster then
                    minimum = minimum + ROW_INDENT
                end
                cell.key, cell.x, cell.minimum, cell.title = key, contentWidth, minimum, displayTitle
                cell.width = math.max(minimum, state.columnWidths[key] or (index == 1 and 150 or 85))
                contentWidth = contentWidth + cell.width
            end
        end
        contentWidth = math.max(width, contentWidth + (state.showSwap and 76 or 0))
        body:SetWidth(contentWidth)
        headerBody:SetWidth(contentWidth)

        local maximum = math.max(0, contentWidth - width)
        state.rosterOffset = math.min(state.rosterOffset, maximum)
        hbar:SetMinMaxValues(0, maximum)
        hbar:SetValue(state.rosterOffset)
        headerScroll:SetHorizontalScroll(state.rosterOffset)
        scroll:SetHorizontalScroll(state.rosterOffset)
        hbar:SetBackdropColor(unpack(BUTTON_BG))
        hbar:SetBackdropBorderColor(unpack(BORDER))
        hbar:GetThumbTexture():SetVertexColor(unpack(GOLD))
        UI.SetVisible(hbar, maximum > 0)

        for index = 1, CELL_COUNT do
            local cell = layout[index]
            local label, header, grip = page.headers[index], page.headerButtons[index], page.grips[index]
            UI.SetVisible(label, cell.used)
            UI.SetVisible(header, cell.used)
            UI.SetVisible(grip, cell.used)
            if cell.used then
                PositionCell(label, cell, 4)
                label:SetText(cell.title)
                header.columnKey = cell.key
                header:ClearAllPoints()
                header:SetPoint("TOPLEFT", cell.x, 0)
                header:SetWidth(cell.width - 4)
                grip.key, grip.minimum, grip.width = cell.key, cell.minimum, cell.width
                grip:ClearAllPoints()
                grip:SetPoint("TOPLEFT", cell.x + cell.width - 4, 0)
                PaintColumnGrip(grip)
            end
        end
        UpdateHeaderHitRects()

        local y, rowCount, labelCount, selectedY, selectedAccountY = 0, 0, 0, nil, nil
        local hasCharacters = false
        for _, account in ipairs(model.accounts) do
            if account.visible then
                hasCharacters = hasCharacters or #account.characters > 0
                labelCount = labelCount + 1
                local label = page.accountLabels[labelCount] or NewAccountLabel()
                page.accountLabels[labelCount] = label
                label.account = account
                label.scrollTop = y
                label:ClearAllPoints()
                label:SetPoint("TOPLEFT", 0, -y)
                label:SetWidth(contentWidth)
                label.text:SetWidth(contentWidth - (account.isCurrent and 18 or 195))
                label.text:SetHeight(accountSize + 3)
                label.text:SetText((account.collapsed and "+ " or "- ") .. account.name)
                label.synced:SetText(account.isCurrent and "" or (Text("lastSynced") .. ": "
                    .. (account.lastSyncedAt and UI.FormatLastSeen(account.lastSyncedAt) or Text("notRecorded"))))
                label:SetBackdropColor(unpack(STYLE.rowAccount))
                UI.Paint(label.text, account.color or STYLE.accountText)
                UI.SetVisible(label.synced, not account.isCurrent)
                label:Show()
                local accountY = y
                y = y + 28

                if not account.collapsed then
                    wipe(sorted)
                    for index, character in ipairs(account.characters) do
                        character.order = index
                        sorted[index] = character
                    end
                    table.sort(sorted, CompareCharacters)
                    for position, character in ipairs(sorted) do
                        rowCount = rowCount + 1
                        local row = page.rows[rowCount] or NewRow()
                        page.rows[rowCount] = row
                        row.character = character
                        row.scrollTop = y
                        row.cellTop, row.cellHeight = y + cellY, cellHeight
                        row:SetWidth(contentWidth - indent)
                        row:SetHeight(rowHeight)
                        row:ClearAllPoints()
                        row:SetPoint("TOPLEFT", indent, -y)
                        row.swap:ClearAllPoints()
                        row.swap:SetPoint("RIGHT", -8, 0)
                        -- Rows are pooled, so update visibility for every account.
                        UI.SetVisible(row.swap, state.showSwap and account.isCurrent and not character.isPlayer)
                        row:SetBackdropColor(unpack(position % 2 == 1 and STYLE.rowOdd or STYLE.rowEven))
                        row:GetHighlightTexture():SetVertexColor(unpack(STYLE.rowHover))
                        row:SetBackdropBorderColor(unpack(character == selected and STYLE.selectedBorder or BORDER))
                        if character == selected then
                            selectedY = y
                            selectedAccountY = accountY
                        end
                        row.noteHit:Hide()
                        row.seenAlert:Hide()
                        row.seenHit:Hide()
                        for index, cellLabel in ipairs(row.cells) do
                            local cell = layout[index]
                            UI.SetVisible(cellLabel, cell.used)
                            if cell.used then
                                PositionCell(cellLabel, cell, cellY, index == 1 and 0 or indent,
                                    index == 1 and indent or 0)
                                cellLabel:SetHeight(cellHeight)
                                cellLabel:SetText(index == 1 and UI.ClassName(character) or character.values[cell.key])
                                if cell.key == "seen" and state.alerts.stale and character.stale then
                                    -- Reserve the marker inside this column, including in compact rows.
                                    PositionCell(row.seenAlert, cell, cellY, indent)
                                    row.seenAlert:SetWidth(12)
                                    row.seenAlert:SetHeight(cellHeight)
                                    row.seenAlert:SetJustifyV("MIDDLE")
                                    row.seenAlert:Show()
                                    PositionCell(cellLabel, cell, cellY, indent - 14, 14)
                                    row.seenHit:ClearAllPoints()
                                    row.seenHit:SetPoint("TOPLEFT", cell.x + 10 - indent, -cellY)
                                    row.seenHit:SetSize(cell.width - 16, cellHeight)
                                    row.seenHit:Show()
                                    UI.RefreshTip(row.seenHit)
                                end
                            end
                            if index == 1 then
                                row.nameHit:ClearAllPoints()
                                row.nameHit:SetPoint("TOPLEFT", cell.x + 10, -cellY)
                                row.nameHit:SetSize(math.min(cell.width - 16 - indent, cellLabel:GetStringWidth()),
                                    cellLabel:GetHeight())
                                UI.RefreshTip(row.nameHit)
                            end
                            if cell.used and cell.key == "note" then
                                row.noteHit:ClearAllPoints()
                                row.noteHit:SetPoint("TOPLEFT", cell.x + 10 - indent, -cellY)
                                row.noteHit:SetSize(cell.width - 16, cellLabel:GetHeight())
                                row.noteHit:Show()
                                UI.RefreshTip(row.noteHit)
                            end
                        end
                        row:Show()
                        y = y + rowHeight + state.rowGap
                    end
                end
            end
        end

        -- Hide pooled frames that are not needed this time.
        for index = rowCount + 1, #page.rows do
            page.rows[index]:Hide()
            page.rows[index].character = nil
        end
        for index = labelCount + 1, #page.accountLabels do
            page.accountLabels[index]:Hide()
            page.accountLabels[index].account = nil
        end

        if labelCount == 0 then
            page.empty:SetText(Text("noVisibleAccountsChooseFilter"))
        elseif not hasCharacters then
            page.empty:SetText(Text("noSavedCharactersRoster"))
        else
            page.empty:SetText("")
        end
        page.empty:ClearAllPoints()
        page.empty:SetPoint("TOPLEFT", 12, -(y + 8))

        body:SetHeight(math.max(viewport, y))
        scroll:UpdateScrollChildRect()
        scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), math.max(0, y - viewport)))
        -- Once per session, scroll the player's own row into view.
        if not page.scrolledToPlayer and selected and selected.isPlayer and selectedY then
            local offset = scroll:GetVerticalScroll()
            local bottom = selectedY + rowHeight
            -- Leave an already-visible player alone, including the account
            -- header above it. Otherwise move only far enough to reveal it.
            if selectedY < offset then
                local top = bottom - selectedAccountY <= viewport and selectedAccountY or selectedY
                scroll:SetVerticalScroll(math.min(top, math.max(0, y - viewport)))
            elseif bottom > offset + viewport then
                scroll:SetVerticalScroll(math.min(bottom - viewport, math.max(0, y - viewport)))
            end
            page.scrolledToPlayer = true
        end

        if selected then
            detail.title:SetText(UI.ClassName(selected))
            detail.location:SetText(selected.location .. "  /  " .. selected.seen)
            for index, valueLabel in ipairs(detail.values) do
                valueLabel:SetText(selected.detail[index])
                detail.tips[index].character = selected
                UI.RefreshTip(detail.tips[index])
            end
            detail.note:SetText(selected.action)
        end
        RefreshRowHitRects()
    end

    return page
end

UI.pageBuilders.Roster = BuildRoster
