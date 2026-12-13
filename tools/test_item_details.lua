-- Focused Lua 5.1 checks for user-triggered item metadata loading.
local environment = setmetatable({}, { __index = _G })
environment._G = environment

local frames, savedDetails, itemInfo, hyperlinkRequests = {}, {}, {}, {}
local methods = {}
function methods:SetOwner(owner) self.owner = owner end
function methods:SetHyperlink(link) hyperlinkRequests[#hyperlinkRequests + 1] = link end

function methods:RegisterEvent() end
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end

function environment.CreateFrame()
    local frame = setmetatable({ scripts = {}, shown = false }, { __index = methods })
    frames[#frames + 1] = frame
    return frame
end

function environment.GetItemInfo(link)
    local details = itemInfo[link]
    if not details then return nil end
    return details.name, nil, details.quality, details.itemLevel, nil,
        details.itemType, details.itemSubType, details.maxStack, details.equipLoc, details.icon
end

environment.UIParent = {}
environment.GameTooltip = {
    SetOwner = function(self, owner) self.owner = owner end,
    SetHyperlink = function(self, link) hyperlinkRequests[#hyperlinkRequests + 1] = link end,
    Show = function(self) self.shown = true end,
    Hide = function(self) self.shown = false end,
    IsOwned = function(self, owner) return self.owner == owner end,
}

local addon = {
    Data = {
        SaveItemDetails = function(link, details)
            savedDetails[link] = details
            return 1
        end,
    },
    Collectors = { Character = {} },
    Integrations = { ProjectEbonhold = { WatchExtendedBank = function() return true end } },
}
environment.Ashoholic = addon

-- Chat messages come from the English dictionary.
for _, path in ipairs({ "AddOns/Ashoholic/Localization/Locale.lua", "AddOns/Ashoholic/Localization/enUS.lua" }) do
    local localeChunk = assert(loadfile(path))
    setfenv(localeChunk, environment)
    localeChunk("Ashoholic")
end

local chunk = assert(loadfile("AddOns/Ashoholic/Collectors/Items.lua"))
setfenv(chunk, environment)
chunk("Ashoholic")

local collector = addon.Collectors.Items
local frame = frames[1]
local owner = {}
local finalProgress
local links = { "item:100", "item:100" }
assert(not collector.IsItemDetailsLoading(), "No lookup should be active initially.")
assert(collector.RequestItemDetails(links, owner, function(progress)
    if progress.done then finalProgress = progress end
end) == 1, "Duplicate links should be loaded once.")
assert(collector.IsItemDetailsLoading(), "A queued lookup must report that loading is active.")
assert(#hyperlinkRequests == 0, "Requesting a batch must not query before an update.")
frame.scripts.OnUpdate(frame, 0.5)
assert(#hyperlinkRequests == 1 and hyperlinkRequests[1] == "item:100",
    "An explicit request should issue a paced cache query.")
itemInfo["item:100"] = {
    name = "Resolved item", quality = 3, itemLevel = 42, maxStack = 1,
    itemType = "Armor", itemSubType = "Cloth", equipLoc = "INVTYPE_HEAD", icon = "icon",
}
frame.scripts.OnUpdate(frame, 0.5)
assert(savedDetails["item:100"].name == "Resolved item", "Resolved metadata should use the Data API.")
assert(finalProgress and finalProgress.done and finalProgress.resolved == 1,
    "The callback should report the resolved batch.")
assert(not collector.IsItemDetailsLoading(), "Finishing a lookup must clear its active state.")

local tooMany = {}
for index = 1, collector.MAX_DETAIL_BATCH + 1 do
    tooMany[index] = "item:" .. tostring(1000 + index)
end
assert(not pcall(collector.RequestItemDetails, tooMany, owner, function() end),
    "Distinct-item batches must respect the configured cap.")
assert(not pcall(collector.RequestItemDetails, { [1] = "item:1", [3] = "item:3" }, owner, function() end),
    "Sparse input lists must be rejected.")

local unresolvedProgress
collector.RequestItemDetails({ "item:200" }, owner, function(progress)
    if progress.done then unresolvedProgress = progress end
end)
for _ = 1, 4 do frame.scripts.OnUpdate(frame, 0.5) end
assert(unresolvedProgress and unresolvedProgress.unresolved == 1,
    "Items still missing after the retry limit should be reported unresolved.")
assert(#hyperlinkRequests == 4, "An unresolved item should receive only the bounded number of queries.")

local cancelledProgress
collector.RequestItemDetails({ "item:300" }, owner, function(progress)
    if progress.done then cancelledProgress = progress end
end)
frame.scripts.OnUpdate(frame, 0.5)
assert(collector.CancelItemDetails(), "An active batch should be cancellable.")
assert(not collector.IsItemDetailsLoading(), "Cancelling a lookup must clear its active state.")
assert(cancelledProgress and cancelledProgress.cancelled and not environment.GameTooltip.shown,
    "Cancellation should be reported and hide only the owned tooltip.")

local bagIcon, savedBags = "first-bag-icon", nil
environment.NUM_BAG_SLOTS, environment.KEYRING_CONTAINER = 1, -2
environment.GetContainerNumSlots = function(bag) return bag == 1 and 2 or 0 end
environment.GetContainerNumFreeSlots = function(bag) return bag == 1 and 2 or 0, 0 end
environment.ContainerIDToInventoryID = function(bag) return bag + 20 end
environment.GetInventoryItemID = function() return 123 end
environment.GetInventoryItemTexture = function() return bagIcon end
environment.GetContainerItemLink = function() return nil end
environment.GetContainerItemInfo = function() return nil end
environment.time = function() return 1000 end
addon.Collectors.Character.Collect = function() return "Realm", "Hero", "guid" end
addon.Data.SaveCharacterItemContainers = function(_, _, _, group, snapshot)
    if group == "bags" then savedBags = snapshot end
end
frame.scripts.OnEvent(frame, "BAG_UPDATE")
frame.scripts.OnUpdate(frame, 0.25)
bagIcon = "second-bag-icon"
frame.scripts.OnUpdate(frame, 0.25)
assert(not savedBags, "A changing equipped-bag icon must prevent a stable scan.")
frame.scripts.OnUpdate(frame, 0.25)
assert(savedBags and savedBags.containers[2].bagIcon == "second-bag-icon",
    "Stable bag scans must save the observed equipped-bag texture.")

local bankItem = { link = "item:900:0", itemId = 900, count = 1 }
local bankSnapshot = { containers = { { bag = 0, slots = 2, items = { bankItem } } } }
addon.Data.GetRoster = function()
    return { { isCurrent = true, warbandItems = bankSnapshot, characters = {
        { extendedBank = bankSnapshot },
    } } }
end
local before = #hyperlinkRequests
frame.scripts.OnUpdate(frame, 0.5)
assert(#hyperlinkRequests == before and not collector.IsBankDetailSessionEnabled(),
    "Bank detail sessions must start disabled.")
collector.SetBankDetailSessionEnabled(true)
for _ = 1, 5 do frame.scripts.OnUpdate(frame, 0.5) end
assert(#hyperlinkRequests == before + 3,
    "A session must deduplicate bank links and bound retries.")
for _ = 1, 5 do frame.scripts.OnUpdate(frame, 0.5) end
assert(#hyperlinkRequests == before + 3,
    "Unresolved bank links must not enter an endless retry loop.")
bankItem.link = "item:901:0"
collector.SetBankDetailSessionEnabled(true)
frame.scripts.OnUpdate(frame, 0.5)
assert(#hyperlinkRequests == before + 4, "An authorized session must load newly observed bank links.")
collector.SetBankDetailSessionEnabled(false)
for _ = 1, 5 do frame.scripts.OnUpdate(frame, 0.5) end
assert(#hyperlinkRequests == before + 4 and not collector.IsBankDetailSessionEnabled(),
    "Stopping the session must cancel its background requests.")
bankSnapshot.containers[1].items = {}
for index = 1, 21 do
    local link = "item:" .. (1000 + index) .. ":0"
    bankSnapshot.containers[1].items[index] = { link = link }
    itemInfo[link] = {
        name = "Cached bank item", icon = "icon", itemType = "Trade Goods", maxStack = 20,
    }
end
collector.SetBankDetailSessionEnabled(true)
for _ = 1, 20 do frame.scripts.OnUpdate(frame, 0.5) end
assert(frame.shown and savedDetails["item:1020:0"] and not savedDetails["item:1021:0"],
    "Finishing a batch must leave the collector running for queued bank details.")
frame.scripts.OnUpdate(frame, 0.5)
assert(savedDetails["item:1021:0"], "Session loading must continue into the next bounded batch.")
collector.SetBankDetailSessionEnabled(false)

-- Enable real-tooltip-shaped evidence after the existing request-count checks.
local tooltipLines
local function Tooltip(lines)
    tooltipLines = lines
    for index = 1, 4 do
        local text = lines[index]
        environment["AshoholicItemFlagsTooltipTextLeft" .. index] = { GetText = function() return text end }
    end
end
function methods:ClearLines() tooltipLines = {} end
function methods:NumLines() return #tooltipLines end
function methods:SetBagItem(_, slot)
    if slot == 1 then Tooltip({ "Hearthstone", "Soulbound", "Unique" })
    else Tooltip({ "Mining Pick", "Tool" }) end
end
environment.ITEM_SOULBOUND, environment.ITEM_UNIQUE, environment.ITEM_UNIQUE_EQUIPPABLE = "Soulbound", "Unique", "Unique-Equipped"
environment.NUM_BAG_SLOTS = 0
environment.GetContainerNumSlots = function(bag) return bag == 0 and 2 or 0 end
environment.GetContainerNumFreeSlots = function() return 0, 0 end
local firstLink, secondLink = "item:6948:0", "item:2901:0"
itemInfo[firstLink] = { name = "Hearthstone", itemType = "Miscellaneous" }
itemInfo[secondLink] = { name = "Mining Pick", itemType = "Miscellaneous" }
environment.GetContainerItemLink = function(_, slot) return slot == 1 and firstLink or secondLink end
environment.GetContainerItemInfo = function() return "icon", 1 end
local passiveRequests = #hyperlinkRequests
frame.scripts.OnEvent(frame, "BAG_UPDATE")
frame.scripts.OnUpdate(frame, 0.25); frame.scripts.OnUpdate(frame, 0.25)
local bound, unbound = savedBags.containers[1].items[1], savedBags.containers[1].items[2]
assert(bound.unique == true and bound.soulbound == true and unbound.unique == false and unbound.soulbound == false,
    "Complete slot tooltips must preserve both positive and negative observations.")
assert(#hyperlinkRequests == passiveRequests, "Passive slot flag scans must not issue generic item-cache requests.")
local savedGear
function methods:SetInventoryItem(_, slot) self:SetBagItem(0, slot) end
environment.GetInventoryItemLink = function(_, slot)
    if slot == 1 then return firstLink elseif slot == 2 then return secondLink end
end
environment.GetInventoryItemID = function(_, slot)
    if slot == 1 then return 6948 elseif slot == 2 then return 2901 end
end
addon.Integrations.ProjectEbonhold.GetItemAffix = function() return nil end
addon.Data.SaveCharacterGear = function(_, _, _, snapshot) savedGear = snapshot end
frame.scripts.OnEvent(frame, "PLAYER_EQUIPMENT_CHANGED")
frame.scripts.OnUpdate(frame, 0.25); frame.scripts.OnUpdate(frame, 0.25)
assert(savedGear.slots[1].soulbound == true and savedGear.slots[2].soulbound == false,
    "Equipment binding must come from its real inventory-slot tooltip.")

local savedKeyring, savedPersonalBank
addon.Data.SaveCharacterItemContainers = function(_, _, _, group, snapshot)
    if group == "bags" then savedBags = snapshot end
    if group == "keyring" then savedKeyring = snapshot end
    if group == "personalBank" then savedPersonalBank = snapshot end
end
environment.NUM_BANKBAGSLOTS = 0
environment.GetContainerNumSlots = function(bag) return bag == 0 and 2 or 1 end
environment.GetContainerItemLink = function(bag, slot)
    if bag == -1 or (bag == 0 and slot == 1) then return firstLink end
    return secondLink
end
environment.BankButtonIDToInvSlotID = function(slot, isBag)
    assert(slot == 1 and not isBag)
    return 39
end
environment.KeyRingButtonIDToInvSlotID = function(slot)
    assert(slot == 1)
    return 86
end
function methods:SetBagItem(bag, slot)
    assert(bag == 0, "Main bank and keyring items must not use the bag tooltip API.")
    if slot == 1 then Tooltip({ "Hearthstone", "Soulbound", "Unique" })
    else Tooltip({ "Mining Pick", "Tool" }) end
end
function methods:SetInventoryItem(unit, slot)
    assert(unit == "player")
    if slot == 39 then Tooltip({ "Hearthstone", "Soulbound", "Unique" })
    elseif slot == 86 then Tooltip({ "Mining Pick", "Tool" })
    else self:SetBagItem(0, slot) end
end
frame.scripts.OnEvent(frame, "BANKFRAME_OPENED")
frame.scripts.OnEvent(frame, "BAG_UPDATE")
frame.scripts.OnUpdate(frame, 0.25); frame.scripts.OnUpdate(frame, 0.25)
local mainBankItem = savedPersonalBank.containers[1].items[1]
local keyringItem = savedKeyring.containers[1].items[1]
assert(mainBankItem.unique == true and mainBankItem.soulbound == true
    and keyringItem.unique == false and keyringItem.soulbound == false,
    "Main bank and keyring flags must come from their converted inventory slots.")
environment.KeyRingButtonIDToInvSlotID = nil
frame.scripts.OnEvent(frame, "BAG_UPDATE")
frame.scripts.OnUpdate(frame, 0.25); frame.scripts.OnUpdate(frame, 0.25)
keyringItem = savedKeyring.containers[1].items[1]
assert(keyringItem.unique == nil and keyringItem.soulbound == nil and #hyperlinkRequests == passiveRequests,
    "Without the slot API, leave flags unknown without making a generic item-cache request.")
frame.scripts.OnEvent(frame, "BANKFRAME_CLOSED")

environment.ITEM_SOULBOUND, environment.ITEM_UNIQUE, environment.ITEM_UNIQUE_EQUIPPABLE = nil, nil, nil
frame.scripts.OnEvent(frame, "BAG_UPDATE")
frame.scripts.OnUpdate(frame, 0.25); frame.scripts.OnUpdate(frame, 0.25)
assert(savedBags.containers[1].items[1].unique == nil and savedBags.containers[1].items[1].soulbound == nil,
    "Missing localized tooltip markers must leave flags unknown.")
environment.ITEM_SOULBOUND, environment.ITEM_UNIQUE = "Soulbound", "Unique"
function methods:SetHyperlink(link)
    hyperlinkRequests[#hyperlinkRequests + 1] = link
    Tooltip({ itemInfo[link].name, "Soulbound", "Unique" })
end
collector.RequestItemDetails({ firstLink }, owner, function() end)
frame.scripts.OnUpdate(frame, 0.5)
assert(savedDetails[firstLink].unique == true and savedDetails[firstLink].soulbound == nil,
    "A generic-link tooltip may establish uniqueness, never instance binding.")
function methods:SetHyperlink(link)
    hyperlinkRequests[#hyperlinkRequests + 1] = link
    Tooltip({ itemInfo[link].name, "Tool" })
end
collector.RequestItemDetails({ secondLink }, owner, function() end)
frame.scripts.OnUpdate(frame, 0.5)
assert(savedDetails[secondLink].unique == false, "Explicit detail loading must preserve negative uniqueness.")

local savedStats
addon.Data.SaveCharacterStats = function(_, _, _, snapshot) savedStats = snapshot end
environment.UnitStat = function(_, index) return index, index + 10 end
environment.UnitAttackSpeed = function() return 1.25, 1.75 end
environment.GetExpertise = function() return 12, 8 end
environment.GetManaRegen = function() return 10, 4 end
environment.CR_DEFENSE_SKILL, environment.CR_CRIT_TAKEN_SPELL = 2, 17
environment.CR_CRIT_TAKEN_MELEE, environment.CR_CRIT_TAKEN_RANGED = 15, 16
environment.GetCombatRating = function(index)
    return ({ [2] = 296, [15] = 10, [16] = 20, [17] = 263 })[index]
end
-- Frequent events must not continually discard the first stable observation.
for _ = 1, 8 do
    frame.scripts.OnEvent(frame, "UNIT_STATS", "player")
    frame.scripts.OnUpdate(frame, 0.1)
end
assert(savedStats and savedStats.values.Base.Strength == 11,
    "Repeated stat events must still produce a stable snapshot.")
assert(savedStats.values.Melee.Speed == "1.25 / 1.75"
    and savedStats.values.Melee.Expertise == "12 / 8"
    and savedStats.values.Spell.ManaRegen == "50 / 20",
    "Formatted stat values must survive collection.")
assert(savedStats.values.Defenses.Versatility == 296 and savedStats.values.Defenses.Mastery == 263,
    "Ebonhold ratings must use defense rating and spell crit-taken rating, not defense skill or minimum resilience.")
environment.GetCombatRating = function() return nil end
frame.scripts.OnEvent(frame, "UNIT_STATS", "player")
frame.scripts.OnUpdate(frame, 0.25); frame.scripts.OnUpdate(frame, 0.25)
assert(savedStats.values.Defenses == nil
    or (savedStats.values.Defenses.Versatility == nil and savedStats.values.Defenses.Mastery == nil),
    "Unavailable combat ratings must remain unknown, not become zero.")
local statWarning
environment.print = function(message)
    if message:find("Could not refresh stats", 1, true) then statWarning = message end
end
addon.Collectors.Character.Collect = function() return nil end
frame.scripts.OnEvent(frame, "UNIT_STATS", "player")
for _ = 1, 32 do frame.scripts.OnUpdate(frame, 0.25) end
assert(statWarning and statWarning:find("identity is unavailable", 1, true),
    "A stable observation without a character identity must stop and report the problem.")

print("Explicit item detail request and retry checks passed.")
