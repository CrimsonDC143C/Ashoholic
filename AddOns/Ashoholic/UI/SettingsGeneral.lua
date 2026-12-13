-- The non-appearance sections of the live Settings window.
local addonName = ...
local addon = _G[addonName]
local UI, Data, Sync = addon.UI, addon.Data, addon.Sync
local Settings, state, Profiles = UI.Settings, UI.state, UI.Profiles
local GOLD, MUTED, TEAL = UI.GOLD, UI.MUTED, UI.TEAL
local Text = addon.Locale.Text
local Upper = addon.Locale.Upper

local ClipScrollMouse = UI.ClipScrollMouse

-- Sync categories keep fixed English titles in Data/Schema.lua; the visible
-- names and descriptions come from translation keys built from each category
-- key, for example "basics" -> syncCategoryBasics and syncCategoryBasicsHelp.
local function CategoryKey(category)
    return "syncCategory" .. string.upper(string.sub(category.key, 1, 1)) .. string.sub(category.key, 2)
end
local function CategoryTitle(category) return Text(CategoryKey(category)) end
local function CategoryDescription(category) return Text(CategoryKey(category) .. "Help") end

-- The built-in profile is saved as "Default" in every language; only the
-- shown name is translated. Player-made profiles keep their own names.
local function ProfileLabel(name)
    return name == "Default" and Text("defaultProfileName") or name
end

-- Saved snapshots can contain invalid names; use the same identity rules for
-- account removal and the sync-character list.
local function CharacterPeerKey(character)
    if character.name:find("[%s%-]") then return nil end
    local ok, key = pcall(Sync.PeerKey, character.name .. "-" .. character.realm)
    if ok then return key end
end

function UI.EditCharacterNote(account, character, onSaved)
    if not account or not character then return end
    local id, realm, name, guid = account.id, character.realm, character.name, character.source.guid
    local note = character.source.note or ""
    if not account.isCurrent then
        UI.Dialog(Text("characterNote"), Text("characterNoteReadOnly"), {
            box = note ~= "" and note:gsub("|", "||") or Text("noNoteSaved"), readOnly = true,
        })
        return
    end
    UI.Dialog(Text("editCharacterNote"), Text("editCharacterNotePrompt"), {
        box = note, primary = Text("save"), validate = Data.ValidateCharacterNote,
        onAccept = function(text)
            Data.SaveCharacterNote(id, realm, name, guid, text)
            UI.Refresh()
            if onSaved then onSaved(text) end
        end,
    })
end

local function BuildNumbers(body)
    UI.Label(body, Upper(Text("settingsNumberFormat")), 0, 0, 650, 11, GOLD)
    UI.Label(body, Text("settingsNumberFormatHelp"), 0, 24, 650, 10, MUTED)
    for index, currency in ipairs({
        { "ash", "soulAsh" }, { "shard", "soulShards" },
        { "essence", "soulEssence" }, { "artisan", "artisanSoul" }, { "gold", "gold" },
    }) do
        local key = currency[1]
        local y = 52 + (index - 1) * 38
        UI.Label(body, Text(currency[2]), 0, y + 7, 180, 11)
        Settings.Choices(body, { { "full", Text("numberFormatFull") }, { "compact", Text("numberFormatCompact") } }, 190, y, 150, 2,
            function() return state.numberFormats[key] end,
            function(value)
                state.numberFormats[key] = value
                UI.ReadModel(true)
                UI.Refresh()
            end)
    end
    UI.Label(body, Upper(Text("goldDenominations")), 0, 256, 650, 11, GOLD)
    Settings.Choices(body, { { "letters", Text("goldDenominationLetters") }, { "icons", Text("goldDenominationIcons") } },
        0, 280, 220, 2, function() return state.goldDenominations end, function(value)
            state.goldDenominations = value
            UI.ReadModel(true)
            UI.Refresh()
        end)
    Settings.Toggle(body, Text("showSilverCopper"), 0, 320, 350,
        function() return state.rosterGoldDenominations end,
        function(value)
            state.rosterGoldDenominations = value
            UI.ReadModel(true)
            UI.Refresh()
        end)
    UI.Label(body, Text("compactCurrencyHelp"), 0, 360, 650, 10, MUTED)
    local positions = {
        [Text("currencyNumberFormat", { currency = Text("soulAsh") })] = 52,
        [Text("currencyNumberFormat", { currency = Text("soulShards") })] = 90,
        [Text("currencyNumberFormat", { currency = Text("soulEssence") })] = 128,
        [Text("currencyNumberFormat", { currency = Text("artisanSoul") })] = 166,
        [Text("currencyNumberFormat", { currency = Text("gold") })] = 204,
        [Text("goldDenominations")] = 256, [Text("showSilverCopper")] = 320,
    }
    body.SearchTarget = function(label)
        local y = positions[label]
        if y then return Settings.SearchArea(body, 0, y, 500, label == Text("goldDenominations") and 52 or 28) end
    end
end

local function BuildColumns(body)
    UI.Label(body, Text("columnOrderWidthHelp"),
        0, 0, 660, 11, GOLD)
    local scroll, list = UI.Scroll(body, "AshoholicRosterColumnsScroll", 0, 32, 530, 300)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local buttons, positions = {}, {}
    local rowHeight, rowCount = 32, #UI.COLUMNS
    local Index = UI.RosterColumnIndex
    local function RefreshHitRects()
        local top = scroll:GetVerticalScroll()
        for _, button in pairs(buttons) do
            local y = positions[button.columnKey] or 0
            ClipScrollMouse(button, y, 28, top, top + scroll:GetHeight())
            ClipScrollMouse(button.moveUp, y, 28, top, top + scroll:GetHeight())
            ClipScrollMouse(button.moveDown, y, 28, top, top + scroll:GetHeight())
        end
    end
    scroll:HookScript("OnVerticalScroll", RefreshHitRects)
    local function RefreshColumns()
        for position, column in ipairs(UI.OrderedRosterColumns()) do
            local button, selected = buttons[column.key], Index(column.key)
            local y = (position - 1) * rowHeight
            positions[column.key] = y
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", 0, -y)
            button:SetWidth(scroll:GetWidth() - 84)
            button.text:SetText((selected and selected .. ". " or "") .. UI.ColumnLabel(column.key))
            UI.SetCheckbox(button, selected ~= nil)
            for index, arrow in ipairs({ button.moveUp, button.moveDown }) do
                arrow:ClearAllPoints()
                arrow:SetPoint("TOPLEFT", scroll:GetWidth() - (index == 1 and 76 or 38), -y)
                UI.SetVisible(arrow, selected ~= nil)
                local canMove = selected and (index == 1 and selected > 1
                    or index == 2 and selected < #UI.columnOrder)
                if canMove then arrow:Enable() else arrow:Disable() end
            end
        end
        RefreshHitRects()
        UI.Refresh()
    end
    for _, column in ipairs(UI.COLUMNS) do
        local key = column.key
        local button = UI.Button(list, "", 0, 0, 420, 28, function()
            UI.ToggleRosterColumn(key)
            RefreshColumns()
            Settings.Persist()
        end)
        button.columnKey = key
        buttons[key] = button
        UI.AddCheckbox(button)
        button:EnableMouseWheel(true)
        button:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(scroll, delta) end)
        for direction = -1, 1, 2 do
            local step = direction
            local arrow = UI.Button(list, step == -1 and "^" or "v", 0, 0, 34, 28, function()
                local selected = Index(key)
                if selected and selected + step >= 1 and selected + step <= #UI.columnOrder then
                    UI.columnOrder[selected], UI.columnOrder[selected + step] =
                        UI.columnOrder[selected + step], UI.columnOrder[selected]
                    RefreshColumns()
                    Settings.Persist()
                end
            end)
            arrow:EnableMouseWheel(true)
            arrow:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(scroll, delta) end)
            if step == -1 then button.moveUp = arrow else button.moveDown = arrow end
        end
    end
    local detail = Settings.Toggle(body, Text("showParkedRunDetail"), 0, 0, 420,
        function() return state.detail end, function(value) state.detail = value; UI.Refresh() end)
    local hint = UI.Label(body, Text("showParkedRunDetailHelp"), 0, 0, 660, 10, MUTED)
    body.Layout = function(width, height)
        local viewport = math.max(28, height - 102)
        local scrollWidth = Settings.ScrollWidth(width, rowCount * rowHeight - 4, viewport)
        scroll:SetSize(scrollWidth, viewport)
        list:SetWidth(scrollWidth)
        list:SetHeight(math.max(viewport, rowCount * rowHeight - 4))
        UI.ClampScroll(scroll, rowCount * rowHeight - 4, viewport)
        detail:ClearAllPoints()
        detail:SetPoint("TOPLEFT", 0, -(height - 60))
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", 0, -(height - 24))
        RefreshHitRects()
    end
    body.Refresh = RefreshColumns
    body.SearchTarget = function(label)
        if label == Text("columnOrderWidth") then return Settings.SearchArea(body, 0, 0, 660, 28) end
        if label == Text("showParkedRunDetail") then
            return Settings.SearchArea(body, 0, body:GetHeight() - 60, 420, 28)
        end
        for _, column in ipairs(UI.COLUMNS) do
            if label == UI.ColumnLabel(column.key) .. " " .. Text("columnSuffix") then
                return Settings.SearchArea(list, 0, positions[column.key], 500, 28, scroll)
            end
        end
    end
end

local function BuildTabs(body)
    UI.Label(body, Text("showTabsHeading"), 0, 0, 400, 11, GOLD)
    for index, entry in ipairs({ { "Raids", "raids" }, { "Activities", "activities" },
        { "Progression", "progression" }, { "Trials", "trials" }, { "Items", "items" } }) do
        local key = entry[1]
        Settings.Toggle(body, Text(entry[2]), ((index - 1) % 3) * 218, 22 + math.floor((index - 1) / 3) * 34, 210,
            function() return not state.hiddenTabs[key] end,
            function(value) state.hiddenTabs[key] = not value; UI.Refresh() end)
    end
    UI.Label(body, Upper(Text("whenWindowOpens")), 0, 100, 400, 11, GOLD)
    Settings.Choices(body, { { "last", Text("lastUsedTab") }, { "Roster", Text("roster") },
        { "Raids", Text("raids") }, { "Activities", Text("activities") },
        { "Progression", Text("progression") }, { "Trials", Text("trials") }, { "Items", Text("items") } },
        0, 122, 156, 4,
        function() return state.openTab end, function(value) state.openTab = value end)
    UI.Label(body, Upper(Text("sidebarPosition")), 0, 202, 320, 11, GOLD)
    Settings.Choices(body, { { "left", Text("left") }, { "right", Text("right") } }, 0, 224, 155, 2,
        function() return state.sidebarSide end,
        function(value) state.sidebarSide = value; UI.Refresh() end)
    UI.Label(body, Upper(Text("extras")), 0, 268, 400, 11, GOLD)
    for index, entry in ipairs({ { "openLogin", "openAshoholicLogin" },
        { "combatHide", "hideInCombat" }, { "lockWindow", "lockWindowPosition" },
        { "escClose", "escapeClosesWindow" } }) do
        local key = entry[1]
        Settings.Toggle(body, Text(entry[2]), ((index - 1) % 2) * 330, 290 + math.floor((index - 1) / 2) * 34, 320,
            function() return state.window[key] end,
            function(value) state.window[key] = value; UI.Refresh() end)
    end
    Settings.Toggle(body, Text("showSwapButtons"), 0, 358, 320,
        function() return state.showSwap end,
        function(value) state.showSwap = value; UI.Refresh() end)
    Settings.Toggle(body, Text("indentCharacterRows"), 330, 358, 320,
        function() return state.indentRoster end,
        function(value) state.indentRoster = value; UI.Refresh() end)
    UI.Label(body, Text("combatHideHelp"), 0, 398, 660, 10, MUTED)
    local targets = {
        [Text("showTabsHeading")] = { 0, 0, 650, 84 },
        [Text("whenWindowOpens")] = { 0, 100, 650, 84 },
        [Text("sidebarPosition")] = { 0, 202, 320, 50 },
        [Text("openAshoholicLogin")] = { 0, 290, 320, 28 },
        [Text("hideInCombat")] = { 330, 290, 320, 28 },
        [Text("lockWindowPosition")] = { 0, 324, 320, 28 },
        [Text("escapeClosesWindow")] = { 330, 324, 320, 28 },
        [Text("showSwapButtons")] = { 0, 358, 320, 28 },
        [Text("indentCharacterRows")] = { 330, 358, 320, 28 },
    }
    body.SearchTarget = function(label)
        local area = targets[label]
        if area then return Settings.SearchArea(body, unpack(area)) end
    end
end

