--[[
    UI/Activities.lua - the character-first Hero's Call Board page.

    Data flow: UI.model -> this file -> pooled frames. This page never reads
    game APIs or AshoholicDB directly. Call Board observations stay character
    scoped; shared account-wide activities are reconciled by this file.

    The page is a full-width character table grouped by account. A character
    row summarizes freshness, ready and paid claims, progress, cache and rail.
    Clicking a row expands that character's saved activities below it.
]]

local addonName = ...
local addon = _G[addonName]
local UI = addon.UI
local Text = addon.Locale.Text

local GOLD, TEXT, MUTED, TEAL = UI.GOLD, UI.TEXT, UI.MUTED, UI.TEAL
local PAGE_HEIGHT, CONTENT_WIDTH = UI.PAGE_HEIGHT, UI.CONTENT_WIDTH
local SCROLLBAR_WIDTH = UI.SCROLLBAR_WIDTH

local STATE_ACCEPTED, STATE_COMPLETE = 1, 2
local RANK_READY, RANK_COST, RANK_PROGRESS, RANK_UNKNOWN = 1, 2, 3, 4

local CATEGORY_NAMES = {
    [1] = "activityDungeon",
    [2] = "activityRaid",
    [3] = "activityOpenWorld",
    [4] = "activityProfession",
    [6] = "activityOther",
    [7] = "activityTorment",
    [8] = "activityFrostveil",
    [9] = "activitySpecialEvent",
}
local CATEGORY_ORDER = { 3, 1, 2, 4, 6, 7, 8, 9 }
local CADENCE_NAMES = { daily = "activityDaily", weekly = "activityWeekly", once = "activityOneTime" }
local CADENCE_ORDER = { daily = 1, weekly = 2, once = 3 }

local REWARDS = {
    { field = "ash", short = "shortAsh", long = "soulAsh" },
    { field = "shards", short = "shortShards", long = "soulShards" },
    { field = "copper", long = "gold" },
    { field = "artisan", short = "shortArtisan", long = "artisanSoul" },
    { field = "orbs", short = "shortOrbs", long = "orbsLostMemories" },
}

local filters = { characters = {}, cadence = "all", reward = "all", cost = "all", category = "all" }
local expanded = {}

local function OneLineLabel(parent, x, y, width, size, color, height)
    local label = UI.Label(parent, "", x, y, width, size, color)
    label:SetHeight(height)
    UI.NoWrap(label)
    return label
end

local function ActivityStatus(quest, board, now)
    local resetAt
    if quest.cadence == "daily" then
        resetAt = board.dailyResetAt
    elseif quest.cadence == "weekly" then
        resetAt = board.weeklyResetAt
    end
    if resetAt and resetAt <= now then
        return RANK_UNKNOWN, UI.DIM .. Text("unknown") .. "|r"
    elseif quest.state == STATE_COMPLETE and not quest.cost then
        return RANK_READY, UI.GREEN .. Text("readyToClaim") .. "|r"
    elseif quest.state == STATE_COMPLETE then
        return RANK_COST, UI.AMBER .. Text("claimCosts", { cost = UI.FormatCopper(quest.cost) }) .. "|r"
    end
    return RANK_PROGRESS, Text("objectivesProgress", { done = quest.done, max = quest.max })
end

