--[[
================================================================================
 Data/Store.lua - THE SAVED DATA ACCESS POINT
================================================================================

 This is the only file allowed to create and change AshoholicDB records.
 Collectors read information from WoW, then call functions here to save it.
 Later, Sync will use the same functions when importing another account.

 The ADDON_LOADED event is important: WoW loads the SavedVariables file before
 it sends this event, so AshoholicDB is ready to read and update here.
]]

local addonName = ...
local addon = _G[addonName]
local Data = addon.Data

if not Data or not Data.Schema then
    error("Ashoholic Data/Store.lua loaded before Data/Schema.lua.")
end

local Schema = Data.Schema

local database
local currentCharacter
local progressionRules
local encounterCatalog
local rosterListeners = {}
-- Each of these Ebonhold currencies has a spendable and a banked balance.
-- Soul Ash is listed separately because every balance update includes it.
local POOL_CURRENCIES = { "shard", "essence", "artisan" }
local PRESTIGE_FIELDS = { "count", "gateProgress", "pendingShards", "pendingEssence", "updatedAt" }
local CONTRACT_FIELDS = { "offeringBonusPct", "offeringsUsed", "offeringsMax", "anchorState", "anchorPlace", "updatedAt" }
local ECHO_BUILD_FIELDS = { "enabled", "slot", "name", "updatedAt" }
local ROSTER_ANCHOR_POINTS = {
    TOPLEFT = true,
    TOP = true,
    TOPRIGHT = true,
    LEFT = true,
    CENTER = true,
    RIGHT = true,
    BOTTOMLEFT = true,
    BOTTOM = true,
    BOTTOMRIGHT = true,
}

-- Returns a useful error rather than silently replacing unexpected saved data.
local function RequireTable(value, description)
    if type(value) ~= "table" then
        error("Ashoholic cannot use saved " .. description .. ": expected a table.")
    end
    return value
end

local function IsNonNegativeNumber(value)
    return type(value) == "number" and value >= 0
        and value < math.huge
end

local function IsNonNegativeInteger(value)
    return IsNonNegativeNumber(value) and value == math.floor(value)
end

local function RequireObservation(snapshot, description)
    RequireTable(snapshot, description .. " snapshot")
    if not IsNonNegativeInteger(snapshot.updatedAt) or snapshot.updatedAt == 0 then
        error("Ashoholic " .. description .. " needs an observation time.")
    end
end

local function RequireName(value, description)
    if type(value) ~= "string" or value == "" or #value > 128
        or string.match(value, "^%s*$")
        or string.find(value, "[%c]") then
        error("Ashoholic received an invalid " .. description .. ".")
    end
end

-- Count UTF-8 characters, not bytes, and reject malformed sequences before
-- notes are stored or shown. Newlines and tabs are allowed in the editor.
function Data.ValidateCharacterNote(text)
    if type(text) ~= "string" then return "Enter a text note." end
    if #text > 1024 then return "Notes can contain at most 256 characters." end
    local index, count = 1, 0
    while index <= #text do
        local first = string.byte(text, index)
        local length, secondMin, secondMax = 1, 128, 191
        if first < 128 then
            if (first < 32 and first ~= 9 and first ~= 10 and first ~= 13) or first == 127 then
                return "Notes cannot contain control characters."
            end
        elseif first >= 194 and first <= 223 then
            length = 2
        elseif first >= 224 and first <= 239 then
            length = 3
            if first == 224 then secondMin = 160 end
            if first == 237 then secondMax = 159 end
        elseif first >= 240 and first <= 244 then
            length = 4
            if first == 240 then secondMin = 144 end
            if first == 244 then secondMax = 143 end
        else
            return "Notes must contain valid UTF-8 text."
        end
        if length > 1 then
            local second = string.byte(text, index + 1)
            if not second or second < secondMin or second > secondMax then
                return "Notes must contain valid UTF-8 text."
            end
            for offset = 2, length - 1 do
                local byte = string.byte(text, index + offset)
                if not byte or byte < 128 or byte > 191 then
                    return "Notes must contain valid UTF-8 text."
                end
            end
        end
        index, count = index + length, count + 1
        if count > 256 then return "Notes can contain at most 256 characters." end
    end
    return nil
end

local function CopyCharacterNotes(source)
    if source == nil then return {} end
    RequireTable(source, "character notes")
    local copy, count = {}, 0
    for guid, note in pairs(source) do
        count = count + 1
        if count > 500 then error("Ashoholic has too many character notes.") end
        RequireName(guid, "character note GUID")
        RequireObservation(note, "character note")
        local problem = Data.ValidateCharacterNote(note.text)
        if problem then error("Ashoholic received an invalid character note: " .. problem) end
        if not IsNonNegativeInteger(note.revision) or note.revision < 1
            or note.revision >= 9007199254740991 then
            error("Ashoholic received an invalid character note revision.")
        end
        copy[guid] = { text = note.text, revision = note.revision, updatedAt = note.updatedAt }
    end
    return copy
end

local function NewerCharacterNote(incoming, existing)
    if not existing then return true end
    if incoming.updatedAt ~= existing.updatedAt then return incoming.updatedAt > existing.updatedAt end
    if incoming.revision ~= existing.revision then return incoming.revision > existing.revision end
    -- Concurrent edits in the same second converge without inventing a clock.
    return incoming.text > existing.text
end

-- Deletion histories travel only with their owning account. Keep restored
-- revisions too: an old deletion must not erase a character played again.
local function CopyCharacterRevisions(source)
    if source == nil then return {} end
    RequireTable(source, "character revisions")
    local copy, count = {}, 0
    for guid, record in pairs(source) do
        count = count + 1
        if count > 500 then error("Ashoholic has too many character deletion records.") end
        RequireName(guid, "character revision GUID")
        RequireObservation(record, "character revision")
        if not IsNonNegativeInteger(record.revision) or record.revision < 1
            or record.revision >= 9007199254740991 or type(record.deleted) ~= "boolean" then
            error("Ashoholic received an invalid character revision.")
        end
        copy[guid] = { revision = record.revision, deleted = record.deleted, updatedAt = record.updatedAt }
    end
    return copy
end

local function NextCharacterRevision(previous, deleted)
    local revision = previous and previous.revision + 1 or 1
    if revision >= 9007199254740991 then error("Ashoholic character revision limit reached.") end
    local updatedAt = time()
    if previous and updatedAt < previous.updatedAt then
        error("Ashoholic cannot change a character deletion while the clock is behind its last update.")
    end
    return { revision = revision, deleted = deleted, updatedAt = updatedAt }
end

local function CompareCharacterRevisions(left, right)
    if left.updatedAt ~= right.updatedAt then
        return left.updatedAt > right.updatedAt and 1 or -1
    end
    if left.revision ~= right.revision then
        return left.revision > right.revision and 1 or -1
    end
    if left.deleted ~= right.deleted then
        error("Ashoholic received conflicting character revisions.")
    end
    return 0
end

-- A login-time observation can wait for character identity while an import
-- arrives. Do not let that delayed, older observation undo the newer group.
local function HasNewerObservation(existing, snapshot, description)
    if existing == nil then return false end
    RequireObservation(existing, description)
    return existing.updatedAt > snapshot.updatedAt
end

local function CopyFields(source, fields)
    local copy = {}
    for _, field in ipairs(fields) do
        copy[field] = source[field]
    end
    return copy
end

local function CopyTree(value, copies)
    if type(value) ~= "table" then
        return value
    end
    copies = copies or {}
    if copies[value] then
        return copies[value]
    end
    local copy = {}
    copies[value] = copy
    for key, child in pairs(value) do
        copy[key] = CopyTree(child, copies)
    end
    return copy
end

local function CopyOptionalGroup(record, name, fields)
    if record[name] == nil then
        return nil
    end
    return CopyFields(RequireTable(record[name], name), fields)
end

-- Consumers subscribe once and redraw from GetRoster, never from saved tables.
-- Account and character groups share this notification; every live page reads
-- the same display-safe model.
function Data.OnRosterChanged(listener)
    if type(listener) ~= "function" then
        error("Ashoholic roster listeners must be functions.")
    end
    table.insert(rosterListeners, listener)
end

-- These are companion display rules, not character observations. Keep them
-- only for this session so a companion update cannot leave stale saved names
-- or thresholds. Collectors supply them; UI code never calls the companion.
function Data.SetProgressionRules(snapshot)
    RequireTable(snapshot, "progression rules")
    local names = RequireTable(snapshot.tierNames, "Torment tier names")
    if not IsNonNegativeInteger(snapshot.prestigeGate) or snapshot.prestigeGate == 0
        or not IsNonNegativeInteger(snapshot.tormentLadderTop)
        or snapshot.tormentLadderTop < 2 or snapshot.tormentLadderTop > #names then
        error("Ashoholic received invalid Prestige or Torment display rules.")
    end

    local copiedNames = {}
    for tier, name in ipairs(names) do
        if type(name) ~= "string" or name == "" then
            error("Ashoholic received an invalid Torment tier name.")
        end
        copiedNames[tier] = name
    end
    progressionRules = {
        prestigeGate = snapshot.prestigeGate,
        tormentLadderTop = snapshot.tormentLadderTop,
        tierNames = copiedNames,
    }
end

function Data.GetProgressionRules()
    if not progressionRules then
        error("Ashoholic progression rules were requested before collection.")
    end
    local names = {}
    for tier, name in ipairs(progressionRules.tierNames) do
        names[tier] = name
    end
    return {
        prestigeGate = progressionRules.prestigeGate,
        tormentLadderTop = progressionRules.tormentLadderTop,
        tierNames = names,
    }
end

-- The catalogue is display data for this session, not a character snapshot.
-- The collector supplies the companion's raids; the catalogue adds dungeon
-- names without treating them as server encounters.
function Data.SetEncounterCatalog(raids)
    if not Data.EncounterCatalog then
        error("Ashoholic cannot build encounters before Data/Encounters.lua is loaded.")
    end
    encounterCatalog = Data.EncounterCatalog.Build(raids)
end

