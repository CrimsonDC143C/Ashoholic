--[[
================================================================================
 Data/Store.lua - saved-data initialization and core collectors
================================================================================

 This file initializes the private Store module family. Only those Data-layer
 modules may create or change AshoholicDB records; callers use the public Data
 API and never receive the SavedVariables table.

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
local StoreInternal = {}
Data._StoreInternal = StoreInternal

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

function Data.SaveCharacterEquipment(realmName, characterName, guid, snapshot)
    local character = RequireCharacter(realmName, characterName, guid, "equipment")
    RequireObservation(snapshot, "equipment")
    if not IsNonNegativeInteger(snapshot.itemLevel) or snapshot.itemLevel == 0 then
        error("Ashoholic equipment needs a positive item level.")
    end
    if HasNewerObservation(character.equipment, snapshot, "equipment") then return end
    character.equipment = { itemLevel = snapshot.itemLevel, updatedAt = snapshot.updatedAt }
    NotifyRosterChanged()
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

-- Keep the active character identity in memory for safe edits and roster labels.
function Data.SetCurrentCharacter(realm, name, guid)
    RequireName(realm, "current realm")
    RequireName(name, "current character")
    RequireName(guid, "current character GUID")
    currentCharacter = { realm = realm, name = name, guid = guid }
end

function Data.GetCurrentCharacterKey()
    if not currentCharacter then return nil end
    return currentCharacter.guid
end

-- Store-family modules share this private context. Callers outside Data use
-- the public Data API and never receive the SavedVariables table.
StoreInternal.GetDatabase = function()
    return database
end
StoreInternal.GetCurrentCharacter = function()
    return currentCharacter
end
StoreInternal.Schema = Schema
StoreInternal.POOL_CURRENCIES = POOL_CURRENCIES
StoreInternal.PRESTIGE_FIELDS = PRESTIGE_FIELDS
StoreInternal.CONTRACT_FIELDS = CONTRACT_FIELDS
StoreInternal.ECHO_BUILD_FIELDS = ECHO_BUILD_FIELDS
StoreInternal.ROSTER_ANCHOR_POINTS = ROSTER_ANCHOR_POINTS
StoreInternal.RequireTable = RequireTable
StoreInternal.IsNonNegativeNumber = IsNonNegativeNumber
StoreInternal.IsNonNegativeInteger = IsNonNegativeInteger
StoreInternal.RequireObservation = RequireObservation
StoreInternal.RequireName = RequireName
StoreInternal.CopyCharacterNotes = CopyCharacterNotes
StoreInternal.NewerCharacterNote = NewerCharacterNote
StoreInternal.CopyCharacterRevisions = CopyCharacterRevisions
StoreInternal.NextCharacterRevision = NextCharacterRevision
StoreInternal.CompareCharacterRevisions = CompareCharacterRevisions
StoreInternal.CopyFields = CopyFields
StoreInternal.CopyTree = CopyTree
StoreInternal.CopyOptionalGroup = CopyOptionalGroup
StoreInternal.NotifyRosterChanged = NotifyRosterChanged
StoreInternal.InitialAccountName = InitialAccountName
StoreInternal.CopyRaidLocks = CopyRaidLocks
StoreInternal.CopyActivities = CopyActivities
StoreInternal.CopyTrial = CopyTrial
StoreInternal.CopyAccountCurrencies = CopyAccountCurrencies
StoreInternal.CopyWarband = CopyWarband
StoreInternal.CopyAccountWarband = CopyAccountWarband
StoreInternal.CopyTorment = CopyTorment
StoreInternal.CopyRaids = CopyRaids
StoreInternal.CopyCharacterTrials = CopyCharacterTrials
