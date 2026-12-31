-- Search saved observations and settings metadata, then open the owning page.
-- This file reads UI.model copies only; result actions reuse existing UI APIs.
local addonName = ...
local addon = _G[addonName]
local UI = addon.UI
local Text = addon.Locale.Text
UI.GlobalSearch = UI.GlobalSearch or {}
local SEARCH_RESULT_LIMIT = 40
local RESULT_HEIGHT = 44

local function Searchable(text, words)
    text = addon.Locale.Lower(tostring(text or ""))
    for _, word in ipairs(words) do
        if not text:find(word, 1, true) then return false end
    end
    return true
end

local function ItemName(item)
    if item.name and item.name ~= "" then return item.name end
    return "#" .. tostring(item.itemId or item.id or "?")
end

local function AccountName(account)
    return account.name .. (account.visible and "" or " (" .. Text("hidden") .. ")")
end

local function AddResult(results, query, words, result)
    local category = result.category or ""
    local context = result.context or ""
    local searchable = table.concat({
        result.label or "", category, context, result.searchText or "",
    }, " ")
    if not Searchable(searchable, words) then return false end

    local loweredLabel = addon.Locale.Lower(result.label or "")
    result.rank = loweredLabel == query and 0
        or string.find(loweredLabel, query, 1, true) == 1 and 1 or 2
    result.sortLabel = loweredLabel
    result.sortContext = addon.Locale.Lower(context)
    results[#results + 1] = result
    return true
end

local function AddCharacterResults(results, query, words)
    for _, character in ipairs(UI.model.characters) do
        local target, account = character, character.account
        AddResult(results, query, words, {
            key = "character:" .. target.key,
            label = target.name,
            category = Text("roster"),
            context = target.realm .. " - " .. AccountName(account),
            searchText = "character " .. (target.class or ""),
            order = 1,
            open = function()
                if not account.visible then UI.SetAccountVisible(account, true) end
                UI.ShowTab("Roster")
                UI.state.selectedKey = target.key
                UI.Refresh()
            end,
        })
    end
end

local function VisitSnapshot(snapshot, visit)
    if not snapshot then return end
    -- Bags and banks use containers; equipped gear stores its slots directly.
    for _, container in ipairs(snapshot.containers or {}) do
        for _, item in ipairs(container.items or {}) do visit(item) end
    end
    for _, item in ipairs(snapshot.slots or {}) do visit(item) end
end

local function AddItemResults(results, query, words)
    local seen = {}
    local function AddItem(item, character, account, location)
        local id = item.itemId or item.id
        if id == nil then return end
        local key = tostring(id)
        if seen[key] then return end
        local name = ItemName(item)
        local context = character
            and (character.name .. " - " .. character.realm .. " - " .. AccountName(account) .. " / " .. location)
            or (AccountName(account) .. " / " .. location)
        local added = AddResult(results, query, words, {
            key = "item:" .. key,
            label = name,
            category = Text("items"),
            context = context,
            searchText = "item " .. key,
            order = 2,
            open = function()
                if not account.visible then UI.SetAccountVisible(account, true) end
                UI.ShowTab("Items")
                UI.OpenItemSearch(name)
            end,
        })
        if added then seen[key] = true end
    end

    for _, character in ipairs(UI.model.characters) do
        local source = character.source
        for _, location in ipairs({ "bags", "keyring", "personalBank", "extendedBank", "gear" }) do
            VisitSnapshot(source[location], function(item)
                AddItem(item, character, character.account, location)
            end)
        end
    end
    -- Warband items are account-wide, so search them once per account.
    for _, account in ipairs(UI.model.accounts) do
        VisitSnapshot(account.source.warbandItems, function(item)
            AddItem(item, nil, account, "Warband Bank")
        end)
    end
end

local function AddEncounterResults(results, query, words)
    local catalog = UI.EncounterCatalog()
    if not catalog then return end

    local function VisitNode(node, ancestors)
        local path = {}
        for _, name in ipairs(ancestors) do path[#path + 1] = name end
        if node.name then path[#path + 1] = node.name end
        local context = table.concat(path, " - ")

        if node.children then
            for _, child in ipairs(node.children) do VisitNode(child, path) end
        else
            if node.bosses and #node.bosses > 0 then
                AddResult(results, query, words, {
                    key = "instance:" .. tostring(node.key or node.name),
                    label = node.name,
                    category = Text("raids"),
                    context = context,
                    searchText = "raid encounter",
                    order = 3,
                    open = function() UI.OpenEncounterSearch(node.name) end,
                })
                for _, boss in ipairs(node.bosses) do
                    local targetBoss, instanceName = boss, node.name
                    AddResult(results, query, words, {
                        key = "boss:" .. tostring(targetBoss.key or targetBoss.name),
                        label = targetBoss.name,
                        category = Text("raids"),
                        context = context,
                        searchText = "raid boss encounter",
                        order = 3,
                        open = function() UI.OpenEncounterSearch(targetBoss.name or instanceName) end,
                    })
                end
            end
        end
    end
    for _, category in ipairs(catalog) do VisitNode(category, {}) end
end

local function AddContractResults(results, query, words)
    local seen = {}
    for _, character in ipairs(UI.model.characters) do
        local board = character.source.activities
        for questId, quest in pairs(board and board.quests or {}) do
            local label = quest.title or quest.name or ("#" .. tostring(questId))
            local key = tostring(questId)
            if not seen[key] then
                local targetLabel, account = label, character.account
                local added = AddResult(results, query, words, {
                    key = "contract:" .. key,
                    label = label,
                    category = Text("activities"),
                    context = character.name .. " - " .. character.realm .. " - " .. AccountName(account),
                    searchText = "contract quest " .. key,
                    order = 4,
                    open = function() UI.OpenActivitySearch(targetLabel, account) end,
                })
                if added then seen[key] = true end
            end
        end
    end
end

local function AddSettingsResults(results, query, words)
    local settings = UI.Settings
    if not settings then return end
    for _, match in ipairs(settings.SearchMatches(query)) do
        local target = match
        local sectionKey = "settingsSection" .. string.gsub(target.section, "[^%w]", "")
        AddResult(results, query, words, {
            key = "setting:" .. target.section .. ":" .. target.label,
            label = target.label,
            category = Text("settings"),
            context = Text(sectionKey),
            searchText = target.searchText or "",
            order = 5,
            open = function() settings.OpenSearchResult(target.section, target.label) end,
        })
    end
end

local function CollectResults(query)
    local words = {}
    for word in query:gmatch("%S+") do words[#words + 1] = word end
    if #words == 0 then return {} end

    UI.ReadModel()
    local results = {}
    AddCharacterResults(results, query, words)
    AddItemResults(results, query, words)
    AddEncounterResults(results, query, words)
    AddContractResults(results, query, words)
    AddSettingsResults(results, query, words)
    table.sort(results, function(left, right)
        if left.rank ~= right.rank then return left.rank < right.rank end
        if left.order ~= right.order then return left.order < right.order end
        if left.sortLabel ~= right.sortLabel then return left.sortLabel < right.sortLabel end
        return left.sortContext < right.sortContext
    end)
    return results
end

function UI.GlobalSearch.Create(parent, anchor)
    local search = UI.EditBox(parent, nil, 0, 0, 250, 28)
    search:ClearAllPoints()
    search:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
    search:EnableMouse(true)

    local hint = UI.Label(search, Text("globalSearchHint"), 6, 0, 238, 11, UI.MUTED)
    hint:ClearAllPoints()
    hint:SetPoint("LEFT", search, "LEFT", 6, 0)
    hint:SetHeight(14)
    hint:SetJustifyV("MIDDLE")
    UI.NoWrap(hint)

    local popup = UI.Surface(parent, 0, 0, 420, 286)
    popup:ClearAllPoints()
    popup:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -4)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(parent:GetFrameLevel() + 20)
    popup:EnableMouse(true)
    popup:SetScript("OnUpdate", function(self)
        if not search:HasFocus() and type(MouseIsOver) == "function" and not MouseIsOver(self) then
            self:Hide()
        end
    end)
    local scroll, list = UI.Scroll(popup, "AshoholicQuickSearch", 0, 0, 420, 286)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    scroll.rows = {}
    scroll.empty = UI.Label(list, Text("globalSearchNoResults"), 10, 12, 380, 12, UI.MUTED)
    scroll.ClipRows = function()
        local top = scroll:GetVerticalScroll()
        for index, row in ipairs(scroll.rows) do
            if row:IsShown() then
                UI.ClipScrollMouse(row, (index - 1) * RESULT_HEIGHT,
                    RESULT_HEIGHT - 2, top, top + scroll:GetHeight())
            end
        end
    end
    scroll:HookScript("OnVerticalScroll", scroll.ClipRows)
    popup:Hide()

    local function Activate(result)
        popup:Hide()
        search:ClearFocus()
        result.open()
    end

    search:SetScript("OnEnterPressed", function(self)
        local first = self.results and self.results[1]
        if first then Activate(first) end
    end)

    local function Refresh()
        local query = addon.Locale.Lower(search:GetText():match("^%s*(.-)%s*$"))
        UI.SetVisible(hint, query == "")
        if query == "" then
            popup:Hide()
            search.results = nil
            return
        end

        local results = CollectResults(query)
        search.results = results
        local shown = math.min(#results, SEARCH_RESULT_LIMIT)
        local contentHeight = shown * RESULT_HEIGHT
        list:SetHeight(math.max(contentHeight, scroll:GetHeight()))
        UI.SetVisible(scroll.empty, shown == 0)
        for index = 1, shown do
            local row = scroll.rows[index]
            if not row then
                row = UI.Button(list, "", 0, (index - 1) * RESULT_HEIGHT,
                    394, RESULT_HEIGHT - 2)
                row.text:ClearAllPoints()
                row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 9, -6)
                row.text:SetSize(370, 14)
                row.text:SetJustifyV("MIDDLE")
                row.detail = UI.Label(row, "", 9, 25, 370, 10, UI.MUTED)
                UI.NoWrap(row.text)
                UI.NoWrap(row.detail)
                row:SetScript("OnClick", function(self) Activate(self.result) end)
                scroll.rows[index] = row
            end
            local result = results[index]
            row.result = result
            row.text:SetText(result.label)
            row.detail:SetText(result.category .. " - " .. result.context)
            row:Show()
        end
        for index = shown + 1, #scroll.rows do
            scroll.rows[index].result = nil
            scroll.rows[index]:Hide()
        end
        scroll:SetVerticalScroll(0)
        UI.ClampScroll(scroll, contentHeight, scroll:GetHeight())
        scroll.ClipRows()
        popup:Show()
    end

    search:SetScript("OnTextChanged", Refresh)
    search:SetScript("OnEscapePressed", function(self)
        popup:Hide()
        self:ClearFocus()
    end)
    search:SetScript("OnEditFocusGained", Refresh)
    parent:HookScript("OnHide", function() popup:Hide() end)
    return search
end
