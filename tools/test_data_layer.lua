-- Focused Lua 5.1 checks for the data layer: the schema version 7 migration,
-- the new Call Board fields, Warband bank gold (packet reading, saving and
-- sync merging) and the sync updater that now runs only while it has work.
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

Load("AddOns\\Ashoholic\\Data\\Schema.lua")
Load("AddOns\\Ashoholic\\Data\\Store.lua")
Load("AddOns\\Ashoholic\\Data\\StoreSync.lua")
Load("AddOns\\Ashoholic\\Data\\StoreSettings.lua")
Load("AddOns\\Ashoholic\\Data\\StoreRoster.lua")
Load("AddOns\\Ashoholic\\Integrations\\ProjectEbonhold.lua")
Load("AddOns\\Ashoholic\\Collectors\\Currencies.lua")
Load("AddOns\\Ashoholic\\Sync\\Codec.lua")
local frameCount = #frames
Load("AddOns\\Ashoholic\\Sync\\Transport.lua")
assert(#frames == frameCount + 1, "Transport should create one frame")
local transportFrame = frames[#frames]
local addon = environment.Ashoholic
local Schema, Data, Codec, Sync = addon.Data.Schema, addon.Data, addon.Sync.Codec, addon.Sync
local Integration = addon.Integrations.ProjectEbonhold

if arg[1] == "--equipment" then
    local equipped, levels = {}, {}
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
            environment.AshoholicEquipmentScanTextLeft2 = {
                GetText = function() return link == "heirloom" and "Item Level 160" or "" end,
            }
        end
        function tooltip:NumLines() return 2 end
        return tooltip
    end
    for slot = 1, 18 do
        if slot ~= 4 and slot ~= 17 then equipped[slot] = "gear" .. slot; levels[equipped[slot]] = 200 end
    end
    levels[equipped[1]] = nil
    Load("AddOns\\Ashoholic\\Collectors\\Character.lua")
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
    local detailsOnly = Data.ExportCurrentAccount("100000000")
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

-- 2. Call Board observations: new optional fields, and a quest Ashoholic
-- cannot identify is skipped instead of discarding the whole board.
Data.SaveCharacterBasics("Realm", "Main", {
    guid = "main-guid", class = "MAGE", level = 80, gold = 100, location = "Dalaran",
})
local rosterChanges = 0
Data.OnRosterChanged(function() rosterChanges = rosterChanges + 1 end)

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
        Quest(13, 1, "Paid contract", { cost = 5000 }),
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
SaveActivities(Activities({ rail = { named } }))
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
    Load("AddOns\\Ashoholic\\Integrations\\FastSwap.lua")
    Load("AddOns\\Ashoholic\\Integrations\\Diagnostics.lua")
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
    environment.GetAddOnMetadata = function() return "PrivateMetadata\nPrivateAlias" end
    report = addon.Integrations.Diagnostics.BuildReport()
    assert(report:find("unrecognized (value omitted)", 1, true) and not report:find("Private", 1, true))
    print("Redacted diagnostics health, privacy and read-only checks passed.")
    return
end

if arg[1] == "--selective-sync" then
    local notesMask, namesMask = "000000010", "000000001"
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
    ExpectError("valid sync category", function() Data.ExportCurrentAccount("000000000") end)
    ExpectError("valid sync category", function() Data.ExportCurrentAccount("1111111111") end)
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
    local token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):3:"))
    Control("V:" .. token .. ":2:" .. Schema.VERSION)
    assert(Transfer().send == "Incompatible protocol" and not Transfer().canFallback)
    ExpectError("no longer available", function() Sync.StartWithoutReply("Selective") end)
    Sync.Start("Selective", notesMask)
    Tick(0.3)
    token = assert(sentMessages[#sentMessages].message:match("^H:(%x+):3:"))
    Control("V:" .. token .. ":3:" .. Schema.VERSION)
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
    Fire("CHAT_MSG_ADDON", "ASHO_SYNCCTL", "H:feed:3:" .. Schema.VERSION, "WHISPER", "Requester")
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
    Near(Transfer("Timer").sendWaitSeconds, 900)
    Tick(2)
    Near(Transfer("Timer").sendWaitSeconds, 898)
    Sync.Cancel("Timer")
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
    assert(CountPrinted("Faraway replied; starting the account exchange.") == 1)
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
local function SendUntil(text, count)
    local guard = 0
    while CountPrinted(text) < count do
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
SendUntil("Finished sending to Friend", 1)
assert(sentMessages[1].prefix == "ASHO_SYNCCTL" and sentMessages[1].message:match("^H:"))
assert(sentMessages[2].message == "Q:1" and sentMessages[2].target == "Friend")
local transferId = string.match(sentMessages[3].message, "^D:(%x+):1:")
assert(transferId and transportFrame.shown)
Whisper("Friend", "A:" .. transferId)
assert(CountPrinted("Friend confirmed the account import.") == 1)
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
end
assert(CountPrinted("Received Friend's account.") == 1 and OtherAccount().warband.gold == 999)
assert(string.find(Sync.GetStatus(), "Received Friend's account.", 1, true))
Tick(0.3)
assert(sentMessages[#sentMessages].message == "A:abc123" and not transportFrame.shown)

-- A request is answered; a repeat within ten seconds is refused, and the
-- remembered request time is forgotten afterwards.
Whisper("Friend", "Q:1")
Whisper("Friend", "Q:1")
assert(CountPrinted("Sending account data to trusted peer Friend.") == 1)
assert(CountPrinted("Repeated sync request from Friend.") == 1 and transportFrame.shown)
SendUntil("Finished sending to Friend", 2)
local replyId = string.match(sentMessages[#sentMessages].message, "^D:(%x+):")
Whisper("Friend", "A:" .. replyId)
assert(CountPrinted("Friend confirmed the account import.") == 2)
uptime = uptime + 10
Tick(0.3)
assert(not transportFrame.shown)

-- A long reply stays alive while new chunks arrive, and its request no longer
-- reports a missing reply once receiving has started.
Sync.Start("Friend")
ReplyToProbe("Friend")
SendUntil("Finished sending to Friend", 3)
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
assert(CountPrinted("Received Friend's account") == 2)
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
Load("AddOns\\Ashoholic\\Collectors\\Ebonhold.lua")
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