local entryPool, entriesUsed = {}, 0
local function AddEntry(info, character, board, questId, shared, now)
    entriesUsed = entriesUsed + 1
    local entry = entryPool[entriesUsed]
    if not entry then
        entry = {}
        entryPool[entriesUsed] = entry
    end
    local quest = board.quests[questId]
    entry.character, entry.board, entry.quest = character, board, quest
    entry.questId, entry.shared = questId, shared
    entry.rank, entry.status = ActivityStatus(quest, board, now)
    entry.owner = shared and "" or string.lower(character.name)
    info.entries[#info.entries + 1] = entry
end

local function RewardAmount(quest, field)
    if not quest.rewards then return 0 end
    local amount = quest.rewards[field]
    return amount and amount > 0 and amount or 0
end

local function CompareEntries(left, right)
    if left.rank ~= right.rank then return left.rank < right.rank end

    local rewardField = filters.reward
    if rewardField ~= "all" then
        local leftAmount = RewardAmount(left.quest, rewardField)
        local rightAmount = RewardAmount(right.quest, rewardField)
        if leftAmount ~= rightAmount then return leftAmount > rightAmount end
    else
        local leftAsh = RewardAmount(left.quest, "ash")
        local rightAsh = RewardAmount(right.quest, "ash")
        if leftAsh ~= rightAsh then return leftAsh > rightAsh end
    end

    local leftCadence = CADENCE_ORDER[left.quest.cadence]
    local rightCadence = CADENCE_ORDER[right.quest.cadence]
    if leftCadence ~= rightCadence then return leftCadence < rightCadence end
    if left.owner ~= right.owner then return left.owner < right.owner end
    if left.quest.title ~= right.quest.title then return left.quest.title < right.quest.title end
    return left.questId < right.questId
end

local function MatchesFilters(entry)
    local quest = entry.quest
    if filters.cadence ~= "all" and quest.cadence ~= filters.cadence then return false end
    if filters.category ~= "all" then
        if tostring(quest.category or "") ~= filters.category then return false end
    end
    if filters.reward ~= "all" and RewardAmount(quest, filters.reward) <= 0 then return false end
    if filters.cost == "free" and quest.cost then return false end
    if filters.cost == "paid" and not quest.cost then return false end
    return true
end

local function ReadAccount(account, info, now, selecting)
    wipe(info.entries)
    wipe(info.characterEntries)
    wipe(info.sharedBoard)
    wipe(info.sharedOwner)
    info.observed = info.observed or {}
    info.missing = info.missing or {}
    wipe(info.observed)
    wipe(info.missing)
    info.newest = nil

    for _, character in ipairs(account.characters) do
        local board = character.source.activities
        local selected = not selecting or filters.characters[character.key]
        if selected then
            if board then info.observed[#info.observed + 1] = character
            else info.missing[#info.missing + 1] = character end
        end
        if board then
            if not info.newest or board.updatedAt > info.newest.updatedAt then info.newest = board end
            for questId, quest in pairs(board.quests) do
                if quest.accountWide then
                    local kept = info.sharedBoard[questId]
                    if not kept or board.updatedAt > kept.updatedAt then
                        info.sharedBoard[questId] = board
                        info.sharedOwner[questId] = character
                    end
                elseif selected and (quest.state == STATE_ACCEPTED or quest.state == STATE_COMPLETE) then
                    AddEntry(info, character, board, questId, false, now)
                end
            end
        end
    end

    for questId, board in pairs(info.sharedBoard) do
        local quest = board.quests[questId]
        if quest.state == STATE_ACCEPTED or quest.state == STATE_COMPLETE then
            AddEntry(info, info.sharedOwner[questId], board, questId, true, now)
        end
    end

    for index = #info.entries, 1, -1 do
        if not MatchesFilters(info.entries[index]) then table.remove(info.entries, index) end
    end
    table.sort(info.entries, CompareEntries)

    for _, entry in ipairs(info.entries) do
        if not entry.shared then
            local key = entry.character.key
            local list = info.characterEntries[key]
            if not list then list = {}; info.characterEntries[key] = list end
            list[#list + 1] = entry
        end
    end
end

local rewardParts = {}
local function RewardText(rewards)
    wipe(rewardParts)
    if not rewards then return Text("rewardsUnknown") end
    for _, reward in ipairs(REWARDS) do
        local amount = rewards[reward.field]
        if amount and amount > 0 then
            if reward.field == "copper" then
                rewardParts[#rewardParts + 1] = UI.FormatGold(amount)
            else
                local currency = reward.field == "shards" and "shard" or reward.field
                rewardParts[#rewardParts + 1] = UI.FormatCurrency(amount, currency) .. " " .. Text(reward.short)
            end
        end
    end
    if #rewardParts == 0 then return Text("noCurrencyRewards") end
    return table.concat(rewardParts, " + ")
end

local function KindText(quest)
    local category = quest.category and CATEGORY_NAMES[quest.category]
    local cadence = CADENCE_NAMES[quest.cadence]
    if category then
        return Text("activityKind", { category = Text(category), cadence = Text(cadence) })
    end
    return Text(cadence)
end

local function NextRailStep(board, now)
    if not board.rail or not board.weeklyClaims or board.weeklyResetAt <= now then return nil end
    for _, step in ipairs(board.rail) do
        if board.weeklyClaims < step.count then return step end
    end
    return nil
end

local function ExpiringCount(character, now)
    local board = character.source.activities
    if not board then return 0 end
    local count = 0
    for _, quest in pairs(board.quests) do
        if quest.state == STATE_ACCEPTED or quest.state == STATE_COMPLETE then
            local resetAt = quest.cadence == "daily" and board.dailyResetAt
                or quest.cadence == "weekly" and board.weeklyResetAt
                or nil
            if resetAt and resetAt > now then
                if quest.cadence == "daily" and resetAt - now <= 7200 then count = count + 1
                elseif quest.cadence == "weekly" and resetAt - now <= 86400 then count = count + 1 end
            end
        end
    end
    return count
end

local function FreshnessText(character, board, now)
    if not board then return UI.DIM .. Text("neverObserved") .. "|r" end
    local staleDaily = board.dailyResetAt <= now
    local staleWeekly = board.weeklyResetAt <= now
    if staleDaily and staleWeekly then
        return UI.DIM .. Text("beforeBothReset") .. "|r"
    elseif staleDaily then
        return UI.DIM .. Text("beforeDailyReset") .. "|r"
    elseif staleWeekly then
        return UI.DIM .. Text("beforeWeeklyReset") .. "|r"
    end
    return UI.FormatLastSeen(board.updatedAt)
end

local function ResetPassedText(board, now)
    if board.dailyResetAt <= now and board.weeklyResetAt <= now then return Text("dailyAndWeeklyResetPassed") end
    if board.dailyResetAt <= now then return Text("dailyResetPassed") end
    if board.weeklyResetAt <= now then return Text("weeklyResetPassed") end
    return nil
end

local function NewActivityRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(52)
    row.title = OneLineLabel(row, 0, 4, 360, 12, TEXT, 14)
    row.status = OneLineLabel(row, 360, 4, 200, 11, TEAL, 14)
    row.status:SetJustifyH("RIGHT")
    row.note = OneLineLabel(row, 0, 27, 560, 10, MUTED, 12)
    row.detail = OneLineLabel(row, 560, 27, 380, 10, MUTED, 12)
    row.detail:SetJustifyH("RIGHT")
    UI.TipProvider(row, function(self)
        local entry = self.entry
        if not entry then return end
        local quest = entry.quest
        UI.TipTitle(quest.title)
        UI.TipLine(Text("kind"), KindText(quest))
        UI.TipLine(Text("objectives"), quest.done .. " / " .. quest.max)
        if quest.objectives and quest.objectives ~= "" then UI.TipLine(Text("activityObjectives"), quest.objectives) end
        if quest.description and quest.description ~= "" then UI.TipLine(Text("activityDescription"), quest.description) end
        if quest.featured then UI.TipLine(Text("featuredActivity"), nil, GOLD) end
        if quest.minLevel or quest.maxLevel then
            UI.TipLine(Text("activityLevelRange"), (quest.minLevel or "?") .. " - " .. (quest.maxLevel or "?"))
        end
        if quest.outleveledAbove and quest.payPct then
            UI.TipLine(Text("outleveledPay"), tostring(quest.payPct) .. "%")
        end
        if quest.waystoneName then
            UI.TipLine(Text("nearestWaystone"), quest.waystoneName)
        end
        if quest.cadence == "daily" and quest.done ~= nil and quest.done < quest.max then
            local board = entry.board
            if board.dailyResetAt > time() then
                UI.TipLine(Text("expiringSoon"), UI.RemainingTime(board.dailyResetAt - time()))
            end
        end
        UI.TipLine(Text("boardSaved"), UI.FormatLastSeen(entry.board.updatedAt), MUTED)
    end)
    return row
end

local function BuildActivities(parent)
    local page = UI.Page(parent, Text("activitiesPageTitle"), Text("activitiesPageSubtitle"))
    local viewport = PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM - 91
    local scroll, body = UI.Scroll(page, "AshoholicActivityScroll", 0, 91, CONTENT_WIDTH, viewport)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)

    local characterMenu = UI.Surface(page, 0, 87, 310, 252)
    characterMenu:SetFrameLevel(page:GetFrameLevel() + 20)
    characterMenu:EnableMouse(true)
    characterMenu:Hide()
    local menuScroll, menuBody = UI.Scroll(characterMenu, "AshoholicActivityCharacterMenu", 4, 4, 302, 244)
    menuScroll:EnableMouseWheel(true)
    menuScroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local characterRows = {}
    local collapsedAccounts = {}
    local optionMenus = {}

    local function HideMenus()
        characterMenu:Hide()
        for _, menu in ipairs(optionMenus) do menu:Hide() end
    end

    local characterButton = UI.Button(page, "", 0, 57, 270, 28, function()
        local open = characterMenu:IsShown()
        HideMenus()
        if not open then characterMenu:Show() end
    end)
    UI.AddDropdownArrow(characterButton)

    local function FilterButton(key, options, x, width, title, explanation)
        local menu = UI.Surface(page, x, 87, width, #options * 30 + 8)
        menu:SetFrameLevel(page:GetFrameLevel() + 20)
        menu:EnableMouse(true)
        menu:Hide()
        optionMenus[#optionMenus + 1] = menu
        for index, option in ipairs(options) do
            local row = UI.Button(menu, Text(option[2]), 4, 4 + (index - 1) * 30, width - 8, 28, function()
                filters[key] = option[1]
                HideMenus()
                page.Refresh()
            end)
        end
        local button = UI.Button(page, "", x, 57, width, 28, function()
            local open = menu:IsShown()
            HideMenus()
            if not open then menu:Show() end
        end)
        UI.AddDropdownArrow(button)
        button.Update = function()
            for _, option in ipairs(options) do
                if option[1] == filters[key] then
                    button.text:SetText(Text(title) .. ": " .. Text(option[2]))
                    return
                end
            end
        end
        UI.Tip(button, Text("filterTitle", { title = Text(title) }), Text(explanation))
        return button
    end

    local cadenceButton = FilterButton("cadence", {
        { "all", "filterAllCadences" }, { "daily", "activityDaily" },
        { "weekly", "activityWeekly" }, { "once", "activityOneTime" },
    }, 278, 190, "cadence", "cadenceFilterHint")
    local rewardButton = FilterButton("reward", {
        { "all", "filterAllRewards" }, { "ash", "soulAsh" }, { "shards", "soulShards" },
        { "copper", "gold" }, { "artisan", "artisanSoul" }, { "orbs", "orbsShort" },
    }, 476, 210, "reward", "rewardFilterHint")
    local costButton = FilterButton("cost", {
        { "all", "filterAllCosts" }, { "free", "free" }, { "paid", "paid" },
    }, 694, 180, "cost", "costFilterHint")
    UI.Button(page, Text("clearFilters"), 882, 57, 130, 28, function()
        wipe(filters.characters)
        filters.cadence, filters.reward, filters.cost, filters.category = "all", "all", "all", "all"
        HideMenus()
        page.Refresh()
    end)

    local chips = {}
    local chipRow = CreateFrame("Frame", nil, body)
    chipRow:SetPoint("TOPLEFT", 0, 0)
    chipRow:SetHeight(36)
    chipRow:SetWidth(CONTENT_WIDTH - SCROLLBAR_WIDTH)

    local sections = {}
    local activityRows = {}

    local footer = UI.Label(page, "", 0, PAGE_HEIGHT + UI.PAGE_CONTENT_BOTTOM + 6, CONTENT_WIDTH, 10, MUTED)
    local empty = UI.Label(body, "", 0, 0, CONTENT_WIDTH - SCROLLBAR_WIDTH, 12, MUTED)

    local function NewSection(index)
        local section = UI.Surface(body, 0, 0, 1, 100)
        section.header = OneLineLabel(section, 16, 10, 600, 14, GOLD, 16)
        section.summary = OneLineLabel(section, 16, 30, 1000, 11, MUTED, 14)
        section.shared = UI.Label(section, "", 16, 48, 1000, 11, MUTED)
        section.tableHeader = CreateFrame("Frame", nil, section)
        section.tableHeader:SetPoint("TOPLEFT", 16, -58)
        section.tableHeader:SetHeight(22)
        section.tableHeader.name = OneLineLabel(section.tableHeader, 34, 4, 150, 10, MUTED, 12)
        section.tableHeader.fresh = OneLineLabel(section.tableHeader, 184, 4, 150, 10, MUTED, 12)
        section.tableHeader.ready = OneLineLabel(section.tableHeader, 334, 4, 70, 10, MUTED, 12)
        section.tableHeader.ready:SetJustifyH("CENTER")
        section.tableHeader.paid = OneLineLabel(section.tableHeader, 404, 4, 70, 10, MUTED, 12)
        section.tableHeader.paid:SetJustifyH("CENTER")
        section.tableHeader.progress = OneLineLabel(section.tableHeader, 474, 4, 100, 10, MUTED, 12)
        section.tableHeader.progress:SetJustifyH("CENTER")
        section.tableHeader.cache = OneLineLabel(section.tableHeader, 574, 4, 150, 10, MUTED, 12)
        section.tableHeader.cache:SetJustifyH("CENTER")
        section.tableHeader.rail = OneLineLabel(section.tableHeader, 724, 4, 260, 10, MUTED, 12)
        section.tableHeader.rail:SetJustifyH("CENTER")
        section.tableHeader.expiring = OneLineLabel(section.tableHeader, 984, 4, 150, 10, MUTED, 12)
        section.tableHeader.expiring:SetJustifyH("RIGHT")
        section.empty = OneLineLabel(section, 16, 82, 1000, 11, MUTED, 14)
        section.rows = {}
        section.activityRows = {}
        sections[index] = section
        return section
    end

    local function AccountTotals(entries)
        local totals = {}
        local progressTotals = {}
        for _, entry in ipairs(entries) do
            if entry.rank == RANK_READY then
                for _, reward in ipairs(REWARDS) do
                    local amount = RewardAmount(entry.quest, reward.field)
                    if amount > 0 then totals[reward.field] = (totals[reward.field] or 0) + amount end
                end
            elseif entry.rank == RANK_PROGRESS then
                for _, reward in ipairs(REWARDS) do
                    local amount = RewardAmount(entry.quest, reward.field)
                    if amount > 0 then progressTotals[reward.field] = (progressTotals[reward.field] or 0) + amount end
                end
            end
        end
        local readyParts, progressParts = {}, {}
        for _, reward in ipairs(REWARDS) do
            local amount = totals[reward.field]
            if amount and amount > 0 then
                if reward.field == "copper" then
                    readyParts[#readyParts + 1] = UI.FormatCopper(amount)
                else
                    local currency = reward.field == "shards" and "shard" or reward.field
                    readyParts[#readyParts + 1] = UI.FormatCurrency(amount, currency) .. " " .. Text(reward.short)
                end
            end
            amount = progressTotals[reward.field]
            if amount and amount > 0 then
                if reward.field == "copper" then
                    progressParts[#progressParts + 1] = UI.FormatCopper(amount)
                else
                    local currency = reward.field == "shards" and "shard" or reward.field
                    progressParts[#progressParts + 1] = UI.FormatCurrency(amount, currency) .. " " .. Text(reward.short)
                end
            end
        end
        local readyText = #readyParts > 0 and Text("claimableNow") .. ": " .. table.concat(readyParts, " / ")
        local progressText = #progressParts > 0 and Text("inProgressRewards") .. ": " .. table.concat(progressParts, " / ")
        if readyText and progressText then return readyText .. "  /  " .. progressText end
        return readyText or progressText or Text("nothingClaimable")
    end

    local function SharedText(entries)
        if #entries == 0 then return nil end
        local newest, owner
        for _, entry in ipairs(entries) do
            if entry.shared and (not newest or entry.board.updatedAt > newest.updatedAt) then
                newest, owner = entry.board, entry.character
            end
        end
        return Text("sharedActivitiesBlock", { character = owner and owner.name or "?", age = UI.FormatLastSeen(newest and newest.updatedAt) })
    end

    local function CharacterCount(entries, characterKey)
        local counts = { ready = 0, paid = 0, progress = 0 }
        for _, entry in ipairs(entries) do
            if not entry.shared and entry.character.key == characterKey then
                if entry.rank == RANK_READY then counts.ready = counts.ready + 1
                elseif entry.rank == RANK_COST then counts.paid = counts.paid + 1
                elseif entry.rank == RANK_PROGRESS then counts.progress = counts.progress + 1 end
            end
        end
        return counts
    end

    local function NextRailText(board, now)
        local step = NextRailStep(board, now)
        if not step then return board.rail and board.weeklyResetAt <= now and Text("railResetPassed") or Text("railUnknown") end
        local claims = board.weeklyClaims
        local remaining = math.max(0, step.count - claims)
        return Text("railNext", { count = remaining })
    end

    local function NewCharacterRow(parent)
        local row = UI.Button(parent, "", 0, 0, 1, 56, function(self)
            local accountId = self.account.id
            local key = self.character.key
            expanded[accountId] = expanded[accountId] or {}
            expanded[accountId][key] = not expanded[accountId][key] or nil
            page.Refresh()
        end)
        row.arrow = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.arrow:SetPoint("LEFT", 12, 0)
        row.arrow:SetText(">")
        row.name = OneLineLabel(row, 34, 7, 150, 12, TEXT, 14)
        row.fresh = OneLineLabel(row, 184, 7, 150, 10, MUTED, 13)
        row.ready = OneLineLabel(row, 334, 7, 70, 12, TEAL, 14)
        row.ready:SetJustifyH("CENTER")
        row.paid = OneLineLabel(row, 404, 7, 70, 12, TEAL, 14)
        row.paid:SetJustifyH("CENTER")
        row.progress = OneLineLabel(row, 474, 7, 100, 12, TEXT, 14)
        row.progress:SetJustifyH("CENTER")
        row.cache = OneLineLabel(row, 574, 7, 150, 11, TEXT, 13)
        row.cache:SetJustifyH("CENTER")
        row.track = UI.Progress(row, 574, 28, 150)
        row.rail = OneLineLabel(row, 800, 7, 184, 11, MUTED, 13)
        row.railIcons = {}
        row.expiring = OneLineLabel(row, 984, 7, 150, 11, MUTED, 13)
        row.expiring:SetJustifyH("RIGHT")
        return row
    end

    local function FillCharacterRow(row, account, character, entries, now)
        local board = character.source.activities
        row.account, row.character = account, character
        row.arrow:SetText(expanded[account.id] and expanded[account.id][character.key] and "v" or ">")
        row.name:SetText(UI.ClassName(character))
        row.fresh:SetText(FreshnessText(character, board, now))
        local counts = CharacterCount(entries, character.key)
        row.ready:SetText(tostring(counts.ready))
        row.paid:SetText(tostring(counts.paid))
        row.progress:SetText(tostring(counts.progress))
        if board then
            row.cache:SetText(Text("contractProgress", { done = UI.FormatNumber(board.cacheProgress), total = UI.FormatNumber(board.cacheRequired) }))
            UI.SetProgress(row.track, board.cacheProgress, board.cacheRequired)
            row.rail:SetText(NextRailText(board, now))
            local step = NextRailStep(board, now)
            if step then
                for index, item in ipairs(step.items) do
                    local icon = row.railIcons[index]
                    if not icon then
                        icon = row:CreateTexture(nil, "ARTWORK")
                        icon:SetSize(18, 18)
                        row.railIcons[index] = icon
                    end
                    icon:ClearAllPoints()
                    icon:SetPoint("TOPLEFT", 724 + (index - 1) * 19, -7)
                    icon:SetTexture(item.icon)
                    icon:Show()
                end
                for index = #step.items + 1, #row.railIcons do row.railIcons[index]:Hide() end
            else
                for index = 1, #row.railIcons do row.railIcons[index]:Hide() end
            end
        else
            row.cache:SetText(Text("unknown"))
            UI.SetProgress(row.track, 0, 1)
            row.rail:SetText(Text("railUnknown"))
            for index = 1, #row.railIcons do row.railIcons[index]:Hide() end
        end
        local expiring = ExpiringCount(character, now)
        row.expiring:SetText(expiring > 0 and Text("expiringCount", { count = expiring }) or "-")
    end

    local function LayoutChips(categories)
        local x = 0
        local allCount = 0
        for _, count in pairs(categories) do allCount = allCount + count end
        local options = { { id = "all", label = Text("filterAllCategories"), count = allCount } }
        for _, category in ipairs(CATEGORY_ORDER) do
            if categories[category] and categories[category] > 0 then
                options[#options + 1] = {
                    id = tostring(category), label = Text(CATEGORY_NAMES[category]), count = categories[category],
                }
            end
        end
        for index, option in ipairs(options) do
            local chip = chips[index]
            if not chip then
                chip = UI.Button(chipRow, "", 0, 4, 120, 28, function(self)
                    filters.category = self.categoryId
                    page.Refresh()
                end)
                chips[index] = chip
            end
            chip.categoryId = option.id
            chip.text:SetText(option.label .. " (" .. tostring(option.count) .. ")")
            chip:SetWidth(math.min(170, math.max(90, chip.text:GetStringWidth() + 28)))
            chip:ClearAllPoints()
            chip:SetPoint("LEFT", x, 0)
            x = x + chip:GetWidth() + 8
            chip:Show()
        end
        for index = #options + 1, #chips do chips[index]:Hide() end
        chipRow:SetWidth(math.max(CONTENT_WIDTH - SCROLLBAR_WIDTH, x))
    end

    local function RenderCharacterMenu()
        characterRows = characterRows
        local choices = { { kind = "all", label = Text("allCharacters"), checked = next(filters.characters) == nil } }
        for _, account in ipairs(UI.model.accounts) do
            if account.visible then
                local selected = 0
                for _, character in ipairs(account.characters) do
                    if filters.characters[character.key] then selected = selected + 1 end
                end
                choices[#choices + 1] = {
                    kind = "account", account = account, label = account.name,
                    checked = #account.characters > 0 and selected == #account.characters,
                    partial = selected > 0 and selected < #account.characters,
                }
                for _, character in ipairs(account.characters) do
                    choices[#choices + 1] = { kind = "character", key = character.key, label = character.name,
                        checked = filters.characters[character.key] }
                end
            end
        end
        for index, choice in ipairs(choices) do
            local row = characterRows[index]
            if not row then
                row = UI.Button(menuBody, "", 34, (index - 1) * 30, 260, 28, function(self)
                    if self.choice.kind == "all" then
                        wipe(filters.characters)
                    elseif self.choice.kind == "account" then
                        local account = self.choice.account
                        local allSelected = true
                        for _, character in ipairs(account.characters) do
                            if not filters.characters[character.key] then allSelected = false; break end
                        end
                        for _, character in ipairs(account.characters) do
                            filters.characters[character.key] = not allSelected or nil
                        end
                    elseif self.choice.kind == "character" then
                        local key = self.choice.key
                        filters.characters[key] = not filters.characters[key] or nil
                    end
                    page.Refresh()
                end)
                UI.AddCheckbox(row)
                characterRows[index] = row
            end
            row.choice = choice
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", choice.kind == "character" and 50 or 34, -((index - 1) * 30))
            row:SetWidth(choice.kind == "character" and 244 or 260)
            row.text:SetText(choice.label)
            UI.SetCheckbox(row, choice.checked, choice.partial)
            row:Show()
        end
        for index = #choices + 1, #characterRows do characterRows[index]:Hide() end
        local height = #choices * 30
        menuBody:SetHeight(math.max(244, height))
        UI.ClampScroll(menuScroll, height, 244)
    end

    local function RefreshCharacterHitRects(scroll, sectionRows)
        local top = scroll:GetVerticalScroll()
        local bottom = top + scroll:GetHeight()
        for _, row in ipairs(sectionRows) do
            if row:IsShown() then
                UI.ClipScrollMouse(row, row.scrollTop, row:GetHeight(), top, bottom)
                for _, activity in ipairs(row.activityRows or {}) do
                    if activity:IsShown() then
                        UI.ClipScrollMouse(activity, activity.scrollTop, activity:GetHeight(), top, bottom)
                    end
                end
            end
        end
    end

    page.Refresh = function()
        local now = time()
        entriesUsed = 0
        for key in pairs(filters.characters) do
            if not UI.model.byKey[key] then filters.characters[key] = nil end
        end
        local selecting = next(filters.characters) ~= nil
        local selectedCount = 0
        for key in pairs(filters.characters) do selectedCount = selectedCount + 1 end
        characterButton.text:SetText(not selecting and Text("characterAll")
            or Text("charactersSelected", { count = selectedCount }))
        if characterMenu:IsShown() then RenderCharacterMenu() end
        cadenceButton.Update()
        rewardButton.Update()
        costButton.Update()

        local scrollWidth = page:GetWidth() - SCROLLBAR_WIDTH
        scroll:SetSize(scrollWidth, viewport)
        body:SetWidth(scrollWidth)
        chipRow:SetWidth(scrollWidth)
        chipRow:ClearAllPoints()
        chipRow:SetPoint("TOPLEFT", 0, 0)

        local categories = {}
        local allEntries = {}
        for _, account in ipairs(UI.model.accounts) do
            if account.visible then
                local info = { entries = {}, characterEntries = {}, observed = {}, missing = {}, sharedBoard = {}, sharedOwner = {} }
                ReadAccount(account, info, now, selecting)
                for _, entry in ipairs(info.entries) do
                    allEntries[#allEntries + 1] = entry
                    local category = entry.quest.category or 6
                    if not CATEGORY_NAMES[category] then category = 6 end
                    categories[category] = (categories[category] or 0) + 1
                end
            end
        end
        LayoutChips(categories)

        local y = 42
        local sectionCount = 0
        local newest
        for _, account in ipairs(UI.model.accounts) do
            local included = account.visible
            if selecting then
                included = false
                for _, character in ipairs(account.characters) do
                    if filters.characters[character.key] then included = true; break end
                end
            end
            if included then
                sectionCount = sectionCount + 1
                local section = sections[sectionCount] or NewSection(sectionCount)
                local info = { entries = {}, characterEntries = {}, observed = {}, missing = {}, sharedBoard = {}, sharedOwner = {} }
                ReadAccount(account, info, now, selecting)
                if info.newest and (not newest or info.newest.updatedAt > newest.updatedAt) then
                    newest = info.newest
                end
                section:SetWidth(scrollWidth)
                section:ClearAllPoints()
                section:SetPoint("TOPLEFT", 0, -y)
                section.header:SetText(account.name)
                UI.Paint(section.header, account.color or GOLD)
                section.summary:SetText(AccountTotals(info.entries))
                section:Show()
                section.tableHeader:SetWidth(scrollWidth - 32)
                section.tableHeader.name:SetText(Text("activitiesCharacter"))
                section.tableHeader.fresh:SetText(Text("activitiesBoardSeen"))
                section.tableHeader.ready:SetText(Text("activitiesReady"))
                section.tableHeader.paid:SetText(Text("activitiesPaid"))
                section.tableHeader.progress:SetText(Text("activitiesInProgress"))
                section.tableHeader.cache:SetText(Text("activitiesCache"))
                section.tableHeader.rail:SetText(Text("activitiesRail"))
                section.tableHeader.expiring:SetText(Text("activitiesExpiring"))
                section.tableHeader:Show()

                local sharedEntries = {}
                for _, entry in ipairs(info.entries) do
                    if entry.shared then sharedEntries[#sharedEntries + 1] = entry end
                end
                local sharedText = SharedText(sharedEntries)
                if sharedText then
                    section.shared:SetText(sharedText)
                    section.shared:Show()
                else
                    section.shared:Hide()
                end

                local rowY = 82
                local characterCount = 0
                local usedActivities = 0
                for _, character in ipairs(account.characters) do
                    local selected = not selecting or filters.characters[character.key]
                    if selected then
                        characterCount = characterCount + 1
                        local row = section.rows[characterCount]
                        if not row then row = NewCharacterRow(section); section.rows[characterCount] = row end
                        row:ClearAllPoints()
                        row:SetPoint("TOPLEFT", 16, -rowY)
                        row:SetWidth(scrollWidth - 32)
                        row.scrollTop = y + rowY
                        row.activityRows = {}
                        FillCharacterRow(row, account, character, info.entries, now)
                        row:Show()

                        local expandedNow = expanded[account.id] and expanded[account.id][character.key]
                        if expandedNow then
                            local list = info.characterEntries[character.key] or {}
                            local activityY = 56
                            for index, entry in ipairs(list) do
                                local activity = section.activityRows[#section.activityRows + 1]
                                if not activity then
                                    activity = NewActivityRow(section)
                                    section.activityRows[#section.activityRows + 1] = activity
                                end
                                activity.entry = entry
                                activity:ClearAllPoints()
                                activity:SetPoint("TOPLEFT", 50, -(rowY + activityY))
                                activity:SetWidth(scrollWidth - 66)
                                activity.scrollTop = y + rowY + activityY
                                activity.title:SetText(entry.quest.title)
                                activity.status:SetText(entry.status)
                                activity.note:SetText(KindText(entry.quest) .. "  /  " .. RewardText(entry.quest.rewards))
                                activity.detail:SetText(ResetPassedText(entry.board, now) or "")
                                activity:Show()
                                row.activityRows[#row.activityRows + 1] = activity
                                usedActivities = usedActivities + 1
                                activityY = activityY + 52
                            end
                            rowY = rowY + activityY
                        end
                        rowY = rowY + 56
                    end
                end
                for index = characterCount + 1, #section.rows do section.rows[index]:Hide() end
                local filtersActive = filters.cadence ~= "all" or filters.reward ~= "all"
                    or filters.cost ~= "all" or filters.category ~= "all" or selecting
                if #info.entries == 0 then
                    section.empty:ClearAllPoints()
                    section.empty:SetPoint("TOPLEFT", 16, -rowY)
                    section.empty:SetText(filtersActive and Text("activitiesHiddenByFilters")
                        or Text("activitiesNothingObserved"))
                    section.empty:Show()
                    rowY = rowY + 22
                else
                    section.empty:Hide()
                end
                -- Shared activities are displayed once below the account header.
                if #sharedEntries > 0 then
                    local sharedY = 58
                    for index, entry in ipairs(sharedEntries) do
                        local activity = section.activityRows[#section.activityRows + 1]
                        if not activity then
                            activity = NewActivityRow(section)
                            section.activityRows[#section.activityRows + 1] = activity
                        end
                        activity.entry = entry
                        activity:ClearAllPoints()
                        activity:SetPoint("TOPLEFT", 50, -(rowY + sharedY))
                        activity:SetWidth(scrollWidth - 66)
                        activity.scrollTop = y + rowY + sharedY
                        activity.title:SetText(entry.quest.title)
                        activity.status:SetText(entry.status)
                        activity.note:SetText(KindText(entry.quest) .. "  /  " .. RewardText(entry.quest.rewards))
                        activity.detail:SetText(Text("sharedActivity"))
                        activity:Show()
                        usedActivities = usedActivities + 1
                        sharedY = sharedY + 52
                    end
                    rowY = rowY + sharedY
                end
                for index = usedActivities + 1, #section.activityRows do
                    section.activityRows[index]:Hide()
                    section.activityRows[index].entry = nil
                end
                section:SetHeight(math.max(120, rowY))
                y = y + section:GetHeight() + 15
            end
        end
        for index = sectionCount + 1, #sections do sections[index]:Hide() end
        empty:SetText(selecting and Text("noSelectedVisibleCharacters") or Text("noVisibleAccountsFilter"))
        UI.SetVisible(empty, sectionCount == 0)
        if newest then
            footer:SetText(Text("activityResetFooter", {
                daily = newest.dailyResetAt > now and UI.RemainingTime(newest.dailyResetAt - now) or Text("resetPassedOpenBoard"),
                weekly = newest.weeklyResetAt > now and UI.RemainingTime(newest.weeklyResetAt - now) or Text("resetPassedOpenBoard"),
            }))
        else
            footer:SetText(Text("activityNoResetFooter"))
        end
        footer:ClearAllPoints()
        footer:SetPoint("TOPLEFT", 0, -(page:GetHeight() + UI.PAGE_CONTENT_BOTTOM + 6))
        UI.FitFooter(footer, UI.SIDEBAR_BOTTOM - 6)
        body:SetHeight(math.max(viewport, y))
        UI.ClampScroll(scroll, y, viewport)
    end

    page:HookScript("OnHide", HideMenus)
    scroll:HookScript("OnVerticalScroll", function()
        for _, section in ipairs(sections) do
            if section:IsShown() then
                RefreshCharacterHitRects(scroll, section.rows)
            end
        end
    end)
    return page
end

UI.pageBuilders.Activities = BuildActivities
