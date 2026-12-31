-- Live dashboard chrome, account filter and currency cards.
-- Pages and their rows are created once and reused; snapshots come from UI.model.
local addonName = ...
local addon = _G[addonName]
local Text = addon.Locale.Text
local UI, Data = addon.UI, addon.Data
local state = UI.state
local GOLD, MUTED, TEAL, STYLE = UI.GOLD, UI.MUTED, UI.TEAL, UI.STYLE
local WIDTH = UI.WINDOW_WIDTH
local frame, accountMenu, accountButton, maximizeButton, title, sidebar, collapseButton
local settingsButton, closeButton, focusButton
local windowBuilt, FitWindow, StopSizing, LayoutWindow
local pages, tabs, cards, checks = {}, {}, {}, {}
local FOCUS_KEYS = {
    Roster = "rosterFocus", Raids = "raidsFocus", Activities = "activitiesFocus",
    Progression = "progressionFocus", Trials = "trialsFocus", Items = "itemsFocus",
}

local SIDEBAR_EXPANDED, SIDEBAR_COLLAPSED = 188, 62
local BADGE_STRIPS = 18
local TAB_ICONS = {
    Roster = "INV_Misc_GroupLooking",
    Raids = "INV_Sword_48",
    Activities = "INV_Misc_Note_01",
    Progression = "Spell_Holy_SealOfMight",
    Trials = "Achievement_Reputation_ArgentChampion",
    Items = "INV_Misc_Bag_08",
}

local DEFINITIONS = {
    { title = "cardAsh", field = "ash", runField = "runAsh", runLabel = "runAsh", icon = "inv_soulash" },
    { title = "cardShards", field = "shard", runField = "runShards", runLabel = "runShards",
        icon = "inv_10_jewelcrafting3_soulcage_frost" },
    { title = "cardEssence", field = "essence", icon = "inv_misc_supersoulash" },
    { title = "cardArtisan", field = "artisan", icon = "ability_argus_soulbombdebufflarge" },
    { title = "cardGold", icon = "INV_Misc_Coin_02" },
}

-- A small rounded badge made from white texture strips: no extra artwork or
-- companion addon is needed, and wider counts keep rounded ends.
local function CreateBadge(tab)
    local badge = CreateFrame("Frame", nil, tab)
    badge:SetFrameLevel(tab:GetFrameLevel() + 1)
    badge.strips, badge.edges = {}, {}
    for index = 1, BADGE_STRIPS do
        local strip = badge:CreateTexture(nil, "BACKGROUND")
        strip:SetTexture(UI.WHITE)
        strip:SetVertexColor(unpack(STYLE.alertBadge))
        badge.strips[index] = strip
        badge.edges[index] = { badge:CreateTexture(nil, "BACKGROUND"), badge:CreateTexture(nil, "BACKGROUND") }
        for _, edge in ipairs(badge.edges[index]) do edge:SetTexture(UI.WHITE) end
    end
    badge.text = UI.Label(badge, "", 0, 0, 18, 10, STYLE.alertBadgeText)
    badge.text:ClearAllPoints()
    badge.text:SetAllPoints(badge)
    badge.text:SetJustifyH("CENTER")
    badge.text:SetJustifyV("MIDDLE")
    UI.NoWrap(badge.text)
    badge:Hide()
    return badge
end

local function LayoutBadge(badge, count, collapsed)
    badge.text:SetText(count > 0 and tostring(count) or "")
    if count <= 0 then
        badge:Hide()
        return 0
    end
    local _, fontHeight = UI.FontFor("body", 10)
    local height = math.max(18, fontHeight + 4)
    local width = math.max(height, badge.text:GetStringWidth() + 8)
    badge:SetSize(width, height)
    badge:ClearAllPoints()
    if collapsed then
        badge:SetPoint("TOPRIGHT", -8, -1)
    else
        badge:SetPoint("RIGHT", -7, 0)
    end
    local radius = height / 2
    for index, strip in ipairs(badge.strips) do
        strip:SetVertexColor(unpack(STYLE.alertBadge))
        local y = (index - 0.5) * height / BADGE_STRIPS - radius
        local stripWidth = width - height + 2 * math.sqrt(radius * radius - y * y)
        strip:ClearAllPoints()
        local left, top = (width - stripWidth) / 2, -(index - 1) * height / BADGE_STRIPS
        local edgeWidth = math.min(1, stripWidth / 2)
        strip:SetPoint("TOPLEFT", left + edgeWidth, top)
        strip:SetSize(math.max(0.01, stripWidth - edgeWidth * 2), height / BADGE_STRIPS)
        for side, edge in ipairs(badge.edges[index]) do
            edge:SetVertexColor(STYLE.alertBadge[1], STYLE.alertBadge[2], STYLE.alertBadge[3],
                (STYLE.alertBadge[4] or 1) * 0.5)
            edge:ClearAllPoints()
            edge:SetPoint("TOPLEFT", side == 1 and left or left + stripWidth - edgeWidth, top)
            edge:SetSize(edgeWidth, height / BADGE_STRIPS)
        end
    end
    badge:Show()
    return width
