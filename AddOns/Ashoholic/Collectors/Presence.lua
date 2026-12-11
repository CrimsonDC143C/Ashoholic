-- Observe the client's existing friend and guild rosters without requesting
-- server data. Presence is temporary and never enters character snapshots.
local addonName = ...
local addon = _G[addonName]
local Data, Sync = addon.Data, addon.Sync

if not Data or not Sync or not Sync.PeerKey then
    error("Ashoholic presence loaded before its data or sync identity API.")
end

local function CollectPresence()
    local online, known = {}, {}
    local function AddOnline(name, connected)
        if type(name) ~= "string" or name:find("[%c|:]") then return end
        local character, realm = name:match("^([^%-]+)%-(.+)$")
        character = character or name
        if character == "" or character:find("[%s%-]") or (realm and not realm:find("%S")) then return end
        -- Bare names in these WoW rosters identify the current realm, just
        -- like a bare sync target. Never match different realms by name alone.
        local key = Sync.PeerKey(name)
        known[key] = true
        if connected == true or connected == 1 then online[key] = true end
    end

    for index = 1, GetNumFriends() do
        local name, _, _, _, connected = GetFriendInfo(index)
        AddOnline(name, connected)
    end
    local inGuild = IsInGuild()
    if inGuild == true or inGuild == 1 then
        for index = 1, GetNumGuildMembers() do
            local name, _, _, _, _, _, _, _, connected = GetGuildRosterInfo(index)
            AddOnline(name, connected)
        end
    end
    Data.SetOnlineSyncPeers(online, known)
end

addon.Collectors = addon.Collectors or {}
addon.Collectors.Presence = { Refresh = CollectPresence }

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("FRIENDLIST_UPDATE")
frame:RegisterEvent("GUILD_ROSTER_UPDATE")
frame:RegisterEvent("PLAYER_GUILD_UPDATE")
frame:SetScript("OnEvent", CollectPresence)
