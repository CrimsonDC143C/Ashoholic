-- Local, opt-in support reports. Build from approved technical fields rather
-- than exporting a database/log and trying to remove private strings later.
local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local Diagnostics = {}
addon.Integrations.Diagnostics = Diagnostics

local function Version(value)
    if value == nil or value == "" then return "unavailable" end
    if type(value) ~= "string" or #value > 64
        or not (string.match(value, "^%d+%.%d+$")
            or string.match(value, "^%d+%.%d+%.%d+[%w%.%+%-]*$")) then
        return "unrecognized (value omitted)"
    end
    return value
end

local function Number(value)
    if type(value) ~= "number" or value ~= value or value < 0
        or value >= math.huge or value ~= math.floor(value) then return "unavailable" end
    return string.format("%.0f", value)
end

function Diagnostics.BuildReport()
    local data = addon.Data.GetDiagnosticsSummary()
    local sync = addon.Sync.GetDiagnosticsSummary()
    local client, build, _, interface = GetBuildInfo()
    local lines = {
        "ASHOHOLIC REDACTED DIAGNOSTICS - report format 1",
        "Local snapshot only. No requests, uploads or saved report.",
        "",
        "ENVIRONMENT",
        "Ashoholic: " .. Version(GetAddOnMetadata(addonName, "Version")),
        "Data schema: " .. Number(data.schemaVersion) .. " (expected " .. Number(Data.Schema.VERSION) .. ")",
        "Client: " .. Version(client) .. "; build: "
            .. (type(build) == "string" and string.match(build, "^%d+$") and #build <= 10 and build or "unavailable")
            .. "; interface: " .. Number(interface),
    }
    for _, name in ipairs({ "ProjectEbonhold", "FastSwap", "Nexus", "SharedMedia" }) do
        lines[#lines + 1] = name .. ": " .. (IsAddOnLoaded(name) and "loaded" or "not_loaded")
            .. "; version: " .. Version(GetAddOnMetadata(name, "Version"))
    end
    local loaded, hook = addon.Integrations.FastSwap.GetDiagnosticState()
    local hookStates = { unknown = true, check_unavailable = true, marker_detected = true, marker_not_detected = true }
    lines[#lines + 1] = "FastSwap API: " .. (loaded == "loaded" and "loaded" or "not_loaded")
        .. "; hook evidence: " .. (hookStates[hook] and hook or "unclassified")
    lines[#lines + 1] = "Hook evidence does not establish whether swapping works."
    lines[#lines + 1] = ""
    lines[#lines + 1] = "SAVED DATA HEALTH"
    lines[#lines + 1] = "Accounts: " .. Number(data.accounts) .. "; characters: " .. Number(data.characters)
        .. "; identity-only characters: " .. Number(data.identityOnly)
    lines[#lines + 1] = "Invalid structures: accounts " .. Number(data.invalidAccounts)
        .. ", realm containers " .. Number(data.invalidRealms) .. ", characters " .. Number(data.invalidCharacters)
    lines[#lines + 1] = "Recent = under 7 days; old = at least 7 days. Age is not proof of current/reset-valid data."
    lines[#lines + 1] = "Future = observation later than local clock; missing identity-only details stay unknown."
    lines[#lines + 1] = "Invalid = unusable group container/timestamp; this is not full contract validation."
    local function GroupLine(scope, group, counts)
        lines[#lines + 1] = scope .. "." .. group .. ": recent " .. Number(counts.recent)
            .. ", old " .. Number(counts.old) .. ", missing " .. Number(counts.missing)
            .. ", future " .. Number(counts.future) .. ", invalid " .. Number(counts.invalid)
    end
    for _, group in ipairs(Data.Schema.ACCOUNT_GROUPS) do GroupLine("account", group, data.accountGroups[group]) end
    for _, group in ipairs(Data.Schema.CHARACTER_GROUPS) do GroupLine("character", group, data.characterGroups[group]) end
    for _, group in ipairs(Data.Schema.TRIAL_GROUPS) do
        GroupLine("character", "trials." .. group, data.characterGroups["trials." .. group])
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "SYNC"
    lines[#lines + 1] = "Ready: " .. (sync.ready and "yes" or "no")
        .. "; control prefix: " .. (sync.controlReady and "available" or "unavailable")
    lines[#lines + 1] = "Protocols: Full " .. Number(sync.protocol) .. ", Custom " .. Number(sync.selectiveProtocol)
        .. "; trusted characters: " .. Number(sync.trusted) .. "; session exchanges: " .. Number(sync.totalTransfers)
    for index, transfer in ipairs(sync.transfers) do
        lines[#lines + 1] = "Peer " .. index .. ": " .. transfer.mode .. "; compatibility " .. transfer.compatibility
            .. "; active " .. (transfer.active and "yes" or "no")
        lines[#lines + 1] = "  Reported protocol " .. Number(transfer.peerProtocol)
            .. "; reported schema " .. Number(transfer.peerSchema)
        lines[#lines + 1] = "  Send " .. transfer.send .. " (" .. Number(transfer.sent) .. "/" .. Number(transfer.sendTotal)
            .. " chunks); receive " .. transfer.receive .. " (" .. Number(transfer.received)
            .. "/" .. Number(transfer.receiveTotal) .. " chunks)"
        lines[#lines + 1] = "  Error recorded: " .. (transfer.errorPresent and "yes (free-text details omitted)" or "no")
    end
    if sync.totalTransfers > #sync.transfers then
        lines[#lines + 1] = "Additional exchanges omitted: " .. Number(sync.totalTransfers - #sync.transfers)
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Names, realms, IDs, notes, balances, character builds, raw errors and packet contents are excluded."
    return table.concat(lines, "\n")
end
