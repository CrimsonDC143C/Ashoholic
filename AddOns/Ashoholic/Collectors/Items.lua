--[[
================================================================================
 Collectors/Items.lua - observe carried items, personal bank items and gear
================================================================================

 WoW's container and equipment APIs describe only the currently logged-in
 character. This collector takes stable, read-only snapshots and hands them to
 Data/, which validates identity, item links and observation times before
 saving. It never uses, moves, equips, sells or deletes an item.

 The two matching scans reduce the chance of saving a transient slot update.
 An incomplete observation is retried and never replaces the last saved copy.
 Personal bank data is collected only while the bank is open.
]]

local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local CharacterCollector = addon.Collectors and addon.Collectors.Character
local Integration = addon.Integrations and addon.Integrations.ProjectEbonhold

if not Data or not CharacterCollector or not Integration then
    error("Ashoholic Collectors/Items.lua requires Data, Collectors/Character.lua, and Integrations/ProjectEbonhold.lua to load first.")
end

local ItemCollector = {}
addon.Collectors.Items = ItemCollector

local STABLE_DELAY = 0.25
local MAX_ATTEMPTS = 32
local ITEM_DETAIL_DELAY = 0.5
local ITEM_DETAIL_ATTEMPTS = 3
local MAX_ITEM_DETAIL_BATCH = 20
local pending = {}
local bankOpen = false
local itemDetailsJob
local pendingExtendedBank
local pendingExtendedAttempts = 0
local pendingExtendedElapsed = 0
local databaseReady = false
local bankDetailSession, bankDetailsPending = false, false
local bankDetailAttempts, bankDetailAttemptCount = {}, 0
local bankDetailTooltip
local pendingWarbandItems
local frame = CreateFrame("Frame")
local flagsTooltip

