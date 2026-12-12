-- Focused character-selection and diagnostic checks; run with Lua 5.1.
local function NewGlue(target, names, onSelect)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    local cvars = { fastSwapSlot1 = target }
    local selected, entries, notices = nil, {}, {}
    local frame = {}
    function frame:RegisterEvent() end
    function frame:SetScript(name, callback) self[name] = callback end
    function env.CreateFrame() return frame end
    function env.RegisterCVar(name, value) cvars[name] = cvars[name] or value end
    function env.GetCVar(name) return cvars[name] end
    function env.SetCVar(name, value) cvars[name] = value end
    function env.GetNumCharacters() return #names end
    function env.GetCharacterInfo(index) return names[index] end
    function env.SelectCharacter(index)
        selected = index
        if onSelect then onSelect(names, index) end
    end
    function env.GetCharacterSelection() return selected end
    function env.CharacterSelect_EnterWorld() entries[#entries + 1] = names[selected] end
    function env.EnterWorld() entries[#entries + 1] = names[selected] end
    env.CharacterSelect = {
        IsShown = function() return true end,
        CreateFontString = function()
            return {
                SetPoint = function() end,
                SetWidth = function() end,
                SetText = function(_, text) notices[#notices + 1] = text end,
            }
        end,
    }
    env.print = function() end
    setfenv(assert(loadfile("AddOns\\FastSwap\\FastSwap_Glue.lua")), env)()
    local function Tick(seconds) frame.OnUpdate(frame, seconds) end
    return Tick, entries, notices
end

-- A moved target is found by name before the first enter attempt.
local names = { "Other", "Target" }
local tick, entries = NewGlue("Target", names)
tick(0.16)
names[1], names[2] = names[2], names[1]
tick(0.35)
assert(#entries == 1 and entries[1] == "Target")

-- A numeric request still remembers the character originally found in that slot.
names = { "Other", "Target" }
tick, entries = NewGlue("2", names)
tick(0.16)
names[1], names[2] = names[2], names[1]
tick(0.35)
assert(#entries == 1 and entries[1] == "Target")

-- A missing character must never enter a different one.
names = { "Other", "Target" }
local notices
tick, entries, notices = NewGlue("Target", names)
tick(0.16)
names[2] = nil
tick(0.35)
tick(2)
assert(#entries == 0 and #notices == 1)

-- A list change during the selection call is checked before entering too.
names = { "Other", "Target" }
local selections = 0
tick, entries, notices = NewGlue("Target", names, function(list)
    selections = selections + 1
    if selections == 2 then list[1], list[2] = list[2], list[1] end
end)
tick(0.16)
tick(0.35)
assert(#entries == 0 and #notices == 1)

-- The fallback also re-resolves the name and stops if it has disappeared.
names = { "Other", "Target" }
tick, entries = NewGlue("Target", names)
tick(0.16)
tick(0.35)
names[1], names[2] = names[2], names[1]
tick(1.2)
assert(#entries == 2 and entries[1] == "Target" and entries[2] == "Target")
names = { "Other", "Target" }
tick, entries, notices = NewGlue("Target", names)
tick(0.16)
tick(0.35)
names[2] = nil
tick(1.2)
assert(#entries == 1 and entries[1] == "Target" and #notices == 1)

-- Hook detection remains advisory; a missing marker does not disable Swap.
local env = setmetatable({}, { __index = _G })
env._G = env
env.Ashoholic = {}
env.GetRealmName = function() return "Realm" end
env.UnitName = function() return "Current" end
-- Status text comes from the English dictionary.
setfenv(assert(loadfile("AddOns\\Ashoholic\\Localization\\Locale.lua")), env)("Ashoholic")
setfenv(assert(loadfile("AddOns\\Ashoholic\\Localization\\enUS.lua")), env)("Ashoholic")
setfenv(assert(loadfile("AddOns\\Ashoholic\\Integrations\\FastSwap.lua")), env)("Ashoholic")
local integration = env.Ashoholic.Integrations.FastSwap
local addonStatus, hookStatus = integration.GetStatus()
assert(string.find(addonStatus, "Not loaded", 1, true))
assert(string.find(hookStatus, "Unknown", 1, true))
env.FastSwap_PerformSwap = function() end
env.FastSwap_IsHookReady = function() return false end
addonStatus, hookStatus = integration.GetStatus()
assert(string.find(addonStatus, "Loaded", 1, true))
assert(string.find(hookStatus, "not detected", 1, true))
assert(integration.CanSwap({ isCurrent = true }, { name = "Target", realm = "Realm" }))
env.FastSwap_IsHookReady = function() return true end
_, hookStatus = integration.GetStatus()
assert(string.find(hookStatus, "does not guarantee", 1, true))
print("FastSwap checks passed.")
