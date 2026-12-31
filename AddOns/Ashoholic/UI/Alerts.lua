--[[
    UI/Alerts.lua - reminders and the number badges on the tabs.

    Each reminder is a condition found in the saved data (UI.model). Every
    condition has a "signature": a short text that stays the same while the
    condition lasts, for example "<character key>:<boss ID>". A reminder is
    announced once, when a new signature appears. Signatures that disappear
    are forgotten, so the same reminder may be announced again if it comes
    back later. Nothing is remembered across a /reload.

      reset     a saved raid loot lock has ended (server-reported end time)
      cache     a character's free, finished Call Board activities would
                fill its cache bar (every claimed contract counts)
      boss      a watched raid boss is available in a recent raid snapshot
      prestige  an account meets its Prestige currency requirements
      stale     a character snapshot is at least 7 days old
      expiring  a quest in a character's log is close to its reset

    Badges count the current conditions of each enabled reminder and are
    shown on the tab where the reminder can be checked. Only visible
    accounts are considered.

    Timing: UI/Dashboard.lua checks the reminders every 30 seconds, even
    while the window is closed. Announcements start with the first of those
    checks, so the reminders at login use the data collected since then.
    The window also updates its badges whenever it redraws.

    Memory: the condition tables are emptied and refilled on every check;
    the announced signatures are pruned to the current conditions.
]]

local addonName = ...
local addon = _G[addonName]
local Text = addon.Locale.Text
local UI = addon.UI
local state = UI.state

-- ProjectEbonhold's Callboard.STATE.COMPLETE: finished, the reward can be claimed.
local STATE_COMPLETE = 2

-- Settings groups these choices by their destination tab.
UI.ALERT_OPTIONS = {
    { key = "reset", tab = "Raids", label = "alertReset" },
    { key = "cache", tab = "Activities", label = "alertCache", countLabel = "alertCacheCount" },
    { key = "expiring", tab = "Activities", label = "alertExpiring", countLabel = "alertExpiringCount" },
    { key = "boss", tab = "Raids", label = "alertBoss" },
    { key = "prestige", tab = "Progression", label = "alertPrestige", countLabel = "alertPrestigeCount" },
    { key = "stale", tab = "Roster", label = "alertStale", countLabel = "alertStaleCount" },
}

-- Announcements and short, actionable sidebar explanations.
local CATEGORIES = {
    reset = "alertResetMessage", cache = "alertCacheMessage", boss = "alertBossMessage",
    prestige = "alertPrestigeMessage", stale = "alertStaleMessage", expiring = "alertExpiringMessage",
}

-- conditions[key][signature] = true: what the last check found.
-- announced[key][signature] = true: what has been announced already.
local conditions, announced = {}, {}
for key in pairs(CATEGORIES) do
    conditions[key], announced[key] = {}, {}
end

-- UI.badges[tab] = number of current conditions. Refilled on every check.
UI.badges = {}
local alertCounts = {}

local armed = false       -- true once announcements may be made
local testBadge = false    -- Settings > Alerts > Send test alert

-- Counts and explanations use the same check, including the account filter.
function UI.AlertTip(tab)
    if tab == "Raids" then return end
    for _, option in ipairs(UI.ALERT_OPTIONS) do
        local count = alertCounts[option.key] or 0
        if option.tab == tab and count > 0 then
            UI.TipLine(Text(option.countLabel, { count = count }))
        end
    end
    if tab == "Roster" and testBadge then
        UI.TipLine(Text("alertTestBadgeTip"))
    end
end

-------------------------------------------------------------------------------
-- Announcing
-------------------------------------------------------------------------------

-- Show a reminder in the chosen style. "silent" leaves only the tab badge.
local function Notify(text)
    local style = state.alertStyle
    if style == "center" then
        -- UI/Widgets.lua keeps Russian readable in the raid-warning area.
        UI.ShowCenterNotice("Ashoholic: " .. text)
    elseif style == "chat" then
        DEFAULT_CHAT_FRAME:AddMessage("|cffffca63Ashoholic:|r " .. text)
    end
end

-- Announce a test reminder and add a test badge to the Roster tab until
-- the next /reload. Settings refreshes the window afterwards.
function UI.TestAlert()
    testBadge = true
    Notify(Text("alertTestMessage"))
end

-- Allow announcements. UI/Dashboard.lua calls this at its first check.
function UI.ArmAlerts()
    armed = true
end

-------------------------------------------------------------------------------
-- Call Board: is a character's cache within reach?
-------------------------------------------------------------------------------

-- Finished, free to claim, and its reset has not passed since the board was
-- saved (after a reset the saved state no longer tells what is open).
local function IsReadyForFree(source, questId, now)
    local board = source.activities
    local quest = board.quests[questId]
    if UI.ActivityState(source, questId) ~= STATE_COMPLETE or quest.cost then
        return false
    elseif quest.cadence == "daily" then
        return board.dailyResetAt > now
    elseif quest.cadence == "weekly" then
        return board.weeklyResetAt > now
    end
    return true
end

