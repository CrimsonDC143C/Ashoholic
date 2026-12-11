-- Explicit, trusted character-to-character sharing. This uses a separate
-- addon-message prefix; it never replaces or sends Ebonhold server requests.
local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local Sync = addon.Sync
local Codec = Sync and Sync.Codec
if not Data or not Codec then error("Ashoholic sync loaded before its data or codec.") end

-- Version 2 uses the compact wire text from Codec.EncodeWire. A new prefix
-- keeps an older installation from misreading the new chunks.
local PREFIX = "ASHO_SYNC2"
-- Discovery and cancellation use a separate prefix. Older clients ignore it
-- and continue using the unchanged snapshot protocol above.
local CONTROL_PREFIX = "ASHO_SYNCCTL"
-- Older clients ignore this separate prefix rather than rejecting new control messages.
local LIVENESS_PREFIX = "ASHO_SYNCLIVE"
local BATCH_PREFIX = "ASHO_SYNCB"
local LARGE_PREFIX = "ASHO_SYNC4"
local COMPRESS_PREFIX = "ASHO_SYNCC"
local PROTOCOL_VERSION = 2
-- Full exchanges retain protocol 2. Protocol 4 explicitly negotiates a
-- bounded category mask; an older peer must never turn Custom into Full.
local SELECTIVE_PROTOCOL = 4
local PROBE_WAIT = 10
local CANCEL_WAIT = 8
-- An addon message holds 254 characters including the prefix. A data header
-- ("D:" .. id .. ":" .. index .. ":" .. total .. ":") uses at most 31.
local PART_SIZE = 200
local MAX_ENCODED = Codec.MAX_WIRE_BYTES
local MAX_PARTS = math.ceil(MAX_ENCODED / (PART_SIZE - 2))
local MAX_BATCH_ENCODED = Codec.MAX_BATCH_WIRE_BYTES
local MAX_BATCH_PARTS = math.ceil(MAX_BATCH_ENCODED / (PART_SIZE - 2))
local BATCH_PARTS = 1000
local SEND_INTERVAL = 0.30
local TIMEOUT = 900
local RECEIVE_STALL = 30
local RECEIVE_TIMEOUT = 120
local LIVE_INTERVAL = 10
local LIVE_STALL = 30
local LIVE_PAUSE_TIMEOUT = 120
-- A peer may ask for a new exchange only this many seconds after its last.
local REQUEST_COOLDOWN = 10
-- An untrusted sender is reported in chat once per WARNING_MEMORY seconds.
-- At most MAX_WARNINGS senders are remembered; beyond that, further untrusted
-- senders are ignored silently until older warnings expire, so a flood of
-- strangers can neither grow this table nor fill the chat.
local WARNING_MEMORY = 600
local MAX_WARNINGS = 50
-- lastRequest and warned map a peer key to the GetTime() of its last request
-- or warning; both are forgotten once they no longer matter.
local outgoing, incoming, lastRequest, warned = {}, {}, {}, {}
-- Remember only IDs, not payloads, so late chunks cannot restart an expired
-- receive. Expired entries are pruned on updates and before receiving data.
local discardedIncoming = {}
local awaiting, requests = {}, {}
local peers, exchanges, blocked = {}, {}, {}
local ready, controlReady, liveReady, batchReady, largeReady, compressReady, elapsed =
    false, true, true, true, true, true, 0
local lastMessage
local nextTransferId = 0
local nextControlId = 0
local nextProgressOrder = 0
-- An addon reload creates a new marker, so a resumed peer is not assumed to
-- retain the old in-memory chunks merely because it responds again.
local liveSession = string.format("%x%08x", time(), math.random(0, 0xffffff))
local frame = CreateFrame("Frame")
-- The updater (OnUpdate below) sends queued messages and expires old
-- transfers. WoW runs OnUpdate only while a frame is shown, but delivers
-- events to hidden frames too. The frame therefore starts hidden, is shown
-- whenever work is added, and hides itself once nothing is left to do.
frame:Hide()

local function WakeUpdater()
    frame:Show()
end

-- True while anything still needs sending, a reply or timeout is pending, or
-- a remembered request or warning has yet to expire.
local function HasWork()
    if outgoing[1] ~= nil or next(incoming) ~= nil or next(awaiting) ~= nil
        or next(requests) ~= nil or next(lastRequest) ~= nil or next(warned) ~= nil then return true end
    for _, peer in pairs(peers) do if peer.checking then return true end end
    for _, exchange in pairs(exchanges) do if exchange.cancelAt then return true end end
    return false
end

local function Say(message)
    lastMessage = message
    print("|cffffca63Ashoholic sync:|r " .. message)
end

-- Display only the character name; keep the full peer identity for routing.
function Sync.DisplayPeer(target)
    return string.match(target, "^[^%-]+") or target
end

-- A peer is identified by its character and realm, never by a supplied
-- account label. Missing realm means this character's current realm.
local function NormalizePeer(input)
    if type(input) ~= "string" then error("Enter a character name to sync.") end
    local target = string.match(input, "^%s*(.-)%s*$")
    if target == "" or #target > 120 or string.find(target, "[%c|:]") then
        error("Enter a valid character name.")
    end
    local name, realm = string.match(target, "^([^%-]+)%-(.+)$")
    if name then
        realm = string.gsub(realm, "%s+", "")
        target = name .. "-" .. realm
    else
        name, realm = target, GetRealmName()
    end
    if string.find(name, "[%s%-]") or type(realm) ~= "string" or realm == "" then
        error("Enter a valid character name.")
    end
    realm = string.gsub(realm, "%s+", "")
    local currentRealm = string.gsub(GetRealmName(), "%s+", "")
    if string.lower(realm) == string.lower(currentRealm) then
        -- WotLK whispers use bare names on this realm. Keeping an optional
        -- -Realm suffix in a saved target can make only one direction fail.
        target = name
    end
    return string.lower(name .. "-" .. realm), target
end

-- The Settings review uses the same identity rules as incoming messages.
function Sync.PeerKey(name)
    local key = NormalizePeer(name)
    return key
end

function Sync.PeerTarget(name)
    local _, target = NormalizePeer(name)
    return target
end

function Sync.Trust(name)
    local key, target = NormalizePeer(name)
    local selfKey = NormalizePeer(UnitName("player"))
    if key == selfKey then error("You cannot add your current character as a sync peer.") end
    Data.SetTrustedPeer(key, target)
    Say("Trusted " .. Sync.DisplayPeer(target) .. ". Add this character on the other account too.")
end

function Sync.Untrust(name)
    local key, target = NormalizePeer(name)
    if not Data.GetTrustedPeers()[key] then error(Sync.DisplayPeer(target) .. " is not a trusted peer.") end
    Data.SetTrustedPeer(key, nil)
    Say("Removed " .. Sync.DisplayPeer(target) .. " from trusted peers.")
end