function Data.GetEncounterCatalog()
    if not encounterCatalog then
        error("Ashoholic encounter catalogue was requested before collection.")
    end
    return CopyTree(encounterCatalog)
end

local function NotifyRosterChanged()
    for _, listener in ipairs(rosterListeners) do
        listener()
    end
end

-- WoW has no account-ID API. Keep a generated ID in SavedVariables so it stays
-- the same on every character of this WoW account. math.random is used only
-- when creating an ID; we deliberately do not reseed WoW's shared random
-- number generator.
local function NewAccountId()
    return string.format(
        "%d-%08x-%08x",
        time(),
        math.random(0, 2147483647),
        math.random(0, 2147483647)
    )
end

-- The alias is just a display name. It can be renamed later in Settings.
local function InitialAccountName()
    local name = GetCVar and GetCVar("accountName")
    if type(name) == "string" then
        name = string.gsub(name, "^%s*(.-)%s*$", "%1")
        if name ~= "" then
            return name
        end
    end

    return "Account 1"
end

-- Call this once when WoW tells us Ashoholic's SavedVariables are loaded.
function Data.Initialize()
    if AshoholicDB == nil then
        AshoholicDB = Schema.NewDatabase()
    end

    database = RequireTable(AshoholicDB, "AshoholicDB")

    -- Older AceDB saves have no Ashoholic schema version. They are handled as
    -- fresh data because the user chose not to import the old layout.
    if database.schemaVersion == nil then
        database.schemaVersion = Schema.VERSION
    else
        Schema.Migrate(database)
    end

    -- Remove the old AceDB layout. The user chose to start fresh, so these
    -- legacy records are intentionally not imported into the new structure.
    for _, key in ipairs(Schema.OLD_ACEDB_KEYS) do
        database[key] = nil
    end

    database.schemaVersion = Schema.VERSION
    if database.accounts == nil then
        database.accounts = {}
    end
    if database.settings == nil then
        database.settings = {}
    end
    RequireTable(database.accounts, "accounts")
    RequireTable(database.settings, "settings")

    if type(database.myAccountId) ~= "string" or database.myAccountId == "" then
        database.myAccountId = NewAccountId()
    end

    local account = database.accounts[database.myAccountId]
    if account == nil then
        account = Schema.NewAccount(InitialAccountName())
        database.accounts[database.myAccountId] = account
    end
    RequireTable(account, "current account")

    if type(account.name) ~= "string" or account.name == "" then
        account.name = InitialAccountName()
    end
    if account.realms == nil then
        account.realms = {}
    end
    RequireTable(account.realms, "current account realms")
end

-- Only the owning account can publish a deletion. Identity is checked again
-- after confirmation because a pooled roster row may have changed meanwhile.
function Data.RemoveCharacter(accountId, realmName, characterName, guid)
    if not database then error("Ashoholic cannot remove a character before initialization.") end
    RequireName(accountId, "account ID")
    RequireName(realmName, "realm name")
    RequireName(characterName, "character name")
    RequireName(guid, "character GUID")
    if accountId ~= database.myAccountId then
        error("Ashoholic can only remove characters on the current account.")
    end
    if not currentCharacter then error("Ashoholic cannot remove a character before login.") end
    if currentCharacter.guid == guid then error("Ashoholic cannot remove the currently played character.") end
    local account = RequireTable(database.accounts[accountId], "current account")
    local realm = RequireTable(account.realms[realmName], "character realm")
    local character = RequireTable(realm[characterName], "character to remove")
    local basics = RequireTable(character.basics, "character basics")
    if basics.guid ~= guid then error("Ashoholic cannot remove a character whose identity changed.") end

    local revisions = CopyCharacterRevisions(account.characterRevisions)
    revisions[guid] = NextCharacterRevision(revisions[guid], true)
    revisions = CopyCharacterRevisions(revisions)
    account.characterRevisions = revisions
    realm[characterName] = nil
    NotifyRosterChanged()
end

-- Notes are edited only on the owning account and survive character removal.
function Data.SaveCharacterNote(accountId, realmName, characterName, guid, text)
    if not database then error("Ashoholic cannot save a note before initialization.") end
    RequireName(accountId, "account ID")
    RequireName(realmName, "realm name")
    RequireName(characterName, "character name")
    RequireName(guid, "character GUID")
    if accountId ~= database.myAccountId then
        error("Ashoholic can only edit notes on the current account.")
    end
    local problem = Data.ValidateCharacterNote(text)
    if problem then error(problem) end
    local account = RequireTable(database.accounts[accountId], "current account")
    local realm = RequireTable(account.realms[realmName], "character realm")
    local character = RequireTable(realm[characterName], "character for note")
    local basics = RequireTable(character.basics, "character basics")
    if basics.guid ~= guid then error("Ashoholic cannot edit a note whose character identity changed.") end
    local notes = CopyCharacterNotes(account.characterNotes)
    local previous = notes[guid]
    if (previous and previous.text == text) or (not previous and text == "") then return end
    local updatedAt = time()
    if previous and updatedAt < previous.updatedAt then
        error("Ashoholic cannot edit a note while the clock is behind its last update.")
    end
    local revision = previous and previous.revision + 1 or 1
    if revision >= 9007199254740991 then error("Ashoholic character note revision limit reached.") end
    notes[guid] = { text = text, updatedAt = updatedAt, revision = revision }
    account.characterNotes = CopyCharacterNotes(notes)
    NotifyRosterChanged()
end

-- Save the basic facts about one character. The collector does not get the
-- SavedVariables table itself; it passes a snapshot through this function.
function Data.SaveCharacterBasics(realmName, characterName, snapshot)
    if not database then
        error("Ashoholic data was saved before Data.Initialize().")
    end
    if type(realmName) ~= "string" or realmName == "" then
        error("Ashoholic cannot save character basics without a realm name.")
    end
    if type(characterName) ~= "string" or characterName == "" then
        error("Ashoholic cannot save character basics without a character name.")
    end
    if type(snapshot) ~= "table" then
        error("Ashoholic character basics must be supplied as a table.")
    end

    local account = database.accounts[database.myAccountId]
    local revisions = CopyCharacterRevisions(account.characterRevisions)
    local revision = revisions[snapshot.guid]
    if revision and revision.deleted then
        if not currentCharacter or currentCharacter.realm ~= realmName or currentCharacter.name ~= characterName
            or currentCharacter.guid ~= snapshot.guid then
            error("Ashoholic cannot restore a removed character without logging in to it.")
        end
        revisions[snapshot.guid] = NextCharacterRevision(revision, false)
    end
    local realm = account.realms[realmName]
    if realm == nil then
        realm = {}
        account.realms[realmName] = realm
    end
    RequireTable(realm, "character records for realm " .. realmName)

    local character = realm[characterName]
    if character == nil then
        character = Schema.NewCharacter()
        realm[characterName] = character
    end
    RequireTable(character, "character " .. characterName)

    local oldBasics = character.basics
    if oldBasics ~= nil then
        RequireTable(oldBasics, "basics for " .. characterName)
    end

    -- A name can be reused after a character is deleted. A different GUID
    -- means this is a new character, so do not attach the old character's
    -- later data groups to it.
    if (revision and revision.deleted) or (oldBasics and oldBasics.guid and snapshot.guid
        and oldBasics.guid ~= snapshot.guid) then
        character = Schema.NewCharacter()
        realm[characterName] = character
    end

    -- Copy only fields defined by the basics contract. This prevents a caller
    -- from accidentally saving temporary or unrelated values.
    character.basics = {
        guid      = snapshot.guid,
        class     = snapshot.class,
        level     = snapshot.level,
        gold      = snapshot.gold,
        location  = snapshot.location,
        updatedAt = time(),
    }

    if revision and revision.deleted then account.characterRevisions = revisions end
    NotifyRosterChanged()
    return character.basics
end

-- Every character-specific collector must attach its data to matching basics,
-- including the GUID check for a deleted/recreated character with the same name.
local function RequireCharacter(realmName, characterName, guid, description)
    if not database then
        error("Ashoholic " .. description .. " was saved before Data.Initialize().")
    end
    if type(realmName) ~= "string" or realmName == ""
        or type(characterName) ~= "string" or characterName == ""
        or type(guid) ~= "string" or guid == "" then
        error("Ashoholic cannot save " .. description .. " without a complete character identity.")
    end

    local account = database.accounts[database.myAccountId]
    local realm = account.realms[realmName]
    local character = realm and realm[characterName]
    if not character or not character.basics or character.basics.guid ~= guid then
        error("Ashoholic must collect matching character basics before saving " .. description .. ".")
    end
    return character
end

-- Local observations replace the run's balances even when they decrease or
-- reach zero. Do not add them to the banked account currencies or to older runs.
function Data.SaveCharacterRun(realmName, characterName, guid, snapshot)
    local character = RequireCharacter(realmName, characterName, guid, "run data")
    RequireObservation(snapshot, "run data")
    if not IsNonNegativeInteger(snapshot.soulAsh)
        or not IsNonNegativeInteger(snapshot.soulShards) then
        error("Ashoholic run data needs non-negative currency counts.")
    end
    if HasNewerObservation(character.run, snapshot, "run data") then return end

    character.run = {
        soulAsh = snapshot.soulAsh,
        soulShards = snapshot.soulShards,
        updatedAt = snapshot.updatedAt,
    }
    NotifyRosterChanged()
end

function Data.SaveAccountPrestige(snapshot)
    if not database then
        error("Ashoholic Prestige data was saved before Data.Initialize().")
    end
    RequireObservation(snapshot, "Prestige data")
    if not IsNonNegativeInteger(snapshot.count)
        or not IsNonNegativeInteger(snapshot.gateProgress) then
        error("Ashoholic Prestige data needs a count and gate progress.")
    end
    local bothUnknown = snapshot.pendingShards == nil and snapshot.pendingEssence == nil
    local bothKnown = IsNonNegativeInteger(snapshot.pendingShards)
        and IsNonNegativeInteger(snapshot.pendingEssence)
    if not bothUnknown and not bothKnown then
        error("Ashoholic received an incomplete Prestige reward.")
    end

    local account = RequireTable(database.accounts[database.myAccountId], "current account")
    if HasNewerObservation(account.prestige, snapshot, "Prestige data") then return end
    account.prestige = CopyFields(snapshot, PRESTIGE_FIELDS)
    NotifyRosterChanged()
