-- Live dashboard chrome, account filter and currency cards.
-- Pages and their rows are created once and reused; snapshots come from UI.model.
local addonName = ...
local addon = _G[addonName]
local UI, Data = addon.UI, addon.Data
local state = UI.state
local GOLD, MUTED, TEAL, STYLE = UI.GOLD, UI.MUTED, UI.TEAL, UI.STYLE
local WIDTH = UI.WINDOW_WIDTH
local frame, accountMenu, accountButton, maximizeButton, title
local windowBuilt, FitWindow, StopSizing, LayoutWindow
local pages, tabs, cards, checks = {}, {}, {}, {}

local DEFINITIONS = {
    { title = "SOUL ASH", field = "ash", icon = "inv_soulash" },
    { title = "SOUL SHARDS", field = "shard", icon = "inv_10_jewelcrafting3_soulcage_frost" },
    { title = "SOUL ESSENCE", field = "essence", icon = "inv_misc_supersoulash" },
    { title = "ARTISAN SOUL", field = "artisan", icon = "ability_argus_soulbombdebufflarge" },
    { title = "TOTAL GOLD", icon = "INV_Misc_Coin_02" },
}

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
    frame:SetBackdrop(UI.Backdrop(state.borderSize))
    frame:SetBackdropColor(unpack(UI.BACKGROUND))
    frame:SetBackdropBorderColor(GOLD[1] * 0.6, GOLD[2] * 0.6, GOLD[3] * 0.6, 1)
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
    if known == 0 then return "Unknown" end
    return format(amount) .. (missing > 0 and " *" or "")
end

-- Run Ash is saved per character, not in the account's banked balance.
local function RunAshTotals(account)
    local total, known, missing = 0, 0, 0
    for _, character in ipairs(account.characters) do
        local amount = character.source.runAsh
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
    UI.TipTitle(definition.title)
    if definition.field then
        local allSpendable, allBanked, allKnown, allMissing = CurrencyTotals(definition.field, "all")
        UI.TipLine("All accounts / Spendable", FormatTotal(allSpendable, allKnown, allMissing, UI.FormatNumber))
        UI.TipLine("All accounts / Banked", FormatTotal(allBanked, allKnown, allMissing, UI.FormatNumber))
        local _, _, _, missing = CurrencyTotals(definition.field, "visible")
        for _, account in ipairs(UI.model.accounts) do
            if account.visible then
                local balances = account.source.currencies
                local available = balances and balances[definition.field .. "Spendable"]
                local committed = balances and balances[definition.field .. "Banked"]
                UI.TipLine(account.name, available ~= nil and UI.FormatNumber(available) or "Unknown", GOLD)
                if available ~= nil and committed ~= nil then
                    UI.TipLine("  Banked", UI.FormatNumber(committed))
                    UI.TipLine("  Balance updated", UI.FormatLastSeen(balances.updatedAt), MUTED)
                end
                if definition.field == "ash" then
                    local total, known, missingRuns = RunAshTotals(account)
                    UI.TipLine("  Run Ash", FormatTotal(total, known, missingRuns, UI.FormatNumber))
                end
            end
        end
        if missing > 0 then UI.TipLine("Partial total: some account balances are unknown.", nil, MUTED) end
        if definition.field == "ash" then
            UI.TipLine("The card adds known spendable and Run Ash; unknown amounts are omitted.", nil, MUTED)
            UI.TipLine("Run Ash is unbanked and uses each character's last saved observation.", nil, MUTED)
        else
            UI.TipLine("Run earnings are separate from shared account balances.", nil, MUTED)
        end
    else
        local allPockets, allWarband, allPocketsKnown, allBanksKnown, allMissing = GoldTotals("all")
        UI.TipLine("All accounts / Total", FormatTotal(allPockets + allWarband,
            allPocketsKnown + allBanksKnown, allMissing, function(value) return UI.FormatCopper(value, true) end))
        local pockets, warband, pocketsKnown, banksKnown, missing = GoldTotals("visible")
        UI.TipLine("Character pockets", pocketsKnown > 0 and UI.FormatCopper(pockets, true) or "Unknown")
        UI.TipLine("Warband banks", banksKnown > 0 and UI.FormatCopper(warband, true) or "Unknown")
        for _, account in ipairs(UI.model.accounts) do
            if account.visible then
                local bank = account.source.warband
                UI.TipLine(account.name .. " / Warband", bank and UI.FormatCopper(bank.gold, true) or "Unknown")
                if bank then UI.TipLine("  Updated", UI.FormatLastSeen(bank.updatedAt), MUTED) end
            end
        end
        if missing > 0 then UI.TipLine("Partial total: some character or bank balances are unknown.", nil, MUTED) end
    end
    UI.TipLine("Cards show the current account; breakdowns use visible accounts.", nil, MUTED)
    UI.TipLine("All-account totals include hidden accounts; * means partial.", nil, MUTED)
