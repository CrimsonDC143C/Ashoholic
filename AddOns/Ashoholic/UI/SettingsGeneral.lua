-- The non-appearance sections of the live Settings window.
local addonName = ...
local addon = _G[addonName]
local UI, Data, Sync = addon.UI, addon.Data, addon.Sync
local Settings, state, Profiles = UI.Settings, UI.state, UI.Profiles
local GOLD, MUTED, TEAL = UI.GOLD, UI.MUTED, UI.TEAL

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
    UI.Label(body, "Compact values are rounded; hover for the exact amount.", 0, 330, 650, 10, MUTED)
end

local function BuildColumns(body)
    UI.Label(body, "Choose columns beside the character name. Use < / > to reorder; drag header edges to resize.",
        0, 0, 660, 11, GOLD)
    local buttons = {}
    local notice = UI.Label(body, "", 0, 315, 660, 11, GOLD)
    local function Index(key)
        for index, selected in ipairs(UI.columnOrder) do
            if selected == key then return index end
        end
    end
    local function RefreshColumns()
        for index, column in ipairs(UI.COLUMNS) do
            local selected = Index(column.key)
            buttons[index].text:SetText((selected and "[x] " .. selected .. ". " or "[ ] ") .. column.title)
        end
        UI.Refresh()
    end
    for index, column in ipairs(UI.COLUMNS) do
        local key = column.key
        local x, y = ((index - 1) % 2) * 330, 32 + math.floor((index - 1) / 2) * 38
        buttons[index] = UI.Button(body, "", x, y, 240, 28, function()
            local selected = Index(key)
            notice:SetText("")
            if selected then
                table.remove(UI.columnOrder, selected)
                for priority = #state.rosterSort, 1, -1 do
                    if state.rosterSort[priority].key == key then table.remove(state.rosterSort, priority) end
                end
            else
                UI.columnOrder[#UI.columnOrder + 1] = key
            end
            RefreshColumns()
            Settings.Persist()
        end)
        for direction = -1, 1, 2 do
            local step = direction
            UI.Button(body, step == -1 and "<" or ">", x + (step == -1 and 248 or 286), y, 34, 28, function()
                local selected = Index(key)
                if selected and selected + step >= 1 and selected + step <= #UI.columnOrder then
                    UI.columnOrder[selected], UI.columnOrder[selected + step] =
                        UI.columnOrder[selected + step], UI.columnOrder[selected]
                    RefreshColumns()
                    Settings.Persist()
                else
                    notice:SetText("Select this column first; only selected columns can move.")
                end
            end)
        end
    end
    Settings.Toggle(body, "Show parked-run detail panel", 0, 273, 420,
        function() return state.detail end, function(value) state.detail = value; UI.Refresh() end)
    UI.Label(body, "Hiding the detail panel gives the roster the full width.", 0, 342, 660, 10, MUTED)
    body.Refresh = RefreshColumns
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
    UI.Label(body, "WHEN THE WINDOW OPENS", 0, 112, 400, 11, GOLD)
    Settings.Choices(body, { { "last", "Last used tab" }, { "Roster", "Roster" },
        { "Raids", "Raids & Dungeons" }, { "Activities", "Activities" },
        { "Progression", "Progression" }, { "Trials", "Trials" } }, 0, 134, 210, 3,
        function() return state.openTab end, function(value) state.openTab = value end)
    UI.Label(body, "EXTRAS", 0, 218, 400, 11, GOLD)
    for index, entry in ipairs({ { "openLogin", "Open Ashoholic on login" },
        { "combatHide", "Hide automatically in combat" }, { "lockWindow", "Lock window position" },
        { "escClose", "Escape closes the window" } }) do
        local key = entry[1]
        Settings.Toggle(body, entry[2], ((index - 1) % 2) * 330, 240 + math.floor((index - 1) / 2) * 34, 320,
            function() return state.window[key] end,
            function(value) state.window[key] = value; UI.Refresh() end)
    end
    Settings.Toggle(body, "Show Swap buttons", 0, 308, 320,
        function() return state.showSwap end,
        function(value) state.showSwap = value; UI.Refresh() end)
    UI.Label(body, "Combat hiding does not reopen the window automatically.", 0, 352, 660, 10, MUTED)
end

local function BuildAccounts(body)
    UI.Label(body, "CURRENT ACCOUNT ALIAS", 0, 0, 660, 11, GOLD)
    local input = CreateFrame("EditBox", nil, body, "InputBoxTemplate")
    input:SetPoint("TOPLEFT", 8, -26)
    input:SetSize(300, 28)
    input:SetAutoFocus(false)
    input:SetMaxLetters(32)
    local function Current()
        for _, account in ipairs(UI.ReadModel().accounts) do
            if account.isCurrent then return account end
        end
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
        input:ClearFocus()
        UI.Refresh()
        Settings.ShowSection("Accounts")
        Settings.Say("Account alias saved.")
    end
    local function RenameCurrent(name)
        local account = Current()
        if not account then Settings.Say("The current account is not available yet."); return end
        Rename(account, name)
    end
    UI.Button(body, "Rename", 322, 26, 120, 28, function() RenameCurrent(input:GetText()) end)
    UI.Button(body, "Restore default", 452, 26, 160, 28, function()
        local account = Current()
        if account then Rename(account, UI.AccountConfig(account.id).originalName or account.name, true) end
    end)
    input:SetScript("OnEnterPressed", function() RenameCurrent(input:GetText()) end)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local heading = UI.Label(body, "ALL ACCOUNTS", 0, 82, 470, 11, GOLD)
    UI.NoWrap(heading)
    local scroll, list = UI.Scroll(body, "AshoholicSettingsAccounts", 0, 104, 660, 270)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local rows, characterRows = {}, {}
    local selectedAccountId
    local back = UI.Button(body, "Back to accounts", 490, 76, 158, 26, function()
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
        UI.Button(row, "Color...", 192, 6, 76, 28, function()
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
        UI.Button(row, "Rename", 276, 6, 78, 28, function()
            local account = row.account
            if not account then return end
            local id = account.id
            UI.Dialog("Rename account", "Chosen aliases are shared with trusted sync partners.", {
                box = account.name, primary = "Rename", validate = ValidateName,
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
        Settings.Toggle(row, "Start collapsed", 362, 6, 154,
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
        row.remove = UI.Button(row, "Remove", 524, 40, 96, 28, function()
            local account = row.account
            if not account or account.isCurrent then return end
            local id = account.id
            local name = account.name:gsub("|", "||")
            UI.Dialog("Remove account", "Remove " .. name .. " and its saved characters from this "
                .. "installation? Trust stays in place, and a later sync can import it again.", {
                primary = "Remove",
                onAccept = function()
                    Data.RemoveAccount(id)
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
            local character, account = row.character, row.account
            if not character or not account then return end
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
                    Settings.ShowSection("Accounts")
                    Settings.Say(text == "" and "Character note cleared." or "Character note saved.")
                end,
            })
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
        local current = Current()
        if not input:HasFocus() then input:SetText(current and current.name or "") end
        local selected
        for _, account in ipairs(accounts) do
            if account.id == selectedAccountId then selected = account; break end
        end
        if selectedAccountId and not selected then selectedAccountId = nil end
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
                row.name:SetText(character.name .. " - " .. character.realm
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
                row.name:SetText(account.name .. (account.isCurrent and "  (current)" or ""))
                row.swatch:SetVertexColor(unpack(account.color or UI.STYLE.accountText))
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
        local height = math.max(270, selected and count * 46 or #accounts * 80)
        list:SetHeight(height)
        UI.ClampScroll(scroll, height, 270)
        Settings.UpdateAll()
    end
end

local function BuildAlerts(body)
    UI.Label(body, "REMIND ME ABOUT", 0, 0, 400, 11, GOLD)
    for index, option in ipairs(UI.ALERT_OPTIONS) do
        local key = option.key
        Settings.Toggle(body, option.label, 0, 22 + (index - 1) * 34, 420,
            function() return state.alerts[key] end,
            function(value) state.alerts[key] = value; UI.Refresh() end)
    end
    UI.Label(body, "SHOW ALERTS AS", 0, 202, 400, 11, GOLD)
    Settings.Choices(body, { { "chat", "Chat message" }, { "center", "Center of screen" },
        { "silent", "Silent (badge only)" } }, 0, 224, 210, 3,
        function() return state.alertStyle end, function(value) state.alertStyle = value end)
    UI.Button(body, "Send test alert", 0, 274, 210, 30, function()
        UI.TestAlert()
        UI.Refresh()
        Settings.Say("Test reminder sent.")
    end)
end

local function BuildProfiles(body)
    UI.Label(body, "ACTIVE PROFILE", 0, 0, 640, 11, GOLD)
    local active = UI.Label(body, "", 0, 28, 380, 12)
    UI.Button(body, "Choose profile...", 438, 22, 210, 28, function()
        UI.Dialog("Choose profile", "Saved profiles: " .. table.concat(Profiles.Names(), ", "), {
            box = state.profile, primary = "Use",
            validate = function(name) if not Profiles.store.saved[name] then return "Enter an existing profile name." end end,
            onAccept = function(name) Profiles.Use(name); Settings.ShowSection("Profiles & Sharing") end,
        })
    end)
    UI.Label(body, "PROFILE APPLIES TO", 0, 72, 400, 11, GOLD)
    Settings.Choices(body, { { "character", "This character" }, { "account", "This account" } }, 0, 94, 210, 2,
        function() return state.profileScope end,
        function(scope) state.profileScope = scope; Profiles.Bind(state.profile) end)
    UI.Button(body, "New profile...", 0, 146, 210, 30, function()
        UI.Dialog("New profile", "Copies your current settings; changes save automatically.", {
            box = "", primary = "Create",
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
    UI.Button(body, "Copy from...", 218, 146, 210, 30, function()
        UI.Dialog("Copy profile", "Enter an existing profile to copy into '" .. state.profile .. "'.", {
            box = "", primary = "Copy",
            validate = function(name) if not Profiles.store.saved[name] then return "Enter an existing profile name." end end,
            onAccept = function(name)
                local target = state.profile
                Profiles.store.saved[target] = UI.Clone(Profiles.store.saved[name])
                Profiles.Use(target)
                Settings.ShowSection("Profiles & Sharing")
            end,
        })
    end)
    UI.Button(body, "Delete profile", 436, 146, 210, 30, function()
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
    UI.Label(body, "SHARE THEMES", 0, 202, 400, 11, GOLD)
    UI.Button(body, "Export current theme...", 0, 224, 260, 30, function()
        local code = "ASHT1:" .. Sync.Codec.Encode({ name = state.theme or "Imported theme", appearance = UI.CaptureTheme() })
        UI.Dialog("Export theme", "Copy this string (Ctrl+C) and share it with friends.", { box = code })
    end)
    UI.Button(body, "Import theme...", 268, 224, 260, 30, function()
        local imported
        UI.Dialog("Import theme", "Paste a theme string (Ctrl+V).", {
            box = "", primary = "Import",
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
    UI.Label(body, "Profiles and themes are local; character-data sync does not transmit settings.", 0, 274, 660, 10, MUTED)
    body.Refresh = function() active:SetText(state.profile .. " / changes save automatically") end
end

local function BuildSync(body)
    UI.Label(body, "IN-GAME SYNC", 0, 0, 650, 11, GOLD)
    UI.Label(body, "Both characters must be online and trust each other. Settings stay local.",
        0, 24, 650, 11, MUTED)
    local peers = UI.Label(body, "", 0, 54, 650, 11)
    UI.Label(body, "ADD A CHARACTER", 0, 132, 650, 11, GOLD)
    UI.Label(body, "Enter Character or Character-Realm.", 0, 154, 650, 10, MUTED)
    local inputBg = UI.Surface(body, 0, 176, 340, 28, { 0.02, 0.025, 0.035, 1 })
    local input = CreateFrame("EditBox", nil, inputBg)
    input:SetPoint("TOPLEFT", 8, -4)
    input:SetPoint("BOTTOMRIGHT", -8, 4)
    input:SetFontObject(ChatFontNormal)
    input:SetAutoFocus(false)
    input:SetMaxLetters(120)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local review, RefreshReview
    local progress, actionError
    local function RefreshPeers()
        local count = 0
        for _ in pairs(Data.GetTrustedPeers()) do count = count + 1 end
        peers:SetText(count .. (count == 1 and " trusted character" or " trusted characters"))
    end
    local function RefreshStatus()
        local text = Sync.GetStatus()
        if actionError then text = text .. "\nError: " .. actionError end
        progress:SetText(text)
    end
    local function Run(action, argument)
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
    UI.Button(body, "Trust", 350, 176, 100, 28, function() Run(Sync.Trust, input:GetText()) end)
    UI.Button(body, "Manage sync characters...", 0, 80, 260, 30, function()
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
                row.text = UI.Label(row, "", 12, 8, 350, 11)
                row.text:SetHeight(20)
                UI.NoWrap(row.text)
                row.sync = UI.Button(row, "Sync", 390, 3, 90, 28, function()
                    if row.target then Run(Sync.Start, row.target) end
                end)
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
                UI.TipProvider(row.sync, ReviewTip)
                UI.TipProvider(row.action, ReviewTip)
                return row
            end
            RefreshReview = function()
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
                        local ok, key = pcall(Sync.PeerKey, target)
                        if character.name:find("[%s%-]") then ok = false end
                        if ok then
                            local entry = entries[key]
                            if not entry then
                                entry = { owners = {}, ownerCount = 0 }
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
                            group.entries[#group.entries + 1] = { display = target, invalid = true }
                        end
                    end
                end
                local unknown = { key = false, name = "Unknown account", entries = {} }
                for key, name in pairs(trustedPeers) do
                    local entry = entries[key] or { owners = {}, ownerCount = 0 }
                    entry.target, entry.trusted = name, true
                    entries[key] = entry
                end
                for _, entry in pairs(entries) do
                    if entry.known or entry.trusted then
                        -- A name found on multiple accounts cannot identify its owner.
                        local group = entry.ownerCount == 1 and byAccount[entry.owner] or nil
                        group = group or unknown
                        entry.display = entry.target
                        group.entries[#group.entries + 1] = entry
                    end
                end
                table.sort(groups, function(left, right)
                    local a, b = string.lower(left.name), string.lower(right.name)
                    if a == b then return left.key < right.key end
                    return a < b
                end)
                groups[#groups + 1] = unknown
                local headerCount, rowCount, y = 0, 0, 0
                for _, group in ipairs(groups) do
                    if #group.entries > 0 then
                        table.sort(group.entries, function(left, right)
                            local a, b = string.lower(left.display), string.lower(right.display)
                            if a == b then return left.display < right.display end
                            return a < b
                        end)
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
                                UI.SetVisible(row.sync, row.target ~= nil and entry.trusted)
                                row:ClearAllPoints()
                                row:SetPoint("TOPLEFT", 0, -y)
                                row:Show()
                                UI.RefreshTip(row)
                                UI.RefreshTip(row.sync)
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
    UI.Button(body, "Sync all trusted", 270, 80, 210, 30, function() Run(Sync.StartAll) end)
    UI.Label(body, "STATUS", 0, 222, 650, 11, GOLD)
    progress = UI.Label(body, "", 0, 246, 650, 10, TEAL)
    progress:SetHeight(80)
    local elapsed = 0
    body:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= 0.5 then elapsed = 0; RefreshStatus() end
    end)
    body.Refresh = function()
        RefreshPeers()
        RefreshStatus()
        if review and review:IsShown() then RefreshReview() end
    end
end

local function BuildHelp(body)
    local scroll, content = UI.Scroll(body, "AshoholicSettingsHelp", 0, 0, 660, 420)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local swapHeading = UI.Label(content, "SETTING UP SWAP", 0, 0, 620, 11, GOLD)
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
        .. "Dungeon Tracked is a planning choice, not a kill or loot record.\n\n"
        .. "Trials show last-observed personal records. Use the Trials leaderboard Refresh button "
        .. "or open the companion's boards to update them.\n\n"
        .. "Open the Call Board on each character to refresh activities and equipped item level.",
        0, 0, 620, 11)
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -14)
    local syncHeading = UI.Label(content, "HOW TO SYNC ACCOUNTS", 0, 0, 620, 11, GOLD)
    syncHeading:ClearAllPoints()
    syncHeading:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -20)
    local syncText = UI.Label(content, "1. Install the same Ashoholic version on both accounts and log in "
        .. "to one character on each account.\n\n"
        .. "2. On each account, open Settings > Sync, enter the other online character's name and click Trust. "
        .. "Use Character-Realm if needed; a name alone means your current realm.\n\n"
        .. "3. On either account, open Manage sync characters and click Sync beside the trusted "
        .. "character (or click Sync all trusted).\n\n"
        .. "4. Keep both characters online until both transfers finish. Watch chat for confirmations or errors; "
        .. "large transfers can take several minutes.\n\n"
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
        local height = math.max(420, math.ceil(swapHeading:GetStringHeight() + swapText:GetStringHeight()
            + swapStatus:GetStringHeight() + 14
            + heading:GetStringHeight() + text:GetStringHeight()
            + syncHeading:GetStringHeight() + syncText:GetStringHeight() + 92))
        content:SetHeight(height)
        UI.ClampScroll(scroll, height, 420)
    end
end

Settings.sections["Roster Columns"] = { build = BuildColumns, reset = function()
    UI.SetColumnOrder(UI.DEFAULT_COLUMN_ORDER)
    state.columnWidths, state.rosterSort, state.rosterOffset = {}, {}, 0
    state.detail = UI.STATE_DEFAULTS.detail
end }
Settings.sections["Numbers & Currency"] = { build = BuildNumbers, reset = function()
    state.numberFormats = UI.Clone(UI.STATE_DEFAULTS.numberFormats)
    state.goldDenominations = UI.STATE_DEFAULTS.goldDenominations
    UI.ReadModel(true)
    UI.Refresh()
end }
Settings.sections["Tabs & Views"] = { build = BuildTabs, reset = function()
    state.hiddenTabs, state.window = {}, UI.Clone(UI.STATE_DEFAULTS.window)
    state.openTab = "last"
    state.showSwap = UI.STATE_DEFAULTS.showSwap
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