end

function UI.BaseScale()
    return math.max(0.1, math.min(1, (UIParent:GetWidth() - 32) / WIDTH,
        (UIParent:GetHeight() - 32) / UI.WINDOW_HEIGHT))
end

function UI.ApplyScale()
    if windowBuilt then
        FitWindow()
        UI.Refresh()
    elseif maximizeButton then maximizeButton.ApplyScale()
    elseif frame then frame:SetScale(UI.BaseScale() * state.scale) end
end

-- Nexus docking needs a free, normal-sized window before it attaches.
function UI.RestoreRosterWindow()
    if maximizeButton then
        maximizeButton.Restore()
        if windowBuilt then FitWindow(); LayoutWindow() end
    end
end

function UI.PaintWindow()
    if not frame then return end
    frame:SetBackdrop(UI.Backdrop(state.windowBorderSize))
    frame:SetBackdropColor(unpack(UI.BACKGROUND))
    frame:SetBackdropBorderColor(GOLD[1] * 0.6, GOLD[2] * 0.6, GOLD[3] * 0.6, state.mainWindowBorderOpacity)
    frame.logo:SetTexture(state.logo)
end

function UI.HideAccountMenu()
    if accountMenu then accountMenu:Hide() end
end

-- Cards use the current account; tooltips can also sum visible or all accounts.
-- Missing observations are never saved as zero. Partial tooltip totals are marked.
local function IncludeAccount(account, scope)
    return scope == "all" or (scope == "current" and account.isCurrent)
        or (scope == "visible" and account.visible)
end

local function CurrencyTotals(field, scope)
    local spendable, banked, known, missing = 0, 0, 0, 0
    for _, account in ipairs(UI.model.accounts) do
        if IncludeAccount(account, scope) then
            local balances = account.source.currencies
            local available = balances and balances[field .. "Spendable"]
            local committed = balances and balances[field .. "Banked"]
            if available ~= nil and committed ~= nil then
                known = known + 1
                spendable, banked = spendable + available, banked + committed
            else
                missing = missing + 1
            end
        end
    end
    return spendable, banked, known, missing
end

local function GoldTotals(scope)
    local pockets, warband, pocketsKnown, banksKnown, missing = 0, 0, 0, 0, 0
    for _, account in ipairs(UI.model.accounts) do
        if IncludeAccount(account, scope) then
            for _, character in ipairs(account.characters) do
                if character.source.gold ~= nil then
                    pockets, pocketsKnown = pockets + character.source.gold, pocketsKnown + 1
                else
                    missing = missing + 1
                end
            end
            local bank = account.source.warband
            if bank and bank.gold ~= nil then
                warband, banksKnown = warband + bank.gold, banksKnown + 1
            else
                missing = missing + 1
            end
        end
    end
    return pockets, warband, pocketsKnown, banksKnown, missing
end

local function FormatTotal(amount, known, missing, format)
    if known == 0 then return Text("unknown") end
    return format(amount) .. (missing > 0 and " *" or "")
end

-- Run currencies are saved per character, separately from account balances.
local function RunTotals(account, field)
    local total, known, missing = 0, 0, 0
    for _, character in ipairs(account.characters) do
        local amount = character.source[field]
        if amount ~= nil then
            total, known = total + amount, known + 1
        else
            missing = missing + 1
        end
    end
    return total, known, missing
end

