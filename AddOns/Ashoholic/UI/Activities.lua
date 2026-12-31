--[[
    UI/Activities.lua - the Hero's Call Board page.

    Data flow: UI.model -> this file -> pooled frames. This page never reads
    game APIs or AshoholicDB directly.

    Layout:
      * Left: every visible account with its characters. Each has one short
        status ("2 ready", "expires 1h", "board old") so you know who to play.
      * Right: what the selected character can do. Category tabs like the Call
        Board (All, Favorites, Open World, Dungeons ...), then sections that
        can be collapsed: ready to claim, in progress, then contracts not
        accepted yet (Open World by zone, the others by day/week). Above the
        tabs, a strip shows the Call Board cache and the weekly reward rail.
      * A row shows the level range (in quest-log colors), live objectives
        and claims used. Clicking it opens its details below; one at a time.

    Ready and progress come from the quest log when it is newer than the saved
    board (UI.ActivityState).

    Account contracts appear on every character, as on the Call Board. A claim
    by one character shows as done on all of them, and one held by another
    character shows "On <name>".

    The page opens on the character you are logged in on. Only that character
    gets Accept, Claim, Abandon, Travel and Claim all buttons: they send the
    request the Call Board (or quest log) itself would send, and the server
    decides whether it is allowed.

    The star on a row marks a favorite, shared by all characters. Favorites
    are listed first in their section and on their own tab.

    The search box filters the shown contracts, including ones not accepted
    yet, without changing the statuses in the character list.

    The "+" on a row adds the contract to a saved list (ContractLists.lua). The
    Lists tab shows one list, colored by what the selected character can do,
    and can accept all of it.

    Memory: frames and entry tables are created once and reused.
]]

local addonName = ...
local addon = _G[addonName]
local UI = addon.UI
local Text = addon.Locale.Text
local Lists = UI.ContractLists

local GOLD, TEXT, MUTED = UI.GOLD, UI.TEXT, UI.MUTED
local TEXT_CODE = "|cffffffff" -- level tag when the character's level is unknown

local TOP = 57            -- where the list and the details start on the page
local LIST_WIDTH = 260    -- character list, including its scroll bar
local LIST_GAP = 12
local STATUS_WIDTH = 100  -- status text inside a list row
local ACTIVITY_HEIGHT = 40

local STATE_AVAILABLE, STATE_ACCEPTED, STATE_COMPLETE, STATE_EXHAUSTED = 0, 1, 2, 3
-- How actionable an activity is. Lower numbers are listed first.
local RANK_READY, RANK_COST, RANK_PROGRESS, RANK_AVAILABLE, RANK_DONE, RANK_OUTDATED = 1, 2, 3, 4, 5, 6
local TOGGLE_WIDTH = 290
local SEARCH_WIDTH = 200
local ACTION_WIDTH = 80   -- Accept / Claim / Abandon button on a row
local TRAVEL_WIDTH = 22   -- waystone icon on a row
local BULK_WIDTH = 116    -- "Accept all" / "Claim all" on a section heading
local BULK_CONFIRM_ABOVE = 5 -- "Accept all" asks first above this many
local TAB_HEIGHT, HEADER_HEIGHT = 24, 22
local ZONE_INDENT = 18
local DAILY_WARNING, WEEKLY_WARNING = 2 * 3600, 24 * 3600
local OVERVIEW_KEY = "activities-overview"

local CATEGORY_NAMES = {
    [1] = "activityDungeon", [2] = "activityRaid", [3] = "activityOpenWorld",
    [4] = "activityProfession", [6] = "activityOther", [7] = "activityTorment",
    [8] = "activityFrostveil", [9] = "activitySpecialEvent",
}
-- The Call Board's own tab order.
local CATEGORY_ORDER = { 3, 1, 2, 4, 6, 7, 8, 9 }
-- Like the Call Board, event tabs (Frostveil, Special Event) hide when empty.
local EVENT_CATEGORIES = { [8] = true, [9] = true }
local OPEN_WORLD, OTHER, FROSTVEIL = 3, 6, 8
local CADENCE_NAMES = { daily = "activityDaily", weekly = "activityWeekly", once = "activityOneTime" }
local CADENCE_ORDER = { "daily", "weekly", "once" }
local CADENCE_SECTIONS = { daily = "contractsToday", weekly = "contractsThisWeek", once = "contractsOnceAccount" }
local SORT_NAMES = { recommended = "sortRecommended", level = "sortLevel", reward = "sortReward" }
local NEXT_SORT = { recommended = "level", level = "reward", reward = "recommended" }
local REWARDS = {
    { field = "ash", short = "shortAsh", long = "soulAsh", icon = "inv_soulash", help = "rewardHelpAsh" },
    { field = "shards", short = "shortShards", long = "soulShards", icon = "inv_10_jewelcrafting3_soulcage_frost",
        help = "rewardHelpShards" },
    { field = "copper", long = "gold" },
    { field = "artisan", short = "shortArtisan", long = "artisanSoul", icon = "ability_argus_soulbombdebufflarge",
        help = "rewardHelpArtisan" },
    { field = "orbs", short = "shortOrbs", long = "orbsLostMemories", icon = "inv_112_arcane_orb",
        help = "rewardHelpOrbs" },
    { field = "xp", short = "shortXp", long = "experience", icon = "XP_Icon", help = "rewardHelpXp" },
}
local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
local REACHED = { 0.49, 0.86, 0.63 } -- tooltip color of reached rail steps
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
-- Lists tab: the title color and summary text of each availability.
local LIST_STATES = {
    { key = "accept", color = UI.GREEN, summary = "listCanAccept" },
    { key = "accepted", color = UI.AMBER, summary = "listHeld" },
    { key = "done", color = UI.DIM, summary = "listDone" },
    { key = "missing", color = UI.RED, summary = "listNotOffered" },
    { key = "unknown", color = UI.DIM, summary = "listUnknown" },
}
local LIST_COLORS = {}
for _, state in ipairs(LIST_STATES) do LIST_COLORS[state.key] = state.color end
local STOP_TEXTS = {
    far = "listStoppedFar", dead = "listStoppedDead", full = "listStoppedFull",
    noreply = "listStoppedNoReply",
}

-------------------------------------------------------------------------------
-- Text helpers
-------------------------------------------------------------------------------

local function KindText(quest)
    -- A listed contract the board does not offer has only a title.
    if not quest.cadence then return "" end
    local category = quest.category and CATEGORY_NAMES[quest.category]
    local cadence = CADENCE_NAMES[quest.cadence]
    local kind = category and Text("activityKind", { category = Text(category), cadence = Text(cadence) })
        or Text(cadence)
    if quest.accountWide then return Text("activityAccountKind", { kind = kind }) end
    return kind
end

