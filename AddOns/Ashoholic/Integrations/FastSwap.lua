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

function Integration.GetStatus()
    local loaded, hook = Integration.GetDiagnosticState()
    if loaded == "not_loaded" then
        return "Not loaded (enable FastSwap at character selection).", "Unknown while FastSwap is not loaded."
    end
    local descriptions = {
        check_unavailable = "Unknown (this FastSwap version has no hook check).",
        marker_detected = "Marker detected; this does not guarantee the hook is installed.",
        marker_not_detected = "Marker not detected; the hook may still work.",
    }
    return "Loaded.", descriptions[hook]
end

function Integration.CanSwap(account, character)
    if not account.isCurrent then return false, "Characters on other accounts require a separate login." end
    local realm = GetRealmName()
    if type(realm) ~= "string" or character.realm ~= realm then
        return false, "FastSwap can only select characters on the current realm."
    end
    local current = UnitName("player")
    if type(current) ~= "string" or current == "" then return false, "The current character is not known yet." end
    if string.lower(character.name) == string.lower(current) then
        return false, "You are already playing this character."
    end
    if type(_G.FastSwap_PerformSwap) ~= "function" then
        return false, "Enable the separate FastSwap addon to swap characters."
    end
    return true, "Switch to " .. character.name .. " using FastSwap."
end

function Integration.Swap(account, character)
    local allowed, reason = Integration.CanSwap(account, character)
    if not allowed then
        print("|cffffca63Ashoholic:|r " .. reason)
        return
    end
    _G.FastSwap_PerformSwap(character.name)
end
