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
local Text = addon.Locale.Text

local MUTED, TEAL, STYLE = UI.MUTED, UI.TEAL, UI.STYLE
local PAGE_HEIGHT, CONTENT_WIDTH, SCROLL_WIDTH = UI.PAGE_HEIGHT, UI.CONTENT_WIDTH, UI.SCROLL_WIDTH

-- Layout from the approved preview.
local VIEWPORT = PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM - 98
local ROW_HEIGHT, ROW_GAP = 34, 4
local TEAM_SIZE_LIMIT = 5

-- Column titles and their share of the table width.
local COLUMNS = {
    { title = "trialColumnCharacter", share = 0.18 },
    { title = "trialColumnChampion", share = 0.19 },
    { title = "trialColumnClassRank", share = 0.16 },
    { title = "trialColumnCrusader", share = 0.22 },
    { title = "trialColumnTeam", share = 0.11 },
    { title = "trialColumnUpdated", share = 0.14 },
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
        return Text("unknown")
    elseif record.best == 0 then
        return Text("notRecorded")
    end
    return UI.FormatNumber(record.best) .. " " .. Text("damage")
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
        return Text("unknown")
    elseif record.best == 0 then
        return Text("notRecorded")
    end
    local waves, duration = DecodeCrusader(record.best)
    return Text("waves", { count = waves }) .. (waves > 0 and ("  " .. duration) or "")
end

-- "#42 / 1,280". A rank is a snapshot of a moving leaderboard, so a rank
-- seen at least a week ago is dimmed and marked as stale.
local function RankText(record, now)
    if not record then
        return Text("unknown")
    elseif record.best == 0 then
        return "-"
    elseif record.rank == nil then
        return Text("unknown")
    elseif record.rank == 0 then
        return Text("notRanked")
    end
    local text = "#" .. UI.FormatNumber(record.rank)
    if record.total then
        text = text .. " / " .. UI.FormatNumber(record.total)
    end
    if now and now - record.updatedAt >= UI.STALE_SECONDS then
        return UI.DIM .. text .. " (" .. Text("stale") .. ")|r"
    end
    return text
end

local function TeamText(record)
    if not record then
        return Text("unknown")
    elseif record.best == 0 then
        return "-"
    elseif record.teamSize == nil then
        return Text("unknown")
    elseif record.teamSize == 1 then
        return Text("solo")
    end
    return Text("players", { count = record.teamSize })
end

-- The season of a record: its name, else its number, else Unknown.
local function SeasonText(record)
    if record and record.seasonName and record.seasonName ~= "" then
        return record.seasonName
    elseif record and record.season then
        return Text("seasonNumber", { season = record.season })
    end
    return Text("unknown")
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
    UI.TipTitle(Text("characterAccount", { character = character.name, account = character.account.name }))

    UI.TipLine(Text("trialChampionDescription"), nil, MUTED)
    UI.TipLine(Text("best"), ChampionText(champion))
    UI.TipLine(Text("classRank"), RankText(champion))
    UI.TipLine(Text("season"), SeasonText(champion))
    UI.TipLine(Text("updated"), UI.FormatLastSeen(champion and champion.updatedAt))

    GameTooltip:AddLine(" ")
    UI.TipLine(Text("trialCrusaderDescription", { count = TEAM_SIZE_LIMIT }), nil, MUTED)
    UI.TipLine(Text("best"), CrusaderText(crusader))
    UI.TipLine(Text("bestTeam"), TeamText(crusader))
    UI.TipLine(Text("allClassRank"), RankText(crusader))
    UI.TipLine(Text("season"), SeasonText(crusader))
    UI.TipLine(Text("updated"), UI.FormatLastSeen(crusader and crusader.updatedAt))

    GameTooltip:AddLine(" ")
    if not champion or not crusader then
        UI.TipLine(Text("trialSaveExplanation"), nil, MUTED)
    end
    UI.TipLine(Text("trialSnapshotExplanation"), nil, MUTED)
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
    local suffix = "  /  " .. Text("practiceExcluded")
    if not champion and not crusader then
        return Text("seasonUnknownUntilBoard") .. suffix
    end
    local championSeason, crusaderSeason = SeasonText(champion), SeasonText(crusader)
    if not crusader or championSeason == crusaderSeason then
        return Text("seasonLabel", { season = championSeason }) .. suffix
    elseif not champion then
        return Text("seasonLabel", { season = crusaderSeason }) .. suffix
    end
    return Text("bothTrialSeasons", { champion = championSeason, crusader = crusaderSeason }) .. suffix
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
            messages[key] = Text("trialNoReply")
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
    local champion = UI.Button(panel, Text("trialChampion"), 0, 60, 120, 26, function()
        if options then selectedTrial = options.champion; classMenu:Hide(); Refresh() end
    end)
    local crusader = UI.Button(panel, Text("trialCrusader"), 128, 60, 120, 26, function()
        if options then selectedTrial = options.crusader; classMenu:Hide(); Refresh() end
    end)
    local classButton = UI.Button(panel, "", 256, 60, 200, 28, function()
        if options then UI.SetVisible(classMenu, not classMenu:IsShown()) end
    end)
    UI.AddDropdownArrow(classButton)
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
    local request = UI.Button(panel, Text("refresh"), 464, 60, 110, 26, function()
        RequestSelected(true)
        Refresh()
    end)
    UI.Tip(classButton, Text("trialChampionClass"), Text("trialChooseClass"))
    UI.Tip(request, Text("refreshLeaderboard"), Text("trialRequestBoard"))
    local info = UI.Label(panel, "", 0, 96, CONTENT_WIDTH, 11, MUTED)
    local scroll, body = UI.Scroll(panel, "AshoholicTrialLeaderboardScroll", 0, 126, CONTENT_WIDTH,
        PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM - 126)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local function RefreshLeaderboardHitRects()
        local top = scroll:GetVerticalScroll()
        local bottom = top + scroll:GetHeight()
        for _, row in ipairs(rows) do
            if row:IsShown() then
                UI.ClipScrollMouse(row, row.scrollTop, row:GetHeight(), top, bottom)
            end
        end
    end
    scroll:HookScript("OnVerticalScroll", function()
        for _, row in ipairs(rows) do
            if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
        end
        RefreshLeaderboardHitRects()
    end)
    local empty = UI.Label(body, "", 16, 12, SCROLL_WIDTH - 32, 12, MUTED)
    local footer = UI.Label(panel, Text("trialLeaderboardFooter"),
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
        UI.TipLine((class and class.name or Text("unknownClass"))
            .. (board.trial == options.crusader and ", " .. Text("teamLeader") or ""), nil, MUTED)
        local rank = Text("rankOf", { rank = UI.FormatNumber(entry.rank), total = UI.FormatNumber(board.total) })
        if board.total > 0 and entry.rank > 0 then
            local percent = string.format("%.1f", 100 * entry.rank / board.total):gsub("%.0$", "")
            rank = rank .. " (" .. Text("topPercent", { percent = percent }) .. ")"
        end
        UI.TipLine(Text("rank"), rank)
        if board.trial == options.crusader then
            local waves, duration = DecodeCrusader(entry.score)
            UI.TipLine(Text("wavesCleared"), UI.FormatNumber(waves))
            UI.TipLine(Text("time"), duration)
            UI.TipLine(Text("team"), entry.teamSize and entry.teamSize > 1 and Text("players", { count = entry.teamSize })
                or Text("soloOrUnknown"))
        else
            UI.TipLine(Text("statDamage"), UI.FormatNumber(entry.score))
        end
        -- The companion identifies these as Season 1 rewards; later seasons
        -- may differ and are not described by the leaderboard response.
        if board.season == 1 and board.total > 0 and entry.rank > 0
            and entry.rank <= math.max(1, math.ceil(board.total / 100)) then
            local title = board.trial == options.champion and Text("trialTitleChampion") or Text("trialTitleCrusader")
            UI.TipLine(Text("trialTopReward", { title = title }), nil, { 0.12, 1, 0 })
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
        local status = not options and addon.Locale.Message(problem) or (key and addon.Locale.Message(messages[key]))
        if key and pending == key then
            status = Text("waitingServer")
        elseif key and pending and (waitingFor == key or (not snapshot and not attempted[key])) then
            status = Text("waitingPreviousBoard")
        end
        if status then
            info:SetText(status .. (snapshot and ("  /  " .. Text("trialPreviousSnapshot",
                { time = UI.FormatLastSeen(saved.updatedAt) })) or ""))
        elseif snapshot then
            local season = snapshot.seasonName ~= "" and snapshot.seasonName
                or (snapshot.season > 0 and Text("seasonNumber", { season = snapshot.season }) or Text("seasonUnknown"))
            info:SetText(season .. "  /  " .. Text("rankedCount", { count = UI.FormatNumber(snapshot.total) })
                .. "  /  " .. Text("updated") .. " " .. UI.FormatLastSeen(saved.updatedAt))
        else
            info:SetText(Text("trialPressRefresh"))
        end
        local count = snapshot and type(snapshot.rows) == "table" and #snapshot.rows or 0
        empty:SetText(count == 0 and (snapshot and Text("trialNoEntries") or Text("trialNoSnapshot")) or "")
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
                row.gap:SetText(Text("more", { count = UI.FormatNumber(gap) }))
                row.gap:Show()
                y = y + 22
            else
                row.gap:Hide()
            end
            row:ClearAllPoints()
            row.scrollTop = y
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
                and " (" .. Text("yourTeam") .. ")" or " (" .. Text("you") .. ")") or nil
            row.entry, row.board = entry, snapshot
            row.rank:SetText("#" .. UI.FormatNumber(entry.rank))
            local class = classesById[entry.class]
            row.name:SetText(UI.ClassName({ name = entry.name .. (row.mineLabel or ""),
                class = class and class.token }))
            row:SetBackdropBorderColor(unpack(row.mine and STYLE.selectedBorder or UI.BORDER))
            local score = selectedTrial == options.champion and ChampionText({ best = entry.score })
                or CrusaderText({ best = entry.score })
            if selectedTrial == options.crusader and entry.teamSize then
                score = score .. "  /  " .. (entry.teamSize > 1 and Text("players", { count = entry.teamSize })
                    or Text("soloOrUnknown"))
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
        RefreshLeaderboardHitRects()
    end
    panel.Refresh = Refresh
    return panel
end

local function BuildTrials(parent)
    local page = UI.Page(parent, Text("trialsPageTitle"), Text("trialsPageSubtitle"))
    local records = CreateFrame("Frame", nil, page)
    records:SetAllPoints(page)
    local leaderboard, showingLeaderboard
    local switch = UI.Button(page, Text("leaderboard"), CONTENT_WIDTH - 365, 0, 130, 26, function()
        showingLeaderboard = not showingLeaderboard
        if showingLeaderboard and not leaderboard then leaderboard = BuildLeaderboard(page) end
        page.Refresh()
    end)
    local columnLabels = {}
    for index, column in ipairs(COLUMNS) do
        columnLabels[index] = UI.Label(records, Text(column.title), column.x, 68, column.width - 12, 10, MUTED)
    end
    local scroll, body = UI.Scroll(records, "AshoholicTrialScroll", 0, 98, CONTENT_WIDTH, VIEWPORT)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local empty = UI.Label(body, "", 16, 15, SCROLL_WIDTH - 32, 12, MUTED)
    local footer = UI.Label(records, "", 16, PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM + 6, CONTENT_WIDTH - 32, 11, TEAL)
    local rows, headers = {}, {}
    local function RefreshRecordHitRects()
        local top = scroll:GetVerticalScroll()
        local bottom = top + scroll:GetHeight()
        for _, header in ipairs(headers) do
            if header:IsShown() then
                UI.ClipScrollMouse(header, header.scrollTop, header:GetHeight(), top, bottom)
            end
        end
        for _, row in ipairs(rows) do
            if row:IsShown() then
                UI.ClipScrollMouse(row, row.scrollTop, row:GetHeight(), top, bottom)
            end
        end
    end
    scroll:HookScript("OnVerticalScroll", function()
        for _, row in ipairs(rows) do
            if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
        end
        RefreshRecordHitRects()
    end)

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
                header.scrollTop = y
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
                        row.scrollTop = y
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
                and Text("noVisibleAccountsFilter")
                or Text("trialNoCharacters"))
            empty:Show()
        else
            empty:Hide()
        end
        footer:SetText(SeasonFooter(newestChampion, newestCrusader))
        UI.FitFooter(footer, UI.SIDEBAR_BOTTOM - 6)

        local contentHeight = y
        body:SetHeight(math.max(viewport, contentHeight))
        UI.ClampScroll(scroll, contentHeight, viewport)
        RefreshRecordHitRects()
    end

    page.Refresh = function()
        switch:ClearAllPoints()
        switch:SetPoint("TOPLEFT", page:GetWidth() - 365, 0)
        UI.SetVisible(records, not showingLeaderboard)
        if leaderboard then UI.SetVisible(leaderboard, showingLeaderboard) end
        switch.text:SetText(showingLeaderboard and Text("trialsPageTitle") or Text("leaderboard"))
        page.heading:SetText(showingLeaderboard and Text("trialLeaderboardTitle") or Text("trialsPageTitle"))
        page.subtitle:SetText(showingLeaderboard and Text("trialLeaderboardSubtitle") or Text("trialsPageSubtitle"))
        if showingLeaderboard then leaderboard.Refresh() else RefreshRecords() end
    end

    return page
end

UI.pageBuilders.Trials = BuildTrials