local function BuildAccounts(body)
    local viewportHeight = 340
    local function AccountTrustToRemove(accountId)
        local trusted, owned, elsewhere = Data.GetTrustedPeers(), {}, {}
        -- Re-read at confirmation time: accounts may have changed while the
        -- dialog was open. Ambiguous identities retain their existing trust.
        for _, account in ipairs(UI.ReadModel(true).accounts) do
            for _, character in ipairs(account.characters) do
                local key = CharacterPeerKey(character)
                if key and trusted[key] then
                    if account.id == accountId then owned[key] = true
                    else elsewhere[key] = true end
                end
            end
        end
        for key in pairs(elsewhere) do owned[key] = nil end
        return owned
    end
    local function ValidateName(name)
        name = Settings.Trim(name)
        if name == "" or #name > 32 or name:find("[%c|]") then
            return Text("accountNameValidation")
        end
    end
    local function Rename(account, name, restore)
        local problem = ValidateName(name)
        if problem then Settings.Say(problem); return end
        if restore then
            Data.RestoreAccountName(account.id, Settings.Trim(name))
        else
            UI.RenameAccount(account, Settings.Trim(name))
        end
        UI.Refresh()
        Settings.ShowSection("Accounts")
        Settings.Say(Text("accountAliasSaved"))
    end
    local heading = UI.Label(body, Upper(Text("allAccounts")), 0, 6, 470, 11, GOLD)
    UI.NoWrap(heading)
    local scroll, list = UI.Scroll(body, "AshoholicSettingsAccounts", 0, 34, 660, viewportHeight)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local rows, characterRows = {}, {}
    local selectedAccountId
    local back = UI.Button(body, Text("backToAccounts"), 490, 0, 158, 26, function()
        selectedAccountId = nil
        scroll:SetVerticalScroll(0)
        Settings.ShowSection("Accounts")
    end)
    local empty = UI.Label(list, Text("noSavedCharactersAccount"), 12, 12, 600, 11, MUTED)
    local footer = UI.Label(body, "", 0, 390, 660, 10, MUTED)

    local function NewRow(index)
        local row = UI.Surface(list, 0, (index - 1) * 80, 628, 74)
        row.name = UI.Label(row, "", 12, 14, 145, 12)
        row.name:SetHeight(16)
        UI.NoWrap(row.name)
        row.swatch = row:CreateTexture(nil, "OVERLAY")
        row.swatch:SetTexture(UI.WHITE)
        row.swatch:SetPoint("TOPLEFT", 160, -10)
        row.swatch:SetSize(24, 20)
        row.color = UI.Button(row, Text("color"), 192, 6, 76, 28, function()
            local id = row.account and row.account.id
            if not id then return end
            local original = row.account.color and UI.Clone(row.account.color) or nil
            local function SetColor(color)
                local found = false
                for _, account in ipairs(UI.ReadModel().accounts) do
                    if account.id == id then
                        UI.SetAccountColor(account, color and UI.Clone(color) or nil)
                        found = true
                        break
                    end
                end
                if not found then Settings.Say(Text("accountUnavailable")); return end
                UI.Refresh()
                Settings.ShowSection("Accounts")
            end
            UI.PickColor(SetColor, row.account.color or UI.STYLE.accountText, function() SetColor(original) end)
        end)
        row.rename = UI.Button(row, Text("rename"), 276, 6, 78, 28, function()
            local account = row.account
            if not account then return end
            local id = account.id
            UI.Dialog(Text("renameAccount"), Text("accountAliasSharingHelp"), {
                box = account.name, singleLine = true, primary = Text("rename"), validate = ValidateName,
                onAccept = function(name)
                    -- Rows can be reused while a dialog is open; look up the
                    -- original account rather than relying on the row.
                    for _, current in ipairs(UI.ReadModel().accounts) do
                        if current.id == id then Rename(current, name); return end
                    end
                    Settings.Say(Text("accountUnavailable"))
                end,
            })
        end)
        row.collapsed = Settings.Toggle(row, Text("startCollapsed"), 362, 6, 154,
            function() return row.account and row.account.collapsed end,
            function(value)
                if row.account then UI.SetAccountCollapsed(row.account, value); UI.Refresh() end
            end)
        row.characters = UI.Button(row, Text("characters"), 422, 40, 94, 28, function()
            if not row.account then return end
            selectedAccountId = row.account.id
            scroll:SetVerticalScroll(0)
            Settings.ShowSection("Accounts")
        end)
        row.restore = UI.Button(row, Text("restoreDefault"), 460, 40, 160, 28, function()
            local account = row.account
            if not account or not account.isCurrent then return end
            Rename(account, UI.AccountConfig(account.id).originalName or account.name, true)
        end)
        row.remove = UI.Button(row, Text("remove"), 524, 40, 96, 28, function()
            local account = row.account
            if not account or account.isCurrent then return end
            local id = account.id
            local name = account.name:gsub("|", "||")
            UI.Dialog(Text("removeAccount"), Text("removeAccountPrompt", { name = name }), {
                primary = Text("remove"),
                onAccept = function()
                    local removeTrust = AccountTrustToRemove(id)
                    Data.RemoveAccount(id)
                    local trusted = Data.GetTrustedPeers()
                    for key in pairs(removeTrust) do Sync.Untrust(trusted[key]) end
                    UI.accountConfig[id] = nil
                    Settings.Persist()
                    UI.Refresh()
                    Settings.ShowSection("Accounts")
                    Settings.Say(Text("accountRemoved"))
                end,
            })
        end)
        return row
    end

    local function NewCharacterRow(index)
        local row = UI.Surface(list, 0, (index - 1) * 46, 628, 40)
        row.name = UI.Label(row, "", 12, 14, 394, 12)
        row.name:SetHeight(16)
        UI.NoWrap(row.name)
        row.note = UI.Button(row, Text("note"), 422, 6, 94, 28, function()
            UI.EditCharacterNote(row.account, row.character, function(text)
                Settings.ShowSection("Accounts")
                Settings.Say(text == "" and Text("characterNoteCleared") or Text("characterNoteSaved"))
            end)
        end)
        row.remove = UI.Button(row, Text("remove"), 524, 6, 96, 28, function()
            local character, account = row.character, row.account
            if not character or not account or not account.isCurrent or character.isPlayer then return end
            -- The row can be reused while confirmation is open.
            local id, realm, name, guid = account.id, character.realm, character.name, character.source.guid
            UI.Dialog(Text("removeCharacter"), Text("removeCharacterPrompt", { name = name:gsub("|", "||") }), {
                primary = Text("remove"),
                onAccept = function()
                    Data.RemoveCharacter(id, realm, name, guid)
                    UI.Refresh()
                    Settings.ShowSection("Accounts")
                    Settings.Say(Text("characterRemoved"))
                end,
            })
        end)
        return row
    end

    local function RefreshAccountHitRects()
        local top = scroll:GetVerticalScroll()
        local bottom = top + scroll:GetHeight()
        for index, row in ipairs(rows) do
            if row:IsShown() then
                local rowTop = row.scrollTop or (index - 1) * 80
                for _, button in ipairs({ row.color, row.rename, row.collapsed }) do
                    ClipScrollMouse(button, rowTop + 6, 28, top, bottom)
                end
                for _, button in ipairs({ row.characters, row.restore, row.remove }) do
                    ClipScrollMouse(button, rowTop + 40, 28, top, bottom)
                end
            end
        end
        for index, row in ipairs(characterRows) do
            if row:IsShown() then
                local rowTop = row.scrollTop or (index - 1) * 46
                ClipScrollMouse(row.note, rowTop + 6, 28, top, bottom)
                ClipScrollMouse(row.remove, rowTop + 6, 28, top, bottom)
            end
        end
    end
    scroll:HookScript("OnVerticalScroll", RefreshAccountHitRects)

    body.Refresh = function()
        local accounts = UI.ReadModel().accounts
        local selected
        for _, account in ipairs(accounts) do
            if account.id == selectedAccountId then selected = account; break end
        end
        if selectedAccountId and not selected then selectedAccountId = nil end
        local contentHeight = selected and #selected.characters * 46 or #accounts * 80
        local scrollWidth = Settings.ScrollWidth(body:GetWidth(), contentHeight, viewportHeight)
        scroll:SetWidth(scrollWidth)
        list:SetWidth(scrollWidth)
        local rowWidth = scrollWidth
        local extraWidth = rowWidth - 628
        UI.SetVisible(back, selected ~= nil)
        UI.SetVisible(empty, selected ~= nil and #selected.characters == 0)
        local count
        if selected then
            heading:SetText(Upper(Text("accountCharactersHeading", { name = "" })) .. selected.name)
            footer:SetText(selected.isCurrent and Text("currentAccountCharactersHelp")
                or Text("otherAccountCharactersHelp"))
            for _, row in ipairs(rows) do row.account = nil; row:Hide() end
            for index, character in ipairs(selected.characters) do
                local row = characterRows[index]
                if not row then row = NewCharacterRow(index); characterRows[index] = row end
                row.character, row.account = character, selected
                row.scrollTop = (index - 1) * 46
                row:SetWidth(rowWidth)
                row.name:SetWidth(rowWidth - 234)
                row.note:ClearAllPoints()
                row.note:SetPoint("TOPLEFT", rowWidth - 206, -6)
                row.remove:ClearAllPoints()
                row.remove:SetPoint("TOPLEFT", rowWidth - 104, -6)
                row.name:SetText(character.name
                    .. (character.isPlayer and "  (" .. Text("currentlyPlaying") .. ")" or ""))
                UI.SetVisible(row.remove, selected.isCurrent and not character.isPlayer)
                row:Show()
            end
            count = #selected.characters
        else
            heading:SetText(Upper(Text("allAccounts")))
            footer:SetText(Text("accountAliasesLocalHelp"))
            for index, account in ipairs(accounts) do
                local row = rows[index]
                if not row then row = NewRow(index); rows[index] = row end
                row.account = account
                row.scrollTop = (index - 1) * 80
                row:SetWidth(rowWidth)
                row.name:SetWidth(145 + extraWidth)
                row.name:SetText(account.isCurrent and Text("currentAccount", { account = account.name }) or account.name)
                row.swatch:ClearAllPoints()
                row.swatch:SetPoint("TOPLEFT", 160 + extraWidth, -10)
                row.swatch:SetVertexColor(unpack(account.color or UI.STYLE.accountText))
                for _, placement in ipairs({ { row.color, 192 }, { row.rename, 276 }, { row.collapsed, 362 } }) do
                    placement[1]:ClearAllPoints()
                    placement[1]:SetPoint("TOPLEFT", placement[2] + extraWidth, -6)
                end
                row.characters:ClearAllPoints()
                row.characters:SetPoint("TOPLEFT", rowWidth - (account.isCurrent and 270 or 206), -40)
                row.restore:ClearAllPoints()
                row.restore:SetPoint("TOPLEFT", rowWidth - 168, -40)
                row.remove:ClearAllPoints()
                row.remove:SetPoint("TOPLEFT", rowWidth - 104, -40)
                UI.SetVisible(row.restore, account.isCurrent)
                UI.SetVisible(row.remove, not account.isCurrent)
                row:Show()
            end
            for index = #accounts + 1, #rows do rows[index].account = nil; rows[index]:Hide() end
            count = 0
        end
        for index = count + 1, #characterRows do
            characterRows[index].character, characterRows[index].account = nil, nil
            characterRows[index]:Hide()
        end
        local height = math.max(viewportHeight, selected and count * 46 or #accounts * 80)
        list:SetHeight(height)
        UI.ClampScroll(scroll, height, viewportHeight)
        RefreshAccountHitRects()
        Settings.UpdateAll()
    end
    body.Layout = function(width, height)
        viewportHeight = height - 80
        scroll:SetSize(width, viewportHeight)
        list:SetWidth(scroll:GetWidth())
        heading:SetWidth(width - 194)
        back:ClearAllPoints()
        back:SetPoint("TOPLEFT", width - 174, 0)
        footer:ClearAllPoints()
        footer:SetPoint("TOPLEFT", 0, -(height - 30))
        footer:SetWidth(width - 4)
    end
    body.SearchTarget = function(label)
        if selectedAccountId then selectedAccountId = nil; body.Refresh() end
        local message
        local button
        if label == Text("characterNote") or label == Text("removeCharacter") or label == Text("accountCharacters") then
            button = rows[1] and rows[1].characters
            message = Text("chooseAccountCharactersHelp")
        elseif label == Text("removeAccount") then
            for _, row in ipairs(rows) do
                if row.account and not row.account.isCurrent then button = row.remove; break end
            end
            if not button then message = Text("noOtherAccountToRemove") end
        elseif label == Text("restoreDefaultAccountName") then
            for _, row in ipairs(rows) do
                if row.account and row.account.isCurrent then button = row.restore; break end
            end
        elseif rows[1] then
            button = label == Text("renameAccountAlias") and rows[1].rename
                or label == Text("accountColor") and rows[1].color
                or label == Text("startCollapsed") and rows[1].collapsed
        end
        if button then return Settings.SearchArea(button, 0, 0, button:GetWidth(), button:GetHeight(), scroll, message) end
        return Settings.SearchArea(scroll, 0, 0, scroll:GetWidth(), scroll:GetHeight(), nil,
            message or Text("noAccountAvailable"))
    end
end

local function BuildAlerts(body)
    local Text = addon.Locale.Text
    local y, positions = 0, {}
    for _, tab in ipairs(UI.TAB_NAMES) do
        local hasOptions = false
        for _, option in ipairs(UI.ALERT_OPTIONS) do
            if option.tab == tab then
                if not hasOptions then
                    UI.Label(body, Text(string.lower(tab)), 0, y, 400, 11, GOLD)
                    y = y + 20
                    hasOptions = true
                end
                local key = option.key
                positions[Text(option.label)] = y
                Settings.Toggle(body, Text(option.label), 0, y, 500,
                    function() return state.alerts[key] end,
                    function(value) state.alerts[key] = value; UI.Refresh() end)
                y = y + 34
            end
        end
        if hasOptions then
            if tab == "Raids" then
                UI.Label(body, Text("alertRaidBadgeHint"), 0, y, 650, 10, MUTED)
                y = y + 20
            end
            y = y + 6
        end
    end
    local styleY, testY = y, y + 64
    UI.Label(body, Text("alertMode"), 0, styleY, 400, 11, GOLD)
    Settings.Choices(body, { { "chat", Text("alertChat") }, { "center", Text("alertCenter") },
        { "silent", Text("alertSilent") } }, 0, styleY + 22, 210, 3,
        function() return state.alertStyle end, function(value) state.alertStyle = value end)
    UI.Button(body, Text("alertTestSend"), 0, testY, 210, 30, function()
        UI.TestAlert()
        UI.Refresh()
        Settings.Say(Text("alertTestSent"))
    end)
    UI.Label(body, Text("alertTestHint"), 0, testY + 38, 650, 10, MUTED)
    body.SearchTarget = function(label)
        if label == Text("alertModeOption") then return Settings.SearchArea(body, 0, styleY, 630, 50) end
        if label == Text("alertTestSend") then return Settings.SearchArea(body, 0, testY, 210, 30) end
        local optionY = positions[label]
        if optionY then return Settings.SearchArea(body, 0, optionY, 500, 28) end
    end
end

local function BuildProfiles(body)
    local picker, pickerScroll, pickerList, pickerEmpty, pickerHelp
    local profileRows = {}
    local function RefreshProfileHitRects()
        if not pickerScroll then return end
        local top = pickerScroll:GetVerticalScroll()
        local bottom = top + pickerScroll:GetHeight()
        for index, row in ipairs(profileRows) do
            if row:IsShown() then
                ClipScrollMouse(row, (index - 1) * 36, row:GetHeight(), top, bottom)
            end
        end
    end
    local function OpenProfiles(copy)
        if not picker then
            picker = UI.Popup("AshoholicProfilePicker", 520, 410)
            picker.title = UI.Label(picker, "", 18, 16, 484, 15, GOLD)
            pickerHelp = UI.Label(picker, "", 18, 46, 484, 11, MUTED)
            pickerHelp:SetHeight(34)
            pickerScroll, pickerList = UI.Scroll(picker, "AshoholicProfileList", 18, 90, 484, 260)
            pickerScroll:EnableMouseWheel(true)
            pickerScroll:SetScript("OnMouseWheel", UI.ScrollBy)
            pickerScroll:HookScript("OnVerticalScroll", RefreshProfileHitRects)
            pickerEmpty = UI.Label(pickerList, Text("noOtherProfilesToCopy"),
                8, 12, 440, 11, MUTED)
            UI.Button(picker, Text("close"), 344, 364, 158, 28, function() picker:Hide() end)
            body:HookScript("OnHide", function() picker:Hide() end)
        end
        local target = state.profile
        picker:SetScale(UI.settingsFrame:GetScale())
        picker.title:SetText(copy and Upper(Text("copyFromProfile")) or Upper(Text("chooseProfile")))
        pickerHelp:SetText(copy and Text("chooseProfileToCopyPrompt", { name = ProfileLabel(target) })
            or Text("chooseProfileToUseHelp"))
        local names = {}
        for _, name in ipairs(Profiles.Names()) do
            if not copy or name ~= target then names[#names + 1] = name end
        end
        for index, name in ipairs(names) do
            local row = profileRows[index]
            if not row then
                row = UI.Button(pickerList, "", 0, (index - 1) * 36, 452, 30)
                row.text:SetWidth(430)
                UI.NoWrap(row.text)
                row:SetScript("OnClick", function(self)
                    local sourceName, targetName = self.profileName, picker.target
                    local copying = picker.copying
                    picker:Hide()
                    if type(Profiles.store.saved[sourceName]) ~= "table" then
                        Settings.Say(Text("profileUnavailable"))
                        return
                    end
                    if not copying then
                        Profiles.Use(sourceName)
                        Settings.ShowSection("Profiles & Sharing")
                        return
                    end
                    -- Capture the chosen source, not a pooled row that can
                    -- be reassigned before the confirmation is accepted.
                    local source = UI.Clone(Profiles.store.saved[sourceName])
                    UI.Dialog(Text("replaceProfileSettings"), Text("replaceProfilePrompt",
                        { target = targetName, source = sourceName }), {
                        primary = Text("replace"),
                        onAccept = function()
                            if state.profile ~= targetName or not Profiles.store.saved[targetName] then
                                Settings.Say(Text("activeProfileChanged"))
                                return
                            end
                            Profiles.store.saved[targetName] = source
                            Profiles.Use(targetName)
                            Settings.ShowSection("Profiles & Sharing")
                            Settings.Say(Text("profileCopied", { source = ProfileLabel(sourceName), target = ProfileLabel(targetName) }))
                        end,
                    })
                end)
                profileRows[index] = row
            end
            row.profileName = name
            row.text:SetText(ProfileLabel(name) .. (name == target and "  (" .. Text("active") .. ")" or ""))
            row:SetBackdropBorderColor(unpack(name == target and GOLD or UI.BUTTON_BORDER))
            row:Show()
        end
        for index = #names + 1, #profileRows do
            profileRows[index].profileName = nil
            profileRows[index]:Hide()
        end
        picker.target, picker.copying = target, copy
        UI.SetVisible(pickerEmpty, #names == 0)
        local height = math.max(260, #names * 36)
        pickerList:SetHeight(height)
        pickerScroll:SetVerticalScroll(0)
        UI.ClampScroll(pickerScroll, height, 260)
        RefreshProfileHitRects()
        picker:Show()
        picker:Raise()
    end
    UI.Label(body, Upper(Text("activeProfile")), 0, 0, 640, 11, GOLD)
    local active = UI.Label(body, "", 0, 28, 420, 12)
    UI.NoWrap(active)
    UI.Button(body, Text("chooseProfile") .. "...", 438, 22, 210, 28, function()
        OpenProfiles(false)
    end)
    UI.Label(body, Text("profileAutoSaveHelp"), 0, 54, 648, 10, MUTED)
    UI.Label(body, Upper(Text("profileAppliesTo")), 0, 88, 400, 11, GOLD)
    Settings.Choices(body, { { "character", Text("thisCharacter") }, { "account", Text("thisAccount") } }, 0, 110, 210, 2,
        function() return state.profileScope end,
        function(scope) state.profileScope = scope; Profiles.Bind(state.profile) end)
    UI.Label(body, Text("profileScopeHelp"),
        0, 148, 648, 10, MUTED)
    UI.Button(body, Text("newProfile") .. "...", 0, 196, 210, 30, function()
        UI.Dialog(Text("newProfile"), Text("newProfilePrompt"), {
            box = "", singleLine = true, primary = Text("create"),
            validate = function(value)
                local name = Settings.Trim(value)
                if name == "" or #name > 40 or name:find("[%c|]") then return Text("profileNameValidation") end
                if Profiles.store.saved[name] then return Text("profileAlreadyExists") end
            end,
            onAccept = function(value)
                local name = Settings.Trim(value)
                Profiles.store.saved[name] = Profiles.Capture()
                Profiles.Use(name)
                Settings.ShowSection("Profiles & Sharing")
            end,
        })
    end)
    UI.Button(body, Text("copyFromButton"), 218, 196, 210, 30, function()
        OpenProfiles(true)
    end)
    UI.Button(body, Text("deleteProfile"), 436, 196, 210, 30, function()
        local name = state.profile
        if name == "Default" then Settings.Say(Text("defaultProfileProtected")); return end
        UI.Dialog(Text("deleteProfile"), Text("deleteProfilePrompt", { name = name }), {
            primary = Text("delete"), onAccept = function()
                Profiles.store.saved[name] = nil
                for key, assigned in pairs(Profiles.store.characters) do
                    if assigned == name then Profiles.store.characters[key] = nil end
                end
                if Profiles.store.account == name then Profiles.store.account = "Default" end
                Profiles.Use("Default")
                Settings.ShowSection("Profiles & Sharing")
            end,
        })
    end)
    UI.Label(body, Upper(Text("shareThemeOrProfile")), 0, 250, 400, 11, GOLD)
    local exportTheme = UI.Button(body, Text("exportCurrentTheme") .. "...", 0, 274, 156, 30, function()
        local code = "ASHT1:" .. Sync.Codec.Encode({ name = state.theme or "Imported theme", appearance = UI.CaptureTheme() })
        UI.Dialog(Text("exportTheme"), Text("exportThemePrompt"), { box = code, largeBox = true })
    end)
    UI.FitFooter(exportTheme.text, 14)
    UI.Button(body, Text("importTheme") .. "...", 164, 274, 156, 30, function()
        local imported
        UI.Dialog(Text("importTheme"), Text("importThemePrompt"), {
            box = "", largeBox = true, primary = Text("import"),
            validate = function(code)
                local ok, result = pcall(function()
                    code = code:gsub("%s+", "")
                    if code:sub(1, 6) ~= "ASHT1:" then error(Text("expectedThemeCode")) end
                    local packet = Sync.Codec.Decode(code:sub(7))
                    if type(packet) ~= "table" or type(packet.name) ~= "string" or packet.name == ""
                        then error(Text("invalidThemeName")) end
                    local name, problem = Settings.CheckThemeName(packet.name)
                    if not name then error(problem) end
                    return { name = name, appearance = UI.ValidAppearance(packet.appearance) }
                end)
                if not ok then return Settings.CleanError(result) end
                imported = result
            end,
            onAccept = function()
                UI.nextThemeId = UI.nextThemeId + 1
                imported.id = UI.nextThemeId
                UI.customThemes[#UI.customThemes + 1] = imported
                UI.ApplyCustomTheme(imported)
                Settings.Persist()
                Settings.Say(Text("themeImported"))
            end,
        })
    end)
    UI.Button(body, Text("exportProfile") .. "...", 328, 274, 156, 30, function()
        local ok, code = pcall(Profiles.Export)
        if not ok then Settings.Say(Settings.CleanError(code)); return end
        UI.Dialog(Text("exportProfile"), Text("exportProfilePrompt"), { box = code, largeBox = true })
    end)
    UI.Button(body, Text("importProfile") .. "...", 492, 274, 156, 30, function()
        local imported
        UI.Dialog(Text("importProfile"), Text("importProfilePrompt"), {
            box = "", largeBox = true, primary = Text("continue"),
            validate = function(code)
                local ok, result = pcall(Profiles.DecodeShare, code)
                if not ok then return Settings.CleanError(result) end
                imported = result
            end,
            onAccept = function()
                UI.Dialog(Text("nameImportedProfile"), Text("nameImportedProfilePrompt"), {
                    box = imported.name, singleLine = true, primary = Text("import"),
                    validate = function(value)
                        local name = Settings.Trim(value)
                        if name == "" or #name > 40 or name:find("[%c|]") then
                            return Text("profileNameValidation")
                        end
                        if Profiles.store.saved[name] then return Text("profileAlreadyExists") end
                    end,
                    onAccept = function(value)
                        local name = Settings.Trim(value)
                        Profiles.store.saved[name] = imported.profile
                        Profiles.Use(name)
                        Settings.Persist()
                        Settings.ShowSection("Profiles & Sharing")
                        Settings.Say(Text("profileImported"))
                    end,
                })
            end,
        })
    end)
    UI.Label(body, Text("profileSharingHelp"),
        0, 320, 648, 10, MUTED)
    body.Refresh = function() active:SetText(ProfileLabel(state.profile)) end
    local targets = {
        [Text("chooseProfile")] = { 438, 22, 210, 28 },
        [Text("profileAppliesTo")] = { 0, 88, 430, 50 },
        [Text("newProfile")] = { 0, 196, 210, 30 }, [Text("copyFromProfile")] = { 218, 196, 210, 30 },
        [Text("deleteProfile")] = { 436, 196, 210, 30 }, [Text("exportCurrentTheme")] = { 0, 274, 156, 30 },
        [Text("importTheme")] = { 164, 274, 156, 30 }, [Text("exportProfile")] = { 328, 274, 156, 30 },
        [Text("importProfile")] = { 492, 274, 156, 30 },
    }
    body.SearchTarget = function(label)
        local area = targets[label]
        if area then return Settings.SearchArea(body, unpack(area)) end
    end
end

local function BuildSync(body)
    local page = body
    local pageScroll
    pageScroll, body = UI.Scroll(page, "AshoholicSyncPage", 0, 0, 664, 420)
    pageScroll:EnableMouseWheel(true)
    pageScroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local categories = Data.Schema.SYNC_CATEGORIES
    local full, expanded, recipientsExpanded = true, false, false
    local selected, categoryButtons, categoryDescriptions = {}, {}, {}
    local recipients = {}
    local RefreshSummary
    for index = 1, #categories do selected[index] = true end
    local function Selection()
        if full then return nil end
        local parts = {}
        for index = 1, #categories do parts[index] = selected[index] and "1" or "0" end
        return table.concat(parts)
    end
    local function Position(widget, x, y)
        widget:ClearAllPoints()
        widget:SetPoint("TOPLEFT", x, -y)
    end
    -- Both the manager and picker use the same saved-account groupings.
    -- An ambiguous name belongs in Unknown account, not an assumed owner.
    local function BuildPeerGroups()
        local trustedPeers = Data.GetTrustedPeers()
        local groups, byAccount, entries = {}, {}, {}
        for _, account in ipairs(UI.ReadModel().accounts) do
            if not account.isCurrent then
                local group = { key = account.id, name = account.name, entries = {} }
                groups[#groups + 1] = group
                byAccount[account.id] = group
            end
            for _, character in ipairs(account.characters) do
                local target = character.name .. "-" .. character.realm
                local key = CharacterPeerKey(character)
                if key then
                    local entry = entries[key]
                    if not entry then
                        entry = { key = key, owners = {}, ownerCount = 0 }
                        entries[key] = entry
                    end
                    if not entry.owners[account.id] then
                        entry.owners[account.id] = true
                        entry.ownerCount = entry.ownerCount + 1
                        entry.owner = account.id
                    end
                    if not account.isCurrent then
                        entry.known = true
                        entry.target = entry.target or target
                    end
                elseif not account.isCurrent then
                    local group = byAccount[account.id]
                    group.entries[#group.entries + 1] = { display = character.name, invalid = true }
                end
            end
        end
        local unknown = { key = false, name = Text("unknownAccount"), entries = {} }
        for key, name in pairs(trustedPeers) do
            local entry = entries[key] or { key = key, owners = {}, ownerCount = 0 }
            entry.target, entry.trusted = name, true
            entries[key] = entry
        end
        for _, entry in pairs(entries) do
            if entry.known or entry.trusted then
                local group = entry.ownerCount == 1 and byAccount[entry.owner] or nil
                group = group or unknown
                entry.display = Sync.DisplayPeer(entry.target)
                group.entries[#group.entries + 1] = entry
            end
        end
        table.sort(groups, function(left, right)
            local a, b = string.lower(left.name), string.lower(right.name)
            if a == b then return left.key < right.key end
            return a < b
        end)
        groups[#groups + 1] = unknown
        for _, group in ipairs(groups) do
            table.sort(group.entries, function(left, right)
                local a, b = string.lower(left.display), string.lower(right.display)
                if a == b then return left.display < right.display end
                return a < b
            end)
        end
        return groups
    end
    UI.Label(body, Upper(Text("syncStepTrust")), 0, 0, 650, 11, GOLD)
    UI.Label(body, Text("syncEnterCharacterHelp"),
        0, 20, 650, 10, MUTED)
    local inputBg = UI.Surface(body, 0, 42, 340, 28, { 0.02, 0.025, 0.035, 1 })
    local input = CreateFrame("EditBox", nil, inputBg)
    input:SetPoint("TOPLEFT", 8, -4)
    input:SetPoint("BOTTOMRIGHT", -8, 4)
    UI.ApplyEditBoxFont(input)
    input:SetAutoFocus(false)
    input:SetMaxLetters(120)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local trustPanel = UI.Surface(body, 0, 84, 636, 92)
    UI.Label(trustPanel, Upper(Text("syncStepReciprocalTrust")), 12, 10, 616, 11, TEAL)
    local reciprocal = UI.Label(trustPanel, "", 12, 32, 616, 11)
    reciprocal:SetHeight(30)
    UI.Label(trustPanel, Text("syncTrustSeparateHelp"),
        12, 70, 616, 10, MUTED)
    local peers = UI.Label(body, "", 0, 194, 350, 10, MUTED)
    local trustStatus = UI.Label(body, "", 460, 50, 180, 10, MUTED)
    local review, RefreshReview
    local picker, pickerNotice, RefreshPicker, OpenRecipientPicker
    UI.Label(body, Upper(Text("syncStepChooseRecipients")), 0, 238, 650, 11, GOLD)
    local recipientButton = UI.Button(body, Text("chooseCharacters") .. "...", 0, 260, 260, 30, function()
        OpenRecipientPicker()
    end)
    local recipientCount = UI.Label(body, Text("noCharactersSelected"), 272, 268, 360, 11, MUTED)
    local actionError, Run
    UI.Label(body, Upper(Text("syncStepChooseData")), 0, 322, 330, 11, GOLD)
    UI.Label(body, Text("syncSameCategoriesBothWays"), 350, 322, 290, 10, TEAL)
    local fullButton = UI.Button(body, Text("fullSync"), 0, 344, 312, 54, function()
        full = true
        RefreshSummary()
    end)
    local customButton = UI.Button(body, Text("custom"), 324, 344, 312, 54, function()
        full = false
        RefreshSummary()
    end)
    -- Center each title in its own line, above the explanatory text.
    for _, button in ipairs({ fullButton, customButton }) do
        button.text:ClearAllPoints()
        button.text:SetPoint("LEFT", button, "TOPLEFT", 9, -14)
    end
    UI.Label(fullButton, Text("fullSyncHelp"), 9, 32, 296, 10, MUTED)
    UI.Label(customButton, Text("customSyncHelp"), 9, 32, 296, 10, MUTED)
    local custom = UI.Surface(body, 0, 410, 636, 354)
    UI.Label(custom, Text("syncIncludeInExchange"), 12, 12, 350, 11, MUTED)
    local toggleAll = UI.Button(custom, Text("clearSelection"), 472, 6, 152, 26, function()
        local all = true
        for index = 1, #categories do if not selected[index] then all = false end end
        for index = 1, #categories do selected[index] = not all end
        RefreshSummary()
    end)
    for index, category in ipairs(categories) do
        local categoryIndex = index
        local x, y = 12 + ((index - 1) % 2) * 310, 44 + math.floor((index - 1) / 2) * 48
        local button = UI.Button(custom, "", x, y, 300, 25, function()
            selected[categoryIndex] = not selected[categoryIndex]
            RefreshSummary()
        end)
        UI.AddCheckbox(button)
        categoryButtons[index] = button
        local description = UI.Label(custom, CategoryDescription(category), x + 8, y + 28, 290, 9, MUTED)
        description:SetHeight(18)
        categoryDescriptions[index] = description
    end
    local identityHelp = UI.Label(custom, Text("syncIdentityHelp"), 12, 298, 616, 10, MUTED)
    identityHelp:SetHeight(42)
    local reviewHeading = UI.Label(body, Upper(Text("syncStepReview")), 0, 0, 640, 11, GOLD)
    local summary = UI.Surface(body, 0, 0, 636, 230)
    UI.Label(summary, Text("syncExchangeSummary"), 14, 12, 440, 13, GOLD)
    local summaryDirection = UI.Label(summary, Upper(Text("syncBothDirections")), 490, 14, 140, 10, TEAL)
    UI.Label(summary, Text("with"), 14, 42, 105, 11, MUTED)
    local summaryRecipient = UI.Label(summary, "", 124, 42, 500, 11)
    local recipientDetails = UI.Button(summary, Text("showSelectedCharacters"), 14, 0, 260, 26, function()
        recipientsExpanded = not recipientsExpanded
        RefreshSummary()
    end)
    local recipientList = UI.Label(summary, "", 14, 0, 610, 10, MUTED)
    local includesLabel = UI.Label(summary, Text("includes"), 14, 66, 105, 11, MUTED)
    local summaryIncludes = UI.Label(summary, "", 124, 66, 500, 11)
    local namesLabel = UI.Label(summary, Text("accountNames"), 14, 90, 105, 11, MUTED)
    local summaryNames = UI.Label(summary, "", 124, 90, 500, 11, GOLD)
    local details = UI.Button(summary, Text("showIncludedCategories"), 14, 114, 260, 26, function()
        expanded = not expanded
        RefreshSummary()
    end)
    local categoryList = UI.Label(summary, "", 14, 146, 610, 10, MUTED)
    local aliasHelp = UI.Label(summary, Text("syncOutgoingNamesHelp"), 14, 0, 610, 10, MUTED)
    local preservation = UI.Label(summary, "", 14, 0, 610, 10, MUTED)
    local actionHint = UI.Label(body, "", 0, 0, 640, 10, MUTED)
    local startButton, progressHeading, openMonitorButton
    local OpenTransferMonitor
    local function SelectedTargets()
        local targets, trusted = {}, Data.GetTrustedPeers()
        for key in pairs(recipients) do
            if trusted[key] then targets[#targets + 1] = trusted[key] end
        end
        table.sort(targets)
        return targets
    end
    local function StartSelected()
        local trusted = Data.GetTrustedPeers()
        for key in pairs(recipients) do
            if not trusted[key] then
                error(Text("syncSelectedPeerNoLongerTrusted"))
            end
        end
        local targets = SelectedTargets()
        if #targets == 0 then error(Text("syncChooseTrustedCharacter")) end
        local selection, failures = Selection(), {}
        Data.Schema.ValidateSyncSelection(selection)
        for _, name in ipairs(targets) do
            local ok, problem = pcall(Sync.Start, name, selection)
            if not ok then
                failures[#failures + 1] = Sync.DisplayPeer(name) .. ": " .. Settings.CleanError(problem)
            end
        end
        if #failures > 0 then error(Text("syncStartFailures", { failures = table.concat(failures, "; ") })) end
    end
    -- Both scrollbars need their own gutter inside the outer page's clipped
    -- width. The progress scrollbar must not extend into the outer scrollbar.
    local transferScroll, transferBody = UI.Scroll(body, "AshoholicSyncTransfers", 0, 220, 630, 154)
    transferScroll:EnableMouseWheel(true)
    transferScroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local noTransfers = UI.Label(transferBody, Text("noExchangesThisSession"), 8, 8, 590, 11, MUTED)
    local progress = UI.Label(body, "", 0, 380, 650, 10, TEAL)
    progress:SetHeight(38)
    local transferRows = {}
    local transferTop = 220
    local monitor, monitorStatus, monitorScroll, monitorBody, noMonitorTransfers
    local monitorRows = {}
    local RefreshStatus, DirectionText

    local function ClockText(seconds)
        seconds = math.max(0, math.ceil(seconds))
        return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
    end

    local function TransferDetail(transfer)
        local detail = transfer.error and (Text("errorLabel") .. ": " .. Settings.CleanError(transfer.error))
            or transfer.cancel or transfer.diagnostic or Text("waitingForExchangeActivity")
        if transfer.receiveStalledSeconds and not transfer.error and not transfer.cancel then
            detail = Text("syncNoNewChunks", { time = ClockText(math.floor(transfer.receiveStalledSeconds)) })
        end
        if transfer.probeQueuePosition then
            detail = Text("syncVersionCheckQueued", { position = transfer.probeQueuePosition })
        end
        if transfer.cancelSeconds then
            detail = detail .. " " .. Text("syncConfirmationTimeout", { time = ClockText(transfer.cancelSeconds) })
        end
        if transfer.receiveWaitKind == "idle timeout" and transfer.receiveStalledSeconds then
            detail = Text("syncReceiveIdleTimeout", { time = ClockText(transfer.receiveWaitSeconds) }) .. " " .. detail
        end
        if transfer.elapsedSeconds then
            detail = Text("syncElapsed", { time = ClockText(math.floor(transfer.elapsedSeconds)) }) .. "  /  " .. detail
        end
        return detail
    end

    -- Restrict mouse input to the intersection of both scroll viewports.
    local function RefreshTransferHitRects()
        local pageOffset, offset = pageScroll:GetVerticalScroll(), transferScroll:GetVerticalScroll()
        local visibleTop = math.max(offset, offset + pageOffset - transferTop)
        local visibleBottom = math.min(offset + 154, offset + pageOffset + pageScroll:GetHeight() - transferTop)
        for index, row in ipairs(transferRows) do
            if row:IsShown() then
                local top = (index - 1) * 116
                ClipScrollMouse(row, top, 112, visibleTop, visibleBottom)
                for _, button in ipairs({ row.cancel, row.retry, row.fallback }) do
                    ClipScrollMouse(button, top + 5, 28, visibleTop, visibleBottom)
                end
            end
        end
    end
    local function OnScrollChanged()
        -- A tooltip can otherwise remain open after its owner scrolls away.
        for _, row in ipairs(transferRows) do
            if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
        end
        RefreshTransferHitRects()
    end
    pageScroll:HookScript("OnVerticalScroll", OnScrollChanged)
    transferScroll:HookScript("OnVerticalScroll", OnScrollChanged)

    local function NewTransferRow(parent, monitorMode, rowScroll)
        local rowWidth = monitorMode and 840 or 596
        local rowHeight = monitorMode and 132 or 112
        local row = UI.Surface(parent, 0, 0, rowWidth, rowHeight)
        local dataWidth = monitorMode and rowWidth - 200 or 480
        row.name = UI.Label(row, "", 8, 6, monitorMode and rowWidth - 220 or 380,
            monitorMode and 12 or 11, GOLD)
        row.send = UI.Label(row, "", 8, monitorMode and 28 or 26, dataWidth, monitorMode and 11 or 10)
        row.sendBar = UI.Progress(row, 8, monitorMode and 45 or 42, dataWidth)
        row.receive = UI.Label(row, "", 8, monitorMode and 62 or 53, dataWidth, monitorMode and 11 or 10)
        row.receiveBar = UI.Progress(row, 8, monitorMode and 79 or 69, dataWidth)
        row.detail = UI.Label(row, "", 8, monitorMode and 96 or 81,
            monitorMode and rowWidth - 16 or 578, 10, MUTED)
        row.detail:SetHeight(monitorMode and 28 or 24)
        row.cancel = UI.Button(row, Text("cancel"), 488, 5, 96, 28, function()
            if row.target then Run(Sync.Cancel, row.target) end
        end)
        row.retry = UI.Button(row, Text("retry"), 396, 5, 78, 28, function()
            if row.target then
                Run(function(target) Sync.Start(target, row.selection) end, row.target)
            end
        end)
        row.fallback = UI.Button(row, Text("sendAnyway"), 478, 5, 106, 28, function()
            local target = row.target
            if not target then return end
            UI.Dialog(Text("syncWithoutReply"), Text("syncWithoutReplyPrompt",
                { character = Sync.DisplayPeer(target):gsub("|", "||") }), {
                primary = Text("sendAnyway"),
                onAccept = function() Run(Sync.StartWithoutReply, target) end,
            })
        end)
        if monitorMode then
            row.cancel:ClearAllPoints()
            row.cancel:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -5)
            row.retry:ClearAllPoints()
            row.retry:SetPoint("RIGHT", row.cancel, "LEFT", -8, 0)
            row.fallback:ClearAllPoints()
            row.fallback:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -5)
        end
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(rowScroll, delta) end)
        for _, button in ipairs({ row.cancel, row.retry, row.fallback }) do
            button:EnableMouseWheel(true)
            button:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(rowScroll, delta) end)
        end
        UI.TipProvider(row, function()
            UI.TipTitle(row.target and Sync.DisplayPeer(row.target) or Text("syncExchange"))
            if row.diagnostic then UI.TipLine(row.diagnostic, nil, MUTED) end
            if row.error then UI.TipLine(Text("errorLabel"), row.error) end
            if row.cancellation then UI.TipLine(row.cancellation, nil, MUTED) end
        end)
        return row
    end

    local function LayoutMonitorRow(row, width)
        row:SetWidth(width)
        row.name:SetWidth(width - 220)
        local dataWidth = width - 32
        row.send:SetWidth(dataWidth)
        row.sendBar:SetWidth(dataWidth)
        row.sendBar.fullWidth = dataWidth
        row.receive:SetWidth(dataWidth)
        row.receiveBar:SetWidth(dataWidth)
        row.receiveBar.fullWidth = dataWidth
        row.detail:SetWidth(width - 16)
    end

    local function RefreshMonitorHitRects()
        if not monitorScroll then return end
        local visibleTop = monitorScroll:GetVerticalScroll()
        local visibleBottom = visibleTop + monitorScroll:GetHeight()
        for index, row in ipairs(monitorRows) do
            if row:IsShown() then
                local top = (index - 1) * 142
                ClipScrollMouse(row, top, 132, visibleTop, visibleBottom)
                for _, button in ipairs({ row.cancel, row.retry, row.fallback }) do
                    ClipScrollMouse(button, top + 5, 28, visibleTop, visibleBottom)
                end
            end
        end
    end

    local function RefreshMonitor(transfers, status)
        if not monitor then return end
        monitorStatus:SetText(status)
        for index, transfer in ipairs(transfers) do
            local row = monitorRows[index] or NewTransferRow(monitorBody, true, monitorScroll)
            monitorRows[index] = row
            row.target, row.diagnostic, row.error, row.cancellation =
                transfer.target, transfer.diagnostic, transfer.error, transfer.cancel
            row.selection = transfer.selection
            row.sent, row.sendTotal = transfer.sent, transfer.sendTotal
            row.received, row.receiveTotal = transfer.received, transfer.receiveTotal
            row.name:SetText(Sync.DisplayPeer(transfer.target):gsub("|", "||")
                .. "  /  " .. (transfer.selection and Text("customSync") or Text("fullSync")))
            row.send:SetText(DirectionText(Text("syncSending"), transfer.send, transfer.sent,
                transfer.sendTotal, transfer.sendSeconds, transfer.sendWaitSeconds, transfer.sendWaitKind))
            row.receive:SetText(DirectionText(Text("syncReceiving"), transfer.receive, transfer.received,
                transfer.receiveTotal, transfer.receiveSeconds, transfer.receiveWaitSeconds, transfer.receiveWaitKind))
            row.detail:SetText(TransferDetail(transfer))
            UI.SetVisible(row.cancel, transfer.active and not transfer.cancel)
            UI.SetVisible(row.retry, transfer.canRetry and not transfer.active)
            UI.SetVisible(row.fallback, transfer.canFallback and not transfer.active)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 8, -((index - 1) * 142))
            row:Show()
            LayoutMonitorRow(row, monitorBody:GetWidth() - 16)
            UI.SetProgress(row.sendBar, row.sent, row.sendTotal)
            UI.SetProgress(row.receiveBar, row.received, row.receiveTotal)
            UI.RefreshTip(row)
        end
        for index = #transfers + 1, #monitorRows do monitorRows[index]:Hide() end
        UI.SetVisible(noMonitorTransfers, #transfers == 0)
        local height = #transfers * 142
        monitorBody:SetHeight(math.max(monitorScroll:GetHeight(), height))
        UI.ClampScroll(monitorScroll, height, monitorScroll:GetHeight())
        RefreshMonitorHitRects()
    end

    local function BuildTransferMonitor()
        local defaultWidth, defaultHeight = 900, 580
        local maxWidth = math.max(620, UIParent:GetWidth() - 32)
        local maxHeight = math.max(400, UIParent:GetHeight() - 32)
        defaultWidth, defaultHeight = math.min(defaultWidth, maxWidth), math.min(defaultHeight, maxHeight)
        monitor = UI.Popup("AshoholicSyncMonitor", defaultWidth, defaultHeight)
        monitor:SetResizable(true)
        monitor:SetMinResize(620, 400)
        monitor:SetMaxResize(maxWidth, maxHeight)
        monitor.resizeHandles = {}
        monitor:RegisterForDrag()
        monitor:SetScript("OnDragStart", nil)
        monitor:SetScript("OnDragStop", nil)

        monitor.dragHandle = CreateFrame("Frame", nil, monitor)
        monitor.dragHandle:SetPoint("TOPLEFT")
        monitor.dragHandle:SetPoint("TOPRIGHT", -50, 0)
        monitor.dragHandle:SetHeight(44)
        monitor.dragHandle:EnableMouse(true)
        monitor.dragHandle:RegisterForDrag("LeftButton")
        monitor.dragHandle:SetScript("OnDragStart", function() monitor:StartMoving() end)
        monitor.dragHandle:SetScript("OnDragStop", function() monitor:StopMovingOrSizing() end)

        UI.Label(monitor, Upper(Text("syncTransferMonitor")), 18, 14, 680, 16, GOLD)
        UI.Label(monitor, Text("syncTransferMonitorHelp"),
            18, 40, 760, 10, MUTED)
        local close = UI.Button(monitor, "X", 0, 0, 28, 26, function() monitor:Hide() end)
        close:ClearAllPoints()
        close:SetPoint("TOPRIGHT", -16, -12)
        UI.Tip(close, Text("closeWindow"))

        monitorStatus = UI.Label(monitor, "", 18, 67, defaultWidth - 54, 10, TEAL)
        monitorStatus:SetHeight(28)
        monitorScroll, monitorBody = UI.Scroll(monitor, "AshoholicSyncMonitorScroll",
            18, 102, defaultWidth - 36, defaultHeight - 120)
        monitorScroll:EnableMouseWheel(true)
        monitorScroll:SetScript("OnMouseWheel", UI.ScrollBy)
        monitorScroll:HookScript("OnVerticalScroll", function()
            for _, row in ipairs(monitorRows) do
                if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
            end
            RefreshMonitorHitRects()
        end)
        noMonitorTransfers = UI.Label(monitorBody, Text("noExchangesThisSession"), 12, 12,
            monitorBody:GetWidth() - 24, 12, MUTED)

        local function LayoutMonitor()
            if not monitorScroll then return end
            monitorStatus:SetWidth(monitor:GetWidth() - 54)
            monitorScroll:ClearAllPoints()
            monitorScroll:SetPoint("TOPLEFT", 18, -102)
            monitorScroll:SetSize(monitor:GetWidth() - 36 - UI.SCROLLBAR_WIDTH,
                monitor:GetHeight() - 120)
            monitorBody:SetWidth(monitorScroll:GetWidth())
            noMonitorTransfers:SetWidth(monitorBody:GetWidth() - 24)
            for _, row in ipairs(monitorRows) do
                LayoutMonitorRow(row, monitorBody:GetWidth() - 16)
                UI.SetProgress(row.sendBar, row.sent, row.sendTotal)
                UI.SetProgress(row.receiveBar, row.received, row.receiveTotal)
            end
            RefreshMonitorHitRects()
        end
        monitor:SetScript("OnSizeChanged", LayoutMonitor)
        monitor:SetScript("OnHide", function() monitor:StopMovingOrSizing() end)
        local elapsed = 0
        monitor:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= 0.5 then elapsed = 0; RefreshStatus() end
        end)
        for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
            local resizeCorner = corner
            local handle = CreateFrame("Button", nil, monitor)
            handle:SetSize(16, 16)
            handle:SetPoint(resizeCorner, monitor, resizeCorner)
            handle:SetFrameLevel(monitor:GetFrameLevel() + 5)
            handle:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            handle:SetScript("OnMouseDown", function(_, button)
                if button == "RightButton" then
                    monitor:StopMovingOrSizing()
                    monitor:SetSize(defaultWidth, defaultHeight)
                elseif button == "LeftButton" then
                    monitor:StartSizing(resizeCorner)
                end
            end)
            handle:SetScript("OnMouseUp", function(_, button)
                if button == "LeftButton" then monitor:StopMovingOrSizing() end
            end)
            UI.Tip(handle, Text("resizeMonitor"), Text("resizeMonitorHelp"))
            UI.ResizeGrip(handle, resizeCorner)
            monitor.resizeHandles[#monitor.resizeHandles + 1] = handle
        end
        LayoutMonitor()
    end

    OpenTransferMonitor = function()
        if not monitor then BuildTransferMonitor() end
        monitor:Show()
        monitor:Raise()
        RefreshStatus()
    end

    DirectionText = function(label, status, count, total, seconds, waitSeconds, waitKind)
        -- The sync engine reports English state words; translate them here.
        local text = label .. ": " .. (status and Sync.StateLabel(status) or Text("notObserved"))
        if count and total then text = text .. "  /  " .. count .. "/" .. total .. " " .. Text("chunks") end
        if waitSeconds and waitKind ~= "idle timeout" then
            text = text .. "  /  " .. Sync.WaitLabel(waitKind) .. " " .. Text("inDuration", { time = ClockText(waitSeconds) })
        elseif seconds then
            text = text .. "  /  ~" .. UI.RemainingTime(seconds)
        end
        return text
    end

    local function RefreshPeers()
        local count = 0
        local trusted = Data.GetTrustedPeers()
        for _ in pairs(trusted) do count = count + 1 end
        for key in pairs(recipients) do
            if not trusted[key] then recipients[key] = nil end
        end
        peers:SetText(count == 1 and Text("trustedCharacterCount", { count = count })
            or Text("trustedCharactersCount", { count = count }))
        local name = Settings.Trim(input:GetText())
        local ok, key = pcall(Sync.PeerKey, name)
        trustStatus:SetText(name == "" and Text("enterCharacter") or not ok and Text("invalidName")
            or trusted[key] and Text("trustedHere") or Text("notTrustedHere"))
        local current
        for _, character in ipairs(UI.model.characters) do
            if character.isPlayer then current = character.name; break end
        end
        reciprocal:SetText(Text("syncReciprocalInstructions",
            { character = (current or Text("thisCharacter")):gsub("|", "||") }))
        if RefreshSummary then RefreshSummary() end
    end
    input:SetScript("OnTextChanged", RefreshPeers)
    RefreshStatus = function()
        local transfers = Sync.GetTransfers()
        -- Both lists share this order: progress, queued work, then the rest.
        local function TransferPriority(transfer)
            if transfer.active then
                if transfer.send == "Sending" or transfer.receive == "Receiving" then return 2 end
                if transfer.send == "Queued" then return 1 end
            end
            return 0
        end
        table.sort(transfers, function(left, right)
            local leftPriority, rightPriority = TransferPriority(left), TransferPriority(right)
            if leftPriority ~= rightPriority then return leftPriority > rightPriority end
            if left.progressOrder ~= right.progressOrder then
                return (left.progressOrder or 0) > (right.progressOrder or 0)
            end
            return left.key < right.key
        end)
        for index, transfer in ipairs(transfers) do
            local row = transferRows[index] or NewTransferRow(transferBody, false, transferScroll)
            transferRows[index] = row
            row.target, row.diagnostic, row.error, row.cancellation =
                transfer.target, transfer.diagnostic, transfer.error, transfer.cancel
            row.selection = transfer.selection
            row.name:SetText(Sync.DisplayPeer(transfer.target):gsub("|", "||")
                .. "  /  " .. (transfer.selection and Text("custom") or Text("fullSync")))
            row.send:SetText(DirectionText(Text("syncSend"), transfer.send, transfer.sent, transfer.sendTotal,
                transfer.sendSeconds, transfer.sendWaitSeconds, transfer.sendWaitKind))
            row.receive:SetText(DirectionText(Text("syncReceive"), transfer.receive, transfer.received,
                transfer.receiveTotal, transfer.receiveSeconds, transfer.receiveWaitSeconds, transfer.receiveWaitKind))
            UI.SetProgress(row.sendBar, transfer.sent, transfer.sendTotal)
            UI.SetProgress(row.receiveBar, transfer.received, transfer.receiveTotal)
            row.detail:SetText(TransferDetail(transfer))
            UI.SetVisible(row.cancel, transfer.active and not transfer.cancel)
            UI.SetVisible(row.retry, transfer.canRetry and not transfer.active)
            UI.SetVisible(row.fallback, transfer.canFallback and not transfer.active)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -(index - 1) * 116)
            row:Show()
            UI.RefreshTip(row)
        end
        for index = #transfers + 1, #transferRows do transferRows[index]:Hide() end
        UI.SetVisible(noTransfers, #transfers == 0)
        local height = #transfers * 116
        transferBody:SetHeight(math.max(154, height))
        UI.ClampScroll(transferScroll, height, 154)
        RefreshTransferHitRects()
        local text = Sync.GetStatus()
        if actionError then text = text .. "\n" .. Text("errorLabel") .. ": " .. actionError end
        progress:SetText(text)
        RefreshMonitor(transfers, text)
    end
    Run = function(action, argument)
        actionError = nil
        local ok, problem = pcall(action, argument)
        if not ok then
            actionError = Settings.CleanError(problem)
            Settings.Say(actionError)
            print("|cffff6060Ashoholic settings:|r " .. tostring(problem))
            RefreshStatus()
            return
        end
        input:ClearFocus()
        RefreshPeers()
        if review and review:IsShown() then RefreshReview() end
        RefreshStatus()
        Settings.Say(Text("syncStartedHelp"))
    end
    local function TrustInput()
        Run(Sync.Trust, input:GetText())
    end
    input:SetScript("OnEnterPressed", TrustInput)
    local trustButton = UI.Button(body, Text("trust"), 350, 42, 100, 28, TrustInput)
    startButton = UI.Button(body, Text("startSync"), 0, 0, 160, 32, function() Run(StartSelected) end)
    UI.Paint(startButton.text, UI.BACKGROUND)
    local manageButton = UI.Button(body, Text("manageSyncCharacters") .. "...", 376, 184, 260, 30, function()
        if not review then
            review = UI.Popup("AshoholicSyncReview", 660, 480)
            UI.Label(review, Upper(Text("manageSyncCharacters")), 18, 16, 620, 15, GOLD)
            local instructions = UI.Label(review, Text("syncPeerReviewHelp"),
                18, 42, 620, 11, MUTED)
            instructions:SetHeight(40)
            local scroll, list = UI.Scroll(review, "AshoholicSyncReviewScroll", 18, 90, 624, 318)
            scroll:EnableMouseWheel(true)
            scroll:SetScript("OnMouseWheel", UI.ScrollBy)
            local empty = UI.Label(list, Text("noKnownSyncCharacters"),
                8, 8, 570, 11, MUTED)
            local headers, rows, collapsed = {}, {}, {}
            local function RefreshReviewHitRects()
                local top = scroll:GetVerticalScroll()
                local bottom = top + scroll:GetHeight()
                for _, header in ipairs(headers) do
                    if header:IsShown() then
                        ClipScrollMouse(header, header.scrollTop, header:GetHeight(), top, bottom)
                    end
                end
                for _, row in ipairs(rows) do
                    if row:IsShown() then
                        ClipScrollMouse(row, row.scrollTop, row:GetHeight(), top, bottom)
                        ClipScrollMouse(row.action, row.scrollTop + 3, 28, top, bottom)
                    end
                end
            end
            scroll:HookScript("OnVerticalScroll", function()
                for _, row in ipairs(rows) do
                    if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
                end
                RefreshReviewHitRects()
            end)
            local function NewHeader()
                local header = UI.Button(list, "", 0, 0, 590, 30, function(self)
                    collapsed[self.groupKey] = not collapsed[self.groupKey]
                    RefreshReview()
                end)
                return header
            end
            local function NewRow()
                local row = UI.Surface(list, 0, 0, 590, 34)
                row.text = UI.Label(row, "", 12, 8, 465, 11)
                row.text:SetHeight(20)
                UI.NoWrap(row.text)
                row.action = UI.Button(row, "", 490, 3, 92, 28, function()
                    if row.target then Run(row.trusted and Sync.Untrust or Sync.Trust, row.target) end
                end)
                local function ReviewTip()
                    UI.TipTitle(Text("syncCharacter"))
                    UI.TipLine(Text("character"), row.displayTarget)
                    UI.TipLine(Text("account"), row.displayAccount, MUTED)
                    UI.TipLine(Text("syncSavedNameWarning"), nil, MUTED)
                    if not row.target then UI.TipLine(Text("invalidSyncTarget"), nil, MUTED) end
                end
                UI.TipProvider(row, ReviewTip)
                UI.TipProvider(row.action, ReviewTip)
                return row
            end
            RefreshReview = function()
                local groups = BuildPeerGroups()
                local headerCount, rowCount, y = 0, 0, 0
                for _, group in ipairs(groups) do
                    if #group.entries > 0 then
                        headerCount = headerCount + 1
                        local header = headers[headerCount] or NewHeader()
                        headers[headerCount] = header
                        header.groupKey = group.key
                        header.scrollTop = y
                        header.text:SetText((collapsed[group.key] and "+ " or "- ") .. group.name:gsub("|", "||"))
                        header:ClearAllPoints()
                        header:SetPoint("TOPLEFT", 0, -y)
                        header:Show()
                        y = y + 34
                        if not collapsed[group.key] then
                            for _, entry in ipairs(group.entries) do
                                rowCount = rowCount + 1
                                local row = rows[rowCount] or NewRow()
                                rows[rowCount] = row
                                row.target = not entry.invalid and entry.target or nil
                                row.trusted = entry.trusted
                                row.displayTarget = entry.display:gsub("|", "||")
                                row.displayAccount = group.name:gsub("|", "||")
                                row.scrollTop = y
                                row.text:SetText(row.displayTarget .. (entry.invalid and "  (" .. Text("invalidName") .. ")"
                                    or (entry.trusted and "  (" .. Text("trusted") .. ")" or "  (" .. Text("notTrusted") .. ")")))
                                row.action.text:SetText(entry.trusted and Text("remove") or Text("trust"))
                                UI.SetVisible(row.action, row.target ~= nil)
                                row:ClearAllPoints()
                                row:SetPoint("TOPLEFT", 0, -y)
                                row:Show()
                                UI.RefreshTip(row)
                                UI.RefreshTip(row.action)
                                y = y + 38
                            end
                        end
                    end
                end
                for index = headerCount + 1, #headers do headers[index]:Hide() end
                for index = rowCount + 1, #rows do rows[index]:Hide() end
                UI.SetVisible(empty, headerCount == 0)
                local height = math.max(318, y)
                list:SetHeight(height)
                UI.ClampScroll(scroll, height, 318)
                RefreshReviewHitRects()
            end
            UI.Button(review, Text("close"), 500, 428, 142, 30, function() review:Hide() end)
            body:HookScript("OnHide", function() review:Hide() end)
        end
        review:SetScale(UI.settingsFrame:GetScale())
        review:Show()
        RefreshReview()
        review:Raise()
    end)
    local draftRecipients = {}
    local function CheckPickerAvailability()
        local started, problem = Sync.CheckPresence()
        problem = addon.Locale.Message(problem)
        if not started then
            if picker.presenceProblem ~= problem then pickerNotice:SetText(problem) end
            picker.presenceProblem = problem
        elseif picker.presenceProblem then
            if pickerNotice:GetText() == picker.presenceProblem then pickerNotice:SetText("") end
            picker.presenceProblem = nil
        end
    end
    OpenRecipientPicker = function()
        draftRecipients = {}
        for key in pairs(recipients) do draftRecipients[key] = true end
        if not picker then
            picker = UI.Popup("AshoholicSyncPicker", 660, 460)
            UI.Label(picker, Upper(Text("chooseSyncCharacters")), 18, 16, 620, 15, GOLD)
            local hint = UI.Label(picker, Text("syncChooseCharactersHelp"), 18, 42, 620, 11, MUTED)
            hint:SetHeight(36)
            local scroll, list = UI.Scroll(picker, "AshoholicSyncPickerScroll", 18, 86, 624, 300)
            scroll:EnableMouseWheel(true)
            scroll:SetScript("OnMouseWheel", UI.ScrollBy)
            local empty = UI.Label(list, Text("noTrustedCharacters"), 8, 8, 570, 11, MUTED)
            pickerNotice = UI.Label(picker, "", 18, 390, 620, 10, MUTED)
            local headers, rows, collapsed = {}, {}, {}
            local function RefreshPickerHitRects()
                local top = scroll:GetVerticalScroll()
                for _, row in ipairs(rows) do
                    if row:IsShown() then
                        ClipScrollMouse(row, row.pickerTop, 30, top, top + 300)
                    end
                end
                for _, header in ipairs(headers) do
                    if header:IsShown() then
                        ClipScrollMouse(header, header.pickerTop, 30, top, top + 300)
                    end
                end
            end
            scroll:HookScript("OnVerticalScroll", function()
                for _, row in ipairs(rows) do
                    if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
                end
                RefreshPickerHitRects()
            end)
            local function NewHeader()
                local header = UI.Button(list, "", 0, 0, 590, 30, function(self)
                    collapsed[self.groupKey] = not collapsed[self.groupKey]
                    RefreshPicker()
                end)
                header:EnableMouseWheel(true)
                header:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(scroll, delta) end)
                return header
            end
            local function NewRow()
                local row = UI.Button(list, "", 0, 0, 590, 30, function(self)
                    draftRecipients[self.peerKey] = not draftRecipients[self.peerKey] or nil
                    RefreshPicker()
                end)
                UI.AddCheckbox(row)
                row.text:SetWidth(460)
                -- A dark, self-contained badge keeps green status legible even
                -- when the surrounding theme also uses green.
                local badge = CreateFrame("Frame", nil, row)
                badge:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                badge:SetSize(74, 22)
                badge:SetBackdrop(UI.Backdrop(1))
                badge:SetBackdropColor(0.02, 0.11, 0.055, 1)
                badge:SetBackdropBorderColor(0.25, 0.75, 0.4, 1)
                badge:SetFrameLevel(row:GetFrameLevel() + 1)
                local badgeText = UI.Label(badge, Text("onlineStatus"), 0, 0, 64, 10, { 0.72, 1, 0.77, 1 }, "hint")
                badgeText:ClearAllPoints()
                badgeText:SetPoint("CENTER", badge, "CENTER", 0, 0)
                badgeText:SetJustifyH("CENTER")
                badgeText:SetJustifyV("MIDDLE")
                row.onlineBadge, row.onlineText = badge, badgeText
                row:EnableMouseWheel(true)
                row:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(scroll, delta) end)
                UI.TipProvider(row, function()
                    UI.TipTitle(Text("trustedCharacter"))
                    UI.TipLine(Text("character"), row.peerTarget)
                    UI.TipLine(Text("account"), row.peerAccount, MUTED)
                    if Data.IsSyncPeerResponsive(row.peerKey) then
                        UI.TipLine(Text("availability"), Text("syncPeerRepliedRecently"))
                    end
                    UI.TipLine(Text("syncSavedGroupingWarning"), nil, MUTED)
                end)
                return row
            end
            RefreshPicker = function()
                local trusted, removed = Data.GetTrustedPeers(), false
                for key in pairs(draftRecipients) do
                    if not trusted[key] then draftRecipients[key], removed = nil, true end
                end
                if removed then pickerNotice:SetText(Text("syncRemovedUntrustedSelection")) end
                local headerCount, rowCount, y = 0, 0, 0
                for _, group in ipairs(BuildPeerGroups()) do
                    local hasTrusted = false
                    for _, entry in ipairs(group.entries) do
                        if entry.trusted then hasTrusted = true; break end
                    end
                    if hasTrusted then
                        headerCount = headerCount + 1
                        local header = headers[headerCount] or NewHeader()
                        headers[headerCount] = header
                        header.groupKey, header.pickerTop = group.key, y
                        header.text:SetText((collapsed[group.key] and "+ " or "- ") .. group.name:gsub("|", "||"))
                        Position(header, 0, y)
                        header:Show()
                        y = y + 34
                        if not collapsed[group.key] then
                            for _, entry in ipairs(group.entries) do
                                if entry.trusted then
                                    rowCount = rowCount + 1
                                    local row = rows[rowCount] or NewRow()
                                    rows[rowCount] = row
                                    row.peerKey, row.pickerTop = entry.key, y
                                    row.peerTarget = entry.display:gsub("|", "||")
                                    row.peerAccount = group.name:gsub("|", "||")
                                    row.text:SetText(entry.display:gsub("|", "||"))
                                    UI.SetCheckbox(row, draftRecipients[entry.key])
                                    local online = Data.IsSyncPeerOnline(entry.key)
                                    local responsive = Data.IsSyncPeerResponsive(entry.key)
                                    UI.SetVisible(row.onlineBadge, online or responsive)
                                    UI.FitFooter(row.onlineText, 16)
                                    Position(row, 0, y)
                                    row:Show()
                                    UI.RefreshTip(row)
                                    y = y + 34
                                end
                            end
                        end
                    end
                end
                for index = headerCount + 1, #headers do headers[index]:Hide() end
                for index = rowCount + 1, #rows do rows[index]:Hide() end
                UI.SetVisible(empty, headerCount == 0)
                local height = math.max(300, y)
                list:SetHeight(height)
                UI.ClampScroll(scroll, height, 300)
                RefreshPickerHitRects()
            end
            UI.Button(picker, Text("selectAll"), 18, 414, 120, 30, function()
                for key in pairs(Data.GetTrustedPeers()) do draftRecipients[key] = true end
                pickerNotice:SetText("")
                RefreshPicker()
            end)
            UI.Button(picker, Text("clearSelection"), 146, 414, 140, 30, function()
                draftRecipients = {}
                pickerNotice:SetText("")
                RefreshPicker()
            end)
            UI.Button(picker, Text("cancel"), 350, 414, 130, 30, function() picker:Hide() end)
            UI.Button(picker, Text("apply"), 490, 414, 152, 30, function()
                local trusted = Data.GetTrustedPeers()
                for key in pairs(draftRecipients) do
                    if not trusted[key] then
                        RefreshPicker()
                        return
                    end
                end
                recipients = {}
                for key in pairs(draftRecipients) do recipients[key] = true end
                recipientsExpanded = false
                picker:Hide()
                RefreshSummary()
            end)
            body:HookScript("OnHide", function() picker:Hide() end)
            picker:HookScript("OnHide", function() Sync.CancelPresenceChecks() end)
            picker:SetScript("OnUpdate", function(self, delta)
                self.presenceElapsed = self.presenceElapsed + delta
                if self.presenceElapsed >= 1 then
                    self.presenceElapsed = 0
                    CheckPickerAvailability()
                end
            end)
        end
        pickerNotice:SetText("")
        picker.presenceProblem, picker.presenceElapsed = nil, 0
        picker:SetScale(UI.settingsFrame:GetScale())
        picker:Show()
        CheckPickerAvailability()
        RefreshPicker()
        picker:Raise()
    end
    progressHeading = UI.Label(body, Upper(Text("exchangeProgress")), 0, 0, 450, 11, GOLD)
    openMonitorButton = UI.Button(body, Text("openMonitor"), 0, 0, 140, 28, function()
        OpenTransferMonitor()
    end)
    UI.Tip(openMonitorButton, Text("openTransferMonitor"), Text("openTransferMonitorHelp"))
    local function RefreshSyncPageHitRects()
        local offset = pageScroll:GetVerticalScroll()
        local top, bottom = offset, offset + pageScroll:GetHeight()
        local bodyTop = body:GetTop()
        if not bodyTop then return end
        local function Clip(widget)
            if not widget or not widget:IsShown() then return end
            local widgetTop = widget:GetTop()
            if widgetTop then
                ClipScrollMouse(widget, bodyTop - widgetTop, widget:GetHeight(), top, bottom)
            end
        end
        for _, widget in ipairs({ input, trustButton, recipientButton, recipientDetails, toggleAll,
            fullButton, customButton, manageButton, details, startButton, openMonitorButton }) do
            Clip(widget)
        end
        for _, button in ipairs(categoryButtons) do Clip(button) end
    end
    pageScroll:HookScript("OnVerticalScroll", RefreshSyncPageHitRects)
    RefreshSummary = function(narrow)
        -- Measure with the full width first. If the page overflows, reflow it
        -- once more with room for the scrollbar at the right edge.
        local width = page:GetWidth() - (narrow and 16 or 0)
        pageScroll:SetWidth(width)
        body:SetWidth(width)
        trustPanel:SetWidth(width)
        reciprocal:SetWidth(width - 24)
        Position(manageButton, width - 260, 184)
        local optionWidth = (width - 12) / 2
        fullButton:SetWidth(optionWidth)
        fullButton.text:SetWidth(optionWidth - 18)
        customButton:SetWidth(optionWidth)
        customButton.text:SetWidth(optionWidth - 18)
        Position(customButton, optionWidth + 12, 344)
        custom:SetWidth(width)
        Position(toggleAll, width - 164, 6)
        identityHelp:SetWidth(width - 24)
        local categoryWidth = (width - 34) / 2
        for _, description in ipairs(categoryDescriptions) do
            description:SetWidth(categoryWidth - 10)
        end
        summary:SetWidth(width)
        Position(summaryDirection, width - 146, 14)
        for _, label in ipairs({ summaryRecipient, summaryIncludes, summaryNames }) do
            label:SetWidth(width - 136)
        end
        for _, label in ipairs({ recipientList, categoryList, aliasHelp, preservation }) do
            label:SetWidth(width - 28)
        end
        actionHint:SetWidth(width)
        progress:SetWidth(width)
        UI.SetVisible(custom, not full)
        fullButton.text:SetText(Text("fullSync"))
        customButton.text:SetText(Text("custom"))
        UI.Paint(fullButton.text, full and GOLD or UI.STYLE.buttonText)
        UI.Paint(customButton.text, full and UI.STYLE.buttonText or GOLD)
        fullButton:SetBackdropBorderColor(unpack(full and GOLD or UI.BUTTON_BORDER))
        customButton:SetBackdropBorderColor(unpack(full and UI.BUTTON_BORDER or GOLD))
        startButton:SetBackdropColor(unpack(GOLD))
        startButton:SetBackdropBorderColor(unpack(GOLD))
        summary:SetBackdropBorderColor(unpack(GOLD))
        local titles, includeNames, all = {}, full, true
        for index, category in ipairs(categories) do
            categoryButtons[index].text:SetText(CategoryTitle(category))
            UI.SetCheckbox(categoryButtons[index], selected[index])
            if full or selected[index] then
                titles[#titles + 1] = CategoryTitle(category)
                if category.key == "names" then includeNames = true end
            end
            if not selected[index] then all = false end
        end
        toggleAll.text:SetText(all and Text("clearSelection") or Text("selectAll"))
        local targets, displayTargets = SelectedTargets(), {}
        for _, name in ipairs(targets) do
            displayTargets[#displayTargets + 1] = Sync.DisplayPeer(name):gsub("|", "||")
        end
        local manyRecipients = #targets > 3
        recipientCount:SetText(#targets == 0 and Text("noCharactersSelected")
            or Text("syncCharactersSelected", { count = #targets }))
        summaryRecipient:SetText(#targets == 0 and Text("chooseCharacters")
            or manyRecipients and Text("syncCharactersSelected", { count = #targets }) or table.concat(displayTargets, ", "))
        UI.SetVisible(recipientDetails, manyRecipients)
        UI.SetVisible(recipientList, manyRecipients and recipientsExpanded)
        recipientDetails.text:SetText(recipientsExpanded and Text("hideSelectedCharacters") or Text("showSelectedCharacters"))
        recipientList:SetText(table.concat(displayTargets, ", "))
        summaryIncludes:SetText(full and Text("allSupportedSharedData")
            or (#titles > 0 and table.concat(titles, "; ") or Text("nothingSelected")))
        local names = {}
        if includeNames then
            for id, record in pairs(Data.GetSharedAccountNames()) do
                names[#names + 1] = record.reset and (Text("resetSharedName") .. " (" .. id:sub(-8) .. ")")
                    or record.name:gsub("|", "||")
            end
            table.sort(names)
        end
        summaryNames:SetText(not includeNames and Text("notIncluded") or (#names > 0 and table.concat(names, ", ")
            or Text("noExplicitlyChosenNames")))
        UI.SetVisible(details, full)
        UI.SetVisible(categoryList, full and expanded)
        UI.SetVisible(aliasHelp, includeNames)
        details.text:SetText(expanded and Text("hideIncludedCategories") or Text("showIncludedCategories"))
        categoryList:SetText(table.concat(titles, "; "))
        preservation:SetText(full and Text("syncFullDataPrivacy") or Text("syncCustomDataPrivacy"))
        actionHint:SetText(#targets == 0 and Text("syncChooseTrustedCharacter")
            or #titles == 0 and Text("syncChooseCategory") or Text("syncKeepOnline"))
        if #titles == 0 or #targets == 0 then startButton:Disable() else startButton:Enable() end
        startButton:SetAlpha((#titles == 0 or #targets == 0) and 0.45 or 1)

        -- Size each category row before positioning the identity explanation,
        -- so additional categories or larger fonts cannot cover that text.
        local categoryY = 44
        for index = 1, #categories, 2 do
            local descriptionHeight = 18
            for column = 0, 1 do
                local description = categoryDescriptions[index + column]
                if description then
                    description:SetHeight(0)
                    descriptionHeight = math.max(descriptionHeight, description:GetStringHeight())
                end
            end
            for column = 0, 1 do
                local button, description = categoryButtons[index + column], categoryDescriptions[index + column]
                if button then
                    local x = 12 + column * (categoryWidth + 10)
                    Position(button, x, categoryY)
                    button:SetWidth(categoryWidth)
                    Position(description, x + 8, categoryY + 28)
                    description:SetHeight(descriptionHeight)
                end
            end
            categoryY = categoryY + math.max(48, 28 + descriptionHeight + 4)
        end
        Position(identityHelp, 12, categoryY + 6)
        identityHelp:SetHeight(0)
        local identityHeight = math.max(42, identityHelp:GetStringHeight())
        identityHelp:SetHeight(identityHeight)
        custom:SetHeight(math.max(354, categoryY + 6 + identityHeight + 12))

        -- Reflow only this page inside the existing Settings viewport. Font
        -- changes, long alias lists and Custom must not overlap later rows.
        local y = full and 420 or 410 + custom:GetHeight() + 20
        Position(reviewHeading, 0, y)
        y = y + 24
        Position(summary, 0, y)
        local inner = 42 + math.max(16, summaryRecipient:GetStringHeight()) + 8
        if manyRecipients then
            Position(recipientDetails, 14, inner)
            inner = inner + 34
            if recipientsExpanded then
                Position(recipientList, 14, inner)
                inner = inner + recipientList:GetStringHeight() + 10
            end
        end
        Position(includesLabel, 14, inner)
        Position(summaryIncludes, 124, inner)
        inner = inner + math.max(16, summaryIncludes:GetStringHeight()) + 8
        Position(namesLabel, 14, inner)
        Position(summaryNames, 124, inner)
        inner = inner + math.max(16, summaryNames:GetStringHeight()) + 10
        if full then
            Position(details, 14, inner)
            inner = inner + 34
            if expanded then
                Position(categoryList, 14, inner)
                inner = inner + categoryList:GetStringHeight() + 10
            end
        end
        if includeNames then
            Position(aliasHelp, 14, inner)
            inner = inner + aliasHelp:GetStringHeight() + 12
        end
        Position(preservation, 14, inner)
        inner = inner + preservation:GetStringHeight() + 16
        summary:SetHeight(inner)
        y = y + inner + 12
        Position(actionHint, 0, y)
        y = y + math.max(16, actionHint:GetStringHeight()) + 10
        Position(startButton, 0, y)
        y = y + 54
        Position(progressHeading, 0, y)
        Position(openMonitorButton, width - 140, y - 8)
        transferTop = y + 30
        Position(transferScroll, 0, transferTop)
        Position(progress, 0, y + 192)
        local height = y + 238
        if not narrow and height > pageScroll:GetHeight() then
            RefreshSummary(true)
            return
        end
        body:SetHeight(height)
        UI.ClampScroll(pageScroll, height, pageScroll:GetHeight())
        RefreshTransferHitRects()
        RefreshSyncPageHitRects()
    end
    local elapsed = 0
    body:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= 0.5 then
            elapsed = 0
            if not monitor or not monitor:IsShown() then RefreshStatus() end
        end
    end)
    page.Refresh = function()
        RefreshPeers()
        RefreshStatus()
        if review and review:IsShown() then RefreshReview() end
        if picker and picker:IsShown() then RefreshPicker() end
    end
    page.Layout = function(width, height)
        pageScroll:SetHeight(height)
        RefreshSummary()
    end
    page.SearchTarget = function(label)
        local target, message
        if label == Text("manageSyncCharactersSearch") then target = manageButton
        elseif label == Text("chooseSyncCharacters") or label == Text("syncAllTrusted") then
            target = recipientButton
            if label == Text("syncAllTrusted") then message = Text("syncSelectAllHelp") end
        elseif label == Text("fullOrCustomSync") then
            return Settings.SearchArea(body, 0, 322, body:GetWidth(), 76, pageScroll)
        elseif label == Text("startSync") then target = startButton
        elseif label == Text("syncProgress") or label == Text("cancelSync") or label == Text("retrySync") then
            target = transferScroll
            if label ~= Text("syncProgress") then message = Text("syncActionUnavailableHelp") end
        else
            for index, category in ipairs(categories) do
                if label == CategoryTitle(category) or (label == Text("includeAccountNames") and category.key == "names") then
                    if full then
                        target = customButton
                        message = Text("syncChooseCustomHelp")
                    else
                        target = categoryButtons[index]
                    end
                    break
                end
            end
        end
        if target then
            return Settings.SearchArea(target, 0, 0, target:GetWidth(), target:GetHeight(), pageScroll, message)
        end
    end
    RefreshSummary()
end

local function BuildHelp(body)
    local scroll, content = UI.Scroll(body, "AshoholicSettingsHelp", 0, 0, 660, 420)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local diagnosticsHeading = UI.Label(content, Upper(Text("troubleshooting")), 0, 0, 620, 11, GOLD)
    local diagnosticsText = UI.Label(content, Text("diagnosticsReportHelp"),
        0, 0, 620, 11, MUTED)
    diagnosticsText:ClearAllPoints()
    diagnosticsText:SetPoint("TOPLEFT", diagnosticsHeading, "BOTTOMLEFT", 0, -14)
    local reportWindow, reportBox, reportScroll, reportText
    local generate = UI.Button(content, Text("generateDiagnosticsReport") .. "...", 0, 0, 300, 30, function()
        -- Build only on this explicit click. The report's adapters inspect
        -- existing state without requesting data or serializing raw records.
        local generated = addon.Integrations.Diagnostics.BuildReport()
        if not reportWindow then
            reportWindow = UI.Popup("AshoholicDiagnosticsReport", 700, 530)
            UI.Label(reportWindow, Upper(Text("redactedDiagnosticsReport")), 18, 16, 664, 15, GOLD)
            local instructions = UI.Label(reportWindow, Text("diagnosticsCopyHelp"),
                18, 46, 664, 11, MUTED)
            instructions:SetHeight(38)
            local background = UI.Surface(reportWindow, 18, 94, 664, 366)
            reportScroll = CreateFrame("ScrollFrame", "AshoholicDiagnosticsScroll", background,
                "UIPanelScrollFrameTemplate")
            reportScroll:SetPoint("TOPLEFT", 10, -10)
            reportScroll:SetSize(620, 346)
            UI.SkinScrollBar(reportScroll)
            reportScroll:EnableMouseWheel(true)
            reportScroll:SetScript("OnMouseWheel", UI.ScrollBy)
            reportBox = CreateFrame("EditBox", nil, reportScroll)
            reportBox:SetSize(620, 346)
            reportBox:SetMultiLine(true)
            reportBox:SetMaxLetters(0)
            reportBox:SetAutoFocus(false)
            UI.ApplyEditBoxFont(reportBox)
            reportScroll:SetScrollChild(reportBox)
            reportBox:EnableMouseWheel(true)
            reportBox:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(reportScroll, delta) end)
            reportBox:SetScript("OnTextChanged", function(self, userInput)
                -- Keep the generated report intact while allowing selection
                -- and Ctrl+C. Mouse/keyboard disabling would prevent copying.
                if userInput then self:SetText(reportText or "") end
                reportScroll:UpdateScrollChildRect()
            end)
            reportBox:SetScript("OnCursorChanged", function(_, _, y, _, height)
                local top, offset = -y, reportScroll:GetVerticalScroll()
                if top < offset then reportScroll:SetVerticalScroll(math.max(0, top))
                elseif top + height > offset + reportScroll:GetHeight() then
                    reportScroll:SetVerticalScroll(math.min(reportScroll:GetVerticalScrollRange(),
                        top + height - reportScroll:GetHeight()))
                end
            end)
            reportBox:SetScript("OnEscapePressed", function() reportWindow:Hide() end)
            reportWindow:SetScript("OnHide", function()
                reportBox:ClearFocus()
                reportText = nil
                reportBox:SetText("")
            end)
            UI.Button(reportWindow, Text("selectAll"), 18, 480, 160, 30, function()
                reportBox:SetFocus()
                reportBox:HighlightText()
            end)
            UI.Button(reportWindow, Text("close"), 522, 480, 160, 30, function() reportWindow:Hide() end)
            body:HookScript("OnHide", function() reportWindow:Hide() end)
        end
        reportText = generated
        reportBox:SetText(reportText)
        reportScroll:SetVerticalScroll(0)
        reportWindow:SetScale(UI.settingsFrame:GetScale())
        reportWindow:Show()
        reportWindow:Raise()
    end)
    generate:ClearAllPoints()
    generate:SetPoint("TOPLEFT", diagnosticsText, "BOTTOMLEFT", 0, -14)
    local function RefreshHelpHitRects()
        local top = scroll:GetVerticalScroll()
        local contentTop, buttonTop = content:GetTop(), generate:GetTop()
        if contentTop and buttonTop then
            ClipScrollMouse(generate, contentTop - buttonTop, generate:GetHeight(),
                top, top + scroll:GetHeight())
        end
    end
    scroll:HookScript("OnVerticalScroll", RefreshHelpHitRects)
    local swapHeading = UI.Label(content, Upper(Text("settingUpSwap")), 0, 0, 620, 11, GOLD)
    swapHeading:ClearAllPoints()
    swapHeading:SetPoint("TOPLEFT", generate, "BOTTOMLEFT", 0, -24)
    local swapStatus = UI.Label(content, "", 0, 0, 620, 11, TEAL)
    swapStatus:ClearAllPoints()
    swapStatus:SetPoint("TOPLEFT", swapHeading, "BOTTOMLEFT", 0, -14)
    local swapText = UI.Label(content, Text("fastSwapSetupHelp"),
        0, 0, 620, 11)
    swapText:ClearAllPoints()
    swapText:SetPoint("TOPLEFT", swapStatus, "BOTTOMLEFT", 0, -14)
    local heading = UI.Label(content, Upper(Text("savedObservations")), 0, 0, 620, 11, GOLD)
    heading:ClearAllPoints()
    heading:SetPoint("TOPLEFT", swapText, "BOTTOMLEFT", 0, -20)
    local text = UI.Label(content, Text("savedObservationsHelp"),
        0, 0, 620, 11)
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -14)
    local syncHeading = UI.Label(content, Upper(Text("howToSyncAccounts")), 0, 0, 620, 11, GOLD)
    syncHeading:ClearAllPoints()
    syncHeading:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -20)
    local syncText = UI.Label(content, Text("syncAccountsHelp"),
        0, 0, 620, 11)
    syncText:ClearAllPoints()
    syncText:SetPoint("TOPLEFT", syncHeading, "BOTTOMLEFT", 0, -14)
    -- Recalculate the scrollable height when a theme changes the font size.
    body.Refresh = function()
        local addonStatus, hookStatus = addon.Integrations.FastSwap.GetStatus()
        swapStatus:SetText(Text("fastSwapStatus", { status = addonStatus })
            .. "\n" .. Text("hookStatus", { status = hookStatus }))
        local function Measure(width)
            scroll:SetWidth(width)
            content:SetWidth(width)
            for _, label in ipairs({ diagnosticsHeading, diagnosticsText, swapHeading, swapStatus, swapText,
                heading, text, syncHeading, syncText }) do
                label:SetWidth(width)
            end
            return math.ceil(swapHeading:GetStringHeight() + swapText:GetStringHeight()
                + diagnosticsHeading:GetStringHeight() + diagnosticsText:GetStringHeight() + generate:GetHeight() + 52
                + swapStatus:GetStringHeight() + 14
                + heading:GetStringHeight() + text:GetStringHeight()
                + syncHeading:GetStringHeight() + syncText:GetStringHeight() + 92)
        end
        local height = Measure(body:GetWidth())
        if height > scroll:GetHeight() then height = Measure(body:GetWidth() - 16) end
        height = math.max(scroll:GetHeight(), height)
        content:SetHeight(height)
        UI.ClampScroll(scroll, height, scroll:GetHeight())
        RefreshHelpHitRects()
    end
    body.Layout = function(width, height)
        scroll:SetSize(width, height)
        content:SetWidth(scroll:GetWidth())
        for _, label in ipairs({ diagnosticsHeading, diagnosticsText, swapHeading, swapStatus, swapText,
            heading, text, syncHeading, syncText }) do
            label:SetWidth(scroll:GetWidth() - 14)
        end
    end
    body.SearchTarget = function(label)
        local target = label == Text("generateDiagnosticsReportSearch") and generate
            or label == Text("fastSwapStatusSearch") and swapHeading
            or label == Text("whatDataMeans") and heading
            or label == Text("howToSyncAccounts") and syncHeading
        if not target then return end
        local top, targetTop = content:GetTop(), target:GetTop()
        if not top or not targetTop then return end
        return Settings.SearchArea(content, 0, top - targetTop,
            math.min(content:GetWidth(), target:GetWidth()), math.max(20, target:GetHeight()), scroll)
    end
end

local function BuildInventory(body)
    UI.Label(body, Upper(Text("inventory")), 0, 0, 650, 11, GOLD)
    Settings.Toggle(body, Text("showKeyringItems"), 0, 32, 350,
        function() return state.showKeyringItems end, function(value)
            state.showKeyringItems = value
            if UI.RefreshItems then UI.RefreshItems() end
        end)
    UI.Label(body, Text("keyringInventoryHelp"), 0, 70, 650, 10, MUTED)
    local collector = addon.Collectors.Items
    Settings.Toggle(body, Text("loadBankItemDetails"), 0, 108, 420,
        collector.IsBankDetailSessionEnabled, function(value)
            collector.SetBankDetailSessionEnabled(value)
            if UI.RefreshItems then UI.RefreshItems() end
        end)
    UI.Label(body, Text("bankItemDetailsHelp"),
        0, 146, 650, 10, MUTED)
    Settings.Toggle(body, Text("ashoholicTooltipCounts"), 0, 182, 350,
        function() return state.itemTooltipOwnership end, function(value)
            state.itemTooltipOwnership = value
            if UI.Refresh then UI.Refresh() end
        end)
    Settings.Toggle(body, Text("gameTooltipCounts"), 0, 218, 350,
        function() return state.gameTooltipOwnership end, function(value)
            state.gameTooltipOwnership = value
            if UI.Refresh then UI.Refresh() end
        end)
    body.SearchTarget = function(label)
        local positions = { [Text("showKeyringItems")] = 32, [Text("loadBankItemDetails")] = 108,
            [Text("ashoholicTooltipCounts")] = 182, [Text("gameTooltipCounts")] = 218 }
        local y = positions[label]
        if y then return Settings.SearchArea(body, 0, y, label == Text("loadBankItemDetails") and 420 or 350, 28) end
    end
end

Settings.sections.Inventory = { build = BuildInventory, reset = function()
    state.showKeyringItems = true
    state.itemTooltipOwnership = UI.STATE_DEFAULTS.itemTooltipOwnership
    state.gameTooltipOwnership = UI.STATE_DEFAULTS.gameTooltipOwnership
    addon.Collectors.Items.SetBankDetailSessionEnabled(false)
    if UI.RefreshItems then UI.RefreshItems() end
end }

Settings.sections["Roster Columns"] = { build = BuildColumns, reset = function()
    UI.SetColumnOrder(UI.DEFAULT_COLUMN_ORDER)
    state.columnWidths, state.rosterSort, state.rosterOffset = {}, {}, 0
    state.detail = UI.STATE_DEFAULTS.detail
end }
Settings.sections["Numbers & Currency"] = { build = BuildNumbers, reset = function()
    state.numberFormats = UI.Clone(UI.STATE_DEFAULTS.numberFormats)
    state.goldDenominations = UI.STATE_DEFAULTS.goldDenominations
    state.rosterGoldDenominations = UI.STATE_DEFAULTS.rosterGoldDenominations
    UI.ReadModel(true)
    UI.Refresh()
end }
Settings.sections["Tabs & Views"] = { build = BuildTabs, reset = function()
    state.hiddenTabs, state.window = {}, UI.Clone(UI.STATE_DEFAULTS.window)
    state.openTab = "last"
    state.showSwap = UI.STATE_DEFAULTS.showSwap
    state.indentRoster = UI.STATE_DEFAULTS.indentRoster
    state.sidebarSide, state.sidebarCollapsed = "left", false
end }
Settings.sections.Accounts = { build = BuildAccounts, reset = function()
    for _, account in ipairs(UI.ReadModel().accounts) do
        local config = UI.AccountConfig(account.id)
        UI.SetAccountColor(account, nil)
        UI.SetAccountCollapsed(account, false)
        if config.originalName then
            Data.RestoreAccountName(account.id, config.originalName)
        end
    end
end }
Settings.sections.Alerts = { build = BuildAlerts, reset = function()
    state.alerts, state.alertStyle = UI.Clone(UI.STATE_DEFAULTS.alerts), UI.STATE_DEFAULTS.alertStyle
end }
Settings.sections["Profiles & Sharing"] = { build = BuildProfiles, reset = function()
    Profiles.Use("Default")
end }
Settings.sections.Sync = { build = BuildSync, reset = function()
    for _, name in pairs(Data.GetTrustedPeers()) do Sync.Untrust(name) end
end }
Settings.sections.Help = { build = BuildHelp }

-- Search labels are rebuilt in the active language (see Settings.AddSearchBuilder).
Settings.AddSearchBuilder(function()
    Settings.sections.Inventory.search = { Text("showKeyringItems"), Text("loadBankItemDetails"),
        Text("ashoholicTooltipCounts"), Text("gameTooltipCounts") }
    Settings.sections["Roster Columns"].search = {
        Text("columnOrderWidth"), Text("showParkedRunDetail"),
    }
    for _, column in ipairs(UI.COLUMNS) do
        local options = Settings.sections["Roster Columns"].search
        options[#options + 1] = UI.ColumnLabel(column.key) .. " " .. Text("columnSuffix")
    end
    Settings.sections["Numbers & Currency"].search = {
        { Text("currencyNumberFormat", { currency = Text("soulAsh") }), "full compact" },
        { Text("currencyNumberFormat", { currency = Text("soulShards") }), "full compact" },
        { Text("currencyNumberFormat", { currency = Text("soulEssence") }), "full compact" },
        { Text("currencyNumberFormat", { currency = Text("artisanSoul") }), "full compact" },
        { Text("currencyNumberFormat", { currency = Text("gold") }), "full compact" },
        { Text("goldDenominations"), "letters coin icons g s c" }, Text("showSilverCopper"),
    }
    Settings.sections["Tabs & Views"].search = {
        { Text("showTabsHeading"), "raids dungeons activities progression trials items" },
        { Text("whenWindowOpens"), "last used tab roster raids dungeons activities progression trials items" },
        { Text("sidebarPosition"), "navigation left right" },
        Text("openAshoholicLogin"), Text("hideInCombat"), Text("lockWindowPosition"),
        Text("escapeClosesWindow"), Text("showSwapButtons"), Text("indentCharacterRows"),
    }
    Settings.sections.Accounts.search = {
        Text("renameAccountAlias"), Text("restoreDefaultAccountName"), Text("accountColor"), Text("startCollapsed"),
        Text("accountCharacters"), Text("characterNote"), Text("removeCharacter"), Text("removeAccount"),
    }
    Settings.sections.Alerts.search = {
        { Text("alertModeOption"), "chat message center screen silent badge" }, Text("alertTestSend"),
    }
    for _, option in ipairs(UI.ALERT_OPTIONS) do
        local options = Settings.sections.Alerts.search
        options[#options + 1] = { Text(option.label), Text(string.lower(option.tab)) }
    end
    Settings.sections["Profiles & Sharing"].search = {
        Text("chooseProfile"), Text("profileAppliesTo"), Text("newProfile"), Text("copyFromProfile"),
        Text("deleteProfile"), Text("exportCurrentTheme"), Text("importTheme"), Text("exportProfile"), Text("importProfile"),
    }
    Settings.sections.Sync.search = {
        { Text("manageSyncCharactersSearch"), "trust untrust known peers" },
        { Text("chooseSyncCharacters"), "select trusted peers sync all trusted" },
        { Text("fullOrCustomSync"), "categories selection" },
        { Text("includeAccountNames"), "aliases" }, Text("startSync"), Text("syncProgress"),
        Text("cancelSync"), Text("retrySync"),
    }
    for _, category in ipairs(Data.Schema.SYNC_CATEGORIES) do
        local options = Settings.sections.Sync.search
        options[#options + 1] = CategoryTitle(category)
    end
    Settings.sections.Help.search = {
        { Text("generateDiagnosticsReportSearch"), "support troubleshooting redacted" },
        { Text("fastSwapStatusSearch"), "character swap glue repair" },
        Text("whatDataMeans"), Text("howToSyncAccounts"),
    }
end)
