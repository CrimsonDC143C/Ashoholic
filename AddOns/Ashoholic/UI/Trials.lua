--[[
    UI/Trials.lua - the Trials tab (personal Trial records).

    One row per character on the visible accounts, with the saved bests of
    both Trials:

      Champion  a solo damage Trial. Its rank is within the character's class.
      Crusader  survive waves with 1 to 5 players. Its rank is across all
                classes, and Team is the size of the recorded best attempt.

    Records are passive observations. ProjectEbonhold reports them when a
    Trials leaderboard is viewed or a ranked Trial is finished, so ranks are
    last-observed snapshots, not live standings. Practice runs are never
    saved. Each Trial keeps its own "updated" time.

    Everything shown comes from UI.model (UI/Model.lua); this file never
    reads game data or saved variables.

    Memory: rows are pooled. They are made the first time they are needed
    and reused on every refresh.
]]

local addonName = ...
local addon = _G[addonName]
local UI = addon.UI

local MUTED, TEAL, STYLE = UI.MUTED, UI.TEAL, UI.STYLE
local PAGE_HEIGHT, CONTENT_WIDTH, SCROLL_WIDTH = UI.PAGE_HEIGHT, UI.CONTENT_WIDTH, UI.SCROLL_WIDTH

-- Layout from the approved preview.
local VIEWPORT = PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM - 98
local ROW_HEIGHT, ROW_GAP = 34, 4
local TEAM_SIZE_LIMIT = 5

-- Column titles and their share of the table width.
local COLUMNS = {
    { title = "CHARACTER", share = 0.18 },
    { title = "CHAMPION BEST", share = 0.19 },
    { title = "CLASS RANK", share = 0.16 },
    { title = "CRUSADER BEST", share = 0.22 },
    { title = "TEAM", share = 0.11 },
    { title = "UPDATED", share = 0.14 },
}
do
    local x = 16
    for _, column in ipairs(COLUMNS) do
        column.x, column.width = x, (SCROLL_WIDTH - 32) * column.share
        x = x + column.width
    end
end

-------------------------------------------------------------------------------
-- Text helpers. Unknown records stay "Unknown"; 0 means "not recorded".
-------------------------------------------------------------------------------

local function ChampionText(record)
    if not record then
        return "Unknown"
    elseif record.best == 0 then
        return "Not recorded"
    end
    return UI.FormatNumber(record.best) .. " damage"
end

-- ProjectEbonhold packs a Crusader score as
--   waves * 100000000 + (99999999 - run time in tenths of a second)
-- so more waves always win, and a faster time wins between equal waves.
local function DecodeCrusader(score)
    local waves = math.floor(score / 100000000)
    if waves <= 0 then
        return waves, "0:00.0"
    end
    local tenths = 99999999 - (score % 100000000)
    local seconds = math.floor(tenths / 10)
    return waves, string.format("%d:%02d.%d", math.floor(seconds / 60), seconds % 60, tenths % 10)
end

local function CrusaderText(record)
    if not record then
        return "Unknown"
    elseif record.best == 0 then
        return "Not recorded"
    end
    local waves, duration = DecodeCrusader(record.best)
    return waves .. (waves == 1 and " wave" or " waves") .. (waves > 0 and ("  " .. duration) or "")
end

-- "#42 / 1,280". A rank is a snapshot of a moving leaderboard, so a rank
-- seen at least a week ago is dimmed and marked as stale.
local function RankText(record, now)
    if not record then
        return "Unknown"
    elseif record.best == 0 then
        return "-"
    elseif record.rank == nil then
        return "Unknown"
    elseif record.rank == 0 then
        return "Not ranked"
    end
    local text = "#" .. UI.FormatNumber(record.rank)
    if record.total then
        text = text .. " / " .. UI.FormatNumber(record.total)
    end
    if now and now - record.updatedAt >= UI.STALE_SECONDS then
        return UI.DIM .. text .. " (stale)|r"
    end
    return text
end

