-- Temporary, trusted-peer availability checks. These messages never start a
-- sync or contain character data; old clients simply ignore the new prefix.
local addonName = ...
local addon = _G[addonName]
local Data, Sync = addon.Data, addon.Sync
local PREFIX = "ASHO_PRESENCE"
local COOLDOWN, REPLY_WAIT = 10, 10
local SEND_INTERVAL, MAX_QUEUE = 1, 64
local queue, queued, pending, lastCheck, lastReply, results = {}, {}, {}, {}, {}, {}
local recentNotFound = {}
local lastRosterRefresh
local warned, warningCount = {}, 0
local ready, available, lastSent, nextToken, elapsed = false, true, nil, 0, 0
local session = string.format("%x%06x", time(), math.random(0, 0xffffff))
local frame = CreateFrame("Frame")
frame:Hide()

-- A whisper to an offline peer generates a system message even for addon
-- traffic. Match only our recent targets and the client's localized text.
-- Do not consume the match here: WoW calls chat filters once per chat frame.
ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, message)
    if type(message) ~= "string" then return false end
    local expires = recentNotFound[string.lower(message)]
    return expires ~= nil and GetTime() < expires
end)

local function Say(message)
    print("|cffffca63" .. addon.Locale.Text("presenceLabel") .. "|r " .. message)
end

-- Chat messages are looked up in the active language when they are shown.
local function L(key, fields)
    return addon.Locale.Text(key, fields)
end

local function Publish()
    local online = {}
    for key in pairs(results) do online[key] = true end
    Data.SetResponsiveSyncPeers(online)
end

local function RemoveUntrustedResults(trusted)
    local changed = false
    for key in pairs(results) do
        if not trusted[key] then
            results[key], changed = nil, true
        end
    end
    if changed then Publish() end
end

local function Enqueue(job, first)
    if #queue >= MAX_QUEUE then return false end
    if first then table.insert(queue, 1, job) else queue[#queue + 1] = job end
    frame:Show()
    return true
end

-- Called while the recipient picker is open. Known friends and guildmates
-- already have a higher-priority roster observation, even when offline.
function Sync.CheckPresence()
    local now = GetTime()
    if not lastRosterRefresh or now - lastRosterRefresh >= COOLDOWN then
        addon.Collectors.Presence.Refresh()
        lastRosterRefresh = now
    end
    if not ready or not available then
        return false, "Availability checks are unavailable: the addon message prefix is not ready."
    end
    local trusted, names = Data.GetTrustedPeers(), {}
    RemoveUntrustedResults(trusted)
    for message, expires in pairs(recentNotFound) do
        if now >= expires then recentNotFound[message] = nil end
    end
    for key, sent in pairs(lastCheck) do
        if now - sent >= COOLDOWN then lastCheck[key] = nil end
    end
    for key, name in pairs(trusted) do
        if not Data.IsKnownSyncPeer(key) and not queued[key] and not pending[key]
            and (not lastCheck[key] or now - lastCheck[key] >= COOLDOWN) then
            names[#names + 1] = { key = key, name = Sync.PeerTarget(name) }
        end
    end
    table.sort(names, function(a, b) return a.key < b.key end)
    for _, peer in ipairs(names) do
        nextToken = nextToken % 0xffffff + 1
        local token = session .. string.format("%x", nextToken)
        if not Enqueue({ key = peer.key, target = peer.name, token = token, request = true }) then
            return false, "Some availability checks are waiting for space in the message queue."
        end
        queued[peer.key] = true
    end
    return true
end

-- Closing the picker discards both pending checks and its temporary badges.
function Sync.CancelPresenceChecks()
    lastRosterRefresh = nil
    for index = #queue, 1, -1 do
        local job = queue[index]
        if job.request then
            queued[job.key] = nil
            table.remove(queue, index)
        end
    end
    pending = {}
    if next(results) then
        results = {}
        Publish()
    end
end

local function Receive(message, sender)
    local key = Sync.PeerKey(sender)
    if not Data.GetTrustedPeers()[key] then
        if not warned[key] and warningCount < 50 then
            warned[key], warningCount = true, warningCount + 1
            Say(L("presenceMsgIgnoredUntrusted", { peer = Sync.DisplayPeer(sender) }))
        end
        return
    end
    local kind, token = message:match("^([PR]):(%x+)$")
    if not kind or #token > 24 then error("Invalid availability message.") end
    local now = GetTime()
    if kind == "P" then
        for peer, sent in pairs(lastReply) do
            if now - sent >= 5 then lastReply[peer] = nil end
        end
        if not lastReply[key] or now - lastReply[key] >= 5 then
            if not Enqueue({ key = key, target = Sync.PeerTarget(sender), token = token }, true) then
                Say(L("presenceMsgReplyQueueFull", { peer = Sync.DisplayPeer(sender) }))
                return
            end
            lastReply[key] = now
        end
    else
        local check = pending[key]
        if check and check.token == token and now < check.expires then
            pending[key] = nil
            results[key] = true
            Publish()
            frame:Show()
        end
    end
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, event, prefix, message, distribution, sender)
    if event == "PLAYER_LOGIN" then
        if RegisterAddonMessagePrefix and RegisterAddonMessagePrefix(PREFIX) == false then
            available = false
            Say(L("presenceMsgNoPrefix"))
        end
        ready = true
        frame:UnregisterEvent("PLAYER_LOGIN")
        return
    end
    if not ready or not available or prefix ~= PREFIX or distribution ~= "WHISPER" then return end
    if type(message) ~= "string" or type(sender) ~= "string" then
        Say(L("presenceMsgInvalid"))
        return
    end
    local ok, problem = pcall(Receive, message, sender)
    if not ok then Say(L("presenceMsgRejected", { problem = tostring(problem) })) end
end)

frame:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.2 then return end
    elapsed = 0
    local now = GetTime()
    local trusted = Data.GetTrustedPeers()
    for key, check in pairs(pending) do
        if now >= check.expires then pending[key] = nil end
    end
    RemoveUntrustedResults(trusted)
    for key, sent in pairs(lastCheck) do
        if now - sent >= COOLDOWN then lastCheck[key] = nil end
    end
    for key, sent in pairs(lastReply) do
        if now - sent >= 5 then lastReply[key] = nil end
    end
    if queue[1] and (not lastSent or now - lastSent >= SEND_INTERVAL) then
        local job = table.remove(queue, 1)
        if job.request then queued[job.key] = nil end
        if trusted[job.key] and (not job.request or not Data.IsKnownSyncPeer(job.key)) then
            local message = (job.request and "P:" or "R:") .. job.token
            local notice
            if job.request then
                notice = string.lower(string.format(ERR_CHAT_PLAYER_NOT_FOUND_S, job.target))
                recentNotFound[notice] = now + REPLY_WAIT
            end
            local ok, result = pcall(SendAddonMessage, PREFIX, message, "WHISPER", job.target)
            lastSent = now
            if job.request then lastCheck[job.key] = now end
            if not ok or result == false then
                if notice then recentNotFound[notice] = nil end
                Say(L("presenceMsgSendFailed", { peer = Sync.DisplayPeer(job.target), problem = tostring(result) }))
            elseif job.request then
                pending[job.key] = { token = job.token, expires = now + REPLY_WAIT }
            end
        end
    end
    if not queue[1] and not next(pending) then frame:Hide() end
end)
