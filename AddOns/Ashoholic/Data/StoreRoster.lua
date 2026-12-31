--[[
================================================================================
 Data/StoreRoster.lua - diagnostic and display-safe roster projections
================================================================================

 The UI reads these copied projections through the public Data API. This
 module never returns saved records themselves to callers.
]]

local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local Store = Data._StoreInternal

if not Store then
    error("Ashoholic Data/StoreRoster.lua loaded before Data/Store.lua.")
end

local Schema = Store.Schema
local PRESTIGE_FIELDS = Store.PRESTIGE_FIELDS
local CONTRACT_FIELDS = Store.CONTRACT_FIELDS
local ECHO_BUILD_FIELDS = Store.ECHO_BUILD_FIELDS
local RequireTable = Store.RequireTable
local IsNonNegativeInteger = Store.IsNonNegativeInteger
local CopyCharacterNotes = Store.CopyCharacterNotes
local CopyOptionalGroup = Store.CopyOptionalGroup
local CopyAccountCurrencies = Store.CopyAccountCurrencies
local CopyAccountWarband = Store.CopyAccountWarband
local CopyTorment = Store.CopyTorment
local CopyRaids = Store.CopyRaids
local CopyActivities = Store.CopyActivities
local CopyCharacterTrials = Store.CopyCharacterTrials
local AccountSyncTime = Store.AccountSyncTime
local auctionCategories, auctionCategoryError

function Data.SetAuctionCategories(categories, problem)
    auctionCategories, auctionCategoryError = categories, problem
end

function Data.GetAuctionCategories()
    if auctionCategories then return Store.CopyTree(auctionCategories) end
    return nil, auctionCategoryError or "Client auction categories have not been collected yet."
end

-- A deliberately small diagnostic view. Never return identifiers, free text,
-- balances, exact observation times or the saved records themselves.
function Data.GetDiagnosticsSummary()
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
    if not database then
        error("Ashoholic roster was requested before Data.Initialize().")
    end
    local currentCharacter = Store.GetCurrentCharacter()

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
            warbandItems = account.warbandItems
                and Store.CopyItemContainerSnapshot(account.warbandItems, "warbandItems"),
            dungeonHour = account.dungeonHour and Store.CopyDungeonHour(account.dungeonHour),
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
                        local equipment, board = character.equipment, character.activities
                        local gearIsNewer = equipment and (not board or not board.equippedItemLevel
                            or equipment.updatedAt >= board.updatedAt)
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
                            itemLevel = gearIsNewer and equipment.itemLevel or board and board.equippedItemLevel,
                            itemLevelUpdatedAt = gearIsNewer and equipment.updatedAt
                                or board and board.equippedItemLevel and board.updatedAt,
                            itemLevelSource = gearIsNewer and "Equipped gear"
                                or board and board.equippedItemLevel and "Call Board",
                            gear = character.gear and Store.CopyGearSnapshot(character.gear),
                            stats = character.stats and Store.CopyStatsSnapshot(character.stats),
                            bags = character.bags and Store.CopyItemContainerSnapshot(character.bags, "bags"),
                            keyring = character.keyring and Store.CopyItemContainerSnapshot(character.keyring, "keyring"),
                            personalBank = character.personalBank
                                and Store.CopyItemContainerSnapshot(character.personalBank, "personal bank"),
                            extendedBank = character.extendedBank
                                and Store.CopyItemContainerSnapshot(character.extendedBank, "extended bank"),
                            runAsh = run and run.soulAsh,
                            runShards = run and run.soulShards,
                            runUpdatedAt = run and run.updatedAt,
                            contracts = CopyOptionalGroup(character, "contracts", CONTRACT_FIELDS),
                            echoBuild = CopyOptionalGroup(character, "echoBuild", ECHO_BUILD_FIELDS),
                            torment = CopyTorment(character, account),
                            raids = CopyRaids(character),
                            dungeons = character.dungeons and Store.CopyDungeons(character.dungeons),
                            activities = character.activities and CopyActivities(character.activities),
                            questLog = character.questLog and Store.CopyQuestLog(character.questLog),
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