local function TeamText(record)
    if not record then
        return "Unknown"
    elseif record.best == 0 then
        return "-"
    elseif record.teamSize == nil then
        return "Unknown"
    elseif record.teamSize == 1 then
        return "Solo"
    end
    return record.teamSize .. " players"
end

-- The season of a record: its name, else its number, else Unknown.
local function SeasonText(record)
    if record and record.seasonName and record.seasonName ~= "" then
        return record.seasonName
    elseif record and record.season then
        return "Season " .. record.season
    end
    return "Unknown"
end

-- The newer of a character's two records, or nil when there is none.
local function NewestUpdate(champion, crusader)
    local newest = champion and champion.updatedAt
    if crusader and (not newest or crusader.updatedAt > newest) then
        newest = crusader.updatedAt
    end
    return newest
end

-------------------------------------------------------------------------------
-- Tooltip (written when the mouse enters, from the row's character)
-------------------------------------------------------------------------------

local function TrialTip(row)
    local character = row.character
    if not character then
        return
    end
    local trials = character.source.trials
    local champion = trials and trials.champion
    local crusader = trials and trials.crusader
    UI.TipTitle(character.name .. " / " .. character.account.name)

    UI.TipLine("Trial of the Champion: solo damage, ranked within your class.", nil, MUTED)
    UI.TipLine("Best", ChampionText(champion))
    UI.TipLine("Class rank", RankText(champion))
    UI.TipLine("Season", SeasonText(champion))
    UI.TipLine("Updated", UI.FormatLastSeen(champion and champion.updatedAt))

    GameTooltip:AddLine(" ")
    UI.TipLine("Trial of the Crusader: survive waves with 1 to " .. TEAM_SIZE_LIMIT .. " players.", nil, MUTED)
    UI.TipLine("Best", CrusaderText(crusader))
    UI.TipLine("Team of the best attempt", TeamText(crusader))
    UI.TipLine("Rank (all classes)", RankText(crusader))
    UI.TipLine("Season", SeasonText(crusader))
    UI.TipLine("Updated", UI.FormatLastSeen(crusader and crusader.updatedAt))

    GameTooltip:AddLine(" ")
    if not champion or not crusader then
        UI.TipLine("A record is saved when that Trial's leaderboard is viewed or a ranked Trial is finished "
            .. "on this character.", nil, MUTED)
    end
    UI.TipLine("Practice runs are not saved. Ranks are the last observed snapshot, not live standings.",
        nil, MUTED)
end

-------------------------------------------------------------------------------
-- Building the page (runs once, the first time the Trials tab is shown)
-------------------------------------------------------------------------------

-- A label that always stays on one line (long text ends with "...").
local function OneLineLabel(parent, x, y, width, size, height)
    local label = UI.Label(parent, "", x, y, width, size)
    label:SetHeight(height)
    label:SetJustifyV("MIDDLE")
    UI.NoWrap(label)
    return label
end

local function CenterCell(label, x, height, rowHeight)
    label:SetHeight(height)
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", x, -math.floor((rowHeight - height) / 2))
end

local function NewRow(body)
    local row = UI.Surface(body, 0, 0, SCROLL_WIDTH, ROW_HEIGHT)
    row.cells = {}
    for index, column in ipairs(COLUMNS) do
        -- The character name is a little larger, as in the preview.
        local size = index == 1 and 12 or 11
        row.cells[index] = OneLineLabel(row, column.x, 15, column.width - 12, size, size + 2)
    end
    UI.TipProvider(row, TrialTip)
    return row
end

local function FillRow(row, character, now)
    local trials = character.source.trials
    local champion = trials and trials.champion
    local crusader = trials and trials.crusader
    local cells = row.cells
    row.character = character
    cells[1]:SetText(UI.ClassName(character))
    cells[2]:SetText(ChampionText(champion))
    cells[3]:SetText(RankText(champion, now))
    cells[4]:SetText(CrusaderText(crusader))
    cells[5]:SetText(TeamText(crusader))
    cells[6]:SetText(UI.FormatLastSeen(NewestUpdate(champion, crusader)))
    UI.RefreshTip(row)
end

-- The footer names the season of the newest saved record of each Trial.
-- When both Trials report the same season it is named once.
local function SeasonFooter(champion, crusader)
    local suffix = "  /  Practice runs excluded."
    if not champion and not crusader then
        return "Season: Unknown until a Trials leaderboard is viewed" .. suffix
    end
    local championSeason, crusaderSeason = SeasonText(champion), SeasonText(crusader)
    if not crusader or championSeason == crusaderSeason then
        return "Season: " .. championSeason .. suffix
    elseif not champion then
        return "Season: " .. crusaderSeason .. suffix
    end
    return "Champion season: " .. championSeason .. "  /  Crusader season: " .. crusaderSeason .. suffix
end

-- The server may return only the top ranks and the player's own row. Cache
-- each requested board for this UI session, never in the saved database.
local function BuildLeaderboard(page)
    local panel = CreateFrame("Frame", nil, page)
    panel:SetAllPoints(page)
    local options, selectedTrial, selectedClass, pending, waitingFor
    local snapshots, attempted, messages, rows = {}, {}, {}, {}
    local Refresh, EnsureSelected

    local function Key(trial, classId)
        return tostring(trial) .. ":" .. tostring(classId or 0)
    end

    local function Selection()
        local classId = selectedTrial == options.champion and options.classes[selectedClass].id or nil
        return Key(selectedTrial, classId), classId
    end

    local function Receive(event, board, receivedAt)
        local key = pending
        pending = nil
        if not key then return end
        if event == "timeout" then
            messages[key] = "No leaderboard reply received. Try Refresh again."
        else
            snapshots[key] = { board = board, updatedAt = receivedAt }
            messages[key] = nil
        end
        -- If the player switched while a reply was in flight, request only
        -- their latest uncached selection after this request finishes.
        if panel:IsVisible() then Refresh() end
    end
    local problem
    options, problem = UI.TrialBoardOptions(Receive)
    if options then
        selectedTrial = options.champion
        selectedClass = 1
        for index, class in ipairs(options.classes) do
            if class.id == options.playerClass then selectedClass = index end
        end
    end

    local function RequestSelected(force)
        if not options then return end
        local key, classId = Selection()
        if pending then
            if force and pending ~= key then waitingFor = key end
            return
        end
        if not force and attempted[key] then return end
        attempted[key], messages[key], pending = true, nil, key
        local ok, message = UI.RequestTrialBoard(selectedTrial, classId)
        if not ok then
            pending = nil
            messages[key] = message
        end
    end
    EnsureSelected = function()
        if options and panel:IsVisible() and not pending then
            local key = Selection()
            local force = waitingFor == key
            waitingFor = nil
            RequestSelected(force)
        end
    end

    local classMenu
    local champion = UI.Button(panel, "Champion", 0, 60, 120, 26, function()
        if options then selectedTrial = options.champion; classMenu:Hide(); Refresh() end
    end)
    local crusader = UI.Button(panel, "Crusader", 128, 60, 120, 26, function()
        if options then selectedTrial = options.crusader; classMenu:Hide(); Refresh() end
    end)
    local classButton = UI.Button(panel, "", 256, 60, 200, 28, function()
        if options then UI.SetVisible(classMenu, not classMenu:IsShown()) end
    end)
    classButton.text:SetWidth(165)
    UI.Label(classButton, "v", 178, 7, 14, 11, UI.GOLD)
    classMenu = UI.Surface(panel, 256, 90, 200, 8 + (options and #options.classes or 0) * 32)
    classMenu:SetFrameLevel(panel:GetFrameLevel() + 10)
    classMenu:EnableMouse(true)
    classMenu:Hide()
    local classRows = {}
    if options then
        for index, class in ipairs(options.classes) do
            local choiceIndex = index
            local row = UI.Button(classMenu, "", 4, 4 + (index - 1) * 32, 192, 30, function()
                selectedClass = choiceIndex
                classMenu:Hide()
                Refresh()
            end)
            row:SetFrameLevel(classMenu:GetFrameLevel() + 1)
            row.class = class
            classRows[index] = row
        end
    end
    panel:HookScript("OnHide", function() classMenu:Hide() end)
    local request = UI.Button(panel, "Refresh", 464, 60, 110, 26, function()
        RequestSelected(true)
        Refresh()
    end)
    UI.Tip(classButton, "Champion class", "Choose a class to view its standings.")
    UI.Tip(request, "Refresh leaderboard", "Request the selected board from ProjectEbonhold.")
    local info = UI.Label(panel, "", 0, 96, CONTENT_WIDTH, 11, MUTED)
    local scroll, body = UI.Scroll(panel, "AshoholicTrialLeaderboardScroll", 0, 126, CONTENT_WIDTH,
        PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM - 126)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local empty = UI.Label(body, "", 16, 12, SCROLL_WIDTH - 32, 12, MUTED)
    local footer = UI.Label(panel, "Only the rows returned by the server are shown; standings can change.",
        0, PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM + 6, CONTENT_WIDTH, 10, MUTED)
    local classesById = {}
    if options then
        for _, class in ipairs(options.classes) do classesById[class.id] = class end
    end

    local function RowTip(row)
        local entry, board = row.entry, row.board
        if not entry or not board then return end
        local class = classesById[entry.class]
        UI.TipTitle(UI.ClassName({ name = entry.name .. (row.mineLabel or ""),
            class = class and class.token }))
        UI.TipLine((class and class.name or "Unknown class")
            .. (board.trial == options.crusader and ", team leader" or ""), nil, MUTED)
        local rank = "#" .. UI.FormatNumber(entry.rank) .. " of " .. UI.FormatNumber(board.total)
        if board.total > 0 and entry.rank > 0 then
            local percent = string.format("%.1f", 100 * entry.rank / board.total):gsub("%.0$", "")
            rank = rank .. " (top " .. percent .. "%)"
        end
        UI.TipLine("Rank", rank)
        if board.trial == options.crusader then
            local waves, duration = DecodeCrusader(entry.score)
            UI.TipLine("Waves cleared", UI.FormatNumber(waves))
            UI.TipLine("Time", duration)
            UI.TipLine("Team", entry.teamSize and entry.teamSize > 1 and (entry.teamSize .. " players")
                or "Solo or unreported")
        else
            UI.TipLine("Damage", UI.FormatNumber(entry.score))
        end
        -- The companion identifies these as Season 1 rewards; later seasons
        -- may differ and are not described by the leaderboard response.
        if board.season == 1 and board.total > 0 and entry.rank > 0
            and entry.rank <= math.max(1, math.ceil(board.total / 100)) then
            local title = board.trial == options.champion and "the Unrivaled" or "the Undying"
            UI.TipLine("Top 1%: " .. title .. " when the season ends.", nil, { 0.12, 1, 0 })
        end
    end

    Refresh = function()
        local width, height = panel:GetWidth(), panel:GetHeight()
        local viewport = height + UI.PAGE_CONTENT_BOTTOM - 126
        local scrollWidth = width - UI.SCROLLBAR_WIDTH
        scroll:SetSize(scrollWidth, viewport)
        body:SetWidth(scrollWidth)
        empty:SetWidth(scrollWidth - 32)
        info:SetWidth(width)
        footer:ClearAllPoints()
        footer:SetPoint("TOPLEFT", 0, -(height + UI.PAGE_CONTENT_BOTTOM + 6))
        footer:SetWidth(width)
        UI.FitFooter(footer, UI.SIDEBAR_BOTTOM - 6)
        EnsureSelected()
        local key = options and Selection()
        local saved = key and snapshots[key]
        local snapshot = saved and saved.board
        if options then
            local class = options.classes[selectedClass]
            classButton.text:SetText(UI.ClassName({ name = class.name, class = class.token }))
            local iconHeight = UI.state.classIcons and UI.state.classIconSize or 0
            local labelHeight = math.max(14, iconHeight)
            classButton.text:SetHeight(labelHeight)
            classButton.text:ClearAllPoints()
            classButton.text:SetPoint("TOPLEFT", 9, -math.floor((28 - labelHeight) / 2))
            for _, row in ipairs(classRows) do
                row.text:SetText(UI.ClassName({ name = row.class.name, class = row.class.token }))
                row.text:SetHeight(labelHeight)
                row.text:ClearAllPoints()
                row.text:SetPoint("TOPLEFT", 9, -math.floor((30 - labelHeight) / 2))
            end
            UI.SetVisible(classButton, selectedTrial == options.champion)
            champion:SetBackdropBorderColor(unpack(selectedTrial == options.champion and UI.GOLD or UI.BUTTON_BORDER))
            crusader:SetBackdropBorderColor(unpack(selectedTrial == options.crusader and UI.GOLD or UI.BUTTON_BORDER))
        end
        local status = not options and problem or (key and messages[key])
        if key and pending == key then
            status = "Waiting for the server..."
        elseif key and pending and (waitingFor == key or (not snapshot and not attempted[key])) then
            status = "Waiting for the previous leaderboard request..."
        end
        if status then
            info:SetText(status .. (snapshot and ("  /  Previous snapshot: " .. UI.FormatLastSeen(saved.updatedAt)) or ""))
        elseif snapshot then
            local season = snapshot.seasonName ~= "" and snapshot.seasonName
                or (snapshot.season > 0 and ("Season " .. snapshot.season) or "Season unknown")
            info:SetText(season .. "  /  " .. UI.FormatNumber(snapshot.total) .. " ranked  /  Updated "
                .. UI.FormatLastSeen(saved.updatedAt))
        else
            info:SetText("Press Refresh to load this board.")
        end
        local count = snapshot and type(snapshot.rows) == "table" and #snapshot.rows or 0
        empty:SetText(count == 0 and (snapshot and "No leaderboard entries returned." or "No snapshot for this selection.") or "")
        local playerName
        for _, character in ipairs(UI.model.characters) do
            if character.isPlayer then playerName = character.name; break end
        end
        local _, nameFontHeight = UI.FontFor("body", 12)
        local _, scoreFontHeight = UI.FontFor("body", 11)
        local cellHeight = math.max(nameFontHeight + 3, scoreFontHeight + 3,
            UI.state.classIcons and UI.state.classIconSize or 0)
        local rowHeight = math.max(ROW_HEIGHT, cellHeight + 8)
        local y, previousRank = 0, nil
        for index = 1, count do
            local entry = snapshot.rows[index]
            local row = rows[index]
            if not row then
                row = UI.Surface(body, 0, 0, SCROLL_WIDTH, ROW_HEIGHT)
                row.gap = UI.Label(body, "", 16, 0, SCROLL_WIDTH - 32, 10, MUTED)
                row.rank = OneLineLabel(row, 16, 0, 80, 11, scoreFontHeight)
                row.name = OneLineLabel(row, 105, 0, 300, 12, cellHeight)
                row.score = OneLineLabel(row, 430, 0, 400, 11, scoreFontHeight)
                UI.TipProvider(row, RowTip)
                rows[index] = row
            end
            local gap = previousRank and entry.rank - previousRank - 1 or 0
            if gap > 0 then
                row.gap:ClearAllPoints()
                row.gap:SetPoint("TOPLEFT", 16, -y)
                row.gap:SetText(UI.FormatNumber(gap) .. " more")
                row.gap:Show()
                y = y + 22
            else
                row.gap:Hide()
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetSize(scrollWidth, rowHeight)
            CenterCell(row.rank, 16, cellHeight, rowHeight)
            CenterCell(row.name, 105, cellHeight, rowHeight)
            CenterCell(row.score, 430, cellHeight, rowHeight)
            row.gap:SetWidth(scrollWidth - 32)
            row.score:SetWidth(scrollWidth - 446)
            local ownClass = selectedTrial ~= options.champion or snapshot.classFilter == options.playerClass
            local sameName = playerName and entry.name == playerName
            row.mine = ownClass and ((snapshot.myRank and snapshot.myRank > 0 and entry.rank == snapshot.myRank)
                or (sameName and (not snapshot.myRank or snapshot.myRank == 0)))
            row.mineLabel = row.mine and (selectedTrial == options.crusader and not sameName
                and " (your team)" or " (you)") or nil
            row.entry, row.board = entry, snapshot
            row.rank:SetText("#" .. UI.FormatNumber(entry.rank))
            local class = classesById[entry.class]
            row.name:SetText(UI.ClassName({ name = entry.name .. (row.mineLabel or ""),
                class = class and class.token }))
            row:SetBackdropBorderColor(unpack(row.mine and STYLE.selectedBorder or UI.BORDER))
            local score = selectedTrial == options.champion and ChampionText({ best = entry.score })
                or CrusaderText({ best = entry.score })
            if selectedTrial == options.crusader and entry.teamSize then
                score = score .. "  /  " .. (entry.teamSize > 1 and (entry.teamSize .. " players")
                    or "Solo or unreported")
            end
            row.score:SetText(score)
            row:Show()
            UI.RefreshTip(row)
            previousRank, y = entry.rank, y + rowHeight + ROW_GAP
        end
        for index = count + 1, #rows do
            rows[index]:Hide()
            rows[index].gap:Hide()
            rows[index].entry, rows[index].board = nil, nil
        end
        local height = y
        body:SetHeight(math.max(viewport, height))
        UI.ClampScroll(scroll, height, viewport)
    end
    panel.Refresh = Refresh
    return panel
end

local function BuildTrials(parent)
    local page = UI.Page(parent, "Personal records",
        "Compare saved bests across your roster.")
    local records = CreateFrame("Frame", nil, page)
    records:SetAllPoints(page)
    local leaderboard, showingLeaderboard
    local switch = UI.Button(page, "Leaderboard", CONTENT_WIDTH - 365, 0, 130, 26, function()
        showingLeaderboard = not showingLeaderboard
        if showingLeaderboard and not leaderboard then leaderboard = BuildLeaderboard(page) end
        page.Refresh()
    end)
    local columnLabels = {}
    for index, column in ipairs(COLUMNS) do
        columnLabels[index] = UI.Label(records, column.title, column.x, 68, column.width - 12, 10, MUTED)
    end
    local scroll, body = UI.Scroll(records, "AshoholicTrialScroll", 0, 98, CONTENT_WIDTH, VIEWPORT)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local empty = UI.Label(body, "", 16, 15, SCROLL_WIDTH - 32, 12, MUTED)
    local footer = UI.Label(records, "", 16, PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM + 6, CONTENT_WIDTH - 32, 11, TEAL)
    local rows, headers = {}, {}

    local function RefreshRecords()
        local width, height = page:GetWidth(), page:GetHeight()
        local scrollWidth, viewport = width - UI.SCROLLBAR_WIDTH, height + UI.PAGE_CONTENT_BOTTOM - 98
        scroll:SetSize(scrollWidth, viewport)
        body:SetWidth(scrollWidth)
        empty:SetWidth(scrollWidth - 32)
        footer:ClearAllPoints()
        footer:SetPoint("TOPLEFT", 16, -(height + UI.PAGE_CONTENT_BOTTOM + 6))
        footer:SetWidth(width - 32)
        local x = 16
        for index, column in ipairs(COLUMNS) do
            column.x, column.width = x, (scrollWidth - 32) * column.share
            local label = columnLabels[index]
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", x, -68)
            label:SetWidth(column.width - 12)
            x = x + column.width
        end
        local now = time()
        local count, headerCount, characterCount, y = 0, 0, 0, 0
        local _, nameFontHeight = UI.FontFor("body", 12)
        local _, valueFontHeight = UI.FontFor("body", 11)
        local cellHeight = math.max(nameFontHeight + 3, valueFontHeight + 3,
            UI.state.classIcons and UI.state.classIconSize or 0)
        local rowHeight = math.max(ROW_HEIGHT, cellHeight + 8)
        -- The newest record of each Trial on the visible accounts (footer).
        local newestChampion, newestCrusader
        for _, account in ipairs(UI.model.accounts) do
            if account.visible and #account.characters > 0 then
                headerCount = headerCount + 1
                local header = headers[headerCount]
                if not header then
                    header = UI.Button(body, "", 0, 0, SCROLL_WIDTH, 26, function(self)
                        UI.SetAccountCollapsed(self.account, not self.account.collapsed)
                        UI.Refresh()
                    end)
                    headers[headerCount] = header
                end
                header.account = account
                header.text:SetText((account.collapsed and "+ " or "- ") .. account.name)
                UI.Paint(header.text, account.color or STYLE.accountText)
                header:SetBackdropColor(unpack(STYLE.rowAccount))
                header:ClearAllPoints()
                header:SetPoint("TOPLEFT", 0, -y)
                header:SetWidth(scrollWidth)
                header.text:SetWidth(scrollWidth - 18)
                header:Show()
                y = y + 30
                for _, character in ipairs(account.characters) do
                    characterCount = characterCount + 1
                    if not account.collapsed then
                        count = count + 1
                        local row = rows[count]
                        if not row then
                            row = NewRow(body)
                            rows[count] = row
                        end
                        row:ClearAllPoints()
                        row:SetPoint("TOPLEFT", 0, -y)
                        row:SetSize(scrollWidth, rowHeight)
                        for index, cell in ipairs(row.cells) do
                            CenterCell(cell, COLUMNS[index].x, cellHeight, rowHeight)
                            cell:SetWidth(COLUMNS[index].width - 12)
                        end
                        row:Show()
                        FillRow(row, character, now)
                        y = y + rowHeight + ROW_GAP
                    end
                    local trials = character.source.trials
                    local champion = trials and trials.champion
                    local crusader = trials and trials.crusader
                    if champion and (not newestChampion or champion.updatedAt > newestChampion.updatedAt) then
                        newestChampion = champion
                    end
                    if crusader and (not newestCrusader or crusader.updatedAt > newestCrusader.updatedAt) then
                        newestCrusader = crusader
                    end
                end
            end
        end
        for index = count + 1, #rows do
            rows[index]:Hide()
            rows[index].character = nil
        end
        for index = headerCount + 1, #headers do
            headers[index]:Hide()
            headers[index].account = nil
        end

        if characterCount == 0 then
            empty:SetText(UI.VisibleAccountCount() == 0
                and "No visible accounts. Use the account filter above to show one."
                or "No characters saved on the visible accounts yet.")
            empty:Show()
        else
            empty:Hide()
        end
        footer:SetText(SeasonFooter(newestChampion, newestCrusader))
        UI.FitFooter(footer, UI.SIDEBAR_BOTTOM - 6)

        local contentHeight = y
        body:SetHeight(math.max(viewport, contentHeight))
        UI.ClampScroll(scroll, contentHeight, viewport)
    end

    page.Refresh = function()
        switch:ClearAllPoints()
        switch:SetPoint("TOPLEFT", page:GetWidth() - 365, 0)
        UI.SetVisible(records, not showingLeaderboard)
        if leaderboard then UI.SetVisible(leaderboard, showingLeaderboard) end
        switch.text:SetText(showingLeaderboard and "Personal records" or "Leaderboard")
        page.heading:SetText(showingLeaderboard and "Trials leaderboard" or "Personal records")
        page.subtitle:SetText(showingLeaderboard and "Request current standings for one Trial and class."
            or "Compare saved bests across your roster.")
        if showingLeaderboard then leaderboard.Refresh() else RefreshRecords() end
    end

    return page
end

UI.pageBuilders.Trials = BuildTrials
