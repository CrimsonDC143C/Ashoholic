-- Collect raid and dungeon observations from complete companion replies.
local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local Character = addon.Collectors and addon.Collectors.Character
local Integration = addon.Integrations and addon.Integrations.ProjectEbonhold

if not Data or not Character or not Integration then
    error("Ashoholic Collectors/Raids.lua loaded before its data, character or integration modules.")
end

-- This catalogue is shared by all characters and is not saved as a snapshot.
Data.SetEncounterCatalog(Integration.GetRaidCatalog())

local pendingSnapshot
local databaseReady = false
local retryElapsed = 0
local frame = CreateFrame("Frame")
local RetryWhilePending

local function StopRetrying()
    frame:SetScript("OnUpdate", nil)
    retryElapsed = 0
end

local function SavePendingSnapshot()
    if not pendingSnapshot then
        StopRetrying()
        return
    end
    if not databaseReady then
        return
    end

    -- Login replies may arrive before the character's zone and GUID are ready.
    -- Keep their original observation time while waiting for a full identity.
    local realmName, characterName, guid = Character.Collect()
    if not realmName then
        frame:SetScript("OnUpdate", RetryWhilePending)
        return
    end

    local snapshot = pendingSnapshot
    pendingSnapshot = nil
    StopRetrying()
    Data.SaveCharacterRaids(realmName, characterName, guid, snapshot)
end

RetryWhilePending = function(_, elapsed)
    retryElapsed = retryElapsed + elapsed
    if retryElapsed >= 1 then
        retryElapsed = 0
        SavePendingSnapshot()
    end
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        databaseReady = true
        frame:UnregisterEvent("PLAYER_LOGIN")
    end
    SavePendingSnapshot()
end)

-- Listen during addon loading, before the server's normal login update.
Integration.WatchRaidLoot(function(snapshot)
    pendingSnapshot = snapshot
    SavePendingSnapshot()
end)

-- Dungeon Info arrives with Raid Info, but has separate account and character
-- observations and must not share the raid loot timestamp.
local pendingDungeon, dungeonElapsed = nil, 0
local dungeonFrame = CreateFrame("Frame")
local function SavePendingDungeon()
    if not pendingDungeon or not databaseReady then return end
    local realm, name, guid = Character.Collect()
    if not realm then return end
    local snapshot = pendingDungeon
    pendingDungeon = nil
    dungeonFrame:SetScript("OnUpdate", nil)
    Data.SaveDungeonInfo(realm, name, guid, snapshot.hour, snapshot.saved)
end
dungeonFrame:RegisterEvent("PLAYER_LOGIN")
dungeonFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
dungeonFrame:SetScript("OnEvent", SavePendingDungeon)
local dungeonSupported = Integration.WatchDungeonInfo(function(hour, saved)
    pendingDungeon = { hour = hour, saved = saved }
    dungeonFrame:SetScript("OnUpdate", function(_, elapsed)
        dungeonElapsed = dungeonElapsed + elapsed
        if dungeonElapsed >= 1 then
            dungeonElapsed = 0
            SavePendingDungeon()
        end
    end)
    SavePendingDungeon()
end)

-- Coalesce login, zoning, boss updates and reset bursts. A cooldown bounds
-- server traffic, but pending activity is always refreshed after it expires.
local ScheduleRefresh
if dungeonSupported then
    local refreshFrame = CreateFrame("Frame")
    local lastRequest, dueAt, wasInDungeon
    ScheduleRefresh = function()
        local now = GetTime()
        dueAt = math.max(now + 1, lastRequest and lastRequest + 5 or 0)
        refreshFrame:SetScript("OnUpdate", function(self)
            if GetTime() < dueAt then return end
            self:SetScript("OnUpdate", nil)
            lastRequest = GetTime()
            Integration.RequestDungeonInfo()
        end)
    end
    refreshFrame:RegisterEvent("PLAYER_LOGIN")
    refreshFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    refreshFrame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_LOGIN" then
            ScheduleRefresh()
            return
        end
        local inside, kind = IsInInstance()
        local inDungeon = inside and kind == "party" or false
        if inDungeon or wasInDungeon then ScheduleRefresh() end
        wasInDungeon = inDungeon
    end)
end

Integration.WatchDungeonResets(function(name)
    Data.ClearDungeonBossHistory(name)
    if ScheduleRefresh then ScheduleRefresh() end
end)

-- Only a complete live reply in the current dungeon may show boss deaths.
local liveFrame = CreateFrame("Frame")
liveFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
liveFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
liveFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then Data.SetLiveDungeonTracker(nil) end
    local inside, kind = IsInInstance()
    local name = inside and (kind == "party" or kind == "raid") and GetInstanceInfo()
    if type(name) == "string" and name ~= "" then
        Data.SetCurrentInstance(name, kind)
    else
        Data.SetCurrentInstance(nil, nil)
    end
end)
Integration.WatchDungeonActivity(function(snapshot, changed)
    local inside, kind = IsInInstance()
    if inside and kind == "party" and snapshot then
        local zone = GetInstanceInfo()
        if type(zone) == "string" and zone ~= "" then
            snapshot.zone = zone
            Data.SetLiveDungeonTracker(snapshot)
        else
            Data.SetLiveDungeonTracker(nil)
        end
    else
        Data.SetLiveDungeonTracker(nil)
    end
    if changed and dungeonSupported then ScheduleRefresh() end
end)
