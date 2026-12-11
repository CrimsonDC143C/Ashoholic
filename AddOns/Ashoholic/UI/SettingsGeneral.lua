-- The non-appearance sections of the live Settings window.
local addonName = ...
local addon = _G[addonName]
local UI, Data, Sync = addon.UI, addon.Data, addon.Sync
local Settings, state, Profiles = UI.Settings, UI.state, UI.Profiles
local GOLD, MUTED, TEAL = UI.GOLD, UI.MUTED, UI.TEAL

local ClipScrollMouse = UI.ClipScrollMouse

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
        UI.Dialog("Character note", "Notes from another account are read-only.", {
            box = note ~= "" and note:gsub("|", "||") or "No note saved.", readOnly = true,
        })
        return
    end
    UI.Dialog("Edit character note", "Up to 256 characters. Notes are shared with trusted sync partners. "
        .. "Save an empty note to clear it.", {
        box = note, primary = "Save", validate = Data.ValidateCharacterNote,
        onAccept = function(text)
            Data.SaveCharacterNote(id, realm, name, guid, text)
            UI.Refresh()
            if onSaved then onSaved(text) end
        end,
    })
end

local function BuildNumbers(body)
    UI.Label(body, "NUMBER FORMAT", 0, 0, 650, 11, GOLD)
    UI.Label(body, "Choose how each currency is displayed throughout Ashoholic.", 0, 24, 650, 10, MUTED)
    for index, currency in ipairs({
        { "ash", "Soul Ash" }, { "shard", "Soul Shards" },
        { "essence", "Soul Essence" }, { "artisan", "Artisan Soul" }, { "gold", "Gold" },
    }) do
        local key = currency[1]
        local y = 52 + (index - 1) * 38
        UI.Label(body, currency[2], 0, y + 7, 180, 11)
        Settings.Choices(body, { { "full", "Full" }, { "compact", "Compact" } }, 190, y, 150, 2,
            function() return state.numberFormats[key] end,
            function(value)
                state.numberFormats[key] = value
                UI.ReadModel(true)
                UI.Refresh()
            end)
    end
    UI.Label(body, "GOLD DENOMINATIONS", 0, 256, 650, 11, GOLD)
    Settings.Choices(body, { { "letters", "Letters: g / s / c" }, { "icons", "Coin icons" } },
        0, 280, 220, 2, function() return state.goldDenominations end, function(value)
            state.goldDenominations = value
            UI.ReadModel(true)
            UI.Refresh()
        end)
    Settings.Toggle(body, "Show silver and copper in Roster", 0, 320, 350,
        function() return state.rosterGoldDenominations end,
        function(value)
            state.rosterGoldDenominations = value
            UI.ReadModel(true)
            UI.Refresh()
        end)
    UI.Label(body, "Compact values are rounded; hover for the exact amount.", 0, 360, 650, 10, MUTED)
    local positions = {
        ["Soul Ash number format"] = 52, ["Soul Shards number format"] = 90,
        ["Soul Essence number format"] = 128, ["Artisan Soul number format"] = 166,
        ["Gold number format"] = 204, ["Gold denominations"] = 256,
        ["Show silver and copper in Roster"] = 320,
    }
    body.SearchTarget = function(label)
        local y = positions[label]
        if y then return Settings.SearchArea(body, 0, y, 500, label == "Gold denominations" and 52 or 28) end
    end
end