local rewardParts = {}
local function RewardText(rewards)
    if not rewards then return Text("rewardsUnknown") end
    wipe(rewardParts)
    for _, reward in ipairs(REWARDS) do
        local amount = rewards[reward.field]
        if amount and amount > 0 then
            if reward.field == "copper" then
                rewardParts[#rewardParts + 1] = UI.FormatGold(amount)
            else
                local currency = reward.field == "shards" and "shard" or reward.field
                local unit = reward.icon and UI.state.currencyIcons
                    and ("|TInterface\\Icons\\" .. reward.icon .. ":12:12:0:0|t") or Text(reward.short)
                rewardParts[#rewardParts + 1] = UI.FormatCurrency(amount, currency) .. " " .. unit
            end
        end
    end
    local item = rewards.item
    if item then
        local icon = "|T" .. (item.icon or UNKNOWN_ICON) .. ":12:12:0:0|t"
        rewardParts[#rewardParts + 1] = (item.count and item.count > 1)
            and UI.FormatNumber(item.count) .. " " .. icon or icon
    end
    if #rewardParts == 0 then return Text("noCurrencyRewards") end
    return table.concat(rewardParts, "   ")
end

-- "Before daily reset" style text, or nil while the saved board is current.
local function OutdatedText(board, now)
    local daily, weekly = board.dailyResetAt <= now, board.weeklyResetAt <= now
    if daily and weekly then return Text("beforeBothReset") end
    if daily then return Text("beforeDailyReset") end
    if weekly then return Text("beforeWeeklyReset") end
    return nil
end

-- Seconds left when an accepted or completed activity is close to its reset
-- (dailies under 2 hours, weeklies under 24 hours), otherwise nil.
local function ExpiresIn(quest, board, now)
    local resetAt, limit
    if quest.cadence == "daily" then
        resetAt, limit = board.dailyResetAt, DAILY_WARNING
    elseif quest.cadence == "weekly" then
        resetAt, limit = board.weeklyResetAt, WEEKLY_WARNING
    end
    if resetAt and resetAt > now and resetAt - now <= limit then return resetAt - now end
    return nil
end

-- Contracts claimed this week, or nil when unknown: the board has no rail
-- (older servers), or the weekly reset passed after the board was saved.
local function WeeklyClaims(board, now)
    if board.rail and board.weeklyClaims and board.weeklyResetAt > now then
        return board.weeklyClaims
    end
    return nil
end

local function NextRailStep(board, now)
    local claims = WeeklyClaims(board, now)
    if claims then
        for _, step in ipairs(board.rail) do
            if claims < step.count then return step end
        end
    end
end

local function RailText(board, now)
    local claims = WeeklyClaims(board, now)
    if not claims then return UI.DIM .. Text("weeklyRailUnknown") .. "|r" end
    local last = board.rail[#board.rail].count
    if claims >= last then
        return UI.GREEN .. Text("weeklyRailComplete", { count = UI.FormatNumber(claims) }) .. "|r"
    end
    return Text("weeklyRail", { current = UI.FormatNumber(claims), total = UI.FormatNumber(last) })
end

local function ItemName(item)
    return item.name or Text("itemNumber", { id = item.id })
end

-------------------------------------------------------------------------------
-- Reading saved boards
-------------------------------------------------------------------------------

local entryPool, entriesUsed = {}, 0
local query = "" -- lower-case search text; "" shows everything
local activitySearchBox, activityPage

function UI.OpenActivitySearch(value, account)
    if account and not account.visible then UI.SetAccountVisible(account, true) end
    UI.ShowTab("Activities")
    query = addon.Locale.Lower((value or ""):match("^%s*(.-)%s*$"))
    if activitySearchBox then
        activitySearchBox:SetText(value or "")
        if activityPage and activityPage.Refresh then activityPage.Refresh() end
    end
end

-- Short progress from the live quest log lines, when there are any.
local function ProgressText(objectives)
    if not objectives then return Text("statusInProgress") end
    if #objectives == 1 then
        local done, max = string.match(objectives[1].text, "(%d+)%s*/%s*(%d+)")
        if done then return Text("statusInProgressCount", { done = done, max = max }) end
        return Text("statusInProgress")
    end
    local finished = 0
    for _, line in ipairs(objectives) do
        if line.done then finished = finished + 1 end
    end
    return Text("objectivesProgress", { done = finished, max = #objectives })
end

local function NextEntry()
    entriesUsed = entriesUsed + 1
    local entry = entryPool[entriesUsed]
    if not entry then
        entry = {}
        entryPool[entriesUsed] = entry
    end
    entry.listState, entry.missing, entry.holder = nil, nil, nil
    return entry
end

-- What the character's account already did with an account contract, from
-- every saved board that is still within its reset. Returns whether it was
-- claimed, and another character who has it in the quest log.
local function AccountStanding(character, questId, now)
    local claimed, holder = false, nil
    for _, account in ipairs(UI.model.accounts) do
        local member = false
        for _, other in ipairs(account.characters) do
            if other == character then member = true end
        end
        for _, other in ipairs(member and account.characters or {}) do
            local board = other.source.activities
            local quest = board and board.quests[questId]
            if quest and not (quest.cadence == "daily" and board.dailyResetAt <= now
                or quest.cadence == "weekly" and board.weeklyResetAt <= now) then
                local state = UI.ActivityState(other.source, questId)
                if state == STATE_EXHAUSTED
                    or state == STATE_AVAILABLE and quest.max > 0 and quest.done >= quest.max then
                    claimed = true
                elseif other ~= character and (state == STATE_ACCEPTED or state == STATE_COMPLETE) then
                    holder = other
                end
            end
        end
    end
    return claimed, holder
end

-- Calls visit(questId, quest, state, resetAt, expiresIn) for each contract in
-- this character's quest log (in progress or finished). The Overview tab and
-- the expiry reminder share it, so they always agree. Contracts whose reset
-- has passed are left out: the saved state no longer says anything about them.
function UI.VisitQuestLog(character, now, visit)
    local board = character.source.activities
    if not board then return end
    for questId, quest in pairs(board.quests) do
        local resetAt = quest.cadence == "daily" and board.dailyResetAt
            or quest.cadence == "weekly" and board.weeklyResetAt or nil
        local state = UI.ActivityState(character.source, questId)
        if (state == STATE_ACCEPTED or state == STATE_COMPLETE) and not (resetAt and resetAt <= now)
            -- Another character may have claimed an account contract since.
            and not (quest.accountWide and AccountStanding(character, questId, now)) then
            visit(questId, quest, state, resetAt, ExpiresIn(quest, board, now))
        end
    end
end

-- `listed` adds the contract whatever its state, for a saved quest list.
local function AddEntry(list, character, board, questId, now, listed)
    local quest = board.quests[questId]
    local state, _, objectives = UI.ActivityState(character.source, questId)
    local resetAt = quest.cadence == "daily" and board.dailyResetAt
        or quest.cadence == "weekly" and board.weeklyResetAt or nil
    local outdated = resetAt and resetAt <= now
    local favorite = UI.state.favoriteContracts[questId] == true
    local done = state == STATE_EXHAUSTED
        or state == STATE_AVAILABLE and quest.max > 0 and quest.done >= quest.max
    local holder
    if quest.accountWide and state == STATE_AVAILABLE then
        local claimed
        claimed, holder = AccountStanding(character, questId, now)
        done = done or claimed
    end
    if done or state == STATE_AVAILABLE then
        -- Favorites are always listed. Other contracts not accepted yet only
        -- on request (a search looks through them too), while the board's
        -- offer still stands.
        if not favorite and not listed then
            if done or outdated or not (UI.state.showAvailableContracts or query ~= "") then return end
        end
    elseif state ~= STATE_ACCEPTED and state ~= STATE_COMPLETE then
        return
    end
    local entry = NextEntry()
    entry.character, entry.board, entry.quest = character, board, quest
    entry.questId, entry.favorite, entry.holder = questId, favorite, holder
    entry.objectives = objectives
    local active = state == STATE_ACCEPTED or state == STATE_COMPLETE
    entry.expiresIn = active and ExpiresIn(quest, board, now) or nil

    if outdated then
        entry.rank, entry.status = RANK_OUTDATED, UI.DIM .. Text("unknown") .. "|r"
    elseif done then
        entry.rank, entry.status = RANK_DONE, UI.DIM .. Text("contractDone") .. "|r"
    elseif state == STATE_AVAILABLE then
        entry.rank = RANK_AVAILABLE
        entry.status = holder
            and UI.AMBER .. Text("contractOnCharacter", { character = holder.name }) .. "|r"
            or quest.cost
            and UI.AMBER .. Text("claimCosts", { cost = UI.FormatCopper(quest.cost) }) .. "|r" or ""
    elseif state == STATE_ACCEPTED then
        entry.rank, entry.status = RANK_PROGRESS, ProgressText(objectives)
    elseif quest.cost then
        -- Claiming takes gold, so this reward is not ready for free.
        entry.rank = RANK_COST
        entry.status = UI.AMBER .. Text("claimCosts", { cost = UI.FormatCopper(quest.cost) }) .. "|r"
    else
        entry.rank, entry.status = RANK_READY, UI.GREEN .. Text("readyToClaim") .. "|r"
    end
    list[#list + 1] = entry
    return entry, state, outdated, done
end

-- The rows of a saved list, in the list's own order, each with a listState
-- saying what `character` (nil if unknown) can do with it.
local function ListEntries(saved, character, now)
    local list = {}
    local board = character and character.source.activities
    for _, item in ipairs(saved.quests) do
        if board and board.quests[item.id] then
            local entry, state, outdated, done =
                AddEntry(list, character, board, item.id, now, true)
            if state == STATE_ACCEPTED or state == STATE_COMPLETE or (entry.holder and not done) then
                entry.listState = "accepted"
            elseif outdated then
                entry.listState = "unknown"
            elseif done then
                entry.listState = "done"
            else
                entry.listState, entry.status = "accept", UI.GREEN .. Text("listStatusCanAccept") .. "|r"
            end
        else
            local entry = NextEntry()
            local offered = board and not OutdatedText(board, now)
            entry.listState = offered and "missing" or "unknown"
            entry.status = LIST_COLORS[entry.listState]
                .. Text(offered and "listStatusNotOffered" or "unknown") .. "|r"
            entry.missing, entry.quest, entry.questId = true, { title = item.title }, item.id
            entry.character, entry.board = character, nil
            entry.favorite = UI.state.favoriteContracts[item.id] == true
            entry.rank, entry.expiresIn, entry.objectives = RANK_OUTDATED, nil, nil
            list[#list + 1] = entry
        end
    end
    return list
end

local function Level(quest)
    return quest.level or quest.minLevel
end

local function RewardAmount(quest, field)
    return quest.rewards and quest.rewards[field] or 0
end

-- Favorites first, then the chosen order.
local function CompareEntries(left, right)
    if left.favorite ~= right.favorite then return left.favorite end
    local mode = UI.state.contractSort
    if mode == "level" then
        local leftLevel, rightLevel = Level(left.quest) or math.huge, Level(right.quest) or math.huge
        if leftLevel ~= rightLevel then return leftLevel < rightLevel end
    elseif mode ~= "reward" then
        if left.rank ~= right.rank then return left.rank < right.rank end
        local leftTime, rightTime = left.expiresIn or math.huge, right.expiresIn or math.huge
        if leftTime ~= rightTime then return leftTime < rightTime end
    end
    for _, field in ipairs({ "ash", "shards", "copper" }) do
        local leftAmount, rightAmount = RewardAmount(left.quest, field), RewardAmount(right.quest, field)
        if leftAmount ~= rightAmount then return leftAmount > rightAmount end
    end
    if left.quest.title ~= right.quest.title then return left.quest.title < right.quest.title end
    return left.questId < right.questId
end

-------------------------------------------------------------------------------
-- Category tabs and sections
-------------------------------------------------------------------------------

local function Category(quest)
    return CATEGORY_NAMES[quest.category] and quest.category or OTHER
end

-- Finished-until-reset contracts appear only on the Favorites tab.
local function InTab(entry, tab)
    if tab == "favorites" then return entry.favorite end
    if entry.rank == RANK_DONE then return false end
    return tab == "all" or tostring(Category(entry.quest)) == tab
end

local function CharacterEntries(character, now)
    local list = {}
    local board = character.source.activities
    if board then
        for questId in pairs(board.quests) do
            AddEntry(list, character, board, questId, now)
        end
    end
    table.sort(list, CompareEntries)
    return list
end

-- The one short status in the character list, most useful first.
local function ListStatus(entries, board, now)
    local ready, paid, active, soonest = 0, 0, 0, nil
    for _, entry in ipairs(entries) do
        if entry.rank == RANK_READY then
            ready = ready + 1
        elseif entry.rank == RANK_COST then
            paid = paid + 1
        elseif entry.rank == RANK_PROGRESS then
            active = active + 1
        end
        if entry.expiresIn and (not soonest or entry.expiresIn < soonest) then soonest = entry.expiresIn end
    end
    if ready > 0 then return UI.GREEN .. Text("statusReady", { count = ready }) .. "|r" end
    if soonest then return UI.AMBER .. Text("statusExpires", { time = UI.RemainingTime(soonest) }) .. "|r" end
    if not board then return UI.DIM .. Text("statusNoBoard") .. "|r" end
    if board and OutdatedText(board, now) then return UI.DIM .. Text("statusBoardOld") .. "|r" end
    if paid > 0 then return UI.AMBER .. Text("statusToPay", { count = paid }) .. "|r" end
    if active > 0 then return Text("statusActive", { count = active }) end
    return UI.DIM .. "-|r"
end

-- Match the title, category and daily/weekly text, objectives or a reward name.
local function Matches(quest)
    if query == "" then return true end
    local function Has(value)
        return value and string.find(addon.Locale.Lower(value), query, 1, true) ~= nil
    end
    if Has(quest.title) or Has(KindText(quest)) or Has(quest.objectives) then return true end
    for _, reward in ipairs(REWARDS) do
        local amount = quest.rewards and quest.rewards[reward.field]
        if amount and amount > 0 and Has(Text(reward.long)) then return true end
    end
    local item = quest.rewards and quest.rewards.item
    return item and Has(item.name) or false
end

-- The sections of one tab, in display order. Each section is
-- { key, label, zone, parent, entries }; empty ones are left out. Open World
-- contracts not accepted yet are grouped by zone (lowest level first) under
-- one "Open World" heading (except on the Open World tab); the others by
-- category, or by day/week inside a category tab.
local function BuildSections(entries, tab)
    local sections = {}
    local function Add(key, label, matches, zone, parent)
        local list = {}
        for _, entry in ipairs(entries) do
            if InTab(entry, tab) and Matches(entry.quest) and matches(entry) then
                list[#list + 1] = entry
            end
        end
        if #list == 0 then return end
        table.sort(list, CompareEntries)
        local section = { key = key, label = label, entries = list, zone = zone, parent = parent }
        sections[#sections + 1] = section
        return section
    end
    local function Ranked(first, last)
        return function(entry) return entry.rank >= first and entry.rank <= last end
    end
    Add("ready", Text("activitiesReadyHeading"), Ranked(RANK_READY, RANK_COST))
    Add("progress", Text("activitiesProgressHeading"), Ranked(RANK_PROGRESS, RANK_PROGRESS))

    local function Available(category, cadence)
        return function(entry)
            return entry.rank == RANK_AVAILABLE and Category(entry.quest) == category
                and (not cadence or entry.quest.cadence == cadence)
        end
    end
    for _, category in ipairs(CATEGORY_ORDER) do
        if category == OPEN_WORLD then
            local zones, levels = {}, {}
            for _, entry in ipairs(entries) do
                if entry.rank == RANK_AVAILABLE and Category(entry.quest) == OPEN_WORLD
                    and InTab(entry, tab) then
                    local zone, level = entry.quest.zone or "", Level(entry.quest)
                    local range = levels[zone]
                    if not range then
                        range = {}
                        levels[zone] = range
                        zones[#zones + 1] = zone
                    end
                    if level then
                        range.low = math.min(range.low or level, level)
                        range.high = math.max(range.high or level, level)
                    end
                end
            end
            table.sort(zones, function(left, right)
                local leftLow, rightLow = levels[left].low or math.huge, levels[right].low or math.huge
                if leftLow ~= rightLow then return leftLow < rightLow end
                return left < right
            end)
            -- The heading only holds the zones; it has no rows of its own.
            local parent
            if tab ~= tostring(OPEN_WORLD) then
                parent = Add("category:" .. OPEN_WORLD, Text(CATEGORY_NAMES[OPEN_WORLD]), Available(OPEN_WORLD))
                if parent then parent.isGroup = true end
            end
            for _, zone in ipairs(zones) do
                local label = zone ~= "" and zone or Text("contractsOtherZones")
                local range = levels[zone]
                if range.low then
                    label = label .. " (" .. range.low
                        .. (range.high > range.low and "-" .. range.high or "") .. ")"
                end
                Add("zone:" .. zone, label, function(entry)
                    return entry.rank == RANK_AVAILABLE and Category(entry.quest) == OPEN_WORLD
                        and (entry.quest.zone or "") == zone
                end, zone, parent and parent.key)
            end
        elseif tab == tostring(category) then
            for _, cadence in ipairs(CADENCE_ORDER) do
                Add("cadence:" .. category .. ":" .. cadence, Text(CADENCE_SECTIONS[cadence]),
                    Available(category, cadence))
            end
        else
            Add("category:" .. category, Text(CATEGORY_NAMES[category]), Available(category))
        end
    end
    Add("done", Text("activitiesDoneHeading"), Ranked(RANK_DONE, RANK_DONE))
    Add("outdated", Text("activitiesOutdatedHeading"), Ranked(RANK_OUTDATED, RANK_OUTDATED))
    return sections
end

-- Zones other than the one you stand in start closed, as on the Call Board.
-- A search opens everything so no match is hidden.
local function IsExpanded(section, tab, currentZone)
    if query ~= "" then return true end
    local saved = UI.state.contractSections[section.key]
    if saved ~= nil then return saved end
    return not section.zone or tab == "favorites" or section.zone == currentZone
end

-- What the logged-in character can do with a contract right now: "accept",
-- "claim", "abandon" or nil.
local function ActionFor(player, questId, now)
    local board = player and player.source.activities
    local quest = board and board.quests[questId]
    if not quest then return nil end
    local state = UI.ActivityState(player.source, questId)
    if state == STATE_ACCEPTED then return "abandon" end
    if quest.cadence == "daily" and board.dailyResetAt <= now
        or quest.cadence == "weekly" and board.weeklyResetAt <= now then
        return nil
    end
    if state == STATE_COMPLETE then return "claim" end
    if state == STATE_AVAILABLE and (quest.max == 0 or quest.done < quest.max) then
        if quest.accountWide then
            local claimed, holder = AccountStanding(player, questId, now)
            if claimed or holder then return nil end
        end
        return "accept"
    end
    return nil
end

local ACTION_LABELS = { accept = "acceptContract", claim = "claimContract", abandon = "abandonContract" }

local function RunAction(button)
    local questId, quest = button.questId, button.quest
    if button.action == "accept" then
        UI.AcceptContract(questId)
    elseif button.action == "abandon" then
        if IsShiftKeyDown() then
            UI.AbandonContract(questId)
        else
            UI.Dialog(Text("abandonContract"), Text("abandonPrompt", { title = quest.title }), {
                primary = Text("abandonContract"),
                onAccept = function() UI.AbandonContract(questId) end,
            })
        end
    elseif quest.cost then
        -- Claiming spends gold, so ask first, as the Call Board does.
        local cost = UI.FormatCopper(quest.cost, true)
        UI.Dialog(Text("claimContract"), Text("claimPayPrompt", { cost = cost, title = quest.title }), {
            primary = Text("claimContract"),
            onAccept = function() UI.ClaimContract(questId) end,
        })
    else
        UI.ClaimContract(questId)
    end
end

-------------------------------------------------------------------------------
-- Tooltips
-------------------------------------------------------------------------------

local function ActivityTip(row)
    local entry = row.entry
    if not entry then return end
    local quest = entry.quest
    -- An open details panel already shows everything; a tooltip would cover it.
    if row.expanded then return end
    UI.TipTitle(quest.title)
    if entry.missing then
        UI.TipLine(Text("status"), entry.status)
        UI.TipLine(Text("listNotOfferedHelp"), nil, MUTED)
        return
    end
    UI.TipLine(Text("kind"), KindText(quest))
    if quest.accountWide then UI.TipLine(Text("accountContractHelp"), nil, MUTED) end
    if quest.featured then UI.TipLine(Text("featuredActivity"), nil, GOLD) end
    if quest.description then UI.TipLine(quest.description, nil, MUTED) end
    if quest.objectives and not entry.objectives then UI.TipLine(quest.objectives) end
    for _, line in ipairs(entry.objectives or {}) do
        UI.TipLine(line.text, nil, line.done and MUTED or TEXT)
    end
    UI.TipLine(Text("status"), entry.status)
    if entry.expiresIn then UI.TipLine(Text("expiresIn"), UI.RemainingTime(entry.expiresIn)) end
    if quest.cost then UI.TipLine(Text("claimCost"), UI.FormatCopper(quest.cost, true)) end
    if quest.rewards then
        for _, reward in ipairs(REWARDS) do
            local amount = quest.rewards[reward.field]
            if amount and amount > 0 then
                UI.TipLine(Text(reward.long),
                    reward.field == "copper" and UI.FormatCopper(amount, true) or UI.FormatNumber(amount))
            end
        end
        local item = quest.rewards.item
        if item then UI.TipLine(ItemName(item), UI.FormatNumber(item.count or 1)) end
    end
    if quest.minLevel and quest.maxLevel and quest.maxLevel > 0 then
        UI.TipLine(Text("activityLevelRange"), quest.minLevel .. " - " .. quest.maxLevel)
    end
    if quest.payPct and quest.payPct < 100 then
        UI.TipLine(Text("outleveledPay"), quest.payPct .. "%")
    end
    if entry.rank == RANK_OUTDATED then
        UI.TipLine(Text("activityResetPassed"), nil, MUTED)
    elseif entry.rank == RANK_COST then
        UI.TipLine(Text("claimCostNotReady"), nil, MUTED)
    end
    if quest.category == FROSTVEIL then UI.TipLine(Text("frostveilExplanation"), nil, MUTED) end
    UI.TipLine(Text("questClickDetails"), nil, GOLD)
end

local stepNames = {}
-- The cache and every step of the weekly reward rail.
local function CacheTip(line)
    local character = line.character
    local board = character and character.source.activities
    if not board then return end
    local now = time()
    UI.TipTitle(Text("heroCacheTitle", { character = character.name }))
    UI.TipLine(Text("contractsToCache"),
        UI.FormatNumber(board.cacheProgress) .. " / " .. UI.FormatNumber(board.cacheRequired))
    UI.TipLine(Text("cachesOpened"), UI.FormatNumber(board.cachesOpened))
    UI.TipLine(Text("equippedItemLevel"),
        board.equippedItemLevel and tostring(board.equippedItemLevel) or Text("unknown"))
    UI.TipLine(Text("cacheExplanation"), nil, MUTED)
    if board.rail then
        local claims = WeeklyClaims(board, now)
        GameTooltip:AddLine(" ")
        UI.TipTitle(Text("weeklyRewardRail"))
        UI.TipLine(Text("contractsClaimedWeek"), UI.FormatNumber(claims))
        for _, step in ipairs(board.rail) do
            wipe(stepNames)
            for _, item in ipairs(step.items) do stepNames[#stepNames + 1] = ItemName(item) end
            UI.TipLine(Text("claimsCount", { count = step.count }), table.concat(stepNames, ", "),
                claims and claims >= step.count and REACHED or nil)
        end
        if board.weeklyResetAt <= now then
            UI.TipLine(Text("weeklyResetBoardRefresh"), nil, MUTED)
        elseif not claims then
            UI.TipLine(Text("weeklyClaimsUnreported"), nil, MUTED)
        end
    end
    GameTooltip:AddLine(" ")
    UI.TipLine(Text("boardSaved"), UI.FormatLastSeen(board.updatedAt), MUTED)
end

-- What one character has finished and still has in progress, for the
-- Overview tab. countReady/countActive are filled by the visitor below.
local countReady, countActive = 0, 0
local function CountQuest(_, _, state)
    if state == STATE_COMPLETE then countReady = countReady + 1
    else countActive = countActive + 1 end
end

-- Returns ready and active counts, or nil when they are unknown: no saved
-- board, or nothing left to count and a reset has passed since it was saved.
local function QuestCounts(character, now)
    local board = character.source.activities
    if not board then return end
    countReady, countActive = 0, 0
    UI.VisitQuestLog(character, now, CountQuest)
    if countReady + countActive == 0 and OutdatedText(board, now) then return end
    return countReady, countActive
end

local function ReadyText(ready, active)
    if not ready then return Text("unknown") end
    local parts = {}
    if ready > 0 then
        parts[1] = UI.GREEN .. Text("overviewReadyCount", { count = ready }) .. "|r"
    end
    if active > 0 then parts[#parts + 1] = Text("overviewActiveCount", { count = active }) end
    if #parts == 0 then return UI.DIM .. Text("overviewNoQuests") .. "|r" end
    return table.concat(parts, ", ")
end

-- The Overview row's tooltip: cache and rail, then the quests by name.
local tipQuests = {}
local function CollectTipQuest(_, quest, state)
    tipQuests[#tipQuests + 1] = { title = quest.title, state = state, cost = quest.cost }
end

local function ReadyFirst(left, right)
    if left.state ~= right.state then return left.state == STATE_COMPLETE end
    return left.title < right.title
end

local function OverviewTip(row)
    CacheTip(row)
    local character = row.character
    if not character or not character.source.activities then return end
    wipe(tipQuests)
    UI.VisitQuestLog(character, time(), CollectTipQuest)
    if #tipQuests == 0 then return end
    table.sort(tipQuests, ReadyFirst)
    GameTooltip:AddLine(" ")
    UI.TipTitle(Text("overviewQuests"))
    for _, quest in ipairs(tipQuests) do
        local status
        if quest.state ~= STATE_COMPLETE then
            status = Text("statusInProgress")
        elseif quest.cost then
            status = UI.AMBER .. Text("claimCosts", { cost = UI.FormatCopper(quest.cost) }) .. "|r"
        else
            status = UI.GREEN .. Text("readyToClaim") .. "|r"
        end
        UI.TipLine(quest.title, status)
    end
end

-- The game's own item tooltip for a reward rail item.
local function ItemTip(frame)
    local item = frame.item
    if not item then return end
    if type(GameTooltip.SetHyperlink) == "function" then
        GameTooltip:SetHyperlink("item:" .. item.id)
    end
    -- An item the client has not cached yet writes no lines; show its name.
    if GameTooltip:NumLines() == 0 then UI.TipTitle(ItemName(item)) end
end

-------------------------------------------------------------------------------
-- Page
-------------------------------------------------------------------------------

local function OneLineLabel(parent, x, y, width, size, color, height)
    local label = UI.Label(parent, "", x, y, width, size, color)
    label:SetHeight(height)
    UI.NoWrap(label)
    return label
end

-- A faint panel that groups related lines and follows the chosen theme.
local function AddShade(frame)
    frame.background = frame:CreateTexture(nil, "BACKGROUND")
    frame.background:SetTexture(UI.WHITE)
    frame.background:SetAllPoints(frame)
end

local function PaintShade(frame)
    local color = UI.STYLE.rowOdd
    frame.background:SetVertexColor(color[1], color[2], color[3], (color[4] or 1) * 0.65)
end

-------------------------------------------------------------------------------
-- Contract rows
-------------------------------------------------------------------------------

local ICON_AVAILABLE = "Interface\\GossipFrame\\AvailableQuestIcon" -- yellow !
local ICON_DAILY = "Interface\\GossipFrame\\DailyQuestIcon"         -- blue !
local ICON_ACTIVE = "Interface\\GossipFrame\\ActiveQuestIcon"       -- yellow ?
local ICON_DONE = "Interface\\RaidFrame\\ReadyCheck-Ready"

-- The quest log's difficulty colors, worked out for the shown character (who
-- need not be the one logged in). Contracts without a card level follow the
-- player's level, which is "yellow".
local function LevelColor(questLevel, level)
    if not questLevel then return "|cffffff00" end
    local difference = questLevel - level
    if difference >= 5 then return "|cffff3333" end
    if difference >= 3 then return "|cffff8040" end
    if difference >= -2 then return "|cffffff00" end
    local grey = 0
    if level > 59 then
        grey = level - 9
    elseif level > 39 then
        grey = level - math.floor(level / 5) - 1
    elseif level > 5 then
        grey = level - math.floor(level / 10) - 5
    end
    return questLevel > grey and "|cff40c040" or "|cff909090"
end

-- "[19-28] " in the difficulty color, or "" when the board sent no level.
local function LevelTag(quest, character)
    local text
    if quest.minLevel and quest.maxLevel and quest.maxLevel > 0 then
        text = quest.minLevel .. "-" .. quest.maxLevel
    elseif quest.level and quest.level > 0 then
        text = tostring(quest.level)
    else
        return ""
    end
    local level = character and character.source.level
    local color = level and LevelColor(quest.level and quest.level > 0 and quest.level, level) or TEXT_CODE
    return color .. "[" .. text .. "]|r "
end

local objectiveParts = {}
local function ObjectiveSummary(objectives)
    wipe(objectiveParts)
    for _, line in ipairs(objectives) do
        objectiveParts[#objectiveParts + 1] = line.done and UI.GREEN .. line.text .. "|r" or line.text
    end
    return table.concat(objectiveParts, "    ")
end

-- Fills the icon, title and second/third line of a row. Returns its height.
local function DecorateRow(row, entry)
    local quest, rank = entry.quest, entry.rank
    local icon, faded = ICON_AVAILABLE, false
    if rank == RANK_READY or rank == RANK_COST then
        icon = ICON_ACTIVE
    elseif rank == RANK_PROGRESS then
        icon, faded = ICON_ACTIVE, true
    elseif rank == RANK_DONE then
        icon = ICON_DONE
    elseif rank == RANK_OUTDATED then
        faded = true
    elseif quest.cadence == "daily" then
        icon = ICON_DAILY
    end
    row.icon:SetTexture(icon)
    row.icon:SetDesaturated(faded)
    row.icon:SetAlpha(entry.missing and 0.35 or 1)

    local title = entry.listState
        and LIST_COLORS[entry.listState] .. quest.title .. "|r" or quest.title
    row.title:SetText(LevelTag(quest, entry.character) .. title)

    local kind = KindText(quest)
    if quest.cadence and quest.cadence ~= "once" and quest.max > 0 then
        kind = kind .. "  " .. quest.done .. "/" .. quest.max
    end
    row.kind:SetText(kind)

    local objectives = rank == RANK_PROGRESS and entry.objectives
    if objectives and objectives[1] then
        row.objectives:SetText(ObjectiveSummary(objectives))
        row.objectives:Show()
        return ACTIVITY_HEIGHT + 14
    end
    row.objectives:Hide()
    return ACTIVITY_HEIGHT
end

-- Reward icons in the details panel, shaped like the Call Board's own slots.
local REWARD_SLOT, REWARD_GAP = 36, 8

-- "11.7k" style, so a large amount fits on top of its icon.
local function ShortAmount(value)
    if value < 1000 then return tostring(value) end
    return (string.gsub(string.format("%.1f", value / 1000), "%.0$", "")) .. "k"
end

-- Hovering a reward icon names it, gives the exact amount and explains it.
local function RewardTip(slot)
    local reward = slot.reward
    if slot.item then
        ItemTip(slot)
    elseif reward then
        UI.TipTitle(UI.FormatNumber(slot.amount) .. " " .. Text(reward.long))
        UI.TipLine(Text(reward.help), nil, MUTED)
    else
        return
    end
    UI.TipLine(Text("rewardPaidOnClaim"), nil, MUTED)
end

local function NewRewardSlot(frame)
    local slot = CreateFrame("Frame", nil, frame)
    slot:SetSize(REWARD_SLOT, REWARD_SLOT)
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetAllPoints(slot)
    local border = slot:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    border:SetSize(60, 60)
    border:SetPoint("CENTER", slot, "CENTER", 0, -1)
    slot.count = slot:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    slot.count:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
    UI.TipProvider(slot, RewardTip)
    return slot
end

-- The one open contract: description, objectives, rewards and facts.
local function NewDetailPanel(body)
    local frame = CreateFrame("Frame", nil, body)
    AddShade(frame)
    frame:Hide()
    local function Block(color)
        return UI.Label(frame, "", 10, 0, 300, 11, color)
    end
    local description = Block(MUTED)
    local objectivesTitle, objectives = Block(GOLD), Block(TEXT)
    local rewardsTitle, rewardText = Block(GOLD), Block(TEXT)
    local facts = Block(MUTED)
    local slots, lines = {}, {}

    -- Lays the reward icons out from the given height, wrapping on narrow
    -- windows. Gold follows as coin text. Returns the height below them.
    local function PlaceRewards(rewards, offset, width)
        local x, used = 10, 0
        local function Add(reward, item, amount)
            used = used + 1
            local slot = slots[used]
            if not slot then
                slot = NewRewardSlot(frame)
                slots[used] = slot
            end
            if x > 10 and x + REWARD_SLOT > width - 10 then
                x, offset = 10, offset + REWARD_SLOT + REWARD_GAP
            end
            slot.reward, slot.item, slot.amount, slot.offset = reward, item, amount, offset
            slot.icon:SetTexture(item and (item.icon or UNKNOWN_ICON) or "Interface\\Icons\\" .. reward.icon)
            slot.count:SetText((not item or amount > 1) and ShortAmount(amount) or "")
            slot:ClearAllPoints()
            slot:SetPoint("TOPLEFT", x, -offset)
            slot:Show()
            UI.RefreshTip(slot)
            x = x + REWARD_SLOT + REWARD_GAP
        end

        local gold
        if rewards then
            for _, reward in ipairs(REWARDS) do
                local amount = rewards[reward.field]
                if amount and amount > 0 then
                    if reward.field == "copper" then
                        gold = UI.FormatCopper(amount, true)
                    else
                        Add(reward, nil, amount)
                    end
                end
            end
            if rewards.item then Add(nil, rewards.item, rewards.item.count or 1) end
        end
        for index = used + 1, #slots do
            slots[index]:Hide()
            slots[index].reward, slots[index].item = nil, nil
        end

        local text = gold
        if not rewards then
            text = Text("rewardsUnknown")
        elseif used == 0 and not gold then
            text = Text("noCurrencyRewards")
        end
        if not text then
            rewardText:Hide()
            return offset + REWARD_SLOT + 10
        end
        rewardText:ClearAllPoints()
        -- Gold sits beside the icons, centered on their height.
        rewardText:SetPoint("TOPLEFT", x, -(offset + (used > 0 and (REWARD_SLOT - 12) / 2 or 0)))
        rewardText:SetWidth(math.max(1, width - x - 10))
        rewardText:SetText(text)
        rewardText:Show()
        return offset + (used > 0 and REWARD_SLOT or 14) + 10
    end

    local function Render(entry, x, y, width)
        local quest = entry.quest
        local offset = 8
        local function Place(label, text, gap)
            if not text or text == "" then
                label:Hide()
                return
            end
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", 10, -offset)
            label:SetWidth(math.max(1, width - 20))
            label:SetText(text)
            label:Show()
            offset = offset + math.max(14, label:GetStringHeight()) + gap
        end

        Place(description, quest.description, 8)
        local objectiveText = quest.objectives
        if entry.objectives and entry.objectives[1] then
            wipe(lines)
            for _, line in ipairs(entry.objectives) do
                lines[#lines + 1] = line.done and UI.GREEN .. line.text .. "|r" or line.text
            end
            objectiveText = table.concat(lines, "\n")
        end
        local hasObjectives = objectiveText and objectiveText ~= ""
        Place(objectivesTitle, hasObjectives and Text("questObjectives"), 2)
        Place(objectives, objectiveText, 8)
        Place(rewardsTitle, Text("questRewards"), 4)
        offset = PlaceRewards(quest.rewards, offset, width)

        wipe(lines)
        local function Fact(label, value)
            lines[#lines + 1] = label .. ": " .. value
        end
        if quest.payPct and quest.payPct < 100 then Fact(Text("outleveledPay"), quest.payPct .. "%") end
        if quest.cost then Fact(Text("claimCost"), UI.FormatCopper(quest.cost, true)) end
        if quest.accountWide then lines[#lines + 1] = Text("accountContractHelp") end
        if quest.featured then lines[#lines + 1] = Text("featuredActivity") end
        if quest.category == FROSTVEIL then lines[#lines + 1] = Text("frostveilExplanation") end
        Place(facts, table.concat(lines, "\n"), 8)

        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", x, -y)
        frame:SetSize(width, offset)
        frame.scrollTop = y
        PaintShade(frame)
        frame:Show()
        return offset
    end

    return { frame = frame, slots = slots, Render = Render }
end

-------------------------------------------------------------------------------
-- Cache and weekly rail strip
-------------------------------------------------------------------------------

local STRIP_HEIGHT = 46
local REWARD_SIZE = 26

local function NewCacheStrip(body)
    local frame = CreateFrame("Frame", nil, body)
    frame:SetHeight(STRIP_HEIGHT)
    AddShade(frame)
    local value = OneLineLabel(frame, 10, 8, 150, 12, TEXT, 14)
    local track = UI.Progress(frame, 10, 29, 140)
    local rail = OneLineLabel(frame, 180, 15, 200, 12, TEXT, 16)
    local nextLabel = OneLineLabel(frame, 0, 15, 150, 11, MUTED, 16)
    nextLabel:SetJustifyH("RIGHT")
    local items = {}
    UI.TipProvider(frame, CacheTip)

    local function NewItem()
        local item = CreateFrame("Frame", nil, frame)
        item:SetSize(REWARD_SIZE, REWARD_SIZE)
        item.icon = item:CreateTexture(nil, "ARTWORK")
        item.icon:SetAllPoints(item)
        item.offset = (STRIP_HEIGHT - REWARD_SIZE) / 2
        UI.TipProvider(item, ItemTip)
        return item
    end

    -- Returns where the content below the strip starts.
    local function Render(character, width, y, now)
        local board = character and character.source.activities
        frame.character = board and character or nil
        if not board then
            frame:Hide()
            return y
        end
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", 0, -y)
        frame:SetWidth(width)
        frame.scrollTop = y
        PaintShade(frame)
        value:SetText(Text("contractProgress", {
            done = UI.FormatNumber(board.cacheProgress), total = UI.FormatNumber(board.cacheRequired),
        }))
        UI.SetProgress(track, board.cacheProgress, board.cacheRequired)
        rail:SetText(RailText(board, now))

        local nextStep, count = NextRailStep(board, now), 0
        if nextStep then
            count = #nextStep.items
            local first = width - 10 - count * (REWARD_SIZE + 4) + 4
            for index, reward in ipairs(nextStep.items) do
                local item = items[index]
                if not item then
                    item = NewItem()
                    items[index] = item
                end
                item.item = reward
                item.icon:SetTexture(reward.icon or UNKNOWN_ICON)
                item:ClearAllPoints()
                item:SetPoint("TOPLEFT", first + (index - 1) * (REWARD_SIZE + 4), -item.offset)
                item:Show()
                UI.RefreshTip(item)
            end
            nextLabel:ClearAllPoints()
            nextLabel:SetPoint("TOPLEFT", first - 158, -15)
            nextLabel:SetText(Text("railNextAt", { count = nextStep.count }))
            nextLabel:Show()
        else
            nextLabel:Hide()
        end
        for index = count + 1, #items do
            items[index]:Hide()
            items[index].item = nil
        end
        frame:Show()
        UI.RefreshTip(frame)
        return y + STRIP_HEIGHT + 10
    end

    return { frame = frame, items = items, Render = Render }
end

-- Keep actions recognizable without giving every button a full-strength border.
local function PaintSecondary(button)
    local border = UI.BUTTON_BORDER
    button:SetBackdropColor(unpack(UI.BUTTON_BG))
    button:SetBackdropBorderColor(border[1], border[2], border[3], (border[4] or 1) * 0.4)
    UI.Paint(button.text, UI.STYLE.buttonText)
end

-- An underline makes the selected tab recognizable even without relying on color.
local function PaintTab(button, selected)
    if not button.selectionLine then
        button.selectionLine = button:CreateTexture(nil, "ARTWORK")
        button.selectionLine:SetTexture(UI.WHITE)
        button.selectionLine:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 3, 2)
        button.selectionLine:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 2)
        button.selectionLine:SetHeight(2)
    end
    PaintSecondary(button)
    if selected then
        button:SetBackdropColor(unpack(UI.STYLE.tabActiveBg))
        button:SetBackdropBorderColor(unpack(UI.STYLE.selectedBorder))
        UI.Paint(button.text, UI.STYLE.tabActiveText)
        button.selectionLine:SetVertexColor(unpack(UI.STYLE.selectedBorder))
        button.selectionLine:Show()
    else
        button.selectionLine:Hide()
    end
end

-- A separate scroll view keeps the character's activity controls intact while
-- comparing the latest saved boards for all visible accounts.
local function NewOverview(page, x)
    local scroll, body = UI.Scroll(page, "AshoholicActivitiesOverviewScroll", x, TOP,
        UI.CONTENT_WIDTH - x, 400)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", UI.ScrollBy)
    scroll:Hide()

    local title = OneLineLabel(body, 0, 0, 300, 15, GOLD, 24)
    title:SetText(Text("activitiesOverviewTitle"))
    local headers, rows, accounts = {}, {}, {}
    for index, key in ipairs({ "columnCharacter", "activitiesOverviewCache",
        "activitiesOverviewWeekly", "activitiesOverviewReady", "activitiesOverviewSeen" }) do
        headers[index] = OneLineLabel(body, 0, 0, 100, 11, MUTED, 16)
        headers[index]:SetText(Text(key))
    end
    -- One column sorts at a time. Clicking cycles highest, lowest, original.
    local sortColumn, sortOrder
    local sortButtons = {}
    for _, info in ipairs({
        { column = 3, label = "activitiesOverviewWeekly", tip = "activitiesOverviewSortTip" },
        { column = 4, label = "activitiesOverviewReady", tip = "activitiesOverviewReadySortTip" },
    }) do
        local column, header = info.column, headers[info.column]
        local button = CreateFrame("Button", nil, body)
        button:SetAllPoints(header)
        button.text, button.column, button.label = header, column, info.label
        button:SetScript("OnClick", function()
            if sortColumn ~= column then sortColumn, sortOrder = column, "descending"
            elseif sortOrder == "descending" then sortOrder = "ascending"
            else sortColumn, sortOrder = nil, nil end
            page.Refresh()
        end)
        UI.Tip(button, Text("sortColumn"), Text(info.tip))
        button:HookScript("OnEnter", function(self)
            self.hovered = true
            UI.Paint(header, GOLD)
        end)
        button:HookScript("OnLeave", function(self)
            self.hovered = false
            UI.Paint(header, sortColumn == column and GOLD or MUTED)
        end)
        button:HookScript("OnHide", function(self) self.hovered = false end)
        sortButtons[#sortButtons + 1] = button
    end
    local empty = OneLineLabel(body, 0, 0, 300, 12, MUTED, 16)

    local function ClipRows()
        local top = scroll:GetVerticalScroll()
        for _, button in ipairs(sortButtons) do
            UI.ClipScrollMouse(button, 34, 16, top, top + scroll:GetHeight())
        end
        for _, row in ipairs(rows) do
            if row:IsShown() then
                UI.ClipScrollMouse(row, row.scrollTop, row:GetHeight(), top, top + scroll:GetHeight())
                for _, item in ipairs(row.items) do
                    if item:IsShown() then
                        UI.ClipScrollMouse(item, row.scrollTop + item.offset, item:GetHeight(),
                            top, top + scroll:GetHeight())
                    end
                end
            end
        end
    end
    scroll:HookScript("OnVerticalScroll", ClipRows)

    local function PlaceColumns(labels, width, y)
        local starts = { 0, 0.22, 0.35, 0.49, 0.70, 1 }
        for index, label in ipairs(labels) do
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", width * starts[index] + 8, -y)
            label:SetWidth(math.max(1, width * (starts[index + 1] - starts[index]) - 12))
        end
    end

    local function KnownClaims(character, now)
        local board = character.source.activities
        if board and board.rail and #board.rail > 0 then return WeeklyClaims(board, now) end
    end

    -- The number a row sorts by in the chosen column, or nil when unknown.
    local function SortValue(character, now)
        if sortColumn == 3 then return KnownClaims(character, now) end
        local ready, active = QuestCounts(character, now)
        -- Finished quests decide first; quests in progress break ties.
        if ready then return ready * 1000 + active end
    end

    -- Sort a copy: the roster and its normal order must not be changed.
    local function OrderedCharacters(account, now)
        if not sortOrder then return account.characters end
        local sorted, result = {}, {}
        for index, character in ipairs(account.characters) do
            sorted[index] = { character = character, value = SortValue(character, now), index = index }
        end
        table.sort(sorted, function(left, right)
            if left.value == nil then return right.value == nil and left.index < right.index end
            if right.value == nil then return true end
            if left.value == right.value then return left.index < right.index end
            if sortOrder == "ascending" then return left.value < right.value end
            return left.value > right.value
        end)
        for index, entry in ipairs(sorted) do result[index] = entry.character end
        return result
    end

    local function Render(width, viewport, now)
        scroll:SetSize(width, viewport)
        body:SetWidth(width)
        title:SetWidth(width)
        PlaceColumns(headers, width, 34)
        for _, button in ipairs(sortButtons) do
            local active = sortColumn == button.column
            button.text:SetText(Text(button.label)
                .. (not active and " ^/v" or sortOrder == "descending" and " v" or " ^"))
            UI.Paint(button.text, (active or button.hovered) and GOLD or MUTED)
            UI.RefreshTip(button)
        end
        local y, rowCount, accountCount = 58, 0, 0
        for _, account in ipairs(UI.model.accounts) do
            if account.visible then
                accountCount = accountCount + 1
                local label = accounts[accountCount]
                if not label then
                    label = OneLineLabel(body, 0, 0, width, 12, GOLD, 16)
                    accounts[accountCount] = label
                end
                label:ClearAllPoints()
                label:SetPoint("TOPLEFT", 0, -y)
                label:SetWidth(width)
                label:SetText(account.name)
                UI.Paint(label, account.color or GOLD)
                label:Show()
                y = y + 22
                for _, character in ipairs(OrderedCharacters(account, now)) do
                    rowCount = rowCount + 1
                    local rowHeight = math.max(30, UI.state.classIcons and UI.state.classIconSize + 12 or 0)
                    local row = rows[rowCount]
                    if not row then
                        row = CreateFrame("Frame", nil, body)
                        row.background = row:CreateTexture(nil, "BACKGROUND")
                        row.background:SetTexture(UI.WHITE)
                        row.background:SetAllPoints(row)
                        row.columns = {}
                        for index = 1, 5 do
                            row.columns[index] = OneLineLabel(row, 0, 0, 100, 11, TEXT, 16)
                        end
                        row.nextLabel = OneLineLabel(row, 8, 0, width - 8, 11, MUTED, 16)
                        row.items = {}
                        UI.TipProvider(row, OverviewTip)
                        rows[rowCount] = row
                    end
                    row.character, row.scrollTop = character, y
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", 0, -y)
                    local color = UI.STYLE.rowOdd
                    row.background:SetVertexColor(color[1], color[2], color[3], (color[4] or 1) * 0.65)
                    PlaceColumns(row.columns, width, (rowHeight - 16) / 2)
                    local board = character.source.activities
                    local claims = KnownClaims(character, now)
                    local weekly = claims
                        and UI.FormatNumber(claims) .. " / " .. UI.FormatNumber(board.rail[#board.rail].count)
                        or Text("unknown")
                    local seen = board and UI.FormatLastSeen(board.updatedAt) or Text("unknown")
                    if board and board.weeklyResetAt <= now then
                        seen = seen .. " - " .. Text("beforeWeeklyReset")
                    end
                    row.columns[1]:SetText(UI.ClassName(character))
                    row.columns[2]:SetText(board and
                        (UI.FormatNumber(board.cacheProgress) .. " / " .. UI.FormatNumber(board.cacheRequired))
                        or Text("unknown"))
                    row.columns[3]:SetText(weekly)
                    row.columns[4]:SetText(ReadyText(QuestCounts(character, now)))
                    row.columns[5]:SetText(seen)

                    local nextStep = board and NextRailStep(board, now)
                    local itemCount = 0
                    if nextStep then
                        row.nextLabel:ClearAllPoints()
                        row.nextLabel:SetPoint("TOPLEFT", 8, -rowHeight)
                        row.nextLabel:SetWidth(math.max(1, width - 8))
                        row.nextLabel:SetText(Text("railNextAt", { count = nextStep.count }))
                        row.nextLabel:Show()
                        rowHeight = rowHeight + 18
                        local itemX = 8
                        for index, reward in ipairs(nextStep.items) do
                            itemCount = index
                            local item = row.items[index]
                            if not item then
                                item = CreateFrame("Frame", nil, row)
                                item:SetHeight(26)
                                item.icon = item:CreateTexture(nil, "ARTWORK")
                                item.icon:SetSize(22, 22)
                                item.icon:SetPoint("LEFT", 0, 0)
                                item.name = OneLineLabel(item, 28, 5, 100, 11, TEXT, 16)
                                UI.TipProvider(item, ItemTip)
                                row.items[index] = item
                            end
                            item.item = reward
                            item.icon:SetTexture(reward.icon or UNKNOWN_ICON)
                            item.name:SetText(ItemName(reward))
                            item.name:SetWidth(0)
                            local itemWidth = math.min(math.max(1, width - 8),
                                math.ceil(item.name:GetStringWidth()) + 38)
                            item.name:SetWidth(math.max(1, itemWidth - 28))
                            if itemX > 8 and itemX + itemWidth > width then
                                itemX, rowHeight = 8, rowHeight + 26
                            end
                            item:ClearAllPoints()
                            item:SetPoint("TOPLEFT", itemX, -rowHeight)
                            item:SetWidth(itemWidth)
                            item.offset = rowHeight
                            item:Show()
                            UI.RefreshTip(item)
                            itemX = itemX + itemWidth
                        end
                        if itemCount > 0 then rowHeight = rowHeight + 26 end
                    else
                        row.nextLabel:Hide()
                    end
                    for index = itemCount + 1, #row.items do row.items[index]:Hide() end
                    rowHeight = rowHeight + 4
                    row:SetSize(width, rowHeight)
                    row:Show()
                    UI.RefreshTip(row)
                    y = y + rowHeight + 6
                end
                y = y + 8
            end
        end
        for index = rowCount + 1, #rows do rows[index]:Hide() end
        for index = accountCount + 1, #accounts do accounts[index]:Hide() end
        empty:ClearAllPoints()
        empty:SetPoint("TOPLEFT", 0, -y)
        empty:SetWidth(width)
        empty:SetText(Text(accountCount == 0 and "noVisibleAccountsFilter" or "trialNoCharacters"))
        UI.SetVisible(empty, rowCount == 0)
        if rowCount == 0 then y = y + 22 end
        body:SetHeight(math.max(viewport, y))
        UI.ClampScroll(scroll, y, viewport)
        ClipRows()
    end
    return scroll, Render
end

-- The text describing how an "Accept all" or "Accept list" run is going.
local function AcceptRunText(report)
    if not report.done then
        return Text("listAccepting", { done = report.accepted + report.skipped, total = report.total })
    end
    local text = Text("listAccepted", { accepted = report.accepted, total = report.total })
    if report.skipped > 0 then text = text .. " " .. Text("listSkipped", { count = report.skipped }) end
    if report.stopped then
        text = text .. " " .. UI.AMBER
            .. Text(STOP_TEXTS[report.stopped] or "listStoppedNoReply") .. "|r"
    end
    return text
end

-- The "Accept all" / "Claim all" button at the right end of a section heading.
local function NewSectionActions(page)
    local actions = {}
    local run -- the latest "Accept all": who started it, where, and how it went

    local function Start(ids, owner, tab)
        local previous = run
        local current = { owner = owner, tab = tab, report = { total = #ids, accepted = 0, skipped = 0 } }
        run = current
        if UI.AcceptContracts(ids, function(report)
            current.report = report
            if page:IsShown() then page.Refresh() end
        end) then
            page.Refresh()
        else
            run = previous
        end
    end

    local function Click(button)
        if button.claimCount then
            UI.ClaimContract(0)
            return
        end
        -- Copy now: the page reuses the button's list on its next redraw.
        local ids, owner, tab = {}, button.owner, button.tab
        for index, questId in ipairs(button.ids) do ids[index] = questId end
        if #ids <= BULK_CONFIRM_ABOVE then
            Start(ids, owner, tab)
        else
            UI.Dialog(Text("acceptAllTitle"), Text("acceptAllPrompt", { count = #ids }), {
                primary = Text("acceptContract"),
                onAccept = function() Start(ids, owner, tab) end,
            })
        end
    end

    local function Tip(button)
        if button.claimCount then
            UI.TipTitle(Text("claimAllContracts", { count = button.claimCount }))
            UI.TipLine(Text("claimAllHelp"), nil, MUTED)
        else
            UI.TipTitle(Text("acceptAllContracts", { count = #button.ids }))
            UI.TipLine(Text("acceptAllHelp"), nil, MUTED)
        end
    end

    -- Shows or hides the heading's button. `player` is nil unless the
    -- logged-in character is the one on screen; `claimable` counts all its
    -- free finished quests. Returns whether a button is shown.
    function actions.Update(header, section, player, claimable, owner, tab, now)
        local button = header.action
        local claimCount = section.key == "ready" and claimable > 0 and claimable or nil
        local ids = button and button.ids or {}
        wipe(ids)
        -- Every heading of offered quests, except Open World, which only
        -- holds the zones (each zone has its own button).
        local group = not section.isGroup and (string.match(section.key, "^category:")
            or string.match(section.key, "^cadence:") or string.match(section.key, "^zone:"))
        -- Only one run at a time, so the buttons wait for it to finish.
        if group and player and not (run and not run.report.done) then
            for _, entry in ipairs(section.entries) do
                if ActionFor(player, entry.questId, now) == "accept" then ids[#ids + 1] = entry.questId end
            end
        end
        -- One quest already has its own Accept button on the row.
        if not claimCount and #ids < 2 then
            if button then button:Hide() end
            return false
        end
        if not button then
            button = UI.Button(header, "", 0, 0, BULK_WIDTH, HEADER_HEIGHT - 4, Click)
            button:ClearAllPoints()
            button:SetPoint("TOPRIGHT", header, "TOPRIGHT", -2, -2)
            UI.TipProvider(button, Tip)
            header.action = button
        end
        button.ids, button.claimCount, button.owner, button.tab = ids, claimCount, owner, tab
        button.text:SetText(claimCount and Text("claimAllContracts", { count = claimCount })
            or Text("acceptAllContracts", { count = #ids }))
        PaintSecondary(button)
        button:Show()
        UI.RefreshTip(button)
        return true
    end

    -- The latest run's progress or result, while its page is still on screen.
    function actions.Status(owner, tab)
        if run and run.owner == owner and run.tab == tab then return AcceptRunText(run.report) end
    end

    return actions
end

-- The Lists tab's controls above its rows: list picker, actions for the chosen
-- list, the latest "Accept list" result and an availability summary.
local function NewListPanel(page, body)
    local listButtons = {}
    local listIds = {}    -- what "Accept list" will ask for
    local listRun         -- progress of the latest "Accept list"
    local function Refresh() page.Refresh() end

    local newList = UI.Button(body, Text("newList"), 0, 0, 110, TAB_HEIGHT, function()
        Lists.NewDialog(Refresh)
    end)
    local acceptList = UI.Button(body, "", 0, 0, 160, TAB_HEIGHT, function()
        local saved = Lists.Selected()
        if not saved or #listIds == 0 or (listRun and not listRun.report.done) then return end
        local run = { list = saved, report = { total = #listIds, accepted = 0, skipped = 0 } }
        local previous = listRun
        listRun = run
        if UI.AcceptContracts(listIds, function(report)
            run.report = report
            if page:IsShown() then page.Refresh() end
        end) then
            page.Refresh()
        else
            listRun = previous
        end
    end)
    local renameList = UI.Button(body, Text("rename"), 0, 0, 90, TAB_HEIGHT, function()
        local saved = Lists.Selected()
        if saved then Lists.RenameDialog(saved, Refresh) end
    end)
    local deleteList = UI.Button(body, Text("delete"), 0, 0, 90, TAB_HEIGHT, function()
        local saved, index = Lists.Selected()
        if saved then Lists.DeleteDialog(index, Refresh) end
    end)
    local runLabel = UI.Label(body, "", 0, 0, 400, 11, TEXT)
    local summaryLabel = UI.Label(body, "", 0, 0, 400, 11, MUTED)

    local function SummaryText(entries, subject)
        if #entries == 0 then return "" end
        local totals, parts = {}, {}
        for _, entry in ipairs(entries) do
            totals[entry.listState] = (totals[entry.listState] or 0) + 1
        end
        for _, state in ipairs(LIST_STATES) do
            if totals[state.key] then
                parts[#parts + 1] = state.color .. Text(state.summary, { count = totals[state.key] }) .. "|r"
            end
        end
        local text = table.concat(parts, "  -  ")
        return subject and subject.name .. ": " .. text or text
    end

    local function Place(button, x, y)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", x, -y)
        button.scrollTop = y
        button:Show()
    end

    -- Draws the panel from `y` down, or hides it when another tab is chosen.
    -- Returns the next free position, the shown list and its rows' section.
    local function Render(shown, subject, canAct, width, y, now)
        local saved, savedIndex
        if shown then saved, savedIndex = Lists.Selected() end
        local entries = saved and ListEntries(saved, subject, now) or {}
        local rows, sections = {}, {}
        wipe(listIds)
        for _, entry in ipairs(entries) do
            if canAct and entry.listState == "accept" then listIds[#listIds + 1] = entry.questId end
            if Matches(entry.quest) then rows[#rows + 1] = entry end
        end
        if #rows > 0 then sections[1] = { key = "list", entries = rows, noHeader = true } end

        local count = 0
        if shown then
            local x = 0
            local function Fit(buttonWidth)
                if x > 0 and x + buttonWidth > width then x, y = 0, y + TAB_HEIGHT + 4 end
            end
            for index, list in ipairs(Lists.All()) do
                count = index
                local button = listButtons[index]
                if not button then
                    button = UI.Button(body, "", 0, 0, 80, TAB_HEIGHT, function(self)
                        UI.state.selectedContractList = self.index
                        UI.SaveSettings()
                        page.Refresh()
                    end)
                    listButtons[index] = button
                end
                button.index = index
                button.text:SetText(list.name .. " (" .. #list.quests .. ")")
                button.text:SetWidth(0)
                local buttonWidth = math.ceil(button.text:GetStringWidth()) + 20
                button.text:SetWidth(buttonWidth - 18)
                Fit(buttonWidth)
                button:SetWidth(buttonWidth)
                PaintTab(button, index == savedIndex)
                Place(button, x, y)
                x = x + buttonWidth + 4
            end
            Fit(110)
            PaintSecondary(newList)
            Place(newList, x, y)
            y = y + TAB_HEIGHT + 14
        else
            newList:Hide()
        end
        for index = count + 1, #listButtons do listButtons[index]:Hide() end

        if saved then
            local x = 0
            PaintSecondary(renameList)
            PaintSecondary(deleteList)
            if canAct then
                PaintSecondary(acceptList)
                acceptList.text:SetText(Text("acceptList", { count = #listIds }))
                acceptList:SetAlpha(#listIds > 0 and 1 or 0.5)
                Place(acceptList, 0, y)
                x = 164
            else
                acceptList:Hide()
            end
            Place(renameList, x, y)
            Place(deleteList, x + 94, y)
            y = y + TAB_HEIGHT + 8
        else
            acceptList:Hide()
            renameList:Hide()
            deleteList:Hide()
        end

        local function Line(label, text)
            if text == "" then
                label:Hide()
                return
            end
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", 0, -y)
            label:SetWidth(width)
            label:SetText(text)
            label:Show()
            y = y + math.max(14, label:GetStringHeight()) + 6
        end
        Line(runLabel, saved and listRun and listRun.list == saved and AcceptRunText(listRun.report) or "")
        Line(summaryLabel, SummaryText(entries, subject))
        return y, saved, sections
    end

    return {
        Render = Render,
        buttons = listButtons,
        actions = { newList, acceptList, renameList, deleteList },
    }
end

local function BuildActivities(parent)
    local page = UI.Page(parent, Text("activitiesPageTitle"), Text("activitiesPageSubtitle"))
    local detailX = LIST_WIDTH + LIST_GAP

    local toggle = UI.Button(page, Text("showAvailableContracts"), 0, 0, TOGGLE_WIDTH, 24, function()
        UI.state.showAvailableContracts = not UI.state.showAvailableContracts
        UI.SaveSettings()
        page.Refresh()
    end)
    UI.AddCheckbox(toggle)

    local search = UI.EditBox(page, nil, 0, 0, SEARCH_WIDTH, 24)
    activitySearchBox, activityPage = search, page
    search:SetText("")
    local searchHint = UI.Label(search, Text("searchContractsHint"), 8, 7, SEARCH_WIDTH - 16, 10, MUTED)

    local listScroll, listBody = UI.Scroll(page, "AshoholicActivityCharacterList", 0, TOP, LIST_WIDTH, 400)
    listScroll:EnableMouseWheel(true)
    listScroll:SetScript("OnMouseWheel", UI.ScrollBy)
    local scroll, body = UI.Scroll(page, "AshoholicActivityScroll", detailX, TOP,
        UI.CONTENT_WIDTH - detailX, 400)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        Lists.CloseMenu()
        UI.ScrollBy(self, delta)
    end)
    local overviewScroll, RenderOverview = NewOverview(page, detailX)

    local footer = UI.Label(page, "", 0, 0, UI.CONTENT_WIDTH, 10, MUTED)

    local title = UI.Label(body, "", 0, 0, 300, 15, GOLD)
    title:SetHeight(24)
    UI.NoWrap(title)
    local age = OneLineLabel(body, 0, 4, 200, 11, MUTED, 14)
    age:SetJustifyH("RIGHT")
    local note = UI.Label(body, "", 0, 30, 400, 11, MUTED)
    local empty = UI.Label(body, "", 0, 0, 400, 12, MUTED)
    local sectionActions = NewSectionActions(page)

    search:SetScript("OnTextChanged", function(self)
        query = addon.Locale.Lower(self:GetText():match("^%s*(.-)%s*$"))
        UI.SetVisible(searchHint, self:GetText() == "")
        scroll:SetVerticalScroll(0)
        page.Refresh()
    end)
    search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)

    local headers, tabButtons = {}, {}

    local cacheStrip = NewCacheStrip(body)
    local detailPanel = NewDetailPanel(body)
    local expandedKey -- the one contract whose details are open

    -- Expand all / Collapse all act on the sections now on screen.
    local shownSections = {}
    local function SetAll(expanded)
        for _, section in ipairs(shownSections) do
            UI.state.contractSections[section.key] = expanded
        end
        UI.SaveSettings()
        page.Refresh()
    end
    local expandAll = UI.Button(body, Text("expandAll"), 0, 0, 110, TAB_HEIGHT, function() SetAll(true) end)
    local collapseAll = UI.Button(body, Text("collapseAll"), 0, 0, 110, TAB_HEIGHT, function() SetAll(false) end)
    local sortButton = UI.Button(body, "", 0, 0, 180, TAB_HEIGHT, function()
        UI.state.contractSort = NEXT_SORT[UI.state.contractSort]
        UI.SaveSettings()
        page.Refresh()
    end)

    local listRows, accountLabels, activityRows = {}, {}, {}
    local selectedAccountId, selectedKey
    local listPanel = NewListPanel(page, body)
    local function Refresh() page.Refresh() end

    -- Scroll frames hide rows outside the view but still give them the mouse.
    local function Clip(scrollFrame, widget)
        if widget:IsShown() then
            local top = scrollFrame:GetVerticalScroll()
            UI.ClipScrollMouse(widget, widget.scrollTop, widget:GetHeight(), top, top + scrollFrame:GetHeight())
        end
    end
    local function ClipList()
        for _, row in ipairs(listRows) do Clip(listScroll, row) end
    end
    local function ClipDetails()
        for _, row in ipairs(activityRows) do
            Clip(scroll, row)
            -- A row's buttons have their own mouse areas.
            for _, button in ipairs({ row.star, row.list, row.travel, row.action }) do
                if button:IsShown() then
                    button.scrollTop = row.scrollTop + button.offset
                    Clip(scroll, button)
                end
            end
        end
        for _, widget in ipairs({ expandAll, collapseAll, sortButton }) do Clip(scroll, widget) end
        for _, widget in ipairs(listPanel.actions) do Clip(scroll, widget) end
        for _, button in ipairs(listPanel.buttons) do Clip(scroll, button) end
        for _, button in ipairs(tabButtons) do Clip(scroll, button) end
        for _, header in ipairs(headers) do
            Clip(scroll, header)
            if header.action and header.action:IsShown() then
                header.action.scrollTop = header.scrollTop + 2
                Clip(scroll, header.action)
            end
        end
        for _, slot in ipairs(detailPanel.slots) do
            slot.scrollTop = (detailPanel.frame.scrollTop or 0) + slot.offset
            Clip(scroll, slot)
        end
        Clip(scroll, cacheStrip.frame)
        for _, item in ipairs(cacheStrip.items) do
            item.scrollTop = (cacheStrip.frame.scrollTop or 0) + item.offset
            Clip(scroll, item)
        end
    end
    listScroll:HookScript("OnVerticalScroll", ClipList)
    scroll:HookScript("OnVerticalScroll", ClipDetails)

    local function NewListRow()
        local row = UI.Button(listBody, "", 0, 0, LIST_WIDTH - UI.SCROLLBAR_WIDTH, 30, function(self)
            selectedAccountId, selectedKey = self.accountId, self.key
            scroll:SetVerticalScroll(0)
            page.Refresh()
        end)
        row.text:SetWidth(LIST_WIDTH - UI.SCROLLBAR_WIDTH - STATUS_WIDTH - 18)
        row.status = OneLineLabel(row, 0, 0, STATUS_WIDTH, 10, MUTED, 12)
        row.status:ClearAllPoints()
        row.status:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.status:SetJustifyH("RIGHT")
        return row
    end

    local function NewActivityRow()
        -- Clicking the row (not one of its buttons) opens its details.
        local row = CreateFrame("Button", nil, body)
        row:SetHeight(ACTIVITY_HEIGHT)
        AddShade(row)
        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetTexture(UI.WHITE)
        highlight:SetAllPoints(row)
        highlight:SetVertexColor(1, 1, 1, 0.05)
        row:SetScript("OnClick", function(self)
            if not self.entry or self.entry.missing then return end
            Lists.CloseMenu()
            if expandedKey == self.detailKey then
                expandedKey = nil
            else
                expandedKey = self.detailKey
            end
            page.Refresh()
        end)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("TOPLEFT", 50, -12)

        local star = CreateFrame("Button", nil, row)
        star:SetSize(16, 16)
        star:SetPoint("TOPLEFT", 6, -12)
        star.icon = star:CreateTexture(nil, "ARTWORK")
        star.icon:SetAllPoints(star)
        star.icon:SetTexture(STAR)
        star.offset = 12
        star:SetScript("OnClick", function(self)
            UI.state.favoriteContracts[self.questId] = not UI.state.favoriteContracts[self.questId] or nil
            UI.SaveSettings()
            page.Refresh()
        end)
        UI.TipProvider(star, function(self)
            UI.TipTitle(Text(UI.state.favoriteContracts[self.questId] and "removeFavorite" or "addFavorite"))
        end)
        row.star = star

        -- "+" adds to a list; on the Lists tab it is "x" and removes.
        row.list = UI.Button(row, "+", 26, 11, 18, 18, function(self)
            if UI.state.contractTab == "lists" then
                local saved = Lists.Selected()
                if not saved then return end
                Lists.Toggle(saved, self.questId, self.title)
                UI.SaveSettings()
                page.Refresh()
            else
                Lists.OpenMenu(self, page, self.questId, self.title, Refresh)
            end
        end)
        row.list.text:ClearAllPoints()
        row.list.text:SetPoint("CENTER", 0, 0)
        row.list.text:SetWidth(16)
        row.list.text:SetJustifyH("CENTER")
        row.list.offset = 11
        UI.TipProvider(row.list, function()
            UI.TipTitle(Text(UI.state.contractTab == "lists" and "removeFromList" or "addToList"))
        end)

        row.title = OneLineLabel(row, 72, 3, 200, 12, TEXT, 14)
        row.status = OneLineLabel(row, 0, 3, 200, 11, TEXT, 14)
        row.status:SetJustifyH("RIGHT")
        row.reward = OneLineLabel(row, 72, 21, 200, 10, MUTED, 12)
        row.kind = OneLineLabel(row, 0, 21, 230, 10, MUTED, 12)
        row.kind:SetJustifyH("RIGHT")
        row.objectives = OneLineLabel(row, 72, 37, 200, 10, TEXT, 12)
        row.action = UI.Button(row, "", 0, 0, ACTION_WIDTH, 22, RunAction)
        row.action.offset = 9
        UI.TipProvider(row.action, function(self)
            if self.action == "abandon" then
                UI.TipTitle(Text("abandonContract"))
                UI.TipLine(Text("abandonShiftHint"))
            end
        end)
        -- The same waystone icon as the Encounter widget.
        row.travel = CreateFrame("Button", nil, row)
        row.travel:SetSize(TRAVEL_WIDTH, 22)
        row.travel.icon = row.travel:CreateTexture(nil, "ARTWORK")
        row.travel.icon:SetPoint("CENTER")
        row.travel.icon:SetSize(16, 16)
        row.travel.icon:SetTexture("Interface\\Minimap\\Tracking\\FlightMaster")
        row.travel:SetScript("OnClick", function(self)
            if self.known then UI.TravelToContractWaystone(self.questId) end
        end)
        row.travel.offset = 9
        UI.TipProvider(row.travel, function(self)
            UI.TipTitle(self.waystoneName or "")
            UI.TipLine(Text(self.known and "raidTipTravelWaystone" or "raidTipWaystoneUndiscovered"))
        end)
        UI.TipProvider(row, ActivityTip)
        return row
    end

    -- Left side. Returns the chosen row's information and the list height.
    local function RenderList(now)
        local accounts = {}
        for _, account in ipairs(UI.model.accounts) do
            if account.visible then
                accounts[#accounts + 1] = { account = account }
            end
        end

        -- Keep the current choice if it is still on screen; otherwise pick the
        -- logged-in character, then the first visible one.
        local chosen = selectedKey == OVERVIEW_KEY and selectedAccountId == "" and { overview = true } or nil
        local player, first
        for _, info in ipairs(accounts) do
            for _, character in ipairs(info.account.characters) do
                if character.key == selectedKey and info.account.id == selectedAccountId then
                    chosen = { info = info, character = character }
                end
                if character.isPlayer then player = player or { info = info, character = character } end
                first = first or { info = info, character = character }
            end
        end
        chosen = chosen or player or first
        if chosen and not chosen.overview then
            selectedAccountId = chosen.info.account.id
            selectedKey = chosen.character.key
        end

        local rowHeight = math.max(30, UI.state.classIcons and UI.state.classIconSize + 8 or 0)
        local rowCount, labelCount, y = 0, 0, 0
        local function AddRow(accountId, key, name, status)
            rowCount = rowCount + 1
            local row = listRows[rowCount]
            if not row then
                row = NewListRow()
                listRows[rowCount] = row
            end
            row.accountId, row.key = accountId, key
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetHeight(rowHeight)
            row.scrollTop = y
            row.text:SetHeight(rowHeight - 6)
            row.text:SetText(name)
            row.status:SetText(status)
            local selected = accountId == selectedAccountId and key == selectedKey
            row:SetBackdropBorderColor(unpack(selected and GOLD or UI.BUTTON_BORDER))
            row:Show()
            y = y + rowHeight + 2
        end

        AddRow("", OVERVIEW_KEY, Text("activitiesOverview"), "")
        y = y + 6
        for _, info in ipairs(accounts) do
            local account = info.account
            labelCount = labelCount + 1
            local label = accountLabels[labelCount]
            if not label then
                label = OneLineLabel(listBody, 4, 0, LIST_WIDTH - UI.SCROLLBAR_WIDTH - 8, 12, GOLD, 16)
                accountLabels[labelCount] = label
            end
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", 4, -(y + 4))
            label:SetText(account.name)
            UI.Paint(label, account.color or GOLD)
            label:Show()
            y = y + 24
            for _, character in ipairs(account.characters) do
                AddRow(account.id, character.key, UI.ClassName(character),
                    ListStatus(CharacterEntries(character, now), character.source.activities, now))
            end
            y = y + 8
        end
        for index = rowCount + 1, #listRows do listRows[index]:Hide() end
        for index = labelCount + 1, #accountLabels do accountLabels[index]:Hide() end
        return chosen, y
    end

    -- Right side. Returns the height of the content.
    local function RenderDetails(chosen, width, now)
        local used, detailShown = 0, false
        local y = 0
        title:SetWidth(math.max(1, width - 210))
        age:ClearAllPoints()
        age:SetPoint("TOPLEFT", width - 200, -4)
        note:SetWidth(width)
        empty:SetWidth(width)

        local character = chosen and chosen.character
        local board = character and character.source.activities
        local entries, noteText = {}, nil

        -- Buttons act for the logged-in character only, so they appear on that
        -- character's view.
        local player
        for _, account in ipairs(UI.model.accounts) do
            for _, candidate in ipairs(account.characters) do
                if candidate.isPlayer then player = candidate end
            end
        end
        local canAct = player and character == player
        local claimable = 0
        if canAct and board then
            for questId, quest in pairs(board.quests) do
                if not quest.cost and ActionFor(player, questId, now) == "claim" then
                    claimable = claimable + 1
                end
            end
        end
        if not chosen then
            title:SetText("")
            age:SetText("")
        else
            entries = CharacterEntries(character, now)
            title:SetHeight(math.max(24, UI.state.classIcons and UI.state.classIconSize or 0))
            title:SetText(UI.ClassName(character))
            age:SetText(board and Text("activitiesBoardAge", { age = UI.FormatLastSeen(board.updatedAt) }) or "")
            local outdated = board and OutdatedText(board, now)
            if outdated then noteText = outdated .. ". " .. Text("openBoardEachCharacter") end
            y = 34
        end
        if noteText then
            note:ClearAllPoints()
            note:SetPoint("TOPLEFT", 0, -y)
            note:SetText(noteText)
            note:Show()
            y = y + math.max(14, note:GetStringHeight()) + 10
        else
            note:Hide()
        end

        y = cacheStrip.Render(character, width, y, now)

        -- Category tabs, like the Call Board's. They stay in place even when
        -- empty, so "Raid (0)" shows there is nothing there.
        local tab = UI.state.contractTab
        local tabCount, x = 0, 0
        local function AddTab(key, label, count)
            tabCount = tabCount + 1
            local button = tabButtons[tabCount]
            if not button then
                button = UI.Button(body, "", 0, 0, 80, TAB_HEIGHT, function(self)
                    UI.state.contractTab = self.tab
                    UI.SaveSettings()
                    scroll:SetVerticalScroll(0)
                    page.Refresh()
                end)
                tabButtons[tabCount] = button
            end
            button.tab = key
            button.text:SetText(label .. " (" .. count .. ")")
            button.text:SetWidth(0)
            local buttonWidth = math.ceil(button.text:GetStringWidth()) + 20
            button.text:SetWidth(buttonWidth - 18)
            if x > 0 and x + buttonWidth > width then
                x, y = 0, y + TAB_HEIGHT + 4
            end
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", x, -y)
            button:SetWidth(buttonWidth)
            button.scrollTop = y
            PaintTab(button, key == tab)
            button:Show()
            x = x + buttonWidth + 4
        end

        local hasContracts = character and board
        local onLists = chosen and tab == "lists"
        if hasContracts or onLists then
            local counts = {}
            for _, entry in ipairs(entries) do
                if Matches(entry.quest) then
                    if InTab(entry, "all") then
                        counts.all = (counts.all or 0) + 1
                        local key = tostring(Category(entry.quest))
                        counts[key] = (counts[key] or 0) + 1
                    end
                    if entry.favorite then counts.favorites = (counts.favorites or 0) + 1 end
                end
            end
            AddTab("all", Text("contractsAll"), counts.all or 0)
            AddTab("favorites", Text("favoritesTab"), counts.favorites or 0)
            AddTab("lists", Text("listsTab"), #Lists.All())
            for _, category in ipairs(CATEGORY_ORDER) do
                local key = tostring(category)
                if not EVENT_CATEGORIES[category] or counts[key] or tab == key then
                    AddTab(key, Text(CATEGORY_NAMES[category]), counts[key] or 0)
                end
            end
            y = y + TAB_HEIGHT + 6
        end
        for index = tabCount + 1, #tabButtons do tabButtons[index]:Hide() end

        local saved, listSections
        y, saved, listSections = listPanel.Render(onLists, character or player, canAct, width, y, now)

        local sections = onLists and listSections or hasContracts and BuildSections(entries, tab) or {}
        wipe(shownSections)
        if not onLists then
            for index, section in ipairs(sections) do shownSections[index] = section end
        end

        if #shownSections > 0 then
            for index, button in ipairs({ expandAll, collapseAll, sortButton }) do
                PaintSecondary(button)
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", index == 3 and width - 180 or (index - 1) * 114, -y)
                button.scrollTop = y
                button:Show()
            end
            sortButton.text:SetText(Text("sortBy", { sort = Text(SORT_NAMES[UI.state.contractSort]) }))
            y = y + TAB_HEIGHT + 8
        else
            expandAll:Hide()
            collapseAll:Hide()
            sortButton:Hide()
        end

        local currentZone = UI.GetCurrentZone()
        local closed, headerCount = {}, 0
        for _, section in ipairs(sections) do
            -- A saved list has one section without a heading.
            local listed, indent, sectionWidth, hidden = true, 0, width, false
            if not section.noHeader then
                headerCount = headerCount + 1
                local header = headers[headerCount]
                if not header then
                    header = UI.Button(body, "", 0, 0, width, HEADER_HEIGHT, function(self)
                        -- A search keeps everything open.
                        if query ~= "" then return end
                        UI.state.contractSections[self.key] = not self.expanded
                        UI.SaveSettings()
                        page.Refresh()
                    end)
                    UI.Paint(header.text, GOLD)
                    headers[headerCount] = header
                end
                local expanded = IsExpanded(section, tab, currentZone)
                header.key, header.expanded = section.key, expanded
                -- Zones sit indented under the Open World heading and hide with it.
                indent = section.parent and ZONE_INDENT or 0
                sectionWidth = width - indent
                hidden = section.parent and closed[section.parent]
                if section.isGroup and not expanded then closed[section.key] = true end
                header:ClearAllPoints()
                header:SetPoint("TOPLEFT", indent, -y)
                header:SetWidth(sectionWidth)
                header.text:SetText((expanded and "- " or "+ ") .. section.label
                    .. " (" .. #section.entries .. ")")
                header.scrollTop = y
                UI.SetVisible(header, not hidden)
                local bulk = sectionActions.Update(header, section, canAct and player, claimable,
                    character and character.key, tab, now)
                header.text:SetWidth(sectionWidth - 18 - (bulk and BULK_WIDTH + 8 or 0))
                if not hidden then y = y + HEADER_HEIGHT + 4 end
                listed = expanded and not hidden and not section.isGroup
            end

            for _, entry in ipairs(listed and section.entries or {}) do
                used = used + 1
                local row = activityRows[used]
                if not row then
                    row = NewActivityRow()
                    activityRows[used] = row
                end
                row.entry = entry
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", indent, -y)
                row:SetWidth(sectionWidth)
                row.scrollTop = y

                row.star.questId = entry.questId
                row.star.icon:SetDesaturated(not entry.favorite)
                row.star.icon:SetAlpha(entry.favorite and 1 or 0.35)

                row.list.questId, row.list.title = entry.questId, entry.quest.title
                row.list.text:SetText(onLists and "x" or "+")
                UI.Paint(row.list.text, not onLists and Lists.InAny(entry.questId) and GOLD or MUTED)

                -- Keep the columns aligned: every row of a view with
                -- buttons leaves room for them.
                local space = canAct and ACTION_WIDTH + TRAVEL_WIDTH + 12 or 0
                row.title:SetWidth(math.max(1, sectionWidth - 312 - space))
                row.status:ClearAllPoints()
                row.status:SetPoint("TOPLEFT", sectionWidth - 236 - space, -3)
                row.status:SetWidth(230)
                row.reward:SetWidth(math.max(1, sectionWidth - 312 - space))
                row.objectives:SetWidth(math.max(1, sectionWidth - 78 - space))
                row.kind:ClearAllPoints()
                row.kind:SetPoint("TOPLEFT", sectionWidth - 236 - space, -21)

                local button = row.action
                local action = canAct and ActionFor(player, entry.questId, now)
                if action then
                    button.action, button.questId, button.quest = action, entry.questId, entry.quest
                    button.text:SetText(Text(ACTION_LABELS[action]))
                    PaintSecondary(button)
                    button:ClearAllPoints()
                    button:SetPoint("TOPLEFT", sectionWidth - ACTION_WIDTH, -9)
                    button:Show()
                    UI.RefreshTip(button)
                else
                    button:Hide()
                end

                -- Waystone travel to the camp, while there is something to do there.
                local travel, waystoneName, known = row.travel, nil, false
                if canAct and entry.quest.waystoneName
                    and (entry.rank == RANK_PROGRESS or entry.rank == RANK_AVAILABLE) then
                    waystoneName, known = UI.GetContractWaystone(entry.questId)
                end
                if waystoneName then
                    travel.questId, travel.waystoneName, travel.known = entry.questId, waystoneName, known
                    travel.icon:SetDesaturated(not known)
                    travel.icon:SetAlpha(known and 1 or 0.45)
                    travel:ClearAllPoints()
                    travel:SetPoint("TOPLEFT", sectionWidth - ACTION_WIDTH - 4 - TRAVEL_WIDTH, -9)
                    travel:Show()
                    UI.RefreshTip(travel)
                else
                    travel:Hide()
                end

                local rowHeight = DecorateRow(row, entry)
                row:SetHeight(rowHeight)
                row.detailKey = (entry.character and entry.character.key or "") .. ":" .. entry.questId
                row.expanded = not entry.missing and expandedKey == row.detailKey
                PaintShade(row)
                UI.SetVisible(row.background, row.expanded)
                local status = entry.status
                if entry.expiresIn then
                    status = status .. "  " .. UI.AMBER
                        .. Text("timeLeft", { time = UI.RemainingTime(entry.expiresIn) }) .. "|r"
                end
                row.status:SetText(status)
                row.reward:SetText(entry.missing and "" or RewardText(entry.quest.rewards))
                row:Show()
                UI.RefreshTip(row)
                y = y + rowHeight
                if row.expanded then
                    detailShown = true
                    y = y + detailPanel.Render(entry, indent, y, sectionWidth) + 4
                end
            end
            if not hidden then y = y + 4 end
        end
        for index = headerCount + 1, #headers do headers[index]:Hide() end

        local emptyText
        if not chosen then
            emptyText = Text("noVisibleAccountsFilter")
        elseif onLists then
            if not saved then
                emptyText = Text("noLists")
            elseif #saved.quests == 0 then
                emptyText = Text("emptyList")
            elseif #sections == 0 then
                emptyText = Text("noMatchingContracts")
            end
        elseif character and not board then
            emptyText = Text("boardSavedWhenOpened")
        elseif #sections == 0 and query ~= "" then
            emptyText = Text("noMatchingContracts")
        elseif #sections == 0 and tab == "favorites" then
            emptyText = Text("noFavoriteContracts")
        elseif #sections == 0 and tab ~= "all" and UI.state.showAvailableContracts then
            emptyText = Text("noContractsHere")
        elseif #sections == 0 then
            emptyText = Text("activitiesNoneAccepted")
        end
        if emptyText then
            empty:ClearAllPoints()
            empty:SetPoint("TOPLEFT", 0, -y)
            empty:SetText(emptyText)
            empty:Show()
            y = y + math.max(14, empty:GetStringHeight()) + 14
        else
            empty:Hide()
        end

        for index = used + 1, #activityRows do
            activityRows[index]:Hide()
            activityRows[index].entry = nil
        end
        if not detailShown then detailPanel.frame:Hide() end
        return y
    end

    page.Refresh = function()
        local now = time()
        entriesUsed = 0
        local contentWidth = page:GetWidth()
        toggle:ClearAllPoints()
        -- Stop short of the scroll-bar column: its up arrow reaches this high.
        toggle:SetPoint("TOPLEFT", contentWidth - UI.SCROLLBAR_WIDTH - 4 - TOGGLE_WIDTH, -12)
        UI.SetCheckbox(toggle, UI.state.showAvailableContracts)
        search:ClearAllPoints()
        search:SetPoint("TOPLEFT",
            contentWidth - UI.SCROLLBAR_WIDTH - 4 - TOGGLE_WIDTH - 8 - SEARCH_WIDTH, -12)
        local viewport = page:GetHeight() + UI.PAGE_CONTENT_BOTTOM - TOP
        local detailWidth = contentWidth - detailX - UI.SCROLLBAR_WIDTH

        listScroll:SetSize(LIST_WIDTH - UI.SCROLLBAR_WIDTH, viewport)
        listBody:SetWidth(LIST_WIDTH - UI.SCROLLBAR_WIDTH)
        scroll:SetSize(detailWidth, viewport)
        body:SetWidth(detailWidth)

        local chosen, listHeight = RenderList(now)
        local showingOverview = chosen and chosen.overview
        UI.SetVisible(scroll, not showingOverview)
        UI.SetVisible(overviewScroll, showingOverview)
        UI.SetVisible(toggle, not showingOverview)
        UI.SetVisible(search, not showingOverview)
        local detailHeight
        if showingOverview then
            RenderOverview(detailWidth, viewport, now)
        else
            detailHeight = RenderDetails(chosen, detailWidth, now)
        end

        listBody:SetHeight(math.max(viewport, listHeight))
        UI.ClampScroll(listScroll, listHeight, viewport)
        if detailHeight then
            body:SetHeight(math.max(viewport, detailHeight))
            UI.ClampScroll(scroll, detailHeight, viewport)
        end
        ClipList()
        ClipDetails()

        -- Resets are server-wide, so the newest board's times apply to all.
        local newest
        for _, account in ipairs(UI.model.accounts) do
            if account.visible then
                for _, character in ipairs(account.characters) do
                    local board = character.source.activities
                    if board and (not newest or board.updatedAt > newest.updatedAt) then newest = board end
                end
            end
        end
        local function ResetText(resetAt)
            if resetAt > now then return Text("resetIn", { time = UI.RemainingTime(resetAt - now) }) end
            return Text("resetPassedOpenBoard")
        end
        footer:ClearAllPoints()
        footer:SetPoint("TOPLEFT", 0, -(page:GetHeight() + UI.PAGE_CONTENT_BOTTOM + 6))
        footer:SetWidth(contentWidth)
        -- An "Accept all" report takes the reset times' place on its own tab.
        local runText = chosen and not showingOverview and chosen.character
            and chosen.character.isPlayer
            and sectionActions.Status(chosen.character.key, UI.state.contractTab)
        if runText then
            footer:SetText(runText)
        elseif newest then
            footer:SetText(Text("activityResetFooter", {
                daily = ResetText(newest.dailyResetAt), weekly = ResetText(newest.weeklyResetAt),
            }))
        else
            footer:SetText(Text("activityNoResetFooter"))
        end
        UI.FitFooter(footer, UI.SIDEBAR_BOTTOM - 6)
    end

    -- Ask for fresh Call Board data each time the page is opened. OnShow does
    -- not fire for a newly built page, so ask once now as well.
    page:HookScript("OnShow", function() UI.RefreshCallBoard() end)
    page:HookScript("OnHide", function() Lists.CloseMenu() end)
    UI.RefreshCallBoard()

    if query ~= "" then search:SetText(query) end
    return page
end

UI.pageBuilders.Activities = BuildActivities