end

local function RefreshCards()
    for _, card in ipairs(cards) do
        local definition = card.definition
        local amount, known, missing
        if definition.field then
            local banked
            amount, banked, known, missing = CurrencyTotals(definition.field, "current")
            if definition.field == "ash" then
                for _, account in ipairs(UI.model.accounts) do
                    if IncludeAccount(account, "current") then
                        local runAmount, runKnown = RunAshTotals(account)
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
        if definition.field == "ash" then
            card.value:SetText(known > 0 and format(amount) or "Unknown")
        else
            card.value:SetText(FormatTotal(amount, known, missing, format))
        end
        local size = state.iconStyle == "large" and 22 or 16
        card.title:SetText(state.iconStyle == "text" and definition.title
            or string.format("|TInterface\\Icons\\%s:%d|t %s", definition.icon, size, definition.title))
        UI.RefreshTip(card)
    end
end

local function EscapeSetting()
    local name, found = "AshoholicRosterFrame", false
    for index = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[index] == name then
            if state.window.escClose and not found then
                found = true
            else
                table.remove(UISpecialFrames, index)
            end
        end
    end
    if state.window.escClose and not found then tinsert(UISpecialFrames, name) end
end

local function EnsureChecks()
    for index = 0, #UI.model.accounts do
        if not checks[index] then
            local check = CreateFrame("CheckButton", nil, accountMenu, "UICheckButtonTemplate")
            check:SetPoint("TOPLEFT", 10, -(35 + index * 31))
            check:SetSize(26, 26)
            check.label = UI.Label(check, "", 30, 7, 234, 11)
            check:SetScript("OnClick", function(self)
                local visible = self:GetChecked() and true or false
                if self.all then
                    for _, account in ipairs(UI.model.accounts) do UI.SetAccountVisible(account, visible) end
                elseif self.account then
                    UI.SetAccountVisible(self.account, visible)
                end
                UI.Refresh()
            end)
            check.all = index == 0
            checks[index] = check
        end
    end
end