end

function Data.SaveCharacterContracts(realmName, characterName, guid, snapshot)
    local character = RequireCharacter(realmName, characterName, guid, "contract data")
    RequireObservation(snapshot, "contract data")
    if not IsNonNegativeNumber(snapshot.offeringBonusPct)
        or not IsNonNegativeInteger(snapshot.offeringsUsed)
        or not IsNonNegativeInteger(snapshot.offeringsMax)
        or not IsNonNegativeInteger(snapshot.anchorState) or snapshot.anchorState > 2
        or type(snapshot.anchorPlace) ~= "string" then
        error("Ashoholic received invalid offerings or Soul Anchor data.")
    end
    if HasNewerObservation(character.contracts, snapshot, "contract data") then return end

    character.contracts = CopyFields(snapshot, CONTRACT_FIELDS)
    NotifyRosterChanged()
end

function Data.SaveCharacterEchoBuild(realmName, characterName, guid, snapshot)
    local character = RequireCharacter(realmName, characterName, guid, "Echo build")
    RequireObservation(snapshot, "Echo build")
    if type(snapshot.enabled) ~= "boolean" then
        error("Ashoholic Echo build availability must be known.")
    end
    if snapshot.enabled then
        if not IsNonNegativeInteger(snapshot.slot) or snapshot.slot == 0
            or type(snapshot.name) ~= "string" then
            error("Ashoholic received an invalid active Echo loadout.")
        end
    elseif snapshot.slot ~= nil or snapshot.name ~= nil then
        error("Ashoholic cannot save an active slot when Echo loadouts are unavailable.")
    end
    if HasNewerObservation(character.echoBuild, snapshot, "Echo build") then return end

    character.echoBuild = CopyFields(snapshot, ECHO_BUILD_FIELDS)
    NotifyRosterChanged()
end

function Data.SaveCharacterTorment(realmName, characterName, guid, snapshot)
    local character = RequireCharacter(realmName, characterName, guid, "Torment data")
    RequireObservation(snapshot, "Torment data")
    if not progressionRules then
        error("Ashoholic needs Torment display rules before saving tiers.")
    end
    local tierCount = #progressionRules.tierNames
    if not IsNonNegativeInteger(snapshot.currentTier)
        or snapshot.currentTier < 1 or snapshot.currentTier > tierCount then
        error("Ashoholic received an invalid selected Torment tier.")
    end

    local unlocked = RequireTable(snapshot.unlockedTiers, "Torment unlocks")
    local copiedUnlocks = {}
    for tier, value in pairs(unlocked) do
        if not IsNonNegativeInteger(tier) or tier < 1 or tier > tierCount or value ~= true then
            error("Ashoholic received invalid Torment unlocks.")
        end
        copiedUnlocks[tier] = true
    end
    if not copiedUnlocks[1] then
        error("Ashoholic Torment data must include Normal access.")
    end
    if HasNewerObservation(character.torment, snapshot, "Torment data") then return end

    character.torment = {
        currentTier = snapshot.currentTier,
        updatedAt = snapshot.updatedAt,
    }
    -- Access is shared. Unlock evidence is permanent; observing another
    -- character's smaller achievement set must not relock an account's tier.
    local account = database.accounts[database.myAccountId]
    local access = account.torment or { unlockedTiers = {}, updatedAt = snapshot.updatedAt }
    for tier in pairs(copiedUnlocks) do access.unlockedTiers[tier] = true end
    access.updatedAt = math.max(access.updatedAt, snapshot.updatedAt)
    account.torment = access
    NotifyRosterChanged()
end

local function CopyRaidLocks(lockedUntil)
    RequireTable(lockedUntil, "raid loot locks")
    local copy = {}
    for bossId, endsAt in pairs(lockedUntil) do
        if not IsNonNegativeInteger(bossId) or bossId == 0
            or not IsNonNegativeInteger(endsAt) or endsAt == 0 then
            error("Ashoholic received an invalid raid loot lock.")
        end
        copy[bossId] = endsAt
    end
    return copy
end

-- A complete reply replaces the old group, including an empty reply. A missing
-- group is different: no server observation has been received yet.
function Data.SaveCharacterRaids(realmName, characterName, guid, snapshot)
    local character = RequireCharacter(realmName, characterName, guid, "raid data")
    RequireObservation(snapshot, "raid data")
    local lockedUntil = CopyRaidLocks(snapshot.lockedUntil)
    if HasNewerObservation(character.raids, snapshot, "raid data") then return end
    character.raids = {
        lockedUntil = lockedUntil,
        updatedAt = snapshot.updatedAt,
    }
    NotifyRosterChanged()
end

local REWARD_FIELDS = { "ash", "shards", "copper", "artisan", "orbs" }
local TRIAL_FIELDS = { "best", "rank", "total", "season", "seasonName", "teamSize", "updatedAt" }
-- Limits of the Call Board's weekly reward rail (see Data/Schema.lua).
local RAIL_MAX_STEPS = 10
local RAIL_MAX_ITEMS = 4
local RAIL_NAME_BYTES = 64

local function IsPositiveInteger(value)
    return IsNonNegativeInteger(value) and value > 0
end

