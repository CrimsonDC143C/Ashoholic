-- Focused Lua 5.1 checks for saved-data migrations, item snapshots, bank
-- observations, sync categories and collector behavior.
-- Run from the repository root; the game client is still needed for live tests.
local environment = setmetatable({}, { __index = _G })
environment._G = environment
local frames, errors, printed, sentMessages = {}, {}, {}, {}
local clock, uptime = 1000, 0
local itemNames = {}
local bankCalls = 0
local callboardListener
local methods = {}

-- Like WoW, OnUpdate runs only on shown frames (Tick) while events also
-- reach hidden frames (Fire).
local function NewFrame()
    local frame = setmetatable({ shown = true, scripts = {}, events = {} }, { __index = methods })
    frames[#frames + 1] = frame
    return frame
end
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:IsShown() return self.shown end

-- WoW's hooksecurefunc: the original runs first, then the hook receives the
-- same arguments. Hooking a missing function is a test failure.
function environment.hooksecurefunc(owner, name, hook)
    if type(owner) == "string" then owner, name, hook = environment, owner, name end
    local original = owner[name]
    assert(type(original) == "function", "Hooked a missing function: " .. tostring(name))
    owner[name] = function(...)
        local results = { original(...) }
        hook(...)
        return unpack(results)
    end
end

function environment.CreateFrame() return NewFrame() end
function environment.time() return clock end
function environment.GetTime() return uptime end
function environment.GetCVar() return "Account" end
function environment.GetRealmName() return "Realm" end
function environment.UnitName() return "Main" end
function environment.GetItemInfo(itemId) return itemNames[itemId] end
function environment.geterrorhandler() return function(problem) errors[#errors + 1] = problem end end
function environment.print(message) printed[#printed + 1] = message end
function environment.RegisterAddonMessagePrefix(prefix)
    if prefix == "ASHO_SYNCLIVE" and arg[1] ~= "--sync-liveness" then return false end
    if prefix == "ASHO_SYNCC" and arg[1] ~= "--sync-compression-transport" then return false end
    return true
end
function environment.SendAddonMessage(prefix, message, channel, target)
    sentMessages[#sentMessages + 1] = { prefix = prefix, message = message, channel = channel, target = target }
end
-- The companion's own bank handler; Ashoholic's hook must never stop it.
function environment.ExtBank_OnPacket() bankCalls = bankCalls + 1 end
local Noop = function() end
environment.ProjectEbonhold = {
    -- Like the companion's locale table, a missing translation returns its key.
    L = setmetatable({}, { __index = function(_, key) return key end }),
    Callboard = { OnChanged = function(listener) callboardListener = listener end },
    SkillTree = { UpdateTotalSoulPoints = Noop, OnApplyChangesResult = Noop },
    SS = { SEND_LOADOUTS = 1 },
    RequestLoadoutFromServer = Noop,
    sendToServer = function() error("Unexpected server request") end,
}
environment.Ashoholic = {}

local function Load(path)
    setfenv(assert(loadfile(path)), environment)("Ashoholic")
end

local function Fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end

local function Tick(elapsed)
    uptime = uptime + elapsed
    for _, frame in ipairs(frames) do
        if frame.shown and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, elapsed) end
    end
end

local function ExpectError(text, callback)
    local ok, problem = pcall(callback)
    assert(not ok, "Expected an error containing: " .. text)
    assert(string.find(tostring(problem), text, 1, true), "Unexpected error: " .. tostring(problem))
end

local function CountPrinted(text)
    local count = 0
    for _, message in ipairs(printed) do
        if string.find(message, text, 1, true) then count = count + 1 end
    end
    return count
end

for _, name in ipairs({ "Locale", "enUS", "deDE", "esES", "frFR", "ruRU" }) do
    Load("AddOns/Ashoholic/Localization/" .. name .. ".lua")
end
Load("AddOns/Ashoholic/Data/Schema.lua")
Load("AddOns/Ashoholic/Data/Store.lua")
Load("AddOns/Ashoholic/Data/StoreSync.lua")
Load("AddOns/Ashoholic/Data/StoreSettings.lua")
Load("AddOns/Ashoholic/Data/StoreRoster.lua")
Load("AddOns/Ashoholic/Integrations/ProjectEbonhold.lua")
Load("AddOns/Ashoholic/Collectors/Currencies.lua")
Load("AddOns/Ashoholic/Libraries/LibDeflateBounded.lua")
Load("AddOns/Ashoholic/Sync/Codec.lua")
local frameCount = #frames
Load("AddOns/Ashoholic/Sync/Transport.lua")
assert(#frames == frameCount + 1, "Transport should create one frame")
local transportFrame = frames[#frames]
local addon = environment.Ashoholic
local Schema, Data, Codec, Sync = addon.Data.Schema, addon.Data, addon.Sync.Codec, addon.Sync
local Integration = addon.Integrations.ProjectEbonhold

if arg[1] == "--setup" then
    environment.AshoholicDB = { schemaVersion = 45, accounts = {}, settings = {} }
    Data.Initialize()
    assert(not Data.NeedsSetup() and Data.GetLanguage() == nil)

    environment.AshoholicDB = nil
    Data.Initialize()
    assert(Data.NeedsSetup() and Data.GetLanguage() == nil)
    Data.Initialize()
    assert(Data.NeedsSetup(), "A login before Install must not clear setup")
    ExpectError("unsupported language", function() Data.CompleteSetup("invalid") end)
    assert(Data.NeedsSetup() and Data.GetLanguage() == nil)
    Data.CompleteSetup("ruRU")
    Data.Initialize()
    assert(not Data.NeedsSetup() and Data.GetLanguage() == "ruRU")
    environment.GetLocale = function() return "esMX" end
    assert(addon.Locale.Suggested() == "esES")
    environment.GetLocale = function() return "koKR" end
    assert(addon.Locale.Suggested() == "enUS")
    assert(addon.Locale.Text("progress", { page = 2 }, "ruRU") == "Шаг 2 / 2")
    local Text = addon.Locale.Text
    assert(Text("accountsSelected", { count = 2 }, "ruRU") == "Выбраны 2 учётные записи")
    assert(Text("accountsSelected", { count = 12 }, "ruRU") == "Выбрано 12 учётных записей")
    assert(Text("accountsSelected", { count = 22 }, "ruRU") == "Выбраны 22 учётные записи")
    print("First-login setup settings passed")
    return
end

if arg[1] == "--accept-list" then
    local sent, report = {}, nil
    local board = environment.ProjectEbonhold.Callboard
    board.Accept = function(questId) sent[#sent + 1] = questId end
    local function Answer(ok, questId, reason)
        callboardListener("result", { op = "accept", ok = ok, questId = questId, reason = reason })
    end
    local function OnUpdate(value) report = value end

    assert(Integration.AcceptContracts({ 1, 2, 3, 4 }, OnUpdate))
    assert(not Integration.AcceptContracts({ 5 }, OnUpdate), "Only one run at a time")
    Tick(1)
    assert(#sent == 1, "The next request waits for the answer")
    Answer(true, 99)
    assert(report == nil, "Another contract's answer is ignored")
    Answer(true, 1)
    Tick(0.6)
    Answer(false, 2, "inlog")
    Tick(0.6)
    assert(table.concat(sent, ",") == "1,2,3" and report.accepted == 1 and report.skipped == 1)
    Answer(false, 3, "far")
    Tick(1)
    assert(report.done and report.stopped == "far" and #sent == 3)

    assert(Integration.AcceptContracts({ 6 }, OnUpdate))
    Tick(6)
    assert(report.done and report.stopped == "noreply")
    print("Accept list checks passed.")
    return
end

if arg[1] == "--account-currency-replies" then
    local snapshots = {}
    Integration.WatchAccountCurrencies(function(snapshot)
        snapshots[#snapshots + 1] = snapshot
    end)
    assert(Integration.RequestAccountCurrencies())

    -- Older replies contain only Ash, while newer replies add three pairs.
    Fire("CHAT_MSG_ADDON", "AAM0x9", "1\t1,100,200,3")
    assert(#snapshots == 1 and snapshots[1].ashSpendable == 100
        and snapshots[1].shardSpendable == nil)
    Fire("CHAT_MSG_ADDON", "AAM0x9", "1\t1,100,200,3,4,5,6,7,8,9")
    assert(#snapshots == 2 and snapshots[2].shardSpendable == 4
        and snapshots[2].essenceBanked == 7 and snapshots[2].artisanBanked == 9)

    -- The eleventh value is lifetime Ash; it must not shift the balances.
    Fire("CHAT_MSG_ADDON", "AAM0x9", "1\t@abcd\t001/002\t1,101,201,3,14,15,16,17,18,19,123456_Loadout")
    local current = snapshots[3]
    assert(#snapshots == 3 and current.ashSpendable == 101 and current.ashBanked == 201
        and current.shardSpendable == 14 and current.shardBanked == 15
        and current.essenceSpendable == 16 and current.essenceBanked == 17
        and current.artisanSpendable == 18 and current.artisanBanked == 19)
    -- A newer server adds the realm's node rank cap as a twelfth field.
    Fire("CHAT_MSG_ADDON", "AAM0x9", "1\t1,102,202,3,24,25,26,27,28,29,123456,42")
    current = snapshots[4]
    assert(#snapshots == 4 and current.ashSpendable == 102 and current.ashBanked == 202
        and current.shardSpendable == 24 and current.shardBanked == 25
        and current.essenceSpendable == 26 and current.essenceBanked == 27
        and current.artisanSpendable == 28 and current.artisanBanked == 29)
    Fire("CHAT_MSG_ADDON", "AAM0x9", "1\t1,101,201,3,14,15,16,17,18,19,123456,42,99")
    Fire("CHAT_MSG_ADDON", "AAM0x9", "1\t1,101,201,3,14,15,16,17,18,19,invalid")
    assert(#snapshots == 4, "Unrecognized headers must not overwrite balances")
    print("Account currency loadout reply checks passed.")
    return
end

if arg[1] == "--passive-project-replies" then
    local runData, runUpdates, runSnapshots
    runUpdates, runSnapshots = 0, {}
    environment.ProjectEbonhold.PlayerRunService = { GetCurrentData = function() return runData end }
    environment.ProjectEbonhold.PlayerRunUI = { UpdateData = function() runUpdates = runUpdates + 1 end }
    Integration.WatchRunCurrencies(function(snapshot) runSnapshots[#runSnapshots + 1] = snapshot end)
    local errorsBefore = #errors
    runData = "unrecognized"
    environment.ProjectEbonhold.PlayerRunUI.UpdateData()
    assert(runUpdates == 1 and #errors == errorsBefore + 1,
        "Run currency observer errors must be reported without interrupting the companion hook.")
    runData = { soulPoints = 12, soulShards = 3 }
    environment.ProjectEbonhold.PlayerRunUI.UpdateData()
    assert(runUpdates == 2 and #runSnapshots == 1
        and runSnapshots[1].soulAsh == 12 and runSnapshots[1].soulShards == 3)

    environment.ProjectEbonhold.SS.SEND_RAID_LOOT_LOCKOUTS = 71
    environment.ProjectEbonhold.SS.SEND_DUNGEON_INFO = 72
    environment.ProjectEbonhold.SS.SEND_INSTANCE_TRACKER = 73
    local loot, dungeons, activities = {}, {}, {}
    local firstListener = #frames + 1
    Integration.WatchRaidLoot(function(snapshot) loot[#loot + 1] = snapshot end)
    Integration.WatchDungeonInfo(function(hour, saved) dungeons[#dungeons + 1] = { hour, saved } end)
    Integration.WatchDungeonActivity(function(activity, changed)
        activities[#activities + 1] = { activity, changed }
    end)
    local function Receive(id, body)
        local message = tostring(id) .. "\t" .. body
        for index = firstListener, #frames do
            local frame = frames[index]
            if frame.events.CHAT_MSG_ADDON then
                frame.scripts.OnEvent(frame, "CHAT_MSG_ADDON", "AAM0x9", message)
            end
        end
    end
    Receive(71, "101:50")
    assert(#loot == 1 and loot[1].lockedUntil[101] == clock + 50)
    Receive(71, "invalid raid payload")
    Receive(71, "@malformed")
    assert(#loot == 1, "Unrecognized raid layouts and chunks must be ignored.")
    Receive(72, "1|0|Boss~30~0|Boss~0~2~0")
    assert(#dungeons == 1)
    Receive(72, "not Dungeon Info")
    assert(#dungeons == 1, "Unrecognized Dungeon Info layouts must be ignored.")
    Receive(73, "Dungeon|0|0|0|0|0|0|0|Boss~0~0")
    assert(#activities == 1 and activities[1][1].name == "Dungeon")
    Receive(73, "future tracker layout")
    assert(#activities == 1, "Unrecognized instance tracker layouts must be ignored.")
    assert(#errors == errorsBefore + 1, "Ignored companion layouts must not surface parser errors.")
    print("Passive ProjectEbonhold reply checks passed.")
    return
end

if arg[1] == "--sync-compression" then
    local packet = { accountId = "compressed-test", text = string.rep("item:12345:0:0:0", 2000) }
    local _, _, _, raw = Codec.EncodeTransferWire(packet)
    local encoder, wire = Codec.StartCompression(raw)
    repeat
        local done
        done, wire = Codec.CompressStep(encoder)
    until wire
    assert(#wire < #raw and wire:sub(1, 4) == "ASZ1")
    local decoder, restored = Codec.StartDecompression(wire)
    repeat
        local done
        done, restored = Codec.DecompressStep(decoder)
    until restored
    assert(restored.accountId == packet.accountId and restored.text == packet.text)
    for _, invalid in ipairs({ wire:sub(1, -2), wire .. "x" }) do
        ExpectError("Ashoholic received", function()
            local state, done = Codec.StartDecompression(invalid), false
            while not done do done = Codec.DecompressStep(state) end
        end)
    end
    local empty = addon.Sync.Deflate:CompressDeflate("", { level = 1 })
    assert(addon.Sync.Deflate:DecompressDeflateBounded(empty, 0) == "")
    local blocks = string.char(0, 2, 0, 253, 255) .. "ab"
        .. string.char(1, 2, 0, 253, 255) .. "cd"
    assert(addon.Sync.Deflate:DecompressDeflateBounded(blocks, 4) == "abcd")
    assert(addon.Sync.Deflate:DecompressDeflateBounded(blocks, 3) == nil)
    local output, trailing = addon.Sync.Deflate:DecompressDeflateBounded(blocks .. "x", 4)
    assert(output == "abcd" and trailing == 1)
    for _, level in ipairs({ 0, 1, 6 }) do
        local encoded = addon.Sync.Deflate:EncodeForPrint(addon.Sync.Deflate:CompressDeflate(string.rep("x", 8193), { level = level }))
        local oversized = "ASZ1" .. 8192 .. ":" .. #encoded .. ":" .. encoded
        ExpectError("invalid or oversized compressed block", function()
            Codec.DecompressStep(Codec.StartDecompression(oversized))
        end)
    end
    ExpectError("invalid compressed block", function()
        Codec.DecompressStep(Codec.StartDecompression("ASZ18193:1:x"))
    end)
    ExpectError("invalid compressed block", function()
        Codec.DecompressStep(Codec.StartDecompression("ASZ11:1:!"))
    end)
    ExpectError("empty compressed snapshot", function()
        Codec.DecompressStep(Codec.StartDecompression("ASZ1"))
    end)
    local _, _, _, maximum = Codec.EncodeTransferWire({ text = string.rep("x", 4194281) })
    local maximumState, maximumWire = Codec.StartCompression(maximum)
    repeat
        local done
        done, maximumWire = Codec.CompressStep(maximumState)
    until maximumWire
    local maximumDecoder, maximumPacket = Codec.StartDecompression(maximumWire)
    repeat
        local done
        done, maximumPacket = Codec.DecompressStep(maximumDecoder)
    until maximumPacket
    assert(#maximumPacket.text == 4194281, "The exact 4 MiB limit must round-trip compressed")
    local encodedBlock = addon.Sync.Deflate:EncodeForPrint(
        addon.Sync.Deflate:CompressDeflate(string.rep("x", 8192), { level = 1 }))
    local block = "8192:" .. #encodedBlock .. ":" .. encodedBlock
    local oversizedDecoder = Codec.StartDecompression("ASZ1" .. string.rep(block, 513))
    for _ = 1, 512 do assert(not Codec.DecompressStep(oversizedDecoder)) end
    ExpectError("invalid compressed block length", function() Codec.DecompressStep(oversizedDecoder) end)
    ExpectError("invalid compressed block length", function()
        Codec.DecompressStep(Codec.StartDecompression("ASZ11:16385:" .. string.rep("a", 16385)))
    end)
    print("Incremental compression, round-trip and bounded expansion checks passed.")
    return
end

if arg[1] == "--sync-presence" then
    local friends = {
        { "Alt", true }, { "Remote-Other Realm", 1 }, { "Offline", false }, { "Alt", false },
    }
    local guild = { { "Guildie", true }, { "Unknown", 0 } }
    local inGuild, changes = true, 0
    function environment.GetNumFriends() return #friends end
    function environment.GetFriendInfo(index)
        return friends[index][1], nil, nil, nil, friends[index][2]
    end
    function environment.IsInGuild() return inGuild end
    function environment.GetNumGuildMembers() return #guild end
    function environment.GetGuildRosterInfo(index)
        return guild[index][1], nil, nil, nil, nil, nil, nil, nil, guild[index][2]
    end
    Data.OnRosterChanged(function() changes = changes + 1 end)
    Load("AddOns/Ashoholic/Collectors/Presence.lua")
    Fire("FRIENDLIST_UPDATE")
    assert(Data.IsSyncPeerOnline(Sync.PeerKey("Alt")))
    assert(Data.IsSyncPeerOnline(Sync.PeerKey("Remote-OtherRealm")))
    assert(Data.IsSyncPeerOnline(Sync.PeerKey("Guildie")))
    assert(not Data.IsSyncPeerOnline(Sync.PeerKey("Remote")))
    assert(not Data.IsSyncPeerOnline(Sync.PeerKey("Offline")))
    assert(not Data.IsSyncPeerOnline(Sync.PeerKey("Unknown")))
    assert(changes == 1 and environment.AshoholicDB == nil,
        "Presence changes must notify the UI without creating saved data")
    Fire("GUILD_ROSTER_UPDATE")
    assert(changes == 1, "Unchanged rosters must not cause another UI refresh")
    inGuild = false
    friends[1][2], friends[2][2] = false, false
    Fire("PLAYER_GUILD_UPDATE")
    assert(not Data.IsSyncPeerOnline(Sync.PeerKey("Alt"))
        and not Data.IsSyncPeerOnline(Sync.PeerKey("Guildie")) and changes == 2,
        "Leaving a guild or losing an online observation must clear the badge")
    local snapshot = { [Sync.PeerKey("Alt")] = true }
    Data.SetOnlineSyncPeers(snapshot)
    snapshot[Sync.PeerKey("Alt")] = nil
    assert(Data.IsSyncPeerOnline(Sync.PeerKey("Alt")), "Presence snapshots must not be aliased")
    ExpectError("invalid online sync peer", function() Data.SetOnlineSyncPeers({ bad = false }) end)
    assert(#sentMessages == 0, "Passive presence collection must not send requests")
    print("Passive sync presence collection and notification checks passed.")
    return
end

if arg[1] == "--sync-availability" then
    local friends = { { "Friend", true }, { "Offline", false } }
    local systemFilter
    environment.ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
    function environment.ChatFrame_AddMessageEventFilter(event, filter)
        assert(event == "CHAT_MSG_SYSTEM")
        systemFilter = filter
    end
    local function IsFiltered(message)
        return systemFilter({}, "CHAT_MSG_SYSTEM", message)
    end
    local function NotFound(name)
        return string.format(environment.ERR_CHAT_PLAYER_NOT_FOUND_S, name)
    end
    function environment.GetNumFriends() return #friends end
    function environment.GetFriendInfo(index) return friends[index][1], nil, nil, nil, friends[index][2] end
    function environment.IsInGuild() return true end
    function environment.GetNumGuildMembers() return 1 end
    function environment.GetGuildRosterInfo()
        return "Guildie", nil, nil, nil, nil, nil, nil, nil, true
    end
    Data.Initialize()
    for _, name in ipairs({ "Friend", "Offline", "Guildie", "Horsegirl", "Silent" }) do
        Data.SetTrustedPeer(Sync.PeerKey(name), name)
    end
    Data.SetTrustedPeer(Sync.PeerKey("Horsegirl"), "Horsegirl-Realm")
    Load("AddOns/Ashoholic/Collectors/Presence.lua")
    Load("AddOns/Ashoholic/Sync/Presence.lua")
    Fire("PLAYER_LOGIN")
    assert(not IsFiltered(NotFound("Horsegirl")), "Messages before a check must remain visible.")
    assert(Data.IsKnownSyncPeer(Sync.PeerKey("Offline"))
        and not Data.IsSyncPeerOnline(Sync.PeerKey("Offline")),
        "An offline friend must still count as a known roster entry.")
    assert(Sync.CheckPresence())
    Tick(0.3)
    assert(#sentMessages == 1 and sentMessages[1].target == "Horsegirl"
        and sentMessages[1].prefix == "ASHO_PRESENCE",
        "Only peers absent from friends and guild should receive checks.")
    assert(IsFiltered(NotFound("Horsegirl")) and IsFiltered(NotFound("Horsegirl")),
        "The matching error must be filtered for every chat frame.")
    assert(not IsFiltered(NotFound("Silent")) and not IsFiltered("An unrelated system message."),
        "Other characters and system messages must remain visible.")
    local token = assert(sentMessages[1].message:match("^P:(%x+)$"))
    Fire("CHAT_MSG_ADDON", "ASHO_PRESENCE", "R:bad", "WHISPER", "Horsegirl")
    assert(not Data.IsSyncPeerResponsive(Sync.PeerKey("Horsegirl")),
        "A reply with the wrong token must not create presence.")
    Fire("CHAT_MSG_ADDON", "ASHO_PRESENCE", "R:" .. token, "WHISPER", "Horsegirl")
    assert(Data.IsSyncPeerResponsive(Sync.PeerKey("Horsegirl")))
    friends[#friends + 1] = { "Horsegirl", false }
    Fire("FRIENDLIST_UPDATE")
    assert(Data.IsKnownSyncPeer(Sync.PeerKey("Horsegirl"))
        and not Data.IsSyncPeerResponsive(Sync.PeerKey("Horsegirl")),
        "A known friend observation must take priority over an older addon reply.")
    table.remove(friends)
    Fire("FRIENDLIST_UPDATE")
    Tick(1.1)
    assert(#sentMessages == 2 and sentMessages[2].target == "Silent")
    local silentToken = assert(sentMessages[2].message:match("^P:(%x+)$"))
    Tick(8.6)
    assert(Sync.CheckPresence())
    Tick(0.2)
    assert(#sentMessages == 2, "A peer must not be checked again before the ten-second cooldown.")
    Tick(0.2)
    assert(Sync.CheckPresence())
    Tick(0.3)
    assert(#sentMessages == 3 and sentMessages[3].target == "Horsegirl",
        "An open picker must be able to re-check a peer after ten seconds.")
    local nextToken = assert(sentMessages[3].message:match("^P:(%x+)$"))
    Tick(1.1)
    Fire("CHAT_MSG_ADDON", "ASHO_PRESENCE", "R:" .. silentToken, "WHISPER", "Silent")
    assert(not Data.IsSyncPeerResponsive(Sync.PeerKey("Silent")),
        "A missing or late reply must remain unknown.")
    assert(Sync.CheckPresence())
    Tick(1.1)
    assert(#sentMessages == 4 and sentMessages[4].target == "Silent",
        "The next check must also be paced per peer.")
    Fire("CHAT_MSG_ADDON", "ASHO_PRESENCE", "P:abcd", "WHISPER", "Horsegirl")
    Tick(1.1)
    assert(#sentMessages == 5 and sentMessages[5].message == "R:abcd",
        "A trusted check must receive only an availability reply, not a sync.")
    Fire("CHAT_MSG_ADDON", "ASHO_PRESENCE", "P:abcd", "WHISPER", "Stranger")
    Tick(1.1)
    assert(#sentMessages == 5, "Untrusted characters must not receive replies.")
    Tick(60)
    assert(Data.IsSyncPeerResponsive(Sync.PeerKey("Horsegirl")),
        "A reply badge must remain while the picker is open, even without later replies.")
    assert(not IsFiltered(NotFound("Horsegirl")), "The chat filter must expire after ten seconds.")
    Data.SetTrustedPeer(Sync.PeerKey("Horsegirl"), nil)
    assert(Sync.CheckPresence())
    assert(not Data.IsSyncPeerResponsive(Sync.PeerKey("Horsegirl")),
        "Removing trust must clear a retained reply even when the transport frame is idle.")
    Data.SetTrustedPeer(Sync.PeerKey("Horsegirl"), "Horsegirl-Realm")
    Data.SetTrustedPeer(Sync.PeerKey("Newpeer"), "Newpeer")
    assert(Sync.CheckPresence())
    Sync.CancelPresenceChecks()
    Fire("CHAT_MSG_ADDON", "ASHO_PRESENCE", "R:" .. nextToken, "WHISPER", "Horsegirl")
    Tick(1.1)
    assert(not Data.IsSyncPeerResponsive(Sync.PeerKey("Horsegirl")),
        "Closing the picker must clear badges and ignore replies already in flight.")
    assert(#sentMessages == 5, "Closing the picker must cancel unsent checks.")
    assert(Sync.CheckPresence())
    Tick(1.1)
    assert(#sentMessages == 6, "A new picker opening after cooldown may check again.")
    local reopenedToken = assert(sentMessages[6].message:match("^P:(%x+)$"))
    Sync.CancelPresenceChecks()
    assert(IsFiltered(NotFound("Horsegirl")),
        "A late server error should still be filtered after the picker closes.")
    Fire("CHAT_MSG_ADDON", "ASHO_PRESENCE", "R:" .. reopenedToken, "WHISPER", "Horsegirl")
    assert(not Data.IsSyncPeerResponsive(Sync.PeerKey("Horsegirl")),
        "A reply received after closing must not restore a badge.")
    assert(Sync.CheckPresence())
    environment.ERR_CHAT_PLAYER_NOT_FOUND_S = "No se encuentra el personaje '%s'."
    Tick(1.1)
    Tick(1.1)
    for index = 7, #sentMessages do
        assert(sentMessages[index].target ~= "Horsegirl",
            "Quickly reopening the picker must retain the per-peer cooldown.")
    end
    assert(IsFiltered(NotFound("Newpeer")), "The filter must use the client's localized error format.")
    print("Trusted availability checks, cooldown and picker lifecycle passed.")
    return
end

local SELECTIVE_PROTOCOL = 4
local function SyncMask(categoryKey)
    local bits = {}
    for index, category in ipairs(Schema.SYNC_CATEGORIES) do
        bits[index] = category.key == categoryKey and "1" or "0"
    end
    return table.concat(bits)
end

if arg[1] == "--item-affix" then
    environment.ProjectEbonhold.AffixDatabase = {
        familyCount = 1, ranks = 2, roman = { "I", "II" },
        families = { [0] = { name = "Test", ranks = { { enchantId = 41 }, { enchantId = 42 } } } },
    }
    for _, link in ipairs({
        "item:100:2:0:0:0:0:42",
        "|cffaabbcc|Hitem:100:2:0:0:0:0:42:0:80|h[Test item]|h|r",
    }) do
        local affix = Integration.GetItemAffix(link)
        assert(affix.state == "known" and affix.rank == 2, "Raw and full links must use the random-property field.")
    end
    assert(Integration.GetItemAffix("item:100:0:0:0:0:0:0").state == "none")
    assert(Integration.GetItemAffix("item:100").state == "unknown")
    print("Item affix link parsing checks passed.")
    return
end

if arg[1] == "--extended-bank-packet" then
    local function U8(value) return string.char(value % 256) end
    local function U16(value) return U8(value) .. U8(math.floor(value / 256)) end
    local function U32(value)
        if value < 0 then value = value + 4294967296 end
        local bytes = {}
        for index = 1, 4 do
            bytes[index] = U8(value)
            value = math.floor(value / 256)
        end
        return table.concat(bytes)
    end
    local function Hex(bytes)
        return (string.gsub(bytes, ".", function(byte) return ("%02X"):format(string.byte(byte)) end))
    end
    local function Packet(kind, store, itemId, count, unlocked, nativeCell)
        local parts = { U8(kind), U8(unlocked == nil and 1 or unlocked), U8(kind == 0 and 1 or 0) }
        if kind == 0 then
            parts[#parts + 1] = U8(0) .. U32(555) .. U32(1) .. U8(4)
        end
        parts[#parts + 1] = U16(nativeCell and 2 or 1)
        parts[#parts + 1] = U8(20) .. U8(0) .. U32(itemId) .. U32(count)
            .. U32(2) .. U32(12) .. U32(-3) .. U8(80)
        if nativeCell then
            parts[#parts + 1] = U8(0) .. U8(1) .. U32(400) .. U32(1)
                .. U32(3) .. U32(0) .. U32(0) .. U8(100)
        end
        parts[#parts + 1] = U8(store) .. U32(0) .. U32(0) .. U8(1)
        return Hex(table.concat(parts))
    end

    local snapshots = {}
    local warbandSnapshots = {}
    assert(Integration.WatchExtendedBank(function(snapshot)
        snapshots[#snapshots + 1] = snapshot
        return true
    end))
    assert(Integration.WatchExtendedBank(function(snapshot)
        warbandSnapshots[#warbandSnapshots + 1] = snapshot
        return true
    end, 1))
    environment.ExtBank_OnPacket(Packet(1, 0, 100, 3))
    environment.ExtBank_OnPacket(Packet(1, 1, 300, 7))
    assert(#snapshots == 0 and #warbandSnapshots == 0,
        "A delta without a complete baseline must be ignored for either bank.")
    local full = Packet(0, 0, 100, 3)
    environment.ExtBank_OnPacket(full)
    assert(#snapshots == 1)
    local item = snapshots[1].containers[1].items[1]
    assert(item.itemId == 100 and item.count == 3 and item.enchant == 12
        and item.randomProperty == -3 and item.variantComplete == false
        and item.link == "item:100:12:0:0:0:0:-3",
        "Full snapshots must preserve available variant data and mark missing details.")
    environment.ExtBank_OnPacket(Packet(1, 0, 200, 5))
    assert(#snapshots == 2 and snapshots[2].containers[1].items[1].itemId == 200
        and snapshots[2].containers[1].items[1].count == 5,
        "Validated deltas should update the complete cached snapshot.")
    environment.ExtBank_OnPacket(Packet(0, 1, 300, 7))
    assert(#snapshots == 2 and #warbandSnapshots == 1
        and warbandSnapshots[1].containers[1].items[1].itemId == 300,
        "A Warband baseline must not replace the character's Extended Bank.")
    environment.ExtBank_OnPacket(Packet(1, 1, 301, 4, 0, true))
    assert(#warbandSnapshots == 2 and warbandSnapshots[2].containers[1].items[1].itemId == 301,
        "Deltas must use the stored bag baseline, even without a bag count and with a native endpoint.")
    environment.ExtBank_OnPacket(Packet(1, 1, 0, 0, 0, true))
    assert(#warbandSnapshots == 3 and #warbandSnapshots[3].containers[1].items == 0,
        "A live Warband removal must update its saved snapshot without reopening the bank.")
    environment.ExtBank_OnPacket(Packet(1, 0, 201, 6))
    assert(#snapshots == 3 and snapshots[3].containers[1].items[1].itemId == 201,
        "Switching back must retain the Extended Bank baseline.")
    environment.ExtBank_OnPacket(string.sub(full, 1, -5))
    assert(#snapshots == 3, "Malformed snapshots must not replace saved observations.")
    environment.ExtBank_OnPacket(Packet(1, 0, 400, 1))
    environment.ExtBank_OnPacket(Packet(1, 1, 400, 1))
    assert(#snapshots == 3 and #warbandSnapshots == 3,
        "Deltas after a malformed packet must wait for a new full baseline.")
    environment.ExtBank_OnPacket(Packet(0, 1, 0, 0))
    assert(#warbandSnapshots == 4 and #warbandSnapshots[4].containers[1].items == 0,
        "A complete empty Warband snapshot must replace the old contents.")
    print("Extended Bank packet baseline, delta and variant checks passed.")
    return
end

if arg[1] == "--equipment" then
    local equipped, levels = {}, {}
    local qualities = { heirloom = 7, starter = 1 }
    environment.GetItemInfo = function(link) return link, nil, qualities[link] end
    environment.UnitGUID = function() return "main-guid" end
    environment.UnitClass = function() return "Mage", "MAGE" end
    environment.UnitLevel = function() return 80 end
    environment.GetMoney = function() return 123 end
    environment.GetRealZoneText = function() return "Dalaran" end
    environment.GetInventoryItemLink = function(_, slot) return equipped[slot] end
    environment.GetInventoryItemID = function(_, slot) return equipped[slot] and slot end
    environment.GetInventoryItemTexture = function(_, slot) return equipped[slot] and "texture" end
    environment.LibStub = function(name)
        assert(name == "LibItemUpgradeInfo-1.0")
        return { GetUpgradedItemLevel = function(_, link) return levels[link] end }
    end
    environment.HEIRLOOMILVL = "Item Level"
    local originalCreateFrame = environment.CreateFrame
    environment.CreateFrame = function(kind, name, ...)
        if kind ~= "GameTooltip" then return originalCreateFrame(kind, name, ...) end
        local tooltip = NewFrame()
        function tooltip:SetOwner() end
        function tooltip:SetHyperlink(link)
            assert(link == "heirloom", "Ordinary gear must not require a heirloom tooltip scan.")
            environment.AshoholicEquipmentScanTextLeft2 = {
                GetText = function() return "Item Level 160" end,
            }
        end
        function tooltip:NumLines() return 2 end
        return tooltip
    end
    for slot = 1, 18 do
        if slot ~= 4 and slot ~= 17 then equipped[slot] = "gear" .. slot; levels[equipped[slot]] = 200 end
    end
    levels[equipped[1]] = nil
    Load("AddOns/Ashoholic/Collectors/Character.lua")
    Fire("ADDON_LOADED", "Ashoholic")
    Fire("PLAYER_LOGIN")
    Tick(1)
    assert(Data.GetRoster()[1].characters[1].itemLevel == nil, "Uncached gear must not produce an average")
    levels[equipped[1]] = 200
    Tick(1)
    assert(Data.GetRoster()[1].characters[1].itemLevel == nil, "Wait for a stable second equipment scan")
    clock = 1001
    Tick(1)
    local character = Data.GetRoster()[1].characters[1]
    assert(character.itemLevel == 200 and character.itemLevelUpdatedAt == 1001
        and character.itemLevelSource == "Equipped gear")
    Data.SaveCharacterActivities("Realm", "Main", "main-guid", {
        cacheProgress = 1, cacheRequired = 9, cachesOpened = 0, equippedItemLevel = 210,
        dailyResetAt = 2000, weeklyResetAt = 3000, quests = {}, updatedAt = 1002,
    })
    character = Data.GetRoster()[1].characters[1]
    assert(character.itemLevel == 210 and character.itemLevelUpdatedAt == 1002
        and character.itemLevelSource == "Call Board")
    equipped[1], levels.starter = "starter", 1
    assert(Integration.ReadEquippedItemLevel() == 187,
        "Ordinary level-1 gear must count as level 1 in the average.")
    equipped[1], levels.heirloom = "heirloom", 1
    equipped[17], levels.offhand = "offhand", 220
    Fire("PLAYER_EQUIPMENT_CHANGED")
    Tick(1)
    clock = 1003
    Tick(1)
    character = Data.GetRoster()[1].characters[1]
    assert(character.itemLevel == 198 and character.itemLevelUpdatedAt == 1003
        and character.activities.equippedItemLevel == 210 and character.activities.updatedAt == 1002,
        "Gear updates must not change the independent Call Board observation")
    local packet = Data.ExportCurrentAccount()
    assert(packet.account.realms.Realm.Main.equipment.itemLevel == 198)
    local detailsOnly = Data.ExportCurrentAccount(SyncMask("basics"))
    assert(detailsOnly.account.realms.Realm.Main.equipment.itemLevel == 198
        and not detailsOnly.account.realms.Realm.Main.activities)
    Data.SaveCharacterEquipment("Realm", "Main", "main-guid", { itemLevel = 100, updatedAt = 1000 })
    assert(Data.GetRoster()[1].characters[1].itemLevel == 198, "Older equipment must not overwrite newer gear")
    ExpectError("positive item level", function()
        Data.SaveCharacterEquipment("Realm", "Main", "main-guid", { itemLevel = 0, updatedAt = 1004 })
    end)
    local legacy = Codec.Decode(Codec.Encode(packet))
    legacy.schemaVersion, legacy.accountId = 18, "legacy-equipment"
    legacy.account.realms.Realm.Main.equipment = nil
    assert(Data.ImportAccount(legacy), "Schema 18 Full packets must retain their Call Board observations")
    local oldFull = Codec.Decode(Codec.Encode(packet))
    oldFull.schemaVersion, oldFull.accountId = 20, "schema20-equipment"
    assert(Data.ImportAccount(oldFull), "Schema 20 Full packets must remain importable")
    local imported = Codec.Decode(Codec.Encode(packet))
    imported.accountId = "other-equipment"
    assert(Data.ImportAccount(imported))
    local other
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "other-equipment" then other = account.characters[1] end
    end
    assert(other and other.itemLevel == 198 and other.activities.equippedItemLevel == 210)
    imported.account.realms.Realm.Main.equipment = { itemLevel = 150, updatedAt = 1000 }
    imported.account.realms.Realm.Main.activities.equippedItemLevel = 230
    imported.account.realms.Realm.Main.activities.updatedAt = 1004
    assert(Data.ImportAccount(imported))
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "other-equipment" then other = account.characters[1] end
    end
    assert(other.itemLevel == 230 and other.itemLevelUpdatedAt == 1004
        and other.itemLevelSource == "Call Board", "Sync must merge equipment and boards independently")
    imported.account.realms.Realm.Main.equipment.itemLevel = 0
    ExpectError("invalid shared item level", function() Data.ImportAccount(imported) end)
    print("Equipment observation, freshness and sync checks passed.")
    return
end

if arg[1] == "--character-notes" then
    Data.Initialize()
    local accountId = Data.GetLocalAccountId()
    local function Basics(guid)
        return { guid = guid, class = "MAGE", level = 80, gold = 100, location = "Dalaran" }
    end
    local function Character(id, name)
        for _, account in ipairs(Data.GetRoster()) do
            if account.id == id then
                for _, character in ipairs(account.characters) do
                    if character.name == name then return character end
                end
            end
        end
    end
    Data.SetCurrentCharacter("Realm", "Main", "main-guid")
    Data.SaveCharacterBasics("Realm", "Main", Basics("main-guid"))
    Data.SaveCharacterBasics("Realm", "Alt", Basics("alt-guid"))

    local unicode = string.char(195, 164)
    local fourByte = string.char(240, 159, 152, 128)
    assert(Data.ValidateCharacterNote(string.rep(unicode, 256)) == nil)
    assert(Data.ValidateCharacterNote(string.rep(unicode, 257)))
    assert(Data.ValidateCharacterNote(string.rep(fourByte, 256)) == nil)
    assert(Data.ValidateCharacterNote(string.rep(fourByte, 257)))
    assert(Data.ValidateCharacterNote(string.rep("x", 256)) == nil)
    assert(Data.ValidateCharacterNote(string.rep("x", 257)))
    assert(Data.ValidateCharacterNote(string.char(192, 128)))
    assert(Data.ValidateCharacterNote(string.char(237, 160, 128)))
    assert(Data.ValidateCharacterNote(string.char(244, 144, 128, 128)))
    ExpectError("current account", function()
        Data.SaveCharacterNote("other", "Realm", "Alt", "alt-guid", "No")
    end)
    ExpectError("identity changed", function()
        Data.SaveCharacterNote(accountId, "Realm", "Alt", "wrong-guid", "No")
    end)
    Data.SaveCharacterNote(accountId, "Realm", "Alt", "alt-guid", "Keep | this\nnote")
    local old = Codec.Decode(Codec.Encode(Data.ExportCurrentAccount()))
    assert(old.account.characterNotes["alt-guid"].text == "Keep | this\nnote")
    assert(Character(accountId, "Alt").note == "Keep | this\nnote")

    Data.RemoveCharacter(accountId, "Realm", "Alt", "alt-guid")
    assert(Data.ExportCurrentAccount().account.characterNotes["alt-guid"].text == "Keep | this\nnote")
    Data.SetCurrentCharacter("Realm", "Alt", "alt-guid")
    Data.SaveCharacterBasics("Realm", "Alt", Basics("alt-guid"))
    assert(Character(accountId, "Alt").note == "Keep | this\nnote")
    Data.SetCurrentCharacter("Realm", "Alt", "new-guid")
    Data.SaveCharacterBasics("Realm", "Alt", Basics("new-guid"))
    assert(Character(accountId, "Alt").note == nil, "A new GUID must not inherit the note")
    Data.SetCurrentCharacter("Realm", "Alt", "alt-guid")
    Data.SaveCharacterBasics("Realm", "Alt", Basics("alt-guid"))

    Data.SaveCharacterNote(accountId, "Realm", "Alt", "alt-guid", "")
    local cleared = Data.ExportCurrentAccount()
    assert(cleared.account.characterNotes["alt-guid"].text == "")
    assert(cleared.account.characterNotes["alt-guid"].revision == 2)
    Data.ImportAccount(old)
    assert(Character(accountId, "Alt").note == nil, "Old snapshots must not undo a clear")
    local remoteOld = Codec.Decode(Codec.Encode(old))
    local remoteClear = Codec.Decode(Codec.Encode(cleared))
    remoteOld.accountId, remoteClear.accountId = "remote-clear", "remote-clear"
    Data.ImportAccount(remoteOld)
    Data.ImportAccount(remoteClear)
    Data.ImportAccount(remoteOld)
    assert(Character("remote-clear", "Alt").note == nil, "A synced clear must resist old snapshots")

    local first = Codec.Decode(Codec.Encode(old))
    local second = Codec.Decode(Codec.Encode(old))
    first.account.characterNotes["alt-guid"].text = "A"
    second.account.characterNotes["alt-guid"].text = "Z"
    first.accountId, second.accountId = "remote-a", "remote-a"
    Data.ImportAccount(first)
    Data.ImportAccount(second)
    Data.ImportAccount(first)
    assert(Character("remote-a", "Alt").note == "Z")
    first.accountId, second.accountId = "remote-b", "remote-b"
    Data.ImportAccount(second)
    Data.ImportAccount(first)
    assert(Character("remote-b", "Alt").note == "Z")
    local invalid = Codec.Decode(Codec.Encode(second))
    invalid.account.characterNotes["alt-guid"].text = string.rep("x", 257)
    invalid.account.realms.Realm.Alt.basics.level = 12
    invalid.account.realms.Realm.Alt.basics.updatedAt = clock + 1
    ExpectError("invalid character note", function() Data.ImportAccount(invalid) end)
    assert(Character("remote-b", "Alt").level == 80)
    local legacy = Codec.Decode(Codec.Encode(old))
    legacy.schemaVersion, legacy.accountId, legacy.account.characterNotes = 12, "legacy", nil
    Data.ImportAccount(legacy)
    assert(Character("legacy", "Alt").note == nil)
    print("Character notes and sync checks passed.")
    return
end

if arg[1] == "--character-deletion" then
    Data.Initialize()
    local accountId = Data.GetLocalAccountId()
    Data.SetCurrentCharacter("Realm", "Main", "main-guid")
    local function Basics(guid)
        return { guid = guid, class = "MAGE", level = 80, gold = 100, location = "Dalaran" }
    end
    Data.SaveCharacterBasics("Realm", "Main", Basics("main-guid"))
    Data.SaveCharacterBasics("Realm", "Alt", Basics("alt-guid"))
    Data.SaveCharacterRun("Realm", "Alt", "alt-guid", { soulAsh = 50, soulShards = 2, updatedAt = clock })
    local old = Codec.Decode(Codec.Encode(Data.ExportCurrentAccount()))

    ExpectError("currently played", function()
        Data.RemoveCharacter(accountId, "Realm", "Main", "main-guid")
    end)
    ExpectError("current account", function()
        Data.RemoveCharacter("other", "Realm", "Alt", "alt-guid")
    end)
    ExpectError("identity changed", function()
        Data.RemoveCharacter(accountId, "Realm", "Alt", "other-guid")
    end)
    Data.RemoveCharacter(accountId, "Realm", "Alt", "alt-guid")
    local deleted = Codec.Decode(Codec.Encode(Data.ExportCurrentAccount()))
    assert(deleted.account.characterRevisions["alt-guid"].deleted)
    assert(deleted.account.realms.Realm.Alt == nil)

    old.accountId, deleted.accountId = "remote-account", "remote-account"
    Data.ImportAccount(old)
    Data.ImportAccount(deleted)
    local function RemoteCharacter()
        for _, account in ipairs(Data.GetRoster()) do
            if account.id == "remote-account" then
                for _, character in ipairs(account.characters) do
                    if character.name == "Alt" then return character end
                end
            end
        end
    end
    assert(RemoteCharacter() == nil)
    old.schemaVersion = 11
    Data.ImportAccount(old)
    assert(RemoteCharacter() == nil, "An old export must not resurrect a removed character")

    -- Restore in the same second as removal; revisions distinguish the two.
    Data.SetCurrentCharacter("Realm", "Alt", "alt-guid")
    Data.SaveCharacterBasics("Realm", "Alt", Basics("alt-guid"))
    local restored = Codec.Decode(Codec.Encode(Data.ExportCurrentAccount()))
    assert(restored.account.characterRevisions["alt-guid"].revision == 2)
    assert(restored.account.characterRevisions["alt-guid"].deleted == false)
    assert(restored.account.realms.Realm.Alt.run == nil)
    restored.accountId = "remote-account"
    Data.ImportAccount(restored)
    assert(RemoteCharacter() and RemoteCharacter().runAsh == nil)
    Data.ImportAccount(old)
    Data.ImportAccount(deleted)
    assert(RemoteCharacter() and RemoteCharacter().runAsh == nil)
    local oldFork = Codec.Decode(Codec.Encode(restored))
    oldFork.account.characterRevisions["alt-guid"].updatedAt = clock - 1
    oldFork.account.characterRevisions["alt-guid"].revision = 99
    oldFork.account.realms.Realm.Alt.run = { soulAsh = 999, soulShards = 2, updatedAt = clock }
    Data.ImportAccount(oldFork)
    assert(RemoteCharacter().runAsh == nil, "An older fork must not override a newer deletion or restoration")

    -- A new character reusing the name is not blocked by the old GUID.
    local oldOther = Codec.Decode(Codec.Encode(old))
    local deletedOther = Codec.Decode(Codec.Encode(deleted))
    oldOther.accountId, deletedOther.accountId = "remote-recreated", "remote-recreated"
    Data.ImportAccount(oldOther)
    Data.ImportAccount(deletedOther)
    local replacement = Codec.Decode(Codec.Encode(oldOther))
    replacement.account.realms.Realm.Alt.basics.guid = "new-guid"
    replacement.account.realms.Realm.Alt.basics.updatedAt = clock + 1
    replacement.account.realms.Realm.Alt.run = nil
    Data.ImportAccount(replacement)
    Data.ImportAccount(oldOther)
    local replacementGuid
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "remote-recreated" then
            for _, character in ipairs(account.characters) do
                if character.name == "Alt" then replacementGuid = character.guid end
            end
        end
    end
    assert(replacementGuid == "new-guid")

    -- A newer deletion from another copy cannot remove the active character.
    Data.SaveCharacterRun("Realm", "Alt", "alt-guid", { soulAsh = 7, soulShards = 2, updatedAt = clock })
    local activeDeletion = Codec.Decode(Codec.Encode(deleted))
    activeDeletion.accountId = accountId
    activeDeletion.account.characterRevisions["alt-guid"].revision = 3
    Data.ImportAccount(activeDeletion)
    local active = Data.ExportCurrentAccount()
    assert(active.account.characterRevisions["alt-guid"].revision == 4)
    assert(active.account.characterRevisions["alt-guid"].deleted == false)
    assert(active.account.realms.Realm.Alt.basics.guid == "alt-guid")
    assert(active.account.realms.Realm.Alt.run == nil)

    local invalid = Codec.Decode(Codec.Encode(restored))
    invalid.account.characterRevisions["alt-guid"].revision = 0
    ExpectError("invalid character revision", function() Data.ImportAccount(invalid) end)
    invalid = Codec.Decode(Codec.Encode(restored))
    invalid.account.characterRevisions["alt-guid"].deleted = true
    ExpectError("removed character", function() Data.ImportAccount(invalid) end)
    assert(RemoteCharacter() and RemoteCharacter().runAsh == nil)
    print("Character deletion and sync checks passed.")
    return
end

if arg[1] == "--trial-leaderboard" then
    local listener, events, requests, shouldFail = nil, {}, {}, false
    local trials = {
        TYPE = { CHAMPION = 1, CRUSADER = 3 },
        CLASS_ORDER = { 1, 8 }, CLASS_TOKEN = { [1] = "WARRIOR", [8] = "MAGE" },
        CLASS_NAME = { [1] = "Warrior", [8] = "Mage" },
        MyClassId = function() return 8 end,
        OnChanged = function(callback) listener = callback end,
        RequestBoard = function(trial, classId)
            if shouldFail then error("request failed") end
            requests[#requests + 1] = { trial, classId }
        end,
    }
    environment.ProjectEbonhold.Trials = trials
    environment.ProjectEbonholdTrialBoard = NewFrame()
    environment.ProjectEbonholdTrialBoard:Hide()
    local options = assert(Integration.TrialBoardOptions(function(event, board, at)
        events[#events + 1] = { event, board, at }
    end))
    assert(options.playerClass == 8 and #options.classes == 2 and #requests == 0)
    assert(Integration.RequestTrialBoard(1, 8))
    assert(not Integration.RequestTrialBoard(1, 8))
    environment.ProjectEbonholdTrialBoard:Show()
    listener("board", { trial = 1, classFilter = 8, rows = {} })
    assert(not environment.ProjectEbonholdTrialBoard:IsShown() and events[1][1] == "board")

    environment.ProjectEbonholdTrialBoard:Show()
    assert(Integration.RequestTrialBoard(3))
    listener("board", { trial = 3, rows = {} })
    assert(environment.ProjectEbonholdTrialBoard:IsShown())
    environment.ProjectEbonholdTrialBoard:Hide()
    assert(Integration.RequestTrialBoard(1, 8))
    trials.RequestBoard(1, 8)
    environment.ProjectEbonholdTrialBoard:Show()
    listener("board", { trial = 1, classFilter = 8, rows = {} })
    assert(environment.ProjectEbonholdTrialBoard:IsShown())
    environment.ProjectEbonholdTrialBoard:Hide()
    assert(Integration.RequestTrialBoard(1, 8))
    listener("board", { trial = 1, classFilter = 1, rows = {} })
    Tick(15)
    assert(events[#events][1] == "timeout")
    assert(Integration.RequestTrialBoard(3))
    listener("board", { trial = 3, rows = {} })
    assert(events[#events][1] == "board")
    shouldFail = true
    local ok, problem = Integration.RequestTrialBoard(3)
    assert(not ok and problem:find("request failed", 1, true))
    shouldFail = false
    assert(Integration.RequestTrialBoard(3))
    listener("board", { trial = 3, rows = {} })
    print("Trial leaderboard integration checks passed.")
    return
end

local function CurrentAccount()
    for _, account in ipairs(Data.GetRoster()) do
        if account.isCurrent then return account end
    end
    error("Current account not found")
end

local function MainCharacter()
    for _, character in ipairs(CurrentAccount().characters) do
        if character.name == "Main" then return character end
    end
    error("Main character not found")
end

-- 1. Version 7 renames the dashboard's "mock" window options to "window" in
-- the dashboard state and every saved profile, dropping malformed values.
local loginWindow = { openLogin = true, combatHide = false, lockWindow = true, escClose = true }
local keptWindow = { openLogin = false, combatHide = true, lockWindow = false, escClose = false }
environment.AshoholicDB = {
    schemaVersion = 6,
    myAccountId = "account",
    accounts = { account = { name = "Account", realms = {} } },
    settings = {
        sync = { ashoholicOfflineExport = "legacy-snapshot", peers = {} },
        ui = {
            dashboard = { state = { tab = "Roster", mock = loginWindow } },
            profiles = {
                saved = {
                    Moved = { options = { mock = { openLogin = false, combatHide = true, lockWindow = false, escClose = true } } },
                    Kept = { options = { mock = { openLogin = true }, window = keptWindow } },
                    Malformed = { options = { mock = "broken", window = true } },
                    Replaced = { options = { mock = { escClose = false }, window = "broken" } },
                    NoOptions = {},
                    NotATable = "broken",
                },
                characters = {},
            },
        },
    },
}
Data.Initialize()
local database = environment.AshoholicDB
assert(database.schemaVersion == Schema.VERSION)
local dashboardState = database.settings.ui.dashboard.state
assert(dashboardState.mock == nil and dashboardState.window == loginWindow and dashboardState.tab == "Roster")
local profiles = database.settings.ui.profiles.saved
assert(profiles.Moved.options.mock == nil and profiles.Moved.options.window.combatHide == true)
assert(profiles.Kept.options.mock == nil and profiles.Kept.options.window == keptWindow)
assert(profiles.Malformed.options.mock == nil and profiles.Malformed.options.window == nil)
assert(profiles.Replaced.options.mock == nil and profiles.Replaced.options.window.escClose == false)
assert(next(profiles.NoOptions) == nil and profiles.NotATable == "broken")
assert(database.accounts.account.name == "Account")
assert(database.settings.sync.ashoholicOfflineExport == "legacy-snapshot",
    "Disabling offline merge must not delete existing saved exports")
-- Missing or unexpected tables on the way are normal and never an error.
for _, settings in ipairs({
    {}, { ui = {} }, { ui = "broken" }, { ui = { dashboard = {}, profiles = {} } },
    { ui = { dashboard = { state = "broken" }, profiles = { saved = "broken" } } },
}) do
    local old = { schemaVersion = 6, accounts = {}, settings = settings }
    Schema.Migrate(old)
    assert(old.schemaVersion == Schema.VERSION)
end
local packetShaped = { schemaVersion = 6, accounts = {} }
Schema.Migrate(packetShaped)
assert(packetShaped.schemaVersion == Schema.VERSION)
local brokenRaidMigration = { schemaVersion = 3, accounts = { a = { realms = { Realm = {
    { raids = { looted = { [1] = true }, resetAt = 123 } },
    { raids = { looted = { [2] = false }, resetAt = 456 } },
} } } } }
ExpectError("invalid raid encounter", function() Schema.Migrate(brokenRaidMigration) end)
local preservedRaid = brokenRaidMigration.accounts.a.realms.Realm[1].raids
assert(brokenRaidMigration.schemaVersion == 3 and preservedRaid.looted[1] == true
    and preservedRaid.lockedUntil == nil and preservedRaid.resetAt == 123,
    "A failed raid migration must not partially update earlier characters.")

-- Theme icons move into profiles, while existing theme snapshots drop them.
local oldTheme = { options = { iconStyle = "text", classIcons = false, logo = "old-logo" } }
local oldProfile = { appearance = { options = {
    iconStyle = "large", classIcons = false, classIconSize = 20, statusStyle = "icons", logo = "profile-logo",
} }, options = { iconStyle = "text" } }
local oldIcons = { schemaVersion = 10, accounts = {}, settings = { ui = {
    dashboard = { appearance = { options = { classIcons = true } }, customThemes = { { appearance = oldTheme } } },
    profiles = { saved = { Existing = oldProfile } },
} } }
Schema.Migrate(oldIcons)
assert(oldIcons.schemaVersion == Schema.VERSION and oldTheme.options.iconStyle == nil and oldTheme.options.classIcons == nil)
assert(oldIcons.settings.ui.dashboard.appearance.options.classIcons == nil)
assert(oldProfile.options.iconStyle == nil and oldProfile.options.currencyIcons == false
    and oldProfile.options.currencyIconSize == 16 and oldProfile.options.classIcons == false)
assert(oldProfile.options.classIconSize == 20 and oldProfile.options.statusStyle == "icons")
assert(oldProfile.options.logo == "profile-logo" and oldProfile.appearance.options.logo == nil)

-- Version 22 preserves the appearance of each old currency icon choice.
local oldCurrency = { schemaVersion = 21, accounts = {}, settings = { ui = {
    dashboard = { state = { iconStyle = "large" } },
    profiles = { saved = {
        Normal = { options = { iconStyle = "icons" } },
        Hidden = { options = { iconStyle = "text" } },
        Legacy = { appearance = { options = { iconStyle = "large" } } },
        Existing = { options = { iconStyle = "large", currencyIcons = false, currencyIconSize = 19 } },
        Missing = {}, Broken = "bad",
    } },
} } }
Schema.Migrate(oldCurrency)
local currencyState, currencyProfiles = oldCurrency.settings.ui.dashboard.state, oldCurrency.settings.ui.profiles.saved
assert(currencyState.iconStyle == nil and currencyState.currencyIcons and currencyState.currencyIconSize == 22)
assert(currencyProfiles.Normal.options.currencyIcons and currencyProfiles.Normal.options.currencyIconSize == 16)
assert(not currencyProfiles.Hidden.options.currencyIcons and currencyProfiles.Hidden.options.currencyIconSize == 16)
assert(currencyProfiles.Legacy.options.currencyIcons and currencyProfiles.Legacy.options.currencyIconSize == 22)
assert(not currencyProfiles.Existing.options.currencyIcons and currencyProfiles.Existing.options.currencyIconSize == 19)
assert(currencyProfiles.Missing.options == nil and currencyProfiles.Broken == "bad")
if arg[1] == "--currency-icons" then
    local packet = { schemaVersion = 21, accountId = "old-peer",
        account = { name = "Old peer", realms = {} } }
    assert(Data.ImportAccount(packet), "A full schema 21 account must remain importable")
    print("Currency icon migration and older full-sync checks passed.")
    return
end

-- Sidebar preferences are local and optional in databases from version 17.
local oldSidebar = { schemaVersion = 17, accounts = {}, settings = { ui = {
    dashboard = { state = { tab = "Trials" } },
} } }
Schema.Migrate(oldSidebar)
assert(oldSidebar.schemaVersion == Schema.VERSION)
assert(oldSidebar.settings.ui.dashboard.state.tab == "Trials")
assert(oldSidebar.settings.ui.dashboard.state.sidebarSide == nil)

if arg[1] == "--dashboard-window" then
    assert(Data.GetRosterWindow() == nil)
    Data.SaveRosterPosition("TOPLEFT", 22, -33)
    local old = { schemaVersion = 16, accounts = {}, settings = { ui = {
        roster = { position = { point = "TOPLEFT", x = 22, y = -33 } },
    } } }
    Schema.Migrate(old)
    assert(old.schemaVersion == Schema.VERSION and old.settings.ui.roster.window == nil)
    assert(old.settings.ui.roster.position.x == 22)
    local geometry = { width = 1450, height = 800, point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = 20, y = 40 }
    Data.SaveRosterWindow(geometry)
    geometry.width = 1600
    local saved = Data.GetRosterWindow()
    assert(saved.width == 1450 and saved.relativePoint == "BOTTOMLEFT")
    saved.width = 1700
    assert(Data.GetRosterWindow().width == 1450)
    for _, change in ipairs({
        { "width", 1319 }, { "height", 719 }, { "width", math.huge },
        { "x", 0 / 0 }, { "point", "invalid" }, { "relativePoint", "invalid" },
    }) do
        local invalid = Data.GetRosterWindow()
        invalid[change[1]] = change[2]
        ExpectError("invalid dashboard window geometry", function() Data.SaveRosterWindow(invalid) end)
        assert(Data.GetRosterWindow().width == 1450)
    end
    assert(Data.GetRosterPosition().x == 22)
    assert(Data.ExportCurrentAccount().settings == nil)
    print("Dashboard geometry validation and migration checks passed.")
    return
end

if arg[1] == "--settings-window" then
    assert(Data.GetSettingsWindow() == nil)
    local geometry = { width = 1120, height = 780, point = "TOPLEFT", relativePoint = "TOPLEFT", x = 20, y = -40 }
    Data.SaveSettingsWindow(geometry)
    geometry.width = 1200
    local saved = Data.GetSettingsWindow()
    assert(saved.width == 1120 and saved.height == 780 and saved.y == -40)
    saved.width = 1400
    assert(Data.GetSettingsWindow().width == 1120, "Geometry reads and writes must return independent copies")
    for _, change in ipairs({
        { "width", 899 }, { "height", 599 }, { "width", math.huge },
        { "x", 0 / 0 }, { "y", -math.huge }, { "point", "invalid" }, { "relativePoint", "invalid" },
    }) do
        local invalid = Data.GetSettingsWindow()
        invalid[change[1]] = change[2]
        ExpectError("invalid Settings window geometry", function() Data.SaveSettingsWindow(invalid) end)
        assert(Data.GetSettingsWindow().width == 1120, "Rejected geometry must not replace saved data")
    end
    local old = { schemaVersion = 15, accounts = {}, settings = { ui = { dashboard = { state = { tab = "Roster" } } } } }
    Schema.Migrate(old)
    assert(old.schemaVersion == Schema.VERSION and old.settings.ui.settingsWindow == nil)
    assert(old.settings.ui.dashboard.state.tab == "Roster")
    assert(Data.ExportCurrentAccount().settings == nil, "Window geometry must not enter character sync")
    print("Settings geometry persistence, validation and migration checks passed.")
    return
end

if arg[1] == "--item-window" then
    assert(Data.GetItemWindow("inventory") == nil and Data.GetItemWindow("equipment") == nil)
    local geometry = {
        width = 850, height = 650, point = "TOPLEFT", relativePoint = "TOPLEFT", x = 20, y = -40,
    }
    Data.SaveItemWindow("inventory", geometry)
    geometry.width = 900
    local saved = Data.GetItemWindow("inventory")
    assert(saved.width == 850 and saved.height == 650 and saved.y == -40)
    saved.width = 1000
    assert(Data.GetItemWindow("inventory").width == 850)
    Data.SaveItemWindow("equipment", {
        width = 1120, height = 710, point = "CENTER", relativePoint = "CENTER", x = 0, y = 0,
        statsVisible = false,
    })
    assert(Data.GetItemWindow("equipment").statsVisible == false,
        "Equipment stats-panel visibility should persist independently of geometry")
    for _, change in ipairs({
        { "width", 639 }, { "height", 479 }, { "width", math.huge },
        { "x", 0 / 0 }, { "y", -math.huge }, { "point", "invalid" },
    }) do
        local invalid = Data.GetItemWindow("inventory")
        invalid[change[1]] = change[2]
        ExpectError("invalid Inventory window geometry", function() Data.SaveItemWindow("inventory", invalid) end)
        assert(Data.GetItemWindow("inventory").width == 850)
    end
    ExpectError("unknown item window", function() Data.GetItemWindow("unknown") end)
    local old = { schemaVersion = 24, accounts = {}, settings = { ui = {} } }
    Schema.Migrate(old)
    assert(old.schemaVersion == Schema.VERSION and old.settings.ui.itemWindows == nil)
    assert(Data.ExportCurrentAccount().settings == nil, "Item window geometry must not enter character sync")
    print("Item window geometry validation and migration checks passed.")
    return
end

-- 2. Call Board observations: new optional fields, and a quest Ashoholic
-- cannot identify is skipped instead of discarding the whole board.
Data.SaveCharacterBasics("Realm", "Main", {
    guid = "main-guid", class = "MAGE", level = 80, gold = 100, location = "Dalaran",
})
local rosterChanges = 0
Data.OnRosterChanged(function() rosterChanges = rosterChanges + 1 end)

if arg[1] == "--stats" then
    local snapshot = {
        kind = "latest",
        values = {
            Base = { Strength = 120, Armor = 1600 },
            Melee = { Damage = "100-140", Crit = 8.25 },
            Defenses = { Armor = 562, Versatility = 296, Mastery = 263 },
            Resistances = { Fire = 12 },
        },
        updatedAt = clock,
    }
    Data.SaveCharacterStats("Realm", "Main", "main-guid", snapshot)
    snapshot.values.Base.Strength = 1
    local own
    for _, account in ipairs(Data.GetRoster()) do
        if account.isCurrent then own = account.characters[1] end
    end
    assert(own.stats.kind == "latest" and own.stats.values.Base.Strength == 120
        and own.stats.values.Melee.Damage == "100-140",
        "Stats snapshots should retain copied values, ranges and latest-observed labeling")
    local packet = Data.ExportCurrentAccount(SyncMask("gear"))
    packet.accountId = "stats-remote"
    Data.ImportAccount(packet)
    local imported
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "stats-remote" then imported = account.characters[1] end
    end
    assert(imported.stats.values.Base.Armor == 1600 and imported.stats.values.Resistances.Fire == 12
        and imported.stats.values.Defenses.Versatility == 296 and imported.stats.values.Defenses.Mastery == 263,
        "Equipment selective sync should include validated stats")
    for _, oldVersion in ipairs({ 31, 32 }) do
        local oldPacket = Data.ExportCurrentAccount()
        oldPacket.schemaVersion, oldPacket.accountId = oldVersion, "legacy-stats-" .. oldVersion
        local oldStats = oldPacket.account.realms.Realm.Main.stats
        oldStats.values.Defenses = { Armor = 562, Defense = 400, Resilience = 263 }
        assert(Data.ImportAccount(oldPacket), "Older Full sync packets must migrate.")
        local oldCharacter
        for _, account in ipairs(Data.GetRoster()) do
            if account.id == oldPacket.accountId then oldCharacter = account.characters[1] end
        end
        local defenses = oldCharacter.stats.values.Defenses
        assert(defenses.Armor == 562 and defenses.Versatility == nil and defenses.Mastery == nil
            and defenses.Defense == nil and defenses.Resilience == nil
            and oldCharacter.stats.updatedAt == oldStats.updatedAt,
            "Legacy Defense and Resilience must not be relabeled as Ebonhold ratings.")
        assert(oldStats.values.Defenses.Defense == 400,
            "Migrating a sync packet must not mutate the caller's packet.")
    end
    local oldDatabase = { schemaVersion = 32, accounts = { a = { realms = { R = { C = {
        stats = { kind = "latest", updatedAt = 100, values = { Defenses = { Defense = 400, Resilience = 263 } } },
    } } } } } }
    Schema.Migrate(oldDatabase)
    assert(oldDatabase.schemaVersion == Schema.VERSION and oldDatabase.accounts.a.realms.R.C.stats == nil,
        "A legacy stats snapshot containing only obsolete values must become unobserved.")
    local invalid = {
        kind = "latest", values = { UnknownSection = { Value = 1 } }, updatedAt = clock,
    }
    ExpectError("unknown character stats section", function()
        Data.SaveCharacterStats("Realm", "Main", "main-guid", invalid)
    end)
    print("Latest-observed stats validation, roster projection and selective sync checks passed.")
    return
end

if arg[1] == "--item-details" then
    local link = "|Hitem:12345:0:0:0|h[Unresolved item]|h"
    Data.SaveCharacterItemContainers("Realm", "Main", "main-guid", "bags", {
        updatedAt = 900, containers = {
            { bag = 0, slots = 1, freeSlots = 0, bagIcon = "bag-icon", items = {
                { slot = 1, itemId = 12345, count = 1, link = link, icon = "item-icon", unique = false, soulbound = false },
            } },
        },
    })
    local observed = Data.GetRoster()[1].characters[1].bags.containers[1].items[1]
    assert(observed.unique == false and observed.soulbound == false, "Observed negative flags must survive storage.")
    rosterChanges = 0
    local updated = Data.SaveItemDetails(link, {
        name = "Resolved item", quality = 3, itemLevel = 42, maxStack = 1,
        itemType = "Armor", itemSubType = "Cloth", equipLoc = "INVTYPE_HEAD",
        unique = true,
    })
    assert(updated == 1 and rosterChanges == 1)
    local character = Data.GetRoster()[1].characters[1]
    assert(character.bags.containers[1].bagIcon == "bag-icon", "Bag icons must survive validated storage.")
    local item = character.bags.containers[1].items[1]
    assert(item.name == "Resolved item" and item.maxStack == 1 and item.itemInfoUpdatedAt == 1000)
    assert(item.unique == true and item.soulbound == false, "Link metadata must never overwrite instance binding.")
    local cached = Data.GetCachedItemDetails(link)
    assert(cached.name == "Resolved item" and cached.unique == true and cached.soulbound == nil,
        "Manual icons can read cached metadata without exposing instance binding.")
    cached.name = "Changed outside Data"
    assert(Data.GetCachedItemDetails(link).name == "Resolved item", "Cache readers must not expose mutable internal records.")
    assert(character.bags.updatedAt == 900, "Metadata lookup must not refresh inventory observation time")
    local invalid = pcall(Data.SaveItemDetails, link, { maxStack = 0 })
    assert(not invalid, "Invalid item metadata must be rejected")
    assert(not pcall(Data.SaveItemDetails, link, { unique = "yes" }), "Uniqueness must be validated without an equipment-location field.")
    assert(not pcall(Data.SaveItemDetails, link, { soulbound = true }), "Binding cannot be saved as link-level metadata.")
    local packet = Data.ExportCurrentAccount()
    packet.accountId = "bag-icon-peer"
    Data.ImportAccount(packet)
    local imported
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "bag-icon-peer" then imported = account end
    end
    assert(imported.characters[1].bags.containers[1].bagIcon == "bag-icon",
        "Bag icons must survive account sync.")
    assert(imported.characters[1].bags.containers[1].items[1].unique == true
        and imported.characters[1].bags.containers[1].items[1].soulbound == false, "Optional flags must survive account sync.")
    packet.schemaVersion, packet.accountId = 30, "older-bag-peer"
    packet.account.realms.Realm.Main.bags.containers[1].bagIcon = nil
    Data.ImportAccount(packet)
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "older-bag-peer" then imported = account end
    end
    assert(imported.characters[1].bags.containers[1].bagIcon == nil,
        "Older snapshots must not invent a bag icon.")
    local invalidBagIcon = pcall(Data.SaveCharacterItemContainers, "Realm", "Main", "main-guid", "bags", {
        updatedAt = 901, containers = { { bag = 1, slots = 1, bagIcon = 123, items = {} } },
    })
    assert(not invalidBagIcon, "Invalid bag icon values must be rejected.")
    for _, group in ipairs({ "extendedBank", "warbandItems" }) do
        local function Save(snapshot)
            if group == "warbandItems" then Data.SaveAccountWarbandItems(snapshot)
            else Data.SaveCharacterItemContainers("Realm", "Main", "main-guid", group, snapshot) end
        end
        local function Snapshot(count, itemLink, updatedAt)
            return { updatedAt = updatedAt, containers = {
                { bag = 0, slots = 2, freeSlots = 1, items = {
                    { slot = 1, itemId = 12345, count = count, link = itemLink, variantComplete = false },
                } },
            } }
        end
        Save(Snapshot(1, link, 900))
        Data.SaveItemDetails(link, { name = "Resolved bank item", icon = "bank-icon", maxStack = 20 })
        Save(Snapshot(7, link, 901))
        local snapshot
        for _, account in ipairs(Data.GetRoster()) do
            if account.isCurrent then
                if group == "warbandItems" then snapshot = account.warbandItems
                else snapshot = account.characters[1][group] end
            end
        end
        local bankItem = snapshot.containers[1].items[1]
        assert(bankItem.count == 7 and bankItem.name == "Resolved bank item" and bankItem.icon == "bank-icon"
            and bankItem.itemInfoUpdatedAt == 1000 and snapshot.updatedAt == 901
            and bankItem.variantComplete == false,
            "Bank refreshes must retain matching metadata without retaining quantities or inventing variants.")
        assert(bankItem.unique == true and bankItem.soulbound == nil,
            "Generic bank snapshots may reuse uniqueness, but never a matching bag item's binding.")
        Save(Snapshot(2, "item:12345:8:0:0:0:0:0", 902))
        for _, account in ipairs(Data.GetRoster()) do
            if account.isCurrent then
                snapshot = group == "warbandItems" and account.warbandItems or account.characters[1][group]
            end
        end
        assert(snapshot.containers[1].items[1].name == nil,
            "Resolved details must not leak into a different saved item variant.")
        Save({ updatedAt = 903, containers = {
            { bag = 0, slots = 2, freeSlots = 2, items = {} },
        } })
        Save(Snapshot(9, link, 904))
        for _, account in ipairs(Data.GetRoster()) do
            if account.isCurrent then
                snapshot = group == "warbandItems" and account.warbandItems or account.characters[1][group]
            end
        end
        bankItem = snapshot.containers[1].items[1]
        assert(bankItem.count == 9 and bankItem.name == "Resolved bank item" and bankItem.icon == "bank-icon"
            and bankItem.variantComplete == false and snapshot.updatedAt == 904
            and bankItem.itemInfoUpdatedAt == 1000,
            "Removing and re-adding a bank item must reuse its resolved metadata without a new lookup.")
    end
    print("Explicit item detail storage checks passed.")
    return
end

if arg[1] == "--extended-bank" then
    local link = "item:777:12:0:0:0:0:-4"
    local function U8(value) return string.char(value % 256) end
    local function U16(value) return U8(value) .. U8(math.floor(value / 256)) end
    local function U32(value)
        if value < 0 then value = value + 4294967296 end
        local bytes = {}
        for index = 1, 4 do
            bytes[index] = U8(value)
            value = math.floor(value / 256)
        end
        return table.concat(bytes)
    end
    local rawPacket = table.concat({
        U8(0), U8(1), U8(1), U8(0) .. U32(555) .. U32(1) .. U8(4),
        U16(1), U8(20) .. U8(0) .. U32(777) .. U32(2) .. U32(2)
            .. U32(12) .. U32(-4) .. U8(80),
        U8(0) .. U32(0) .. U32(0) .. U8(1),
    })
    local packetHex = string.gsub(rawPacket, ".", function(byte) return ("%02X"):format(string.byte(byte)) end)
    addon.Collectors = addon.Collectors or {}
    local identityReady = true
    addon.Collectors.Character = { Collect = function()
        if identityReady then return "Realm", "Main", "main-guid" end
    end }
    Load("AddOns/Ashoholic/Collectors/Items.lua")
    environment.ExtBank_OnPacket(packetHex)
    local warbandPacket = string.sub(rawPacket, 1, -11) .. U8(1) .. U32(0) .. U32(0) .. U8(1)
    environment.ExtBank_OnPacket((string.gsub(warbandPacket, ".", function(byte)
        return ("%02X"):format(string.byte(byte))
    end)))
    assert(Data.GetRoster()[1].warbandItems == nil,
        "A Warband packet received before login must wait for database readiness.")
    local character = Data.GetRoster()[1].characters[1]
    assert(not character or not character.extendedBank,
        "An Extended Bank packet must not save before login even if identity is available.")
    for _ = 1, 33 do Tick(0.25) end
    identityReady = false
    clock = 1001
    environment.GetAuctionItemClasses = function() return "Armor", "Trade Goods" end
    environment.GetAuctionItemSubClasses = function(index)
        if index == 1 then return "Cloth", "Plate" end
        return "Materials"
    end
    Fire("PLAYER_LOGIN")
    local auction = assert(Data.GetAuctionCategories())
    assert(auction[1].name == "Armor" and auction[1].subclasses[2] == "Plate")
    auction[1].subclasses[2] = "Changed"
    assert(Data.GetAuctionCategories()[1].subclasses[2] == "Plate")
    character = Data.GetRoster()[1].characters[1]
    assert(not character or not character.extendedBank, "Login without identity must leave the snapshot pending.")
    environment.NUM_BAG_SLOTS = 0
    environment.GetContainerNumSlots = Noop
    environment.GetInventoryItemLink, environment.GetInventoryItemID = Noop, Noop
    identityReady = true
    clock = 1002
    Tick(0.25)
    character = Data.GetRoster()[1].characters[1]
    local savedItem = character.extendedBank.containers[1].items[1]
    assert(savedItem.variantComplete == false and savedItem.enchant == 12
        and savedItem.randomProperty == -4 and savedItem.count == 2,
        "The passive collector must persist available variants through the Data API.")
    assert(character.extendedBank.updatedAt == 1000, "Saving after a retry must preserve when the packet arrived.")
    assert(Data.GetRoster()[1].warbandItems.containers[1].items[1].count == 2,
        "The passive collector must save Warband items at account scope.")
    clock = 1003
    Data.SaveItemDetails(link, { name = "Bank item", maxStack = 20, itemType = "Trade Goods" })
    ExpectError("unknown item detail", function()
        Data.SaveItemDetails(link, { requiredLevel = 42 })
    end)
    character = Data.GetRoster()[1].characters[1]
    assert(character.extendedBank.containers[1].items[1].name == "Bank item"
        and character.extendedBank.updatedAt == 1000,
        "Explicit metadata updates must not refresh the bank observation time.")
    assert(Data.GetRoster()[1].warbandItems.containers[1].items[1].name == "Bank item"
        and Data.GetRoster()[1].warbandItems.updatedAt == 1000,
        "Item details must update account bank items without refreshing the bank observation.")
    Data.SaveDashboardSettings({ itemCustomGroups = { Favorites = true },
        itemCategoryOverrides = { [777] = "Favorites" } })
    local selection = string.rep("0", 9) .. "10"
    local packet = Data.ExportCurrentAccount(selection)
    assert(packet.account.settings == nil and packet.account.itemCustomGroups == nil
        and packet.account.itemCategoryOverrides == nil, "Local item layout settings must not enter sync.")
    local shared = packet.account.realms.Realm.Main.extendedBank
    assert(shared and shared.containers[1].items[1].variantComplete == false
        and shared.containers[1].bagItemId == 555
        and packet.account.warbandItems.containers[1].items[1].count == 2
        and packet.account.realms.Realm.Main.gear == nil,
        "Custom Inventory sync must include Extended Bank without the Equipment group.")
    packet.accountId = "extended-bank-peer"
    assert(Data.ImportAccount(packet), "A validated Extended Bank sync group should import.")
    local importedAccount
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "extended-bank-peer" then importedAccount = account; break end
    end
    assert(importedAccount and importedAccount.characters[1].extendedBank.containers[1].items[1].variantComplete == false,
        "Imports must preserve the Extended Bank variant-completeness marker.")
    assert(importedAccount.characters[1].extendedBank.containers[1].bagItemId == 555,
        "Imports must preserve optional physical bag identity.")
    assert(importedAccount.warbandItems.containers[1].items[1].count == 2,
        "Inventory sync must import the account-wide Warband snapshot.")
    local older = Data.ExportCurrentAccount()
    older.accountId = "extended-bank-peer"
    older.account.warbandItems.updatedAt = 999
    older.account.warbandItems.containers[1].items[1].count = 9
    Data.ImportAccount(older)
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "extended-bank-peer" then importedAccount = account; break end
    end
    assert(importedAccount.warbandItems.containers[1].items[1].count == 2,
        "An older shared Warband observation must not overwrite a newer one.")
    local currenciesOnly = Data.ExportCurrentAccount(SyncMask("currencies"))
    assert(currenciesOnly.account.warbandItems == nil,
        "Warband items must be excluded when only currencies are selected.")
    local invalid = Data.ExportCurrentAccount()
    invalid.accountId = "extended-bank-peer"
    invalid.account.warbandItems.containers[1].items[1].count = 0
    ExpectError("invalid warbandItems item details", function() Data.ImportAccount(invalid) end)
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "extended-bank-peer" then importedAccount = account; break end
    end
    assert(importedAccount.warbandItems.containers[1].items[1].count == 2,
        "An invalid incoming snapshot must not alter stored items.")
    local previousVersion = Data.ExportCurrentAccount()
    previousVersion.schemaVersion = 28
    previousVersion.accountId = "previous-bank-peer"
    previousVersion.account.warbandItems = nil
    Data.ImportAccount(previousVersion)
    previousVersion.schemaVersion = 29
    previousVersion.accountId = "previous-items-peer"
    previousVersion.account.realms.Realm.Main.extendedBank.containers[1].bagItemId = nil
    Data.ImportAccount(previousVersion)
    local previous
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "previous-items-peer" then previous = account; break end
    end
    assert(previous and previous.characters[1].extendedBank.containers[1].bagItemId == nil,
        "Older imports must keep unobserved bag identity unknown.")
    -- Versions 35-43 only changed local UI settings; Full Sync must still
    -- upgrade them instead of rejecting the packet.
    for version = 35, 43 do
        previousVersion.schemaVersion = version
        previousVersion.accountId = "ui-only-peer-" .. version
        assert(Data.ImportAccount(previousVersion), "Full Sync must import schema version " .. version .. ".")
    end
    -- Version 46 packets may still carry the removed required level.
    previousVersion.schemaVersion = 46
    previousVersion.accountId = "required-level-peer"
    previousVersion.account.realms.Realm.Main.extendedBank.containers[1].items[1].requiredLevel = 42
    Data.ImportAccount(previousVersion)
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "required-level-peer" then previous = account; break end
    end
    assert(previous.characters[1].extendedBank.containers[1].items[1].requiredLevel == nil,
        "Imported items must not keep the removed required level.")
    local levelled = { schemaVersion = 46, accounts = { a = {
        warbandItems = { updatedAt = 1, containers = { { items = { { requiredLevel = 10 } } } } },
        realms = { Realm = { Hero = {
            gear = { updatedAt = 1, slots = { { requiredLevel = 20 } } },
            bags = { updatedAt = 1, containers = { { items = { { requiredLevel = 30 } } } } },
            keyring = { updatedAt = 1, containers = { { items = { { requiredLevel = 40 } } } } },
            personalBank = { updatedAt = 1, containers = { { items = { { requiredLevel = 50 } } } } },
            extendedBank = { updatedAt = 1, containers = { { items = { { requiredLevel = 60 } } } } },
        } } },
    } } }
    Schema.Migrate(levelled)
    local hero = levelled.accounts.a.realms.Realm.Hero
    assert(levelled.schemaVersion == Schema.VERSION
        and levelled.accounts.a.warbandItems.containers[1].items[1].requiredLevel == nil
        and hero.gear.slots[1].requiredLevel == nil
        and hero.bags.containers[1].items[1].requiredLevel == nil
        and hero.keyring.containers[1].items[1].requiredLevel == nil
        and hero.personalBank.containers[1].items[1].requiredLevel == nil
        and hero.extendedBank.containers[1].items[1].requiredLevel == nil,
        "Version 47 must remove saved required levels from every item record.")
    local broken = { schemaVersion = 46, accounts = { a = { realms = { Realm = {
        Good = { bags = { updatedAt = 1, containers = { { items = { { requiredLevel = 5 } } } } } },
        Bad = { gear = { updatedAt = 1, slots = "broken" } },
    } } } } }
    ExpectError("invalid equipped gear", function() Schema.Migrate(broken) end)
    assert(broken.accounts.a.realms.Realm.Good.bags.containers[1].items[1].requiredLevel == 5
        and broken.schemaVersion == 46,
        "A failed migration must leave every record unchanged.")
    local old = { schemaVersion = 26, accounts = {} }
    Schema.Migrate(old)
    assert(old.schemaVersion == Schema.VERSION)
    ExpectError("too many containers", function()
        local containers = {}
        for index = 1, 201 do containers[index] = { bag = index - 1, slots = 0, items = {} } end
        Data.SaveCharacterItemContainers("Realm", "Main", "main-guid", "extendedBank", {
            updatedAt = 1001, containers = containers,
        })
    end)
    print("Extended Bank data, sync selection and migration checks passed.")
    return
end

local function Quest(questId, cadence, title, changes)
    local quest = {
        questId = questId, cadence = cadence, title = title, done = 0, max = 1, state = 1,
        accountWide = false, ashes = 10, shards = 0, copper = 0, artisan = 0, orbs = 0,
        category = 0, cost = 0,
    }
    for key, value in pairs(changes or {}) do quest[key] = value end
    return quest
end

local observed = {}
Integration.WatchActivities(function(snapshot) observed[#observed + 1] = snapshot end)
assert(type(callboardListener) == "function")
itemNames[4242] = string.rep("Long", 20)
itemNames[4243] = string.rep("a", 63) .. "\195\169" -- ends in a two-byte letter
itemNames[600945] = "Cached Renewal" -- WoW's item cache wins over the fallback
environment.ProjectEbonhold.L["Elixir of Shards"] = "Translated Shards"
local board = {
    receivedAt = 0, dailyResetIn = 3600.7, weeklyResetIn = 86400,
    cacheProgress = 5, cacheRequired = 10, cachesOpened = 1, equippedIlvl = 245,
    weeklyClaims = 4,
    quests = {
        Quest(11, 0, "Frostveil daily", { category = 8 }),
        Quest(11, 1, "Duplicate of 11"),
        Quest(12, 7, "Unknown cadence"),
        Quest(13, 1, "Paid contract", { cost = 5000, xp = 950, item = 600940, itemCount = 2 }),
        "not a quest",
        Quest(0, 0, "No ID"),
    },
    rail = {
        { count = 5, entries = { 600941 } },
        { count = 1, entries = { 600940, 600944, 600945, 600941 } },
        { count = 3, entries = { 4242, 4243, 777 } },
    },
}
clock, uptime = 2000, 30
callboardListener("board", board)
assert(#observed == 1 and #errors == 0)
local snapshot = observed[1]
assert(snapshot.updatedAt == 1970 and snapshot.dailyResetAt == 1970 + 3600 and snapshot.weeklyResetAt == 1970 + 86400)
assert(snapshot.quests[11].title == "Frostveil daily" and snapshot.quests[11].category == 8 and snapshot.quests[11].cost == nil)
assert(snapshot.quests[13].cost == 5000 and snapshot.quests[13].category == nil)
assert(snapshot.quests[12] == nil and snapshot.quests[0] == nil and snapshot.weeklyClaims == 4)
local rail = snapshot.rail
assert(#rail == 3 and rail[1].count == 1 and rail[2].count == 3 and rail[3].count == 5)
local firstItems = rail[1].items
assert(#firstItems == 4 and firstItems[1].id == 600940 and firstItems[4].id == 600941)
assert(firstItems[1].name == "Elixir of Ashes" and firstItems[2].name == "Elixir of Memories")
assert(firstItems[3].name == "Cached Renewal" and firstItems[4].name == "Translated Shards")
assert(rail[2].items[1].name == string.rep("Long", 16) and rail[2].items[2].name == string.rep("a", 63))
assert(rail[2].items[3].id == 777 and rail[2].items[3].name == nil)
Data.SaveCharacterActivities("Realm", "Main", "main-guid", snapshot)
local activities = MainCharacter().activities
assert(activities.weeklyClaims == 4 and #activities.rail == 3 and activities.rail[1].items[4].name == "Translated Shards")
assert(activities.quests[11].category == 8 and activities.quests[13].cost == 5000 and MainCharacter().itemLevel == 245)
local paid = activities.quests[13].rewards
assert(paid.xp == 950 and paid.item.id == 600940 and paid.item.count == 2 and paid.item.name == "Elixir of Ashes")
assert(activities.quests[11].rewards.xp == nil and activities.quests[11].rewards.item == nil)

-- An oversized or malformed rail must never appear to be complete early.
-- The rest of the board is still saved and the omission is reported.
local steps = {}
for count = 12, 1, -1 do steps[#steps + 1] = { count = count, entries = { 1000 + count } } end
board.rail = steps
callboardListener("board", board)
assert(observed[2].rail == nil and observed[2].weeklyClaims == nil and observed[2].quests[11])
assert(CountPrinted("reward rail is incomplete") == 1)
board.rail = { { count = 1, entries = { 1, 2, 3, 4, 5 } } }
callboardListener("board", board)
assert(observed[3].rail == nil and CountPrinted("reward rail is incomplete") == 2)
board.rail = { { count = 1, entries = { [1] = 1, [3] = 3 } } }
callboardListener("board", board)
assert(observed[4].rail == nil and CountPrinted("reward rail is incomplete") == 3)
board.rail, board.weeklyClaims = nil, 0
callboardListener("board", board)
assert(observed[5].rail == nil and observed[5].weeklyClaims == nil)
-- A translation table that fails keeps the English fallback name.
local translations = environment.ProjectEbonhold.L
environment.ProjectEbonhold.L = setmetatable({}, { __index = function() error("locale failure") end })
board.rail = { { count = 1, entries = { 600944 } } }
callboardListener("board", board)
assert(observed[6].rail[1].items[1].name == "Elixir of Memories")
environment.ProjectEbonhold.L = translations
-- A structurally invalid board is still reported, not saved.
callboardListener("board", { quests = {}, receivedAt = 0, dailyResetIn = -1, weeklyResetIn = 0 })
assert(#observed == 6 and #errors == 1 and string.find(errors[1], "reset timers", 1, true))

-- 3. Data validates the new fields as strictly as the rest of the group.
local function Activities(changes)
    local value = {
        cacheProgress = 1, cacheRequired = 10, cachesOpened = 0,
        dailyResetAt = 5000, weeklyResetAt = 90000, updatedAt = 2000,
        quests = { [21] = { title = "Daily", cadence = "daily", done = 0, max = 1, state = 1, accountWide = false } },
    }
    for key, change in pairs(changes or {}) do value[key] = change end
    return value
end
local function WithQuest(field, value)
    local result = Activities()
    result.quests[21][field] = value
    return result
end
local function SaveActivities(value)
    Data.SaveCharacterActivities("Realm", "Main", "main-guid", value)
end
local function Step(count, ...)
    local items = {}
    for index, id in ipairs({ ... }) do items[index] = { id = id } end
    return { count = count, items = items }
end

SaveActivities(Activities()) -- snapshots without the new fields stay valid
SaveActivities(WithQuest("category", 8))
SaveActivities(WithQuest("cost", 1))
local detailed = Activities()
detailed.quests[21].objectives = "Defeat 3 beasts"
detailed.quests[21].description = "Travel to the camp"
detailed.quests[21].featured = true
detailed.quests[21].minLevel = 70
detailed.quests[21].maxLevel = 80
detailed.quests[21].payPct = 64
detailed.quests[21].waystoneId = 42
detailed.quests[21].waystoneName = "A Test Waystone"
detailed.quests[21].waystoneKnown = true
SaveActivities(detailed)
local detailedQuest = MainCharacter().activities.quests[21]
assert(detailedQuest.objectives == "Defeat 3 beasts"
    and detailedQuest.featured == true
    and detailedQuest.minLevel == 70
    and detailedQuest.payPct == 64
    and detailedQuest.waystoneName == "A Test Waystone"
    and detailedQuest.waystoneKnown == true,
    "Call Board contract details must round-trip through the saved-data layer")
SaveActivities(Activities({ weeklyClaims = 0 }))
for _, bad in ipairs({ 0, -1, 1.5, "8", math.huge }) do
    ExpectError("invalid Call Board activity", function() SaveActivities(WithQuest("category", bad)) end)
    ExpectError("invalid Call Board activity", function() SaveActivities(WithQuest("cost", bad)) end)
end
for _, bad in ipairs({ -1, 1.5, "3", math.huge }) do
    ExpectError("weekly claim count", function() SaveActivities(Activities({ weeklyClaims = bad })) end)
end
SaveActivities(Activities({ rail = { Step(1, 600940), Step(1, 600941, 600944, 600945, 600940) } }))
local named = Step(2, 600940)
named.items[1].name = string.rep("n", 64)
named.items[1].icon = "Interface\\Icons\\INV_Misc_Something"
SaveActivities(Activities({ rail = { named } }))
assert(MainCharacter().activities.rail[1].items[1].icon
    == "Interface\\Icons\\INV_Misc_Something",
    "Rail item icons must round-trip through the saved-data layer")
local tooManySteps = {}
for count = 1, 11 do tooManySteps[count] = Step(count, 600940) end
local holes = { Step(1, 600940) }
holes[3] = Step(3, 600940)
local itemHoles = Step(1, 600940)
itemHoles.items[3] = { id = 600941 }
local function NamedStep(name)
    local step = Step(1, 600940)
    step.items[1].name = name
    return step
end
local badRails = {
    {}, tooManySteps, holes, { Step(1, 600940), extra = true },
    { Step(2, 600940), Step(1, 600940) }, { Step(0, 600940) }, { Step(1.5, 600940) },
    { Step(1) }, { Step(1, 1, 2, 3, 4, 5) }, { itemHoles },
    { Step(1, 0) }, { Step(1, -2) }, { Step(1, 1.5) },
    { NamedStep(string.rep("n", 65)) }, { NamedStep("") }, { NamedStep(5) },
    { "not a step" }, "not a rail",
}
for index, badRail in ipairs(badRails) do
    assert(not pcall(SaveActivities, Activities({ rail = badRail })), "Invalid rail " .. index .. " was accepted")
end
assert(MainCharacter().activities.rail[1].items[1].name == string.rep("n", 64))

-- Live quest log progress of board contracts, saved apart from the board.
local logBoard = Activities({ updatedAt = 3000, rail = { named } })
logBoard.quests[22] = { title = "Other", cadence = "daily", done = 0, max = 1, state = 0, accountWide = false }
SaveActivities(logBoard)
local function SaveLog(updatedAt, quests, partial)
    Data.SaveCharacterQuestLog("Realm", "Main", "main-guid",
        { updatedAt = updatedAt, quests = quests, partial = partial })
    return MainCharacter().questLog
end
local questLog = SaveLog(3001, {
    [21] = { complete = false, objectives = { { text = "Beast slain: 2/3", done = false } } },
    [999] = { complete = true },
})
assert(questLog.quests[21].objectives[1].text == "Beast slain: 2/3")
assert(questLog.quests[999] == nil and questLog.quests[22] == nil, "Only board contracts are kept")
assert(MainCharacter().activities.updatedAt == 3000, "The quest log must not freshen the board")
assert(SaveLog(3002, { [21] = { complete = false,
    objectives = { { text = "Beast slain: 2/3", done = false } } } }).updatedAt == 3001,
    "Unchanged progress is not saved again")
assert(SaveLog(3003, { [21] = { complete = true } }).quests[21].complete == true)
assert(SaveLog(3004, {}, true).quests[21].complete == true, "A collapsed header hides, not removes")
assert(SaveLog(3005, {}).quests[21].gone == true, "A quest that left the log is marked gone")
assert(SaveLog(2000, { [21] = { complete = true } }).quests[21].gone == true, "Older observations are ignored")

-- The collector reads the game's quest log for the logged-in character.
do
    local savedCreateFrame, savedCollectors = environment.CreateFrame, environment.Ashoholic.Collectors
    local savedWatchActivities, savedWatchTrials = Integration.WatchActivities, Integration.WatchTrials
    local collectorFrame = NewFrame()
    environment.CreateFrame = function() return collectorFrame end
    environment.Ashoholic.Collectors = {
        Character = { Collect = function() return "Realm", "Main", "main-guid" end },
    }
    Integration.WatchActivities, Integration.WatchTrials = function() end, function() end
    local finished, savedClock = false, clock
    function environment.GetNumQuestLogEntries() return 2 end
    function environment.GetQuestLogTitle(index)
        if index == 1 then return "Zone", 0, nil, 0, 1, nil end
        return "Daily", 80, nil, 0, nil, nil, finished and 1 or nil, 1, 21
    end
    function environment.GetNumQuestLeaderBoards() return 1 end
    function environment.GetQuestLogLeaderBoard()
        return finished and "Beast slain: 3/3" or "Beast slain: 1/3", "monster", finished and 1 or nil
    end
    Load("AddOns/Ashoholic/Collectors/Activities.lua")
    local onEvent = collectorFrame.scripts.OnEvent
    clock = 3010
    onEvent(collectorFrame, "PLAYER_LOGIN")
    onEvent(collectorFrame, "QUEST_LOG_UPDATE")
    local entry = MainCharacter().questLog.quests[21]
    assert(entry.complete == false and entry.objectives[1].text == "Beast slain: 1/3")
    finished, clock = true, 3011
    onEvent(collectorFrame, "QUEST_LOG_UPDATE")
    entry = MainCharacter().questLog.quests[21]
    assert(entry.complete == true and entry.objectives[1].done == true)
    collectorFrame.events = {}
    clock = savedClock
    environment.CreateFrame, environment.Ashoholic.Collectors = savedCreateFrame, savedCollectors
    Integration.WatchActivities, Integration.WatchTrials = savedWatchActivities, savedWatchTrials
end

-- 4. Warband bank gold from the companion's bank packets.
local function Bytes(...)
    local hex = {}
    for index, byte in ipairs({ ... }) do hex[index] = string.format("%02x", byte) end
    return table.concat(hex)
end
local function Number(value, byteCount) -- little-endian, upper-case digits
    local hex = {}
    for index = 1, byteCount do
        hex[index] = string.format("%02X", value % 256)
        value = math.floor(value / 256)
    end
    return table.concat(hex)
end
local function BankPacket(kind, bagCount, cellCount, tail)
    local hex = Bytes(kind, 2, bagCount)
    if kind == 0 then hex = hex .. string.rep("ab", bagCount * 10) end
    return hex .. Number(cellCount, 2) .. string.rep("cd", cellCount * 23) .. (tail or "")
end
local function Tail(gold, open)
    local tail = Bytes(1) .. Number(gold, 8)
    if open then tail = tail .. Bytes(open) end
    return tail
end

-- The collector hooked the bank at load. Before login the packet waits.
assert(not transportFrame.shown)
environment.ExtBank_OnPacket(BankPacket(0, 2, 3, Tail(123456789012, 1)))
assert(bankCalls == 1 and CurrentAccount().warband == nil)
Fire("PLAYER_LOGIN")
local warband = CurrentAccount().warband
assert(warband.gold == 123456789012 and warband.unlocked == true and warband.updatedAt == 2000)
assert(not transportFrame.shown)

if arg[1] == "--sync-compression-transport" then
    local items = {}
    for slot = 1, 150 do
        items[slot] = { slot = slot, itemId = 12345, count = 1,
            link = "item:12345:" .. string.rep("0:", 40),
            name = string.rep("N", 80), icon = string.rep("I", 80) }
    end
    Data.SaveCharacterItemContainers("Realm", "Main", "main-guid", "bags", {
        containers = { { bag = 0, slots = #items, items = items } }, updatedAt = clock,
    })
    local export = Data.ExportCurrentAccount
    Data.ExportCurrentAccount = function(selection)
        local packet = export(selection)
        packet.accountId, packet.accountNames = "compressed-remote", {}
        return packet
    end
    local import, imports = Data.ImportAccount, 0
    Data.ImportAccount = function(packet)
        imports = imports + 1
        return import(packet)
    end
    local function Transfer(target)
        for _, entry in ipairs(Sync.GetTransfers()) do
            if entry.target == target then return entry end
        end
        error("Missing transfer for " .. target)
    end
    local function WaitSent(start, target, prefix, pattern)
        for _ = 1, 2000 do
            for index = start + 1, #sentMessages do
                local sent = sentMessages[index]
                if sent.target == target and sent.prefix == prefix and sent.message:match(pattern) then
                    return sent, index
                end
            end
            Tick(0.3)
        end
        error("Expected message not sent to " .. target .. ": " .. prefix .. " " .. pattern)
    end
    local function Start(target, selection, supportsCompression)
        Data.SetTrustedPeer(string.lower(target) .. "-realm", target)
        local start = #sentMessages
        Sync.Start(target, selection)
        local version = WaitSent(start, target, "ASHO_SYNCCTL", "^H:")
        local token = assert(version.message:match("^H:(%x+):"))
        Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL",
            "V:" .. token .. ":" .. (selection and 4 or 2) .. ":" .. Schema.VERSION, "WHISPER", target)
        local probe = WaitSent(start, target, "ASHO_SYNCC", "^H:")
        local id = assert(probe.message:match("^H:(%x+)$"))
        if supportsCompression then
            Fire("CHAT_MSG_ADDON", "ASHO_SYNCC", "V:" .. id, "WHISPER", target)
        end
        return start, id, token
    end
    local function FinishSending(target)
        for _ = 1, 2000 do
            Tick(0.3)
            if Transfer(target).send == "Waiting for import confirmation" then return end
        end
        error("Compressed transfer did not finish sending to " .. target)
    end
    local function Chunks(start, target)
        local result = {}
        for index = start + 1, #sentMessages do
            local sent = sentMessages[index]
            if sent.target == target and sent.prefix == "ASHO_SYNCC" and sent.message:match("^C:") then
                assert(#sent.prefix + #sent.message <= 254)
                result[#result + 1] = sent.message
            end
        end
        assert(#result > 0, "Expected compressed chunks")
        return result
    end
    local function Deliver(chunks, target, id)
        for _, chunk in ipairs(chunks) do
            chunk = chunk:gsub("^C:%x+:", "C:" .. id .. ":", 1)
            Fire("CHAT_MSG_ADDON", "ASHO_SYNCC", chunk, "WHISPER", target)
        end
    end
    local function DecodeChunks(chunks)
        local parts = {}
        for _, chunk in ipairs(chunks) do
            parts[#parts + 1] = assert(chunk:match("^C:%x+:%d+:%d+:%d+:%d+:(.+)$"))
        end
        local state, packet = Codec.StartDecompression(table.concat(parts))
        repeat
            local done
            done, packet = Codec.DecompressStep(state)
        until packet
        return packet
    end

    local start = Start("Compressed", nil, true)
    FinishSending("Compressed")
    local chunks = Chunks(start, "Compressed")
    assert(DecodeChunks(chunks).accountId == "compressed-remote")
    Deliver(chunks, "Compressed", "aabb")
    assert(imports == 0, "A complete compressed transfer must not import before validation")
    for _ = 1, 100 do
        Tick(0.3)
        if imports > 0 then break end
    end
    assert(imports == 1 and Transfer("Compressed").receive == "Imported")
    Sync.Cancel("Compressed")

    local selection = SyncMask("inventory")
    local customStart, _, token = Start("Customzip", selection, true)
    FinishSending("Customzip")
    local customChunks = Chunks(customStart, "Customzip")
    assert(DecodeChunks(customChunks).selection == selection)
    local requested = false
    for index = customStart + 1, #sentMessages do
        if sentMessages[index].target == "Customzip"
            and sentMessages[index].message == "Q:2:" .. token .. ":" .. selection then requested = true end
    end
    assert(requested, "Compression must preserve the Custom request")
    Deliver(customChunks, "Customzip", "ccdc")
    for _ = 1, 100 do
        Tick(0.3)
        if imports == 2 then break end
    end
    assert(imports == 2 and Transfer("Customzip").receive == "Imported",
        "A compressed Custom snapshot must import after validation")
    Deliver(chunks, "Customzip", "ccdd")
    for _ = 1, 100 do
        Tick(0.3)
        if Transfer("Customzip").receive == "Import failed" then break end
    end
    assert(imports == 2 and Transfer("Customzip").receive == "Import failed",
        "A Full snapshot must not be imported into a Custom exchange")
    Sync.Cancel("Customzip")

    Data.SetTrustedPeer("cancelzip-realm", "Cancelzip")
    Deliver(chunks, "Cancelzip", "eeff")
    Sync.Cancel("Cancelzip")
    for _ = 1, 30 do Tick(0.3) end
    assert(imports == 2, "Cancellation must discard pending decompression")

    Data.SetTrustedPeer("untrustedzip-realm", "Untrustedzip")
    Deliver(chunks, "Untrustedzip", "eeab")
    Data.SetTrustedPeer("untrustedzip-realm", nil)
    Tick(0.3)
    assert(imports == 2 and not Transfer("Untrustedzip").active,
        "Removing trust must discard pending decompression")

    Data.SetTrustedPeer("corruptzip-realm", "Corruptzip")
    local corrupt = {}
    for index, chunk in ipairs(chunks) do corrupt[index] = chunk end
    corrupt[1] = assert(corrupt[1]:match("^(C:%x+:%d+:%d+:%d+:%d+:)")) .. "!"
    Deliver(corrupt, "Corruptzip", "ff00")
    for _ = 1, 30 do Tick(0.3) end
    assert(imports == 2 and Transfer("Corruptzip").receive == "Import failed",
        "Corrupt compressed snapshots must not be partially imported")
    Sync.Cancel("Corruptzip")

    Start("Removedzip", nil, true)
    Data.SetTrustedPeer("removedzip-realm", nil)
    Tick(0.3)
    assert(Transfer("Removedzip").send == "Trust removed" and not Transfer("Removedzip").active)

    local oldStart, oldId = Start("Oldzip", nil, false)
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC4", "V:" .. oldId, "WHISPER", "Oldzip")
    Tick(0.3)
    assert(not Transfer("Oldzip").sent or Transfer("Oldzip").sent == 0,
        "An unrelated capability reply must not authorize compressed data")
    Tick(10)
    WaitSent(oldStart, "Oldzip", "ASHO_SYNC2", "^Q:1$")
    WaitSent(oldStart, "Oldzip", "ASHO_SYNC2", "^D:")
    for index = oldStart + 1, #sentMessages do
        local sent = sentMessages[index]
        assert(sent.target ~= "Oldzip" or not sent.message:match("^C:"),
            "An older peer must never receive compressed chunks")
    end
    Sync.Cancel("Oldzip")

    -- If printable data cannot be compressed profitably, keep the old wire.
    local random, seed = {}, 1
    for index = 1, 12000 do
        seed = (seed * 48271) % 2147483647
        random[index] = string.char(33 + (seed % 90))
    end
    Data.ExportCurrentAccount = function() return { payload = table.concat(random) } end
    local randomStart = Start("Randomzip", nil, true)
    WaitSent(randomStart, "Randomzip", "ASHO_SYNC2", "^D:")
    for index = randomStart + 1, #sentMessages do
        local sent = sentMessages[index]
        assert(sent.target ~= "Randomzip" or not sent.message:match("^C:"),
            "Ineffective compression must fall back to the original wire")
    end
    Sync.Cancel("Randomzip")
    Data.ImportAccount = import
    print("Compressed transport, Custom selection, cancellation and old-peer fallback checks passed.")
    return
end

if arg[1] == "--sync-batches" then
    local containers = {}
    for bag = 0, 7 do
        local items = {}
        for slot = 1, 200 do
            items[slot] = {
                slot = slot, itemId = 12345, count = 1,
                link = "item:12345:0:0:0:0:0:0:0:0:" .. string.rep("1", 100),
                name = string.rep("N", 100), icon = string.rep("I", 100),
            }
        end
        containers[#containers + 1] = { bag = bag, slots = 200, items = items }
    end
    Data.SaveCharacterItemContainers("Realm", "Main", "main-guid", "bags", {
        containers = containers, updatedAt = clock,
    })
    local originalExport = Data.ExportCurrentAccount
    Data.ExportCurrentAccount = function(selection)
        local packet = originalExport(selection)
        packet.accountId, packet.accountNames = "batch-remote", {}
        return packet
    end
    local packet = Data.ExportCurrentAccount()
    ExpectError("too large to synchronize", function() Codec.EncodeWire(packet) end)
    local wire, batched = Codec.EncodeTransferWire(packet)
    assert(batched and #wire > 262144)
    assert(Codec.DecodeTransferWire(wire).accountId == "batch-remote")
    local limitWire, limitBatched, limitLarge = Codec.EncodeTransferWire({ text = string.rep("x", 4194281) })
    assert(limitBatched and limitLarge and #limitWire == 4194304
        and #Codec.DecodeTransferWire(limitWire).text == 4194281,
        "A snapshot exactly at the chosen 4 MiB raw limit must round-trip")
    limitWire = nil
    ExpectError("too large to synchronize", function()
        Codec.EncodeTransferWire({ text = string.rep("x", 4194282) })
    end)

    Data.SetTrustedPeer("batchpeer-realm", "Batchpeer")
    Sync.Start("Batchpeer")
    Tick(0.3)
    local token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):2:"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "V:" .. token .. ":2:" .. Schema.VERSION, "WHISPER", "Batchpeer")
    Tick(0.3)
    local probe = sentMessages[#sentMessages]
    assert(probe.prefix == "ASHO_SYNCB")
    local id = assert(probe.message:match("^H:(%x+)$"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCB", "H:abc123", "WHISPER", "Batchpeer")
    Tick(0.3)
    assert(sentMessages[#sentMessages].prefix == "ASHO_SYNCB"
        and sentMessages[#sentMessages].message == "V:abc123", "A supporting peer must answer the capability check")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCB", "V:" .. id, "WHISPER", "Batchpeer")
    local function Transfer(target)
        for _, transfer in ipairs(Sync.GetTransfers()) do
            if transfer.target == target then return transfer end
        end
        error("Missing transfer for " .. target)
    end
    for _ = 1, 20000 do
        Tick(0.3)
        if Transfer("Batchpeer").send == "Waiting for import confirmation" then break end
    end
    assert(Transfer("Batchpeer").send == "Waiting for import confirmation")
    local chunks, batches = {}, {}
    for _, sent in ipairs(sentMessages) do
        if sent.prefix == "ASHO_SYNCB" and sent.message:match("^B:") then
            assert(#sent.prefix + #sent.message <= 254, "A batch message exceeds the addon-message limit")
            batches[assert(sent.message:match("^B:%x+:(%d+):"))] = true
            chunks[#chunks + 1] = sent.message
        end
    end
    assert(#chunks > 1000 and batches["1"] and batches["2"], "The snapshot must span multiple batches")
    local rejected = CountPrinted("Transfer rejected:")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCB", "B:bad:1:2:1001:1001:x", "WHISPER", "Batchpeer")
    assert(CountPrinted("Transfer rejected:") == rejected + 1)
    local function HasRemote()
        for _, account in ipairs(Data.GetRoster()) do
            if account.id == "batch-remote" then return true end
        end
        return false
    end
    Data.SetTrustedPeer("cancelpeer-realm", "Cancelpeer")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCB", chunks[1], "WHISPER", "Cancelpeer")
    assert(not HasRemote())
    Sync.Cancel("Cancelpeer")
    for _, chunk in ipairs(chunks) do
        Fire("CHAT_MSG_ADDON", "ASHO_SYNCB", chunk, "WHISPER", "Cancelpeer")
    end
    assert(not HasRemote(), "Cancelling must discard partial batches and ignore late chunks")
    Data.SetTrustedPeer("corrupt-realm", "Corrupt")
    rejected = CountPrinted("Transfer rejected:")
    for index, chunk in ipairs(chunks) do
        if index == 1 then chunk = assert(chunk:match("^(B:%x+:%d+:%d+:%d+:%d+:)")) .. "!" end
        Fire("CHAT_MSG_ADDON", "ASHO_SYNCB", chunk, "WHISPER", "Corrupt")
    end
    assert(not HasRemote() and CountPrinted("Transfer rejected:") == rejected + 1,
        "A corrupt complete batch set must not be imported")
    for index, chunk in ipairs(chunks) do
        Fire("CHAT_MSG_ADDON", "ASHO_SYNCB", chunk, "WHISPER", "Batchpeer")
        if index == 1 or index == math.floor(#chunks / 2) or index == #chunks - 1 then
            assert(not HasRemote(), "Partial batches must not be imported")
        end
    end
    assert(HasRemote() and Transfer("Batchpeer").receive == "Imported")

    Data.SetTrustedPeer("oldpeer-realm", "Oldpeer")
    Sync.Start("Oldpeer")
    Tick(0.3)
    token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):2:"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "V:" .. token .. ":2:" .. Schema.VERSION, "WHISPER", "Oldpeer")
    Tick(0.3)
    assert(sentMessages[#sentMessages].prefix == "ASHO_SYNCB")
    Tick(11)
    assert(Transfer("Oldpeer").send == "Could not prepare transfer"
        and Transfer("Oldpeer").error:find("Update both addons", 1, true),
        "An older peer must not receive unsupported large chunks")
    Data.SetTrustedPeer("replypeer-realm", "Replypeer")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCB", chunks[1], "WHISPER", "Replypeer")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "Q:1", "WHISPER", "Replypeer")
    for _ = 1, 10 do
        Tick(0.3)
        if sentMessages[#sentMessages].target == "Replypeer"
            and sentMessages[#sentMessages].message:match("^H:%x+$") then break end
    end
    Tick(11)
    assert(Transfer("Replypeer").send == "Could not prepare transfer"
        and Transfer("Replypeer").receive == "Receiving",
        "A failed reply must be reported without interrupting the incoming direction")
    Tick(0.3)
    assert(sentMessages[#sentMessages].target == "Replypeer" and sentMessages[#sentMessages].message == "F:1",
        "A failed reply must notify the requester")
    Sync.Cancel("Replypeer")
    Data.SetTrustedPeer("removed-realm", "Removed")
    Sync.Start("Removed")
    Tick(0.3)
    token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):2:"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "V:" .. token .. ":2:" .. Schema.VERSION, "WHISPER", "Removed")
    Data.SetTrustedPeer("removed-realm", nil)
    Tick(0.3)
    assert(Transfer("Removed").send == "Trust removed" and not Transfer("Removed").active,
        "Removing trust must clear an unsent large-sync check and its job")
    Data.SetTrustedPeer("removedlater-realm", "Removedlater")
    Sync.Start("Removedlater")
    Tick(0.3)
    token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):2:"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "V:" .. token .. ":2:" .. Schema.VERSION, "WHISPER", "Removedlater")
    Tick(0.3)
    assert(sentMessages[#sentMessages].prefix == "ASHO_SYNCB")
    Data.SetTrustedPeer("removedlater-realm", nil)
    Tick(0.3)
    assert(Transfer("Removedlater").send == "Trust removed" and not Transfer("Removedlater").active,
        "Removing trust after the check was sent must also clear the pending job")
    local bits = {}
    for index, category in ipairs(Schema.SYNC_CATEGORIES) do
        bits[index] = category.key == "inventory" and "1" or "0"
    end
    local selection = table.concat(bits)
    Data.SetTrustedPeer("custom-realm", "Custom")
    Sync.Start("Custom", selection)
    Tick(0.3)
    token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):4:"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "V:" .. token .. ":4:" .. Schema.VERSION, "WHISPER", "Custom")
    Tick(0.3)
    id = assert(sentMessages[#sentMessages].message:match("^H:(%x+)$"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCB", "V:" .. id, "WHISPER", "Custom")
    Tick(0.3)
    assert(sentMessages[#sentMessages].message == "Q:2:" .. token .. ":" .. selection,
        "Large Custom sync must preserve the negotiated category mask")
    for _ = 1, 20000 do
        Tick(0.3)
        if Transfer("Custom").send == "Waiting for import confirmation" then break end
    end
    assert(Transfer("Custom").send == "Waiting for import confirmation")
    local customParts = {}
    for _, sent in ipairs(sentMessages) do
        if sent.target == "Custom" and sent.prefix == "ASHO_SYNCB" then
            local part = sent.message:match("^B:%x+:%d+:%d+:%d+:%d+:(.+)$")
            if part then customParts[#customParts + 1] = part end
        end
    end
    local customPacket = Codec.DecodeTransferWire(table.concat(customParts))
    assert(customPacket.selection == selection and customPacket.account.realms.Realm.Main.bags
        and customPacket.account.realms.Realm.Main.activities == nil,
        "Large Custom batches must include only the selected data")
    Data.ExportCurrentAccount = function(selected)
        local result = originalExport(selected)
        result.accountId, result.accountNames, result.padding = "batch-remote", {}, string.rep("x", 2097152)
        return result
    end
    Data.SetTrustedPeer("fourmeg-realm", "Fourmeg")
    Sync.Start("Fourmeg")
    Tick(0.3)
    token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):2:"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "V:" .. token .. ":2:" .. Schema.VERSION, "WHISPER", "Fourmeg")
    Tick(0.3)
    local fourProbe = sentMessages[#sentMessages]
    assert(fourProbe.prefix == "ASHO_SYNC4", "Snapshots over 2 MiB must negotiate the 4 MiB protocol")
    id = assert(fourProbe.message:match("^H:(%x+)$"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCB", "V:" .. id, "WHISPER", "Fourmeg")
    local sentBefore = #sentMessages
    Tick(0.3)
    for index = sentBefore + 1, #sentMessages do
        assert(sentMessages[index].target ~= "Fourmeg", "An old batch reply must not authorize 4 MiB data")
    end
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC4", "V:" .. id, "WHISPER", "Fourmeg")
    Tick(0.3)
    assert(sentMessages[#sentMessages].message == "Q:1")
    Tick(0.3)
    assert(sentMessages[#sentMessages].prefix == "ASHO_SYNC4"
        and sentMessages[#sentMessages].message:match("^B:"),
        "Large chunks must use only the negotiated 4 MiB prefix")
    Sync.Cancel("Fourmeg")
    print("Atomic large sync batches, limits and older-peer checks passed.")
    return
end

if arg[1] == "--diagnostics" then
    clock = 800000
    local account = environment.AshoholicDB.accounts[Data.GetLocalAccountId()]
    local main = account.realms.Realm.Main
    main.echoBuild = { updatedAt = clock - 7 * 86400 }
    main.contracts = { updatedAt = clock + 1 }
    main.run = "PrivateBadGroup"
    main.trials = {}
    local summary = Data.GetDiagnosticsSummary()
    assert(summary.accounts == 1 and summary.characters == 1)
    assert(summary.characterGroups.echoBuild.old == 1)
    assert(summary.characterGroups.contracts.future == 1 and summary.characterGroups.run.invalid == 1)
    assert(summary.characterGroups["trials.champion"].missing == 1)
    assert(summary.characterGroups["trials.crusader"].invalid == 0)
    main.basics.gold, main.basics.location = 918273645, "PrivateLocation"
    account.name = "PrivateAlias"
    account.characterNotes = { ["main-guid"] = { text = "PrivateNotes", revision = 1, updatedAt = clock } }
    account.realms = { PrivateRealm = { PrivateCharacter = main } }
    environment.AshoholicDB.accounts[environment.AshoholicDB.myAccountId] = nil
    environment.AshoholicDB.myAccountId = "PrivateAccountId"
    environment.AshoholicDB.accounts.PrivateAccountId = account
    environment.GetBuildInfo = function() return "3.3.5", "12340", "PrivateBuildDate", 30300 end
    environment.GetAddOnMetadata = function() return "3.0.0-ptr.6" end
    environment.IsAddOnLoaded = function(name) return name == "ProjectEbonhold" or name == "FastSwap" end
    environment.FastSwap_PerformSwap = function() error("Diagnostics attempted a character swap") end
    environment.FastSwap_IsHookReady = function() return true end
    Load("AddOns/Ashoholic/Integrations/FastSwap.lua")
    Load("AddOns/Ashoholic/Integrations/Diagnostics.lua")
    Data.SetTrustedPeer("privatepeer-realm", "PrivatePeer")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "H:abcd:2:" .. Schema.VERSION, "WHISPER", "PrivatePeer")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "D:beef:1:1:invalid", "WHISPER", "PrivatePeer")
    local originalTransfers = Sync.GetTransfers
    Sync.GetTransfers = function()
        local transfers = originalTransfers()
        transfers[1].receive = "PrivateUnrecognizedStatus"
        return transfers
    end
    local before = Codec.Encode(environment.AshoholicDB)
    local sentBefore, printedBefore = #sentMessages, #printed
    local report = addon.Integrations.Diagnostics.BuildReport()
    assert(report:find("Ashoholic: 3.0.0-ptr.6", 1, true))
    assert(report:find("hook evidence: marker_detected", 1, true))
    assert(report:find("compatibility matching", 1, true))
    assert(report:find("receive unclassified", 1, true))
    assert(report:find("Error recorded: yes (free-text details omitted)", 1, true))
    assert(report:find("character.echoBuild: recent 0, old 1", 1, true))
    for _, private in ipairs({ "Private", "main-guid", "918273645", Data.GetLocalAccountId() }) do
        assert(not report:find(private, 1, true), "Report exposed a private value: " .. private)
    end
    assert(Codec.Encode(environment.AshoholicDB) == before, "Generating diagnostics changed saved data")
    assert(#sentMessages == sentBefore and #printed == printedBefore, "Generating diagnostics sent a message")
    environment.GetAddOnMetadata = function() return "3.0" end
    report = addon.Integrations.Diagnostics.BuildReport()
    assert(report:find("Ashoholic: 3.0", 1, true))
    environment.GetAddOnMetadata = function() return "3.0PrivateAlias" end
    report = addon.Integrations.Diagnostics.BuildReport()
    assert(report:find("unrecognized (value omitted)", 1, true) and not report:find("Private", 1, true))
    environment.GetAddOnMetadata = function() return "PrivateMetadata\nPrivateAlias" end
    report = addon.Integrations.Diagnostics.BuildReport()
    assert(report:find("unrecognized (value omitted)", 1, true) and not report:find("Private", 1, true))
    print("Redacted diagnostics health, privacy and read-only checks passed.")
    return
end

if arg[1] == "--selective-sync" then
    local notesMask, namesMask = SyncMask("notes"), SyncMask("names")
    local localId = Data.GetLocalAccountId()
    Data.SaveCharacterNote(localId, "Realm", "Main", "main-guid", "Bring potions")
    Data.SetAccountName(localId, "Chosen name")
    local full = Data.ExportCurrentAccount()
    local partial = Data.ExportCurrentAccount(notesMask)
    local identity = partial.account.realms.Realm.Main.basics
    assert(identity.identityOnly and identity.gold == nil and identity.location == nil and identity.class == nil)
    assert(partial.account.warband == nil and partial.account.realms.Realm.Main.activities == nil)
    assert(next(partial.accountNames) == nil and partial.account.characterNotes["main-guid"].text == "Bring potions")
    assert(#Codec.EncodeWire(partial) < #Codec.EncodeWire(full), "Notes-only Custom must send less data")
    ExpectError("valid sync category", function()
        Data.ExportCurrentAccount(string.rep("0", #Schema.SYNC_CATEGORIES))
    end)
    ExpectError("valid sync category", function()
        Data.ExportCurrentAccount(string.rep("1", #Schema.SYNC_CATEGORIES - 1))
    end)
    local names = Data.ExportCurrentAccount(namesMask)
    assert(next(names.account.realms) == nil and next(names.account.characterNotes) == nil)
    assert(names.accountNames[localId].name == "Chosen name")

    -- Excluded details remain unknown on a new account, then a later Full
    -- fills them. A newer identity-only timestamp must not refresh old gold.
    partial.accountId = "selective-remote"
    partial.account.realms.Realm.Main.basics.updatedAt = clock + 10
    Data.ImportAccount(partial)
    local function Remote()
        for _, account in ipairs(Data.GetRoster()) do
            if account.id == partial.accountId then return account end
        end
        error("Missing imported account")
    end
    assert(Remote().characters[1].gold == nil and Remote().characters[1].lastSeen == nil)
    assert(Remote().characters[1].note == "Bring potions")
    full.accountId, full.accountNames = partial.accountId, {}
    Data.ImportAccount(full)
    local gold, seen = Remote().characters[1].gold, Remote().characters[1].lastSeen
    assert(gold == 100 and seen ~= nil)
    partial.account.characterNotes["main-guid"].text = ""
    partial.account.characterNotes["main-guid"].updatedAt = clock + 20
    Data.ImportAccount(partial)
    assert(Remote().characters[1].gold == gold and Remote().characters[1].lastSeen == seen)
    assert(Remote().characters[1].note == nil and Remote().warband.gold == full.account.warband.gold)
    local invalid = Codec.Decode(Codec.Encode(partial))
    invalid.account.warband = full.account.warband
    ExpectError("excluded account group", function() Data.ImportAccount(invalid) end)
    invalid = Codec.Decode(Codec.Encode(partial))
    invalid.account.realms.Realm.Main.basics = full.account.realms.Realm.Main.basics
    ExpectError("excluded character group", function() Data.ImportAccount(invalid) end)
    invalid.schemaVersion = Schema.VERSION - 1
    ExpectError("matching data schema", function() Data.ImportAccount(invalid) end)
    assert(Remote().characters[1].gold == gold)

    Data.SetTrustedPeer("selective-realm", "Selective")
    local function Control(message)
        Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", message, "WHISPER", "Selective")
    end
    local function Transfer()
        for _, transfer in ipairs(Sync.GetTransfers()) do
            if transfer.target == "Selective" then return transfer end
        end
        error("Missing selective transfer")
    end
    local function Drain()
        local before = #sentMessages
        for _ = 1, 200 do
            Tick(0.3)
            if #sentMessages == before then return end
            before = #sentMessages
        end
        error("Selective exchange did not drain its send queue")
    end
    Sync.Start("Selective", notesMask)
    Tick(0.3)
    local token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):" .. SELECTIVE_PROTOCOL .. ":"))
    Control("V:" .. token .. ":2:" .. Schema.VERSION)
    assert(Transfer().send == "Incompatible protocol" and not Transfer().canFallback)
    ExpectError("no longer available", function() Sync.StartWithoutReply("Selective") end)
    Sync.Start("Selective", notesMask)
    Tick(0.3)
    token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):" .. SELECTIVE_PROTOCOL .. ":"))
    Control("V:" .. token .. ":" .. SELECTIVE_PROTOCOL .. ":" .. Schema.VERSION)
    local before = #sentMessages
    Drain()
    assert(sentMessages[before + 1].message == "Q:2:" .. token .. ":" .. notesMask)
    local chunks = {}
    for index = before + 1, #sentMessages do
        local part = sentMessages[index].message:match("^D:%x+:%d+:%d+:(.+)$")
        if part then chunks[#chunks + 1] = part end
    end
    local outgoingPacket = Codec.DecodeWire(table.concat(chunks))
    assert(outgoingPacket.selection == notesMask and outgoingPacket.account.warband == nil)
    local noteChunkCount = #chunks
    Data.SetTrustedPeer("fullpeer-realm", "Fullpeer")
    Sync.Start("Fullpeer")
    Tick(0.3)
    local fullToken = assert(sentMessages[#sentMessages].message:match("^H:(%x+):2:"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "V:" .. fullToken .. ":2:" .. Schema.VERSION, "WHISPER", "Fullpeer")
    before = #sentMessages
    Drain()
    local fullChunks = 0
    for index = before + 1, #sentMessages do
        local sent = sentMessages[index]
        if sent.target == "Fullpeer" and sent.message:match("^D:") then fullChunks = fullChunks + 1 end
    end
    assert(noteChunkCount < fullChunks, "Selected notes must use fewer actual data chunks than this Full snapshot")
    local rejected = CountPrinted("Transfer rejected:")
    local incomingWire = Codec.EncodeWire(full)
    local total = math.ceil(#incomingWire / 180)
    for index = 1, total do
        Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "D:abcdef:" .. index .. ":" .. total .. ":"
            .. incomingWire:sub((index - 1) * 180 + 1, index * 180), "WHISPER", "Selective")
    end
    assert(CountPrinted("Transfer rejected:") == rejected + 1, "A Custom exchange accepted a Full reply")
    Sync.Cancel("Selective")
    Drain()

    -- A receiving installation must build the same selected subset, not
    -- silently send its usual Full snapshot back.
    Data.SetTrustedPeer("requester-realm", "Requester")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "H:feed:" .. SELECTIVE_PROTOCOL .. ":" .. Schema.VERSION, "WHISPER", "Requester")
    Drain()
    before = #sentMessages
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "Q:2:feed:" .. notesMask, "WHISPER", "Requester")
    Drain()
    chunks = {}
    for index = before + 1, #sentMessages do
        local sent = sentMessages[index]
        local part = sent.target == "Requester" and sent.message:match("^D:%x+:%d+:%d+:(.+)$")
        if part then chunks[#chunks + 1] = part end
    end
    local reply = Codec.DecodeWire(table.concat(chunks))
    assert(reply.selection == notesMask and reply.account.warband == nil
        and reply.account.characterNotes["main-guid"].text == "Bring potions")
    assert(next(reply.accountNames) == nil)
    print("Selective sync export, merge and two-way protocol checks passed.")
    return
end

if arg[1] == "--sync-order" then
    Data.SetTrustedPeer("zulu-realm", "Zulu")
    Data.SetTrustedPeer("bravo-realm", "Bravo")
    Data.SetTrustedPeer("sender-realm", "Sender")
    local function Transfer(name)
        for _, entry in ipairs(Sync.GetTransfers()) do
            if entry.target == name then return entry end
        end
        error("Transfer not found: " .. name)
    end
    local function Chunk(name, id, index)
        Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "D:" .. id .. ":" .. index .. ":3:x", "WHISPER", name)
    end
    Chunk("Zulu", "aaaa", 1)
    local first = assert(Transfer("Zulu").progressOrder)
    Chunk("Bravo", "bbbb", 1)
    local second = assert(Transfer("Bravo").progressOrder)
    assert(second > first, "A later exchange must get a newer position")
    Chunk("Zulu", "aaaa", 2)
    Chunk("Zulu", "aaaa", 2)
    assert(Transfer("Zulu").progressOrder == first, "Chunks must not keep changing the position")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "Q:1", "WHISPER", "Zulu")
    Tick(0.3)
    assert(sentMessages[#sentMessages].message:match("^D:"))
    assert(Transfer("Zulu").progressOrder == first, "Both directions must share the exchange position")
    Sync.Cancel("Zulu")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "Q:1", "WHISPER", "Sender")
    Tick(0.3)
    local third = assert(Transfer("Sender").progressOrder)
    assert(third > second, "Sending a first chunk must establish a position")
    Sync.Start("Zulu")
    assert(Transfer("Zulu").progressOrder == first, "Checking a retry must preserve its previous position")
    Chunk("Zulu", "cccc", 1)
    assert(Transfer("Zulu").progressOrder > third, "A retry must get a new position once it transfers chunks")
    print("Sync transfer start ordering and retry checks passed.")
    return
end

if arg[1] == "--sync-timers" then
    Data.SetTrustedPeer("timer-realm", "Timer")
    Data.SetTrustedPeer("ahead-realm", "Ahead")
    local function Transfer(name)
        for _, entry in ipairs(Sync.GetTransfers()) do
            if entry.target == name then return entry end
        end
        error("Transfer not found: " .. name)
    end
    local function Near(actual, expected)
        assert(math.abs(actual - expected) < 0.001, tostring(actual) .. " ~= " .. expected)
    end
    Sync.Start("Timer")
    Sync.Start("Ahead")
    assert(Transfer("Timer").probeQueuePosition == 2 and not Transfer("Timer").sendWaitSeconds)
    Tick(0.3)
    Near(Transfer("Ahead").sendWaitSeconds, 10)
    Tick(2)
    Near(Transfer("Timer").elapsedSeconds, 2.3)
    Near(Transfer("Timer").sendWaitSeconds, 10)
    Near(Transfer("Ahead").sendWaitSeconds, 8)
    Tick(8.1)
    assert(Transfer("Ahead").send == "No reply" and not Transfer("Ahead").sendWaitSeconds)
    local stopped = Transfer("Ahead").elapsedSeconds
    Tick(2)
    Near(Transfer("Ahead").elapsedSeconds, stopped)

    Sync.Start("Timer")
    Near(Transfer("Timer").elapsedSeconds, 0)
    Tick(0.3)
    local token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "V:" .. token .. ":2:" .. Schema.VERSION, "WHISPER", "Timer")
    Tick(0.3)
    Near(Transfer("Timer").receiveWaitSeconds, 900)
    Tick(5)
    Near(Transfer("Timer").receiveWaitSeconds, 895)
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "D:abc:1:3:x", "WHISPER", "Timer")
    assert(Transfer("Timer").receiveWaitKind == "idle timeout")
    Near(Transfer("Timer").receiveWaitSeconds, 120)
    Tick(5)
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "D:abc:1:3:x", "WHISPER", "Timer")
    Near(Transfer("Timer").receiveWaitSeconds, 115)
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "D:abc:2:3:y", "WHISPER", "Timer")
    Near(Transfer("Timer").receiveWaitSeconds, 120)
    for _ = 1, 200 do
        if Transfer("Timer").send == "Waiting for import confirmation" then break end
        Tick(0.3)
    end
    assert(Transfer("Timer").send == "Waiting for import confirmation")
    assert(CountPrinted("Finished sending to Timer; waiting for confirmation.") == 1
        and Sync.GetStatus():find("Finished sending to Timer; waiting for confirmation.", 1, true))
    Near(Transfer("Timer").sendWaitSeconds, 900)
    Tick(2)
    Near(Transfer("Timer").sendWaitSeconds, 898)
    Sync.Cancel("Timer")
    assert(CountPrinted("Cancelled local sync with Timer; completed imports are not undone.") == 0
        and Sync.GetStatus():find("Cancelled local sync with Timer; completed imports are not undone.", 1, true))
    Near(Transfer("Timer").cancelSeconds, 8)
    Tick(8.1)
    assert(not Transfer("Timer").cancelSeconds)
    stopped = Transfer("Timer").elapsedSeconds
    Tick(2)
    Near(Transfer("Timer").elapsedSeconds, stopped)
    Sync.Start("Timer")
    Near(Transfer("Timer").elapsedSeconds, 0)
    Data.SetTrustedPeer("receiver-realm", "Receiver")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "D:def:1:2:x", "WHISPER", "Receiver")
    Near(Transfer("Receiver").receiveWaitSeconds, 120)
    local importCount, import = 0, Data.ImportAccount
    Data.ImportAccount = function(...)
        importCount = importCount + 1
        return import(...)
    end
    Tick(901)
    assert(Transfer("Receiver").receive == "Transfer timed out")
    assert(not Transfer("Receiver").receiveWaitSeconds and not Transfer("Receiver").active)
    assert(importCount == 0, "Incomplete chunks must never reach saved-data import")
    stopped = Transfer("Receiver").elapsedSeconds
    Tick(2)
    Near(Transfer("Receiver").elapsedSeconds, stopped)
    Data.ImportAccount = import
    Data.SetTrustedPeer("confirm-realm", "Confirm")
    Sync.Start("Confirm")
    Tick(0.3)
    local confirmToken = assert(sentMessages[#sentMessages].message:match("^H:(%x+):"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "V:" .. confirmToken .. ":2:" .. Schema.VERSION, "WHISPER", "Confirm")
    for _ = 1, 200 do
        if Transfer("Confirm").send == "Waiting for import confirmation" then break end
        Tick(0.3)
    end
    assert(Transfer("Confirm").send == "Waiting for import confirmation")
    Tick(901)
    assert(Transfer("Confirm").send == "Confirmation timed out" and Transfer("Confirm").error
        and CountPrinted("No import confirmation from Confirm.") == 0,
        "A missing confirmation must stay visible in the monitor without a chat message.")
    print("Sync elapsed, queued probe, reply, inactivity and confirmation timer checks passed.")
    return
end

if arg[1] == "--sync-stalls" then
    Data.SetTrustedPeer("slow-realm", "Slow")
    Data.SetTrustedPeer("stopped-realm", "Stopped")
    local function Transfer(name)
        for _, entry in ipairs(Sync.GetTransfers()) do
            if entry.target == name then return entry end
        end
        error("Transfer not found: " .. name)
    end
    local function Chunk(sender, id, index)
        Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "D:" .. id .. ":" .. index .. ":10:x", "WHISPER", sender)
    end
    local importCount, import = 0, Data.ImportAccount
    Data.ImportAccount = function(...)
        importCount = importCount + 1
        return import(...)
    end
    local sentBefore = #sentMessages
    Chunk("Slow", "abc", 1)
    Chunk("Stopped", "def", 1)
    Tick(29)
    assert(Transfer("Slow").receive == "Receiving")
    Tick(1)
    assert(Transfer("Slow").receive == "Stalled - no progress")
    assert(Transfer("Slow").receiveStalledSeconds == 30 and Transfer("Slow").receiveWaitSeconds == 90)
    assert(not Transfer("Slow").receiveSeconds and Transfer("Slow").active)
    Chunk("Slow", "abc", 1)
    assert(Transfer("Slow").receiveStalledSeconds == 30, "Duplicate chunks must not clear a stall")
    Chunk("Slow", "abc", 2)
    assert(Transfer("Slow").receive == "Receiving" and not Transfer("Slow").receiveStalledSeconds)
    assert(Transfer("Slow").receiveWaitSeconds == 120)
    Tick(60)
    Chunk("Slow", "abc", 3)
    Tick(30)
    assert(Transfer("Stopped").receive == "Transfer timed out", "Receive must expire at 120 seconds")
    assert(not Transfer("Stopped").active and Transfer("Stopped").canRetry)
    assert(Transfer("Slow").active and Transfer("Slow").receive == "Stalled - no progress")
    local stoppedElapsed = Transfer("Stopped").elapsedSeconds
    Chunk("Stopped", "def", 2)
    assert(Transfer("Stopped").receive == "Transfer timed out" and not Transfer("Stopped").active,
        "Late chunks must not resurrect an expired receive")
    Tick(30)
    Chunk("Slow", "abc", 4)
    assert(Transfer("Slow").receive == "Receiving" and Transfer("Slow").elapsedSeconds == 150,
        "Progressing transfers must be allowed to last longer than 2 minutes")
    Tick(119)
    assert(Transfer("Slow").active and Transfer("Slow").receiveWaitSeconds == 1)
    Tick(1)
    assert(Transfer("Slow").receive == "Transfer timed out" and not Transfer("Slow").active)
    assert(Transfer("Slow").canRetry and Transfer("Slow").received == 4)
    assert(Transfer("Stopped").elapsedSeconds == stoppedElapsed)
    assert(importCount == 0 and #sentMessages == sentBefore, "Timeout must neither import nor retry automatically")
    Sync.Start("Slow")
    assert(Transfer("Slow").send == "Checking peer" and Transfer("Slow").elapsedSeconds == 0)
    Chunk("Slow", "abc", 5)
    assert(not Transfer("Slow").received, "Old chunks must stay discarded even during a new attempt")
    Data.ImportAccount = import
    print("Sync stall thresholds, recovery, timeout isolation and manual retry checks passed.")
    return
end

if arg[1] == "--sync-liveness" then
    Data.SetTrustedPeer("slow-realm", "Slow")
    Data.SetTrustedPeer("other-realm", "Other")
    Data.SetTrustedPeer("legacy-realm", "Legacy")
    Data.ExportCurrentAccount = function() return { payload = string.rep("x", 50000) } end
    local function Transfer(name)
        for _, entry in ipairs(Sync.GetTransfers()) do
            if entry.target == name then return entry end
        end
        error("Transfer not found: " .. name)
    end
    local function Receive(prefix, sender, message)
        Fire("CHAT_MSG_ADDON", prefix, message, "WHISPER", sender)
    end
    local function Start(name)
        Sync.Start(name)
        Tick(0.3)
        local token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):"))
        Receive("ASHO_SYNCCTL", name, "V:" .. token .. ":2:" .. Schema.VERSION)
        Tick(0.3)
        assert(sentMessages[#sentMessages].message == "Q:1")
        Tick(0.3)
        local message = sentMessages[#sentMessages]
        assert(message.target == name and message.prefix == "ASHO_SYNCLIVE")
        local id, sequence = message.message:match("^P:(%x+):(%x+)$")
        assert(id and sequence)
        return id, sequence
    end
    local function Reply(name, id, sequence, session)
        Receive("ASHO_SYNCLIVE", name, "R:" .. id .. ":" .. sequence .. ":" .. (session or "a1"))
    end
    local id, sequence = Start("Slow")
    Reply("Slow", id, sequence)
    Tick(0.3)
    assert(sentMessages[#sentMessages].message:match("^D:") and Transfer("Slow").sent == 1)
    Tick(10)
    sequence = assert(sentMessages[#sentMessages].message:match("^P:" .. id .. ":(%x+)$"))
    Reply("Slow", id, sequence)
    Tick(30)
    assert(Transfer("Slow").send == "Peer not responding")
    local pausedCount = Transfer("Slow").sent
    local pending = assert(sentMessages[#sentMessages].message:match("^P:" .. id .. ":(%x+)$"))
    -- Another peer's control and data jobs must pass the paused snapshot.
    Receive("ASHO_SYNCCTL", "Other", "H:abcd:2:" .. Schema.VERSION)
    Tick(0.3)
    assert(sentMessages[#sentMessages].message == "V:abcd:2:" .. Schema.VERSION)
    Receive("ASHO_SYNC2", "Other", "Q:1")
    Tick(0.3)
    assert(sentMessages[#sentMessages].target == "Other"
        and sentMessages[#sentMessages].prefix == "ASHO_SYNCLIVE")
    Tick(0.3)
    assert(sentMessages[#sentMessages].target == "Other" and sentMessages[#sentMessages].message:match("^D:"))
    assert(Transfer("Slow").sent == pausedCount, "Paused chunks must not keep sending")
    Reply("Slow", id, pending)
    assert(Transfer("Slow").send == "Send stopped" and Transfer("Slow").canRetry)
    Tick(0.3)
    assert(sentMessages[#sentMessages].message == "X:" .. id)
    assert(not Transfer("Slow").active, "Response after pause must stop rather than resume the snapshot")
    Sync.Start("Slow")
    assert(Transfer("Slow").send == "Checking peer", "Manual retry must start a fresh exchange")
    Sync.Cancel("Slow")
    Sync.Cancel("Other")
    Tick(0.3)
    Tick(0.3)
    local sentBeforeBlockedProbe = #sentMessages
    Receive("ASHO_SYNCLIVE", "Slow", "P:beef:1")
    Tick(0.3)
    for index = sentBeforeBlockedProbe + 1, #sentMessages do
        assert(not sentMessages[index].message:match("^R:beef:"),
            "A locally cancelled peer must not receive liveness replies.")
    end

    id, sequence = Start("Legacy")
    Tick(10)
    assert(Transfer("Legacy").diagnostic:find("checks unavailable", 1, true))
    Tick(40)
    assert(Transfer("Legacy").send == "Sending", "Older peers must not be paused without support")
    Sync.Cancel("Legacy")
    Tick(0.3)

    Data.SetTrustedPeer("silent-realm", "Silent")
    id, sequence = Start("Silent")
    Reply("Silent", id, sequence)
    Tick(30.1)
    assert(Transfer("Silent").send == "Peer not responding", tostring(Transfer("Silent").send))
    Tick(119)
    assert(Transfer("Silent").send == "Peer not responding")
    Tick(1.1)
    assert(Transfer("Silent").send == "Send stopped" and Transfer("Silent").canRetry)
    Reply("Silent", id, sequence)
    assert(Transfer("Silent").send == "Send stopped", "Late replies must not restart a stopped send")
    Data.SetTrustedPeer("receiver-realm", "Receiver")
    Receive("ASHO_SYNC2", "Receiver", "D:aaaa:1:3:x")
    Receive("ASHO_SYNC2", "Receiver", "D:bbbb:1:3:y")
    Receive("ASHO_SYNCLIVE", "Receiver", "X:aaaa")
    assert(Transfer("Receiver").receive == "Receiving" and Transfer("Receiver").received == 1,
        "Discarding an old snapshot must not overwrite a newer receive")
    Receive("ASHO_SYNCLIVE", "Receiver", "X:bbbb")
    assert(Transfer("Receiver").receive == "Transfer stopped by peer")
    Receive("ASHO_SYNC2", "Receiver", "D:bbbb:2:3:z")
    assert(Transfer("Receiver").receive == "Transfer stopped by peer",
        "Late chunks for a stopped snapshot must be ignored")
    Receive("ASHO_SYNCLIVE", "Receiver", "P:beef:1")
    Tick(0.3)
    assert(sentMessages[#sentMessages].message:match("^R:beef:1:%x+$"),
        "Trusted peer checks must receive a response containing the session marker")
    Tick(0.3)
    Data.SetTrustedPeer("reload-realm", "Reload")
    id, sequence = Start("Reload")
    Reply("Reload", id, sequence, "a1")
    Tick(10.1)
    sequence = assert(sentMessages[#sentMessages].message:match("^P:" .. id .. ":(%x+)$"))
    Reply("Reload", id, sequence, "b2")
    assert(Transfer("Reload").send == "Send stopped",
        "A changed peer session must not resume an old snapshot")
    Tick(0.3)
    Data.SetTrustedPeer("quick-realm", "Quick")
    Data.ExportCurrentAccount = function() return { payload = "small" } end
    id, sequence = Start("Quick")
    Reply("Quick", id, sequence)
    Tick(0.3)
    assert(Transfer("Quick").send == "Waiting for import confirmation")
    Tick(30.1)
    assert(Transfer("Quick").send == "Peer not responding",
        "A finished send must still detect a silent peer before confirmation: " .. tostring(Transfer("Quick").send))
    pending = assert(sentMessages[#sentMessages].message:match("^P:" .. id .. ":(%x+)$"))
    Reply("Quick", id, pending)
    assert(Transfer("Quick").send == "Send stopped" and Transfer("Quick").canRetry,
        "A returning peer must not make an unconfirmed import look successful")
    Tick(0.3)
    Data.SetTrustedPeer("longwait-realm", "Longwait")
    id, sequence = Start("Longwait")
    Reply("Longwait", id, sequence)
    Tick(0.3)
    for _ = 1, 88 do
        Tick(10)
        sequence = assert(sentMessages[#sentMessages].message:match("^P:" .. id .. ":(%x+)$"))
        Reply("Longwait", id, sequence)
    end
    Tick(30)
    assert(Transfer("Longwait").send == "Peer not responding"
        and Transfer("Longwait").sendWaitSeconds == 120,
        "The original confirmation timeout must not interrupt a newly paused send")
    Tick(120)
    assert(Transfer("Longwait").send == "Send stopped" and Transfer("Longwait").canRetry)
    Tick(0.3)
    Data.SetTrustedPeer("confirmed-realm", "Confirmed")
    id, sequence = Start("Confirmed")
    Reply("Confirmed", id, sequence)
    Tick(0.3)
    Tick(30.1)
    assert(Transfer("Confirmed").send == "Peer not responding")
    Receive("ASHO_SYNC2", "Confirmed", "A:" .. id)
    assert(Transfer("Confirmed").send == "Import confirmed")
    Tick(40)
    assert(Transfer("Confirmed").send == "Import confirmed",
        "A completed import must not be changed by later liveness timeouts")
    Data.SetTrustedPeer("revoke-realm", "Revoke")
    id, sequence = Start("Revoke")
    Reply("Revoke", id, sequence)
    Tick(0.3)
    local sending = Transfer("Revoke")
    assert(sending.send == "Sending" or sending.send == "Waiting for import confirmation",
        "The test peer should have an active snapshot before trust is removed.")
    Sync.Untrust("Revoke")
    local revoked = Transfer("Revoke")
    assert(revoked.send == "Trust removed" and revoked.receive == "Not started" and not revoked.active,
        "Removing trust must immediately clear active transfer state.")
    local sentBeforeRevokedTick = #sentMessages
    Tick(1)
    for index = sentBeforeRevokedTick + 1, #sentMessages do
        assert(sentMessages[index].target ~= "Revoke", "Removing trust must discard queued messages.")
    end
    print("Peer response capability, pause, recovery, timeout and queue isolation checks passed.")
    return
end

if arg[1] == "--sync-restart" then
    Data.SetTrustedPeer("friend-realm", "Friend")
    local function Control(message)
        Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", message, "WHISPER", "Friend")
    end
    local function Transfer()
        for _, entry in ipairs(Sync.GetTransfers()) do
            if entry.target == "Friend" then return entry end
        end
        error("Transfer not found")
    end
    Control("H:aaaa:2:" .. Schema.VERSION)
    Tick(0.3)
    assert(sentMessages[#sentMessages].message == "V:aaaa:2:" .. Schema.VERSION)
    Control("C:aaaa")
    assert(Transfer().receive == "Cancelled by peer")
    -- This fresh check arrives before the cancellation acknowledgement is sent.
    Control("H:aaaa:2:" .. Schema.VERSION)
    assert(Transfer().receive == "Cancelled by peer", "An old check must not restart cancelled work")
    Control("H:bbbb:2:" .. Schema.VERSION)
    assert(Transfer().receive == "Waiting for account" and not Transfer().cancel)
    Tick(0.3)
    assert(sentMessages[#sentMessages].message == "V:bbbb:2:" .. Schema.VERSION,
        "A fresh peer restart must receive a reply without a local Start")
    Control("C:aaaa")
    assert(Transfer().receive == "Waiting for account", "Old cancellation must not stop the restart")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "Q:1", "WHISPER", "Friend")
    Tick(0.3)
    assert(sentMessages[#sentMessages].message:match("^D:"),
        "Restarted peer request must send a new snapshot")
    Sync.Cancel("Friend")
    Control("H:cccc:2:" .. Schema.VERSION)
    assert(Transfer().receive == "Cancelled locally",
        "A fresh peer check must not override explicit local cancellation")
    Sync.Start("Friend")
    Tick(0.3)
    local token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):"))
    Control("V:" .. token .. ":2:" .. Schema.VERSION)
    assert(Transfer().send == "Queued")
    Control("C:" .. token)
    Tick(0.3)
    assert(sentMessages[#sentMessages].message == "K:" .. token)
    Control("H:dddd:2:" .. Schema.VERSION)
    Tick(0.3)
    assert(sentMessages[#sentMessages].message == "V:dddd:2:" .. Schema.VERSION,
        "One-sided restart must also work after cancellation was acknowledged")
    print("One-sided sync restart and local cancellation protection checks passed.")
    return
end

if arg[1] == "--sync-controls" then
    Data.SetTrustedPeer("friend-realm", "Friend")
    Data.SetTrustedPeer("other-realm", "Other")
    local function Control(sender, message)
        Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", message, "WHISPER", sender)
    end
    local function Transfer(name)
        for _, entry in ipairs(Sync.GetTransfers()) do
            if entry.target == name then return entry end
        end
        error("Transfer not found: " .. name)
    end
    Data.SetTrustedPeer("late-realm", "Late")
    Sync.Start("Late")
    assert(CountPrinted("Checking whether Late responds to sync.") == 0
        and Sync.GetStatus():find("Checking whether Late responds to sync.", 1, true))
    Tick(0.3)
    local lateToken = assert(sentMessages[#sentMessages].message:match("^H:(%x+):"))
    -- Let the reply arrive after the deadline but before the updater handles it.
    uptime = uptime + 10.1
    Control("Late", "V:" .. lateToken .. ":2:" .. Schema.VERSION)
    assert(Transfer("Late").send == "No reply"
        and CountPrinted("No sync probe reply from Late.") == 0
        and Sync.GetStatus():find("No sync probe reply from Late.", 1, true))
    Sync.Start("Friend")
    Sync.Start("Other")
    Control("Stranger", "H:abcd:2:" .. Schema.VERSION)
    assert(CountPrinted("Ignored an untrusted request or transfer from Stranger.") == 1)
    Tick(0.3)
    local otherToken = assert(sentMessages[#sentMessages].message:match("^H:(%x+):"))
    ExpectError("no longer available", function() Sync.StartWithoutReply("Other") end)
    Tick(0.3)
    local friendToken = assert(sentMessages[#sentMessages].message:match("^H:(%x+):"))
    Control("Friend", "V:" .. friendToken .. ":2:" .. Schema.VERSION)
    assert(Transfer("Friend").diagnostic:find("matching protocol", 1, true))
    assert(Transfer("Friend").active and Transfer("Other").active)
    Tick(0.3)
    assert(sentMessages[#sentMessages].target == "Friend" and sentMessages[#sentMessages].message == "Q:1")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "D:abc:1:2:x", "WHISPER", "Friend")
    assert(Transfer("Friend").received == 1 and Transfer("Friend").receiveTotal == 2)
    Tick(9.3)
    assert(Transfer("Other").send == "Waiting for reply", "A peer must get the full 10 seconds")
    Tick(0.31)
    assert(Transfer("Other").send == "No reply" and Transfer("Other").canRetry and Transfer("Other").canFallback)
    assert(CountPrinted("No sync probe reply from Other.") == 0
        and Sync.GetStatus():find("No sync probe reply from Other.", 1, true))
    for _, sent in ipairs(sentMessages) do
        assert(sent.target ~= "Other" or sent.prefix ~= "ASHO_SYNC2", "A silent peer received snapshot traffic")
    end
    Control("Other", "V:" .. otherToken .. ":2:" .. Schema.VERSION)
    assert(Transfer("Other").send == "No reply", "A late reply must not start a skipped transfer")
    Sync.StartWithoutReply("Other")
    assert(Transfer("Other").active and not Transfer("Other").canFallback)
    Sync.Cancel("Friend")
    assert(Transfer("Friend").send == "Cancelled locally" and Transfer("Other").active)
    Tick(0.3)
    assert(sentMessages[#sentMessages].message == "C:" .. friendToken)
    Control("Friend", "K:" .. friendToken)
    assert(Transfer("Friend").cancel:find("confirmed cancellation", 1, true))
    local rejected = CountPrinted("Transfer rejected:")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "D:abc:2:2:y", "WHISPER", "Friend")
    assert(CountPrinted("Transfer rejected:") == rejected and Transfer("Friend").receive == "Cancelled locally",
        "Late chunks must not be imported after cancellation")
    Tick(0.3)
    assert(sentMessages[#sentMessages].target == "Other" and sentMessages[#sentMessages].message == "Q:1",
        "The original request is sent only after the manual fallback")
    Sync.Start("Friend")
    Control("Friend", "C:" .. friendToken)
    assert(Transfer("Friend").send == "Checking peer", "An old cancellation must not stop a new exchange")
    Control("Friend", "H:beef:2:" .. Schema.VERSION)
    Control("Friend", "C:beef")
    assert(Transfer("Friend").send == "Cancelled by peer" and Transfer("Other").active)
    Tick(0.3)
    assert(sentMessages[#sentMessages].message == "K:beef")
    Sync.Start("Friend")
    Control("Friend", "C:beef")
    assert(Transfer("Friend").send == "Checking peer", "A peer's old token must not cancel a restarted exchange")
    Sync.Cancel("Friend")
    Sync.Cancel("Other")

    -- Waiting in the outgoing queue must not count against the timeout.
    Data.SetTrustedPeer("waiting-realm", "Waiting")
    Data.SetTrustedPeer("ahead-realm", "Ahead")
    Sync.Start("Waiting")
    Sync.Start("Ahead")
    Tick(0.3)
    assert(sentMessages[#sentMessages].target == "Ahead")
    Tick(11)
    assert(sentMessages[#sentMessages].target == "Waiting" and Transfer("Waiting").send == "Waiting for reply")
    assert(Transfer("Ahead").send == "No reply")
    Tick(10)
    assert(Transfer("Waiting").send == "No reply")
    Sync.Start("Waiting")
    Tick(0.3)
    local retryToken = assert(sentMessages[#sentMessages].message:match("^H:(%x+):"))
    Control("Waiting", "V:" .. retryToken .. ":3:" .. Schema.VERSION)
    assert(Transfer("Waiting").send == "Incompatible protocol" and not Transfer("Waiting").canFallback)
    Sync.Start("Waiting")
    Tick(0.3)
    retryToken = assert(sentMessages[#sentMessages].message:match("^H:(%x+):"))
    Control("Waiting", "V:" .. retryToken .. ":2:" .. Schema.VERSION)
    Tick(0.3)
    assert(sentMessages[#sentMessages].target == "Waiting" and sentMessages[#sentMessages].message == "Q:1")
    Sync.Cancel("Waiting")
    Tick(0.3)

    -- Older peers can still initiate a trusted exchange with the original protocol.
    Data.SetTrustedPeer("legacy-realm", "Legacy")
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", "Q:1", "WHISPER", "Legacy")
    Tick(0.3)
    assert(sentMessages[#sentMessages].target == "Legacy" and sentMessages[#sentMessages].message:match("^D:"))

    -- Display names omit realms without changing trust or whisper routing.
    Sync.Trust("Faraway-OtherRealm")
    assert(Data.GetTrustedPeers()["faraway-otherrealm"] == "Faraway-OtherRealm")
    assert(CountPrinted("Trusted Faraway.") == 1)
    Sync.Start("Faraway-OtherRealm")
    assert(not Sync.GetStatus():find("OtherRealm", 1, true))
    Tick(0.3)
    local crossRealmProbe = sentMessages[#sentMessages]
    assert(crossRealmProbe.target == "Faraway-OtherRealm")
    local crossRealmToken = assert(crossRealmProbe.message:match("^H:(%x+):"))
    Control("Faraway-OtherRealm", "V:" .. crossRealmToken .. ":2:" .. Schema.VERSION)
    assert(Transfer("Faraway-OtherRealm").send == "Queued")
    assert(CountPrinted("Faraway replied; starting the account exchange.") == 0
        and Sync.GetStatus():find("Faraway replied; starting the account exchange.", 1, true))
    print("Sync control and cancellation checks passed.")
    return
end

local parsed = {}
assert(Integration.WatchWarbandBank(function(value) parsed[#parsed + 1] = value end) == true)
local function Parse(hex)
    local before, calls = #parsed, bankCalls
    environment.ExtBank_OnPacket(hex)
    assert(bankCalls == calls + 1 and #parsed <= before + 1)
    return parsed[before + 1]
end
local full = Parse(BankPacket(0, 2, 3, Tail(123456789012, 1)))
assert(full.gold == 123456789012 and full.unlocked == true and full.updatedAt == 2000)
-- A delta update has no bag entries, even with a non-zero bag count.
local delta = Parse(BankPacket(1, 5, 1, Tail(5000, 0)))
assert(delta.gold == 5000 and delta.unlocked == false)
local noOpenByte = Parse(BankPacket(1, 0, 0, Tail(0)))
assert(noOpenByte.gold == 0 and noOpenByte.unlocked == nil)
assert(Parse(BankPacket(1, 0, 0, Tail(2 ^ 53 - 1, 1))).gold == 2 ^ 53 - 1)
local truncated = BankPacket(0, 2, 4, Tail(5, 1))
truncated = string.sub(truncated, 1, #truncated - 80)
local ignoredPackets = {
    BankPacket(1, 0, 2), -- no tail (older server)
    BankPacket(1, 0, 0, Bytes(1)), -- store byte without gold
    BankPacket(1, 0, 0, Bytes(1) .. Number(5, 7)), -- gold cut short
    truncated, -- the item cells run past the end
    BankPacket(1, 0, 0, Tail(5, 1)) .. "a", -- odd length
    "0001", "",
    "zz" .. string.sub(BankPacket(1, 0, 0, Tail(5, 1)), 3), -- kind
    Bytes(1, 0, 0) .. "zzzz" .. Tail(5, 1), -- cell count
    BankPacket(1, 0, 0, "zz" .. Number(5, 8) .. Bytes(1)), -- store byte
    BankPacket(1, 0, 0, Bytes(1) .. "0g" .. Number(5, 7) .. Bytes(1)), -- gold
    BankPacket(1, 0, 0, Tail(5) .. "x1"), -- open byte
    BankPacket(1, 0, 0, Tail(2 ^ 53, 1)), -- too large to count exactly
    false, 12,
}
for index, hex in ipairs(ignoredPackets) do
    assert(Parse(hex) == nil, "Bank packet " .. index .. " should be ignored")
end
assert(Parse(nil) == nil)
-- An Ashoholic failure is reported without stopping the companion's bank.
local failObserver = true
Integration.WatchWarbandBank(function() if failObserver then error("observer failure") end end)
local callsBefore = bankCalls
environment.ExtBank_OnPacket(BankPacket(1, 0, 0, Tail(42, 1)))
assert(bankCalls == callsBefore + 1 and #errors == 2 and string.find(errors[2], "observer failure", 1, true))
failObserver = false
-- Without the companion's extended bank, nothing is watched.
local companionBank = environment.ExtBank_OnPacket
environment.ExtBank_OnPacket = nil
assert(Integration.WatchWarbandBank(Noop) == false)
environment.ExtBank_OnPacket = companionBank

-- Saving: an unchanged balance only confirms the saved one, without a redraw.
rosterChanges = 0
Data.SaveAccountWarband({ gold = 100, unlocked = true, updatedAt = 3000 })
assert(rosterChanges == 1)
Data.SaveAccountWarband({ gold = 100, unlocked = true, updatedAt = 3100 })
assert(rosterChanges == 1 and CurrentAccount().warband.updatedAt == 3100)
Data.SaveAccountWarband({ gold = 150, unlocked = true, updatedAt = 3200 })
assert(rosterChanges == 2)
Data.SaveAccountWarband({ gold = 150, updatedAt = 3300 })
assert(rosterChanges == 3 and CurrentAccount().warband.unlocked == nil)
Data.SaveAccountWarband({ gold = 1, unlocked = false, updatedAt = 3250 }) -- older
local current = CurrentAccount().warband
assert(rosterChanges == 3 and current.gold == 150 and current.updatedAt == 3300)
current.gold = 999
assert(CurrentAccount().warband.gold == 150, "The roster must return a copy")
for index, bad in ipairs({
    { gold = -1, updatedAt = 3400 }, { gold = 1.5, updatedAt = 3400 },
    { gold = 2 ^ 53, updatedAt = 3400 }, { gold = 5, unlocked = "yes", updatedAt = 3400 },
    { gold = 5 }, { unlocked = true, updatedAt = 3400 }, "not a snapshot",
}) do
    assert(not pcall(Data.SaveAccountWarband, bad), "Invalid Warband gold " .. index .. " was accepted")
end
assert(CurrentAccount().warband.gold == 150 and rosterChanges == 3)

-- 5. Sync exports the new data, accepts older packets and merges the warband
-- group by observation time.
local exported = Codec.Decode(Codec.Encode(Data.ExportCurrentAccount()))
assert(exported.schemaVersion == Schema.VERSION and exported.account.warband.gold == 150)
assert(exported.settings == nil and exported.account.ashoholicOfflineExport == nil)
assert(exported.account.realms.Realm.Main.activities.rail[1].items[1].name == string.rep("n", 64))
local function OtherPacket(version, warbandGroup)
    return {
        schemaVersion = version,
        accountId = "other-account",
        account = {
            name = "Synced account",
            warband = warbandGroup,
            realms = { Realm = { Alt = { basics = {
                guid = "alt-guid", class = "MAGE", level = 80, gold = 5, location = "Dalaran", updatedAt = 1500,
            } } } },
        },
    }
end
local function OtherAccount()
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == "other-account" then return account end
    end
end
assert(CurrentAccount().lastSyncedAt == nil)
assert(Data.ImportAccount(OtherPacket(6)) == true) -- version 6 has no warband group
assert(OtherAccount().warband == nil and OtherAccount().characters[1].name == "Alt")
assert(OtherAccount().lastSyncedAt == clock)
assert(Data.ImportAccount(OtherPacket(7, { gold = 777, unlocked = true, updatedAt = 1500 })) == true)
assert(OtherAccount().lastSyncedAt == clock)
assert(Data.ImportAccount(OtherPacket(8, { gold = 1, unlocked = false, updatedAt = 1400 })) == false)
assert(OtherAccount().warband.gold == 777)
assert(Data.ImportAccount(OtherPacket(8, { gold = 888, unlocked = false, updatedAt = 1600 })) == true)
local otherWarband = OtherAccount().warband
assert(otherWarband.gold == 888 and otherWarband.unlocked == false and otherWarband.updatedAt == 1600)
ExpectError("invalid Warband bank gold", function()
    Data.ImportAccount(OtherPacket(8, { gold = -5, updatedAt = 1700 }))
end)
assert(Data.ImportAccount(OtherPacket(13)) == false)
assert(Data.ImportAccount(OtherPacket(15)) == false)
assert(Data.ImportAccount(OtherPacket(16)) == false)
assert(Data.ImportAccount(OtherPacket(17)) == false)
ExpectError("different schema version", function() Data.ImportAccount(OtherPacket(Schema.VERSION + 1)) end)
assert(OtherAccount().warband.gold == 888)

-- Only explicit renames are shared. They can describe another account, even
-- before that account's character snapshot has reached this installation.
assert(next(Data.ExportCurrentAccount().accountNames) == nil)
Data.SetAccountName("other-account", "Horse Squad")
local namedExport = Codec.Decode(Codec.Encode(Data.ExportCurrentAccount()))
assert(namedExport.accountNames["other-account"].name == "Horse Squad")
assert(namedExport.accountNames.account == nil and namedExport.account.name ~= "Account")
assert(namedExport.account.realms.Realm.Alt == nil)

local namesPacket = OtherPacket(10)
namesPacket.accountNames = {
    account = { name = "New name", updatedAt = clock + 1, revision = 1, origin = "other-account" },
    ["third-account"] = { name = "Third name", updatedAt = clock + 1, revision = 1, origin = "other-account" },
}
assert(Data.ImportAccount(namesPacket))
assert(CurrentAccount().name == "New name")
assert(Data.ExportCurrentAccount().accountNames["third-account"].name == "Third name")
local thirdPacket = OtherPacket(9)
thirdPacket.accountId = "third-account"
assert(Data.ImportAccount(thirdPacket))
local function AccountById(id)
    for _, account in ipairs(Data.GetRoster()) do
        if account.id == id then return account end
    end
end
assert(AccountById("third-account").name == "Third name")

-- A newer local rename survives stale input; equal times use the origin ID
-- as a deterministic tie breaker, not the order in which packets arrive.
Data.SetAccountName("other-account", "Local name")
local revision = Data.ExportCurrentAccount().accountNames["other-account"]
namesPacket.accountNames = {
    ["other-account"] = { name = "Remote name", updatedAt = revision.updatedAt,
        revision = revision.revision, origin = "z-peer" },
}
assert(Data.ImportAccount(namesPacket))
assert(OtherAccount().name == "Remote name")
namesPacket.accountNames["other-account"].origin = "a-peer"
namesPacket.accountNames["other-account"].name = "Older tie"
Data.ImportAccount(namesPacket)
assert(OtherAccount().name == "Remote name")

-- A backwards local clock must not make a rename older than its predecessor.
local currentClock = clock
clock = revision.updatedAt - 10
Data.SetAccountName("other-account", "Clock-safe name")
local clockSafe = Data.ExportCurrentAccount().accountNames["other-account"]
assert(clockSafe.updatedAt == revision.updatedAt and clockSafe.revision == revision.revision + 1)
clock = currentClock

-- Resetting a local default shares no potentially private login name.
Data.RestoreAccountName("account", "Account")
local resetExport = Data.ExportCurrentAccount()
assert(resetExport.accountNames.account.reset == true and resetExport.accountNames.account.name == nil)
namesPacket.accountNames = {
    ["other-account"] = { reset = true, updatedAt = clock + 100, revision = 1, origin = "z-peer" },
}
assert(Data.ImportAccount(namesPacket))
assert(OtherAccount().name == "Synced account -account")

-- Malformed aliases must reject the entire packet before touching data.
local invalidPacket = OtherPacket(9, { gold = 9999, unlocked = true, updatedAt = 9999 })
invalidPacket.accountNames = { account = { name = "|bad", updatedAt = clock + 200, revision = 1, origin = "z-peer" } }
ExpectError("invalid shared account name", function() Data.ImportAccount(invalidPacket) end)
assert(OtherAccount().warband.gold == 888 and CurrentAccount().name == "Account")

-- Removal is local, clears per-account metadata, protects the current account
-- and does not revoke trust. A future sync can add the account again.
ExpectError("cannot remove the current account", function() Data.RemoveAccount("account") end)
Data.SetAccountVisible("third-account", false)
Data.SetTrustedPeer("third-realm", "Third")
database.settings.ui.dashboard.accountConfig = { ["third-account"] = { collapsed = true } }
Data.RemoveAccount("third-account")
assert(AccountById("third-account") == nil and Data.GetTrustedPeers()["third-realm"] == "Third")
assert(database.settings.accountSync["third-account"] == nil)
assert(database.settings.ui.accounts.hidden["third-account"] == nil)
assert(database.settings.ui.dashboard.accountConfig["third-account"] == nil)
assert(Data.ExportCurrentAccount().accountNames["third-account"] == nil)
assert(Data.ImportAccount(thirdPacket) and AccountById("third-account"))
assert(Data.IsAccountVisible("third-account"))
Data.SetTrustedPeer("third-realm", nil)

-- 6. The sync updater runs only while it has work.
local function Whisper(sender, message)
    Fire("CHAT_MSG_ADDON", "ASHO_SYNC2", message, "WHISPER", sender)
end
local function ReplyToProbe(sender)
    Tick(0.3)
    local sent = sentMessages[#sentMessages]
    assert(sent.target == sender and sent.prefix == "ASHO_SYNCCTL")
    local token = assert(sent.message:match("^H:(%x+):"))
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "V:" .. token .. ":2:" .. Schema.VERSION, "WHISPER", sender)
end
local function SendUntilWaiting(target)
    local guard = 0
    while true do
        for _, transfer in ipairs(Sync.GetTransfers()) do
            if transfer.target == target and transfer.send == "Waiting for import confirmation" then return end
        end
        guard = guard + 1
        assert(guard < 5000, "Sending never finished")
        Tick(0.3)
    end
end

-- Untrusted senders are reported once per ten minutes; at most 50 are
-- remembered, and each is forgotten after its ten minutes.
Whisper("Stranger", "Q:1")
Whisper("Stranger", "Q:1")
assert(CountPrinted("transfer from Stranger.") == 1 and transportFrame.shown)
Tick(0.3)
assert(transportFrame.shown)
uptime = uptime + 600
Tick(0.3)
assert(not transportFrame.shown)
Whisper("Stranger", "Q:1")
assert(CountPrinted("transfer from Stranger.") == 2 and transportFrame.shown)
for index = 1, 60 do Whisper("Stranger" .. index, "D:1:1:1:x") end
assert(CountPrinted("Ignored an untrusted") == 2 + 49)
uptime = uptime + 600
Tick(0.3)
assert(not transportFrame.shown)
Whisper("Stranger55", "Q:1")
assert(CountPrinted("transfer from Stranger55.") == 1)
uptime = uptime + 600
Tick(0.3)
assert(not transportFrame.shown)

-- An exchange keeps the updater running until its reply times out.
Data.SetTrustedPeer("friend-realm", "Friend")
Sync.Start("Friend")
assert(transportFrame.shown)
ReplyToProbe("Friend")
SendUntilWaiting("Friend")
assert(sentMessages[1].prefix == "ASHO_SYNCCTL" and sentMessages[1].message:match("^H:"))
assert(sentMessages[2].message == "Q:1" and sentMessages[2].target == "Friend")
local transferId = string.match(sentMessages[3].message, "^D:(%x+):1:")
assert(transferId and transportFrame.shown)
Whisper("Friend", "A:" .. transferId)
assert(CountPrinted("Friend confirmed the account import.") == 1
    and Sync.GetStatus():find("Friend confirmed the account import.", 1, true))
Tick(0.3)
assert(transportFrame.shown) -- still waiting for Friend's own account
uptime = uptime + 901
Tick(0.3)
assert(CountPrinted("No account reply from Friend.") == 1 and not transportFrame.shown)
assert(string.find(Sync.GetStatus(), "No account reply from Friend.", 1, true))

-- A received transfer wakes the updater, which sends the confirmation and
-- then stops. The imported account carries its Warband gold.
local wire = Codec.EncodeWire(OtherPacket(7, { gold = 999, unlocked = true, updatedAt = 1800 }))
assert(not string.find(wire, "~", 1, true))
local parts = {}
for position = 1, #wire, 150 do parts[#parts + 1] = string.sub(wire, position, position + 149) end
for index, part in ipairs(parts) do
    Whisper("Friend", "D:abc123:" .. index .. ":" .. #parts .. ":" .. part)
    assert(transportFrame.shown)
    if index == 1 and #parts > 1 then
        assert(CountPrinted("Receiving " .. #parts .. " chunks from Friend.") == 1
            and Sync.GetStatus():find("Receiving " .. #parts .. " chunks from Friend.", 1, true))
    end
end
assert(CountPrinted("Received Friend's account.") == 1 and OtherAccount().warband.gold == 999)
assert(string.find(Sync.GetStatus(), "Received Friend's account.", 1, true))
Tick(0.3)
assert(sentMessages[#sentMessages].message == "A:abc123" and not transportFrame.shown)

-- A request is answered; a repeat within ten seconds is refused, and the
-- remembered request time is forgotten afterwards.
Whisper("Friend", "Q:1")
assert(CountPrinted("Sending account data to trusted peer Friend.") == 1
    and Sync.GetStatus():find("Sending account data to trusted peer Friend.", 1, true))
Whisper("Friend", "Q:1")
assert(CountPrinted("Repeated sync request from Friend.") == 1 and transportFrame.shown)
SendUntilWaiting("Friend")
local replyId = string.match(sentMessages[#sentMessages].message, "^D:(%x+):")
Whisper("Friend", "A:" .. replyId)
assert(CountPrinted("Friend confirmed the account import.") == 2
    and Sync.GetStatus():find("Friend confirmed the account import.", 1, true))
uptime = uptime + 10
Tick(0.3)
assert(not transportFrame.shown)

-- A long reply stays alive while new chunks arrive, and its request no longer
-- reports a missing reply once receiving has started.
Sync.Start("Friend")
ReplyToProbe("Friend")
SendUntilWaiting("Friend")
local longTransferId = string.match(sentMessages[#sentMessages].message, "^D:(%x+):")
Whisper("Friend", "A:" .. longTransferId)
local third = math.floor(#wire / 3)
assert(third > 0 and #wire - third * 2 <= 200)
Whisper("Friend", "D:abc124:1:3:" .. string.sub(wire, 1, third))
uptime = uptime + 119
Tick(0.3)
Whisper("Friend", "D:abc124:2:3:" .. string.sub(wire, third + 1, third * 2))
uptime = uptime + 119
Tick(0.3)
assert(CountPrinted("No account reply from Friend.") == 1)
assert(CountPrinted("An incomplete account transfer timed out.") == 0)
Whisper("Friend", "D:abc124:3:3:" .. string.sub(wire, third * 2 + 1))
assert(CountPrinted("Received Friend's account") == 2
    and Sync.GetStatus():find("Received Friend's account", 1, true))
Tick(0.3)
assert(not transportFrame.shown)

-- Repeated copies of the same chunk must not keep an abandoned transfer alive.
Whisper("Friend", "D:abc125:1:2:x")
uptime = uptime + 119
Tick(0.3)
Whisper("Friend", "D:abc125:1:2:x")
uptime = uptime + 2
Tick(0.3)
assert(CountPrinted("An incomplete account transfer timed out.") == 1)
assert(not transportFrame.shown)

-- Ebonhold observations received before identity is complete are retried
-- without another game event, preserving each snapshot's observation time.
local callbacks, saved = {}, {}
local identityReady = false
local originalData, originalIntegration, originalCollectors = addon.Data, addon.Integrations.ProjectEbonhold, addon.Collectors
addon.Data = {
    SetProgressionRules = function() end,
    SaveAccountPrestige = function(snapshot) saved.prestige = snapshot end,
    SaveCharacterTorment = function(_, _, _, snapshot) saved.torment = snapshot end,
    SaveCharacterContracts = function(_, _, _, snapshot) saved.contracts = snapshot end,
    SaveCharacterEchoBuild = function(_, _, _, snapshot) saved.echoBuild = snapshot end,
}
addon.Collectors = { Character = { Collect = function()
    if identityReady then return "Realm", "Main", "main-guid" end
end } }
addon.Integrations.ProjectEbonhold = {
    GetProgressionRules = function() return {} end,
    WatchPrestige = function(callback) callbacks.prestige = callback end,
    WatchTorment = function(callback) callbacks.torment = callback end,
    WatchContracts = function(callback) callbacks.contracts = callback end,
    WatchEchoBuild = function(callback) callbacks.echoBuild = callback end,
}
Load("AddOns/Ashoholic/Collectors/Ebonhold.lua")
local ebonholdFrame = frames[#frames]
addon.Data, addon.Integrations.ProjectEbonhold, addon.Collectors = originalData, originalIntegration, originalCollectors
callbacks.prestige({ updatedAt = 101 })
callbacks.torment({ updatedAt = 102 })
callbacks.contracts({ updatedAt = 103 })
callbacks.echoBuild({ updatedAt = 104 })
assert(not saved.prestige and not ebonholdFrame.scripts.OnUpdate)
ebonholdFrame.scripts.OnEvent(ebonholdFrame, "PLAYER_LOGIN")
assert(saved.prestige.updatedAt == 101 and ebonholdFrame.scripts.OnUpdate)
Tick(1)
assert(not saved.torment and not saved.contracts and not saved.echoBuild)
identityReady = true
Tick(1)
assert(saved.torment.updatedAt == 102 and saved.contracts.updatedAt == 103 and saved.echoBuild.updatedAt == 104)
assert(not ebonholdFrame.scripts.OnUpdate)

assert(#errors == 2, "Unexpected reported errors: " .. tostring(errors[3]))
print("Data layer checks passed.")