local function RefreshFilter()
    EnsureChecks()
    local accounts, count = UI.model.accounts, UI.VisibleAccountCount()
    local label = count == #accounts and "All Accounts"
        or (count == 0 and "No accounts selected" or count .. " accounts selected")
    if count == 1 then
        for _, account in ipairs(accounts) do if account.visible then label = account.name end end
    end
    accountButton.text:SetText(label .. "  v")
    checks[0]:SetChecked(#accounts > 0 and count == #accounts)
    checks[0].label:SetText("All Accounts")
    for index, account in ipairs(accounts) do
        local check = checks[index]
        check.account = account
        check:SetChecked(account.visible)
        check.label:SetText(account.name .. (account.isCurrent and " (current)" or ""))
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
    local focused = (state.tab == "Roster" and state.rosterFocus)
        or (state.tab == "Raids" and state.raidsFocus)
    for _, card in ipairs(cards) do UI.SetVisible(card, not focused) end
    local tabX = 24
    for _, name in ipairs(UI.TAB_NAMES) do
        local tab = tabs[name]
        local shown, active = not state.hiddenTabs[name], state.tab == name
        local badge = UI.badges[name] or 0
        local title = tab.title
        if name ~= "Raids" and badge > 0 then
            title = title .. " (" .. badge .. ")"
        end
        tab.text:SetText(title)
        UI.SetVisible(tab, shown)
        if shown then
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", tabX, -UI.TAB_TOP)
            tabX = tabX + 158
        end
        tab:SetBackdropColor(unpack(active and STYLE.tabActiveBg or STYLE.tabBg))
        tab:SetBackdropBorderColor(unpack(active and GOLD or UI.BUTTON_BORDER))
        UI.Paint(tab.text, active and STYLE.tabActiveText or STYLE.tabText)
        if active and not pages[name] then
            local builder = UI.pageBuilders[name]
            if not builder then error("Ashoholic is missing the " .. name .. " page builder.") end
            pages[name] = builder(frame)
        end
    end
    for name, page in pairs(pages) do
        local active = state.tab == name
        page:ClearAllPoints()
        page:SetPoint("TOPLEFT", 24, -(focused and UI.FOCUS_PAGE_TOP or UI.PAGE_TOP))
        page:SetSize(frame:GetWidth() - 48,
            frame:GetHeight() - (UI.WINDOW_HEIGHT - UI.PAGE_HEIGHT) + (focused and UI.FOCUS_HEIGHT_GAIN or 0))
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
    local width = frame:GetWidth()
    title:SetWidth(width - 320)
    local cardWidth = (width - 48 - (#DEFINITIONS - 1) * 18) / #DEFINITIONS
    for index, card in ipairs(cards) do
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", 24 + (index - 1) * (cardWidth + 18), -(UI.TAB_TOP + 48))
        card:SetWidth(cardWidth)
        card.title:SetWidth(cardWidth - 24)
        card.value:SetWidth(cardWidth - 24)
    end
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
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetMinResize(WIDTH, UI.WINDOW_HEIGHT)
    frame:EnableMouse(true)
    frame:SetBackdrop(UI.Backdrop(1))
    title = CreateFrame("Frame", nil, frame)
    title:SetPoint("TOPLEFT")
    title:SetSize(WIDTH - 320, 58)
    title:EnableMouse(true)
    title:RegisterForDrag("LeftButton")
    title:SetScript("OnDragStart", function()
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
    local settingsButton = UI.Button(frame, "Settings", WIDTH - 210, 14, 115, 28, function() UI.ShowSettings() end)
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
    local close = UI.Button(frame, "X", WIDTH - 44, 14, 28, 28, function() frame:Hide() end)
    close:ClearAllPoints()
    close:SetPoint("TOPRIGHT", -16, -14)
    UI.Tip(close, "Close window")
    accountButton = UI.Button(frame, "", WIDTH - 256, UI.TAB_TOP, 232, 30, function()
        UI.SetVisible(accountMenu, not accountMenu:IsShown())
    end)
    accountButton:ClearAllPoints()
    accountButton:SetPoint("TOPRIGHT", -24, -UI.TAB_TOP)
    UI.Tip(accountButton, "Accounts to display", "Choose which accounts appear in the roster, tabs and tooltip breakdowns.")
    accountMenu = UI.Surface(frame, WIDTH - 320, UI.TAB_TOP + 34, 296, 98)
    accountMenu:ClearAllPoints()
    accountMenu:SetPoint("TOPRIGHT", -24, -(UI.TAB_TOP + 34))
    accountMenu:SetFrameStrata("FULLSCREEN_DIALOG")
    accountMenu:EnableMouse(true)
    UI.Label(accountMenu, "SHOW ACCOUNTS", 12, 12, 270, 11, GOLD)
    accountMenu.done = UI.Button(accountMenu, "Done", 178, 45, 106, 28, function() accountMenu:Hide() end)
    accountMenu:Hide()
    for index, name in ipairs(UI.TAB_NAMES) do
        local tabName = name
        local titleText = name == "Raids" and "Raids & Dungeons" or name
        local tab = UI.Button(frame, titleText, 24 + (index - 1) * 158, UI.TAB_TOP, 148, 30, function()
            state.tab = tabName
            UI.Refresh()
        end)
        tab.title = titleText
        tabs[name] = tab
    end
    for index, definition in ipairs(DEFINITIONS) do
        local width = (UI.CONTENT_WIDTH - (#DEFINITIONS - 1) * 18) / #DEFINITIONS
        local card = UI.Surface(frame, 24 + (index - 1) * (width + 18), UI.TAB_TOP + 48, width, 50)
        card.definition = definition
        card.title = UI.Label(card, "", 12, 5, width - 24, 9, MUTED)
        card.value = UI.Label(card, "", 12, 23, width - 24, 16, index == 5 and GOLD or TEAL)
        UI.TipProvider(card, CardTip)
        cards[index] = card
    end
    local footer = UI.Label(frame, "Saved observations / Hover for freshness.",
        24, 690, 800, 11, MUTED)
    footer:ClearAllPoints()
    footer:SetPoint("BOTTOMLEFT", 24, 19)
    frame.resizeHandles = {}
    for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local handle = CreateFrame("Button", nil, frame)
        handle:SetSize(16, 16)
        handle:SetPoint(corner, frame, corner)
        handle:SetFrameLevel(frame:GetFrameLevel() + 5)
        handle:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        handle:SetScript("OnMouseDown", function(_, button)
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
        UI.Tip(handle, "Resize dashboard", "Drag to resize. Right-click to reset size.")
        UI.ResizeGrip(handle, corner)
        frame.resizeHandles[#frame.resizeHandles + 1] = handle
    end
    windowBuilt = true
    frame:SetScript("OnSizeChanged", LayoutWindow)
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:SetScript("OnEvent", function()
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
    UI.UpdateAlerts()
    UI.Refresh()
    return frame
end

function UI.ToggleWindow()
    if frame and frame:IsShown() then frame:Hide() else UI.ShowWindow() end
end