-- Counts every key of a table. A list whose key count differs from its
-- length (#) has holes or extra keys and is rejected.
local function CountKeys(value)
    local count = 0
    for _ in pairs(value) do
        count = count + 1
    end
    return count
end

-- The rail is an ordered list: 1 to 10 steps whose counts never go down,
-- each with 1 to 4 reward items. An item name is optional (nil when the game
-- did not know it when the board was observed).
local function CopyRail(rail)
    RequireTable(rail, "Call Board reward rail")
    local stepCount = #rail
    if stepCount < 1 or stepCount > RAIL_MAX_STEPS or CountKeys(rail) ~= stepCount then
        error("Ashoholic received an invalid Call Board reward rail.")
    end
    local copy, previousCount = {}, 0
    for stepIndex = 1, stepCount do
        local step = rail[stepIndex]
        if type(step) ~= "table" or not IsPositiveInteger(step.count)
            or step.count < previousCount or type(step.items) ~= "table" then
            error("Ashoholic received an invalid Call Board reward step.")
        end
        local itemCount = #step.items
        if itemCount < 1 or itemCount > RAIL_MAX_ITEMS or CountKeys(step.items) ~= itemCount then
            error("Ashoholic received an invalid Call Board reward step.")
        end
        local items = {}
        for itemIndex = 1, itemCount do
            local item = step.items[itemIndex]
            if type(item) ~= "table" or not IsPositiveInteger(item.id)
                or (item.name ~= nil and (type(item.name) ~= "string"
                    or item.name == "" or #item.name > RAIL_NAME_BYTES)) then
                error("Ashoholic received an invalid Call Board reward item.")
            end
            items[itemIndex] = { id = item.id, name = item.name }
        end
        copy[stepIndex] = { count = step.count, items = items }
        previousCount = step.count
    end
    return copy
end

local function CopyActivities(snapshot)
    RequireObservation(snapshot, "activities")
    if not IsNonNegativeInteger(snapshot.cacheProgress)
        or not IsNonNegativeInteger(snapshot.cacheRequired) or snapshot.cacheRequired == 0
        or not IsNonNegativeInteger(snapshot.cachesOpened)
        or (snapshot.equippedItemLevel ~= nil
            and (not IsNonNegativeInteger(snapshot.equippedItemLevel) or snapshot.equippedItemLevel == 0))
        or not IsNonNegativeInteger(snapshot.dailyResetAt) or snapshot.dailyResetAt == 0
        or not IsNonNegativeInteger(snapshot.weeklyResetAt) or snapshot.weeklyResetAt == 0 then
        error("Ashoholic received invalid Call Board progress or reset times.")
    end
    -- Optional: contracts claimed this board week (0 is a real count).
    if snapshot.weeklyClaims ~= nil and not IsNonNegativeInteger(snapshot.weeklyClaims) then
        error("Ashoholic received an invalid Call Board weekly claim count.")
    end
    local quests = RequireTable(snapshot.quests, "Call Board activities")
    local copy = {
        cacheProgress = snapshot.cacheProgress,
        cacheRequired = snapshot.cacheRequired,
        cachesOpened = snapshot.cachesOpened,
        equippedItemLevel = snapshot.equippedItemLevel,
        dailyResetAt = snapshot.dailyResetAt,
        weeklyResetAt = snapshot.weeklyResetAt,
        weeklyClaims = snapshot.weeklyClaims,
        quests = {},
        updatedAt = snapshot.updatedAt,
    }
    -- Older snapshots have no rail; it stays nil (unknown).
    if snapshot.rail ~= nil then
        copy.rail = CopyRail(snapshot.rail)
    end
    for questId, quest in pairs(quests) do
        if not IsNonNegativeInteger(questId) or questId == 0 or type(quest) ~= "table"
            or type(quest.title) ~= "string" or quest.title == ""
            or (quest.cadence ~= "daily" and quest.cadence ~= "weekly" and quest.cadence ~= "once")
            or not IsNonNegativeInteger(quest.done) or not IsNonNegativeInteger(quest.max)
            or not IsNonNegativeInteger(quest.state) or quest.state > 3
            or type(quest.accountWide) ~= "boolean"
            -- Optional: the Call Board category ID and the claim price in
            -- copper. Both are absent (nil) rather than 0 when not reported.
            or (quest.category ~= nil and not IsPositiveInteger(quest.category))
            or (quest.cost ~= nil and not IsPositiveInteger(quest.cost)) then
            error("Ashoholic received an invalid Call Board activity.")
        end
        local rewards
        if quest.rewards ~= nil then
            RequireTable(quest.rewards, "activity rewards")
            rewards = {}
            for _, field in ipairs(REWARD_FIELDS) do
                local value = quest.rewards[field]
                if value ~= nil and not IsNonNegativeInteger(value) then
                    error("Ashoholic received an invalid Call Board reward.")
                end
                rewards[field] = value
            end
        end
        copy.quests[questId] = {
            title = quest.title, cadence = quest.cadence, done = quest.done,
            max = quest.max, state = quest.state, accountWide = quest.accountWide,
            category = quest.category, cost = quest.cost,
            rewards = rewards,
        }
    end
    return copy
end

local function CopyTrial(snapshot, group)
    RequireObservation(snapshot, "Trial " .. group)
    if not IsNonNegativeInteger(snapshot.best)
        or (snapshot.rank ~= nil and not IsNonNegativeInteger(snapshot.rank))
        or (snapshot.total ~= nil and not IsNonNegativeInteger(snapshot.total))
        or (snapshot.season ~= nil and not IsNonNegativeInteger(snapshot.season))
        or (snapshot.seasonName ~= nil and type(snapshot.seasonName) ~= "string")
        or (snapshot.teamSize ~= nil and (group ~= "crusader"
            or not IsNonNegativeInteger(snapshot.teamSize)
            or snapshot.teamSize < 1 or snapshot.teamSize > 5)) then
        error("Ashoholic received an invalid Trial record.")
    end
    return CopyFields(snapshot, TRIAL_FIELDS)
end

function Data.SaveCharacterActivities(realmName, characterName, guid, snapshot)
    local character = RequireCharacter(realmName, characterName, guid, "activities")
    local copy = CopyActivities(snapshot)
    if HasNewerObservation(character.activities, copy, "activities") then return end
    character.activities = copy
    NotifyRosterChanged()
end

function Data.SaveCharacterTrial(realmName, characterName, guid, group, snapshot)
    if group ~= "champion" and group ~= "crusader" then
        error("Ashoholic received an unknown Trial group.")
    end
    local character = RequireCharacter(realmName, characterName, guid, "Trials")
    local copy = CopyTrial(snapshot, group)
    if character.trials == nil then character.trials = {} end
    RequireTable(character.trials, "Trials")
    if HasNewerObservation(character.trials[group], copy, "Trial " .. group) then return end
    character.trials[group] = copy
    NotifyRosterChanged()
end

-- Account currencies are shared by every character on this WoW account, so
-- they need no character identity. A new server update replaces the whole
-- group, including decreases after spending. Run currencies are never added
-- here. Warband bank gold has its own group (Data.SaveAccountWarband below).
function Data.SaveAccountCurrencies(snapshot)
    if not database then
        error("Ashoholic account currencies were saved before Data.Initialize().")
    end
    RequireTable(snapshot, "account currency snapshot")
    if not IsNonNegativeInteger(snapshot.ashSpendable)
        or not IsNonNegativeInteger(snapshot.ashBanked)
        or not IsNonNegativeInteger(snapshot.updatedAt) or snapshot.updatedAt == 0 then
        error("Ashoholic account currencies need Soul Ash balances and an observation time.")
    end

    -- The other currencies arrive as spendable/banked pairs. Both values must
    -- be known, or both stay unknown (nil); half of a pair is rejected.
    for _, currency in ipairs(POOL_CURRENCIES) do
        local spendable = snapshot[currency .. "Spendable"]
        local banked = snapshot[currency .. "Banked"]
        local bothUnknown = spendable == nil and banked == nil
        local bothKnown = IsNonNegativeInteger(spendable) and IsNonNegativeInteger(banked)
        if not bothUnknown and not bothKnown then
            error("Ashoholic received an incomplete " .. currency .. " balance.")
        end
    end

    local account = RequireTable(database.accounts[database.myAccountId], "current account")
    if HasNewerObservation(account.currencies, snapshot, "account currencies") then return end
    account.currencies = {
        ashSpendable = snapshot.ashSpendable,
        ashBanked = snapshot.ashBanked,
        shardSpendable = snapshot.shardSpendable,
        shardBanked = snapshot.shardBanked,
        essenceSpendable = snapshot.essenceSpendable,
        essenceBanked = snapshot.essenceBanked,
        artisanSpendable = snapshot.artisanSpendable,
        artisanBanked = snapshot.artisanBanked,
        updatedAt = snapshot.updatedAt,
    }
    NotifyRosterChanged()
end

-- Copy an account's saved currencies for the UI, or return nil when they have
-- not been received yet.
local function CopyAccountCurrencies(account, accountId)
    local currencies = account.currencies
    if currencies == nil then
        return nil
    end
    RequireTable(currencies, "currencies for account " .. tostring(accountId))

    return {
        ashSpendable = currencies.ashSpendable,
        ashBanked = currencies.ashBanked,
        shardSpendable = currencies.shardSpendable,
        shardBanked = currencies.shardBanked,
        essenceSpendable = currencies.essenceSpendable,
        essenceBanked = currencies.essenceBanked,
        artisanSpendable = currencies.artisanSpendable,
        artisanBanked = currencies.artisanBanked,
        updatedAt = currencies.updatedAt,
    }
end

-- Lua numbers count whole copper exactly only below 2^53.
local LARGEST_EXACT_COPPER = 2 ^ 53

-- Validate and copy a Warband bank group: { gold, unlocked, updatedAt }.
-- unlocked is optional (nil when the bank packet had no "open" byte).
-- Used for saving, sync and the roster, so all three accept the same shape.
local function CopyWarband(snapshot, description)
    RequireObservation(snapshot, description)
    if not IsNonNegativeInteger(snapshot.gold) or snapshot.gold >= LARGEST_EXACT_COPPER
        or (snapshot.unlocked ~= nil and type(snapshot.unlocked) ~= "boolean") then
        error("Ashoholic received invalid Warband bank gold.")
    end
    return { gold = snapshot.gold, unlocked = snapshot.unlocked, updatedAt = snapshot.updatedAt }
end

-- The Warband bank and its gold are shared by every character on this WoW
-- account, so no character identity is needed. The companion's bank sends a
-- packet for every item moved, each repeating the gold. An unchanged balance
-- only confirms the saved one: its observation time moves forward, but the
-- roster listeners are not called, so the UI is not redrawn for every move.
function Data.SaveAccountWarband(snapshot)
    if not database then
        error("Ashoholic Warband bank gold was saved before Data.Initialize().")
    end
    local copy = CopyWarband(snapshot, "Warband bank gold")
    local account = RequireTable(database.accounts[database.myAccountId], "current account")
    local existing = account.warband
    if HasNewerObservation(existing, copy, "Warband bank gold") then return end
    if existing ~= nil and existing.gold == copy.gold and existing.unlocked == copy.unlocked then
        existing.updatedAt = copy.updatedAt
        return
    end
    account.warband = copy
    NotifyRosterChanged()
end

-- Copy an account's Warband bank gold for the UI, or return nil when no bank
-- packet has been observed for that account yet (unknown, never 0 copper).
local function CopyAccountWarband(account, accountId)
    if account.warband == nil then
        return nil
    end
    return CopyWarband(account.warband, "Warband bank gold for account " .. tostring(accountId))
end

local function CopyTorment(character, account)
    local selected = character.torment
    local access
    if account then access = account.torment else access = character.torment end
    if not selected and not access then
        return nil
    end
    local unlocked = access and RequireTable(access.unlockedTiers, "Torment unlocks") or {}
    local copy = {
        currentTier = selected and selected.currentTier,
        updatedAt = selected and selected.updatedAt,
        accessUpdatedAt = access and access.updatedAt,
        accessKnown = access ~= nil,
        unlockedTiers = {},
    }
    for tier in pairs(unlocked) do
        copy.unlockedTiers[tier] = true
        if not copy.highestUnlocked or tier > copy.highestUnlocked then
            copy.highestUnlocked = tier
        end
    end
    return copy
end

local function CopyRaids(character)
    if character.raids == nil then
        return nil
    end
    local raids = RequireTable(character.raids, "raid data")
    RequireObservation(raids, "raid data")
    return {
        lockedUntil = CopyRaidLocks(raids.lockedUntil),
        updatedAt = raids.updatedAt,
    }
end

local function CopyCharacterTrials(character)
    if character.trials == nil then return nil end
    local source = RequireTable(character.trials, "Trials")
    local copy = {}
    for _, group in ipairs(Schema.TRIAL_GROUPS) do
        if source[group] ~= nil then
            copy[group] = CopyTrial(source[group], group)
        end
    end
    return copy
end

-- Synchronization accepts only the contract's fields. Validate the entire
-- incoming account before changing anything, then merge each group by its own
-- observation time. No settings or other accounts are exported.
local BASIC_FIELDS = { "guid", "class", "level", "gold", "location", "updatedAt" }
local CURRENCY_FIELDS = {
    "ashSpendable", "ashBanked", "shardSpendable", "shardBanked",
    "essenceSpendable", "essenceBanked", "artisanSpendable", "artisanBanked", "updatedAt",
}

local function CopySyncAccountGroup(group, snapshot)
    RequireObservation(snapshot, group)
    if group == "currencies" then
        if not IsNonNegativeInteger(snapshot.ashSpendable) or not IsNonNegativeInteger(snapshot.ashBanked) then
            error("Ashoholic received invalid shared Soul Ash balances.")
        end
        for _, currency in ipairs(POOL_CURRENCIES) do
            local spendable, banked = snapshot[currency .. "Spendable"], snapshot[currency .. "Banked"]
            if not ((spendable == nil and banked == nil)
                or (IsNonNegativeInteger(spendable) and IsNonNegativeInteger(banked))) then
                error("Ashoholic received an incomplete shared currency balance.")
            end
        end
        return CopyFields(snapshot, CURRENCY_FIELDS)
    elseif group == "prestige" then
        if not IsNonNegativeInteger(snapshot.count) or not IsNonNegativeInteger(snapshot.gateProgress)
            or not ((snapshot.pendingShards == nil and snapshot.pendingEssence == nil)
                or (IsNonNegativeInteger(snapshot.pendingShards) and IsNonNegativeInteger(snapshot.pendingEssence))) then
            error("Ashoholic received invalid shared Prestige data.")
        end
        return CopyFields(snapshot, PRESTIGE_FIELDS)
    elseif group == "torment" then
        local copy = { unlockedTiers = {}, updatedAt = snapshot.updatedAt }
        for tier, unlocked in pairs(RequireTable(snapshot.unlockedTiers, "shared Torment access")) do
            if not IsNonNegativeInteger(tier) or tier == 0 or unlocked ~= true then
                error("Ashoholic received invalid shared Torment access.")
            end
            copy.unlockedTiers[tier] = true
        end
        if not copy.unlockedTiers[1] then error("Ashoholic shared Torment access is missing Normal.") end
        return copy
    elseif group == "warband" then
        return CopyWarband(snapshot, "shared Warband bank gold")
    end
    error("Ashoholic cannot share unknown account group " .. tostring(group) .. ".")
end

local function CopySyncCharacterGroup(group, snapshot)
    RequireObservation(snapshot, group)
    if group == "basics" then
        RequireName(snapshot.guid, "character GUID")
        if snapshot.identityOnly == true then
            for key in pairs(snapshot) do
                if key ~= "guid" and key ~= "updatedAt" and key ~= "identityOnly" then
                    error("Ashoholic received details in an identity-only character.")
                end
            end
            return { guid = snapshot.guid, updatedAt = snapshot.updatedAt, identityOnly = true }
        elseif snapshot.identityOnly ~= nil then
            error("Ashoholic received an invalid character identity marker.")
        end
        RequireName(snapshot.class, "character class")
        if not IsNonNegativeInteger(snapshot.level) or snapshot.level == 0
            or not IsNonNegativeInteger(snapshot.gold) or type(snapshot.location) ~= "string" then
            error("Ashoholic received invalid shared character basics.")
        end
        return CopyFields(snapshot, BASIC_FIELDS)
    elseif group == "run" then
        if not IsNonNegativeInteger(snapshot.soulAsh) or not IsNonNegativeInteger(snapshot.soulShards) then
            error("Ashoholic received invalid shared run data.")
        end
        return CopyFields(snapshot, { "soulAsh", "soulShards", "updatedAt" })
    elseif group == "contracts" then
        if not IsNonNegativeNumber(snapshot.offeringBonusPct)
            or not IsNonNegativeInteger(snapshot.offeringsUsed) or not IsNonNegativeInteger(snapshot.offeringsMax)
            or not IsNonNegativeInteger(snapshot.anchorState) or snapshot.anchorState > 2
            or type(snapshot.anchorPlace) ~= "string" then
            error("Ashoholic received invalid shared contracts.")
        end
        return CopyFields(snapshot, CONTRACT_FIELDS)
    elseif group == "echoBuild" then
        if type(snapshot.enabled) ~= "boolean"
            or (snapshot.enabled and (not IsNonNegativeInteger(snapshot.slot) or snapshot.slot == 0
                or type(snapshot.name) ~= "string"))
            or (not snapshot.enabled and (snapshot.slot ~= nil or snapshot.name ~= nil)) then
            error("Ashoholic received an invalid shared Echo build.")
        end
        return CopyFields(snapshot, ECHO_BUILD_FIELDS)
    elseif group == "torment" then
        if not IsNonNegativeInteger(snapshot.currentTier) or snapshot.currentTier == 0 then
            error("Ashoholic received an invalid shared Torment selection.")
        end
        return { currentTier = snapshot.currentTier, updatedAt = snapshot.updatedAt }
    elseif group == "raids" then
        return { lockedUntil = CopyRaidLocks(snapshot.lockedUntil), updatedAt = snapshot.updatedAt }
    elseif group == "activities" then
        return CopyActivities(snapshot)
    end
    error("Ashoholic cannot share unknown character group " .. tostring(group) .. ".")
end

local function CopySyncAccount(account)
    RequireTable(account, "shared account")
    RequireName(account.name, "account name")
    local copy = { name = account.name, realms = {} }
    copy.characterRevisions = CopyCharacterRevisions(account.characterRevisions)
    copy.characterNotes = CopyCharacterNotes(account.characterNotes)
    for _, group in ipairs(Schema.ACCOUNT_GROUPS) do
        if account[group] ~= nil then copy[group] = CopySyncAccountGroup(group, account[group]) end
    end
    local realms = RequireTable(account.realms, "shared realms")
    local characterCount = 0
    for realmName, realm in pairs(realms) do
        RequireName(realmName, "realm name")
        RequireTable(realm, "shared realm")
        copy.realms[realmName] = {}
        for name, character in pairs(realm) do
            RequireName(name, "character name")
            RequireTable(character, "shared character")
            characterCount = characterCount + 1
            if characterCount > 500 then error("Ashoholic shared account contains too many characters.") end
            local characterCopy = {}
            for _, group in ipairs(Schema.CHARACTER_GROUPS) do
                if character[group] ~= nil then
                    characterCopy[group] = CopySyncCharacterGroup(group, character[group])
                end
            end
            if not characterCopy.basics then
                error("Ashoholic cannot share a character without its identity.")
            end
            local revision = copy.characterRevisions[characterCopy.basics.guid]
            if revision and revision.deleted then
                error("Ashoholic cannot share a removed character in the same snapshot.")
            end
            characterCopy.trials = CopyCharacterTrials(character)
            copy.realms[realmName][name] = characterCopy
        end
    end
    return copy
end

-- Aliases are a separate, bounded set so a rename of any known account can
-- travel without exporting that account's character data or its login name.
local function CopySharedAccountNames(source)
    if source == nil then return {} end
    RequireTable(source, "shared account names")
    local copy, count = {}, 0
    for accountId, record in pairs(source) do
        count = count + 1
        if count > 500 then error("Ashoholic received too many shared account names.") end
        RequireName(accountId, "shared account ID")
        RequireTable(record, "shared account name")
        RequireName(record.origin, "account name origin")
        if not IsNonNegativeInteger(record.updatedAt) or record.updatedAt == 0 then
            error("Ashoholic received an invalid account name time.")
        end
        if not IsNonNegativeInteger(record.revision) or record.revision == 0 then
            error("Ashoholic received an invalid account name revision.")
        end
        if record.reset == true then
            if record.name ~= nil then error("Ashoholic received an invalid account name reset.") end
        elseif record.reset ~= nil then
            error("Ashoholic received an invalid account name reset.")
        else
            RequireName(record.name, "shared account name")
            if #record.name > 32 or string.find(record.name, "[%c|]")
                or record.name ~= string.match(record.name, "^%s*(.-)%s*$") then
                error("Ashoholic received an invalid shared account name.")
            end
        end
        copy[accountId] = {
            name = record.name, reset = record.reset,
            updatedAt = record.updatedAt, revision = record.revision, origin = record.origin,
        }
    end
    return copy
end

local function NewerAccountName(incoming, existing)
    if not existing then return true end
    if incoming.updatedAt ~= existing.updatedAt then
        return incoming.updatedAt > existing.updatedAt
    end
    if incoming.revision ~= existing.revision then
        return incoming.revision > existing.revision
    end
    -- Simultaneous edits by different accounts converge on the same winner.
    if incoming.origin == existing.origin
        and (incoming.name ~= existing.name or incoming.reset ~= existing.reset) then
        error("Ashoholic received conflicting account name revisions.")
    end
    return incoming.origin > existing.origin
end

local function DefaultAccountName(accountId)
    if accountId == database.myAccountId then return InitialAccountName() end
    return "Synced account " .. string.sub(accountId, -8)
end

function Data.GetLocalAccountId()
    if not database then error("Ashoholic account identity requested before initialization.") end
    return database.myAccountId
end

function Data.GetSharedAccountNames()
    if not database then error("Ashoholic account names requested before initialization.") end
    return CopySharedAccountNames(database.sharedAccountNames)
end

local function FilterSyncAccount(account, selection)
    local accountGroups, characterGroups, selected = {}, {}, {}
    for index, category in ipairs(Schema.SYNC_CATEGORIES) do
        if string.sub(selection, index, index) == "1" then
            selected[category.key] = true
            for _, group in ipairs(category.accountGroups or {}) do accountGroups[group] = true end
            for _, group in ipairs(category.characterGroups or {}) do characterGroups[group] = true end
        end
    end
    for _, group in ipairs(Schema.ACCOUNT_GROUPS) do
        if not accountGroups[group] then account[group] = nil end
    end
    if not selected.notes then account.characterNotes = {} end
    if not next(characterGroups) and not selected.trials and not selected.notes then
        account.realms, account.characterRevisions = {}, {}
    else
        for _, realm in pairs(account.realms) do
            for _, character in pairs(realm) do
                for _, group in ipairs(Schema.CHARACTER_GROUPS) do
                    if group == "basics" and not characterGroups.basics then
                        local basics = character.basics
                        character.basics = { guid = basics.guid, updatedAt = basics.updatedAt, identityOnly = true }
                    elseif not characterGroups[group] then
                        character[group] = nil
                    end
                end
                if not selected.trials then character.trials = nil end
            end
        end
    end
    return selected.names
end

function Data.ExportCurrentAccount(selection)
    if not database then error("Ashoholic cannot export before Data.Initialize().") end
    Schema.ValidateSyncSelection(selection)
    local account = CopySyncAccount(database.accounts[database.myAccountId])
    -- The initial local alias can come from WoW's login account name. Never
    -- transmit it; the receiving installation can assign its own alias.
    account.name = "Synced account " .. string.sub(database.myAccountId, -8)
    local includeNames = selection == nil or FilterSyncAccount(account, selection)
    return {
        schemaVersion = Schema.VERSION,
        accountId = database.myAccountId,
        account = account,
        accountNames = includeNames and CopySharedAccountNames(database.sharedAccountNames) or {},
        selection = selection,
    }
end

local function MergeGroup(destination, source, group)
    local incoming = source[group]
    if group == "basics" and incoming and destination.basics then
        -- An identity timestamp must not claim that excluded gold, location
        -- or last seen was refreshed. Full details can fill an identity stub.
        if incoming.identityOnly then return false end
        if destination.basics.identityOnly then
            destination.basics = incoming
            return true
        end
    end
    if incoming and (not destination[group] or incoming.updatedAt > destination[group].updatedAt) then
        destination[group] = incoming
        return true
    end
    return false
end

local function AccountSyncTimes(create)
    local syncTimes = database.settings.accountSync
    if syncTimes == nil and create then
        syncTimes = {}
        database.settings.accountSync = syncTimes
    end
    if syncTimes ~= nil then
        RequireTable(syncTimes, "account sync times")
    end
    return syncTimes
end

local function AccountSyncTime(accountId)
    local syncTimes = AccountSyncTimes(false)
    local timestamp = syncTimes and syncTimes[accountId]
    if timestamp ~= nil and (not IsNonNegativeInteger(timestamp) or timestamp == 0) then
        error("Ashoholic has an invalid sync time for account " .. tostring(accountId) .. ".")
    end
    return timestamp
end

function Data.ImportAccount(packet)
    if not database then error("Ashoholic cannot import before Data.Initialize().") end
    RequireTable(packet, "shared account packet")
    Schema.ValidateSyncSelection(packet.selection)
    if packet.selection and packet.schemaVersion ~= Schema.VERSION then
        error("Ashoholic Custom sync requires matching data schema versions.")
    end
    -- Packets before version 9 have no shared alias revisions. Never infer
    -- one from their account name: it may be a login name or local-only alias.
    if packet.schemaVersion == 5 or packet.schemaVersion == 6
        or packet.schemaVersion == 7 or packet.schemaVersion == 8
        or packet.schemaVersion == 9 or packet.schemaVersion == 10
        or packet.schemaVersion == 11 or packet.schemaVersion == 12
        or packet.schemaVersion == 13 or packet.schemaVersion == 14
        or packet.schemaVersion == 15 or packet.schemaVersion == 16 then
        local migrated = {
            schemaVersion = packet.schemaVersion,
            accounts = { imported = CopyTree(packet.account) },
        }
        Schema.Migrate(migrated)
        packet = {
            schemaVersion = Schema.VERSION, accountId = packet.accountId, account = migrated.accounts.imported,
            accountNames = packet.schemaVersion >= 9 and packet.accountNames or nil,
        }
    end
    if packet.schemaVersion ~= Schema.VERSION then
        error("Ashoholic cannot import a different schema version. Update both addon installations.")
    end
    RequireName(packet.accountId, "account ID")
    local incoming = CopySyncAccount(packet.account)
    local incomingNames = CopySharedAccountNames(packet.accountNames)
    if packet.selection then
        -- Reject excluded payloads rather than accepting a misleading
        -- "Custom" label. Encode comparison is unnecessary: inspect groups.
        local filtered = CopySyncAccount(incoming)
        local includeNames = FilterSyncAccount(filtered, packet.selection)
        for _, group in ipairs(Schema.ACCOUNT_GROUPS) do
            if incoming[group] and not filtered[group] then error("Ashoholic received an excluded account group.") end
        end
        if not includeNames and next(incomingNames) then error("Ashoholic received excluded account names.") end
        if next(incoming.characterNotes) and not next(filtered.characterNotes) then
            error("Ashoholic received excluded character notes.")
        end
        for realmName, realm in pairs(incoming.realms) do
            for name, character in pairs(realm) do
                local allowed = filtered.realms[realmName] and filtered.realms[realmName][name]
                if not allowed then error("Ashoholic received excluded characters.") end
                for _, group in ipairs(Schema.CHARACTER_GROUPS) do
                    if character[group] and (not allowed[group]
                        or (group == "basics" and allowed.basics.identityOnly and not character.basics.identityOnly)) then
                        error("Ashoholic received an excluded character group.")
                    end
                end
                if character.trials and not allowed.trials then error("Ashoholic received excluded Trials.") end
            end
        end
        if next(incoming.characterRevisions) and not next(filtered.characterRevisions) then
            error("Ashoholic received excluded character revisions.")
        end
    end
    local names = CopySharedAccountNames(database.sharedAccountNames)
    local previousSyncedAt = AccountSyncTime(packet.accountId)
    local account = database.accounts[packet.accountId]
    local changed, isNew = false, account == nil
    if not account then
        account = { name = incoming.name, realms = {}, characterRevisions = {}, characterNotes = {} }
        changed = true
    else
        -- Work on a validated copy, so invalid data cannot leave a partial merge.
        account = CopySyncAccount(account)
    end
    for _, group in ipairs(Schema.ACCOUNT_GROUPS) do
        if group == "torment" and account.torment and incoming.torment then
            for tier in pairs(incoming.torment.unlockedTiers) do
                if not account.torment.unlockedTiers[tier] then
                    account.torment.unlockedTiers[tier] = true
                    changed = true
                end
            end
            if incoming.torment.updatedAt > account.torment.updatedAt then
                account.torment.updatedAt = incoming.torment.updatedAt
                changed = true
            end
        elseif MergeGroup(account, incoming, group) then changed = true end
    end
    for guid, note in pairs(incoming.characterNotes) do
        if NewerCharacterNote(note, account.characterNotes[guid]) then
            account.characterNotes[guid] = note
            changed = true
        end
    end
    account.characterNotes = CopyCharacterNotes(account.characterNotes)
    -- Revisions are merged before characters, and an older generation can
    -- never bring back a removed character or its old observation groups.
    for guid, incomingRevision in pairs(incoming.characterRevisions) do
        local existing = account.characterRevisions[guid]
        if not existing or CompareCharacterRevisions(incomingRevision, existing) > 0 then
            local active = packet.accountId == database.myAccountId and currentCharacter
                and currentCharacter.guid == guid
            if active and incomingRevision.deleted then
                account.characterRevisions[guid] = NextCharacterRevision(incomingRevision, false)
            else
                account.characterRevisions[guid] = incomingRevision
            end
            -- A new generation starts without groups from the old one. Keep
            -- active basics so collectors can continue while logged in.
            for _, realm in pairs(account.realms) do
                for name, character in pairs(realm) do
                    if character.basics.guid == guid then
                        realm[name] = active and { basics = character.basics } or nil
                    end
                end
            end
            changed = true
        end
    end
    account.characterRevisions = CopyCharacterRevisions(account.characterRevisions)
    for realmName, incomingRealm in pairs(incoming.realms) do
        if not account.realms[realmName] then account.realms[realmName] = {} end
        local realm = RequireTable(account.realms[realmName], "existing realm")
        for name, incomingCharacter in pairs(incomingRealm) do
            local guid = incomingCharacter.basics.guid
            local revision = account.characterRevisions[guid]
            local incomingRevision = incoming.characterRevisions[guid]
            local currentGeneration = not revision or (not revision.deleted and incomingRevision
                and CompareCharacterRevisions(incomingRevision, revision) == 0)
            local character = currentGeneration and realm[name] or nil
            if currentGeneration and not character then
                realm[name] = incomingCharacter
                changed = true
            elseif currentGeneration then
                RequireTable(character, "existing character")
                local oldBasics = RequireTable(character.basics, "existing character basics")
                local sameCharacter = oldBasics.guid == incomingCharacter.basics.guid
                if not sameCharacter and incomingCharacter.basics.updatedAt > oldBasics.updatedAt then
                    -- A recreated character must never inherit the old one's
                    -- runs, locks, Trials or other groups.
                    realm[name] = incomingCharacter
                    changed = true
                elseif sameCharacter then
                    for _, group in ipairs(Schema.CHARACTER_GROUPS) do
                        if MergeGroup(character, incomingCharacter, group) then changed = true end
                    end
                    if incomingCharacter.trials then
                        if not character.trials then character.trials = {} end
                        RequireTable(character.trials, "existing Trials")
                        for _, group in ipairs(Schema.TRIAL_GROUPS) do
                            if MergeGroup(character.trials, incomingCharacter.trials, group) then changed = true end
                        end
                    end
                end
            end
        end
    end
    local updatedNames = {}
    for accountId, record in pairs(incomingNames) do
        if NewerAccountName(record, names[accountId]) then
            names[accountId] = record
            updatedNames[accountId] = true
            changed = true
        end
    end
    -- Check the combined set's limit too, before committing anything.
    names = CopySharedAccountNames(names)
    if isNew and names[packet.accountId] then
        updatedNames[packet.accountId] = true
    end
    for accountId in pairs(updatedNames) do
        local target = accountId == packet.accountId and account or database.accounts[accountId]
        if target then RequireTable(target, "account to rename") end
    end
    local syncedAt = time()
    if previousSyncedAt ~= syncedAt then
        local syncTimes = AccountSyncTimes(true)
        syncTimes[packet.accountId] = syncedAt
        changed = true
    end
    if changed then
        database.accounts[packet.accountId] = account
        database.sharedAccountNames = names
        for accountId in pairs(updatedNames) do
            local target = database.accounts[accountId]
            local record = names[accountId]
            if target then
                target.name = record.reset and DefaultAccountName(accountId) or record.name
            end
        end
        NotifyRosterChanged()
    end
    return changed
end

local function SyncSettings(create)
    if not database then error("Ashoholic sync settings were requested before Data.Initialize().") end
    local settings = database.settings
    if settings.sync == nil and create then settings.sync = {} end
    if settings.sync ~= nil then RequireTable(settings.sync, "sync settings") end
    return settings.sync
end

function Data.GetTrustedPeers()
    local settings = SyncSettings(false)
    if not settings or settings.peers == nil then return {} end
    RequireTable(settings.peers, "trusted peers")
    local peers = {}
    for key, name in pairs(settings.peers) do
        RequireName(key, "trusted peer key")
        RequireName(name, "trusted peer name")
        peers[key] = name
    end
    return peers
end

function Data.SetTrustedPeer(key, name)
    RequireName(key, "trusted peer key")
    if name ~= nil then RequireName(name, "trusted peer name") end
    local settings = SyncSettings(true)
    if settings.peers == nil then settings.peers = {} end
    RequireTable(settings.peers, "trusted peers")
    settings.peers[key] = name
end

local function SetAccountName(accountId, name, reset)
    if not database then error("Ashoholic cannot rename an account before Data.Initialize().") end
    RequireName(accountId, "account ID")
    RequireName(name, "account name")
    local account = RequireTable(database.accounts[accountId], "account to rename")
    local names = CopySharedAccountNames(database.sharedAccountNames)
    local previous = names[accountId]
    local updatedAt = time()
    local revision = previous and updatedAt == previous.updatedAt and previous.revision + 1 or 1
    names[accountId] = {
        name = not reset and name or nil,
        reset = reset and true or nil,
        updatedAt = updatedAt,
        revision = revision,
        origin = database.myAccountId,
    }
    names = CopySharedAccountNames(names)
    database.sharedAccountNames = names
    account.name = name
    NotifyRosterChanged()
end

function Data.SetAccountName(accountId, name)
    SetAccountName(accountId, name, false)
end

-- A reset is shared as a tombstone, never as the potentially private default.
function Data.RestoreAccountName(accountId, name)
    SetAccountName(accountId, name, true)
end

-- Removal affects this installation only. Sync may import the account again.
function Data.RemoveAccount(accountId)
    if not database then error("Ashoholic cannot remove an account before Data.Initialize().") end
    RequireName(accountId, "account ID")
    if accountId == database.myAccountId then
        error("Ashoholic cannot remove the current account.")
    end
    RequireTable(database.accounts[accountId], "account to remove")
    local names = CopySharedAccountNames(database.sharedAccountNames)
    local syncTimes = AccountSyncTimes(false)
    local ui = database.settings.ui
    if ui ~= nil then RequireTable(ui, "UI settings") end
    local accounts = ui and ui.accounts
    if accounts ~= nil then RequireTable(accounts, "account view settings") end
    local hidden = accounts and accounts.hidden
    if hidden ~= nil then RequireTable(hidden, "hidden accounts") end
    local dashboard = ui and ui.dashboard
    if dashboard ~= nil then RequireTable(dashboard, "dashboard settings") end
    local configs = dashboard and dashboard.accountConfig
    if configs ~= nil then RequireTable(configs, "account display settings") end

    names[accountId] = nil
    database.sharedAccountNames = names
    if syncTimes then syncTimes[accountId] = nil end
    if hidden then hidden[accountId] = nil end
    if configs then configs[accountId] = nil end
    database.accounts[accountId] = nil
    NotifyRosterChanged()
end

function Data.GetMinimapSettings()
    if not database then error("Ashoholic minimap settings were requested before Data.Initialize().") end
    local ui = database.settings.ui
    if ui == nil then return { angle = 225, hidden = false } end
    RequireTable(ui, "UI settings")
    local minimap = ui.minimap
    if minimap == nil then return { angle = 225, hidden = false } end
    RequireTable(minimap, "minimap settings")
    if type(minimap.angle) ~= "number" or minimap.angle ~= minimap.angle
        or minimap.angle == math.huge or minimap.angle == -math.huge
        or type(minimap.hidden) ~= "boolean" then
        error("Ashoholic saved invalid minimap settings.")
    end
    return { angle = minimap.angle, hidden = minimap.hidden }
end

function Data.SaveMinimapSettings(angle, hidden)
    if not database then error("Ashoholic minimap settings were saved before Data.Initialize().") end
    if type(angle) ~= "number" or angle ~= angle or angle == math.huge or angle == -math.huge
        or type(hidden) ~= "boolean" then
        error("Ashoholic cannot save invalid minimap settings.")
    end
    if database.settings.ui == nil then database.settings.ui = {} end
    local ui = RequireTable(database.settings.ui, "UI settings")
    ui.minimap = { angle = angle % 360, hidden = hidden }
end

local LIVE_TABS = { Roster = true, Raids = true, Activities = true, Progression = true, Trials = true }

function Data.GetDefaultTab()
    if not database then error("Ashoholic default tab was requested before Data.Initialize().") end
    local ui = database.settings.ui
    if ui == nil then return "Roster" end
    RequireTable(ui, "UI settings")
    if ui.defaultTab == nil then return "Roster" end
    if not LIVE_TABS[ui.defaultTab] then error("Ashoholic saved an invalid default tab.") end
    return ui.defaultTab
end

function Data.SaveDefaultTab(name)
    if not database then error("Ashoholic default tab was saved before Data.Initialize().") end
    if not LIVE_TABS[name] then error("Ashoholic cannot save an unknown default tab.") end
    if database.settings.ui == nil then database.settings.ui = {} end
    RequireTable(database.settings.ui, "UI settings").defaultTab = name
end

function Data.IsAccountVisible(accountId)
    if not database then error("Ashoholic account visibility was requested before Data.Initialize().") end
    RequireName(accountId, "account ID")
    local ui = database.settings.ui
    if ui == nil then return true end
    RequireTable(ui, "UI settings")
    local accounts = ui.accounts
    if accounts == nil then return true end
    RequireTable(accounts, "account view settings")
    if accounts.hidden == nil then return true end
    RequireTable(accounts.hidden, "hidden accounts")
    local hidden = accounts.hidden[accountId]
    if hidden ~= nil and hidden ~= true then error("Ashoholic saved invalid account visibility.") end
    return not hidden
end

function Data.SetAccountVisible(accountId, visible)
    if not database then error("Ashoholic account visibility was saved before Data.Initialize().") end
    RequireName(accountId, "account ID")
    RequireTable(database.accounts[accountId], "account to show or hide")
    if type(visible) ~= "boolean" then error("Ashoholic account visibility must be true or false.") end
    if database.settings.ui == nil then database.settings.ui = {} end
    local ui = RequireTable(database.settings.ui, "UI settings")
    if ui.accounts == nil then ui.accounts = {} end
    local accounts = RequireTable(ui.accounts, "account view settings")
    if accounts.hidden == nil then accounts.hidden = {} end
    local hidden = RequireTable(accounts.hidden, "hidden accounts")
    hidden[accountId] = not visible and true or nil
    NotifyRosterChanged()
end

-- Return a display-safe copy of the saved roster.
-- The UI receives only the fields it needs and cannot change AshoholicDB by
-- editing the tables returned here.
function Data.SetCurrentCharacter(realm, name, guid)
    RequireName(realm, "current realm")
    RequireName(name, "current character")
    RequireName(guid, "current character GUID")
    currentCharacter = { realm = realm, name = name, guid = guid }
end

function Data.GetDashboardSettings()
    if not database then error("Ashoholic dashboard settings requested before initialization.") end
    local ui = database.settings.ui
    return ui and CopyTree(ui.dashboard) or nil
end

function Data.SaveDashboardSettings(settings)
    if not database then error("Ashoholic dashboard settings saved before initialization.") end
    RequireTable(settings, "dashboard settings")
    if not database.settings.ui then database.settings.ui = {} end
    database.settings.ui.dashboard = CopyTree(settings)
end

function Data.GetUIProfiles()
    if not database then error("Ashoholic profiles requested before initialization.") end
    local ui = database.settings.ui
    return ui and CopyTree(ui.profiles) or { saved = {}, characters = {} }
end

function Data.SaveUIProfiles(profiles)
    if not database then error("Ashoholic profiles saved before initialization.") end
    RequireTable(profiles.saved, "saved profiles")
    RequireTable(profiles.characters, "character profile assignments")
    if not database.settings.ui then database.settings.ui = {} end
    database.settings.ui.profiles = CopyTree(profiles)
end

function Data.GetCurrentCharacterKey()
    if not currentCharacter then return nil end
    return currentCharacter.guid
end

-- A deliberately small diagnostic view. Never return identifiers, free text,
-- balances, exact observation times or the saved records themselves.
function Data.GetDiagnosticsSummary()
    if not database then error("Ashoholic diagnostics requested before initialization.") end
    local summary = { schemaVersion = database.schemaVersion, accounts = 0, characters = 0,
        invalidAccounts = 0, invalidRealms = 0, invalidCharacters = 0, identityOnly = 0,
        accountGroups = {}, characterGroups = {} }
    local now = time()
    local function NewCounts()
        return { recent = 0, old = 0, missing = 0, invalid = 0, future = 0 }
    end
    for _, group in ipairs(Schema.ACCOUNT_GROUPS) do summary.accountGroups[group] = NewCounts() end
    for _, group in ipairs(Schema.CHARACTER_GROUPS) do summary.characterGroups[group] = NewCounts() end
    for _, group in ipairs(Schema.TRIAL_GROUPS) do summary.characterGroups["trials." .. group] = NewCounts() end
    local function Observe(counts, group)
        local status
        if group == nil then status = "missing"
        elseif type(group) ~= "table" or not IsNonNegativeInteger(group.updatedAt) or group.updatedAt == 0 then
            status = "invalid"
        elseif group.identityOnly == true then status = "missing"
        elseif group.updatedAt > now then status = "future"
        elseif now - group.updatedAt >= 7 * 86400 then status = "old"
        else status = "recent" end
        counts[status] = counts[status] + 1
    end
    for _, account in pairs(RequireTable(database.accounts, "diagnostic accounts")) do
        summary.accounts = summary.accounts + 1
        if type(account) ~= "table" then
            summary.invalidAccounts = summary.invalidAccounts + 1
        else
            for _, group in ipairs(Schema.ACCOUNT_GROUPS) do Observe(summary.accountGroups[group], account[group]) end
            if type(account.realms) ~= "table" then
                summary.invalidRealms = summary.invalidRealms + 1
            else
                for _, realm in pairs(account.realms) do
                    if type(realm) ~= "table" then
                        summary.invalidRealms = summary.invalidRealms + 1
                    else
                        for _, character in pairs(realm) do
                            summary.characters = summary.characters + 1
                            if type(character) ~= "table" then
                                summary.invalidCharacters = summary.invalidCharacters + 1
                            else
                                if type(character.basics) == "table" and character.basics.identityOnly == true then
                                    summary.identityOnly = summary.identityOnly + 1
                                end
                                for _, group in ipairs(Schema.CHARACTER_GROUPS) do
                                    Observe(summary.characterGroups[group], character[group])
                                end
                                for _, group in ipairs(Schema.TRIAL_GROUPS) do
                                    local trials = character.trials
                                    local observation = trials
                                    if type(trials) == "table" then observation = trials[group] end
                                    Observe(summary.characterGroups["trials." .. group], observation)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return summary
end

function Data.GetRoster()
    if not database then
        error("Ashoholic roster was requested before Data.Initialize().")
    end

    local roster = {}
    for accountId, account in pairs(database.accounts) do
        RequireTable(account, "account " .. tostring(accountId))
        local notes = CopyCharacterNotes(account.characterNotes)

        local accountEntry = {
            id = accountId,
            name = account.name,
            isCurrent = accountId == database.myAccountId,
            lastSyncedAt = AccountSyncTime(accountId),
            currencies = CopyAccountCurrencies(account, accountId),
            prestige = CopyOptionalGroup(account, "prestige", PRESTIGE_FIELDS),
            torment = CopyTorment(account),
            warband = CopyAccountWarband(account, accountId),
            characters = {},
        }
        local realms = account.realms
        if realms ~= nil then
            RequireTable(realms, "realms for account " .. tostring(accountId))

            for realmName, characters in pairs(realms) do
                RequireTable(characters, "characters on realm " .. tostring(realmName))

                for characterName, character in pairs(characters) do
                    RequireTable(character, "character " .. tostring(characterName))

                    if character.basics ~= nil then
                        local basics = RequireTable(
                            character.basics,
                            "basics for " .. tostring(characterName)
                        )
                        local run = character.run
                        if run ~= nil then
                            RequireTable(run, "run data for " .. tostring(characterName))
                        end
                        table.insert(accountEntry.characters, {
                            name = characterName,
                            realm = realmName,
                            guid = basics.guid,
                            note = notes[basics.guid] and notes[basics.guid].text ~= ""
                                and notes[basics.guid].text or nil,
                            isPlayer = accountId == database.myAccountId and currentCharacter
                                and currentCharacter.realm == realmName and currentCharacter.name == characterName
                                and currentCharacter.guid == basics.guid or false,
                            class = basics.class,
                            level = basics.level,
                            gold = basics.gold,
                            location = basics.location,
                            lastSeen = not basics.identityOnly and basics.updatedAt or nil,
                            itemLevel = character.activities and character.activities.equippedItemLevel,
                            itemLevelUpdatedAt = character.activities and character.activities.updatedAt,
                            runAsh = run and run.soulAsh,
                            runShards = run and run.soulShards,
                            runUpdatedAt = run and run.updatedAt,
                            contracts = CopyOptionalGroup(character, "contracts", CONTRACT_FIELDS),
                            echoBuild = CopyOptionalGroup(character, "echoBuild", ECHO_BUILD_FIELDS),
                            torment = CopyTorment(character, account),
                            raids = CopyRaids(character),
                            activities = character.activities and CopyActivities(character.activities),
                            trials = CopyCharacterTrials(character),
                        })
                    end
                end
            end
        end

        table.sort(accountEntry.characters, function(left, right)
            if left.realm ~= right.realm then
                return left.realm < right.realm
            end
            return left.name < right.name
        end)
        table.insert(roster, accountEntry)
    end

    table.sort(roster, function(left, right)
        local leftName = left.name or left.id
        local rightName = right.name or right.id
        if leftName ~= rightName then
            return leftName < rightName
        end
        return left.id < right.id
    end)

    return roster
end

local function CopyWatchlist(watched)
    RequireTable(watched, "encounter watchlist")
    local copy = {}
    for key, selected in pairs(watched) do
        if type(key) ~= "string" or key == "" or selected ~= true then
            error("Ashoholic received an invalid encounter selection.")
        end
        copy[key] = true
    end
    return copy
end

function Data.GetEncounterWatchlist()
    if not database then
        error("Ashoholic encounter watchlist was requested before Data.Initialize().")
    end
    local ui = database.settings.ui
    if ui == nil then
        return {}
    end
    RequireTable(ui, "UI settings")
    local raids = ui.raids
    if raids == nil then
        return {}
    end
    RequireTable(raids, "encounter settings")
    if raids.watched == nil then
        return {}
    end
    return CopyWatchlist(raids.watched)
end

function Data.SaveEncounterWatchlist(watched)
    if not database then
        error("Ashoholic encounter watchlist was saved before Data.Initialize().")
    end
    local copy = CopyWatchlist(watched)
    local settings = database.settings
    if settings.ui == nil then
        settings.ui = {}
    end
    local ui = RequireTable(settings.ui, "UI settings")
    if ui.raids == nil then
        ui.raids = {}
    end
    local raids = RequireTable(ui.raids, "encounter settings")
    raids.watched = copy
end

local function CopyEncounterPresets(presets)
    RequireTable(presets, "encounter presets")
    local copy = {}
    for name, watched in pairs(presets) do
        if type(name) ~= "string" or name == "" or #name > 40 or name:find("[%c|]")
            or name ~= name:match("^%s*(.-)%s*$") then
            error("Ashoholic received an invalid encounter preset name.")
        end
        copy[name] = CopyWatchlist(watched)
    end
    return copy
end

function Data.GetEncounterPresets()
    if not database then error("Ashoholic encounter presets were requested before Data.Initialize().") end
    local ui = database.settings.ui
    if ui == nil then return {} end
    RequireTable(ui, "UI settings")
    local raids = ui.raids
    if raids == nil then return {} end
    RequireTable(raids, "encounter settings")
    if raids.presets == nil then return {} end
    return CopyEncounterPresets(raids.presets)
end

function Data.SaveEncounterPresets(presets)
    if not database then error("Ashoholic encounter presets were saved before Data.Initialize().") end
    local copy = CopyEncounterPresets(presets)
    local settings = database.settings
    if settings.ui == nil then settings.ui = {} end
    local ui = RequireTable(settings.ui, "UI settings")
    if ui.raids == nil then ui.raids = {} end
    RequireTable(ui.raids, "encounter settings").presets = copy
end

local function CopyWindowGeometry(geometry, name, minimumWidth, minimumHeight)
    RequireTable(geometry, name .. " window geometry")
    local function Finite(value)
        return type(value) == "number" and value > -math.huge and value < math.huge
    end
    if not Finite(geometry.width) or geometry.width < minimumWidth
        or not Finite(geometry.height) or geometry.height < minimumHeight
        or not ROSTER_ANCHOR_POINTS[geometry.point]
        or not ROSTER_ANCHOR_POINTS[geometry.relativePoint]
        or not Finite(geometry.x) or not Finite(geometry.y) then
        error("Ashoholic cannot use invalid " .. name .. " window geometry.")
    end
    return {
        width = geometry.width, height = geometry.height,
        point = geometry.point, relativePoint = geometry.relativePoint,
        x = geometry.x, y = geometry.y,
    }
end

function Data.GetSettingsWindow()
    if not database then error("Ashoholic Settings geometry requested before initialization.") end
    local ui = database.settings.ui
    if ui == nil then return nil end
    RequireTable(ui, "UI settings")
    return ui.settingsWindow ~= nil and CopyWindowGeometry(ui.settingsWindow, "Settings",
        Schema.SETTINGS_WINDOW_WIDTH, Schema.SETTINGS_WINDOW_HEIGHT) or nil
end

-- This lives outside dashboard presets so profile/theme changes cannot
-- replace the user's normal window size or position.
function Data.SaveSettingsWindow(geometry)
    if not database then error("Ashoholic Settings geometry saved before initialization.") end
    local copy = CopyWindowGeometry(geometry, "Settings", Schema.SETTINGS_WINDOW_WIDTH, Schema.SETTINGS_WINDOW_HEIGHT)
    if database.settings.ui == nil then database.settings.ui = {} end
    RequireTable(database.settings.ui, "UI settings").settingsWindow = copy
end

function Data.GetRosterWindow()
    if not database then error("Ashoholic dashboard geometry requested before initialization.") end
    local ui = database.settings.ui
    if ui == nil then return nil end
    RequireTable(ui, "UI settings")
    if ui.roster == nil then return nil end
    local roster = RequireTable(ui.roster, "roster settings")
    return roster.window ~= nil and CopyWindowGeometry(roster.window, "dashboard",
        Schema.ROSTER_WINDOW_WIDTH, Schema.ROSTER_WINDOW_HEIGHT) or nil
end

function Data.SaveRosterWindow(geometry)
    if not database then error("Ashoholic dashboard geometry saved before initialization.") end
    local copy = CopyWindowGeometry(geometry, "dashboard", Schema.ROSTER_WINDOW_WIDTH, Schema.ROSTER_WINDOW_HEIGHT)
    if database.settings.ui == nil then database.settings.ui = {} end
    local ui = RequireTable(database.settings.ui, "UI settings")
    if ui.roster == nil then ui.roster = {} end
    RequireTable(ui.roster, "roster settings").window = copy
end

-- Return a small copy of the saved window position, never the settings table
-- itself. A missing position means the UI should use its default placement.
function Data.GetRosterPosition()
    if not database then
        error("Ashoholic roster position was requested before Data.Initialize().")
    end

    local settings = database.settings
    local ui = settings.ui
    if ui == nil then
        return nil
    end
    RequireTable(ui, "UI settings")

    local roster = ui.roster
    if roster == nil then
        return nil
    end
    RequireTable(roster, "roster settings")

    local position = roster.position
    if position == nil then
        return nil
    end
    RequireTable(position, "roster window position")

    if not ROSTER_ANCHOR_POINTS[position.point]
        or type(position.x) ~= "number"
        or type(position.y) ~= "number" then
        error("Ashoholic saved an invalid roster window position.")
    end

    return {
        point = position.point,
        x = position.x,
        y = position.y,
    }
end

-- Save the draggable roster's position through the Data layer.
function Data.SaveRosterPosition(point, x, y)
    if not database then
        error("Ashoholic roster position was saved before Data.Initialize().")
    end
    if not ROSTER_ANCHOR_POINTS[point]
        or type(x) ~= "number"
        or type(y) ~= "number" then
        error("Ashoholic cannot save an invalid roster window position.")
    end

    local settings = database.settings
    if settings.ui == nil then
        settings.ui = {}
    end
    local ui = RequireTable(settings.ui, "UI settings")

    if ui.roster == nil then
        ui.roster = {}
    end
    local roster = RequireTable(ui.roster, "roster settings")

    roster.position = {
        point = point,
        x = x,
        y = y,
    }
end