local function CardTip(card)
    local definition = card.definition
    local detailed = IsShiftKeyDown()
    UI.TipTitle(Text(definition.title))
    if definition.field then
        local allSpendable, allBanked, allKnown, allMissing = CurrencyTotals(definition.field, "all")
        UI.TipLine(Text("allSpendable"), FormatTotal(allSpendable, allKnown, allMissing, UI.FormatNumber))
        UI.TipLine(Text("allBanked"), FormatTotal(allBanked, allKnown, allMissing, UI.FormatNumber))
        local _, _, _, missing = CurrencyTotals(definition.field, "visible")
        for _, account in ipairs(UI.model.accounts) do
            if account.visible then
                local balances = account.source.currencies
                local available = balances and balances[definition.field .. "Spendable"]
                local committed = balances and balances[definition.field .. "Banked"]
                UI.TipLine(account.name, available ~= nil and UI.FormatNumber(available) or Text("unknown"), GOLD)
                if available ~= nil and committed ~= nil then
                    UI.TipLine("  " .. Text("banked"), UI.FormatNumber(committed))
                    if detailed then
                        UI.TipLine("  " .. Text("balanceUpdated"), UI.FormatLastSeen(balances.updatedAt), MUTED)
                    end
                end
                if definition.runField then
                    local total, known, missingRuns = RunTotals(account, definition.runField)
                    UI.TipLine("  " .. Text(definition.runLabel), FormatTotal(total, known, missingRuns, UI.FormatNumber))
                end
            end
        end
        if detailed and missing > 0 then UI.TipLine(Text("partialBalances"), nil, MUTED) end
        if detailed and definition.runField then
            local fields = { currency = Text(definition.runLabel) }
            UI.TipLine(Text("cardIncludesRun", fields), nil, MUTED)
            UI.TipLine(Text("runObservation", fields), nil, MUTED)
        elseif detailed then
            UI.TipLine(Text("runSeparate"), nil, MUTED)
        end
    else
        local allPockets, allWarband, allPocketsKnown, allBanksKnown, allMissing = GoldTotals("all")
        UI.TipLine(Text("allTotal"), FormatTotal(allPockets + allWarband,
            allPocketsKnown + allBanksKnown, allMissing, function(value) return UI.FormatCopper(value, true) end))
        local pockets, warband, pocketsKnown, banksKnown, missing = GoldTotals("visible")
        UI.TipLine(Text("characterPockets"), pocketsKnown > 0 and UI.FormatCopper(pockets, true) or Text("unknown"))
        UI.TipLine(Text("warbandBanks"), banksKnown > 0 and UI.FormatCopper(warband, true) or Text("unknown"))
        for _, account in ipairs(UI.model.accounts) do
            if account.visible then
                local bank = account.source.warband
                UI.TipLine(Text("accountWarband", { account = account.name }),
                    bank and UI.FormatCopper(bank.gold, true) or Text("unknown"))
                if detailed and bank then UI.TipLine("  " .. Text("updated"), UI.FormatLastSeen(bank.updatedAt), MUTED) end
            end
        end
        if detailed and missing > 0 then UI.TipLine(Text("partialGold"), nil, MUTED) end
    end
    if detailed then
        UI.TipLine(Text("cardAccountScope"), nil, MUTED)
        UI.TipLine(Text("cardTotalScope"), nil, MUTED)
    else
        UI.TipLine(Text("cardHoldShift"), nil, MUTED)
    end
end

local function RefreshCards()
    for _, card in ipairs(cards) do
        local definition = card.definition
        local amount, known, missing
        if definition.field then
            local banked
            amount, banked, known, missing = CurrencyTotals(definition.field, "current")
            if definition.runField then
                for _, account in ipairs(UI.model.accounts) do
                    if IncludeAccount(account, "current") then
                        local runAmount, runKnown = RunTotals(account, definition.runField)
                        amount, known = amount + runAmount, known + runKnown
                    end
                end
            end
        else
            local pockets, warband, pocketsKnown, banksKnown
            pockets, warband, pocketsKnown, banksKnown, missing = GoldTotals("current")
            known = pocketsKnown + banksKnown
            amount = pockets + warband
        end
        local format = definition.field and function(value) return UI.FormatCurrency(value, definition.field) end
            or UI.FormatGold
        if definition.runField then
            card.value:SetText(known > 0 and format(amount) or Text("unknown"))
        else
            card.value:SetText(FormatTotal(amount, known, missing, format))
        end
        card.title:SetText(Text(definition.title))
        UI.RefreshTip(card)
    end
end

