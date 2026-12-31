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

local function IsFiniteNumber(value)
    -- NaN is the only value that does not equal itself.
    return type(value) == "number" and value == value
        and value > -math.huge and value < math.huge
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

local function CopyItemContainerSnapshot(snapshot, description)
    RequireObservation(snapshot, description)
    RequireTable(snapshot.containers, description .. " containers")
    local containers, itemCount = {}, 0
    local isExtendedBank = description == "extendedBank" or description == "extended bank"
        or description == "warbandItems"
    local maxContainers = isExtendedBank and 200 or 16
    local maxItems = isExtendedBank and (200 * 256) or 2000
    for index, container in ipairs(snapshot.containers) do
        if index > maxContainers then error("Ashoholic " .. description .. " has too many containers.") end
        RequireTable(container, description .. " container")
        if not IsNonNegativeInteger(container.bag) and container.bag ~= -1 and container.bag ~= -2 then
            error("Ashoholic received an invalid " .. description .. " container index.")
        end
        if isExtendedBank and container.bag >= 200 then
            error("Ashoholic received an invalid Extended Bank container index.")
        end
        if not IsNonNegativeInteger(container.slots) or container.slots > 256 then
            error("Ashoholic received an invalid " .. description .. " container size.")
        end
        if container.freeSlots ~= nil
            and (not IsNonNegativeInteger(container.freeSlots) or container.freeSlots > container.slots) then
            error("Ashoholic received an invalid " .. description .. " free-slot count.")
        end
        if container.bagType ~= nil and not IsNonNegativeInteger(container.bagType) then
            error("Ashoholic received an invalid " .. description .. " bag type.")
        end
        if container.bagItemId ~= nil
            and (not IsNonNegativeInteger(container.bagItemId) or container.bagItemId == 0) then
            error("Ashoholic received an invalid " .. description .. " bag item.")
        end
        if container.bagIcon ~= nil and (type(container.bagIcon) ~= "string" or #container.bagIcon > 256) then
            error("Ashoholic received an invalid " .. description .. " bag icon.")
        end
        RequireTable(container.items, description .. " items")
        local items, seenSlots = {}, {}
        for itemIndex, item in ipairs(container.items) do
            itemCount = itemCount + 1
            if itemCount > maxItems then error("Ashoholic " .. description .. " has too many items.") end
            RequireTable(item, description .. " item")
            if not IsNonNegativeInteger(item.slot) or item.slot < 1 or item.slot > container.slots
                or seenSlots[item.slot] then
                error("Ashoholic received an invalid or repeated " .. description .. " item slot.")
            end
            if not IsNonNegativeInteger(item.itemId) or item.itemId == 0
                or not IsNonNegativeInteger(item.count) or item.count == 0
                or type(item.link) ~= "string" or #item.link > 256
                or not string.find(item.link, "item:" .. item.itemId .. ":", 1, true) then
                error("Ashoholic received invalid " .. description .. " item details.")
            end
            if item.name ~= nil and (type(item.name) ~= "string" or #item.name > 128) then
                error("Ashoholic received an invalid " .. description .. " item name.")
            end
            if item.icon ~= nil and (type(item.icon) ~= "string" or #item.icon > 256) then
                error("Ashoholic received an invalid " .. description .. " item icon.")
            end
            if item.quality ~= nil and (not IsNonNegativeInteger(item.quality) or item.quality > 7) then
                error("Ashoholic received an invalid " .. description .. " item quality.")
            end
            if item.itemLevel ~= nil and not IsNonNegativeInteger(item.itemLevel) then
                error("Ashoholic received an invalid " .. description .. " item level.")
            end
            if item.maxStack ~= nil and (not IsNonNegativeInteger(item.maxStack) or item.maxStack == 0) then
                error("Ashoholic received an invalid " .. description .. " stack size.")
            end
            if item.itemInfoUpdatedAt ~= nil
                and (not IsNonNegativeInteger(item.itemInfoUpdatedAt) or item.itemInfoUpdatedAt == 0) then
                error("Ashoholic received an invalid " .. description .. " item-details time.")
            end
            if item.enchant ~= nil and not IsNonNegativeInteger(item.enchant) then
                error("Ashoholic received an invalid " .. description .. " item enchant.")
            end
            if item.randomProperty ~= nil and (type(item.randomProperty) ~= "number"
                or item.randomProperty < -2147483648 or item.randomProperty > 2147483647
                or item.randomProperty ~= math.floor(item.randomProperty)) then
                error("Ashoholic received an invalid " .. description .. " random property.")
            end
            if item.variantComplete ~= nil and type(item.variantComplete) ~= "boolean" then
                error("Ashoholic received invalid " .. description .. " variant completeness.")
            end
            if (item.unique ~= nil and type(item.unique) ~= "boolean")
                or (item.soulbound ~= nil and type(item.soulbound) ~= "boolean") then
                error("Ashoholic received invalid " .. description .. " item flags.")
            end
            if (item.itemType ~= nil and (type(item.itemType) ~= "string" or #item.itemType > 128))
                or (item.itemSubType ~= nil and (type(item.itemSubType) ~= "string" or #item.itemSubType > 128))
                or (item.equipLoc ~= nil and (type(item.equipLoc) ~= "string" or #item.equipLoc > 64)) then
                error("Ashoholic received invalid " .. description .. " item categories.")
            end
            seenSlots[item.slot] = true
            items[itemIndex] = {
                slot = item.slot, itemId = item.itemId, count = item.count, link = item.link,
                name = item.name, icon = item.icon, quality = item.quality, itemLevel = item.itemLevel,
                maxStack = item.maxStack, itemType = item.itemType, itemSubType = item.itemSubType,
                equipLoc = item.equipLoc, itemInfoUpdatedAt = item.itemInfoUpdatedAt,
                enchant = item.enchant, randomProperty = item.randomProperty,
                variantComplete = item.variantComplete,
                unique = item.unique, soulbound = item.soulbound,
            }
        end
        containers[index] = {
            bag = container.bag,
            slots = container.slots,
            freeSlots = container.freeSlots,
            bagType = container.bagType,
            bagItemId = container.bagItemId,
            bagIcon = container.bagIcon,
            items = items,
        }
    end
    for key in pairs(snapshot.containers) do
        if not IsNonNegativeInteger(key) or key < 1 or key > #containers then
            error("Ashoholic received an invalid " .. description .. " container list.")
        end
    end
    return { containers = containers, updatedAt = snapshot.updatedAt }
end

local function CopyGearSnapshot(snapshot)
    RequireObservation(snapshot, "equipped gear")
    RequireTable(snapshot.slots, "equipped gear slots")
    local slots, seen = {}, {}
    for index, item in ipairs(snapshot.slots) do
        if index > 19 then error("Ashoholic received too many equipped gear slots.") end
        RequireTable(item, "equipped gear item")
        if not IsNonNegativeInteger(item.slot) or item.slot < 1 or item.slot > 19 or seen[item.slot]
            or not IsNonNegativeInteger(item.itemId) or item.itemId == 0
            or type(item.link) ~= "string" or #item.link > 256
            or not string.find(item.link, "item:" .. item.itemId .. ":", 1, true) then
            error("Ashoholic received invalid equipped gear.")
        end
        if (item.name ~= nil and (type(item.name) ~= "string" or #item.name > 128))
            or (item.icon ~= nil and (type(item.icon) ~= "string" or #item.icon > 256))
            or (item.quality ~= nil and (not IsNonNegativeInteger(item.quality) or item.quality > 7))
            or (item.itemLevel ~= nil and not IsNonNegativeInteger(item.itemLevel))
            or (item.itemType ~= nil and (type(item.itemType) ~= "string" or #item.itemType > 128))
            or (item.itemSubType ~= nil and (type(item.itemSubType) ~= "string" or #item.itemSubType > 128))
            or (item.equipLoc ~= nil and (type(item.equipLoc) ~= "string" or #item.equipLoc > 64))
            or (item.affixName ~= nil and (type(item.affixName) ~= "string" or #item.affixName > 128))
            or (item.affixRank ~= nil and (not IsNonNegativeInteger(item.affixRank) or item.affixRank == 0))
            or (item.affixState ~= nil and item.affixState ~= "known"
                and item.affixState ~= "none" and item.affixState ~= "unknown")
            or (item.unique ~= nil and type(item.unique) ~= "boolean")
            or (item.soulbound ~= nil and type(item.soulbound) ~= "boolean")
            or (item.itemInfoUpdatedAt ~= nil
                and (not IsNonNegativeInteger(item.itemInfoUpdatedAt) or item.itemInfoUpdatedAt == 0)) then
            error("Ashoholic received invalid equipped gear details.")
        end
        if item.affixState == "known" and (not item.affixName or not item.affixRank) then
            error("Ashoholic received an incomplete known item affix.")
        end
        if item.affixState ~= nil and item.affixState ~= "known"
            and (item.affixName ~= nil or item.affixRank ~= nil) then
            error("Ashoholic received affix details without a known item affix.")
        end
        seen[item.slot] = true
        slots[index] = {
            slot = item.slot, itemId = item.itemId, link = item.link, name = item.name,
            icon = item.icon, quality = item.quality, itemLevel = item.itemLevel,
            itemType = item.itemType, itemSubType = item.itemSubType,
            equipLoc = item.equipLoc, itemInfoUpdatedAt = item.itemInfoUpdatedAt,
            affixName = item.affixName, affixRank = item.affixRank, affixState = item.affixState,
            unique = item.unique, soulbound = item.soulbound,
        }
    end
    for key in pairs(snapshot.slots) do
        if not IsNonNegativeInteger(key) or key < 1 or key > #slots then
            error("Ashoholic received an invalid equipped gear slot list.")
        end
    end
    return { slots = slots, updatedAt = snapshot.updatedAt }
end

local STATS_FIELDS = {
    Base = { "Strength", "Agility", "Stamina", "Intellect", "Spirit", "Armor" },
    Melee = { "Damage", "Speed", "Power", "Hit", "Crit", "Expertise" },
    Ranged = { "Damage", "Speed", "Power", "Hit", "Crit" },
    Spell = { "Damage", "Healing", "Hit", "Crit", "Haste", "ManaRegen" },
    Defenses = { "Armor", "Versatility", "Dodge", "Parry", "Block", "Mastery" },
    Resistances = { "Holy", "Fire", "Nature", "Frost", "Shadow", "Arcane" },
}

local function CopyStatsSnapshot(snapshot)
    RequireObservation(snapshot, "character stats")
    if snapshot.kind ~= "latest" then error("Ashoholic received an invalid character stats kind.") end
    RequireTable(snapshot.values, "character stats values")
    local allowed, values, count = {}, {}, 0
    for section, fields in pairs(STATS_FIELDS) do
        allowed[section] = {}
        for _, field in ipairs(fields) do allowed[section][field] = true end
        local sectionValues = snapshot.values[section]
        if sectionValues ~= nil then
            RequireTable(sectionValues, "character " .. section .. " stats")
            values[section] = {}
            for field, value in pairs(sectionValues) do
                if not allowed[section][field] or (type(value) ~= "number" and type(value) ~= "string") then
                    error("Ashoholic received an invalid character stat.")
                end
                if type(value) == "number" and (value ~= value or value == math.huge or value == -math.huge) then
                    error("Ashoholic received a non-finite character stat.")
                end
                if type(value) == "string" and #value > 48 then
                    error("Ashoholic received an oversized character stat.")
                end
                values[section][field] = value
                count = count + 1
                if count > 64 then error("Ashoholic received too many character stats.") end
            end
        end
    end
    for section in pairs(snapshot.values) do
        if not STATS_FIELDS[section] then error("Ashoholic received an unknown character stats section.") end
    end
    if count == 0 then error("Ashoholic cannot save an empty character stats snapshot.") end
    return { kind = "latest", values = values, updatedAt = snapshot.updatedAt }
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

-- Live tracker observations are session-only: never save or sync them.
local currentInstance
function Data.SetCurrentInstance(name, kind)
    if name == nil and kind == nil then
        if currentInstance then
            currentInstance = nil
            NotifyRosterChanged()
        end
        return
    end
    RequireName(name, "current instance name")
    if kind ~= "party" and kind ~= "raid" then
        error("Ashoholic received an invalid current instance type.")
    end
    if not currentInstance or currentInstance.name ~= name or currentInstance.kind ~= kind then
        currentInstance = { name = name, kind = kind }
        NotifyRosterChanged()
    end
end

function Data.GetCurrentInstance()
    if currentInstance then return currentInstance.name, currentInstance.kind end
end

local liveDungeonTracker
local dungeonBossHistory = {}

local function NormalizeDungeonBossName(name)
    return name:match("^%s*(.-)%s*$"):gsub("%s+", " "):lower()
end

local function DungeonBossNames(name)
    local normalized = NormalizeDungeonBossName(name)
    local names = { [normalized] = true }
    local aliases = Data.EncounterCatalog and Data.EncounterCatalog.dungeonBossAliases or {}
    for canonical, alternatives in pairs(aliases) do
        local matches = NormalizeDungeonBossName(canonical) == normalized
        for _, alternative in ipairs(alternatives) do
            if NormalizeDungeonBossName(alternative) == normalized then matches = true end
        end
        if matches then
            names[NormalizeDungeonBossName(canonical)] = true
            for _, alternative in ipairs(alternatives) do
                names[NormalizeDungeonBossName(alternative)] = true
            end
            break
        end
    end
    return names
end

local function DungeonBossState(bosses, name)
    -- Normalize comparisons only; catalogue labels and saved watchlist keys stay intact.
    local names = DungeonBossNames(name)
    local dead, observed = nil, {}
    for bossName, bossDead in pairs(bosses) do
        local normalized = NormalizeDungeonBossName(bossName)
        if names[normalized] then
            -- Duplicate normalized names are ambiguous; spelling aliases must agree.
            if observed[normalized] or (dead ~= nil and dead ~= bossDead) then return nil end
            observed[normalized] = true
            dead = bossDead
        end
    end
    return dead
end

local function RememberDungeonBosses(snapshot, bosses)
    local history = dungeonBossHistory[snapshot.zone]
    if not history or history.name ~= snapshot.name then
        history = { name = snapshot.name, bosses = {} }
        dungeonBossHistory[snapshot.zone] = history
    end
    local observedAt, killed = time(), {}
    for name in pairs(bosses) do
        local names = DungeonBossNames(name)
        -- Replace sightings of this boss, including aliases. Keep other wings' history.
        for remembered in pairs(history.bosses) do
            if names[NormalizeDungeonBossName(remembered)] then history.bosses[remembered] = nil end
        end
        if DungeonBossState(bosses, name) == true then killed[name] = observedAt end
    end
    for name, timestamp in pairs(killed) do history.bosses[name] = timestamp end
end

function Data.SetLiveDungeonTracker(snapshot)
    if snapshot == nil then
        if liveDungeonTracker then
            liveDungeonTracker = nil
            NotifyRosterChanged()
        end
        return
    end
    RequireTable(snapshot, "live dungeon tracker")
    RequireName(snapshot.name, "live dungeon name")
    RequireName(snapshot.zone, "live dungeon zone")
    RequireTable(snapshot.bosses, "live dungeon bosses")
    local bosses, changed = {}, not liveDungeonTracker or liveDungeonTracker.name ~= snapshot.name
        or liveDungeonTracker.zone ~= snapshot.zone
    for name, dead in pairs(snapshot.bosses) do
        RequireName(name, "live dungeon boss")
        if type(dead) ~= "boolean" then error("Ashoholic received an invalid live dungeon boss state.") end
        bosses[name] = dead
        if not liveDungeonTracker or liveDungeonTracker.bosses[name] ~= dead then changed = true end
    end
    if liveDungeonTracker then
        for name in pairs(liveDungeonTracker.bosses) do
            if bosses[name] == nil then changed = true end
        end
    end
    RememberDungeonBosses(snapshot, bosses)
    liveDungeonTracker = { name = snapshot.name, zone = snapshot.zone, bosses = bosses }
    if changed then NotifyRosterChanged() end
end

function Data.GetLiveDungeonName()
    if liveDungeonTracker then return liveDungeonTracker.name, liveDungeonTracker.zone end
end

function Data.IsLiveDungeonBossObserved(name)
    return liveDungeonTracker ~= nil and DungeonBossState(liveDungeonTracker.bosses, name) ~= nil
end

function Data.IsLiveDungeonBossSlayed(name)
    return liveDungeonTracker ~= nil and DungeonBossState(liveDungeonTracker.bosses, name) == true
end

-- Historical sightings are facts about this session, not claims about the next run.
function Data.GetDungeonBossLastSeen(instanceName, bossName, alias)
    local names, lastSeen = DungeonBossNames(bossName), nil
    for zone, history in pairs(dungeonBossHistory) do
        if (zone == instanceName or zone == alias)
            and (history.name == instanceName or history.name == alias) then
            for name, timestamp in pairs(history.bosses) do
                if names[NormalizeDungeonBossName(name)] then
                    lastSeen = math.max(lastSeen or timestamp, timestamp)
                end
            end
        end
    end
    return lastSeen
end

function Data.ClearDungeonBossHistory(instanceName)
    RequireName(instanceName, "reset instance name")
    local changed = false
    for zone, history in pairs(dungeonBossHistory) do
        if zone == instanceName or history.name == instanceName then
            dungeonBossHistory[zone], changed = nil, true
        end
    end
    if liveDungeonTracker
        and (liveDungeonTracker.zone == instanceName or liveDungeonTracker.name == instanceName) then
        liveDungeonTracker, changed = nil, true
    end
    if changed then NotifyRosterChanged() end
end

-- WoW has no account-ID API. Keep a generated ID in SavedVariables so it stays
-- the same on every character of this WoW account. math.random is used only
-- when creating an ID; we deliberately do not reseed WoW's shared random
-- number generator.
local function NewAccountId()
    return string.format(
        "%d-%08x-%08x",
        time(),
        math.random(0, 0xffffff),
        math.random(0, 0xffffff)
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
        AshoholicDB.settings.setupPending = true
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

local ITEM_CONTAINER_GROUPS = { "bags", "keyring", "personalBank", "extendedBank" }
local ITEM_DETAILS_FIELDS = {
    name = true, icon = true, quality = true, itemLevel = true, maxStack = true,
    itemType = true, itemSubType = true, equipLoc = true, unique = true,
}
local itemDetailsCache, itemDetailsCacheKeys, nextItemDetailsCacheKey = {}, {}, 1

local function RememberItemDetails(link, details, updatedAt)
    if not itemDetailsCache[link] then
        local previousKey = itemDetailsCacheKeys[nextItemDetailsCacheKey]
        if previousKey then itemDetailsCache[previousKey] = nil end
        itemDetailsCacheKeys[nextItemDetailsCacheKey] = link
        nextItemDetailsCacheKey = nextItemDetailsCacheKey % 1000 + 1
        itemDetailsCache[link] = {}
    end
    local cached = itemDetailsCache[link]
    if (cached.itemInfoUpdatedAt or 0) > (updatedAt or 0) then return end
    for field in pairs(ITEM_DETAILS_FIELDS) do
        if details[field] ~= nil then cached[field] = details[field] end
    end
    cached.itemInfoUpdatedAt = updatedAt
end

local function PreserveItemDetails(previous, snapshot)
    -- Keep metadata independent of membership: removing an item is not forgetting its name.
    for _, container in ipairs(previous and previous.containers or {}) do
        for _, item in ipairs(container.items) do
            if item.name or item.icon then RememberItemDetails(item.link, item, item.itemInfoUpdatedAt) end
        end
    end
    for _, container in ipairs(snapshot.containers) do
        for _, item in ipairs(container.items) do
            local known = itemDetailsCache[item.link]
            if known and (known.itemInfoUpdatedAt or 0) >= (item.itemInfoUpdatedAt or 0) then
                for field in pairs(ITEM_DETAILS_FIELDS) do
                    if known[field] ~= nil then item[field] = known[field] end
                end
                item.itemInfoUpdatedAt = known.itemInfoUpdatedAt
            end
        end
    end
end

function Data.SaveCharacterItemContainers(realmName, characterName, guid, group, snapshot)
    local allowed = false
    for _, name in ipairs(ITEM_CONTAINER_GROUPS) do
        if name == group then allowed = true; break end
    end
    if not allowed then error("Ashoholic cannot save an unknown item-container group.") end
    local character = RequireCharacter(realmName, characterName, guid, group)
    local copy = CopyItemContainerSnapshot(snapshot, group)
    if HasNewerObservation(character[group], copy, group) then return end
    if group == "extendedBank" then PreserveItemDetails(character[group], copy) end
    character[group] = copy
    NotifyRosterChanged()
end

-- The shared bank belongs to the account, not to the character who opened it.
function Data.SaveAccountWarbandItems(snapshot)
    if not database then error("Ashoholic Warband items were saved before Data.Initialize().") end
    local copy = CopyItemContainerSnapshot(snapshot, "warbandItems")
    local account = RequireTable(database.accounts[database.myAccountId], "current account")
    if HasNewerObservation(account.warbandItems, copy, "warbandItems") then return end
    PreserveItemDetails(account.warbandItems, copy)
    account.warbandItems = copy
    NotifyRosterChanged()
end

function Data.SaveCharacterGear(realmName, characterName, guid, snapshot)
    local character = RequireCharacter(realmName, characterName, guid, "equipped gear")
    local copy = CopyGearSnapshot(snapshot)
    if HasNewerObservation(character.gear, copy, "equipped gear") then return end
    character.gear = copy
    NotifyRosterChanged()
end

function Data.SaveCharacterStats(realmName, characterName, guid, snapshot)
    local character = RequireCharacter(realmName, characterName, guid, "character stats")
    local copy = CopyStatsSnapshot(snapshot)
    if HasNewerObservation(character.stats, copy, "character stats") then return end
    character.stats = copy
    NotifyRosterChanged()
end

local function RequireItemDetailsLink(link)
    if type(link) ~= "string" or #link > 256 then
        error("Ashoholic item details require a valid item link.")
    end
    local itemId = tonumber(string.match(link, "item:(%d+)"))
    if not itemId or itemId == 0 or not string.find(link, "item:" .. itemId .. ":", 1, true) then
        error("Ashoholic item details require a valid item link.")
    end
end

-- A manual category can outlive every saved occurrence of an item. This
-- read-only cache copy lets its icon reuse explicitly loaded metadata.
function Data.GetCachedItemDetails(link)
    RequireItemDetailsLink(link)
    return CopyTree(itemDetailsCache[link])
end

local function ValidateItemDetails(link, details)
    RequireItemDetailsLink(link)
    RequireTable(details, "item details")
    local hasValue = false
    for key in pairs(details) do
        if not ITEM_DETAILS_FIELDS[key] then error("Ashoholic received an unknown item detail.") end
    end
    if details.name ~= nil then
        if type(details.name) ~= "string" or #details.name > 128 then
            error("Ashoholic received an invalid item name.")
        end
        hasValue = true
    end
    if details.icon ~= nil then
        if type(details.icon) ~= "string" or #details.icon > 256 then
            error("Ashoholic received an invalid item icon.")
        end
        hasValue = true
    end
    if details.quality ~= nil then
        if not IsNonNegativeInteger(details.quality) or details.quality > 7 then
            error("Ashoholic received an invalid item quality.")
        end
        hasValue = true
    end
    if details.itemLevel ~= nil then
        if not IsNonNegativeInteger(details.itemLevel) then
            error("Ashoholic received an invalid item level.")
        end
        hasValue = true
    end
    if details.maxStack ~= nil then
        if not IsNonNegativeInteger(details.maxStack) or details.maxStack == 0 then
            error("Ashoholic received an invalid item stack size.")
        end
        hasValue = true
    end
    for _, field in ipairs({ "itemType", "itemSubType" }) do
        if details[field] ~= nil then
            if type(details[field]) ~= "string" or #details[field] > 128 then
                error("Ashoholic received invalid item category details.")
            end
            hasValue = true
        end
    end
    if details.equipLoc ~= nil then
        if type(details.equipLoc) ~= "string" or #details.equipLoc > 64 then
            error("Ashoholic received an invalid item equipment location.")
        end
        hasValue = true
    end
    if details.unique ~= nil then
        if type(details.unique) ~= "boolean" then error("Ashoholic received invalid item uniqueness.") end
        hasValue = true
    end
    if not hasValue then error("Ashoholic item details contained no resolved values.") end
end

local function UpdateItemRecord(item, link, details, updatedAt)
    if item.link ~= link then return false end
    local changed = false
    for field in pairs(ITEM_DETAILS_FIELDS) do
        if details[field] ~= nil and item[field] ~= details[field] then
            item[field] = details[field]
            changed = true
        end
    end
    if item.itemInfoUpdatedAt ~= updatedAt then
        item.itemInfoUpdatedAt = updatedAt
        changed = true
    end
    return changed
end

function Data.SaveItemDetails(link, details)
    ValidateItemDetails(link, details)
    local database = StoreInternal.GetDatabase()
    if not database then error("Ashoholic item details were saved before Data.Initialize().") end
    local updatedAt, changed = time(), 0
    RememberItemDetails(link, details, updatedAt)
    for _, account in pairs(RequireTable(database.accounts, "accounts")) do
        if account.warbandItems then
            for _, container in ipairs(account.warbandItems.containers) do
                for _, item in ipairs(container.items) do
                    if UpdateItemRecord(item, link, details, updatedAt) then changed = changed + 1 end
                end
            end
        end
        for _, realm in pairs(RequireTable(account.realms, "account realms")) do
            for _, character in pairs(RequireTable(realm, "realm characters")) do
                for _, group in ipairs(ITEM_CONTAINER_GROUPS) do
                    local snapshot = character[group]
                    if snapshot then
                        for _, container in ipairs(snapshot.containers) do
                            for _, item in ipairs(container.items) do
                                if UpdateItemRecord(item, link, details, updatedAt) then changed = changed + 1 end
                            end
                        end
                    end
                end
                local gear = character.gear
                if gear then
                    for _, item in ipairs(gear.slots) do
                        if UpdateItemRecord(item, link, details, updatedAt) then changed = changed + 1 end
                    end
                end
            end
        end
    end
    if changed > 0 then NotifyRosterChanged() end
    return changed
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

local function CopyDungeonEntries(entries, hourly)
    RequireTable(entries, "dungeon entries")
    local copy, count = {}, 0
    for key in pairs(entries) do
        if not IsNonNegativeInteger(key) or key == 0 or key > #entries then
            error("Ashoholic received an invalid dungeon entry list.")
        end
        count = count + 1
    end
    if count ~= #entries or count > 200 then
        error("Ashoholic received an incomplete or oversized dungeon entry list.")
    end
    for index, entry in ipairs(entries) do
        RequireTable(entry, "dungeon entry")
        if entry.name ~= nil then
            RequireName(entry.name, "dungeon name")
            if entry.name:find("|", 1, true) then error("Ashoholic received an invalid dungeon name.") end
        end
        if type(entry.cleared) ~= "boolean" then error("Ashoholic received an invalid dungeon status.") end
        if hourly then
            if not IsNonNegativeInteger(entry.endsAt) or entry.endsAt == 0 then
                error("Ashoholic received an invalid dungeon expiry.")
            end
            copy[index] = { name = entry.name, cleared = entry.cleared, endsAt = entry.endsAt }
        else
            if not IsNonNegativeInteger(entry.dead) or not IsNonNegativeInteger(entry.total)
                or (entry.total > 0 and entry.dead > entry.total) then
                error("Ashoholic received invalid dungeon boss counts.")
            end
            copy[index] = { name = entry.name, cleared = entry.cleared, dead = entry.dead, total = entry.total }
        end
    end
    return copy
end

local function CopyDungeonHour(snapshot)
    RequireObservation(snapshot, "hourly dungeons")
    if not IsNonNegativeInteger(snapshot.cap) or snapshot.cap == 0 or snapshot.cap > 200 then
        error("Ashoholic received an invalid hourly dungeon cap.")
    end
    return { cap = snapshot.cap, entries = CopyDungeonEntries(snapshot.entries, true), updatedAt = snapshot.updatedAt }
end

local function CopyDungeons(snapshot)
    RequireObservation(snapshot, "saved dungeons")
    if snapshot.held ~= nil and type(snapshot.held) ~= "boolean" then
        error("Ashoholic received an invalid dungeon limit flag.")
    end
    return { entries = CopyDungeonEntries(snapshot.entries, false), held = snapshot.held, updatedAt = snapshot.updatedAt }
end

function Data.SaveDungeonInfo(realmName, characterName, guid, hour, dungeons)
    local hourCopy, dungeonCopy = CopyDungeonHour(hour), CopyDungeons(dungeons)
    local character = RequireCharacter(realmName, characterName, guid, "dungeon information")
    local account = database.accounts[database.myAccountId]
    local replaceHour = not HasNewerObservation(account.dungeonHour, hourCopy, "hourly dungeons")
    local replaceDungeons = not HasNewerObservation(character.dungeons, dungeonCopy, "saved dungeons")
    if replaceHour then
        account.dungeonHour = hourCopy
    end
    if replaceDungeons then
        character.dungeons = dungeonCopy
    end
    if replaceHour or replaceDungeons then NotifyRosterChanged() end
end

local REWARD_FIELDS = { "ash", "shards", "copper", "artisan", "orbs", "xp" }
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
                    or item.name == "" or #item.name > RAIL_NAME_BYTES))
                or (item.icon ~= nil and (type(item.icon) ~= "string" or item.icon == "")) then
                error("Ashoholic received an invalid Call Board reward item.")
            end
            items[itemIndex] = { id = item.id, name = item.name, icon = item.icon }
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
            or (quest.objectives ~= nil and (type(quest.objectives) ~= "string" or #quest.objectives > 4096))
            or (quest.description ~= nil and (type(quest.description) ~= "string" or #quest.description > 4096))
            or (quest.featured ~= nil and type(quest.featured) ~= "boolean")
            or (quest.level ~= nil and (not IsNonNegativeInteger(quest.level) or quest.level > 80))
            or (quest.minLevel ~= nil and (not IsNonNegativeInteger(quest.minLevel) or quest.minLevel > 80))
            or (quest.maxLevel ~= nil and (not IsNonNegativeInteger(quest.maxLevel) or quest.maxLevel > 80))
            or (quest.outleveledAbove ~= nil and (not IsNonNegativeInteger(quest.outleveledAbove) or quest.outleveledAbove > 80))
            or (quest.payPct ~= nil and (not IsNonNegativeInteger(quest.payPct) or quest.payPct > 100))
            or (quest.poiArea ~= nil and not IsNonNegativeInteger(quest.poiArea))
            or (quest.zone ~= nil and (type(quest.zone) ~= "string"
                or quest.zone == "" or #quest.zone > RAIL_NAME_BYTES))
            -- Camp positions are world coordinates: they may be negative or fractional.
            or (quest.poiX ~= nil and not IsFiniteNumber(quest.poiX))
            or (quest.poiY ~= nil and not IsFiniteNumber(quest.poiY))
            or (quest.waystoneId ~= nil and not IsPositiveInteger(quest.waystoneId))
            or (quest.waystoneName ~= nil and (type(quest.waystoneName) ~= "string"
                or quest.waystoneName == "" or #quest.waystoneName > RAIL_NAME_BYTES))
            or (quest.waystoneKnown ~= nil and type(quest.waystoneKnown) ~= "boolean")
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
            local item = quest.rewards.item
            if item ~= nil then
                if type(item) ~= "table" or not IsPositiveInteger(item.id)
                    or (item.name ~= nil and (type(item.name) ~= "string"
                        or item.name == "" or #item.name > RAIL_NAME_BYTES))
                    or (item.icon ~= nil and (type(item.icon) ~= "string" or item.icon == ""))
                    or (item.count ~= nil and not IsPositiveInteger(item.count)) then
                    error("Ashoholic received an invalid Call Board reward item.")
                end
                rewards.item = { id = item.id, name = item.name, icon = item.icon, count = item.count }
            end
        end
        copy.quests[questId] = {
            title = quest.title, cadence = quest.cadence, done = quest.done,
            max = quest.max, state = quest.state, accountWide = quest.accountWide,
            category = quest.category, cost = quest.cost,
            rewards = rewards,
            objectives = quest.objectives, description = quest.description,
            featured = quest.featured, level = quest.level,
            minLevel = quest.minLevel, maxLevel = quest.maxLevel,
            outleveledAbove = quest.outleveledAbove, payPct = quest.payPct,
            poiArea = quest.poiArea, poiX = quest.poiX, poiY = quest.poiY,
            zone = quest.zone,
            waystoneId = quest.waystoneId, waystoneName = quest.waystoneName,
            waystoneKnown = quest.waystoneKnown,
        }
    end
    return copy
end

-- Live quest log progress of one character's Call Board contracts.
local function CopyQuestLog(snapshot)
    RequireObservation(snapshot, "quest log")
    local copy = { updatedAt = snapshot.updatedAt, quests = {} }
    for questId, entry in pairs(RequireTable(snapshot.quests, "quest log quests")) do
        if not IsPositiveInteger(questId) or type(entry) ~= "table"
            or (entry.gone ~= nil and entry.gone ~= true)
            or (entry.complete ~= nil and type(entry.complete) ~= "boolean")
            or (entry.objectives ~= nil and (type(entry.objectives) ~= "table" or #entry.objectives > 10)) then
            error("Ashoholic received an invalid quest log entry.")
        end
        local objectives
        if entry.objectives then
            objectives = {}
            for index, line in ipairs(entry.objectives) do
                if type(line) ~= "table" or type(line.text) ~= "string" or #line.text > 256
                    or (line.done ~= nil and type(line.done) ~= "boolean") then
                    error("Ashoholic received an invalid quest objective.")
                end
                objectives[index] = { text = line.text, done = line.done }
            end
        end
        copy.quests[questId] = { complete = entry.complete, gone = entry.gone, objectives = objectives }
    end
    return copy
end

local function SameQuestLog(left, right)
    for questId, entry in pairs(left) do
        local other = right[questId]
        if not other or entry.complete ~= other.complete or entry.gone ~= other.gone
            or #(entry.objectives or {}) ~= #(other.objectives or {}) then
            return false
        end
        for index, line in ipairs(entry.objectives or {}) do
            local otherLine = other.objectives[index]
            if line.text ~= otherLine.text or line.done ~= otherLine.done then return false end
        end
    end
    for questId in pairs(right) do
        if not left[questId] then return false end
    end
    return true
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

-- observed = { updatedAt, partial, quests = { [questId] = { complete, objectives } } }
-- is the character's whole visible quest log. Only quests on the saved Call
-- Board are kept. A saved quest that has left the log is marked gone, unless
-- the log was partial (a collapsed header hides its quests).
function Data.SaveCharacterQuestLog(realmName, characterName, guid, observed)
    local character = RequireCharacter(realmName, characterName, guid, "quest log")
    RequireObservation(observed, "quest log")
    local board = character.activities
    local previous = character.questLog
    if not board or HasNewerObservation(previous, observed, "quest log") then return end
    local quests = {}
    for questId in pairs(board.quests) do
        local seen = observed.quests[questId]
        local old = previous and previous.quests[questId]
        if seen then
            quests[questId] = seen
        elseif old then
            quests[questId] = observed.partial and old or { gone = true }
        end
    end
    local copy = CopyQuestLog({ updatedAt = observed.updatedAt, quests = quests })
    if previous then
        -- Unchanged progress only needs saving again when a newer board would
        -- otherwise override it.
        if previous.updatedAt >= board.updatedAt and SameQuestLog(previous.quests, copy.quests) then return end
    elseif not next(copy.quests) then
        return
    end
    character.questLog = copy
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
StoreInternal.CopyItemContainerSnapshot = CopyItemContainerSnapshot
StoreInternal.CopyGearSnapshot = CopyGearSnapshot
StoreInternal.CopyStatsSnapshot = CopyStatsSnapshot
StoreInternal.CopyTree = CopyTree
StoreInternal.CopyOptionalGroup = CopyOptionalGroup
StoreInternal.NotifyRosterChanged = NotifyRosterChanged
StoreInternal.InitialAccountName = InitialAccountName
StoreInternal.CopyRaidLocks = CopyRaidLocks
StoreInternal.CopyDungeonHour = CopyDungeonHour
StoreInternal.CopyDungeons = CopyDungeons
StoreInternal.CopyActivities = CopyActivities
StoreInternal.CopyQuestLog = CopyQuestLog
StoreInternal.CopyTrial = CopyTrial
StoreInternal.CopyAccountCurrencies = CopyAccountCurrencies
StoreInternal.CopyWarband = CopyWarband
StoreInternal.CopyAccountWarband = CopyAccountWarband
StoreInternal.CopyTorment = CopyTorment
StoreInternal.CopyRaids = CopyRaids
StoreInternal.CopyCharacterTrials = CopyCharacterTrials