-- A real slot tooltip can establish binding; a generic link cannot. Reuse one
-- hidden tooltip and scan only items whose client metadata is already resolved.
local function ReadItemFlags(name, method, first, second)
    if not name then return nil end
    if not flagsTooltip then
        flagsTooltip = CreateFrame("GameTooltip", "AshoholicItemFlagsTooltip", UIParent, "GameTooltipTemplate")
    end
    if type(flagsTooltip[method]) ~= "function" or type(flagsTooltip.ClearLines) ~= "function"
        or type(flagsTooltip.NumLines) ~= "function" then return nil end
    flagsTooltip:SetOwner(UIParent, "ANCHOR_NONE")
    flagsTooltip:ClearLines()
    flagsTooltip[method](flagsTooltip, first, second)
    local title = _G["AshoholicItemFlagsTooltipTextLeft1"]
    if not title or title:GetText() ~= name or flagsTooltip:NumLines() < 1 then
        flagsTooltip:Hide()
        return nil
    end
    local unique, soulbound, complete = false, false, flagsTooltip:NumLines() <= 80
    for index = 2, math.min(80, flagsTooltip:NumLines()) do
        local line = _G["AshoholicItemFlagsTooltipTextLeft" .. index]
        local text = line and line:GetText()
        if text == nil or RETRIEVING_ITEM_INFO and text == RETRIEVING_ITEM_INFO then complete = false end
        if text then
            if ITEM_SOULBOUND and text == ITEM_SOULBOUND then soulbound = true end
            for _, marker in ipairs({ ITEM_UNIQUE or "", ITEM_UNIQUE_EQUIPPABLE or "" }) do
                if marker ~= "" and (text == marker or text:sub(1, #marker + 2) == marker .. " (") then
                    unique = true
                end
            end
        end
    end
    flagsTooltip:Hide()
    if not complete then
        if not unique then unique = nil end
        if not soulbound then soulbound = nil end
    end
    if not ITEM_UNIQUE and not ITEM_UNIQUE_EQUIPPABLE then unique = nil end
    if method == "SetHyperlink" or not ITEM_SOULBOUND then soulbound = nil end
    return unique, soulbound
end

-- Auction categories are client-provided labels; reading them sends no search request.
local function ReadAuctionCategories()
    if type(GetAuctionItemClasses) ~= "function" or type(GetAuctionItemSubClasses) ~= "function" then
        return nil, "The client auction item categories are unavailable."
    end
    local result, classes = {}, { GetAuctionItemClasses() }
    for index, name in ipairs(classes) do
        result[#result + 1] = { name = name, subclasses = { GetAuctionItemSubClasses(index) } }
    end
    return result
end

-- Resolving a raw link is only attempted in response to a modified click.
function ItemCollector.ResolveItemHyperlink(rawLink)
    if type(rawLink) ~= "string" then return nil end
    local _, link = GetItemInfo(rawLink)
    if type(link) ~= "string" then return nil end
    local original = string.match(rawLink, "(item:[^|]+)")
    local resolved = string.match(link, "|H(item:[^|]+)|h")
    if original == resolved then return link end
end

local function ItemDetails(link)
    -- The 5th GetItemInfo value (required level) is skipped on purpose:
    -- Project Ebonhold lets every level equip any gear.
    local name, _, quality, itemLevel, _, itemType, itemSubType, maxStack, equipLoc, icon = GetItemInfo(link)
    if not name then return nil end
    local unique = ReadItemFlags(name, "SetHyperlink", link)
    return {
        name = name, icon = icon, quality = quality, itemLevel = itemLevel,
        maxStack = maxStack, itemType = itemType, itemSubType = itemSubType, equipLoc = equipLoc,
        unique = unique,
    }
end

local function ItemRecord(link, count, icon)
    if not link then return nil end
    local itemId = tonumber(string.match(link, "item:(%d+)"))
    if not itemId or type(count) ~= "number" or count < 1 or count ~= math.floor(count) then
        return false
    end
    local name, _, quality, itemLevel, _, itemType, itemSubType, maxStack, equipLoc, itemIcon = GetItemInfo(link)
    return {
        itemId = itemId, count = count, link = link, name = name,
        icon = type(icon) == "string" and icon or itemIcon,
        quality = quality, itemLevel = itemLevel, maxStack = maxStack,
        itemType = itemType, itemSubType = itemSubType, equipLoc = equipLoc,
        itemInfoUpdatedAt = name and time() or nil,
    }
end

local function ReadContainerItemFlags(name, bag, slot)
    if not name then return nil end
    -- Wrath exposes main bank and keyring tooltip slots as inventory slots.
    local inventorySlot
    if bag == -1 then
        if type(BankButtonIDToInvSlotID) ~= "function" then return nil end
        inventorySlot = BankButtonIDToInvSlotID(slot, false)
    elseif bag == KEYRING_CONTAINER then
        if type(KeyRingButtonIDToInvSlotID) ~= "function" then return nil end
        inventorySlot = KeyRingButtonIDToInvSlotID(slot)
    else
        return ReadItemFlags(name, "SetBagItem", bag, slot)
    end
    if type(inventorySlot) ~= "number" or inventorySlot <= 0 then return nil end
    return ReadItemFlags(name, "SetInventoryItem", "player", inventorySlot)
end

local function ReadContainer(bag)
    local slots = GetContainerNumSlots(bag)
    if type(slots) ~= "number" or slots < 0 or slots > 256 or slots ~= math.floor(slots) then
        return nil
    end
    local freeSlots, bagType = GetContainerNumFreeSlots(bag)
    local container = {
        bag = bag,
        slots = slots,
        freeSlots = type(freeSlots) == "number" and freeSlots or nil,
        bagType = type(bagType) == "number" and bagType or nil,
        items = {},
    }
    if bag > 0 and type(ContainerIDToInventoryID) == "function" then
        local inventorySlot = ContainerIDToInventoryID(bag)
        if inventorySlot then
            container.bagItemId = GetInventoryItemID("player", inventorySlot)
            local icon = GetInventoryItemTexture("player", inventorySlot)
            if type(icon) == "string" then container.bagIcon = icon end
        end
    end
    for slot = 1, slots do
        local link = GetContainerItemLink(bag, slot)
        local texture, count = GetContainerItemInfo(bag, slot)
        if link then
            local item = ItemRecord(link, count, texture)
            if item == false then return nil end
            local unique, soulbound = ReadContainerItemFlags(item.name, bag, slot)
            table.insert(container.items, {
                slot = slot, itemId = item.itemId, count = item.count, link = item.link,
                name = item.name, icon = item.icon, quality = item.quality, itemLevel = item.itemLevel,
                maxStack = item.maxStack, itemType = item.itemType, itemSubType = item.itemSubType,
                equipLoc = item.equipLoc, itemInfoUpdatedAt = item.itemInfoUpdatedAt,
                unique = unique, soulbound = soulbound,
            })
        elseif texture then
            return nil
        end
    end
    return container
end

local function ReadContainerGroup(bags)
    local snapshot = { containers = {} }
    for _, bag in ipairs(bags) do
        local container = ReadContainer(bag)
        if not container then return nil end
        table.insert(snapshot.containers, container)
    end
    return snapshot
end

local function ReadBags()
    local bags = { 0 }
    for bag = 1, NUM_BAG_SLOTS do table.insert(bags, bag) end
    return ReadContainerGroup(bags)
end

local function ReadKeyring()
    local keyringBag = KEYRING_CONTAINER
    if type(keyringBag) ~= "number" then return nil end
    return ReadContainerGroup({ keyringBag })
end

local function ReadPersonalBank()
    if not bankOpen then return nil end
    local bankBags = { -1 }
    local firstBankBag = NUM_BAG_SLOTS + 1
    local lastBankBag = NUM_BAG_SLOTS + NUM_BANKBAGSLOTS
    for bag = firstBankBag, lastBankBag do table.insert(bankBags, bag) end
    return ReadContainerGroup(bankBags)
end

local function ReadGear()
    local snapshot = { slots = {} }
    for slot = 1, 19 do
        local link = GetInventoryItemLink("player", slot)
        local itemId = GetInventoryItemID("player", slot)
        if link then
            itemId = itemId or tonumber(string.match(link, "item:(%d+)"))
            if not itemId or not string.find(link, "item:" .. itemId .. ":", 1, true) then return nil end
            local name, _, quality, itemLevel, _, itemType, itemSubType, _, equipLoc, icon = GetItemInfo(link)
            local affix = Integration.GetItemAffix(link)
            local unique, soulbound = ReadItemFlags(name, "SetInventoryItem", "player", slot)
            table.insert(snapshot.slots, {
                slot = slot, itemId = itemId, link = link, name = name,
                icon = icon or GetInventoryItemTexture("player", slot), quality = quality,
                itemLevel = itemLevel,
                itemType = itemType, itemSubType = itemSubType, equipLoc = equipLoc,
                itemInfoUpdatedAt = name and time() or nil,
                affixName = affix and affix.name or nil, affixRank = affix and affix.rank or nil,
                affixState = affix and affix.state or nil,
                unique = unique, soulbound = soulbound,
            })
        elseif itemId then
            return nil
        end
    end
    return snapshot
end

local function IsStatNumber(value)
    return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function PutStat(values, section, field, value)
    if IsStatNumber(value) or type(value) == "string" then
        values[section] = values[section] or {}
        values[section][field] = value
    end
end

local function RoundedRange(minimum, maximum)
    if IsStatNumber(minimum) and IsStatNumber(maximum) then
        return math.floor(minimum) .. "-" .. math.ceil(maximum)
    end
end

local function ReadStats()
    local values = {}
    if type(UnitStat) == "function" then
        local names = { "Strength", "Agility", "Stamina", "Intellect", "Spirit" }
        for index, name in ipairs(names) do
            local base, effective = UnitStat("player", index)
            PutStat(values, "Base", name, effective or base)
        end
    end
    if type(UnitArmor) == "function" then
        local base, effective = UnitArmor("player")
        PutStat(values, "Base", "Armor", effective or base)
        PutStat(values, "Defenses", "Armor", effective or base)
    end
    if type(UnitDamage) == "function" then
        local minimum, maximum = UnitDamage("player")
        local range = RoundedRange(minimum, maximum)
        if range then values.Melee = values.Melee or {}; values.Melee.Damage = range end
    end
    if type(UnitAttackSpeed) == "function" then
        local mainHand, offHand = UnitAttackSpeed("player")
        if IsStatNumber(mainHand) then
            PutStat(values, "Melee", "Speed",
                IsStatNumber(offHand) and (string.format("%.2f / %.2f", mainHand, offHand))
                    or string.format("%.2f", mainHand))
        end
    end
    if type(UnitAttackPower) == "function" then
        local base, positive, negative = UnitAttackPower("player")
        if IsStatNumber(base) then PutStat(values, "Melee", "Power", base + (positive or 0) + (negative or 0)) end
    end
    if type(GetCombatRating) == "function" then
        if type(CR_HIT_MELEE) == "number" then PutStat(values, "Melee", "Hit", GetCombatRating(CR_HIT_MELEE)) end
        if type(CR_HIT_RANGED) == "number" then PutStat(values, "Ranged", "Hit", GetCombatRating(CR_HIT_RANGED)) end
        if type(CR_HIT_SPELL) == "number" then PutStat(values, "Spell", "Hit", GetCombatRating(CR_HIT_SPELL)) end
        if type(CR_HASTE_SPELL) == "number" then PutStat(values, "Spell", "Haste", GetCombatRating(CR_HASTE_SPELL)) end
        -- Match the ratings used by Project Ebonhold's character pane.
        local versatilityRating = type(CR_DEFENSE_SKILL) == "number" and CR_DEFENSE_SKILL or 2
        local masteryRating = type(CR_CRIT_TAKEN_SPELL) == "number" and CR_CRIT_TAKEN_SPELL or 17
        PutStat(values, "Defenses", "Versatility", GetCombatRating(versatilityRating))
        PutStat(values, "Defenses", "Mastery", GetCombatRating(masteryRating))
    end
    if type(GetCritChance) == "function" then PutStat(values, "Melee", "Crit", GetCritChance()) end
    if type(GetExpertise) == "function" then
        local mainHand, offHand = GetExpertise()
        if IsStatNumber(mainHand) then
            PutStat(values, "Melee", "Expertise", IsStatNumber(offHand)
                and (tostring(mainHand) .. " / " .. tostring(offHand)) or mainHand)
        end
    end
    if type(UnitRangedDamage) == "function" then
        local speed, minimum, maximum = UnitRangedDamage("player")
        local range = RoundedRange(minimum, maximum)
        if range then values.Ranged = values.Ranged or {}; values.Ranged.Damage = range end
        PutStat(values, "Ranged", "Speed", speed)
    end
    if type(UnitRangedAttackPower) == "function" then
        local base, positive, negative = UnitRangedAttackPower("player")
        if IsStatNumber(base) then PutStat(values, "Ranged", "Power", base + (positive or 0) + (negative or 0)) end
    end
    if type(GetRangedCritChance) == "function" then PutStat(values, "Ranged", "Crit", GetRangedCritChance()) end
    if type(GetSpellBonusDamage) == "function" then PutStat(values, "Spell", "Damage", GetSpellBonusDamage(2)) end
    if type(GetSpellBonusHealing) == "function" then PutStat(values, "Spell", "Healing", GetSpellBonusHealing()) end
    if type(GetSpellCritChance) == "function" then PutStat(values, "Spell", "Crit", GetSpellCritChance(2)) end
    if type(GetManaRegen) == "function" then
        local base, casting = GetManaRegen()
        if IsStatNumber(base) then
            PutStat(values, "Spell", "ManaRegen", IsStatNumber(casting)
                and (math.floor(base * 5) .. " / " .. math.floor(casting * 5)) or math.floor(base * 5))
        end
    end
    if type(GetDodgeChance) == "function" then PutStat(values, "Defenses", "Dodge", GetDodgeChance()) end
    if type(GetParryChance) == "function" then PutStat(values, "Defenses", "Parry", GetParryChance()) end
    if type(GetBlockChance) == "function" then PutStat(values, "Defenses", "Block", GetBlockChance()) end
    if type(UnitResistance) == "function" then
        local names = { "Holy", "Fire", "Nature", "Frost", "Shadow", "Arcane" }
        for index, name in ipairs(names) do
            local base, effective = UnitResistance("player", index)
            PutStat(values, "Resistances", name, effective or base)
        end
    end
    if not next(values) then return nil end
    return { kind = "latest", values = values }
end

local function Signature(snapshot)
    if not snapshot then return nil end
    local parts = {}
    if snapshot.values then
        for section, values in pairs(snapshot.values) do
            for name, value in pairs(values) do
                parts[#parts + 1] = section .. ":" .. name .. ":" .. tostring(value)
            end
        end
        table.sort(parts)
    elseif snapshot.containers then
        for _, container in ipairs(snapshot.containers) do
            parts[#parts + 1] = table.concat({
                container.bag, container.slots, container.freeSlots or "-",
                container.bagType or "-", container.bagItemId or "-", container.bagIcon or "-",
            }, ":")
            for _, item in ipairs(container.items) do
                parts[#parts + 1] = table.concat({
                    item.slot, item.itemId, item.count, #item.link, item.link,
                    item.name or "-", item.icon or "-", item.quality or "-",
                    item.itemLevel or "-", item.maxStack or "-",
                    item.itemType or "-", item.itemSubType or "-",
                    item.equipLoc or "-",
                }, ":")
            end
        end
    else
        for _, item in ipairs(snapshot.slots) do
            parts[#parts + 1] = table.concat({
                item.slot, item.itemId, #item.link, item.link, item.name or "-", item.icon or "-",
                item.quality or "-", item.itemLevel or "-",
                item.itemType or "-", item.itemSubType or "-",
                item.equipLoc or "-", item.affixState or "-", item.affixName or "-", item.affixRank or "-",
            }, ":")
        end
    end
    return table.concat(parts, "\031")
end

local function Observe(group)
    if group == "bags" then return ReadBags() end
    if group == "keyring" then return ReadKeyring() end
    if group == "personalBank" then return ReadPersonalBank() end
    if group == "gear" then return ReadGear() end
    if group == "stats" then return ReadStats() end
    error("Ashoholic cannot observe unknown item group " .. tostring(group) .. ".")
end

local function Save(group, snapshot)
    local realm, name, guid = CharacterCollector.Collect()
    if not realm then return false end
    snapshot.updatedAt = time()
    if group == "gear" then
        Data.SaveCharacterGear(realm, name, guid, snapshot)
    elseif group == "stats" then
        Data.SaveCharacterStats(realm, name, guid, snapshot)
    else
        Data.SaveCharacterItemContainers(realm, name, guid, group, snapshot)
    end
    return true
end

local function Schedule(group)
    if group == "personalBank" and not bankOpen then return end
    -- Repeated stat events must not restart an observation indefinitely.
    if group == "stats" and pending.stats then return end
    pending[group] = { elapsed = 0, attempts = 0, previous = nil }
    frame:Show()
end

-- Chat messages name each observed group in the selected language.
local GROUP_LABEL_KEYS = {
    bags = "chatGroupBags", keyring = "chatGroupKeyring", gear = "chatGroupGear",
    stats = "chatGroupStats", personalBank = "chatGroupPersonalBank",
}

local function Process(group, observation)
    observation.attempts = observation.attempts + 1
    local snapshot = Observe(group)
    local signature = Signature(snapshot)
    local problemKey = "chatProblemObservationUnstable"
    if signature and signature == observation.previous then
        if Save(group, snapshot) then return true end
        problemKey = "chatProblemIdentityUnavailable"
    end
    observation.previous = signature
    if observation.attempts >= MAX_ATTEMPTS then
        pending[group] = nil
        local Text = addon.Locale.Text
        local label = GROUP_LABEL_KEYS[group] and Text(GROUP_LABEL_KEYS[group]) or group
        print("Ashoholic: " .. Text("chatItemsRefreshFailed", { group = label, problem = Text(problemKey) }))
        return true
    end
    return false
end

function ItemCollector.Collect()
    Schedule("bags")
    Schedule("keyring")
    Schedule("gear")
    Schedule("stats")
    if bankOpen then Schedule("personalBank") end
end

ItemCollector.MAX_DETAIL_BATCH = MAX_ITEM_DETAIL_BATCH

local function ReportItemDetails(job, done, cancelled)
    if job.callback then
        job.callback({
            done = done,
            cancelled = cancelled or false,
            total = #job.links,
            completed = job.index - 1,
            resolved = job.resolved,
            unresolved = job.unresolved,
        })
    end
end

local function FinishItemDetails(cancelled)
    local job = itemDetailsJob
    if not job then return end
    itemDetailsJob = nil
    if GameTooltip:IsOwned(job.owner) then GameTooltip:Hide() end
    ReportItemDetails(job, true, cancelled)
    if not next(pending) and not bankDetailsPending and not (databaseReady and pendingExtendedBank) then frame:Hide() end
end

local function StartNextItemDetail(job)
    job.index = job.index + 1
    job.attempts = 0
    job.elapsed = 0
    if job.index > #job.links then
        FinishItemDetails(false)
        return
    end
    ReportItemDetails(job, false, false)
end

local function ProcessItemDetails(job)
    local link = job.links[job.index]
    local details = ItemDetails(link)
    if details then
        Data.SaveItemDetails(link, details)
        job.resolved = job.resolved + 1
        StartNextItemDetail(job)
        return
    end

    job.attempts = job.attempts + 1
    if job.attempts > ITEM_DETAIL_ATTEMPTS then
        job.unresolved = job.unresolved + 1
        StartNextItemDetail(job)
        return
    end
    if job.bankSession then
        if not bankDetailTooltip then
            bankDetailTooltip = CreateFrame("GameTooltip", "AshoholicBankDetailTooltip", UIParent, "GameTooltipTemplate")
        end
        bankDetailTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        bankDetailTooltip:SetHyperlink(link)
        bankDetailTooltip:Hide()
    else
        GameTooltip:SetOwner(job.owner, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(link)
        GameTooltip:Show()
    end
    job.elapsed = 0
end

function ItemCollector.IsItemDetailsLoading()
    return itemDetailsJob ~= nil
end

function ItemCollector.RequestItemDetails(links, owner, callback)
    if itemDetailsJob then error("Ashoholic is already loading item details.") end
    if type(links) ~= "table" or type(callback) ~= "function" then
        error("Ashoholic item detail requests need item links and a progress callback.")
    end
    local linkCount = 0
    for index in pairs(links) do
        if type(index) ~= "number" or index < 1 or index ~= math.floor(index) then
            error("Ashoholic received an invalid item detail list.")
        end
        linkCount = linkCount + 1
    end
    for index = 1, linkCount do
        if rawget(links, index) == nil then
            error("Ashoholic received an invalid item detail list.")
        end
    end

    local uniqueLinks, seen = {}, {}
    for _, link in ipairs(links) do
        if type(link) ~= "string" or not string.match(link, "item:%d+") then
            error("Ashoholic received an invalid item link for detail loading.")
        end
        if not seen[link] then
            seen[link] = true
            uniqueLinks[#uniqueLinks + 1] = link
            if #uniqueLinks > MAX_ITEM_DETAIL_BATCH then
                error("Ashoholic item detail batches are limited to " .. MAX_ITEM_DETAIL_BATCH .. " distinct items.")
            end
        end
    end
    if #uniqueLinks == 0 then return 0 end
    itemDetailsJob = {
        links = uniqueLinks, owner = owner or UIParent, callback = callback,
        index = 1, attempts = 0, elapsed = 0, resolved = 0, unresolved = 0,
    }
    ReportItemDetails(itemDetailsJob, false, false)
    frame:Show()
    return #uniqueLinks
end

function ItemCollector.CancelItemDetails()
    if not itemDetailsJob then return false end
    FinishItemDetails(true)
    return true
end

function ItemCollector.IsBankDetailSessionEnabled()
    return bankDetailSession
end

function ItemCollector.SetBankDetailSessionEnabled(enabled)
    bankDetailSession = enabled == true
    bankDetailsPending = bankDetailSession
    if not bankDetailSession and itemDetailsJob and itemDetailsJob.bankSession then
        ItemCollector.CancelItemDetails()
    end
    if bankDetailSession then frame:Show() end
end

local function StartBankDetails()
    bankDetailsPending = false
    local links, seen = {}, {}
    local function Add(snapshot)
        for _, container in ipairs(snapshot and snapshot.containers or {}) do
            for _, item in ipairs(container.items) do
                if (not item.name or not item.icon or not item.itemType or not item.maxStack)
                    and not bankDetailAttempts[item.link] and not seen[item.link]
                    and #links < MAX_ITEM_DETAIL_BATCH then
                    links[#links + 1], seen[item.link] = item.link, true
                end
            end
        end
    end
    for _, account in ipairs(Data.GetRoster()) do
        if account.isCurrent then
            Add(account.warbandItems)
            for _, character in ipairs(account.characters) do Add(character.extendedBank) end
        end
    end
    if #links == 0 then return end
    if bankDetailAttemptCount + #links > 1000 then
        bankDetailSession = false
        print("Ashoholic: " .. addon.Locale.Text("chatBankDetailLimit"))
        return
    end
    for _, link in ipairs(links) do
        bankDetailAttempts[link] = true
        bankDetailAttemptCount = bankDetailAttemptCount + 1
    end
    ItemCollector.RequestItemDetails(links, UIParent, function(progress)
        if progress.done then
            bankDetailsPending = bankDetailSession
            if progress.unresolved > 0 then
                print("Ashoholic: " .. addon.Locale.Text("chatBankDetailsUnresolved",
                    { count = progress.unresolved }))
            end
        end
    end)
    itemDetailsJob.bankSession = true
end

local function TrySaveExtendedBank(snapshot)
    if not databaseReady then return false end
    local realm, name, guid = CharacterCollector.Collect()
    if not realm then return false end
    -- Keep the packet's observation time even if we had to wait to save it.
    Data.SaveCharacterItemContainers(realm, name, guid, "extendedBank", snapshot)
    bankDetailsPending = bankDetailSession
    if bankDetailSession then frame:Show() end
    return true
end

local function SaveExtendedBank(snapshot)
    if TrySaveExtendedBank(snapshot) then
        pendingExtendedBank = nil
        return true
    end
    pendingExtendedBank = snapshot
    pendingExtendedAttempts = 0
    pendingExtendedElapsed = 0
    if databaseReady then frame:Show() end
    return true
end

Integration.WatchExtendedBank(SaveExtendedBank)
Integration.WatchExtendedBank(function(snapshot)
    if databaseReady then
        Data.SaveAccountWarbandItems(snapshot)
        bankDetailsPending = bankDetailSession
        if bankDetailSession then frame:Show() end
    else
        pendingWarbandItems = snapshot
    end
    return true
end, 1)

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("BAG_UPDATE")
frame:RegisterEvent("BANKFRAME_OPENED")
frame:RegisterEvent("BANKFRAME_CLOSED")
frame:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
frame:RegisterEvent("UNIT_INVENTORY_CHANGED")
frame:RegisterEvent("UNIT_AURA")
frame:RegisterEvent("UNIT_STATS")
frame:RegisterEvent("UNIT_ATTACK_SPEED")
frame:RegisterEvent("UNIT_RESISTANCES")
frame:RegisterEvent("PLAYER_DAMAGE_DONE_MODS")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_LOGIN" then
        databaseReady = true
        Data.SetAuctionCategories(ReadAuctionCategories())
        if pendingExtendedBank then SaveExtendedBank(pendingExtendedBank) end
        if pendingWarbandItems then
            local snapshot = pendingWarbandItems
            pendingWarbandItems = nil
            Data.SaveAccountWarbandItems(snapshot)
        end
    end
    if event == "BANKFRAME_OPENED" then
        bankOpen = true
        Schedule("personalBank")
        return
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
        pending.personalBank = nil
        return
    elseif event == "PLAYERBANKSLOTS_CHANGED" then
        if bankOpen then Schedule("personalBank") end
        return
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        Schedule("gear")
        Schedule("stats")
        return
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if unit == "player" then Schedule("gear"); Schedule("stats") end
        return
    elseif event == "UNIT_AURA" or event == "UNIT_STATS" or event == "UNIT_ATTACK_SPEED"
        or event == "UNIT_RESISTANCES" then
        if unit == "player" then Schedule("stats") end
        return
    elseif event == "PLAYER_DAMAGE_DONE_MODS" then
        Schedule("stats")
        return
    elseif event == "PLAYER_LOGOUT" then
        local snapshot = ReadStats()
        if snapshot then Save("stats", snapshot) end
        return
    elseif event == "BAG_UPDATE" then
        Schedule("bags")
        Schedule("keyring")
        if bankOpen then Schedule("personalBank") end
        return
    end
    ItemCollector.Collect()
end)

frame:SetScript("OnUpdate", function(self, elapsed)
    local active = false
    if bankDetailsPending and not itemDetailsJob then StartBankDetails() end
    if databaseReady and pendingExtendedBank then
        pendingExtendedElapsed = pendingExtendedElapsed + elapsed
        if pendingExtendedElapsed >= STABLE_DELAY then
            pendingExtendedElapsed = 0
            pendingExtendedAttempts = pendingExtendedAttempts + 1
            if TrySaveExtendedBank(pendingExtendedBank) then
                pendingExtendedBank = nil
            elseif pendingExtendedAttempts >= MAX_ATTEMPTS then
                pendingExtendedBank = nil
                print("Ashoholic: " .. addon.Locale.Text("chatExtendedBankSaveFailed"))
            else
                active = true
            end
        else
            active = true
        end
    end
    for group, observation in pairs(pending) do
        observation.elapsed = observation.elapsed + elapsed
        if observation.elapsed >= STABLE_DELAY then
            observation.elapsed = 0
            local finished = Process(group, observation)
            if finished then pending[group] = nil end
        end
        if pending[group] then active = true end
    end
    if itemDetailsJob then
        itemDetailsJob.elapsed = itemDetailsJob.elapsed + elapsed
        if itemDetailsJob.elapsed >= ITEM_DETAIL_DELAY then
            ProcessItemDetails(itemDetailsJob)
        end
        if itemDetailsJob then active = true end
    end
    if not active and not bankDetailsPending then self:Hide() end
end)

frame:Hide()