local function EscapeSetting()
    if InCombatLockdown and InCombatLockdown() then return end
    local name = "AshoholicRosterFrame"
    local entry = state.window.escClose and name or nil
    -- 3.3.5 iterates with pairs; a private key avoids shifting other frames' entries.
    if UISpecialFrames[name] ~= entry then UISpecialFrames[name] = entry end
end

local function EnsureChecks()
    for index = 0, #UI.model.accounts do
        if not checks[index] then
            local check = UI.Button(accountMenu, "", 10, 35 + index * 31, 276, 26, function(self)
                local visible = not self.checkboxState
                if self.all then
                    for _, account in ipairs(UI.model.accounts) do UI.SetAccountVisible(account, visible) end
                elseif self.account then
                    UI.SetAccountVisible(self.account, visible)
                end
                UI.Refresh()
            end)
            UI.AddCheckbox(check)
            check.all = index == 0
            checks[index] = check
        end
    end
end

local function RefreshFilter()
    EnsureChecks()
    local accounts, count = UI.model.accounts, UI.VisibleAccountCount()
    local label = count == #accounts and Text("allAccounts")
        or (count == 0 and Text("noAccounts") or Text("accountsSelected", { count = count }))
    if count == 1 then
        for _, account in ipairs(accounts) do if account.visible then label = account.name end end
    end
    accountButton.text:SetText(label)
    UI.SetCheckbox(checks[0], #accounts > 0 and count == #accounts, count > 0 and count < #accounts)
    checks[0].text:SetText(Text("allAccounts"))
    for index, account in ipairs(accounts) do
        local check = checks[index]
        check.account = account
        UI.SetCheckbox(check, account.visible)
        check.text:SetText(account.isCurrent and Text("currentAccount", { account = account.name }) or account.name)
        check:Show()
    end
    for index = #accounts + 1, #checks do checks[index].account = nil; checks[index]:Hide() end
    accountMenu:SetHeight(98 + (#accounts + 1) * 31)
    accountMenu.done:ClearAllPoints()
    accountMenu.done:SetPoint("TOPLEFT", 178, -(45 + (#accounts + 1) * 31))
end

function UI.Refresh()
    if not frame or not frame:IsShown() then return end
    UI.ReadModel()
    UI.UpdateAlerts()
    RefreshFilter()
    RefreshCards()
    if state.hiddenTabs[state.tab] then state.tab = "Roster" end
    local sidebarWidth = state.sidebarCollapsed and SIDEBAR_COLLAPSED or SIDEBAR_EXPANDED
    local right = state.sidebarSide == "right"
    local contentX = right and 24 or sidebarWidth + 24
    local contentWidth = frame:GetWidth() - sidebarWidth - 48
    local contentRight = contentX + contentWidth
    for _, placement in ipairs({
        { closeButton, 0 }, { maximizeButton, 36 }, { settingsButton, 79 }, { accountButton, 202 },
    }) do
        placement[1]:ClearAllPoints()
        placement[1]:SetPoint("TOPRIGHT", frame, "TOPLEFT", contentRight - placement[2], -14)
    end
    sidebar:ClearAllPoints()
    sidebar:SetPoint(right and "TOPRIGHT" or "TOPLEFT", right and -12 or 12, -UI.TAB_TOP)
    sidebar:SetSize(sidebarWidth, frame:GetHeight() - UI.TAB_TOP - UI.SIDEBAR_BOTTOM)
    -- Reserve a separate icon slot beside the two text lines. Icon size
    -- changes cannot push the value down; larger fonts can grow the card.
    local _, titleHeight = UI.FontFor("hint", 9)
    local _, valueHeight = UI.FontFor("body", 16)
    local iconHeight = state.currencyIcons and state.currencyIconSize or 0
    titleHeight, valueHeight = titleHeight + 2, valueHeight + 2
    local cardHeight = math.max(42, 3 + titleHeight + 2 + valueHeight + 3, iconHeight + 6)
    local textTop = (cardHeight - titleHeight - 2 - valueHeight) / 2
    local textX = state.currencyIcons and 40 or 10
    local pageTop = math.max(UI.PAGE_TOP, UI.TAB_TOP + cardHeight + 10)
    local cardWidth = (contentWidth - (#DEFINITIONS - 1) * 12) / #DEFINITIONS
    for index, card in ipairs(cards) do
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", contentX + (index - 1) * (cardWidth + 12), -UI.TAB_TOP)
        card:SetSize(cardWidth, cardHeight)
        card.icon:SetSize(state.currencyIconSize, state.currencyIconSize)
        UI.SetVisible(card.icon, state.currencyIcons)
        card.title:ClearAllPoints()
        card.title:SetPoint("TOPLEFT", textX, -textTop)
        card.title:SetSize(math.max(1, cardWidth - textX - 10), titleHeight)
        card.value:ClearAllPoints()
        card.value:SetPoint("TOPLEFT", textX, -(textTop + titleHeight + 2))
        card.value:SetSize(math.max(1, cardWidth - textX - 10), valueHeight)
    end
    local focused = state[FOCUS_KEYS[state.tab]]
    for _, card in ipairs(cards) do UI.SetVisible(card, not focused) end
    focusButton:ClearAllPoints()
    focusButton:SetPoint("TOPLEFT", contentRight - 26, -(focused and UI.FOCUS_PAGE_TOP or pageTop))
    for index, pixel in ipairs(focusButton.chevron) do
        local step = (index - 1) % 5
        local side = index <= 5 and -1 or 1
        pixel:ClearAllPoints()
        pixel:SetPoint("CENTER", focusButton, "CENTER", side * step, (focused and -1 or 1) * (2 - step))
        pixel:SetVertexColor(unpack(STYLE.buttonText))
    end
    UI.RefreshTip(focusButton)
    local tabY = 8
    for _, name in ipairs(UI.TAB_NAMES) do
        local tab = tabs[name]
        local shown, active = not state.hiddenTabs[name], state.tab == name
        -- Raid reminders may still be announced, but their per-boss counts
        -- are too noisy to display on the navigation button.
        local badge = name ~= "Raids" and (UI.badges[name] or 0) or 0
        local badgeWidth = LayoutBadge(tab.badgeFrame, badge, state.sidebarCollapsed)
        tab.text:SetText(tab.title)
        UI.SetVisible(tab.text, not state.sidebarCollapsed)
        UI.SetVisible(tab, shown)
        if shown then
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", 7, -tabY)
            tab:SetWidth(sidebarWidth - 14)
            tab.text:SetWidth(math.max(1, sidebarWidth - (badge > 0 and badgeWidth + 57 or 55)))
            tabY = tabY + 42
        end
        tab:SetBackdropColor(unpack(active and STYLE.tabActiveBg or STYLE.tabBg))
        tab:SetBackdropBorderColor(unpack(active and GOLD or UI.BUTTON_BORDER))
        UI.Paint(tab.text, active and STYLE.tabActiveText or STYLE.tabText)
        tab.tipAnchor = right and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
        UI.RefreshTip(tab)
        if active and not pages[name] then
            local builder = UI.pageBuilders[name]
            if not builder then error("Ashoholic is missing the " .. name .. " page builder.") end
            pages[name] = builder(frame)
        end
    end
    collapseButton:SetWidth(sidebarWidth - 14)
    local arrow = (state.sidebarCollapsed ~= right) and ">" or "<"
    collapseButton.text:SetText(state.sidebarCollapsed and arrow or (arrow .. "  " .. Text("sidebarCollapse")))
    collapseButton.tipAnchor = right and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
    collapseButton.tipTitle = Text(state.sidebarCollapsed and "expandSidebar" or "collapseSidebar")
    UI.RefreshTip(collapseButton)
    for name, page in pairs(pages) do
        local active = state.tab == name
        page:ClearAllPoints()
        page:SetPoint("TOPLEFT", contentX, -(focused and UI.FOCUS_PAGE_TOP or pageTop))
        page:SetSize(contentWidth,
            frame:GetHeight() - (UI.WINDOW_HEIGHT - UI.PAGE_HEIGHT)
                + (focused and UI.FOCUS_HEIGHT_GAIN or (UI.PAGE_TOP - pageTop)))
        page.subtitle:SetWidth(page:GetWidth())
        UI.SetVisible(page, active)
        if active then page.Refresh() end
    end
    EscapeSetting()
end

local function SavedDimension(value, minimum)
    if value < minimum and value >= minimum - 0.001 then return minimum end
    return value
end

local function SaveWindowGeometry()
    if maximizeButton.IsMaximized() then return end
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    if relative and relative ~= UIParent then
        error("Ashoholic dashboard must be positioned relative to UIParent.")
    end
    Data.SaveRosterWindow({
        width = SavedDimension(frame:GetWidth(), WIDTH),
        height = SavedDimension(frame:GetHeight(), UI.WINDOW_HEIGHT),
        point = point, relativePoint = relativePoint or point, x = x or 0, y = y or 0,
    })
end

FitWindow = function()
    maximizeButton.ApplyScale()
    local scale = frame:GetScale()
    local width = math.max(WIDTH, (UIParent:GetWidth() - 32) / scale)
    local height = math.max(UI.WINDOW_HEIGHT, (UIParent:GetHeight() - 32) / scale)
    frame:SetMaxResize(width, height)
    if not maximizeButton.IsMaximized() then
        frame:SetSize(math.max(WIDTH, math.min(width, frame:GetWidth())),
            math.max(UI.WINDOW_HEIGHT, math.min(height, frame:GetHeight())))
    end
end

StopSizing = function()
    if not frame.sizing then return end
    frame.sizing = false
    frame:StopMovingOrSizing()
    FitWindow()
    SaveWindowGeometry()
end

LayoutWindow = function()
    if not windowBuilt then return end
    for _, handle in ipairs(frame.resizeHandles) do
        handle:EnableMouse(not maximizeButton.IsMaximized())
        handle:SetAlpha(maximizeButton.IsMaximized() and 0.3 or 1)
        if maximizeButton.IsMaximized() and handle.resizeGripHovered then
            handle.resizeGripHovered = false
            handle.PaintResizeGrip()
        end
    end
    UI.Refresh()
end

local function BuildWindow()
    frame = CreateFrame("Frame", "AshoholicRosterFrame", UIParent)
    UI.frame = frame
    frame:SetSize(WIDTH, UI.WINDOW_HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetMinResize(WIDTH, UI.WINDOW_HEIGHT)
    frame:EnableMouse(true)
    frame:SetScript("OnMouseDown", function(self) self:Raise() end)
    frame:SetBackdrop(UI.Backdrop(1))
    title = CreateFrame("Frame", nil, frame)
    title:SetPoint("TOPLEFT")
    title:SetHeight(58)
    title:EnableMouse(true)
    title:RegisterForDrag("LeftButton")
    title:SetScript("OnMouseDown", function() frame:Raise() end)
    title:SetScript("OnDragStart", function()
        frame:Raise()
        if not state.window.lockWindow and not maximizeButton.IsMaximized() then
            if addon.Integrations.Nexus then addon.Integrations.Nexus.Detach() end
            title.moving = true
            frame:StartMoving()
        end
    end)
    title:SetScript("OnDragStop", function()
        if not title.moving then return end
        title.moving = false
        frame:StopMovingOrSizing()
        SaveWindowGeometry()
    end)
    frame.logo = title:CreateTexture(nil, "ARTWORK")
    frame.logo:SetPoint("TOPLEFT", 24, -12)
    frame.logo:SetSize(30, 30)
    UI.Label(title, "ASHOHOLIC", 62, 15, 230, 24, GOLD)
    settingsButton = UI.Button(frame, addon.Locale.Text("settings"), WIDTH - 210, 14, 115, 28, function() UI.ShowSettings() end)
    settingsButton:ClearAllPoints()
    settingsButton:SetPoint("TOPRIGHT", -95, -14)
    maximizeButton = UI.MaximizeButton(frame, WIDTH - 80, 14, 28,
        function() return UI.BaseScale() * state.scale end,
        function()
            StopSizing()
            if addon.Integrations.Nexus then addon.Integrations.Nexus.Detach(true) end
            SaveWindowGeometry()
        end, true, function()
            return math.min((UIParent:GetWidth() - 32) / WIDTH,
                (UIParent:GetHeight() - 32) / UI.WINDOW_HEIGHT)
        end)
    maximizeButton:ClearAllPoints()
    maximizeButton:SetPoint("TOPRIGHT", -52, -14)
    maximizeButton:HookScript("OnClick", function() FitWindow(); LayoutWindow() end)
    frame.maximizeButton = maximizeButton
    closeButton = UI.Button(frame, "X", WIDTH - 44, 14, 28, 28, function() frame:Hide() end)
    closeButton:ClearAllPoints()
    closeButton:SetPoint("TOPRIGHT", -16, -14)
    UI.Tip(closeButton, Text("closeWindow"))
    accountButton = UI.Button(frame, "", WIDTH - 450, 14, 232, 28, function()
        UI.SetVisible(accountMenu, not accountMenu:IsShown())
    end)
    UI.AddDropdownArrow(accountButton)
    accountButton:ClearAllPoints()
    accountButton:SetPoint("TOPRIGHT", -218, -14)
    UI.Tip(accountButton, Text("accountsToDisplay"), Text("accountsToDisplayHint"))
    local quickSearch = UI.GlobalSearch.Create(frame, accountButton)
    -- Keep the mouse-enabled drag area clear of the search field on resize.
    title:SetPoint("RIGHT", quickSearch, "LEFT", -8, 0)
    accountMenu = UI.Surface(frame, WIDTH - 514, 46, 296, 98)
    accountMenu:ClearAllPoints()
    accountMenu:SetPoint("TOPRIGHT", accountButton, "BOTTOMRIGHT", 0, -4)
    accountMenu:SetFrameStrata("FULLSCREEN_DIALOG")
    accountMenu:EnableMouse(true)
    UI.Label(accountMenu, Text("showAccounts"), 12, 12, 270, 11, GOLD)
    accountMenu.done = UI.Button(accountMenu, Text("done"), 178, 45, 106, 28, function() accountMenu:Hide() end)
    accountMenu:Hide()
    focusButton = UI.Button(frame, "", 0, 0, 26, 26, function()
        local key = FOCUS_KEYS[state.tab]
        state[key] = not state[key]
        UI.Refresh()
        UI.SaveSettings()
    end)
    frame.focusButton = focusButton
    focusButton:SetFrameLevel(frame:GetFrameLevel() + 8)
    focusButton.chevron = {}
    for index = 1, 10 do
        local pixel = focusButton:CreateTexture(nil, "OVERLAY")
        pixel:SetTexture(UI.WHITE)
        pixel:SetSize(2, 2)
        UI.themeTextures[pixel] = STYLE.buttonText
        focusButton.chevron[index] = pixel
    end
    UI.TipProvider(focusButton, function()
        UI.TipTitle(Text(state[FOCUS_KEYS[state.tab]] and "showCurrencyCards" or "hideCurrencyCards"))
        UI.TipLine(Text("currencyCardsPerTab"))
    end)
    sidebar = UI.Surface(frame, 12, UI.TAB_TOP, SIDEBAR_EXPANDED,
        UI.WINDOW_HEIGHT - UI.TAB_TOP - UI.SIDEBAR_BOTTOM)
    for index, name in ipairs(UI.TAB_NAMES) do
        local tabName = name
        local titleText = addon.Locale.Text(string.lower(name))
        local tab = UI.Button(sidebar, titleText, 7, 8 + (index - 1) * 42, SIDEBAR_EXPANDED - 14, 38, function()
            state.tab = tabName
            UI.Refresh()
        end)
        tab.title = titleText
        tab.text:ClearAllPoints()
        tab.text:SetPoint("LEFT", 34, 0)
        tab.icon = tab:CreateTexture(nil, "ARTWORK")
        tab.icon:SetPoint("LEFT", 8, 0)
        tab.icon:SetSize(20, 20)
        tab.icon:SetTexture("Interface\\Icons\\" .. TAB_ICONS[name])
        tab.badgeFrame = CreateBadge(tab)
        tab.badge = tab.badgeFrame.text
        UI.TipProvider(tab, function()
            UI.TipTitle(titleText)
            local count = tabName ~= "Raids" and (UI.badges[tabName] or 0) or 0
            if count > 0 then
                UI.TipLine(Text("alertsLabel"))
                UI.AlertTip(tabName)
            end
        end)
        tabs[name] = tab
    end
    collapseButton = UI.Button(sidebar, "<  " .. Text("sidebarCollapse"), 7, 0, SIDEBAR_EXPANDED - 14, 32, function()
        state.sidebarCollapsed = not state.sidebarCollapsed
        UI.Refresh()
        UI.SaveSettings()
    end)
    collapseButton:ClearAllPoints()
    collapseButton:SetPoint("BOTTOMLEFT", 7, 8)
    UI.Tip(collapseButton, Text("collapseSidebar"))
    for index, definition in ipairs(DEFINITIONS) do
        local width = (UI.CONTENT_WIDTH - (#DEFINITIONS - 1) * 18) / #DEFINITIONS
        local card = UI.Surface(frame, 24 + (index - 1) * (width + 18), UI.TAB_TOP, width, 42)
        card.definition = definition
        card.icon = card:CreateTexture(nil, "ARTWORK")
        card.icon:SetPoint("LEFT", 10, 0)
        card.icon:SetTexture("Interface\\Icons\\" .. definition.icon)
        card.title = UI.Label(card, "", 10, 3, width - 20, 9, MUTED)
        card.value = UI.Label(card, "", 10, 20, width - 20, 16, index == 5 and GOLD or TEAL)
        card.title:SetJustifyV("MIDDLE")
        card.value:SetJustifyV("MIDDLE")
        UI.NoWrap(card.title)
        UI.NoWrap(card.value)
        UI.TipProvider(card, CardTip)
        cards[index] = card
    end
    frame.resizeHandles = {}
    for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local handle = CreateFrame("Button", nil, frame)
        handle:SetSize(16, 16)
        handle:SetPoint(corner, frame, corner)
        handle:SetFrameLevel(frame:GetFrameLevel() + 5)
        handle:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        handle:SetScript("OnMouseDown", function(_, button)
            frame:Raise()
            if maximizeButton.IsMaximized() then return end
            if addon.Integrations.Nexus then addon.Integrations.Nexus.Detach(true) end
            if button == "RightButton" then
                StopSizing()
                frame:SetSize(WIDTH, UI.WINDOW_HEIGHT)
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
        UI.Tip(handle, Text("resizeDashboard"), Text("resizeDashboardHint"))
        UI.ResizeGrip(handle, corner)
        frame.resizeHandles[#frame.resizeHandles + 1] = handle
    end
    windowBuilt = true
    frame:SetScript("OnSizeChanged", LayoutWindow)
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:RegisterEvent("MODIFIER_STATE_CHANGED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:SetScript("OnEvent", function(_, event, key)
        if event == "PLAYER_REGEN_ENABLED" then
            EscapeSetting()
            return
        end
        if event == "MODIFIER_STATE_CHANGED" then
            -- Refresh the owned card tooltip without requiring another mouse hover.
            if key == "LSHIFT" or key == "RSHIFT" then
                for _, card in ipairs(cards) do UI.RefreshTip(card) end
            end
            return
        end
        if frame:IsShown() then FitWindow(); LayoutWindow() end
    end)
    UIParent:HookScript("OnSizeChanged", function()
        if frame:IsShown() then FitWindow(); LayoutWindow() end
    end)
    frame:SetScript("OnHide", function()
        StopSizing()
        frame:StopMovingOrSizing()
        if title.moving then
            title.moving = false
            SaveWindowGeometry()
        end
        GameTooltip:Hide()
        accountMenu:Hide()
        UI.HideSettings()
        UI.SaveSettings()
    end)
    frame:Hide()
    UI.PaintWindow()
end

function UI.ShowWindow()
    UI.LoadSettings()
    if not frame then BuildWindow() end
    if not frame:IsShown() then
        UI.ApplyScale()
        local geometry = Data.GetRosterWindow()
        local position = not geometry and Data.GetRosterPosition()
        if geometry and not maximizeButton.IsMaximized() then
            frame:SetSize(geometry.width, geometry.height)
            FitWindow()
            frame:ClearAllPoints()
            frame:SetPoint(geometry.point, UIParent, geometry.relativePoint, geometry.x, geometry.y)
        elseif position and not maximizeButton.IsMaximized() then
            frame:ClearAllPoints()
            frame:SetPoint(position.point, UIParent, position.point, position.x, position.y)
        end
        if state.openTab ~= "last" then state.tab = state.openTab end
        frame:Show()
    end
    UI.ReadModel()
    UI.RefreshModelTime()
    UI.UpdateAlerts()
    UI.Refresh()
    return frame
end

function UI.ShowTab(name)
    UI.ShowWindow()
    -- A search result is an explicit request to reach a page the user hid.
    if state.hiddenTabs[name] then
        state.hiddenTabs[name] = nil
        UI.SaveSettings()
    end
    state.tab = name
    UI.Refresh()
end

function UI.ToggleWindow()
    if frame and frame:IsShown() then frame:Hide() else UI.ShowWindow() end
end
