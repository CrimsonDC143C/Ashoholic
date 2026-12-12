--[[
================================================================================
 Data/StoreSync.lua - account sharing and conflict-safe merges
================================================================================

 This module owns the data-layer side of account sync. It validates complete
 packets, copies only approved contract fields, and merges observations by
 group timestamp. The public Data API stays the same for Sync/Transport.lua.
]]

local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local Store = Data._StoreInternal

if not Store then
    error("Ashoholic Data/StoreSync.lua loaded before Data/Store.lua.")
end

local Schema = Store.Schema
local POOL_CURRENCIES = Store.POOL_CURRENCIES
local PRESTIGE_FIELDS = Store.PRESTIGE_FIELDS
local CONTRACT_FIELDS = Store.CONTRACT_FIELDS
local ECHO_BUILD_FIELDS = Store.ECHO_BUILD_FIELDS
local RequireTable = Store.RequireTable
local IsNonNegativeNumber = Store.IsNonNegativeNumber
local IsNonNegativeInteger = Store.IsNonNegativeInteger
local RequireObservation = Store.RequireObservation
local RequireName = Store.RequireName
local CopyCharacterNotes = Store.CopyCharacterNotes
local NewerCharacterNote = Store.NewerCharacterNote
local CopyCharacterRevisions = Store.CopyCharacterRevisions
local NextCharacterRevision = Store.NextCharacterRevision
local CompareCharacterRevisions = Store.CompareCharacterRevisions
local CopyFields = Store.CopyFields
local CopyActivities = Store.CopyActivities
local CopyWarband = Store.CopyWarband
local CopyRaidLocks = Store.CopyRaidLocks
local CopyCharacterTrials = Store.CopyCharacterTrials
local CopyItemContainerSnapshot = Store.CopyItemContainerSnapshot
local CopyGearSnapshot = Store.CopyGearSnapshot
local CopyStatsSnapshot = Store.CopyStatsSnapshot
local InitialAccountName = Store.InitialAccountName

local BASIC_FIELDS = { "guid", "class", "level", "gold", "location", "updatedAt" }
local CURRENCY_FIELDS = {
    "ashSpendable", "ashBanked", "shardSpendable", "shardBanked",
    "essenceSpendable", "essenceBanked", "artisanSpendable", "artisanBanked", "updatedAt",
}

-- Presence is a session-only observation, not saved or included in sync.
local onlineSyncPeers, knownSyncPeers, responsiveSyncPeers = {}, {}, {}

local function CopyPresence(peers)
    if type(peers) ~= "table" then error("Ashoholic received invalid online sync peers.") end
    local copy = {}
    for key, online in pairs(peers) do
        if type(key) ~= "string" or key == "" or online ~= true then
            error("Ashoholic received an invalid online sync peer.")
        end
        copy[key] = true
    end
    return copy
end

local function PresenceChanged(previous, copy)
    for key in pairs(copy) do
        if not previous[key] then return true end
    end
    for key in pairs(previous) do
        if not copy[key] then return true end
    end
    return false
end

function Data.SetOnlineSyncPeers(peers, known)
    local copy = CopyPresence(peers)
    local knownCopy = CopyPresence(known or peers)
    local changed = PresenceChanged(onlineSyncPeers, copy) or PresenceChanged(knownSyncPeers, knownCopy)
    onlineSyncPeers, knownSyncPeers = copy, knownCopy
    if changed then Store.NotifyRosterChanged() end
end

function Data.SetResponsiveSyncPeers(peers)
    local copy = CopyPresence(peers)
    local changed = PresenceChanged(responsiveSyncPeers, copy)
    responsiveSyncPeers = copy
    if changed then Store.NotifyRosterChanged() end
end

function Data.IsKnownSyncPeer(key)
    return knownSyncPeers[key] == true
end

function Data.IsSyncPeerResponsive(key)
    return not knownSyncPeers[key] and responsiveSyncPeers[key] == true
end

function Data.IsSyncPeerOnline(key)
    return onlineSyncPeers[key] == true
end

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
    elseif group == "warbandItems" then
        return CopyItemContainerSnapshot(snapshot, "warbandItems")
    elseif group == "dungeonHour" then
        return Store.CopyDungeonHour(snapshot)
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
    elseif group == "equipment" then
        if not IsNonNegativeInteger(snapshot.itemLevel) or snapshot.itemLevel == 0 then
            error("Ashoholic received an invalid shared item level.")
        end
        return { itemLevel = snapshot.itemLevel, updatedAt = snapshot.updatedAt }
    elseif group == "gear" then
        return CopyGearSnapshot(snapshot)
    elseif group == "stats" then
        return CopyStatsSnapshot(snapshot)
    elseif group == "bags" or group == "keyring" or group == "personalBank" or group == "extendedBank" then
        return CopyItemContainerSnapshot(snapshot, group)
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
    elseif group == "dungeons" then
        return Store.CopyDungeons(snapshot)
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
    local database = Store.GetDatabase()
    if not database then error("Ashoholic cannot name an account before initialization.") end
    if accountId == database.myAccountId then return InitialAccountName() end
    return "Synced account " .. string.sub(accountId, -8)
end

function Data.GetLocalAccountId()
    local database = Store.GetDatabase()
    if not database then error("Ashoholic account identity requested before initialization.") end
    return database.myAccountId
end

function Data.GetSharedAccountNames()
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
    if not database then error("Ashoholic sync times were requested before Data.Initialize().") end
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
    local database = Store.GetDatabase()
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
        or packet.schemaVersion == 15 or packet.schemaVersion == 16
        or packet.schemaVersion == 17 or packet.schemaVersion == 18
        or packet.schemaVersion == 19 or packet.schemaVersion == 20 or packet.schemaVersion == 21
        or packet.schemaVersion == 22 or packet.schemaVersion == 23
        or packet.schemaVersion == 24 or packet.schemaVersion == 25
        or packet.schemaVersion == 26 or packet.schemaVersion == 27 or packet.schemaVersion == 28
        or packet.schemaVersion == 29 or packet.schemaVersion == 30
        or packet.schemaVersion == 31 or packet.schemaVersion == 32 or packet.schemaVersion == 33
        or packet.schemaVersion == 34 or packet.schemaVersion == 44 or packet.schemaVersion == 45 then
        local migrated = {
            schemaVersion = packet.schemaVersion,
            accounts = { imported = Store.CopyTree(packet.account) },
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
        local filtered = Store.CopyTree(incoming)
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
            local currentCharacter = Store.GetCurrentCharacter()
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
        Store.NotifyRosterChanged()
    end
    return changed
end

Store.CopySharedAccountNames = CopySharedAccountNames
Store.NewerAccountName = NewerAccountName
Store.DefaultAccountName = DefaultAccountName
Store.AccountSyncTimes = AccountSyncTimes
Store.AccountSyncTime = AccountSyncTime
