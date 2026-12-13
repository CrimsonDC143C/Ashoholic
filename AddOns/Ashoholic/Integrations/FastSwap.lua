-- FastSwap switches characters only within the current account and realm.
-- The optional addon owns the actual logout and character-selection hook.
local addonName = ...
local addon = _G[addonName]
addon.Integrations = addon.Integrations or {}
local Integration = {}
addon.Integrations.FastSwap = Integration

-- The GlueXML marker can be hidden or left over from an earlier session, so
-- it is diagnostic evidence only and must never decide whether to swap.
function Integration.GetDiagnosticState()
    if type(_G.FastSwap_PerformSwap) ~= "function" then
        return "not_loaded", "unknown"
    end
    if type(_G.FastSwap_IsHookReady) ~= "function" then
        return "loaded", "check_unavailable"
    end
    if _G.FastSwap_IsHookReady() then
        return "loaded", "marker_detected"
    end
    return "loaded", "marker_not_detected"
end

-- Player-facing text is looked up when it is needed (not when this file
-- loads), so it follows the language chosen in Ashoholic's settings.
local function Text(key, fields)
    return addon.Locale.Text(key, fields)
end

local HOOK_STATUS_KEYS = {
    check_unavailable = "fastSwapHookCheckUnavailable",
    marker_detected = "fastSwapMarkerDetected",
    marker_not_detected = "fastSwapMarkerNotDetected",
}

function Integration.GetStatus()
    local loaded, hook = Integration.GetDiagnosticState()
    if loaded == "not_loaded" then
        return Text("fastSwapNotLoaded"), Text("fastSwapHookUnknown")
    end
    return Text("fastSwapLoaded"), Text(HOOK_STATUS_KEYS[hook])
end

function Integration.CanSwap(account, character)
    if not account.isCurrent then return false, Text("swapOtherAccount") end
    local realm = GetRealmName()
    if type(realm) ~= "string" or character.realm ~= realm then
        return false, Text("swapOtherRealm")
    end
    local current = UnitName("player")
    if type(current) ~= "string" or current == "" then return false, Text("swapCurrentUnknown") end
    if string.lower(character.name) == string.lower(current) then
        return false, Text("swapAlreadyPlaying")
    end
    if type(_G.FastSwap_PerformSwap) ~= "function" then
        return false, Text("swapEnableFastSwap")
    end
    return true, Text("swapToCharacter", { character = character.name })
end

function Integration.Swap(account, character)
    local allowed, reason = Integration.CanSwap(account, character)
    if not allowed then
        print("|cffffca63Ashoholic:|r " .. reason)
        return
    end
    _G.FastSwap_PerformSwap(character.name)
end