-- Shared (account-wide) activities appear on every character's board.
-- Like the Activities tab, use the character with the newest observation.
local sharedSource, sharedSeen = {}, {}
local function CountSharedReady(account, now)
    wipe(sharedSource)
    wipe(sharedSeen)
    for _, character in ipairs(account.characters) do
        local board = character.source.activities
        if board then
            for questId, quest in pairs(board.quests) do
                if quest.accountWide then
                    local _, seenAt = UI.ActivityState(character.source, questId)
                    if not sharedSeen[questId] or seenAt > sharedSeen[questId] then
                        sharedSource[questId], sharedSeen[questId] = character.source, seenAt
                    end
                end
            end
        end
    end
    local count = 0
    for questId, source in pairs(sharedSource) do
        if IsReadyForFree(source, questId, now) then
            count = count + 1
        end
    end
    wipe(sharedSource)
    return count
end

-- Any character may claim a shared activity, so the account's ready shared
-- activities count toward every character's bar.
local function CacheWithinReach(source, sharedReady, now)
    local board = source.activities
    local ready = sharedReady
    for questId, quest in pairs(board.quests) do
        if not quest.accountWide and IsReadyForFree(source, questId, now) then
            ready = ready + 1
        end
    end
    return ready > 0 and board.cacheProgress + ready >= board.cacheRequired
end

-------------------------------------------------------------------------------
-- Call Board: is an accepted quest about to reset?
-------------------------------------------------------------------------------

-- UI/Activities.lua decides which quests are in the log and how close to their
-- reset they are (dailies under 2 hours, weeklies under 24 hours). The two
-- upvalues say whose log is being visited.
local expiringOwner, expiringAccount
local function CheckExpiring(questId, quest, _, resetAt, expiresIn)
    if not expiresIn then return end
    -- An account quest is one reminder, however many characters show it.
    local owner = quest.accountWide and expiringAccount or expiringOwner
    conditions.expiring[owner .. ":" .. questId .. ":" .. resetAt] = true
end

-------------------------------------------------------------------------------
-- Checking
-------------------------------------------------------------------------------

local function CheckCharacter(character, sharedReady, watchedBosses, now)
    local source, key = character.source, character.key

    if source.lastSeen and now - source.lastSeen >= UI.STALE_SECONDS then
        conditions.stale[key .. ":" .. source.lastSeen] = true
    end

    local raids = source.raids
    if raids then
        -- The latest lock that has ended. The signature changes when another
        -- lock ends later, which makes a new reminder.
        local ended
        for _, endsAt in pairs(raids.lockedUntil) do
            if endsAt <= now and (not ended or endsAt > ended) then
                ended = endsAt
            end
        end
        if ended then
            conditions.reset[key .. ":" .. ended] = true
        end
        -- Only recent snapshots: a week-old "available" may be long gone.
        if now - raids.updatedAt < UI.STALE_SECONDS then
            for _, bossId in ipairs(watchedBosses) do
                if UI.RaidStatus(source, bossId, now) == "Available" then
                    conditions.boss[key .. ":" .. bossId] = true
                end
            end
        end
    end

    local board = source.activities
    if board and CacheWithinReach(source, sharedReady, now) then
        conditions.cache[key] = true
    end
end

local function FindConditions(now)
    for _, found in pairs(conditions) do
        wipe(found)
    end
    local rules = UI.model.rules
    local watchedBosses = UI.WatchedRaidBossIds()
    for _, account in ipairs(UI.model.accounts) do
        if account.visible then
            -- Without the rules the Soul Ash gate is unknown: no reminder.
            local prestige = account.source.prestige
            if rules and prestige and prestige.gateProgress >= rules.prestigeGate
                and prestige.pendingEssence and prestige.pendingEssence > 0 then
                conditions.prestige[account.id .. ":" .. prestige.count] = true
            end
            local sharedReady = CountSharedReady(account, now)
            for _, character in ipairs(account.characters) do
                CheckCharacter(character, sharedReady, watchedBosses, now)
                expiringOwner, expiringAccount = character.key, account.id
                UI.VisitQuestLog(character, now, CheckExpiring)
            end
        end
    end
end

-- Check every reminder against UI.model, announce new conditions (once
-- armed) and refill UI.badges. The caller reads the model first.
function UI.UpdateAlerts()
    FindConditions(time())
    local badges = UI.badges
    wipe(badges)
    wipe(alertCounts)
    for _, option in ipairs(UI.ALERT_OPTIONS) do
        local key = option.key
        local found, done = conditions[key], announced[key]
        if state.alerts[key] then
            local count, new = 0, false
            for signature in pairs(found) do
                count = count + 1
                if armed and not done[signature] then
                    done[signature] = true
                    new = true
                end
            end
            -- Forget conditions that ended (assigning nil while looping is
            -- allowed in Lua for keys that already exist).
            for signature in pairs(done) do
                if not found[signature] then
                    done[signature] = nil
                end
            end
            if new then
                Notify(Text(CATEGORIES[key]))
            end
            if count > 0 then
                alertCounts[key] = count
                local tab = option.tab
                badges[tab] = (badges[tab] or 0) + count
            end
        else
            -- Turned off: forget everything, so turning it on again
            -- announces what is pending at that moment.
            wipe(done)
        end
    end
    if testBadge then
        badges.Roster = (badges.Roster or 0) + 1
    end
    return badges
end