local function BuildColumns(body)
    UI.Label(body, "Choose columns beside the character name. Use ^ / v to reorder; drag header edges to resize.",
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
            button.text:SetText((selected and selected .. ". " or "") .. column.title)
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
    local detail = Settings.Toggle(body, "Show parked-run detail panel", 0, 0, 420,
        function() return state.detail end, function(value) state.detail = value; UI.Refresh() end)
    local hint = UI.Label(body, "Hiding the detail panel gives the roster the full width.", 0, 0, 660, 10, MUTED)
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
        if label == "Column order and width" then return Settings.SearchArea(body, 0, 0, 660, 28) end
        if label == "Show parked-run detail panel" then
            return Settings.SearchArea(body, 0, body:GetHeight() - 60, 420, 28)
        end
        for _, column in ipairs(UI.COLUMNS) do
            if label == column.title .. " column" then
                return Settings.SearchArea(list, 0, positions[column.key], 500, 28, scroll)
            end
        end
    end
end

local function BuildTabs(body)
    UI.Label(body, "SHOW TABS  (Roster is always shown)", 0, 0, 400, 11, GOLD)
    for index, entry in ipairs({ { "Raids", "Raids & Dungeons" }, { "Activities", "Activities" },
        { "Progression", "Progression" }, { "Trials", "Trials" } }) do
        local key = entry[1]
        Settings.Toggle(body, entry[2], ((index - 1) % 2) * 330, 22 + math.floor((index - 1) / 2) * 34, 320,
            function() return not state.hiddenTabs[key] end,
            function(value) state.hiddenTabs[key] = not value; UI.Refresh() end)
    end
    UI.Label(body, "WHEN THE WINDOW OPENS", 0, 100, 400, 11, GOLD)
    Settings.Choices(body, { { "last", "Last used tab" }, { "Roster", "Roster" },
        { "Raids", "Raids & Dungeons" }, { "Activities", "Activities" },
        { "Progression", "Progression" }, { "Trials", "Trials" } }, 0, 122, 210, 3,
        function() return state.openTab end, function(value) state.openTab = value end)
    UI.Label(body, "SIDEBAR POSITION", 0, 202, 320, 11, GOLD)
    Settings.Choices(body, { { "left", "Left" }, { "right", "Right" } }, 0, 224, 155, 2,
        function() return state.sidebarSide end,
        function(value) state.sidebarSide = value; UI.Refresh() end)
    UI.Label(body, "EXTRAS", 0, 268, 400, 11, GOLD)
    for index, entry in ipairs({ { "openLogin", "Open Ashoholic on login" },
        { "combatHide", "Hide automatically in combat" }, { "lockWindow", "Lock window position" },
        { "escClose", "Escape closes the window" } }) do
        local key = entry[1]
        Settings.Toggle(body, entry[2], ((index - 1) % 2) * 330, 290 + math.floor((index - 1) / 2) * 34, 320,
            function() return state.window[key] end,
            function(value) state.window[key] = value; UI.Refresh() end)
    end
    Settings.Toggle(body, "Show Swap buttons", 0, 358, 320,
        function() return state.showSwap end,
        function(value) state.showSwap = value; UI.Refresh() end)
    Settings.Toggle(body, "Indent character rows", 330, 358, 320,
        function() return state.indentRoster end,
        function(value) state.indentRoster = value; UI.Refresh() end)
    UI.Label(body, "Combat hiding does not reopen the window automatically.", 0, 398, 660, 10, MUTED)
    local targets = {
        ["Show tabs"] = { 0, 0, 650, 84 }, ["When the window opens"] = { 0, 100, 650, 84 },
        ["Sidebar position"] = { 0, 202, 320, 50 },
        ["Open Ashoholic on login"] = { 0, 290, 320, 28 },
        ["Hide automatically in combat"] = { 330, 290, 320, 28 },
        ["Lock window position"] = { 0, 324, 320, 28 },
        ["Escape closes the window"] = { 330, 324, 320, 28 },
        ["Show Swap buttons"] = { 0, 358, 320, 28 },
        ["Indent character rows"] = { 330, 358, 320, 28 },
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
            return "Use a plain-text name of 1-32 characters."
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
        Settings.Say("Account alias saved.")
    end
    local heading = UI.Label(body, "ALL ACCOUNTS", 0, 6, 470, 11, GOLD)
    UI.NoWrap(heading)
    local scroll, list = UI.Scroll(body, "AshoholicSettingsAccounts", 0, 34, 660, viewportHeight)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local rows, characterRows = {}, {}
    local selectedAccountId
    local back = UI.Button(body, "Back to accounts", 490, 0, 158, 26, function()
        selectedAccountId = nil
        scroll:SetVerticalScroll(0)
        Settings.ShowSection("Accounts")
    end)
    local empty = UI.Label(list, "No saved characters for this account.", 12, 12, 600, 11, MUTED)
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
        row.color = UI.Button(row, "Color...", 192, 6, 76, 28, function()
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
                if not found then Settings.Say("That account is no longer available."); return end
                UI.Refresh()
                Settings.ShowSection("Accounts")
            end
            UI.PickColor(SetColor, row.account.color or UI.STYLE.accountText, function() SetColor(original) end)
        end)
        row.rename = UI.Button(row, "Rename", 276, 6, 78, 28, function()
            local account = row.account
            if not account then return end
            local id = account.id
            UI.Dialog("Rename account", "Chosen aliases are shared with trusted sync partners.", {
                box = account.name, singleLine = true, primary = "Rename", validate = ValidateName,
                onAccept = function(name)
                    -- Rows can be reused while a dialog is open; look up the
                    -- original account rather than relying on the row.
                    for _, current in ipairs(UI.ReadModel().accounts) do
                        if current.id == id then Rename(current, name); return end
                    end
                    Settings.Say("That account is no longer available.")
                end,
            })
        end)
        row.collapsed = Settings.Toggle(row, "Start collapsed", 362, 6, 154,
            function() return row.account and row.account.collapsed end,
            function(value)
                if row.account then UI.SetAccountCollapsed(row.account, value); UI.Refresh() end
            end)
        row.characters = UI.Button(row, "Characters", 422, 40, 94, 28, function()
            if not row.account then return end
            selectedAccountId = row.account.id
            scroll:SetVerticalScroll(0)
            Settings.ShowSection("Accounts")
        end)
        row.restore = UI.Button(row, "Restore default", 460, 40, 160, 28, function()
            local account = row.account
            if not account or not account.isCurrent then return end
            Rename(account, UI.AccountConfig(account.id).originalName or account.name, true)
        end)
        row.remove = UI.Button(row, "Remove", 524, 40, 96, 28, function()
            local account = row.account
            if not account or account.isCurrent then return end
            local id = account.id
            local name = account.name:gsub("|", "||")
            UI.Dialog("Remove account", "Remove " .. name .. " and its saved characters from this "
                .. "installation? Trust is removed for characters unique to this account; "
                .. "shared or unknown identities stay trusted. A later sync can import it again.", {
                primary = "Remove",
                onAccept = function()
                    local removeTrust = AccountTrustToRemove(id)
                    Data.RemoveAccount(id)
                    for key in pairs(removeTrust) do Data.SetTrustedPeer(key, nil) end
                    UI.accountConfig[id] = nil
                    Settings.Persist()
                    UI.Refresh()
                    Settings.ShowSection("Accounts")
                    Settings.Say("Account removed from this installation.")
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
        row.note = UI.Button(row, "Note", 422, 6, 94, 28, function()
            UI.EditCharacterNote(row.account, row.character, function(text)
                Settings.ShowSection("Accounts")
                Settings.Say(text == "" and "Character note cleared." or "Character note saved.")
            end)
        end)
        row.remove = UI.Button(row, "Remove", 524, 6, 96, 28, function()
            local character, account = row.character, row.account
            if not character or not account or not account.isCurrent or character.isPlayer then return end
            -- The row can be reused while confirmation is open.
            local id, realm, name, guid = account.id, character.realm, character.name, character.source.guid
            UI.Dialog("Remove character", "Remove " .. name:gsub("|", "||") .. " from Ashoholic's saved roster? "
                .. "The deletion syncs to your other installations. Playing this character again restores it. "
                .. "This does not delete the character in WoW or change trusted characters.", {
                primary = "Remove",
                onAccept = function()
                    Data.RemoveCharacter(id, realm, name, guid)
                    UI.Refresh()
                    Settings.ShowSection("Accounts")
                    Settings.Say("Character removed from Ashoholic.")
                end,
            })
        end)
        return row
    end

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
            heading:SetText("CHARACTERS / " .. selected.name)
            footer:SetText(selected.isCurrent and "Edit notes or remove saved characters; the current character is protected."
                or "Notes are read-only. Log in to this account to edit notes or remove characters.")
            for _, row in ipairs(rows) do row.account = nil; row:Hide() end
            for index, character in ipairs(selected.characters) do
                local row = characterRows[index]
                if not row then row = NewCharacterRow(index); characterRows[index] = row end
                row.character, row.account = character, selected
                row:SetWidth(rowWidth)
                row.name:SetWidth(rowWidth - 234)
                row.note:ClearAllPoints()
                row.note:SetPoint("TOPLEFT", rowWidth - 206, -6)
                row.remove:ClearAllPoints()
                row.remove:SetPoint("TOPLEFT", rowWidth - 104, -6)
                row.name:SetText(character.name
                    .. (character.isPlayer and "  (currently playing)" or ""))
                UI.SetVisible(row.remove, selected.isCurrent and not character.isPlayer)
                row:Show()
            end
            count = #selected.characters
        else
            heading:SetText("ALL ACCOUNTS")
            footer:SetText("Chosen aliases are shared with trusted sync partners. Login names stay local.")
            for index, account in ipairs(accounts) do
                local row = rows[index]
                if not row then row = NewRow(index); rows[index] = row end
                row.account = account
                row:SetWidth(rowWidth)
                row.name:SetWidth(145 + extraWidth)
                row.name:SetText(account.name .. (account.isCurrent and "  (current)" or ""))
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
        if label == "Character note" or label == "Remove character" or label == "Account characters" then
            button = rows[1] and rows[1].characters
            message = "Choose an account's Characters button to see its characters."
        elseif label == "Remove account" then
            for _, row in ipairs(rows) do
                if row.account and not row.account.isCurrent then button = row.remove; break end
            end
            if not button then message = "There is no other account to remove." end
        elseif label == "Restore default account name" then
            for _, row in ipairs(rows) do
                if row.account and row.account.isCurrent then button = row.restore; break end
            end
        elseif rows[1] then
            button = label == "Rename account alias" and rows[1].rename
                or label == "Account color" and rows[1].color
                or label == "Start collapsed" and rows[1].collapsed
        end
        if button then return Settings.SearchArea(button, 0, 0, button:GetWidth(), button:GetHeight(), scroll, message) end
        return Settings.SearchArea(scroll, 0, 0, scroll:GetWidth(), scroll:GetHeight(), nil,
            message or "No account is available for this option.")
    end
end

local function BuildAlerts(body)
    local y, positions = 0, {}
    for _, tab in ipairs(UI.TAB_NAMES) do
        local hasOptions = false
        for _, option in ipairs(UI.ALERT_OPTIONS) do
            if option.tab == tab then
                if not hasOptions then
                    local title = tab == "Raids" and "Raids & Dungeons" or tab
                    UI.Label(body, string.upper(title), 0, y, 400, 11, GOLD)
                    y = y + 20
                    hasOptions = true
                end
                local key = option.key
                positions[option.label] = y
                Settings.Toggle(body, option.label, 0, y, 500,
                    function() return state.alerts[key] end,
                    function(value) state.alerts[key] = value; UI.Refresh() end)
                y = y + 34
            end
        end
        if hasOptions then
            if tab == "Raids" then
                UI.Label(body, "Raid reminders do not show a sidebar badge.", 0, y, 650, 10, MUTED)
                y = y + 20
            end
            y = y + 6
        end
    end
    local styleY, testY = y, y + 64
    UI.Label(body, "SHOW ALERTS AS", 0, styleY, 400, 11, GOLD)
    Settings.Choices(body, { { "chat", "Chat message" }, { "center", "Center of screen" },
        { "silent", "Silent (badge only)" } }, 0, styleY + 22, 210, 3,
        function() return state.alertStyle end, function(value) state.alertStyle = value end)
    UI.Button(body, "Send test alert", 0, testY, 210, 30, function()
        UI.TestAlert()
        UI.Refresh()
        Settings.Say("Test reminder sent.")
    end)
    UI.Label(body, "The test badge clears after /reload.", 0, testY + 38, 650, 10, MUTED)
    body.SearchTarget = function(label)
        if label == "Show alerts as" then return Settings.SearchArea(body, 0, styleY, 630, 50) end
        if label == "Send test alert" then return Settings.SearchArea(body, 0, testY, 210, 30) end
        local optionY = positions[label]
        if optionY then return Settings.SearchArea(body, 0, optionY, 500, 28) end
    end
end

local function BuildProfiles(body)
    local picker, pickerScroll, pickerList, pickerEmpty, pickerHelp
    local profileRows = {}
    local function OpenProfiles(copy)
        if not picker then
            picker = UI.Popup("AshoholicProfilePicker", 520, 410)
            picker.title = UI.Label(picker, "", 18, 16, 484, 15, GOLD)
            pickerHelp = UI.Label(picker, "", 18, 46, 484, 11, MUTED)
            pickerHelp:SetHeight(34)
            pickerScroll, pickerList = UI.Scroll(picker, "AshoholicProfileList", 18, 90, 484, 260)
            pickerScroll:EnableMouseWheel(true)
            pickerScroll:SetScript("OnMouseWheel", UI.ScrollBy)
            pickerEmpty = UI.Label(pickerList, "No other profiles to copy. Create another profile first.",
                8, 12, 440, 11, MUTED)
            UI.Button(picker, "Close", 344, 364, 158, 28, function() picker:Hide() end)
            body:HookScript("OnHide", function() picker:Hide() end)
        end
        local target = state.profile
        picker:SetScale(UI.settingsFrame:GetScale())
        picker.title:SetText(copy and "COPY FROM PROFILE" or "CHOOSE PROFILE")
        pickerHelp:SetText(copy and ("Choose settings to copy into '" .. target .. "'. You will confirm before replacing it.")
            or "Select a saved profile to use it for the scope chosen below.")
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
                        Settings.Say("That profile is no longer available. Open the list again.")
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
                    UI.Dialog("Replace profile settings", "Replace all settings in '" .. targetName
                        .. "' with a copy of '" .. sourceName .. "'? The source profile stays unchanged.", {
                        primary = "Replace",
                        onAccept = function()
                            if state.profile ~= targetName or not Profiles.store.saved[targetName] then
                                Settings.Say("The active profile changed. Choose Copy from again.")
                                return
                            end
                            Profiles.store.saved[targetName] = source
                            Profiles.Use(targetName)
                            Settings.ShowSection("Profiles & Sharing")
                            Settings.Say("Copied '" .. sourceName .. "' into '" .. targetName .. "'.")
                        end,
                    })
                end)
                profileRows[index] = row
            end
            row.profileName = name
            row.text:SetText(name .. (name == target and "  (active)" or ""))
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
        picker:Show()
        picker:Raise()
    end
    UI.Label(body, "ACTIVE PROFILE", 0, 0, 640, 11, GOLD)
    local active = UI.Label(body, "", 0, 28, 420, 12)
    UI.NoWrap(active)
    UI.Button(body, "Choose profile...", 438, 22, 210, 28, function()
        OpenProfiles(false)
    end)
    UI.Label(body, "Changes save automatically on this installation.", 0, 54, 648, 10, MUTED)
    UI.Label(body, "PROFILE APPLIES TO", 0, 88, 400, 11, GOLD)
    Settings.Choices(body, { { "character", "This character" }, { "account", "This account" } }, 0, 110, 210, 2,
        function() return state.profileScope end,
        function(scope) state.profileScope = scope; Profiles.Bind(state.profile) end)
    UI.Label(body, "This character overrides the account default."
        .. "\nEdits affect every character assigned to this profile.",
        0, 148, 648, 10, MUTED)
    UI.Button(body, "New profile...", 0, 196, 210, 30, function()
        UI.Dialog("New profile", "Copies your current settings; changes save automatically.", {
            box = "", singleLine = true, primary = "Create",
            validate = function(value)
                local name = Settings.Trim(value)
                if name == "" or #name > 40 or name:find("[%c|]") then return "Use a plain profile name of 1-40 characters." end
                if Profiles.store.saved[name] then return "That profile already exists." end
            end,
            onAccept = function(value)
                local name = Settings.Trim(value)
                Profiles.store.saved[name] = Profiles.Capture()
                Profiles.Use(name)
                Settings.ShowSection("Profiles & Sharing")
            end,
        })
    end)
    UI.Button(body, "Copy from...", 218, 196, 210, 30, function()
        OpenProfiles(true)
    end)
    UI.Button(body, "Delete profile", 436, 196, 210, 30, function()
        local name = state.profile
        if name == "Default" then Settings.Say("The Default profile cannot be deleted."); return end
        UI.Dialog("Delete profile", "Delete '" .. name .. "' and return its assignments to Default?", {
            primary = "Delete", onAccept = function()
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
    UI.Label(body, "SHARE THEME OR PROFILE", 0, 250, 400, 11, GOLD)
    local exportTheme = UI.Button(body, "Export current theme...", 0, 274, 156, 30, function()
        local code = "ASHT1:" .. Sync.Codec.Encode({ name = state.theme or "Imported theme", appearance = UI.CaptureTheme() })
        UI.Dialog("Export theme", "Copy the complete string (Ctrl+C) and share it with friends."
            .. " It contains appearance only, not a full profile.", { box = code, largeBox = true })
    end)
    UI.FitFooter(exportTheme.text, 14)
    UI.Button(body, "Import theme...", 164, 274, 156, 30, function()
        local imported
        UI.Dialog("Import theme", "Paste a theme string (Ctrl+V).", {
            box = "", largeBox = true, primary = "Import",
            validate = function(code)
                local ok, result = pcall(function()
                    code = code:gsub("%s+", "")
                    if code:sub(1, 6) ~= "ASHT1:" then error("Expected an ASHT1 theme string.") end
                    local packet = Sync.Codec.Decode(code:sub(7))
                    if type(packet) ~= "table" or type(packet.name) ~= "string" or packet.name == ""
                        or #packet.name > 40 or packet.name:find("[%c|]") then error("Invalid theme name.") end
                    return { name = packet.name, appearance = UI.ValidAppearance(packet.appearance) }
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
                Settings.Say("Theme imported and applied.")
            end,
        })
    end)
    UI.Button(body, "Export profile...", 328, 274, 156, 30, function()
        local ok, code = pcall(Profiles.Export)
        if not ok then Settings.Say(Settings.CleanError(code)); return end
        UI.Dialog("Export profile", "Copy the complete string (Ctrl+C). It contains settings, not character data.",
            { box = code, largeBox = true })
    end)
    UI.Button(body, "Import profile...", 492, 274, 156, 30, function()
        local imported
        UI.Dialog("Import profile", "Paste an ASHP1 profile string (Ctrl+V).", {
            box = "", largeBox = true, primary = "Continue",
            validate = function(code)
                local ok, result = pcall(Profiles.DecodeShare, code)
                if not ok then return Settings.CleanError(result) end
                imported = result
            end,
            onAccept = function()
                UI.Dialog("Name imported profile", "Choose a new name. Existing profiles will not be overwritten.", {
                    box = imported.name, singleLine = true, primary = "Import",
                    validate = function(value)
                        local name = Settings.Trim(value)
                        if name == "" or #name > 40 or name:find("[%c|]") then
                            return "Use a plain profile name of 1-40 characters."
                        end
                        if Profiles.store.saved[name] then return "That profile already exists." end
                    end,
                    onAccept = function(value)
                        local name = Settings.Trim(value)
                        Profiles.store.saved[name] = imported.profile
                        Profiles.Use(name)
                        Settings.Persist()
                        Settings.ShowSection("Profiles & Sharing")
                        Settings.Say("Profile imported and applied.")
                    end,
                })
            end,
        })
    end)
    UI.Label(body, "Themes share appearance; profiles share settings, not character data."
        .. "\nWindow positions stay local. Sync shares character data, not profiles.",
        0, 320, 648, 10, MUTED)
    body.Refresh = function() active:SetText(state.profile) end
    local targets = {
        ["Choose profile"] = { 438, 22, 210, 28 },
        ["Profile applies to this character or account"] = { 0, 88, 430, 50 },
        ["New profile"] = { 0, 196, 210, 30 }, ["Copy from profile"] = { 218, 196, 210, 30 },
        ["Delete profile"] = { 436, 196, 210, 30 }, ["Export current theme"] = { 0, 274, 156, 30 },
        ["Import theme"] = { 164, 274, 156, 30 }, ["Export profile"] = { 328, 274, 156, 30 },
        ["Import profile"] = { 492, 274, 156, 30 },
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
        local unknown = { key = false, name = "Unknown account", entries = {} }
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
    UI.Label(body, "1. TRUST THE OTHER CHARACTER", 0, 0, 650, 11, GOLD)
    UI.Label(body, "Enter the online character's name, then click Trust.",
        0, 20, 650, 10, MUTED)
    local inputBg = UI.Surface(body, 0, 42, 340, 28, { 0.02, 0.025, 0.035, 1 })
    local input = CreateFrame("EditBox", nil, inputBg)
    input:SetPoint("TOPLEFT", 8, -4)
    input:SetPoint("BOTTOMRIGHT", -8, 4)
    input:SetFontObject(ChatFontNormal)
    input:SetAutoFocus(false)
    input:SetMaxLetters(120)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local trustPanel = UI.Surface(body, 0, 84, 636, 92)
    UI.Label(trustPanel, "2. TRUST THIS CHARACTER ON THE OTHER ACCOUNT", 12, 10, 616, 11, TEAL)
    local reciprocal = UI.Label(trustPanel, "", 12, 32, 616, 11)
    reciprocal:SetHeight(30)
    UI.Label(trustPanel, "Trust is separate on each account. Trusting here does not confirm the other side.",
        12, 70, 616, 10, MUTED)
    local peers = UI.Label(body, "", 0, 194, 350, 10, MUTED)
    local trustStatus = UI.Label(body, "", 460, 50, 180, 10, MUTED)
    local review, RefreshReview
    local picker, pickerNotice, RefreshPicker, OpenRecipientPicker
    UI.Label(body, "3. CHOOSE WHO TO SYNC WITH", 0, 238, 650, 11, GOLD)
    local recipientButton = UI.Button(body, "Choose characters...", 0, 260, 260, 30, function()
        OpenRecipientPicker()
    end)
    local recipientCount = UI.Label(body, "No characters selected", 272, 268, 360, 11, MUTED)
    local actionError, Run
    UI.Label(body, "4. CHOOSE WHAT TO EXCHANGE", 0, 322, 330, 11, GOLD)
    UI.Label(body, "Same categories in both directions", 350, 322, 290, 10, TEAL)
    local fullButton = UI.Button(body, "Full sync", 0, 344, 312, 54, function()
        full = true
        RefreshSummary()
    end)
    local customButton = UI.Button(body, "Custom", 324, 344, 312, 54, function()
        full = false
        RefreshSummary()
    end)
    -- Center each title in its own line, above the explanatory text.
    for _, button in ipairs({ fullButton, customButton }) do
        button.text:ClearAllPoints()
        button.text:SetPoint("LEFT", button, "TOPLEFT", 9, -14)
    end
    UI.Label(fullButton, "Exchange all supported shared data.", 9, 32, 296, 10, MUTED)
    UI.Label(customButton, "Choose the categories to exchange.", 9, 32, 296, 10, MUTED)
    local custom = UI.Surface(body, 0, 410, 636, 354)
    UI.Label(custom, "Include in this exchange", 12, 12, 350, 11, MUTED)
    local toggleAll = UI.Button(custom, "Clear selection", 472, 6, 152, 26, function()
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
        local description = UI.Label(custom, category.description, x + 8, y + 28, 290, 9, MUTED)
        description:SetHeight(18)
        categoryDescriptions[index] = description
    end
    local identityHelp = UI.Label(custom, "Character exchanges include identity and removal/restore records. "
        .. "Identity changes can discard obsolete character data.", 12, 298, 616, 10, MUTED)
    identityHelp:SetHeight(42)
    local reviewHeading = UI.Label(body, "5. REVIEW AND START", 0, 0, 640, 11, GOLD)
    local summary = UI.Surface(body, 0, 0, 636, 230)
    UI.Label(summary, "Exchange summary", 14, 12, 440, 13, GOLD)
    local summaryDirection = UI.Label(summary, "BOTH DIRECTIONS", 490, 14, 140, 10, TEAL)
    UI.Label(summary, "With", 14, 42, 105, 11, MUTED)
    local summaryRecipient = UI.Label(summary, "", 124, 42, 500, 11)
    local recipientDetails = UI.Button(summary, "Show selected characters", 14, 0, 260, 26, function()
        recipientsExpanded = not recipientsExpanded
        RefreshSummary()
    end)
    local recipientList = UI.Label(summary, "", 14, 0, 610, 10, MUTED)
    local includesLabel = UI.Label(summary, "Includes", 14, 66, 105, 11, MUTED)
    local summaryIncludes = UI.Label(summary, "", 124, 66, 500, 11)
    local namesLabel = UI.Label(summary, "Account names", 14, 90, 105, 11, MUTED)
    local summaryNames = UI.Label(summary, "", 124, 90, 500, 11, GOLD)
    local details = UI.Button(summary, "Show included categories", 14, 114, 260, 26, function()
        expanded = not expanded
        RefreshSummary()
    end)
    local categoryList = UI.Label(summary, "", 14, 146, 610, 10, MUTED)
    local aliasHelp = UI.Label(summary, "These are your outgoing chosen aliases, including names for other known accounts. "
        .. "The peer may send additional chosen aliases.", 14, 0, 610, 10, MUTED)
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
                error("A selected character is no longer trusted. Choose characters again before starting.")
            end
        end
        local targets = SelectedTargets()
        if #targets == 0 then error("Choose at least one trusted character.") end
        local selection, failures = Selection(), {}
        Data.Schema.ValidateSyncSelection(selection)
        for _, name in ipairs(targets) do
            local ok, problem = pcall(Sync.Start, name, selection)
            if not ok then
                failures[#failures + 1] = Sync.DisplayPeer(name) .. ": " .. Settings.CleanError(problem)
            end
        end
        if #failures > 0 then error("Could not start sync for " .. table.concat(failures, "; ")) end
    end
    -- Both scrollbars need their own gutter inside the outer page's clipped
    -- width. The progress scrollbar must not extend into the outer scrollbar.
    local transferScroll, transferBody = UI.Scroll(body, "AshoholicSyncTransfers", 0, 220, 630, 154)
    transferScroll:EnableMouseWheel(true)
    transferScroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local noTransfers = UI.Label(transferBody, "No exchanges this session.", 8, 8, 590, 11, MUTED)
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
        local detail = transfer.error and ("Error: " .. Settings.CleanError(transfer.error))
            or transfer.cancel or transfer.diagnostic or "Waiting for exchange activity."
        if transfer.receiveStalledSeconds and not transfer.error and not transfer.cancel then
            detail = "No new chunks for " .. ClockText(math.floor(transfer.receiveStalledSeconds)) .. "."
        end
        if transfer.probeQueuePosition then
            detail = "Version check queued (#" .. transfer.probeQueuePosition
                .. "); reply countdown starts after sending."
        end
        if transfer.cancelSeconds then
            detail = detail .. " Confirmation timeout in " .. ClockText(transfer.cancelSeconds) .. "."
        end
        if transfer.receiveWaitKind == "idle timeout" and transfer.receiveStalledSeconds then
            detail = "Receive idle timeout in " .. ClockText(transfer.receiveWaitSeconds) .. ". " .. detail
        end
        if transfer.elapsedSeconds then
            detail = "Elapsed " .. ClockText(math.floor(transfer.elapsedSeconds)) .. "  /  " .. detail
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
        row.cancel = UI.Button(row, "Cancel", 488, 5, 96, 28, function()
            if row.target then Run(Sync.Cancel, row.target) end
        end)
        row.retry = UI.Button(row, "Retry", 396, 5, 78, 28, function()
            if row.target then
                Run(function(target) Sync.Start(target, row.selection) end, row.target)
            end
        end)
        row.fallback = UI.Button(row, "Send anyway", 478, 5, 106, 28, function()
            local target = row.target
            if not target then return end
            UI.Dialog("Sync without reply", Sync.DisplayPeer(target):gsub("|", "||")
                .. " did not reply. The character may be offline, untrusted or running an older addon. "
                .. "Send the account snapshot anyway?", {
                primary = "Send anyway",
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
            UI.TipTitle(row.target and Sync.DisplayPeer(row.target) or "Sync exchange")
            if row.diagnostic then UI.TipLine(row.diagnostic, nil, MUTED) end
            if row.error then UI.TipLine("Error", row.error) end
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
                .. (transfer.selection and "  /  Custom sync" or "  /  Full sync"))
            row.send:SetText(DirectionText("Sending", transfer.send, transfer.sent,
                transfer.sendTotal, transfer.sendSeconds, transfer.sendWaitSeconds, transfer.sendWaitKind))
            row.receive:SetText(DirectionText("Receiving", transfer.receive, transfer.received,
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

        UI.Label(monitor, "SYNC TRANSFER MONITOR", 18, 14, 680, 16, GOLD)
        UI.Label(monitor, "Expanded progress, chunk counts, estimates, and per-character actions.",
            18, 40, 760, 10, MUTED)
        local close = UI.Button(monitor, "X", 0, 0, 28, 26, function() monitor:Hide() end)
        close:ClearAllPoints()
        close:SetPoint("TOPRIGHT", -16, -12)
        UI.Tip(close, "Close window")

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
        noMonitorTransfers = UI.Label(monitorBody, "No exchanges this session.", 12, 12,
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
            UI.Tip(handle, "Resize monitor", "Drag to resize. Right-click to reset size.")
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
        local text = label .. ": " .. (status or "Not observed")
        if count and total then text = text .. "  /  " .. count .. "/" .. total .. " chunks" end
        if waitSeconds and waitKind ~= "idle timeout" then
            text = text .. "  /  " .. waitKind .. " in " .. ClockText(waitSeconds)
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
        peers:SetText(count .. (count == 1 and " trusted character" or " trusted characters"))
        local name = Settings.Trim(input:GetText())
        local ok, key = pcall(Sync.PeerKey, name)
        trustStatus:SetText(name == "" and "Enter a character" or not ok and "Invalid name"
            or trusted[key] and "Trusted here" or "Not trusted here")
        local current
        for _, character in ipairs(UI.model.characters) do
            if character.isPlayer then current = character.name; break end
        end
        reciprocal:SetText("On the other account, open Settings > Accounts & Sharing > Sync, enter "
            .. (current or "this character"):gsub("|", "||") .. " and click Trust. Both must stay online.")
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
                .. (transfer.selection and "  /  Custom" or "  /  Full sync"))
            row.send:SetText(DirectionText("Send", transfer.send, transfer.sent, transfer.sendTotal,
                transfer.sendSeconds, transfer.sendWaitSeconds, transfer.sendWaitKind))
            row.receive:SetText(DirectionText("Receive", transfer.receive, transfer.received,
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
        if actionError then text = text .. "\nError: " .. actionError end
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
        Settings.Say("See sync status and chat for updates.")
    end
    local function TrustInput()
        Run(Sync.Trust, input:GetText())
    end
    input:SetScript("OnEnterPressed", TrustInput)
    UI.Button(body, "Trust", 350, 42, 100, 28, TrustInput)
    startButton = UI.Button(body, "Start sync", 0, 0, 160, 32, function() Run(StartSelected) end)
    UI.Paint(startButton.text, UI.BACKGROUND)
    local manageButton = UI.Button(body, "Manage sync characters...", 376, 184, 260, 30, function()
        if not review then
            review = UI.Popup("AshoholicSyncReview", 660, 480)
            UI.Label(review, "MANAGE SYNC CHARACTERS", 18, 16, 620, 15, GOLD)
            local instructions = UI.Label(review, "Account groupings come from saved snapshots, not proof of ownership. "
                .. "Only trust characters you recognize; both sides must trust each other.",
                18, 42, 620, 11, MUTED)
            instructions:SetHeight(40)
            local scroll, list = UI.Scroll(review, "AshoholicSyncReviewScroll", 18, 90, 624, 318)
            scroll:EnableMouseWheel(true)
            scroll:SetScript("OnMouseWheel", UI.ScrollBy)
            local empty = UI.Label(list, "No trusted or known characters yet. Add a character on the Sync page.",
                8, 8, 570, 11, MUTED)
            local headers, rows, collapsed = {}, {}, {}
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
                    UI.TipTitle("Sync character")
                    UI.TipLine("Character", row.displayTarget)
                    UI.TipLine("Account", row.displayAccount, MUTED)
                    UI.TipLine("A saved name does not prove account ownership or online status.", nil, MUTED)
                    if not row.target then UI.TipLine("This name is not a valid sync target.", nil, MUTED) end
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
                                row.text:SetText(row.displayTarget .. (entry.invalid and "  (invalid name)"
                                    or (entry.trusted and "  (Trusted)" or "  (Not trusted)")))
                                row.action.text:SetText(entry.trusted and "Remove" or "Trust")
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
            end
            UI.Button(review, "Close", 500, 428, 142, 30, function() review:Hide() end)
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
            UI.Label(picker, "CHOOSE WHO TO SYNC WITH", 18, 16, 620, 15, GOLD)
            local hint = UI.Label(picker, "Choose trusted characters. Account groups are based on saved data, "
                .. "not proof of ownership or online status.", 18, 42, 620, 11, MUTED)
            hint:SetHeight(36)
            local scroll, list = UI.Scroll(picker, "AshoholicSyncPickerScroll", 18, 86, 624, 300)
            scroll:EnableMouseWheel(true)
            scroll:SetScript("OnMouseWheel", UI.ScrollBy)
            local empty = UI.Label(list, "No trusted characters yet. Add one on the Sync page.", 8, 8, 570, 11, MUTED)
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
                local badgeText = UI.Label(badge, "Online", 0, 0, 64, 10, { 0.72, 1, 0.77, 1 }, "hint")
                badgeText:ClearAllPoints()
                badgeText:SetPoint("CENTER", badge, "CENTER", 0, 0)
                badgeText:SetJustifyH("CENTER")
                badgeText:SetJustifyV("MIDDLE")
                row.onlineBadge, row.onlineText = badge, badgeText
                row:EnableMouseWheel(true)
                row:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(scroll, delta) end)
                UI.TipProvider(row, function()
                    UI.TipTitle("Trusted character")
                    UI.TipLine("Character", row.peerTarget)
                    UI.TipLine("Account", row.peerAccount, MUTED)
                    if Data.IsSyncPeerResponsive(row.peerKey) then
                        UI.TipLine("Availability", "Replied since this window opened; may no longer be online.")
                    end
                    UI.TipLine("Saved account groupings do not confirm ownership or online status.", nil, MUTED)
                end)
                return row
            end
            RefreshPicker = function()
                local trusted, removed = Data.GetTrustedPeers(), false
                for key in pairs(draftRecipients) do
                    if not trusted[key] then draftRecipients[key], removed = nil, true end
                end
                if removed then pickerNotice:SetText("Some characters are no longer trusted and were removed from the selection.") end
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
            UI.Button(picker, "Select all", 18, 414, 120, 30, function()
                for key in pairs(Data.GetTrustedPeers()) do draftRecipients[key] = true end
                pickerNotice:SetText("")
                RefreshPicker()
            end)
            UI.Button(picker, "Clear selection", 146, 414, 140, 30, function()
                draftRecipients = {}
                pickerNotice:SetText("")
                RefreshPicker()
            end)
            UI.Button(picker, "Cancel", 350, 414, 130, 30, function() picker:Hide() end)
            UI.Button(picker, "Apply", 490, 414, 152, 30, function()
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
                self.rosterElapsed = self.rosterElapsed + delta
                if self.rosterElapsed >= 10 then
                    self.rosterElapsed = 0
                    addon.Collectors.Presence.Refresh()
                end
                if self.presenceElapsed >= 1 then
                    self.presenceElapsed = 0
                    CheckPickerAvailability()
                end
            end)
        end
        pickerNotice:SetText("")
        picker.presenceProblem, picker.presenceElapsed, picker.rosterElapsed = nil, 0, 0
        picker:SetScale(UI.settingsFrame:GetScale())
        picker:Show()
        addon.Collectors.Presence.Refresh()
        CheckPickerAvailability()
        RefreshPicker()
        picker:Raise()
    end
    progressHeading = UI.Label(body, "EXCHANGE PROGRESS", 0, 0, 450, 11, GOLD)
    openMonitorButton = UI.Button(body, "Open monitor", 0, 0, 140, 28, function()
        OpenTransferMonitor()
    end)
    UI.Tip(openMonitorButton, "Open transfer monitor",
        "View wider progress cards and actions in a separate, resizable window.")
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
        fullButton.text:SetText("Full sync")
        customButton.text:SetText("Custom")
        UI.Paint(fullButton.text, full and GOLD or UI.STYLE.buttonText)
        UI.Paint(customButton.text, full and UI.STYLE.buttonText or GOLD)
        fullButton:SetBackdropBorderColor(unpack(full and GOLD or UI.BUTTON_BORDER))
        customButton:SetBackdropBorderColor(unpack(full and UI.BUTTON_BORDER or GOLD))
        startButton:SetBackdropColor(unpack(GOLD))
        startButton:SetBackdropBorderColor(unpack(GOLD))
        summary:SetBackdropBorderColor(unpack(GOLD))
        local titles, includeNames, all = {}, full, true
        for index, category in ipairs(categories) do
            categoryButtons[index].text:SetText(category.title)
            UI.SetCheckbox(categoryButtons[index], selected[index])
            if full or selected[index] then
                titles[#titles + 1] = category.title
                if category.key == "names" then includeNames = true end
            end
            if not selected[index] then all = false end
        end
        toggleAll.text:SetText(all and "Clear selection" or "Select all")
        local targets, displayTargets = SelectedTargets(), {}
        for _, name in ipairs(targets) do
            displayTargets[#displayTargets + 1] = Sync.DisplayPeer(name):gsub("|", "||")
        end
        local manyRecipients = #targets > 3
        recipientCount:SetText(#targets == 0 and "No characters selected"
            or (#targets .. (#targets == 1 and " character selected" or " characters selected")))
        summaryRecipient:SetText(#targets == 0 and "Choose characters"
            or manyRecipients and (#targets .. " characters selected") or table.concat(displayTargets, ", "))
        UI.SetVisible(recipientDetails, manyRecipients)
        UI.SetVisible(recipientList, manyRecipients and recipientsExpanded)
        recipientDetails.text:SetText(recipientsExpanded and "Hide selected characters" or "Show selected characters")
        recipientList:SetText(table.concat(displayTargets, ", "))
        summaryIncludes:SetText(full and "All supported shared data"
            or (#titles > 0 and table.concat(titles, "; ") or "Nothing selected"))
        local names = {}
        if includeNames then
            for id, record in pairs(Data.GetSharedAccountNames()) do
                names[#names + 1] = record.reset and ("Reset shared name (" .. id:sub(-8) .. ")")
                    or record.name:gsub("|", "||")
            end
            table.sort(names)
        end
        summaryNames:SetText(not includeNames and "Not included" or (#names > 0 and table.concat(names, ", ")
            or "No explicitly chosen names"))
        UI.SetVisible(details, full)
        UI.SetVisible(categoryList, full and expanded)
        UI.SetVisible(aliasHelp, includeNames)
        details.text:SetText(expanded and "Hide included categories" or "Show included categories")
        categoryList:SetText(table.concat(titles, "; "))
        preservation:SetText(full and "Only this account's character data is sent. Settings, detected login names "
            .. "and other accounts' character snapshots stay local."
            or "Unselected data stays unchanged for matching characters. Excluding data does not erase previously received copies.")
        actionHint:SetText(#targets == 0 and "Choose at least one trusted character."
            or #titles == 0 and "Select at least one category to exchange."
            or "Keep both characters online until sending and receiving finish.")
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
        if label == "Manage sync characters" then target = manageButton
        elseif label == "Choose sync characters" or label == "Sync all trusted" then
            target = recipientButton
            if label == "Sync all trusted" then message = "Choose characters, then use Select all." end
        elseif label == "Full or Custom sync" then
            return Settings.SearchArea(body, 0, 322, body:GetWidth(), 76, pageScroll)
        elseif label == "Start sync" then target = startButton
        elseif label == "Sync progress" or label == "Cancel sync" or label == "Retry sync" then
            target = transferScroll
            if label ~= "Sync progress" then message = "Choose an exchange with that action available." end
        else
            for index, category in ipairs(categories) do
                if label == category.title or (label == "Include account names" and category.key == "names") then
                    if full then
                        target = customButton
                        message = "Choose Custom to see the individual sync categories."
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
    local diagnosticsHeading = UI.Label(content, "TROUBLESHOOTING", 0, 0, 620, 11, GOLD)
    local diagnosticsText = UI.Label(content, "Generate a redacted technical report to review and copy for support. "
        .. "Names, notes, balances and raw errors are excluded. Nothing is uploaded or posted to chat.",
        0, 0, 620, 11, MUTED)
    diagnosticsText:ClearAllPoints()
    diagnosticsText:SetPoint("TOPLEFT", diagnosticsHeading, "BOTTOMLEFT", 0, -14)
    local reportWindow, reportBox, reportScroll, reportText
    local generate = UI.Button(content, "Generate diagnostics report...", 0, 0, 300, 30, function()
        -- Build only on this explicit click. The report's adapters inspect
        -- existing state without requesting data or serializing raw records.
        local generated = addon.Integrations.Diagnostics.BuildReport()
        if not reportWindow then
            reportWindow = UI.Popup("AshoholicDiagnosticsReport", 700, 530)
            UI.Label(reportWindow, "REDACTED DIAGNOSTICS REPORT", 18, 16, 664, 15, GOLD)
            local instructions = UI.Label(reportWindow, "Review the complete report below. Click Select all, then "
                .. "press Ctrl+C to copy. Sharing is your choice; no data is sent automatically.",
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
            reportBox:SetFontObject(ChatFontNormal)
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
            UI.Button(reportWindow, "Select all", 18, 480, 160, 30, function()
                reportBox:SetFocus()
                reportBox:HighlightText()
            end)
            UI.Button(reportWindow, "Close", 522, 480, 160, 30, function() reportWindow:Hide() end)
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
    local swapHeading = UI.Label(content, "SETTING UP SWAP", 0, 0, 620, 11, GOLD)
    swapHeading:ClearAllPoints()
    swapHeading:SetPoint("TOPLEFT", generate, "BOTTOMLEFT", 0, -24)
    local swapStatus = UI.Label(content, "", 0, 0, 620, 11, TEAL)
    swapStatus:ClearAllPoints()
    swapStatus:SetPoint("TOPLEFT", swapHeading, "BOTTOMLEFT", 0, -14)
    local swapText = UI.Label(content, "Swap needs FastSwap enabled and its character-selection hook "
        .. "installed in each game installation.\n\n"
        .. "Close WoW and the Ebonhold launcher. In the installed Interface\\AddOns\\FastSwap folder, "
        .. "double-click Repair-FastSwap.cmd and follow its instructions.\n\n"
        .. "Restart the game and try Swap. Ebonhold updates can replace the hook; repeat these steps if "
        .. "Swap stops at character selection. See the README for more details.",
        0, 0, 620, 11)
    swapText:ClearAllPoints()
    swapText:SetPoint("TOPLEFT", swapStatus, "BOTTOMLEFT", 0, -14)
    local heading = UI.Label(content, "SAVED OBSERVATIONS", 0, 0, 620, 11, GOLD)
    heading:ClearAllPoints()
    heading:SetPoint("TOPLEFT", swapText, "BOTTOMLEFT", 0, -20)
    local text = UI.Label(content, "Unknown means no observation has been received; it is not zero.\n\n"
        .. "Torment access and Prestige are account-wide; the selected Torment is character-specific.\n\n"
        .. "Raid Available / Looted describes the last complete loot reply, not access to a raid. "
        .. "Dungeon Tracked is a planning choice; Slayed is a temporary live observation.\n\n"
        .. "Trials show last-observed personal records. Use the Trials leaderboard Refresh button "
        .. "or open the companion's boards to update them.\n\n"
        .. "Open the Call Board on each character to refresh activities. Equipped item level also updates from gear.",
        0, 0, 620, 11)
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -14)
    local syncHeading = UI.Label(content, "HOW TO SYNC ACCOUNTS", 0, 0, 620, 11, GOLD)
    syncHeading:ClearAllPoints()
    syncHeading:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -20)
    local syncText = UI.Label(content, "1. Install the same Ashoholic version on both accounts and log in "
        .. "to one character on each account.\n\n"
        .. "2. On each account, open Settings > Accounts & Sharing > Sync, enter the other online character's name and click Trust. "
        .. "Use Character-Realm if needed; a name alone means your current realm.\n\n"
        .. "3. Choose one or more trusted characters, then choose Full sync or Custom. Custom shows category "
        .. "checkboxes; the same categories are exchanged in both directions. Review the Exchange summary, "
        .. "including the actual outgoing chosen account names, then click Start sync. "
        .. "Each character is checked before sending. "
        .. "A peer that does not reply in 10 seconds is skipped. Custom requires updated peers and never "
        .. "falls back to Full; only Full offers a confirmed Send anyway option.\n\n"
        .. "4. Keep both characters online until both transfers finish. Watch the sync monitor for progress "
        .. "and confirmations; some errors also appear in chat. "
        .. "large transfers can take several minutes. Unchecked categories are not sent and do not clear "
        .. "previously received observations. Character identity and removal/restore records still travel "
        .. "with character exchanges to prevent mixing deleted or recreated characters.\n\n"
        .. "After syncing, use Manage sync characters on each account to approve other characters individually. "
        .. "New characters must first be observed and synced through an already trusted character.\n\n"
        .. "Only trust characters you know. Sync shares this account's observations and explicitly chosen "
        .. "account aliases, not settings or automatically detected login names.",
        0, 0, 620, 11)
    syncText:ClearAllPoints()
    syncText:SetPoint("TOPLEFT", syncHeading, "BOTTOMLEFT", 0, -14)
    -- Recalculate the scrollable height when a theme changes the font size.
    body.Refresh = function()
        local addonStatus, hookStatus = addon.Integrations.FastSwap.GetStatus()
        swapStatus:SetText("FastSwap: " .. addonStatus .. "\nHook: " .. hookStatus)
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
        local target = label == "Generate diagnostics report" and generate
            or label == "FastSwap installation and hook status" and swapHeading
            or label == "What the data means" and heading
            or label == "How to sync accounts" and syncHeading
        if not target then return end
        local top, targetTop = content:GetTop(), target:GetTop()
        if not top or not targetTop then return end
        return Settings.SearchArea(content, 0, top - targetTop,
            math.min(content:GetWidth(), target:GetWidth()), math.max(20, target:GetHeight()), scroll)
    end
end

local function BuildInventory(body)
    UI.Label(body, "INVENTORY", 0, 0, 650, 11, GOLD)
    Settings.Toggle(body, "Show keyring items", 0, 32, 350,
        function() return state.showKeyringItems end, function(value)
            state.showKeyringItems = value
            if UI.RefreshItems then UI.RefreshItems() end
        end)
    UI.Label(body, "Applies to Inventory and Search All, not collection or ownership totals.", 0, 70, 650, 10, MUTED)
    local collector = addon.Collectors.Items
    Settings.Toggle(body, "Load new bank item details until logout", 0, 108, 420,
        collector.IsBankDetailSessionEnabled, function(value)
            collector.SetBankDetailSessionEnabled(value)
            if UI.RefreshItems then UI.RefreshItems() end
        end)
    UI.Label(body, "Load details also enables this session option. Requests are paced and retries are limited.",
        0, 146, 650, 10, MUTED)
    Settings.Toggle(body, "Ashoholic tooltip counts", 0, 182, 350,
        function() return state.itemTooltipOwnership end, function(value)
            state.itemTooltipOwnership = value
            if UI.Refresh then UI.Refresh() end
        end)
    Settings.Toggle(body, "Game tooltip counts", 0, 218, 350,
        function() return state.gameTooltipOwnership end, function(value)
            state.gameTooltipOwnership = value
            if UI.Refresh then UI.Refresh() end
        end)
    body.SearchTarget = function(label)
        local positions = { ["Show keyring items"] = 32, ["Load new bank item details until logout"] = 108,
            ["Ashoholic tooltip counts"] = 182, ["Game tooltip counts"] = 218 }
        local y = positions[label]
        if y then return Settings.SearchArea(body, 0, y, label == "Load new bank item details until logout" and 420 or 350, 28) end
    end
end

Settings.sections.Inventory = { build = BuildInventory, reset = function()
    state.showKeyringItems = true
    state.itemTooltipOwnership = UI.STATE_DEFAULTS.itemTooltipOwnership
    state.gameTooltipOwnership = UI.STATE_DEFAULTS.gameTooltipOwnership
    addon.Collectors.Items.SetBankDetailSessionEnabled(false)
    if UI.RefreshItems then UI.RefreshItems() end
end, search = { "Show keyring items", "Load new bank item details until logout",
    "Ashoholic tooltip counts", "Game tooltip counts" } }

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
    for key in pairs(Data.GetTrustedPeers()) do Data.SetTrustedPeer(key, nil) end
end }
Settings.sections.Help = { build = BuildHelp }

Settings.sections["Roster Columns"].search = {
    "Column order and width", "Show parked-run detail panel",
}
for _, column in ipairs(UI.COLUMNS) do
    local options = Settings.sections["Roster Columns"].search
    options[#options + 1] = column.title .. " column"
end
Settings.sections["Numbers & Currency"].search = {
    { "Soul Ash number format", "full compact" }, { "Soul Shards number format", "full compact" },
    { "Soul Essence number format", "full compact" }, { "Artisan Soul number format", "full compact" },
    { "Gold number format", "full compact" }, { "Gold denominations", "letters coin icons g s c" },
    "Show silver and copper in Roster",
}
Settings.sections["Tabs & Views"].search = {
    { "Show tabs", "raids dungeons activities progression trials" },
    { "When the window opens", "last used tab roster raids dungeons activities progression trials" },
    { "Sidebar position", "navigation left right" },
    "Open Ashoholic on login", "Hide automatically in combat", "Lock window position",
    "Escape closes the window", "Show Swap buttons", "Indent character rows",
}
Settings.sections.Accounts.search = {
    "Rename account alias", "Restore default account name", "Account color", "Start collapsed",
    "Account characters", "Character note", "Remove character", "Remove account",
}
Settings.sections.Alerts.search = {
    { "Show alerts as", "chat message center screen silent badge" }, "Send test alert",
}
for _, option in ipairs(UI.ALERT_OPTIONS) do
    local options = Settings.sections.Alerts.search
    options[#options + 1] = { option.label, option.tab }
end
Settings.sections["Profiles & Sharing"].search = {
    "Choose profile", "Profile applies to this character or account", "New profile", "Copy from profile",
    "Delete profile", "Export current theme", "Import theme", "Export profile", "Import profile",
}
Settings.sections.Sync.search = {
    { "Manage sync characters", "trust untrust known peers" },
    { "Choose sync characters", "select trusted peers sync all trusted" },
    { "Full or Custom sync", "categories selection" },
    { "Include account names", "aliases" }, "Start sync", "Sync progress", "Cancel sync", "Retry sync",
}
for _, category in ipairs(Data.Schema.SYNC_CATEGORIES) do
    local options = Settings.sections.Sync.search
    options[#options + 1] = category.title
end
Settings.sections.Help.search = {
    { "Generate diagnostics report", "support troubleshooting redacted" },
    { "FastSwap installation and hook status", "character swap glue repair" },
    "What the data means", "How to sync accounts",
}
