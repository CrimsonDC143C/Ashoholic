-- Route independent Call Board and Trial observations to the Data layer.
-- Early replies wait for SavedVariables and a complete character identity.
local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local Character = addon.Collectors and addon.Collectors.Character
local Integration = addon.Integrations and addon.Integrations.ProjectEbonhold

if not Data or not Character or not Integration then
    error("Ashoholic Collectors/Activities.lua loaded before its dependencies.")
end

local pending = {}
local ready = false
local elapsed = 0
local frame = CreateFrame("Frame")
local RetryWhilePending

local function HasPending()
    return pending.activities or pending.questLog or pending.champion or pending.crusader
end

-- A contract is an ordinary quest once accepted, so the quest log shows its
-- progress live, without opening the Call Board.
local lastSignature

local function QueueQuestLog(afterBoard)
    local quests, ids, partial = {}, {}, false
    for index = 1, GetNumQuestLogEntries() do
        local _, _, _, _, isHeader, isCollapsed, isComplete, _, questId = GetQuestLogTitle(index)
        if isHeader then
            -- Quests under a collapsed header are not listed.
            if isCollapsed then partial = true end
        elseif questId and questId > 0 then
            local objectives, parts = {}, { questId, tostring(isComplete == 1) }
            for objective = 1, math.min(GetNumQuestLeaderBoards(index), 10) do
                local text, _, finished = GetQuestLogLeaderBoard(objective, index)
                if text and text ~= "" and #text <= 256 then
                    objectives[#objectives + 1] = { text = text, done = finished and true or false }
                    parts[#parts + 1] = text .. tostring(finished and true or false)
                end
            end
            quests[questId] = { complete = isComplete == 1, objectives = objectives[1] and objectives or nil }
            ids[#ids + 1] = table.concat(parts, "\1")
        end
    end
    table.sort(ids)
    local signature = tostring(partial) .. table.concat(ids, "\2")
    -- QUEST_LOG_UPDATE fires often; only real changes (or a new board) matter.
    if not afterBoard and signature == lastSignature then return end
    lastSignature = signature
    pending.questLog = { updatedAt = time(), partial = partial, quests = quests }
end

local function SavePending()
    if not HasPending() then
        frame:SetScript("OnUpdate", nil)
        elapsed = 0
        return
    end
    if not ready then return end

    -- Character.Collect handles deleted/recreated characters before any
    -- observation attaches to their record.
    local realm, name, guid = Character.Collect()
    if not realm then
        frame:SetScript("OnUpdate", RetryWhilePending)
        return
    end
    if pending.activities then
        local snapshot = pending.activities
        pending.activities = nil
        Data.SaveCharacterActivities(realm, name, guid, snapshot)
    end
    if pending.questLog then
        local observed = pending.questLog
        pending.questLog = nil
        Data.SaveCharacterQuestLog(realm, name, guid, observed)
    end
    for _, group in ipairs({ "champion", "crusader" }) do
        if pending[group] then
            local snapshot = pending[group]
            pending[group] = nil
            Data.SaveCharacterTrial(realm, name, guid, group, snapshot)
        end
    end
    frame:SetScript("OnUpdate", nil)
    elapsed = 0
end

RetryWhilePending = function(_, delta)
    elapsed = elapsed + delta
    if elapsed >= 1 then
        elapsed = 0
        SavePending()
    end
end

Integration.WatchActivities(function(snapshot)
    pending.activities = snapshot
    QueueQuestLog(true)
    SavePending()
end)
Integration.WatchTrials(function(group, snapshot)
    pending[group] = snapshot
    SavePending()
end)

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:RegisterEvent("QUEST_LOG_UPDATE")
frame:SetScript("OnEvent", function(_, event)
    if event == "QUEST_LOG_UPDATE" then
        QueueQuestLog()
        if not pending.questLog then return end
    elseif event == "PLAYER_LOGIN" then
        ready = true
        frame:UnregisterEvent("PLAYER_LOGIN")
    end
    SavePending()
end)