function Sync.ListPeers()
    local names = {}
    for _, name in pairs(Data.GetTrustedPeers()) do names[#names + 1] = Sync.DisplayPeer(name) end
    table.sort(names)
    Say(#names > 0 and ("Trusted peers: " .. table.concat(names, ", ")) or "No trusted peers yet.")
end

local function Exchange(key, target)
    local exchange = exchanges[key]
    if not exchange then
        exchange = { key = key, target = target, startedAt = GetTime() }
        exchanges[key] = exchange
    elseif exchange.finishedAt then
        exchange.startedAt, exchange.finishedAt = GetTime(), nil
        exchange.progressStarted = nil
    end
    exchange.target = target
    return exchange
end

-- Keep the last position until a new attempt actually transfers a chunk.
-- The two directions of one exchange share a position, not one per chunk.
local function MarkProgressStarted(exchange)
    if not exchange.progressStarted then
        nextProgressOrder = nextProgressOrder + 1
        exchange.progressOrder, exchange.progressStarted = nextProgressOrder, true
    end
end

local function QueueControl(target, message, probeToken, prefix, liveOwner)
    if #outgoing >= 32 then error("Too many sync messages are already queued.") end
    table.insert(outgoing, 1, { target = target, message = message, prefix = prefix or CONTROL_PREFIX,
        probeToken = probeToken, liveOwner = liveOwner })
    WakeUpdater()
end

-- Only an identified peer's work is removed; other queued peers continue.
local function ClearPeer(key)
    for index = #outgoing, 1, -1 do
        if NormalizePeer(outgoing[index].target) == key then table.remove(outgoing, index) end
    end
    for id, record in pairs(incoming) do if record.key == key then incoming[id] = nil end end
    for id, record in pairs(awaiting) do if record.key == key then awaiting[id] = nil end end
    requests[key], lastRequest[key] = nil, nil
    if peers[key] then peers[key].checking, peers[key].probeSentAt = false, nil end
end

local function PeerHasTransfer(key)
    if requests[key] then return true end
    for _, job in ipairs(outgoing) do
        if (job.parts or job.request) and NormalizePeer(job.target) == key then return true end
    end
    for _, record in pairs(incoming) do if record.key == key then return true end end
    for _, record in pairs(awaiting) do if record.key == key then return true end end
    return false
end

local function PeerHasWork(key)
    if peers[key] and peers[key].checking then return true end
    for _, job in ipairs(outgoing) do if NormalizePeer(job.target) == key then return true end end
    return PeerHasTransfer(key)
end

-- Session clocks use uptime, never SavedVariables. Freeze elapsed time once
-- all directions and any cancellation confirmation have stopped.
local function RefreshExchangeClocks()
    local now = GetTime()
    for key, exchange in pairs(exchanges) do
        if PeerHasWork(key) or exchange.cancelAt then
            exchange.finishedAt = nil
        elseif not exchange.finishedAt then
            exchange.finishedAt = now
        end
    end
end

local function VersionMessage(protocol, schema, expected)
    expected = expected or PROTOCOL_VERSION
    if protocol ~= expected then
        return "Different sync protocols (local " .. expected .. ", peer " .. protocol
            .. "). Update both addons; compatibility is not confirmed."
    elseif schema ~= Data.Schema.VERSION then
        return "Different data schema versions (local " .. Data.Schema.VERSION .. ", peer " .. schema
            .. "). Update both addons if an import fails."
    end
    return "Peer reported matching protocol and data schema."
end

-- Split wire text into message-sized parts. An escape such as "~7c" is three
-- characters, so a part never ends in the middle of one.
local function SplitWire(wire)
    local parts, position = {}, 1
    while position <= #wire do
        local finish = math.min(position + PART_SIZE - 1, #wire)
        if string.sub(wire, finish, finish) == "~" then
            finish = finish - 1
        elseif string.sub(wire, finish - 1, finish - 1) == "~" then
            finish = finish - 2
        end
        parts[#parts + 1] = string.sub(wire, position, finish)
        position = finish + 1
    end
    return parts
end

local BeginFallback

local function EnqueueData(target, selection)
    if #outgoing >= 32 then error("Too many account transfers are already queued.") end
    local wire, batched, large, raw = Codec.EncodeTransferWire(Data.ExportCurrentAccount(selection))
    local queuedBytes = #wire
    for _, queued in ipairs(outgoing) do queuedBytes = queuedBytes + (queued.bytes or 0) end
    if queuedBytes > MAX_BATCH_ENCODED * 2 then error("Too much account data is already queued for sync.") end
    local parts = SplitWire(wire)
    if #parts > (batched and MAX_BATCH_PARTS or MAX_PARTS) then
        error("This account snapshot is too large to send.")
    end
    local tryCompression = compressReady and #raw >= 4096
    if not tryCompression and batched
        and ((large and not largeReady) or (not large and not batchReady)) then
        error("The required large sync prefix could not be registered.")
    end
    if (batched or tryCompression) and #outgoing >= 31 then error("Too many sync messages are already queued.") end
    nextTransferId = nextTransferId + 1
    local id = tostring(time()) .. string.format("%08x", nextTransferId)
    local job = { target = target, parts = parts, id = id, total = #parts, index = 1, selection = selection,
        batched = batched, batchPrefix = large and LARGE_PREFIX or BATCH_PREFIX, bytes = #wire }
    outgoing[#outgoing + 1] = job
    if tryCompression then
        job.raw, job.checkingCompression = raw, true
        QueueControl(target, "H:" .. id, nil, COMPRESS_PREFIX)
        outgoing[1].compressionProbe = job
    else
        BeginFallback(job)
    end
    WakeUpdater()
    return job
end

-- A single queued job sends the request before its chunks. This leaves room
-- for all queued probes to run before a large snapshot monopolizes the queue.
local function QueueExchange(key, target, selection)
    local requestMessage = "Q:1"
    if selection then
        requestMessage = "Q:2:" .. peers[key].sentToken .. ":" .. selection
    end
    local job
    for _, queued in ipairs(outgoing) do
        if queued.parts and NormalizePeer(queued.target) == key then
            if queued.selection ~= selection then error("A different category selection is already queued for this peer.") end
            job = queued
            break
        end
    end
    if not job then
        for _, transfer in pairs(awaiting) do
            if transfer.key == key then
                if #outgoing >= 32 then error("Too many sync messages are already queued.") end
                table.insert(outgoing, 1, { target = target, request = true, requestMessage = requestMessage })
                WakeUpdater()
                return
            end
        end
        job = EnqueueData(target, selection)
    end
    job.requestFirst = true
    job.requestMessage = requestMessage
end

local function NoProbeReply(key, target, reason)
    local peer = peers[key]
    if peer then
        peer.checking, peer.probeSentAt, peer.sentToken, peer.sentConfirmed = false, nil, nil, false
    end
    local exchange = Exchange(key, target)
    exchange.diagnostic = reason
    if not Data.GetTrustedPeers()[key] then
        exchange.send, exchange.receive = "Trust removed", "Not started"
        exchange.canFallback, exchange.canRetry = nil, nil
    elseif not PeerHasTransfer(key) then
        exchange.send, exchange.receive = "No reply", "No reply"
        exchange.canFallback, exchange.canRetry = exchange.selection == nil, true
        if exchange.selection then
            exchange.diagnostic = reason .. " Custom sync requires an updated peer; no Full fallback is sent."
        end
    end
end

function Sync.GetStatus()
    local lines = {}
    for _, record in pairs(incoming) do
        local label = GetTime() - record.lastProgressAt >= RECEIVE_STALL and "Stalled receiving from " or "Receiving "
        lines[#lines + 1] = label .. Sync.DisplayPeer(record.sender) .. ": " .. record.count .. "/" .. record.total .. " chunks"
    end
    local job = outgoing[1]
    if job then
        lines[#lines + 1] = job.live and job.live.pausedAt
            and ("Paused sending to " .. Sync.DisplayPeer(job.target) .. ": peer not responding")
            or job.parts and ("Sending to " .. Sync.DisplayPeer(job.target) .. ": " .. (job.index - 1) .. "/" .. job.total .. " chunks")
            or ("Queued message to " .. Sync.DisplayPeer(job.target))
    end
    for _, request in pairs(requests) do lines[#lines + 1] = "Waiting for " .. Sync.DisplayPeer(request.target) end
    for _, transfer in pairs(awaiting) do
        lines[#lines + 1] = transfer.live and transfer.live.pausedAt
            and ("Peer not responding: " .. Sync.DisplayPeer(transfer.target))
            or ("Waiting for confirmation from " .. Sync.DisplayPeer(transfer.target))
    end
    if #lines == 0 then lines[1] = "Idle." end
    local shown = math.min(2, #lines)
    local status = table.concat(lines, "\n", 1, shown)
    if #lines > shown then status = status .. "\n" .. (#lines - shown) .. " more transfer(s)." end
    if lastMessage then status = status .. "\nLast: " .. lastMessage end
    return status
end

-- Return display-only copies; live transport tables never escape to the UI.
function Sync.GetTransfers()
    local result, byKey, now = {}, {}, GetTime()
    for key, exchange in pairs(exchanges) do
        local item = {
            key = key, target = exchange.target, send = exchange.send, receive = exchange.receive,
            diagnostic = exchange.diagnostic, error = exchange.error, cancel = exchange.cancel,
            canFallback = exchange.canFallback, canRetry = exchange.canRetry,
            sent = exchange.sent, sendTotal = exchange.sendTotal,
            received = exchange.received, receiveTotal = exchange.receiveTotal,
            selection = exchange.selection, progressOrder = exchange.progressOrder,
            elapsedSeconds = math.max(0, (exchange.finishedAt or now) - exchange.startedAt),
            cancelSeconds = exchange.cancelAt and math.max(0, CANCEL_WAIT - (now - exchange.cancelAt)),
        }
        byKey[key], result[#result + 1] = item, item
    end
    for index, job in ipairs(outgoing) do
        local item = byKey[NormalizePeer(job.target)]
        if item then
            item.active = true
            if job.probeToken then item.probeQueuePosition = index end
        end
        if job.parts then
            if item then
                item.sent, item.sendTotal = job.index - 1, job.total
                if job.live and job.live.pausedAt then
                    item.sendWaitSeconds = math.max(0, LIVE_PAUSE_TIMEOUT - (now - job.live.pausedAt))
                    item.sendWaitKind = "paused send timeout"
                elseif index == 1 then
                    item.sendSeconds = (job.total - item.sent) * SEND_INTERVAL
                end
            end
        end
    end
    for _, record in pairs(incoming) do
        local item = byKey[record.key]
        if item then
            item.active = true
            item.received, item.receiveTotal = record.count, record.total
            local idle = now - record.lastProgressAt
            item.receiveWaitSeconds = math.max(0, RECEIVE_TIMEOUT - idle)
            item.receiveWaitKind = "idle timeout"
            if idle >= RECEIVE_STALL then
                item.receive = "Stalled - no progress"
                item.receiveStalledSeconds = idle
            end
            local seconds = now - record.startedAt
            if idle < RECEIVE_STALL and seconds > 0 and record.count > 1 then
                item.receiveSeconds = seconds * (record.total - record.count) / record.count
            end
        end
    end
    for key, record in pairs(requests) do
        local item = byKey[key]
        if item then
            item.active = true
            item.receiveWaitSeconds = math.max(0, TIMEOUT - (now - record.startedAt))
            item.receiveWaitKind = "reply timeout"
        end
    end
    for _, record in pairs(awaiting) do
        local item = byKey[record.key]
        if item then
            item.active = true
            if record.live and record.live.pausedAt then
                item.sendWaitSeconds = math.max(0, LIVE_PAUSE_TIMEOUT - (now - record.live.pausedAt))
                item.sendWaitKind = "paused send timeout"
            else
                item.sendWaitSeconds = math.max(0, TIMEOUT - (now - record.startedAt))
                item.sendWaitKind = "confirmation timeout"
            end
        end
    end
    for key, peer in pairs(peers) do
        local item = byKey[key]
        if peer.checking and item then
            item.active = true
            if peer.probeSentAt then
                item.sendWaitSeconds = math.max(0, PROBE_WAIT - (now - peer.probeSentAt))
                item.sendWaitKind = "reply timeout"
            end
        end
    end
    table.sort(result, function(a, b) return a.key < b.key end)
    return result
end

-- Only fixed status codes leave this adapter. In particular, diagnostic,
-- error and cancellation sentences can contain character names and must not
-- be copied into a support report.
function Sync.GetDiagnosticsSummary()
    local statuses = {
        ["Trust removed"] = "trust_removed", ["Not started"] = "not_started",
        ["No reply"] = "no_probe_reply", ["Cancelled locally"] = "cancelled_locally",
        ["Cancelled by peer"] = "cancelled_by_peer", ["Checking peer"] = "checking_peer",
        ["Waiting for peer"] = "waiting_for_peer", ["Waiting for reply"] = "waiting_for_reply",
        ["Queued"] = "queued", ["Waiting for account"] = "waiting_for_account",
        ["Sending"] = "sending", ["Receiving"] = "receiving",
        ["Peer not responding"] = "peer_not_responding",
        ["Send stopped"] = "send_stopped",
        ["Stalled - no progress"] = "receive_stalled",
        ["Transfer stopped by peer"] = "transfer_stopped_by_peer",
        ["Waiting for request"] = "waiting_for_request",
        ["Waiting for import confirmation"] = "waiting_for_import_confirmation",
        ["Import confirmed"] = "import_confirmed", ["Imported"] = "imported",
        ["Import failed"] = "import_failed", ["Import rejected"] = "import_rejected",
        ["Incompatible protocol"] = "incompatible_versions",
        ["Could not prepare transfer"] = "preparation_failed",
        ["Peer could not prepare its snapshot"] = "peer_preparation_failed",
        ["Transfer timed out"] = "transfer_timed_out",
        ["Confirmation timed out"] = "confirmation_timed_out",
        ["Reply timed out"] = "reply_timed_out",
    }
    local summary = { ready = ready, controlReady = controlReady,
        protocol = PROTOCOL_VERSION, selectiveProtocol = SELECTIVE_PROTOCOL, trusted = 0, transfers = {} }
    for _ in pairs(Data.GetTrustedPeers()) do summary.trusted = summary.trusted + 1 end
    local transfers = Sync.GetTransfers()
    summary.totalTransfers = #transfers
    for index = 1, math.min(20, #transfers) do
        local transfer = transfers[index]
        local exchange = exchanges[transfer.key]
        local compatibility = "not_checked"
        if exchange and exchange.peerProtocol then
            local expected = exchange.custom and SELECTIVE_PROTOCOL or PROTOCOL_VERSION
            compatibility = exchange.peerProtocol ~= expected and "protocol_mismatch"
                or exchange.peerSchema ~= Data.Schema.VERSION and "schema_mismatch" or "matching"
        end
        summary.transfers[index] = {
            mode = transfer.selection and "custom" or "full",
            send = transfer.send == nil and "not_observed" or statuses[transfer.send] or "unclassified",
            receive = transfer.receive == nil and "not_observed" or statuses[transfer.receive] or "unclassified",
            compatibility = compatibility, errorPresent = transfer.error ~= nil,
            peerProtocol = exchange and exchange.peerProtocol,
            peerSchema = exchange and exchange.peerSchema,
            active = transfer.active == true,
            sent = transfer.sent, sendTotal = transfer.sendTotal,
            received = transfer.received, receiveTotal = transfer.receiveTotal,
        }
    end
    return summary
end

-- Cancel is local immediately. A peer can confirm it stopped its remaining
-- work, but neither side can undo an import that already completed.
function Sync.Cancel(name)
    local key, target = NormalizePeer(name)
    local exchange = exchanges[key]
    if not exchange then error("There is no sync exchange for " .. Sync.DisplayPeer(target) .. ".") end
    local peer = peers[key]
    local token = peer and ((peer.sentConfirmed and peer.sentToken) or peer.receivedToken)
    ClearPeer(key)
    blocked[key] = { untilTime = GetTime() + TIMEOUT, token = token }
    exchange.send, exchange.receive = "Cancelled locally", "Cancelled locally"
    exchange.error, exchange.canFallback, exchange.canRetry = nil, nil, nil
    if peer and peer.confirmed and token then
        peer.updated = GetTime()
        exchange.cancel = "Waiting for the other character to confirm cancellation."
        exchange.cancelToken, exchange.cancelAt = token, GetTime()
        QueueControl(target, "C:" .. token)
    else
        exchange.cancel = "Stopped locally; the other character may still be sending. Start sync here to receive again."
        exchange.cancelToken, exchange.cancelAt = nil, nil
        WakeUpdater()
    end
    lastMessage = "Cancelled local sync with " .. Sync.DisplayPeer(target) .. "; completed imports are not undone."
    RefreshExchangeClocks()
end

function Sync.Start(name, selection)
    if not ready then error("Sync is not ready until login finishes.") end
    Data.Schema.ValidateSyncSelection(selection)
    if selection and not controlReady then error("Custom sync requires working version checks on both accounts.") end
    local key, target = NormalizePeer(name)
    local trusted = Data.GetTrustedPeers()[key]
    if not trusted then error(Sync.DisplayPeer(target) .. " is not trusted. Add it in Settings > Accounts & Sharing > Sync.") end
    local _, destination = NormalizePeer(trusted)
    -- A restart must not send a cancellation left over from the old attempt,
    -- or allow a late cancellation token to stop the new one.
    if blocked[key] then
        ClearPeer(key)
        peers[key] = nil
    end
    if PeerHasWork(key) then
        Say("An exchange with " .. Sync.DisplayPeer(destination) .. " is already in progress.")
        return
    end
    if controlReady and #outgoing >= 32 then error("Too many sync messages are already queued.") end
    blocked[key] = nil
    local exchange = Exchange(key, destination)
    exchange.startedAt, exchange.finishedAt = GetTime(), nil
    exchange.progressStarted = nil
    exchange.selection, exchange.custom = selection, selection ~= nil
    exchange.peerProtocol, exchange.peerSchema = nil, nil
    exchange.send, exchange.receive = "Checking peer", "Waiting for peer"
    exchange.sent, exchange.sendTotal, exchange.received, exchange.receiveTotal = nil, nil, nil, nil
    exchange.receiveId = nil
    exchange.error, exchange.cancel, exchange.cancelToken, exchange.cancelAt = nil, nil, nil, nil
    exchange.canFallback, exchange.canRetry = nil, nil
    if controlReady then
        exchange.diagnostic = "Checking peer version; older or unreachable peers may not reply."
        nextControlId = nextControlId + 1
        local token = string.format("%x%08x", time(), nextControlId)
        local peer = {}
        peer.sentToken, peer.sentConfirmed, peer.updated, peer.checking = token, false, GetTime(), true
        peers[key] = peer
        local protocol = selection and SELECTIVE_PROTOCOL or PROTOCOL_VERSION
        QueueControl(destination, "H:" .. token .. ":" .. protocol .. ":" .. Data.Schema.VERSION, token)
    else
        peers[key] = nil
        NoProbeReply(key, destination, "Version check unavailable: the sync control prefix could not be registered.")
    end
    WakeUpdater()
    if controlReady then lastMessage = "Checking whether " .. Sync.DisplayPeer(destination) .. " responds to sync." end
end

-- This is deliberately separate from Start/StartAll and requires explicit
-- confirmation in the UI. Never use it automatically for a silent peer.
function Sync.StartWithoutReply(name)
    local key, target = NormalizePeer(name)
    local trusted = Data.GetTrustedPeers()[key]
    if not trusted then error(Sync.DisplayPeer(target) .. " is not trusted. Add it first.") end
    local exchange = exchanges[key]
    if not exchange or exchange.selection or not exchange.canFallback or PeerHasWork(key) then
        error("The unconfirmed sync option is no longer available for " .. Sync.DisplayPeer(target) .. ".")
    end
    local _, destination = NormalizePeer(trusted)
    QueueExchange(key, destination)
    exchange.startedAt, exchange.finishedAt = GetTime(), nil
    exchange.progressStarted = nil
    exchange.canFallback, exchange.canRetry, exchange.error = nil, nil, nil
    exchange.send, exchange.receive = "Queued", "Waiting for account"
    exchange.diagnostic = "Started without a reply; the other character may be offline or incompatible."
    Say("Starting unconfirmed sync with " .. Sync.DisplayPeer(destination) .. ".")
end

function Sync.StartAll(selection)
    Data.Schema.ValidateSyncSelection(selection)
    local names = {}
    for _, name in pairs(Data.GetTrustedPeers()) do names[#names + 1] = name end
    table.sort(names)
    if #names == 0 then error("No trusted peers. Use /ash sync trust Character first.") end
    for _, name in ipairs(names) do Sync.Start(name, selection) end
end

local function StopPausedSend(job, reason, waitingForConfirmation)
    if waitingForConfirmation then
        awaiting[job.id] = nil
        for index = #outgoing, 1, -1 do
            if outgoing[index].liveOwner == job then table.remove(outgoing, index) end
        end
    else
        for index = #outgoing, 1, -1 do
            if outgoing[index] == job then table.remove(outgoing, index); break end
        end
    end
    local key = NormalizePeer(job.target)
    local exchange = Exchange(key, job.target)
    if requests[key] then
        requests[key] = nil
        exchange.receive = "Reply timed out"
    end
    exchange.send, exchange.canRetry = "Send stopped", true
    exchange.error = reason .. " Retry sends a fresh snapshot; completed imports remain."
    -- Ask an updated peer to discard only this snapshot, not its other work.
    if #outgoing < 32 then
        QueueControl(job.target, "X:" .. job.id, nil, LIVENESS_PREFIX)
    else
        exchange.error = exchange.error .. " Could not notify the peer: the sync message queue is full."
        Say("Could not notify " .. Sync.DisplayPeer(job.target) .. " that sending stopped: sync queue is full.")
    end
    Say("Stopped sending to " .. Sync.DisplayPeer(job.target) .. ": " .. reason)
end

-- A paused snapshot cannot safely resume: the peer may have reloaded and
-- lost its partial receive. Stop it whether the peer returns or stays silent.
local function UpdateLiveness(now)
    for index = #outgoing, 1, -1 do
        local job = outgoing[index]
        local live = job.live
        if live and live.supported then
            if live.pausedAt and now - live.pausedAt >= LIVE_PAUSE_TIMEOUT then
                StopPausedSend(job, "The peer did not respond for 2 minutes after sending paused.")
            elseif not live.pausedAt and now - live.lastReplyAt >= LIVE_STALL then
                live.pausedAt = now
                Exchange(NormalizePeer(job.target), job.target).send = "Peer not responding"
                Say("Paused sending to " .. Sync.DisplayPeer(job.target) .. ": peer not responding.")
            end
        elseif live and live.supported == nil and live.firstProbeAt
            and now - live.firstProbeAt >= LIVE_INTERVAL then
            live.supported = false
            Exchange(NormalizePeer(job.target), job.target).diagnostic =
                "Peer response checks unavailable; sent chunks are not delivery confirmation."
        end
    end
    for _, job in pairs(awaiting) do
        local live = job.live
        if live and live.supported then
            if live.pausedAt and now - live.pausedAt >= LIVE_PAUSE_TIMEOUT then
                StopPausedSend(job, "The peer did not respond for 2 minutes after confirmation waiting paused.", true)
            elseif not live.pausedAt and now - live.lastReplyAt >= LIVE_STALL then
                live.pausedAt = now
                Exchange(job.key, job.target).send = "Peer not responding"
                Say("Paused confirmation waiting for " .. Sync.DisplayPeer(job.target) .. ": peer not responding.")
            end
        elseif live and live.supported == nil and live.firstProbeAt
            and now - live.firstProbeAt >= LIVE_INTERVAL then
            live.supported = false
            Exchange(job.key, job.target).diagnostic =
                "Peer response checks unavailable; sent chunks are not delivery confirmation."
        end
        if awaiting[job.id] and live and live.supported ~= false and not live.queued
            and (not live.lastProbeAt or now - live.lastProbeAt >= LIVE_INTERVAL) then
            if #outgoing < 32 then
                if not live.pending then
                    live.sequence = live.sequence + 1
                    live.pending = string.format("%x", live.sequence)
                end
                live.queued = true
                QueueControl(job.target, "P:" .. job.id .. ":" .. live.pending, nil, LIVENESS_PREFIX, job)
            else
                Exchange(job.key, job.target).error = "Could not queue peer response check: sync queue is full."
                Say("Could not queue a peer response check for " .. Sync.DisplayPeer(job.target) .. ": sync queue is full.")
                live.lastProbeAt = now
            end
        end
    end
end

local function LiveProbeDue(job, now)
    local live = job.live
    if not live or live.supported == false then return false end
    return not live.lastProbeAt or now - live.lastProbeAt >= LIVE_INTERVAL
end

local function RemoveUntrustedBatch(job)
    local key = NormalizePeer(job.target)
    ClearPeer(key)
    local exchange = exchanges[key]
    if exchange then
        exchange.send, exchange.receive = "Trust removed", "Not started"
        exchange.error, exchange.canRetry = "Trust was removed during the large sync check.", nil
    end
end

local function FailBatchCheck(job, reason)
    for index = #outgoing, 1, -1 do
        if outgoing[index] == job or outgoing[index].batchProbe == job
            or outgoing[index].compressionProbe == job then
            table.remove(outgoing, index)
        end
    end
    local exchange = Exchange(NormalizePeer(job.target), job.target)
    exchange.send, exchange.error, exchange.canRetry = "Could not prepare transfer", reason, true
    if job.requestFirst then
        exchange.receive = "Not started"
    else
        -- The requester must not wait silently when our reply cannot start.
        local ok, problem = pcall(QueueControl, job.target, "F:1", nil, PREFIX)
        if not ok then
            exchange.error = reason .. " Could not notify the requester: " .. tostring(problem)
        end
    end
    Say("Could not prepare sync with " .. Sync.DisplayPeer(job.target) .. ": " .. reason)
end

-- Older peers ignore the compression probe. Keep the existing batch
-- negotiation and never send a new format without an explicit reply.
BeginFallback = function(job)
    job.raw, job.compressionState, job.checkingCompression = nil, nil, nil
    job.compressionProbeSentAt = nil
    if job.batched then
        if (job.batchPrefix == BATCH_PREFIX and not batchReady)
            or (job.batchPrefix == LARGE_PREFIX and not largeReady) then
            FailBatchCheck(job, "The required large sync prefix could not be registered.")
            return
        end
        job.checkingBatch = true
        local ok, problem = pcall(QueueControl, job.target, "H:" .. job.id, nil, job.batchPrefix)
        if ok then
            outgoing[1].batchProbe = job
        else
            FailBatchCheck(job, "Could not queue the large sync check: " .. tostring(problem))
        end
    end
end

local function ProcessCompression()
    for _, job in ipairs(outgoing) do
        if job.compressionState then
            if not Data.GetTrustedPeers()[NormalizePeer(job.target)] then
                RemoveUntrustedBatch(job)
                return
            end
            local ok, done, wire = pcall(Codec.CompressStep, job.compressionState)
            if not ok then
                FailBatchCheck(job, "Compression failed: " .. tostring(done))
            elseif done then
                job.compressionState = nil
                if #wire < job.bytes then
                    job.parts, job.bytes = SplitWire(wire), #wire
                    job.total, job.batched, job.compressed = #job.parts, true, true
                    job.batchPrefix = COMPRESS_PREFIX
                else
                    BeginFallback(job)
                end
            end
            return
        end
    end
end

local function SendNext()
    local now = GetTime()
    local job, jobIndex
    -- Skip paused data jobs so unrelated peers and control replies still run.
    for index, candidate in ipairs(outgoing) do
        if not candidate.checkingBatch and not candidate.checkingCompression and not candidate.compressionState
            and (not (candidate.live and candidate.live.pausedAt) or LiveProbeDue(candidate, now)) then
            job, jobIndex = candidate, index
            break
        end
    end
    if not job then return end
    if not Data.GetTrustedPeers()[NormalizePeer(job.target)] then
        if job.batchProbe or job.compressionProbe then
            RemoveUntrustedBatch(job.batchProbe or job.compressionProbe)
        elseif job.probeToken then
            local key = NormalizePeer(job.target)
            ClearPeer(key)
            NoProbeReply(key, job.target, "Trust was removed before the version check was sent.")
        end
        Say("Cancelled queued transfer to " .. Sync.DisplayPeer(job.target) .. ": trust was removed.")
        if not job.probeToken and not job.batchProbe and not job.compressionProbe then table.remove(outgoing, jobIndex) end
        return
    end
    if job.parts and not job.requestFirst and liveReady and not job.live then
        job.live = { sequence = 0 }
    end
    if job.parts and LiveProbeDue(job, now) then
        local live = job.live
        if not live.pending then
            live.sequence = live.sequence + 1
            live.pending = string.format("%x", live.sequence)
        end
        local ok, result = pcall(SendAddonMessage, LIVENESS_PREFIX,
            "P:" .. job.id .. ":" .. live.pending, "WHISPER", job.target)
        if not ok or result == false then
            local exchange = Exchange(NormalizePeer(job.target), job.target)
            exchange.error = "Could not send peer response check: " .. tostring(result)
            Say(exchange.error)
        end
        live.lastProbeAt = now
        live.firstProbeAt = live.firstProbeAt or now
        return
    end
    local message
    if job.message then
        message = job.message
    elseif job.request or job.requestFirst then
        message = job.requestMessage or "Q:1"
    elseif job.batched then
        local batch = math.floor((job.index - 1) / BATCH_PARTS) + 1
        local batchCount = math.ceil(job.total / BATCH_PARTS)
        local part = (job.index - 1) % BATCH_PARTS + 1
        message = (job.compressed and "C:" or "B:") .. job.id .. ":" .. batch .. ":" .. batchCount .. ":" .. part .. ":" .. job.total
            .. ":" .. job.parts[job.index]
    else
        message = "D:" .. job.id .. ":" .. job.index .. ":" .. job.total .. ":" .. job.parts[job.index]
    end
    local prefix = job.prefix or (job.batched and not job.requestFirst and job.batchPrefix or PREFIX)
    local ok, result = pcall(SendAddonMessage, prefix, message, "WHISPER", job.target)
    if not ok or result == false then
        local key = NormalizePeer(job.target)
        local exchange = exchanges[key]
        if exchange then exchange.error = "Could not send: " .. tostring(result) end
        if job.liveOwner then
            job.liveOwner.live.queued = nil
            job.liveOwner.live.lastProbeAt = now
        end
        table.remove(outgoing, jobIndex)
        if job.batchProbe then
            FailBatchCheck(job.batchProbe, "Could not check whether the peer supports large sync: " .. tostring(result))
        end
        if job.compressionProbe then
            BeginFallback(job.compressionProbe)
        end
        if job.probeToken then
            NoProbeReply(key, job.target, "The version check could not be sent.")
        end
        Say("Could not send to " .. Sync.DisplayPeer(job.target) .. ": " .. tostring(result))
        return
    end
    if job.request or job.requestFirst then
        local key = NormalizePeer(job.target)
        requests[key] = { target = job.target, startedAt = GetTime() }
        if job.request then table.remove(outgoing, jobIndex) else job.requestFirst = nil end
        -- The updater calls SendNext, so it is already running; waking it
        -- keeps the reply timeout working even if that ever changes.
        WakeUpdater()
    elseif job.message then
        if job.batchProbe then job.batchProbe.batchProbeSentAt = now end
        if job.compressionProbe then job.compressionProbe.compressionProbeSentAt = now end
        if job.liveOwner then
            local live = job.liveOwner.live
            live.queued, live.lastProbeAt = nil, now
            live.firstProbeAt = live.firstProbeAt or now
        end
        if job.probeToken then
            local key = NormalizePeer(job.target)
            local peer = peers[key]
            if peer and peer.checking and peer.sentToken == job.probeToken then
                peer.probeSentAt = GetTime()
                Exchange(key, job.target).send = "Waiting for reply"
            end
        end
        table.remove(outgoing, jobIndex)
    else
        local exchange = Exchange(NormalizePeer(job.target), job.target)
        MarkProgressStarted(exchange)
        exchange.send = "Sending"
        job.index = job.index + 1
        exchange.sent, exchange.sendTotal = job.index - 1, job.total
        if job.index > job.total then
            table.remove(outgoing, jobIndex)
            awaiting[job.id] = { key = NormalizePeer(job.target), target = job.target,
                id = job.id, live = job.live, startedAt = GetTime() }
            exchange.send = "Waiting for import confirmation"
            WakeUpdater()
            lastMessage = "Finished sending to " .. Sync.DisplayPeer(job.target) .. "; waiting for confirmation."
        end
    end
end

local function FinishIncoming(record, packet)
    if packet.selection ~= record.selection then
        error("The received snapshot does not match the agreed sync categories.")
    end
    if packet.accountId == Data.GetLocalAccountId() then
        error("The other client has the same saved account ID. Copied SavedVariables cannot identify two separate accounts; keep separate account identities before syncing.")
    end
    return Data.ImportAccount(packet)
end

local function CompleteIncoming(record, ok, result)
    incoming[record.key .. ":" .. record.id] = nil
    table.insert(outgoing, 1, { target = record.sender, message = (ok and "A:" or "E:") .. record.id })
    WakeUpdater()
    local exchange = Exchange(record.key, record.sender)
    if not ok then
        exchange.receive, exchange.error = "Import failed", tostring(result)
        Say("Transfer rejected: Could not import " .. Sync.DisplayPeer(record.sender) .. "'s account: " .. tostring(result))
        return
    end
    exchange.receive = "Imported"
    lastMessage = "Received " .. Sync.DisplayPeer(record.sender) .. "'s account"
        .. (result and "." or "; it was already up to date.")
end

local function ProcessDecompression()
    for _, record in pairs(incoming) do
        if record.decompressionState then
            if not Data.GetTrustedPeers()[record.key] then
                RemoveUntrustedBatch({ target = record.sender })
                return
            end
            local ok, done, packet = pcall(Codec.DecompressStep, record.decompressionState)
            record.lastProgressAt = GetTime()
            if not ok then
                CompleteIncoming(record, false, done)
            elseif done then
                local imported, result = pcall(FinishIncoming, record, packet)
                CompleteIncoming(record, imported, result)
            end
            return
        end
    end
end

local function ReceiveData(senderKey, sender, message, batched, compressed)
    local id, rawIndex, rawTotal, part
    if batched then
        local batch, batchCount, batchIndex
        id, batch, batchCount, batchIndex, rawTotal, part =
            string.match(message, compressed and "^C:(%x+):(%d+):(%d+):(%d+):(%d+):(.+)$"
                or "^B:(%x+):(%d+):(%d+):(%d+):(%d+):(.+)$")
        batch, batchCount, batchIndex = tonumber(batch), tonumber(batchCount), tonumber(batchIndex)
        local total = tonumber(rawTotal)
        if not batch or not batchCount or not batchIndex or not total
            or batchCount ~= math.ceil(total / BATCH_PARTS) or batch < 1 or batch > batchCount
            or batchIndex < 1 or batchIndex > BATCH_PARTS then
            error("Invalid sync batch.")
        end
        rawIndex = (batch - 1) * BATCH_PARTS + batchIndex
    else
        id, rawIndex, rawTotal, part = string.match(message, "^D:(%x+):(%d+):(%d+):(.+)$")
    end
    if not id or #id > 24 or #part > PART_SIZE then error("Invalid sync chunk.") end
    local index, total = tonumber(rawIndex), tonumber(rawTotal)
    if not index or not total or total < 1 or total > (batched and MAX_BATCH_PARTS or MAX_PARTS)
        or index < 1 or index > total then
        error("Invalid sync chunk count.")
    end
    local key = senderKey .. ":" .. id
    local now = GetTime()
    for discarded, expiresAt in pairs(discardedIncoming) do
        if now >= expiresAt then discardedIncoming[discarded] = nil end
    end
    if discardedIncoming[key] then return end
    local record = incoming[key]
    if not record then
        local active = 0
        for _ in pairs(incoming) do active = active + 1 end
        if active >= 8 then error("Too many incomplete account transfers.") end
        local exchange = exchanges[senderKey]
        if exchange and exchange.custom and not exchange.selection then
            error("Custom data arrived before a category request was agreed.")
        end
        record = { key = senderKey, id = id, sender = sender, total = total, parts = {}, count = 0, bytes = 0,
            batched = batched, compressed = compressed,
            startedAt = GetTime(), lastProgressAt = GetTime(), selection = exchange and exchange.selection }
        incoming[key] = record
        -- Wake the updater so this transfer times out if it never completes.
        WakeUpdater()
        lastMessage = "Receiving " .. total .. " chunks from " .. Sync.DisplayPeer(sender) .. "."
    elseif record.total ~= total or record.batched ~= batched or record.compressed ~= compressed then
        incoming[key] = nil
        error("Conflicting sync chunk counts.")
    end
    if record.decompressionState then return end
    if record.parts[index] and record.parts[index] ~= part then
        incoming[key] = nil
        error("Conflicting copies of a sync chunk.")
    end
    if not record.parts[index] then
        record.parts[index] = part
        record.count = record.count + 1
        record.bytes = record.bytes + #part
        local totalBytes = 0
        for _, transfer in pairs(incoming) do totalBytes = totalBytes + transfer.bytes end
        if record.bytes > (batched and MAX_BATCH_ENCODED or MAX_ENCODED) or totalBytes > MAX_BATCH_ENCODED then
            incoming[key] = nil
            error("Incoming account snapshot is too large.")
        end
        -- A reply has started; the incoming inactivity timer now tracks it.
        -- Duplicate chunks do not count as progress or keep a transfer alive.
        record.lastProgressAt = GetTime()
        requests[senderKey] = nil
        local exchange = Exchange(senderKey, sender)
        MarkProgressStarted(exchange)
        exchange.receive, exchange.received, exchange.receiveTotal = "Receiving", record.count, record.total
        exchange.receiveId = id
    end
    if record.count == record.total then
        local wire = table.concat(record.parts, "", 1, record.total)
        record.parts = nil
        if compressed then
            local ok, state = pcall(Codec.StartDecompression, wire)
            if ok then
                record.decompressionState = state
            else
                CompleteIncoming(record, false, state)
            end
        else
            local ok, changed = pcall(function()
                local packet = batched and Codec.DecodeTransferWire(wire) or Codec.DecodeWire(wire)
                return FinishIncoming(record, packet)
            end)
            CompleteIncoming(record, ok, changed)
        end
    end
end

-- Control messages are accepted only from locally trusted characters, just
-- like snapshots. Tokens associate cancellation with a recent handshake.
local function ReceiveControl(key, sender, message)
    local previous = peers[key]
    if previous and GetTime() - previous.updated >= TIMEOUT and not PeerHasWork(key) then
        peers[key] = nil
    end
    local kind, token, protocolText, schemaText = string.match(message, "^([HV]):(%x+):(%d+):(%d+)$")
    if kind then
        if #token > 24 or #protocolText > 6 or #schemaText > 6 then error("Invalid sync version message.") end
        if blocked[key] and GetTime() >= blocked[key].untilTime then blocked[key] = nil end
        if kind == "H" and blocked[key] then
            local block, peer = blocked[key], peers[key]
            -- A peer may restart the exchange it cancelled, but cannot undo
            -- our own Cancel. Replayed checks from the old attempt stay blocked.
            if not block.byPeer or token == block.token
                or (peer and (token == peer.sentToken or token == peer.receivedToken)) then
                return
            end
            ClearPeer(key)
            blocked[key], peers[key] = nil, nil
        end
        local peer = peers[key] or {}
        local protocol = tonumber(protocolText)
        if kind == "V" then
            if peer.sentToken ~= token or not peer.checking or not peer.probeSentAt then return end
            if GetTime() - peer.probeSentAt >= PROBE_WAIT then
                NoProbeReply(key, sender, "No reply: check online status, mutual trust and addon versions.")
                lastMessage = "No sync probe reply from " .. Sync.DisplayPeer(sender) .. "."
                return
            end
        end
        if kind == "H" then
            if peer.receivedToken ~= token and not PeerHasWork(key) then
                local exchange = Exchange(key, sender)
                exchange.send, exchange.receive = "Waiting for request", "Waiting for account"
                exchange.sent, exchange.sendTotal, exchange.received, exchange.receiveTotal = nil, nil, nil, nil
                exchange.receiveId = nil
                exchange.progressStarted = nil
                exchange.error, exchange.cancel, exchange.cancelToken, exchange.cancelAt = nil, nil, nil, nil
                exchange.canFallback, exchange.canRetry = nil, nil
                exchange.selection, exchange.custom = nil, protocol == SELECTIVE_PROTOCOL
                exchange.peerProtocol, exchange.peerSchema = nil, nil
            end
            peer.receivedToken = token
            peer.receivedProtocol = protocol
            peer.receivedSchema = tonumber(schemaText)
        else
            peer.sentConfirmed = true
        end
        peer.confirmed, peer.updated = true, GetTime()
        peers[key] = peer
        local exchange = Exchange(key, sender)
        exchange.peerProtocol, exchange.peerSchema = protocol, tonumber(schemaText)
        local expected = exchange.custom and SELECTIVE_PROTOCOL or PROTOCOL_VERSION
        exchange.diagnostic = VersionMessage(protocol, tonumber(schemaText), expected)
        if kind == "H" then
            local replyProtocol = protocol == SELECTIVE_PROTOCOL and SELECTIVE_PROTOCOL or PROTOCOL_VERSION
            QueueControl(sender, "V:" .. token .. ":" .. replyProtocol .. ":" .. Data.Schema.VERSION)
        else
            peer.checking, peer.probeSentAt = false, nil
            if protocol ~= expected or (exchange.custom and tonumber(schemaText) ~= Data.Schema.VERSION) then
                exchange.send, exchange.receive = "Incompatible protocol", "Not started"
                exchange.canRetry = true
                Say("Sync with " .. Sync.DisplayPeer(sender) .. " was not started: update both addons to compatible versions.")
                return
            end
            local ok, problem = pcall(QueueExchange, key, sender, exchange.selection)
            if not ok then
                exchange.send, exchange.receive = "Could not prepare transfer", "Not started"
                exchange.error, exchange.canRetry = tostring(problem), true
                Say("Could not prepare sync with " .. Sync.DisplayPeer(sender) .. ": " .. tostring(problem))
                return
            end
            exchange.send, exchange.receive = "Queued", "Waiting for account"
            exchange.canFallback, exchange.canRetry = nil, nil
            lastMessage = Sync.DisplayPeer(sender) .. " replied; starting the account exchange."
            WakeUpdater()
        end
        return
    end
    kind, token = string.match(message, "^([CK]):(%x+)$")
    if not kind or #token > 24 then error("Invalid sync control message.") end
    local peer, exchange = peers[key], exchanges[key]
    if not peer or (peer.sentToken ~= token and peer.receivedToken ~= token) then return end
    if kind == "C" then
        ClearPeer(key)
        blocked[key] = { untilTime = GetTime() + TIMEOUT, token = token, byPeer = true }
        exchange = Exchange(key, sender)
        exchange.send, exchange.receive = "Cancelled by peer", "Cancelled by peer"
        exchange.error, exchange.canFallback, exchange.canRetry = nil, nil, nil
        exchange.cancelToken, exchange.cancelAt = nil, nil
        exchange.cancel = "Peer cancelled. Completed imports remain; either character can start a new sync."
        QueueControl(sender, "K:" .. token)
        Say(Sync.DisplayPeer(sender) .. " cancelled the remaining sync work.")
    elseif exchange and exchange.cancelToken == token then
        exchange.cancel = "The other character confirmed cancellation of remaining work."
        exchange.cancelToken, exchange.cancelAt = nil, nil
    end
end

local function ReceiveLiveness(key, sender, message)
    local discardedId = string.match(message, "^X:(%x+)$")
    if discardedId then
        if #discardedId > 24 then error("Invalid sync transfer ID.") end
        local recordKey = key .. ":" .. discardedId
        local record = incoming[recordKey]
        -- Ignore later chunks even if this notice arrived before the first one.
        discardedIncoming[recordKey] = GetTime() + TIMEOUT
        if record then
            incoming[recordKey] = nil
            local exchange = exchanges[key]
            if exchange and exchange.receiveId == discardedId then
                exchange.receive, exchange.canRetry = "Transfer stopped by peer", true
                exchange.error = "Peer stopped this incomplete snapshot. Retry sends a fresh snapshot."
                exchange.receiveId = nil
            end
        end
        return
    end
    local id, sequence = string.match(message, "^P:(%x+):(%x+)$")
    if id then
        if #id > 24 or #sequence > 8 then error("Invalid sync peer response check.") end
        QueueControl(sender, "R:" .. id .. ":" .. sequence .. ":" .. liveSession, nil, LIVENESS_PREFIX)
        return
    end
    local session
    id, sequence, session = string.match(message, "^R:(%x+):(%x+):(%x+)$")
    if not id or #id > 24 or #sequence > 8 or #session > 24 then
        error("Invalid sync peer response check.")
    end
    local job, waiting
    for _, candidate in ipairs(outgoing) do
        if candidate.parts and candidate.id == id and NormalizePeer(candidate.target) == key then
            job = candidate
            break
        end
    end
    if not job then
        job = awaiting[id]
        if job and job.key == key then waiting = true else job = nil end
    end
    local live = job and job.live
    if not live or live.pending ~= sequence then return end
    if live.pausedAt then
        StopPausedSend(job, "The peer responded after sending paused.", waiting)
    elseif live.session and live.session ~= session then
        StopPausedSend(job, "The peer reloaded or reconnected during sending.", waiting)
    else
        if live.supported == false then
            Exchange(key, sender).diagnostic = "Peer response checks active; sent chunks are not delivery confirmation."
        end
        live.supported, live.lastReplyAt, live.pending, live.session = true, GetTime(), nil, session
        if live.queued then
            for index = #outgoing, 1, -1 do
                if outgoing[index].liveOwner == job then table.remove(outgoing, index) end
            end
            live.queued = nil
        end
    end
end

local function Receive(prefix, message, distribution, sender)
    if not ready or (prefix ~= PREFIX and prefix ~= CONTROL_PREFIX and prefix ~= LIVENESS_PREFIX
        and prefix ~= BATCH_PREFIX and prefix ~= LARGE_PREFIX and prefix ~= COMPRESS_PREFIX)
        or distribution ~= "WHISPER"
        or type(message) ~= "string" or type(sender) ~= "string" then return end
    local key = NormalizePeer(sender)
    local trusted = Data.GetTrustedPeers()[key]
    if not trusted then
        local now = GetTime()
        local warnedAt = warned[key]
        if warnedAt == nil or now - warnedAt >= WARNING_MEMORY then
            -- Count the remembered senders (at most MAX_WARNINGS, so cheap).
            local remembered = 0
            for _ in pairs(warned) do remembered = remembered + 1 end
            if warnedAt ~= nil or remembered < MAX_WARNINGS then
                warned[key] = now
                -- The updater forgets this warning after WARNING_MEMORY.
                WakeUpdater()
                Say("Ignored an untrusted request or transfer from " .. Sync.DisplayPeer(sender)
                    .. ". Trust this character only if you recognize it.")
            end
        end
        return
    end
    if prefix == LIVENESS_PREFIX then
        if liveReady then ReceiveLiveness(key, sender, message) end
        return
    end
    if prefix == CONTROL_PREFIX then
        if not controlReady then return end
        ReceiveControl(key, sender, message)
        return
    end
    if blocked[key] and GetTime() >= blocked[key].untilTime then blocked[key] = nil end
    if blocked[key] then return end
    if prefix == BATCH_PREFIX or prefix == LARGE_PREFIX or prefix == COMPRESS_PREFIX then
        if (prefix == BATCH_PREFIX and not batchReady) or (prefix == LARGE_PREFIX and not largeReady)
            or (prefix == COMPRESS_PREFIX and not compressReady) then return end
        local kind, token = string.match(message, "^([HV]):(%x+)$")
        if kind and #token <= 24 then
            if kind == "H" then
                QueueControl(sender, "V:" .. token, nil, prefix)
            else
                for _, job in ipairs(outgoing) do
                    if prefix == COMPRESS_PREFIX and job.checkingCompression and job.id == token
                        and job.compressionProbeSentAt and NormalizePeer(job.target) == key
                        and GetTime() - job.compressionProbeSentAt < PROBE_WAIT then
                        job.checkingCompression, job.compressionProbeSentAt = nil, nil
                        local ok, state = pcall(Codec.StartCompression, job.raw)
                        job.raw = nil
                        if ok then job.compressionState = state
                        else FailBatchCheck(job, "Compression could not start: " .. tostring(state)) end
                        break
                    elseif job.checkingBatch and job.batchPrefix == prefix and job.id == token and job.batchProbeSentAt
                        and NormalizePeer(job.target) == key and GetTime() - job.batchProbeSentAt < PROBE_WAIT then
                        job.checkingBatch, job.batchProbeSentAt = false, nil
                        Exchange(key, sender).send = "Queued"
                        break
                    end
                end
            end
        elseif prefix ~= COMPRESS_PREFIX and string.sub(message, 1, 2) == "B:" then
            ReceiveData(key, sender, message, true)
        elseif prefix == COMPRESS_PREFIX and string.sub(message, 1, 2) == "C:" then
            ReceiveData(key, sender, message, true, true)
        else
            error("Invalid large sync message.")
        end
        return
    end
    if message == "Q:1" or string.sub(message, 1, 4) == "Q:2:" then
        local exchange = Exchange(key, sender)
        local selection
        if message ~= "Q:1" then
            local token
            token, selection = string.match(message, "^Q:2:(%x+):([01]+)$")
            local peer = peers[key]
            if not token or #token > 24 or not peer or peer.receivedToken ~= token
                or peer.receivedProtocol ~= SELECTIVE_PROTOCOL or peer.receivedSchema ~= Data.Schema.VERSION
                or GetTime() - peer.updated >= TIMEOUT then
                error("Custom sync requires a matching, recent version check.")
            end
            Data.Schema.ValidateSyncSelection(selection)
            if PeerHasTransfer(key) and exchange.selection ~= selection then
                error("A different sync selection is already in progress. Finish or cancel it first.")
            end
        elseif exchange.custom and PeerHasWork(key) then
            error("A Full request cannot replace an active Custom exchange.")
        end
        local now = GetTime()
        if lastRequest[key] and now - lastRequest[key] < REQUEST_COOLDOWN then
            error("Repeated sync request from " .. Sync.DisplayPeer(sender) .. ".")
        end
        lastRequest[key] = now
        exchange.selection, exchange.custom = selection, selection ~= nil
        -- The updater forgets this request time after REQUEST_COOLDOWN.
        WakeUpdater()
        -- Reply to the actual sender, not a possibly outdated saved whisper
        -- spelling. Reuse an exchange already queued in this direction.
        local queued = false
        for _, job in ipairs(outgoing) do
            if job.parts and NormalizePeer(job.target) == key then
                if job.selection ~= selection then error("The queued snapshot has different sync categories.") end
                queued = true
                break
            end
        end
        if not queued then
            -- If this character cannot build its snapshot, tell the requester.
            -- Otherwise the error appears only here and the other side waits
            -- silently until its request times out.
            local built, problem = pcall(EnqueueData, sender, selection)
            if not built then
                exchange.send, exchange.canRetry = "Could not prepare transfer", true
                table.insert(outgoing, 1, { target = sender, message = "F:1" })
                WakeUpdater()
                error("Could not prepare this account for " .. Sync.DisplayPeer(sender) .. ": " .. tostring(problem))
            end
        end
        exchange.send = "Queued"
        exchange.sent, exchange.sendTotal = nil, nil
        lastMessage = "Sending account data to trusted peer " .. Sync.DisplayPeer(sender) .. "."
    elseif message == "F:1" then
        requests[key] = nil
        local exchange = Exchange(key, sender)
        exchange.receive, exchange.canRetry = "Peer could not prepare its snapshot", true
        exchange.error = "Check the other character's sync error for the reason."
        Say(Sync.DisplayPeer(sender) .. " could not prepare its account snapshot. The reason is shown in that character's chat.")
    elseif string.sub(message, 1, 2) == "D:" then
        ReceiveData(key, sender, message, false)
    else
        local status, id = string.match(message, "^([AE]):(%x+)$")
        local transfer = id and awaiting[id]
        if not transfer or transfer.key ~= key then error("Unrecognized sync confirmation from " .. Sync.DisplayPeer(sender) .. ".") end
        awaiting[id] = nil
        for index = #outgoing, 1, -1 do
            if outgoing[index].liveOwner == transfer then table.remove(outgoing, index) end
        end
        if status == "A" then
            Exchange(key, sender).send = "Import confirmed"
            lastMessage = Sync.DisplayPeer(sender) .. " confirmed the account import."
        else
            local exchange = Exchange(key, sender)
            exchange.send = "Import rejected"
            exchange.error = "Check the other character's sync error, including account identity or schema."
            Say(Sync.DisplayPeer(sender) .. " rejected the account import; check the other character's error message.")
        end
    end
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        if RegisterAddonMessagePrefix and RegisterAddonMessagePrefix(PREFIX) == false then
            error("Ashoholic could not register its sync message prefix.")
        end
        if RegisterAddonMessagePrefix and RegisterAddonMessagePrefix(CONTROL_PREFIX) == false then
            controlReady = false
            Say("Version checks and remote cancellation are unavailable: the sync control prefix could not be registered.")
        end
        if RegisterAddonMessagePrefix and RegisterAddonMessagePrefix(LIVENESS_PREFIX) == false then
            liveReady = false
            Say("Peer response checks are unavailable: the sync liveness prefix could not be registered.")
        end
        if RegisterAddonMessagePrefix and RegisterAddonMessagePrefix(BATCH_PREFIX) == false then
            batchReady = false
            Say("Large sync is unavailable: the batch prefix could not be registered.")
        end
        if RegisterAddonMessagePrefix and RegisterAddonMessagePrefix(LARGE_PREFIX) == false then
            largeReady = false
            Say("Sync above 2 MiB is unavailable: the 4 MiB prefix could not be registered.")
        end
        if RegisterAddonMessagePrefix and RegisterAddonMessagePrefix(COMPRESS_PREFIX) == false then
            compressReady = false
            Say("Compression is unavailable: the compressed sync prefix could not be registered.")
        end
        ready = true
        frame:UnregisterEvent("PLAYER_LOGIN")
        return
    end
    -- Incoming packets are untrusted input even when the sender is approved.
    -- Report a bad packet without interrupting WoW's other message handlers.
    local prefix, message, distribution, sender = ...
    local ok, problem = pcall(Receive, prefix, message, distribution, sender)
    if not ok then
        if type(sender) == "string" and (prefix == PREFIX or prefix == CONTROL_PREFIX
            or prefix == LIVENESS_PREFIX or prefix == BATCH_PREFIX or prefix == LARGE_PREFIX
            or prefix == COMPRESS_PREFIX)
            and distribution == "WHISPER" then
            local valid, key = pcall(NormalizePeer, sender)
            if valid and Data.GetTrustedPeers()[key] then Exchange(key, sender).error = tostring(problem) end
        end
        Say("Transfer rejected: " .. tostring(problem))
    end
    RefreshExchangeClocks()
end)
frame:SetScript("OnUpdate", function(_, delta)
    if ready then
        ProcessCompression()
        ProcessDecompression()
    end
    elapsed = elapsed + delta
    if elapsed < SEND_INTERVAL then return end
    elapsed = 0
    local now = GetTime()
    UpdateLiveness(now)
    if ready then SendNext() end
    for index = #outgoing, 1, -1 do
        local job = outgoing[index]
        if job and (job.checkingBatch or job.checkingCompression) then
            if not Data.GetTrustedPeers()[NormalizePeer(job.target)] then
                RemoveUntrustedBatch(job)
            elseif job.checkingCompression and job.compressionProbeSentAt
                and now - job.compressionProbeSentAt >= PROBE_WAIT then
                BeginFallback(job)
            elseif job.batchProbeSentAt and now - job.batchProbeSentAt >= PROBE_WAIT then
                FailBatchCheck(job, "The peer did not confirm support for large sync. Update both addons and retry.")
            end
        end
    end
    for key, record in pairs(incoming) do
        if now - record.lastProgressAt >= RECEIVE_TIMEOUT then
            incoming[key] = nil
            discardedIncoming[key] = now + TIMEOUT
            local exchange = Exchange(record.key, record.sender)
            if exchange.receiveId == record.id then
                exchange.receive = "Transfer timed out"
                exchange.canRetry = true
                exchange.error = "No new chunks for 2 minutes; incomplete receive discarded. "
                    .. "Check both characters are online, then Retry once the exchange has stopped."
                exchange.receiveId = nil
            end
            Say("An incomplete account transfer timed out.")
        end
    end
    for key, expiresAt in pairs(discardedIncoming) do
        if now >= expiresAt then discardedIncoming[key] = nil end
    end
    for id, transfer in pairs(awaiting) do
        if now - transfer.startedAt > TIMEOUT and not (transfer.live and transfer.live.pausedAt) then
            awaiting[id] = nil
            local exchange = Exchange(transfer.key, transfer.target)
            exchange.send = "Confirmation timed out"
            exchange.error = "No confirmation. Check both characters, trust, addon versions and connection."
            lastMessage = "No import confirmation from " .. Sync.DisplayPeer(transfer.target) .. "."
        end
    end
    for key, request in pairs(requests) do
        if now - request.startedAt > TIMEOUT then
            requests[key] = nil
            local exchange = Exchange(key, request.target)
            exchange.receive = "Reply timed out"
            exchange.error = "No reply. Check both characters are online, mutually trusted and running compatible addons."
            Say("No account reply from " .. Sync.DisplayPeer(request.target) .. ". Check that both characters are online and trusted.")
        end
    end
    -- Forget request times once they can no longer block a repeat, and
    -- untrusted senders once they may be reported again.
    for key, requestedAt in pairs(lastRequest) do
        if now - requestedAt >= REQUEST_COOLDOWN then lastRequest[key] = nil end
    end
    for key, warnedAt in pairs(warned) do
        if now - warnedAt >= WARNING_MEMORY then warned[key] = nil end
    end
    for key, peer in pairs(peers) do
        local exchange = exchanges[key]
        if peer.checking and peer.probeSentAt and now - peer.probeSentAt >= PROBE_WAIT then
            local target = exchange and exchange.target
            if target then
                NoProbeReply(key, target, "No reply: check online status, mutual trust and addon versions.")
                lastMessage = "No sync probe reply from " .. Sync.DisplayPeer(target) .. "."
            end
        end
        if now - peer.updated >= TIMEOUT and not PeerHasWork(key) then peers[key] = nil end
    end
    for key, record in pairs(blocked) do
        if now >= record.untilTime then blocked[key] = nil end
    end
    for _, exchange in pairs(exchanges) do
        if exchange.cancelAt and now - exchange.cancelAt >= CANCEL_WAIT then
            exchange.cancel = "Stopped locally; remote cancellation was not confirmed."
            exchange.cancelAt, exchange.cancelToken = nil, nil
        end
    end
    RefreshExchangeClocks()
    -- Nothing left to send or time out: stop running every frame. Adding new
    -- work shows the frame again (WakeUpdater). elapsed is 0 here, so the
    -- next message still waits a full SEND_INTERVAL after the previous one.
    if not HasWork() then frame:Hide() end
end)
