--[[
================================================================================
 UI/Items.lua - saved Inventory, Search All and Equipment windows
================================================================================

 The windows render only the display-safe snapshots returned by Data.GetRoster.
 They do not scan bags, read AshoholicDB or change items. The native WoW
 tooltip uses a saved item link; unresolved details still require the explicit
 Load details action.
]]

local addonName = ...
local addon = _G[addonName]
local Text = addon.Locale.Text
local UI, Data = addon.UI, addon.Data
local ItemCollector = addon.Collectors.Items
local Groups = UI.ItemGroups
local groupView

local locations = {
    { key = "all", title = "All bags", localeKey = "locationAllBags" },
    { key = "bags", title = "Bags", localeKey = "locationBags" },
    { key = "keyring", title = "Keyring", localeKey = "locationKeyring" },
    { key = "personalBank", title = "Personal Bank", localeKey = "locationPersonalBank" },
    { key = "extendedBank", title = "Extended Bank", localeKey = "locationExtendedBank" },
    { key = "warbandItems", title = "Warband Bank", localeKey = "locationWarbandBank" },
}
local searchLocations = {
    { key = "bags", title = "Bags", localeKey = "locationBags" },
    { key = "keyring", title = "Keyring", localeKey = "locationKeyring" },
    { key = "personalBank", title = "Personal Bank", localeKey = "locationPersonalBank" },
    { key = "extendedBank", title = "Extended Bank", localeKey = "locationExtendedBank" },
    { key = "gear", title = "Equipment", localeKey = "equipment" },
    { key = "warbandItems", title = "Warband Bank", localeKey = "locationWarbandBank" },
}
local locationLocaleKeys = {}
for _, location in ipairs(locations) do locationLocaleKeys[location.key] = location.localeKey end
for _, location in ipairs(searchLocations) do locationLocaleKeys[location.key] = location.localeKey end
local function LocationLabel(location)
    return Text(location.localeKey)
end
local function ObservedLocationTitle(key)
    if key == "bags" then return Text("locationCarriedBags") end
    local localeKey = locationLocaleKeys[key]
    return localeKey and Text(localeKey) or key
end
local QUALITY_NAMES = {
    [0] = "qualityPoor", [1] = "qualityCommon", [2] = "qualityUncommon", [3] = "qualityRare",
    [4] = "qualityEpic", [5] = "qualityLegendary", [6] = "qualityArtifact", [7] = "qualityHeirloom",
}
local EQUIPMENT_SLOT_NAMES = {
    [1] = "slotHead", [2] = "slotNeck", [3] = "slotShoulder", [4] = "slotShirt",
    [5] = "slotChest", [6] = "slotWaist", [7] = "slotLegs", [8] = "slotFeet",
    [9] = "slotWrist", [10] = "slotHands", [11] = "slotFinger", [12] = "slotFinger",
    [13] = "slotTrinket", [14] = "slotTrinket", [15] = "slotBack",
    [16] = "slotMainHand", [17] = "slotOffHand", [18] = "slotRanged", [19] = "slotTabard",
}
local EQUIPMENT_SLOT_FILTER_NAMES = {
    [1] = "Head", [2] = "Neck", [3] = "Shoulder", [4] = "Shirt", [5] = "Chest",
    [6] = "Waist", [7] = "Legs", [8] = "Feet", [9] = "Wrist", [10] = "Hands",
    [11] = "Finger", [12] = "Finger", [13] = "Trinket", [14] = "Trinket",
    [15] = "Back", [16] = "Main Hand", [17] = "Off Hand", [18] = "Ranged", [19] = "Tabard",
}
local EQUIP_LOCATION_FILTER_NAMES = {
    INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shoulder",
    INVTYPE_BODY = "Shirt", INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest",
    INVTYPE_WAIST = "Waist", INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet",
    INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hands", INVTYPE_FINGER = "Finger",
    INVTYPE_TRINKET = "Trinket", INVTYPE_CLOAK = "Back", INVTYPE_WEAPONMAINHAND = "Main Hand",
    INVTYPE_WEAPONOFFHAND = "Off Hand", INVTYPE_RANGED = "Ranged", INVTYPE_TABARD = "Tabard",
}
local function QualityName(quality)
    return Text(QUALITY_NAMES[quality] or "unknownQuality")
end
local function EquipmentSlotName(slot)
    return Text(EQUIPMENT_SLOT_NAMES[slot] or "unknownSlot")
end
-- These are WoW's static slot identifiers, not a read of the player's gear.
local EQUIPMENT_SLOT_TEXTURE_NAMES = {
    [1] = "HeadSlot", [2] = "NeckSlot", [3] = "ShoulderSlot", [4] = "ShirtSlot",
    [5] = "ChestSlot", [6] = "WaistSlot", [7] = "LegsSlot", [8] = "FeetSlot",
    [9] = "WristSlot", [10] = "HandsSlot", [11] = "Finger0Slot", [12] = "Finger1Slot",
    [13] = "Trinket0Slot", [14] = "Trinket1Slot", [15] = "BackSlot",
    [16] = "MainHandSlot", [17] = "SecondaryHandSlot", [18] = "RangedSlot", [19] = "TabardSlot",
}
local SEARCH_CATEGORIES = {
    "Bags", "Consumables", "Enchanting Materials", "Equipment", "Equipment - Armor",
    "Equipment - Jewelry", "Equipment - Weapons", "Gems", "Glyphs", "Junk",
    "Keys", "Miscellaneous", "Quest Items", "Recipes", "Trade Goods", "Other (automatic)",
}
local searchFilters = {
    category = nil, quality = nil, slot = nil,
    minLevel = nil, maxLevel = nil,
}
-- nil means all; an empty set deliberately means no results. These choices
-- last only for this session.
local searchCharacters, selectedLocations, selectedClasses
local function CharacterKey(character)
    return character.accountId .. "\031" .. character.guid
end
local function ClassKey(class, subclass)
    return class .. "\031" .. (subclass or "")
end
local function ItemButton(...)
    local button = UI.Button(...)
    button.text:ClearAllPoints()
    button.text:SetPoint("LEFT", button, "LEFT", 9, 0)
    button.text:SetJustifyV("MIDDLE")
    return button
end
local inventoryFrame, equipmentFrame
local BuildEquipmentWindow
local selectedInventory, selectedEquipment
local function ShowEquipment(characterKey)
    equipmentFrame = equipmentFrame or BuildEquipmentWindow()
    if characterKey then selectedEquipment = characterKey end
    equipmentFrame:Show()
    equipmentFrame:Refresh()
    equipmentFrame:Raise()
end
local activeLocation = "bags"
local searchText = ""
local searchResultMode = "items"
local pendingSearch, pendingSearchElapsed
local itemButtons, equipmentSlots = {}, {}
local expandedSearchKeys = {}
local ITEM_SIZE, ITEM_PITCH, ITEM_ROW_HEIGHT = 36, 42, 48
local draggedItemId, dragPreview
local ownershipIndex
local renderingSavedTooltip = false

local OWNERSHIP_LOCATIONS = {
    { key = "bags", localeKey = "locationBags" },
    { key = "keyring", localeKey = "locationKeyring" },
    { key = "personalBank", localeKey = "locationPersonalBank" },
    { key = "extendedBank", localeKey = "locationExtendedBank" },
    { key = "gear", localeKey = "equipment" },
}
local OWNERSHIP_LOCATION_ORDER = {
    { key = "bags", localeKey = "locationBags" },
    { key = "keyring", localeKey = "locationKeyring" },
    { key = "personalBank", localeKey = "locationPersonalBank" },
    { key = "extendedBank", localeKey = "locationExtendedBank" },
    { key = "gear", localeKey = "equipment" },
    { key = "warbandItems", localeKey = "locationWarbandBank" },
}

-- Build once per roster change, not once per tooltip hover.
local function BuildOwnershipIndex()
    local index, missing = {}, 0
    local function Add(itemId, count, ownerKey, owner, location, updatedAt)
        if not itemId then return end
        local entries = index[itemId]
        if not entries then entries = {}; index[itemId] = entries end
        local entry = entries[ownerKey]
        if not entry then
            entry = { owner = owner, locations = {}, total = 0, oldest = updatedAt }
            entries[ownerKey] = entry
        end
        entry.locations[location] = (entry.locations[location] or 0) + count
        entry.total = entry.total + count
        if updatedAt and (not entry.oldest or updatedAt < entry.oldest) then entry.oldest = updatedAt end
    end
    for _, account in ipairs(Data.GetRoster()) do
        if not Data.IsAccountVisible or Data.IsAccountVisible(account.id) then
            for _, character in ipairs(account.characters) do
                local owner = Text("itemOwnerCharacterAccount", {
                    character = character.name, account = account.name,
                })
                local ownerKey = account.id .. "\031" .. character.guid
                for _, location in ipairs(OWNERSHIP_LOCATIONS) do
                    local snapshot = character[location.key]
                    if not snapshot then
                        missing = missing + 1
                    elseif location.key == "gear" then
                        for _, item in ipairs(snapshot.slots) do
                            Add(item.itemId, 1, ownerKey, owner, location.key, snapshot.updatedAt)
                        end
                    else
                        for _, container in ipairs(snapshot.containers) do
                            for _, item in ipairs(container.items) do
                                Add(item.itemId, item.count, ownerKey, owner, location.key, snapshot.updatedAt)
                            end
                        end
                    end
                end
            end
            if account.warbandItems then
                for _, container in ipairs(account.warbandItems.containers) do
                    for _, item in ipairs(container.items) do
                        Add(item.itemId, item.count, account.id .. "\031warband",
                            Text("itemOwnerAccountWide", { account = account.name }),
                            "warbandItems", account.warbandItems.updatedAt)
                    end
                end
            else
                missing = missing + 1
            end
        end
    end
    return { items = index, missing = missing }
end

local function AppendOwnership(tooltip, itemId)
    if not itemId then return end
    ownershipIndex = ownershipIndex or BuildOwnershipIndex()
    local entries = ownershipIndex.items[itemId]
    if not entries then return end
    local owners, total = {}, 0
    for owner in pairs(entries) do owners[#owners + 1] = owner end
    table.sort(owners, function(left, right) return entries[left].owner < entries[right].owner end)
    tooltip:AddLine(" ")
    for _, owner in ipairs(owners) do
        local entry, details = entries[owner], {}
        for _, location in ipairs(OWNERSHIP_LOCATION_ORDER) do
            if entry.locations[location.key] then
                details[#details + 1] = Text(location.localeKey) .. ": " .. entry.locations[location.key]
            end
        end
        tooltip:AddDoubleLine(entry.owner, entry.total .. " (" .. table.concat(details, ", ") .. ")",
            0.4, 0.8, 1, 1, 1, 1)
        total = total + entry.total
    end
    tooltip:AddLine(Text("itemObservedTotal", { total = total }), 1, 0.82, 0)
end

local function ItemHyperlink(item)
    if not item or not item.link or item.variantComplete == false then return nil end
    if string.find(item.link, "|Hitem:", 1, true) then return item.link end
    return ItemCollector.ResolveItemHyperlink(item.link)
end

local function HandleItemModifiedClick(item, button)
    if button ~= "LeftButton" then return false end
    local control = type(IsControlKeyDown) == "function" and IsControlKeyDown()
    local shift = type(IsShiftKeyDown) == "function" and IsShiftKeyDown()
    if not control and not shift then return false end
    local link = ItemHyperlink(item)
    if not link then
        print(Text("itemCompleteLinkUnavailable"))
    elseif control then
        DressUpItemLink(link)
    elseif type(ChatEdit_InsertLink) ~= "function" or not ChatEdit_InsertLink(link) then
        print(Text("itemChatEditRequired"))
    end
    return true
end

local function LocationTitle(key)
    for _, location in ipairs(locations) do
        if location.key == key then return LocationLabel(location) end
    end
    return Text("itemUnknownLocation")
end

local function LoadItemWindowGeometry(frame, kind, width, height)
    local geometry = Data.GetItemWindow(kind)
    frame:SetSize(geometry and geometry.width or width, geometry and geometry.height or height)
    frame:ClearAllPoints()
    if geometry then
        frame:SetPoint(geometry.point, UIParent, geometry.relativePoint, geometry.x, geometry.y)
    else
        frame:SetPoint("CENTER")
    end
end

local function SaveItemWindowGeometry(frame, kind)
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    if relative and relative ~= UIParent then
        error("Ashoholic " .. kind .. " window must be positioned relative to UIParent.")
    end
    local function SavedDimension(value, minimum)
        if value < minimum and value >= minimum - 0.001 then return minimum end
        return value
    end
    local minimumWidth = kind == "equipment" and Data.Schema.EQUIPMENT_WINDOW_WIDTH
        or Data.Schema.INVENTORY_WINDOW_WIDTH
    local minimumHeight = kind == "equipment" and Data.Schema.EQUIPMENT_WINDOW_HEIGHT
        or Data.Schema.INVENTORY_WINDOW_HEIGHT
    local geometry = {
        width = SavedDimension(frame:GetWidth(), minimumWidth),
        height = SavedDimension(frame:GetHeight(), minimumHeight),
        point = point, relativePoint = relativePoint or point, x = x or 0, y = y or 0,
    }
    if kind == "equipment" then geometry.statsVisible = frame.statsVisible end
    Data.SaveItemWindow(kind, geometry)
end

local function KeepItemWindowOnScreen(frame, kind)
    local left, right = frame:GetLeft(), frame:GetRight()
    local bottom, top = frame:GetBottom(), frame:GetTop()
    if left and right and bottom and top
        and (left < 0 or right > UIParent:GetWidth() or bottom < 0 or top > UIParent:GetHeight()) then
        frame:ClearAllPoints()
        frame:SetPoint("CENTER")
        SaveItemWindowGeometry(frame, kind)
    end
end

local function Characters()
    local result = {}
    for _, account in ipairs(Data.GetRoster()) do
        if Data.IsAccountVisible(account.id) then
            for _, character in ipairs(account.characters) do
                character.accountName = account.name
                character.accountId = account.id
                character.warbandItems = account.warbandItems
                result[#result + 1] = character
            end
        end
    end
    table.sort(result, function(left, right)
        if left.accountName ~= right.accountName then return left.accountName < right.accountName end
        if left.accountId ~= right.accountId then return left.accountId < right.accountId end
        if left.name ~= right.name then return left.name < right.name end
        return left.realm < right.realm
    end)
    return result
end

local function ChooseCharacter(current, characters)
    if current then
        for _, character in ipairs(characters) do
            if CharacterKey(character) == current or character.guid == current then return CharacterKey(character) end
        end
    end
    for _, character in ipairs(characters) do
        if character.isPlayer then return CharacterKey(character) end
    end
    return characters[1] and CharacterKey(characters[1]) or nil
end

local function Selected(characterId, characters)
    for index, character in ipairs(characters) do
        if CharacterKey(character) == characterId then return character, index end
    end
end

local function SnapshotItems(snapshot)
    local result = {}
    if snapshot and snapshot.containers then
        for _, container in ipairs(snapshot.containers) do
            for _, item in ipairs(container.items) do
                local copy = {}
                for key, value in pairs(item) do copy[key] = value end
                copy.container, copy.containerSlotCount = container.bag, container.slots
                result[#result + 1] = copy
            end
        end
    end
    return result
end

local ItemCategory

local function AddItem(items, item, character, location, updatedAt)
    local key = tostring(item.itemId)
    for _, existing in ipairs(items) do
        if existing.identityKey == key then
            -- This is a quantity summary, not proof that the saved variants match.
            if existing.link ~= item.link or item.variantComplete == false then
                existing.variantComplete = false
                existing.summaryMixedVariants = true
            end
            existing.count = existing.count + item.count
            if existing.soulbound ~= item.soulbound then existing.soulbound = nil end
            if existing.unique ~= item.unique then existing.unique = nil end
            if item.locationKey == "keyring" then existing.locationKey = "keyring" end
            existing.sources[#existing.sources + 1] = {
                character = character, location = location, count = item.count, updatedAt = updatedAt,
                container = item.container, slot = item.slot, item = item,
            }
            return
        end
    end
    item.key = key .. "\031" .. tostring(item.slot or #items + 1)
    item.identityKey = key
    item.sources = {
        { character = character, location = location, count = item.count, updatedAt = updatedAt,
            container = item.container, slot = item.slot, item = UI.Clone(item) },
    }
    items[#items + 1] = item
end

local function AutomaticCategory(item)
    return Groups.DefaultCategory(item)
end
Groups.AutomaticCategory = AutomaticCategory
ItemCategory = function(item)
    if item.emptyGroup then return item.emptyGroup end
    return Groups.Category(item, AutomaticCategory, groupView)
end

local function AssignCategory(itemId, category)
    local ok, problem = pcall(Groups.Assign, itemId, category)
    if not ok then print(addon.Locale.Message((tostring(problem):gsub("^.-:%d+: ", "")))); return false end
    return true
end

local function AssignCursorToCategory(category)
    if type(GetCursorInfo) ~= "function" then return false end
    local kind, itemId = GetCursorInfo()
    if kind ~= "item" then return false end
    if AssignCategory(itemId, category) then inventoryFrame:Refresh() end
    return true
end

local function FinishSavedDrag()
    local itemId = draggedItemId
    draggedItemId = nil
    if dragPreview then dragPreview:Hide() end
    if not itemId or not inventoryFrame or not inventoryFrame:IsShown()
        or type(MouseIsOver) ~= "function" or not MouseIsOver(inventoryFrame.scroll) then return end
    for _, heading in ipairs(inventoryFrame.categoryHeadings or {}) do
        if heading:IsShown() and MouseIsOver(heading) then
            if AssignCategory(itemId, heading.category) then inventoryFrame:Refresh() end
            return
        end
    end
end

local function ValidateGroupName(name, previous)
    return Groups.CheckName(name, previous)
end

local function MatchesSearch(text, query)
    if query == "" then return true end
    for word in string.gmatch(query, "%S+") do
        if not string.find(text, word, 1, true) then return false end
    end
    return true
end

local function NeedsItemDetails(item, isEquipment)
    return not item.name or (not isEquipment and item.locationKey ~= "gear" and not item.maxStack)
        or not item.itemType or item.quality == nil
end

local function FilterMatches(item, character, location)
    if searchFilters.category and ItemCategory(item) ~= searchFilters.category then return false end
    local unresolved = false
    if selectedClasses then
        local matches, unknown = false, false
        for _, choice in pairs(selectedClasses) do
            if not item.itemType then
                unknown = true
            elseif item.itemType == choice.class then
                if not choice.subclass or item.itemSubType == choice.subclass then
                    matches = true
                    break
                elseif not item.itemSubType then
                    unknown = true
                end
            end
        end
        if not matches and not unknown then return false end
        if not matches then unresolved = true end
    end
    if searchFilters.quality then
        if item.quality == nil then unresolved = true
        elseif item.quality < searchFilters.quality then return false end
    end
    if searchFilters.minLevel or searchFilters.maxLevel then
        if item.itemLevel == nil then unresolved = true
        elseif searchFilters.minLevel and item.itemLevel < searchFilters.minLevel
            or searchFilters.maxLevel and item.itemLevel > searchFilters.maxLevel then return false end
    end
    if searchFilters.slot then
        local slot = item.slot and EQUIPMENT_SLOT_FILTER_NAMES[item.slot]
        if not slot and item.equipLoc then
            slot = EQUIP_LOCATION_FILTER_NAMES[item.equipLoc]
            if item.equipLoc == "INVTYPE_WEAPON" then
                if searchFilters.slot == "Main Hand" or searchFilters.slot == "Off Hand" then
                    slot = searchFilters.slot
                end
            elseif item.equipLoc == "INVTYPE_2HWEAPON" then
                slot = "Main Hand"
            elseif item.equipLoc == "INVTYPE_SHIELD" or item.equipLoc == "INVTYPE_HOLDABLE" then
                slot = "Off Hand"
            elseif item.equipLoc == "INVTYPE_RANGEDRIGHT" or item.equipLoc == "INVTYPE_THROWN" then
                slot = "Ranged"
            end
            if not slot then return false end
        end
        if not slot then unresolved = true
        elseif slot ~= searchFilters.slot then return false end
    end
    return true, unresolved
end

local function AllItems(query)
    local result, coverage, seen = {}, { observed = 0, missing = 0 }, {}
    local needle = addon.Locale.Lower(query or "")
    local subjects, selectedAccounts = {}, {}
    for _, character in ipairs(Characters()) do
        if not searchCharacters or searchCharacters[CharacterKey(character)] then
            subjects[#subjects + 1] = character
            selectedAccounts[character.accountId] = character
        end
    end
    -- Add each shared bank once, including accounts with no saved characters.
    for _, account in ipairs(Data.GetRoster()) do
        local representative = selectedAccounts[account.id]
        if Data.IsAccountVisible(account.id) and (representative or not searchCharacters) then
            subjects[#subjects + 1] = {
                isAccountBank = true, name = Text("itemAccountWideName"),
                realm = representative and representative.realm or "",
                guid = representative and representative.guid, accountId = account.id,
                accountName = account.name, warbandItems = account.warbandItems,
            }
        end
    end
    for _, character in ipairs(subjects) do
        do
            for _, location in ipairs(searchLocations) do
                local includeLocation = character.isAccountBank and location.key == "warbandItems"
                    or not character.isAccountBank and location.key ~= "warbandItems"
                if includeLocation and (location.key ~= "keyring" or UI.state.showKeyringItems)
                    and (not selectedLocations or selectedLocations[location.key]) then
                    local snapshot = location.key == "gear" and character.gear or character[location.key]
                    if snapshot then
                        coverage.observed = coverage.observed + 1
                        local items = {}
                        if location.key == "gear" then
                            for _, savedItem in ipairs(snapshot.slots) do
                                local item = {}
                                for key, value in pairs(savedItem) do item[key] = value end
                                item.count = 1
                                item.slotName = EquipmentSlotName(item.slot)
                                items[#items + 1] = item
                            end
                        else
                            items = SnapshotItems(snapshot)
                        end
                        for _, item in ipairs(items) do
                            item.locationKey = location.key
                            item.category = ItemCategory(item)
                            item.locationName = location.key == "gear"
                                and (Text("equipment") .. " - " .. (item.slotName or Text("unknownSlot")))
                                or LocationLabel(location)
                            local matches, unresolved = FilterMatches(item, character, location)
                            if matches then
                                local nameMatches = needle == "" or needle == tostring(item.itemId)
                                    or item.name and MatchesSearch(addon.Locale.Lower(item.name), needle)
                                if nameMatches or not item.name then
                                    if not nameMatches then unresolved = true end
                                    item.searchUnresolved = unresolved
                                    local key = character.accountId .. "\031"
                                        .. (character.isAccountBank and "account-bank" or character.guid)
                                        .. "\031" .. location.key .. "\031"
                                        .. tostring(item.itemId)
                                    if location.key == "gear" then
                                        key = key .. "\031" .. tostring(item.slot)
                                    end
                                    local existing = seen[key]
                                    local source = {
                                        location = item.locationName, count = item.count,
                                        updatedAt = snapshot.updatedAt, container = item.container,
                                        slot = item.slot, item = UI.Clone(item),
                                    }
                                    if existing then
                                        -- Quantities can be combined without claiming the variants are identical.
                                        if existing.link ~= item.link or item.variantComplete == false then
                                            existing.variantComplete = false
                                            existing.summaryMixedVariants = true
                                        end
                                        existing.searchUnresolved = existing.searchUnresolved or unresolved
                                        existing.count = existing.count + item.count
                                        existing.sources[#existing.sources + 1] = source
                                    else
                                        item.characterName = character.name
                                        item.characterGuid = character.guid
                                        item.accountName = character.accountName
                                        item.accountId = character.accountId
                                        item.updatedAt = snapshot.updatedAt
                                        item.sources = { source }
                                        item.key = key
                                        result[#result + 1] = item
                                        seen[key] = item
                                    end
                                end
                            end
                        end
                    else
                        coverage.missing = coverage.missing + 1
                    end
                end
            end
        end
    end
    table.sort(result, function(left, right)
        if left.searchUnresolved ~= right.searchUnresolved then return not left.searchUnresolved end
        if searchResultMode == "locations" and left.locationName ~= right.locationName then
            return left.locationName < right.locationName
        elseif searchResultMode == "characters" then
            if left.accountName ~= right.accountName then return left.accountName < right.accountName end
            if left.characterName ~= right.characterName then return left.characterName < right.characterName end
        end
        local leftName, rightName = string.lower(left.name or ""), string.lower(right.name or "")
        if leftName ~= rightName then return leftName < rightName end
        if left.characterName ~= right.characterName then return left.characterName < right.characterName end
        if left.locationName ~= right.locationName then return left.locationName < right.locationName end
        return (left.slot or 0) < (right.slot or 0)
    end)
    return result, coverage
end

local function SearchFilterOptions(name, characters)
    local options = { { label = Text("all"), value = nil } }
    if name == "category" then
        for _, category in ipairs(SEARCH_CATEGORIES) do
            local equipmentCategory = string.find(category, "Equipment", 1, true) == 1
            if (UI.state.combineEquipmentCategories and category == "Equipment")
                or (not UI.state.combineEquipmentCategories and equipmentCategory and category ~= "Equipment")
                or not equipmentCategory then
                options[#options + 1] = { label = Groups.Label(category), value = category }
            end
        end
    elseif name == "quality" then
        for quality = 0, 7 do
            options[#options + 1] = { label = QualityName(quality), value = quality }
        end
    elseif name == "slot" then
        local seen = {}
        for slot = 1, 19 do
            local slotName = EQUIPMENT_SLOT_FILTER_NAMES[slot]
            if slotName and not seen[slotName] then
                seen[slotName] = true
                options[#options + 1] = { label = EquipmentSlotName(slot), value = slotName }
            end
        end
    end
    return options
end

local function CurrentFilterLabel(name, characters)
    local value = searchFilters[name]
    for _, option in ipairs(SearchFilterOptions(name, characters)) do
        if option.value == value then return option.label end
    end
    return Text("all")
end

local function ShowSavedItemTip(owner, item, slotName)
    if not item then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if item.link and type(GameTooltip.SetHyperlink) == "function" then
        renderingSavedTooltip = true
        GameTooltip:SetHyperlink(item.summaryMixedVariants and ("item:" .. item.itemId) or item.link)
        renderingSavedTooltip = false
    else
        GameTooltip:SetText(item.name or Text("itemDetailsUnresolved"))
        if item.itemType then
            GameTooltip:AddLine(item.itemType .. (item.itemSubType and (": " .. item.itemSubType) or ""),
                0.8, 0.8, 0.8)
        end
        if item.quality ~= nil then
            GameTooltip:AddLine(Text("itemTooltipQuality", { value = item.quality }), 0.8, 0.8, 0.8)
        end
        if item.itemLevel ~= nil then
            GameTooltip:AddLine(Text("itemTooltipItemLevel", { value = item.itemLevel }), 0.8, 0.8, 0.8)
        end
    end
    if slotName then
        GameTooltip:AddLine(Text("itemTooltipSavedSlot", { slot = slotName }), 0.8, 0.8, 0.8)
    end
    if item.affixName and not item.summaryMixedVariants then
        GameTooltip:AddLine(Text("itemTooltipAffix", { affix = item.affixName }), 0.8, 0.65, 1)
    end
    if UI.state.itemTooltipOwnership then AppendOwnership(GameTooltip, item.itemId) end
    UI.ApplyTooltipFont(GameTooltip)
    GameTooltip:Show()
end

-- Single-item clicks use the same bounded cache lookup in Inventory and Equipment.
local function RequestSavedItemDetails(button, item, onDetails, isEquipment)
    if not item or not item.link or not NeedsItemDetails(item, isEquipment) then return end
    if ItemCollector.IsItemDetailsLoading() then
        print(Text("itemDetailsAlreadyLoading"))
        return
    end
    ItemCollector.RequestItemDetails({ item.link }, button, function(progress)
        if progress.done then
            if not progress.cancelled and progress.unresolved > 0 then
                print(Text("itemDetailsUnavailable"))
            end
            if inventoryFrame and inventoryFrame:IsShown() then inventoryFrame:Refresh() end
            if equipmentFrame and equipmentFrame:IsShown() then equipmentFrame:Refresh() end
            if onDetails then onDetails() end
        end
    end)
end

local function MakeItemButton(parent, index, onDetails)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(ITEM_SIZE, ITEM_SIZE)
    button.qualityBorder = CreateFrame("Frame", nil, button)
    button.qualityBorder:SetFrameLevel(button:GetFrameLevel() + 1)
    button.qualityBorder:SetBackdrop(UI.Backdrop())
    button.qualityBorder:SetBackdropColor(0, 0, 0, 0)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints(button)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    button.iconHighlight = button:CreateTexture(nil, "HIGHLIGHT")
    button.iconHighlight:SetAllPoints(button.icon)
    button.iconHighlight:SetTexture(UI.WHITE)
    button.iconHighlight:SetVertexColor(1, 1, 1, 0.25)
    button.iconHighlight:SetBlendMode("ADD")
    button.count = UI.Label(button, "", 30, 22, 32, 10, UI.TEXT)
    button.count:ClearAllPoints()
    button.count:SetPoint("BOTTOMRIGHT", -2, 2)
    button.count:SetJustifyH("RIGHT")
    button.count:SetJustifyV("BOTTOM")
    button.count:SetTextColor(1, 1, 1)
    button.count:SetShadowColor(0, 0, 0, 1)
    button.count:SetShadowOffset(1, -1)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self)
        if inventoryFrame and not inventoryFrame.searchMode and not inventoryFrame.oneBag
            and not inventoryFrame.bagByBag and self.item
            and (type(GetCursorInfo) ~= "function" or not GetCursorInfo()) then
            draggedItemId = self.item.itemId
            if not dragPreview then
                dragPreview = CreateFrame("Frame", nil, UIParent)
                dragPreview:SetSize(ITEM_SIZE, ITEM_SIZE)
                dragPreview:SetFrameStrata("TOOLTIP")
                dragPreview:EnableMouse(false)
                dragPreview.icon = dragPreview:CreateTexture(nil, "ARTWORK")
                dragPreview.icon:SetAllPoints(dragPreview)
                dragPreview:SetScript("OnUpdate", function(self)
                    if not IsMouseButtonDown("LeftButton") then FinishSavedDrag(); return end
                    local x, y = GetCursorPosition()
                    local scale = UIParent:GetEffectiveScale()
                    self:ClearAllPoints()
                    self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
                end)
            end
            dragPreview.icon:SetTexture(self.item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            dragPreview:Show()
        end
    end)
    button:SetScript("OnDragStop", FinishSavedDrag)
    button:SetScript("OnEnter", function(self) ShowSavedItemTip(self, self.item) end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function(self, mouseButton)
        local item = self.item
        if HandleItemModifiedClick(item, mouseButton) then return end
        RequestSavedItemDetails(self, item, onDetails)
    end)
    button:Hide()
    if index then itemButtons[index] = button end
    return button
end

function UI.MakeSavedItemButton(parent, onDetails)
    local button = MakeItemButton(parent, nil, onDetails)
    button:SetScript("OnDragStart", nil)
    button:SetScript("OnDragStop", nil)
    button.qualityBorder:SetAllPoints(button)
    return button
end

-- Both item windows use pointer deltas, avoiding the native resize jump.
local function ConfigureItemResize(frame, kind, minWidth, minHeight, defaultWidth, defaultHeight, widthLimits)
    local resize
    local function Widths()
        if widthLimits then return widthLimits() end
        return minWidth, defaultWidth, 0
    end
    local function StopResize()
        if not resize then return end
        resize = nil
        if not frame.maximizeButton.IsMaximized() then SaveItemWindowGeometry(frame, kind) end
    end
    frame.resizeHandles = {}
    for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local handle = CreateFrame("Button", nil, frame)
        handle:SetSize(16, 16)
        handle:SetPoint(corner, frame, corner)
        handle:SetFrameLevel(frame:GetFrameLevel() + 5)
        handle:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        handle:SetScript("OnMouseDown", function(_, button)
            if frame.maximizeButton.IsMaximized() then return end
            if button == "RightButton" then
                StopResize()
                local minimum, normal, reserved = Widths()
                frame:SetSize(math.min(normal, math.max(minimum, UIParent:GetWidth() - 32 - reserved)),
                    math.min(defaultHeight, math.max(minHeight, UIParent:GetHeight() - 32)))
                SaveItemWindowGeometry(frame, kind)
            elseif button == "LeftButton" then
                local left, right, bottom, top = frame:GetLeft(), frame:GetRight(), frame:GetBottom(), frame:GetTop()
                if not left or not right or not bottom or not top then
                    error("Ashoholic cannot resize " .. kind .. " without its screen coordinates.")
                end
                local x, y = GetCursorPosition()
                local scale = frame:GetEffectiveScale()
                local movingLeft = string.find(corner, "LEFT", 1, true) ~= nil
                local movingTop = string.find(corner, "TOP", 1, true) ~= nil
                resize = {
                    x = x / scale, y = y / scale, width = frame:GetWidth(), height = frame:GetHeight(),
                    movingLeft = movingLeft, movingTop = movingTop,
                    fixedX = movingLeft and right or left, fixedY = movingTop and bottom or top,
                    anchor = movingTop and (movingLeft and "BOTTOMRIGHT" or "BOTTOMLEFT")
                        or (movingLeft and "TOPRIGHT" or "TOPLEFT"),
                }
            end
        end)
        handle:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then StopResize() end
        end)
        UI.Tip(handle, Text("resizeItemWindow", { kind = kind }), Text("resizeWindowTip"))
        UI.ResizeGrip(handle, corner)
        frame.resizeHandles[#frame.resizeHandles + 1] = handle
    end
    frame.resizeHandle = frame.resizeHandles[4]
    frame.maximizeButton:HookScript("OnClick", function()
        local maximized = frame.maximizeButton.IsMaximized()
        for _, handle in ipairs(frame.resizeHandles) do
            handle:EnableMouse(not maximized)
            handle:SetAlpha(maximized and 0.3 or 1)
        end
    end)
    local function UpdateResize()
        if not resize then return end
        if not IsMouseButtonDown("LeftButton") then StopResize(); return end
        local x, y = GetCursorPosition()
        local scale, frameScale = frame:GetEffectiveScale(), frame:GetScale()
        local dx, dy = x / scale - resize.x, y / scale - resize.y
        if dx == 0 and dy == 0 then return end
        local minimum, _, reserved = Widths()
        local maxW = math.max(minimum, (UIParent:GetWidth() - 32) / frameScale - reserved)
        local maxH = math.max(minHeight, (UIParent:GetHeight() - 32) / frameScale)
        local width = math.max(minimum, math.min(maxW, resize.width + (resize.movingLeft and -dx or dx)))
        local height = math.max(minHeight, math.min(maxH, resize.height + (resize.movingTop and dy or -dy)))
        if width ~= frame:GetWidth() or height ~= frame:GetHeight() then
            frame:ClearAllPoints()
            frame:SetPoint(resize.anchor, UIParent, "BOTTOMLEFT",
                resize.fixedX * frameScale, resize.fixedY * frameScale)
            frame:SetSize(width, height)
        end
    end
    return StopResize, UpdateResize
end

local function CharacterOptions(characters, searchMode)
    local options, previousAccount = {}, nil
    if searchMode then
        options[#options + 1] = {
            label = Text("allCharacters"), value = "all", checked = function() return searchCharacters == nil end,
        }
    end
    for _, character in ipairs(characters) do
        if character.accountId ~= previousAccount then
            previousAccount = character.accountId
            options[#options + 1] = { label = character.accountName, heading = true }
        end
        local key = CharacterKey(character)
        options[#options + 1] = {
            label = "    " .. character.name,
            value = key,
            checked = searchMode and function()
                return not searchCharacters or searchCharacters[key] == true
            end or nil,
        }
    end
    return options
end

local function ChooseItemOption(frame, button, options, selected, onSelect)
    if frame.choiceMenu and frame.choiceMenu:IsShown() and frame.choiceMenu.anchor == button then
        frame.choiceMenu:Hide()
        return
    end
    if frame.choiceMenu then frame.choiceMenu:Hide() end
    local menu = frame.choiceMenu or UI.Surface(frame, 0, 0, 260, 28)
    frame.choiceMenu = menu
    menu.anchor = button
    menu:SetFrameLevel(frame:GetFrameLevel() + 20)
    menu:SetClampedToScreen(true)
    menu:ClearAllPoints()
    menu:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -2)
    menu:EnableMouse(true)
    menu:EnableMouseWheel(true)
    menu.rows, menu.options, menu.offset = menu.rows or {}, options, 0
    if not menu.slider then
        local slider = CreateFrame("Slider", nil, menu)
        slider:SetPoint("TOPRIGHT", -5, -4)
        slider:SetWidth(10)
        slider:SetOrientation("VERTICAL")
        slider:SetBackdrop(UI.Backdrop(1))
        slider:SetThumbTexture(UI.WHITE)
        slider:GetThumbTexture():SetSize(10, 14)
        slider:SetValueStep(1)
        slider:EnableMouseWheel(true)
        menu.slider = slider
        UI.scrollBars[slider] = true
        UI.PaintScrollBar(slider)
    end
    menu.slider:SetFrameLevel(menu:GetFrameLevel() + 1)
    local function Render()
        local count = math.min(10, #options)
        local maximum = math.max(0, #options - count)
        menu.offset = math.max(0, math.min(maximum, menu.offset))
        menu:SetHeight(count * 28 + 8)
        menu.slider:SetHeight(math.max(1, count * 28))
        menu.updatingSlider = true
        menu.slider:SetMinMaxValues(0, math.max(1, maximum))
        menu.slider:SetValue(menu.offset)
        menu.updatingSlider = false
        UI.SetVisible(menu.slider, maximum > 0)
        for index = 1, count do
            local row = menu.rows[index]
            if not row then
                row = ItemButton(menu, "", 4, 4 + (index - 1) * 28, 252, 26)
                menu.rows[index] = row
            end
            local rowWidth = maximum > 0 and 234 or 252
            row:SetWidth(rowWidth)
            row.text:SetWidth(rowWidth - 18)
            row:SetFrameLevel(menu:GetFrameLevel() + 1)
            local option = options[menu.offset + index]
            local prefix = option.heading and "" or option.checked and (option.checked() and "[x] " or "[ ] ")
                or (not option.checked and option.value == selected and "* " or "")
            row.text:SetText(prefix .. option.label)
            UI.Paint(row.text, option.heading and UI.GOLD or UI.STYLE.buttonText)
            row:SetScript("OnClick", function()
                if option.heading then return end
                menu:Hide()
                local keepOpen = onSelect(option.value)
                frame:Refresh()
                if keepOpen then Render(); menu:Show() end
            end)
            row:Show()
            row:EnableMouseWheel(true)
            row:SetScript("OnMouseWheel", function(_, delta)
                menu.SetOffset(menu.offset - delta * 3)
            end)
        end
        for index = count + 1, #menu.rows do menu.rows[index]:Hide() end
    end
    menu.SetOffset = function(offset)
        menu.offset = math.floor(offset + 0.5)
        Render()
    end
    menu.SetOptions = function(updated, current)
        options, menu.options = updated, updated
        selected = current
        Render()
    end
    menu.slider:SetScript("OnValueChanged", function(_, value)
        if not menu.updatingSlider then menu.SetOffset(value) end
    end)
    menu.slider:SetScript("OnMouseWheel", function(_, delta)
        menu.SetOffset(menu.offset - delta * 3)
    end)
    menu:SetScript("OnMouseWheel", function(_, delta)
        menu.SetOffset(menu.offset - delta * 3)
    end)
    Render()
    menu:Show()
end

local function BuildInventoryWindow()
    local frame = CreateFrame("Frame", "AshoholicInventoryFrame", UIParent)
    local StopResize, UpdateResize
    LoadItemWindowGeometry(frame, "inventory", 1060, 600)
    local maxWidth, maxHeight = math.max(900, UIParent:GetWidth() - 32), math.max(480, UIParent:GetHeight() - 32)
    if frame:GetWidth() < 899 then frame:SetWidth(math.min(1060, maxWidth)) end
    frame:SetSize(math.min(frame:GetWidth(), maxWidth), math.min(frame:GetHeight(), maxHeight))
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(40)
    frame:SetToplevel(true)
    table.insert(UISpecialFrames, "AshoholicInventoryFrame")
    frame:SetBackdrop(UI.Backdrop())
    frame:SetBackdropColor(unpack(UI.BACKGROUND))
    frame:SetBackdropBorderColor(unpack(UI.BORDER))
    UI.surfaces[frame] = UI.BACKGROUND
    UI.windowSurfaces[frame] = { "inventoryBackgroundOpacity", "inventoryBorderOpacity" }
    UI.PaintSurface(frame)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetMinResize(900, 480)
    frame:SetMaxResize(maxWidth, maxHeight)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnMouseDown", function(self)
        self:Raise()
        if self.choiceMenu then self.choiceMenu:Hide() end
    end)
    frame:SetScript("OnDragStart", function(self)
        self:Raise()
        if not self.maximizeButton.IsMaximized() then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if not self.maximizeButton.IsMaximized() then SaveItemWindowGeometry(self, "inventory") end
    end)
    frame.title = UI.Label(frame, addon.Locale.Upper(Text("inventory")), 18, 14, 460, 17, UI.GOLD)
    frame.closeButton = ItemButton(frame, "X", 810, 12, 24, 25, function() frame:Hide() end)
    frame.closeButton:ClearAllPoints()
    frame.closeButton:SetPoint("TOPRIGHT", -16, -12)
    frame.closeButton.text:ClearAllPoints()
    frame.closeButton.text:SetPoint("CENTER", frame.closeButton, "CENTER", 0, 0)
    frame.closeButton.text:SetWidth(20)
    frame.closeButton.text:SetJustifyH("CENTER")
    frame.maximizeButton = UI.MaximizeButton(frame, 0, 12, 25, function() return 1 end,
        function() StopResize(); SaveItemWindowGeometry(frame, "inventory") end, true)
    frame.maximizeButton:ClearAllPoints()
    frame.maximizeButton:SetPoint("TOPRIGHT", -48, -12)
    frame.settingsButton = ItemButton(frame, Text("settings"), 0, 0, 86, 25, function()
        UI.ShowSettings("Inventory")
    end)
    frame.settingsButton:ClearAllPoints()
    frame.settingsButton:SetPoint("RIGHT", frame.maximizeButton, "LEFT", -6, 0)
    local function Choose(button, options, selected, onSelect)
        ChooseItemOption(frame, button, options, selected, onSelect)
    end
    frame.Choose = Choose

    frame.characterButton = ItemButton(frame, "", 18, 44, 340, 26, function()
        local characters = Characters()
        Choose(frame.characterButton, CharacterOptions(characters, frame.searchMode), selectedInventory, function(value)
            characters = Characters()
            if not frame.searchMode then
                for _, character in ipairs(characters) do
                    if CharacterKey(character) == value then selectedInventory = value; break end
                end
                return
            end
            if value == "all" then
                searchCharacters = searchCharacters == nil and {} or nil
            else
                if not searchCharacters then
                    searchCharacters = {}
                    for _, character in ipairs(characters) do searchCharacters[CharacterKey(character)] = true end
                end
                searchCharacters[value] = not searchCharacters[value] or nil
                local all = #characters > 0
                for _, character in ipairs(characters) do
                    if not searchCharacters[CharacterKey(character)] then all = false; break end
                end
                if all then searchCharacters = nil end
            end
            return true
        end)
    end)
    UI.AddDropdownArrow(frame.characterButton)
    frame.characterLabel = frame.characterButton.text
    frame.locationButtons = {}
    local locationIndex = 0
    for _, location in ipairs(locations) do
      if location.key ~= "keyring" then
        locationIndex = locationIndex + 1
        frame.locationButtons[location.key] = ItemButton(frame, LocationLabel(location), 18 + (locationIndex - 1) * 122, 82,
            118, 28, function()
                activeLocation = location.key
                frame.returnToSearch = false
                frame:Refresh()
            end)
      end
    end
    frame.createGroup = ItemButton(frame, Text("newGroup"), 478, 12, 150, 28, function()
        UI.Dialog(Text("newItemGroup"), Text("newItemGroupPrompt"), {
            box = "", singleLine = true, primary = Text("create"), validate = function(name) return ValidateGroupName(name) end,
            onAccept = function(name)
                Groups.Create(name, false)
            end,
        })
    end)
    frame.createGroup:ClearAllPoints()
    frame.createGroup:SetPoint("TOPLEFT", 500, -44)
    frame.createGroup:SetWidth(115)
    UI.Tip(frame.createGroup, Text("customItemGroups"), Text("customItemGroupsTip"))
    frame.manageGroups = ItemButton(frame, Text("manageGroups"), 620, 44, 128, 28, function()
        UI.ShowSettings("Item Groups")
    end)
    frame.searchAll = ItemButton(frame, Text("searchAll"), 0, 0, 120, 25, function()
        if frame.returnToSearch then
            frame.returnToSearch = false
            frame.searchMode = true
        else
            frame.searchMode = not frame.searchMode
            if not frame.searchMode then
                searchText = ""
                frame.query:SetText("")
                expandedSearchKeys = {}
            end
        end
        frame:Refresh()
    end)
    frame.searchAll:ClearAllPoints()
    frame.searchAll:SetPoint("RIGHT", frame.settingsButton, "LEFT", -6, 0)
    frame.equipmentButton = ItemButton(frame, Text("equipment"), 0, 0, 100, 25, function()
        ShowEquipment(not frame.searchMode and selectedInventory or nil)
    end)
    frame.equipmentButton:ClearAllPoints()
    frame.equipmentButton:SetPoint("RIGHT", frame.searchAll, "LEFT", -6, 0)
    frame.filterButtons = {}
    local searchFilterControls = {
        { key = "location", title = "Location", localeKey = "location" },
        { key = "quality", title = "Min quality", localeKey = "minQuality" },
        { key = "slot", title = "Slot", localeKey = "slot" },
    }
    for index, filter in ipairs(searchFilterControls) do
        local control = filter
        local button = ItemButton(frame, "", 18 + (index - 1) * 132, 148, 128, 24, function()
            if control.key == "location" then
                local options = { { label = Text("allLocations"), value = "all",
                    checked = function() return selectedLocations == nil end } }
                for _, location in ipairs(searchLocations) do
                    local key = location.key
                    options[#options + 1] = { label = LocationLabel(location), value = key,
                        checked = function() return not selectedLocations or selectedLocations[key] == true end }
                end
                Choose(frame.filterButtons.location, options, nil, function(value)
                    if value == "all" then
                        selectedLocations = selectedLocations == nil and {} or nil
                        return true
                    end
                    if not selectedLocations then
                        selectedLocations = {}
                        for _, location in ipairs(searchLocations) do selectedLocations[location.key] = true end
                    end
                    selectedLocations[value] = not selectedLocations[value] or nil
                    local all = true
                    for _, location in ipairs(searchLocations) do
                        if not selectedLocations[location.key] then all = false; break end
                    end
                    if all then selectedLocations = nil end
                    return true
                end)
            else
                Choose(frame.filterButtons[control.key], SearchFilterOptions(control.key, Characters()),
                    searchFilters[control.key], function(value) searchFilters[control.key] = value end)
            end
        end)
        UI.AddDropdownArrow(button)
        UI.Tip(button, Text(control.localeKey) .. " " .. Text("filter"), Text("chooseScrollable"))
        frame.filterButtons[control.key] = button
    end
    frame.layoutButton = ItemButton(frame, Text("itemLayoutOneBag"), 370, 44, 120, 26, function()
        Choose(frame.layoutButton, {
            { label = Text("itemLayoutCategories"), value = "categories" },
            { label = Text("itemLayoutOneBag"), value = "one" },
            { label = Text("itemLayoutByBag"), value = "bags" },
        }, frame.bagByBag and "bags" or frame.oneBag and "one" or "categories", function(value)
            UI.state.itemBagByBag, UI.state.itemOneBag = value == "bags", value == "one"
            UI.SaveSettings()
        end)
    end)
    UI.AddDropdownArrow(frame.layoutButton)
    frame.equipmentCategoriesButton = ItemButton(frame, "", 690, 82, 138, 26, function()
        Choose(frame.equipmentCategoriesButton, {
            { label = Text("itemEquipmentSplit"), value = false },
            { label = Text("itemEquipmentCombined"), value = true },
        }, UI.state.combineEquipmentCategories, function(value)
            UI.state.combineEquipmentCategories = value
            searchFilters.category = nil
            UI.SaveSettings()
        end)
    end)
    frame.equipmentCategoriesButton:ClearAllPoints()
    frame.equipmentCategoriesButton:SetPoint("TOPRIGHT", -18, -82)
    UI.AddDropdownArrow(frame.equipmentCategoriesButton)
    frame.resultModeButton = ItemButton(frame, "", 370, 44, 158, 26, function()
        Choose(frame.resultModeButton, {
            { label = Text("itemSearchViewItems"), value = "items" },
            { label = Text("itemSearchViewCharacters"), value = "characters" },
            { label = Text("itemSearchViewLocations"), value = "locations" },
        }, searchResultMode, function(value) searchResultMode = value end)
    end)
    UI.AddDropdownArrow(frame.resultModeButton)
    frame.clearFilters = ItemButton(frame, Text("clearFilters"), 690, 82, 138, 24, function()
        for key in pairs(searchFilters) do searchFilters[key] = nil end
        searchCharacters, selectedLocations, selectedClasses = nil, nil, nil
        searchResultMode = "items"
        searchText, pendingSearch, pendingSearchElapsed = "", nil, nil
        frame.query:SetText("")
        frame.minLevel:SetText("")
        frame.maxLevel:SetText("")
        frame:Refresh()
    end)
    frame.loadDetails = ItemButton(frame, Text("loadDetails"), 690, 44, 138, 26, function()
        if frame.detailLoading then
            ItemCollector.SetBankDetailSessionEnabled(false)
            ItemCollector.CancelItemDetails()
            return
        end
        local links = frame.unresolvedLinks or {}
        if #links > ItemCollector.MAX_DETAIL_BATCH then
            print("Ashoholic: " .. Text("detailBatchLimit", { count = ItemCollector.MAX_DETAIL_BATCH }))
            return
        end
        frame.detailLoading = true
        ItemCollector.SetBankDetailSessionEnabled(false)
        ItemCollector.SetBankDetailSessionEnabled(true)
        local requested = ItemCollector.RequestItemDetails(links, frame.loadDetails, function(progress)
            frame.detailLoading = not progress.done
            if progress.done then
                local prefix = progress.cancelled and Text("detailLoadingCancelled") or Text("detailLoadingFinished")
                if frame:IsShown() then frame:Refresh() end
                frame.status:SetText(Text("detailLoadingSummary", {
                    status = prefix, resolved = progress.resolved, unresolved = progress.unresolved,
                }))
            else
                frame.loadDetails.text:SetText(Text("cancelLoading"))
                frame.status:SetText(Text("detailLoadingProgress", {
                    completed = progress.completed, total = progress.total,
                    resolved = progress.resolved, unresolved = progress.unresolved,
                }))
            end
        end)
        if requested == 0 then
            frame.detailLoading = false
            frame:Refresh()
        end
    end)
    frame.loadDetails:ClearAllPoints()
    frame.loadDetails:SetPoint("TOPRIGHT", -18, -44)
    frame.status = UI.Label(frame, "", 18, 120, 808, 11, UI.MUTED)
    UI.NoWrap(frame.status)
    frame.queryLabel = UI.Label(frame, Text("name") .. ":", 18, 126, 54, 11, UI.MUTED)
    frame.query = UI.EditBox(frame, nil, 80, 120, 808, 24)
    frame.query:SetScript("OnTextChanged", function(self)
        pendingSearch = addon.Locale.Lower(self:GetText() or "")
        pendingSearchElapsed = 0
        frame.status:SetText(Text("updatingSearch"))
    end)
    frame.query:Hide()
    frame.levelLabel = UI.Label(frame, Text("itemLevel") .. ":", 18, 88, 85, 11, UI.MUTED)
    local function LevelBox(x, filter)
        local box = UI.EditBox(frame, nil, x, 82, 48, 24)
        box:SetNumeric(true)
        box:SetMaxLetters(5)
        box:SetScript("OnTextChanged", function(self)
            local value = self:GetText()
            searchFilters[filter] = value ~= "" and tonumber(value) or nil
            if frame.searchMode then frame:Refresh() end
        end)
        return box
    end
    frame.minLevel = LevelBox(105, "minLevel")
    frame.levelSeparator = UI.Label(frame, "-", 160, 88, 12, 11, UI.MUTED)
    frame.maxLevel = LevelBox(178, "maxLevel")
    UI.SetTabOrder({ frame.query, frame.minLevel, frame.maxLevel })
    frame.classScroll, frame.classList = UI.Scroll(frame, "AshoholicItemClassScroll", 18, 178, 220, 446)
    frame.classList:SetWidth(frame.classScroll:GetWidth())
    frame.classScroll:EnableMouseWheel(true)
    frame.classScroll:SetScript("OnMouseWheel", function(self, delta) UI.ScrollBy(self, delta) end)
    frame.classButtons, frame.expandedClasses = {}, {}
    frame.scroll, frame.list = UI.Scroll(frame, "AshoholicInventoryScroll", 18, 178, 808, 446)
    frame.scroll:EnableMouseWheel(true)
    frame.scroll:SetScript("OnMouseWheel", function(self, delta) UI.ScrollBy(self, delta) end)
    local function ClipInventoryInputs()
        local top = frame.scroll:GetVerticalScroll()
        local bottom = top + frame.scroll:GetHeight()
        for _, button in ipairs(itemButtons) do
            if button:IsShown() then
                UI.ClipScrollMouse(button, button.scrollTop, button:GetHeight(), top, bottom)
                if button.openButton and button.openButton:IsShown() then
                    UI.ClipScrollMouse(button.openButton, button.scrollTop + (button:GetHeight() - 24) / 2,
                        24, top, bottom)
                end
            end
        end
        for _, heading in ipairs(frame.categoryHeadings or {}) do
            if heading:IsShown() then UI.ClipScrollMouse(heading, heading.scrollTop, 20, top, bottom) end
        end
        for _, heading in pairs(frame.bagSections or {}) do
            if heading:IsShown() then UI.ClipScrollMouse(heading, heading.scrollTop, 24, top, bottom) end
        end
        for _, heading in ipairs(frame.bagHeadings or {}) do
            if heading:IsShown() then UI.ClipScrollMouse(heading, heading.scrollTop, 36, top, bottom) end
        end
    end
    local function ClipClassInputs()
        local top = frame.classScroll:GetVerticalScroll()
        for _, button in ipairs(frame.classButtons) do
            if button:IsShown() then
                UI.ClipScrollMouse(button, button.scrollTop, 22, top, top + frame.classScroll:GetHeight())
            end
        end
    end
    frame.scroll:HookScript("OnVerticalScroll", ClipInventoryInputs)
    frame.classScroll:HookScript("OnVerticalScroll", ClipClassInputs)
    StopResize, UpdateResize = ConfigureItemResize(frame, "inventory", 900, 480, 1060, 600)

    local wasSearchMode = false
    function frame:Refresh()
        if UI.state.itemCollapsedCategories.Unresolved then
            UI.state.itemCollapsedCategories["Other (automatic)"] = true
            UI.state.itemCollapsedCategories.Unresolved = nil
            UI.SaveSettings()
        end
        groupView = Groups.Read()
        -- Data can refresh while a filter is open; only a view change makes
        -- its anchor inappropriate. Character choices are updated below.
        if self.choiceMenu and wasSearchMode ~= self.searchMode then self.choiceMenu:Hide() end
        if wasSearchMode and not self.searchMode then expandedSearchKeys = {} end
        wasSearchMode = self.searchMode
        self.title:SetText(addon.Locale.Upper(Text(self.searchMode and "searchAll" or "inventory")))
        local characters = Characters()
        local width, height = self:GetWidth(), self:GetHeight()
        self.oneBag = UI.state.itemOneBag == true
        self.bagByBag = UI.state.itemBagByBag == true
        selectedInventory = ChooseCharacter(selectedInventory or Data.GetCurrentCharacterKey(), characters)
        if self.choiceMenu and self.choiceMenu:IsShown() and self.choiceMenu.anchor == self.characterButton then
            self.choiceMenu.SetOptions(CharacterOptions(characters, self.searchMode), selectedInventory)
        end
        local character = Selected(selectedInventory, characters)
        local selectedCharacterCount = 0
        if self.searchMode then
            if searchCharacters then
                for _, entry in ipairs(characters) do
                    if searchCharacters[CharacterKey(entry)] then selectedCharacterCount = selectedCharacterCount + 1 end
                end
            end
            self.characterLabel:SetText(not searchCharacters and Text("charactersAllSelected")
                or Text("selectedCharactersCount", { count = selectedCharacterCount }))
        else
            self.characterLabel:SetText(character and ((character.accountName or Text("account")) .. " / "
                .. character.name) or Text("noSavedCharacters"))
        end
        for key, button in pairs(self.locationButtons) do
            button:SetBackdropBorderColor(unpack(key == activeLocation and UI.GOLD or UI.BUTTON_BORDER))
            UI.SetVisible(button, not self.searchMode)
        end
        UI.SetVisible(self.createGroup, not self.searchMode and not self.oneBag and not self.bagByBag)
        UI.SetVisible(self.manageGroups, not self.searchMode and not self.oneBag and not self.bagByBag)
        self.layoutButton.text:SetText(self.bagByBag and Text("byBag")
            or self.oneBag and Text("oneBag") or Text("categories"))
        UI.SetVisible(self.equipmentCategoriesButton, not self.searchMode and not self.oneBag and not self.bagByBag)
        self.resultModeButton.text:SetText(searchResultMode == "characters" and Text("sortCharacter")
            or searchResultMode == "locations" and Text("sortLocation") or Text("sortItem"))
        self.equipmentCategoriesButton.text:SetText(UI.state.combineEquipmentCategories
            and Text("equipmentCombined") or Text("equipmentSplit"))
        UI.SetVisible(self.query, self.searchMode)
        UI.SetVisible(self.queryLabel, self.searchMode)
        UI.SetVisible(self.levelLabel, self.searchMode)
        UI.SetVisible(self.levelSeparator, self.searchMode)
        UI.SetVisible(self.minLevel, self.searchMode)
        UI.SetVisible(self.maxLevel, self.searchMode)
        UI.SetVisible(self.classScroll, self.searchMode)
        self.scroll:ClearAllPoints()
        self.scroll:SetPoint("TOPLEFT", self.searchMode and 250 or 18, -178)
        self.scroll:SetWidth((self.searchMode and width - 274 or width - 42) - UI.SCROLLBAR_WIDTH)
        self.scroll:SetHeight(math.max(100, height - 204))
        self.list:SetWidth(self.scroll:GetWidth())
        self.classScroll:SetHeight(self.scroll:GetHeight())
        self.query:SetWidth(width - 104)
        UI.SetVisible(self.layoutButton, not self.searchMode)
        UI.SetVisible(self.resultModeButton, self.searchMode)
        UI.SetVisible(self.clearFilters, self.searchMode)
        UI.SetVisible(self.filterButtons.location, self.searchMode)
        UI.SetVisible(self.filterButtons.quality, self.searchMode)
        UI.SetVisible(self.filterButtons.slot, self.searchMode)
        self.status:ClearAllPoints()
        self.status:SetPoint("TOPLEFT", self.searchMode and 250 or 18, self.searchMode and -90 or -120)
        self.status:SetWidth(self.searchMode and width - 430 or width - 42)
        local filterWidth = math.floor((width - 54) / (#searchFilterControls + 1))
        for index, filter in ipairs(searchFilterControls) do
            local button = self.filterButtons[filter.key]
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", 18 + (index - 1) * (filterWidth + 4), -148)
            button:SetWidth(filterWidth)
        end
        self.clearFilters:ClearAllPoints()
        self.clearFilters:SetPoint("TOPLEFT", 18 + #searchFilterControls * (filterWidth + 4), -148)
        self.clearFilters:SetWidth(filterWidth)
        for key, button in pairs(self.filterButtons) do
            local label
            for _, filter in ipairs(searchFilterControls) do
                if filter.key == key then label = Text(filter.localeKey); break end
            end
            local choice
            if key == "location" and selectedLocations then
                local count, last = 0, nil
                for _, location in ipairs(searchLocations) do
                    if selectedLocations[location.key] then count, last = count + 1, LocationLabel(location) end
                end
                choice = count == 1 and last or Text("selectedCount", { count = count })
            else
                choice = key == "location" and Text("all") or CurrentFilterLabel(key, characters)
            end
            if #choice > 16 then choice = string.sub(choice, 1, 13) .. "..." end
            button.text:SetText(label .. ": " .. choice)
        end
        local items, contentHeight, hasBagSnapshots = {}, 0, false
        for _, heading in pairs(self.bagSections or {}) do heading:Hide() end
        if self.searchMode then
            if not self.auctionCategories then
                local categories, problem = Data.GetAuctionCategories()
                if not categories then error("Ashoholic: " .. problem) end
                self.auctionCategories = categories
            end
            local treeEntries = { { label = Text("allItemClasses") } }
            for _, category in ipairs(self.auctionCategories) do
                treeEntries[#treeEntries + 1] = { label = category.name, class = category.name,
                    expandable = #category.subclasses > 0 }
                if self.expandedClasses[category.name] then
                    for _, sub in ipairs(category.subclasses) do
                        treeEntries[#treeEntries + 1] = {
                            label = sub, class = category.name, subclass = sub,
                        }
                    end
                end
            end
            for index, entry in ipairs(treeEntries) do
                local button = self.classButtons[index]
                if not button then
                    button = ItemButton(self.classList, "", 0, 0, 140, 22, function() end)
                    self.classButtons[index] = button
                end
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", 0, -(index - 1) * 23)
                button.scrollTop = (index - 1) * 23
                button:SetWidth(self.classScroll:GetWidth())
                local indent = entry.subclass and 26 or 9
                button.text:ClearAllPoints()
                button.text:SetPoint("LEFT", button, "LEFT", indent, 0)
                button.text:SetWidth(math.max(1, button:GetWidth() - indent - 9))
                button.text:SetText((entry.expandable
                    and (self.expandedClasses[entry.class] and "[-] " or "[+] ") or "") .. entry.label)
                button.text:SetJustifyH("LEFT")
                local key = entry.class and ClassKey(entry.class, entry.subclass)
                local selected = key and selectedClasses and selectedClasses[key]
                    or not key and not selectedClasses
                UI.Paint(button.text, selected and UI.GOLD or entry.subclass and UI.MUTED or UI.STYLE.buttonText)
                button:SetBackdropBorderColor(unpack(selected and UI.GOLD
                    or entry.subclass and UI.BACKGROUND or UI.BUTTON_BORDER))
                UI.Tip(button, entry.label, entry.subclass and Text("itemSubclassTip", { class = entry.class })
                    or entry.class and Text("itemClassTip")
                    or Text("allItemClassesTip"))
                button:SetScript("OnClick", function()
                    local control = type(IsControlKeyDown) == "function" and IsControlKeyDown()
                    if not key then
                        selectedClasses = nil
                    elseif control then
                        selectedClasses = selectedClasses or {}
                        if selectedClasses[key] then
                            selectedClasses[key] = nil
                        else
                            selectedClasses[key] = { class = entry.class, subclass = entry.subclass }
                        end
                    else
                        selectedClasses = { [key] = { class = entry.class, subclass = entry.subclass } }
                    end
                    if entry.expandable and not control then
                        self.expandedClasses[entry.class] = not self.expandedClasses[entry.class]
                    end
                    self:Refresh()
                end)
                button:Show()
            end
            for index = #treeEntries + 1, #self.classButtons do self.classButtons[index]:Hide() end
            self.classList:SetHeight(math.max(self.classScroll:GetHeight(), #treeEntries * 23))
            UI.ClampScroll(self.classScroll, self.classList:GetHeight(), self.classScroll:GetHeight())
            ClipClassInputs()
            local coverage
            items, coverage = AllItems(searchText)
            self.selectionPrompt = nil
            if searchCharacters and selectedCharacterCount == 0 then
                self.selectionPrompt = Text("selectCharacterToSearch")
            elseif selectedLocations and not next(selectedLocations) then
                self.selectionPrompt = Text("selectLocationToSearch")
            elseif selectedClasses and not next(selectedClasses) then
                self.selectionPrompt = Text("selectItemClassToSearch")
            end
            if self.selectionPrompt then
                self.status:SetText(self.selectionPrompt)
            elseif searchFilters.minLevel and searchFilters.maxLevel
                and searchFilters.minLevel > searchFilters.maxLevel then
                self.status:SetText(Text("minimumLevelExceedsMaximum"))
            else
                self.status:SetText(Text("searchResultCoverage", {
                    results = #items, observed = coverage.observed, unobserved = coverage.missing,
                }))
            end
            self.searchAll.text:SetText(Text("inventory"))
        else
            self.searchAll.text:SetText(Text(self.returnToSearch and "backToResults" or "searchAll"))
            local snapshots = {}
            local missingLocations = {}
            for _, location in ipairs(locations) do
                if location.key ~= "all"
                    and (location.key ~= "keyring" or UI.state.showKeyringItems)
                    and (activeLocation == "all" or activeLocation == location.key
                        or activeLocation == "bags" and self.bagByBag and location.key == "keyring") then
                    local snapshot = character and character[location.key]
                    if snapshot then
                        snapshots[#snapshots + 1] = {
                            snapshot = snapshot, key = location.key, location = LocationLabel(location),
                        }
                    else
                        missingLocations[#missingLocations + 1] = LocationLabel(location)
                    end
                end
            end
            if #snapshots > 0 then
                hasBagSnapshots = true
                local stackItems = {}
                if self.bagByBag then
                    local columns = math.max(1, math.floor((self.scroll:GetWidth() - 86) / ITEM_PITCH))
                    local cursor, headingIndex = 0, 0
                    self.bagHeadings = self.bagHeadings or {}
                    self.bagSections, self.collapsedBagSections = self.bagSections or {}, self.collapsedBagSections or {}
                    for _, source in ipairs(snapshots) do
                        local sectionKey = source.key == "keyring" and "bags" or source.key
                        local section = self.bagSections[sectionKey]
                        if not section then
                            section = ItemButton(self.list, "", 4, 0, self.list:GetWidth() - 8, 24, function()
                                self.collapsedBagSections[sectionKey] = not self.collapsedBagSections[sectionKey]
                                self:Refresh()
                            end)
                            section.text:SetJustifyH("LEFT")
                            self.bagSections[sectionKey] = section
                        end
                        local collapsed = self.collapsedBagSections[sectionKey]
                        local used, total = 0, 0
                        for _, container in ipairs(source.snapshot.containers) do
                            used, total = used + #container.items, total + container.slots
                        end
                        if source.key ~= "keyring" then
                            section.text:SetText((collapsed and "+ " or "- ")
                                .. ObservedLocationTitle(source.key)
                                .. " - " .. Text("itemSlotsUsed", {
                                    used = UI.FormatNumber(used), total = UI.FormatNumber(total),
                                }))
                            section:ClearAllPoints()
                            section:SetPoint("TOPLEFT", 4, -cursor)
                            section:SetWidth(self.list:GetWidth() - 8)
                            section.text:SetWidth(self.list:GetWidth() - 26)
                            section.scrollTop = cursor
                            UI.Tip(section, ObservedLocationTitle(source.key),
                                Text(collapsed and "itemObservedExpandTip" or "itemObservedCollapseTip", {
                                    time = UI.FormatLastSeen(source.snapshot.updatedAt),
                                }))
                            section:Show()
                            cursor = cursor + 30
                        end
                        local orderedContainers = {}
                        for _, container in ipairs(source.snapshot.containers) do
                            if container.slots > 0 or container.bagItemId ~= nil then
                                orderedContainers[#orderedContainers + 1] = container
                            end
                        end
                        table.sort(orderedContainers, function(left, right) return left.bag < right.bag end)
                        for _, container in ipairs(collapsed and {} or orderedContainers) do
                            headingIndex = headingIndex + 1
                            local heading = self.bagHeadings[headingIndex]
                            if not heading then
                                heading = CreateFrame("Button", nil, self.list)
                                heading:SetSize(72, 36)
                                heading.text = UI.Label(heading, "", 36, 12, 36, 10, UI.MUTED)
                                heading.icon = heading:CreateTexture(nil, "ARTWORK")
                                heading.icon:SetSize(32, 32)
                                heading.icon:SetPoint("TOPLEFT")
                                self.bagHeadings[headingIndex] = heading
                            end
                            local bagName = source.key == "bags" and container.bag == 0
                                and Text("itemBackpack")
                                or source.key == "personalBank" and container.bag == -1
                                and Text("itemBank")
                                or source.key == "keyring" and Text("locationKeyring")
                                or source.key == "bags" and Text("itemContainerName", {
                                    number = container.bag,
                                })
                                or source.key == "personalBank" and Text("itemBankContainerName", {
                                    number = container.bag - 4,
                                })
                                or Text("itemLocationContainerName", {
                                    location = ObservedLocationTitle(source.key), number = container.bag + 1,
                                })
                            heading.containerName = bagName
                            heading.text:SetText(container.freeSlots ~= nil and UI.FormatNumber(container.freeSlots) or "?")
                            local slotTip = container.freeSlots ~= nil
                                and Text("itemFreeSlots", {
                                    free = UI.FormatNumber(container.freeSlots), total = container.slots,
                                })
                                or Text("itemFreeSlotsUnknown", { total = container.slots })
                            UI.Tip(heading, bagName, slotTip)
                            heading:ClearAllPoints()
                            heading:SetPoint("TOPLEFT", 4, -cursor)
                            heading.scrollTop = cursor
                            heading:Show()
                            local texture = source.key == "keyring" and "Interface\\ContainerFrame\\KeyRing-Bag-Icon"
                                or source.key == "personalBank" and container.bag == -1
                                    and "Interface\\Icons\\INV_Misc_Coin_01"
                                or source.key == "extendedBank" and "Interface\\Icons\\INV_Enchant_VoidSphere"
                                or source.key == "warbandItems" and "Interface\\Icons\\INV_Misc_Bag_10_Blue"
                                or container.bag == 0 and "Interface\\Buttons\\Button-Backpack-Up"
                                or container.bagIcon or "Interface\\Icons\\INV_Misc_Bag_08"
                            heading.icon:SetTexture(texture)
                            heading.icon:Show()
                            local bagItems = {}
                            for _, savedItem in ipairs(container.items) do bagItems[#bagItems + 1] = savedItem end
                            table.sort(bagItems, function(left, right) return left.slot < right.slot end)
                            for index, savedItem in ipairs(bagItems) do
                                local item = UI.Clone(savedItem)
                                item.container, item.locationKey = container.bag, source.key
                                item.displayX = ((index - 1) % columns) * ITEM_PITCH + 80
                                item.displayY = cursor + math.floor((index - 1) / columns) * ITEM_ROW_HEIGHT
                                item.sources = { { character = character, location = source.location,
                                    count = item.count, updatedAt = source.snapshot.updatedAt,
                                    container = container.bag, slot = item.slot } }
                                stackItems[#stackItems + 1] = item
                            end
                            cursor = cursor + math.max(1, math.ceil(#bagItems / columns)) * ITEM_ROW_HEIGHT + 8
                        end
                        cursor = cursor + 6
                    end
                    self.bagContentHeight = cursor
                    for index = headingIndex + 1, #self.bagHeadings do
                        self.bagHeadings[index]:Hide()
                        self.bagHeadings[index].icon:Hide()
                    end
                else
                    for _, source in ipairs(snapshots) do
                        for _, item in ipairs(SnapshotItems(source.snapshot)) do
                            item.locationKey = source.key
                            AddItem(stackItems, item, character, source.location, source.snapshot.updatedAt)
                        end
                    end
                end
                items = stackItems
                if not self.bagByBag then
                    if not self.oneBag then
                        local visibleItems = {}
                        for _, item in ipairs(items) do
                            if not Groups.IsInventoryHidden(ItemCategory(item), groupView) then
                                visibleItems[#visibleItems + 1] = item
                            end
                        end
                        items = visibleItems
                        local present = {}
                        for _, item in ipairs(items) do present[ItemCategory(item)] = true end
                        self.groupTotals = {}
                        for _, item in ipairs(items) do
                            local category = ItemCategory(item)
                            local current = category
                            while current do
                                self.groupTotals[current] = (self.groupTotals[current] or 0)
                                    + (item.emptyGroup and 0 or item.count or 1)
                                if not present[current] then
                                    items[#items + 1], present[current] = { emptyGroup = current }, true
                                end
                                current = groupView.parents[current]
                            end
                        end
                    end
                    local categoryOrder = {}
                    for index, group in ipairs(Groups.LayoutTree(groupView)) do categoryOrder[group.name] = index end
                    table.sort(items, function(left, right)
                        local leftCategory, rightCategory = ItemCategory(left), ItemCategory(right)
                        if leftCategory ~= rightCategory then
                            local a, b = categoryOrder[leftCategory], categoryOrder[rightCategory]
                            if a or b then return (a or 1000) < (b or 1000) end
                            return leftCategory < rightCategory
                        end
                        return string.lower(left.name or "") < string.lower(right.name or "")
                    end)
                    if not self.oneBag then
                        local visible = {}
                        for _, item in ipairs(items) do
                            local parent = groupView.parents[ItemCategory(item)]
                            if not parent or not Groups.Hidden(parent, groupView) then visible[#visible + 1] = item end
                        end
                        items = visible
                    end
                end
                local capacity, knownCapacity, freeSlots, occupied = 0, 0, 0, 0
                for _, source in ipairs(snapshots) do
                    for _, container in ipairs(source.snapshot.containers) do
                        if source.key ~= "keyring" then
                            capacity = capacity + container.slots
                            occupied = occupied + #container.items
                            if container.freeSlots ~= nil then
                                knownCapacity = knownCapacity + container.slots
                                freeSlots = freeSlots + container.freeSlots
                            end
                        end
                    end
                end
                local freeSummary = knownCapacity < capacity and Text("itemFreeCapacityUnknown")
                    or Text("itemFreeCount", { count = UI.FormatNumber(freeSlots) })
                local status = Text("itemCapacityUsed", {
                    used = UI.FormatNumber(occupied), total = UI.FormatNumber(capacity),
                }) .. "  |  " .. freeSummary
                if #missingLocations > 0 then
                    status = status .. " " .. Text("itemUnobservedLocations", {
                        locations = table.concat(missingLocations, ", "),
                    })
                end
                self.status:SetText(status)
            else
                self.status:SetText(Text("itemLocationNotObservedYet", {
                    location = LocationTitle(activeLocation),
                }))
            end
        end
        local unresolvedLinks, seenLinks = {}, {}
        local function AddUnresolvedLink(item)
            if (NeedsItemDetails(item) or item.searchUnresolved) and item.link and not seenLinks[item.link] then
                unresolvedLinks[#unresolvedLinks + 1] = item.link
                seenLinks[item.link] = true
            end
        end
        for _, item in ipairs(items) do
            if self.searchMode and item.sources then
                for _, source in ipairs(item.sources) do AddUnresolvedLink(source.item) end
            else
                AddUnresolvedLink(item)
            end
        end
        self.unresolvedLinks = unresolvedLinks
        if self.searchMode and not self.selectionPrompt then
            self.status:SetText(self.status:GetText() .. " | "
                .. Text("unresolvedDetailsCount", { count = #unresolvedLinks }))
        end
        self.loadDetails.text:SetText(self.detailLoading and Text("cancelLoading")
            or Text("loadDetailsCount", { count = #unresolvedLinks }))
        UI.SetVisible(self.loadDetails, self.detailLoading or #unresolvedLinks > 0)

        local columns = math.max(1, math.floor((self.scroll:GetWidth() - 12) / ITEM_PITCH))
        local rowHeight = ITEM_ROW_HEIGHT
        local groupCount, previousCategory, categoryIndex = 0, nil, 0
        local groupColumns, groupIndent = columns, 0
        local cursorY, unresolvedHeadingShown = 0, false
        local categoryTotals = self.groupTotals or {}
        for index, item in ipairs(items) do
            local y, skipItem
            local searchExpanded = self.searchMode and expandedSearchKeys[item.key] == true
            if self.searchMode then
                if item.searchUnresolved and not unresolvedHeadingShown then
                    if not self.unresolvedHeading then
                        self.unresolvedHeading = UI.Label(self.list, Text("unresolvedFilterDetails"), 4, 0,
                            self.list:GetWidth() - 8, 11, UI.GOLD)
                    end
                    self.unresolvedHeading:ClearAllPoints()
                    self.unresolvedHeading:SetPoint("TOPLEFT", 4, -cursorY)
                    self.unresolvedHeading:Show()
                    unresolvedHeadingShown = true
                    cursorY = cursorY + 22
                end
                y = cursorY
                rowHeight = searchExpanded and 82 or 56
                cursorY = cursorY + rowHeight
            elseif self.bagByBag then
                y = item.displayY
            elseif self.oneBag then
                y = math.floor((index - 1) / columns) * rowHeight
            else
                local category = ItemCategory(item)
                if category ~= previousCategory then
                    if previousCategory then
                        cursorY = cursorY + math.ceil(groupCount / groupColumns) * rowHeight
                    end
                    cursorY = cursorY + 24
                    groupCount = 0
                    previousCategory = category
                    self.categoryHeadings = self.categoryHeadings or {}
                    categoryIndex = categoryIndex + 1
                    local heading = self.categoryHeadings[categoryIndex]
                    if not heading then
                        heading = ItemButton(self.list, "", 4, 0, self.list:GetWidth() - 8, 20, function() end)
                        heading:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                        heading:SetScript("OnReceiveDrag", function(self)
                            AssignCursorToCategory(self.category)
                        end)
                        self.categoryHeadings[categoryIndex] = heading
                    end
                    local headingCategory = category
                    heading.category = category
                    heading.text:SetText((UI.state.itemCollapsedCategories[category] and "+ " or "- ")
                        .. Groups.Label(category) .. "  (" .. (categoryTotals[category] or 0) .. ")")
                    heading.text:SetJustifyH("LEFT")
                    local depth, parent = 0, groupView.parents[category]
                    while parent do depth, parent = depth + 1, groupView.parents[parent] end
                    groupIndent = depth * 14
                    groupColumns = math.max(1, math.floor((self.scroll:GetWidth() - 12 - groupIndent) / ITEM_PITCH))
                    heading.text:ClearAllPoints()
                    heading.text:SetPoint("LEFT", heading, "LEFT", 9, 0)
                    heading:ClearAllPoints()
                    heading:SetPoint("TOPLEFT", 4 + depth * 14, -(cursorY - 24))
                    heading.scrollTop = cursorY - 24
                    heading:SetWidth(math.max(1, self.list:GetWidth() - 8 - depth * 14))
                    heading:SetHeight(20)
                    heading:SetScript("OnClick", function(_, mouseButton)
                        if mouseButton ~= "RightButton" and AssignCursorToCategory(headingCategory) then return end
                        if mouseButton == "RightButton" and UI.state.itemCustomGroups[headingCategory] then
                            local deleteKeyword = Text("itemGroupDeleteKeyword")
                            UI.Dialog(Text("itemGroupManageTitle"), Text("itemGroupManagePrompt", {
                                keyword = deleteKeyword,
                            }), {
                                box = headingCategory, singleLine = true, primary = Text("itemGroupApply"),
                                validate = function(name)
                                    if name == deleteKeyword then return nil end
                                    return ValidateGroupName(name, headingCategory)
                                end,
                                onAccept = function(name)
                                    if name == deleteKeyword then
                                        UI.Dialog(Text("itemGroupDeleteTitle"), Text("itemGroupDeletePrompt", {
                                            name = Groups.Label(headingCategory),
                                        }), {
                                            primary = Text("delete"),
                                            onAccept = function() Groups.Delete(headingCategory) end,
                                        })
                                    else Groups.Rename(headingCategory, name) end
                                end,
                            })
                            return
                        end
                        local collapsed = not UI.state.itemCollapsedCategories[headingCategory]
                        UI.state.itemCollapsedCategories[headingCategory] = collapsed and true or nil
                        UI.SaveSettings()
                        frame:Refresh()
                    end)
                    heading:Show()
                    cursorY = cursorY + 22
                end
                skipItem = item.emptyGroup or UI.state.itemCollapsedCategories[category] == true
                if not skipItem then
                    y = cursorY + math.floor(groupCount / groupColumns) * rowHeight
                    item.displayColumn = groupCount % groupColumns
                    item.displayX = 4 + groupIndent + item.displayColumn * ITEM_PITCH
                    groupCount = groupCount + 1
                end
            end
            local button = itemButtons[index]
            if skipItem then
                if button then button.item = nil; button:Hide() end
            else
                button = button or MakeItemButton(self.list, index)
                button.scrollTop = y
                button.item = not item.empty and item or nil
                button.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                local qualityColor = type(ITEM_QUALITY_COLORS) == "table" and item.quality ~= nil
                    and ITEM_QUALITY_COLORS[item.quality] or nil
                if qualityColor then
                    button.qualityBorder:SetBackdropBorderColor(qualityColor.r, qualityColor.g, qualityColor.b, 1)
                else
                    button.qualityBorder:SetBackdropBorderColor(unpack(UI.BUTTON_BORDER))
                end
                if self.searchMode then
                    button.count:SetText("")
                    button:ClearAllPoints()
                    button:SetPoint("TOPLEFT", 4, -y)
                    button:SetSize(self.list:GetWidth() - 8, rowHeight - 4)
                    button.icon:SetSize(ITEM_SIZE, ITEM_SIZE)
                    button.icon:ClearAllPoints()
                    button.icon:SetPoint("LEFT", 6, 0)
                    button.qualityBorder:ClearAllPoints()
                    button.qualityBorder:SetSize(ITEM_SIZE + 4, ITEM_SIZE + 4)
                    button.qualityBorder:SetPoint("LEFT", 4, 0)
                    if not button.label then button.label = UI.Label(button, "", 58, 8, 620, 11, UI.TEXT) end
                    button.label:SetWidth(self.list:GetWidth() - 150)
                    button.label:SetText((item.searchUnresolved and (Text("unresolvedPrefix") .. " ") or "")
                        .. (item.name or Text("itemFallbackName", { id = item.itemId })) .. "  x" .. item.count
                        .. "  |  " .. item.accountName .. " / " .. item.characterName .. "  |  " .. item.locationName)
                    button.label:Show()
                    if searchExpanded then
                        local quality = item.quality ~= nil
                            and QualityName(item.quality) or Text("unknownQuality")
                        local details = Text("itemSearchDetail", {
                            category = Groups.Label(item.category), quality = quality,
                            seen = UI.FormatLastSeen(item.updatedAt),
                        })
                        if item.slotName then details = details .. " | " .. Text("slotLabel", { slot = item.slotName }) end
                        if NeedsItemDetails(item) then details = details .. " | " .. Text("someItemDetailsUnresolved") end
                        if item.variantComplete == false then details = details .. " | " .. Text("variantDetailsIncomplete") end
                        if not button.detailLabel then
                            button.detailLabel = UI.Label(button, "", 58, 34, 610, 10, UI.MUTED)
                        end
                        button.detailLabel:SetWidth(self.list:GetWidth() - 150)
                        button.detailLabel:SetText(details)
                        button.detailLabel:Show()
                    elseif button.detailLabel then
                        button.detailLabel:Hide()
                    end
                    button:SetScript("OnClick", function(self, mouseButton)
                        if HandleItemModifiedClick(self.item, mouseButton) then return end
                        expandedSearchKeys[self.item.key] = not expandedSearchKeys[self.item.key]
                        frame:Refresh()
                    end)
                    if not button.openButton then
                        button.openButton = ItemButton(button, Text("open"), self.list:GetWidth() - 76, 15, 62, 24, function()
                            local result = button.item
                            if not result then return end
                            if result.locationKey == "gear" then
                                ShowEquipment(result.accountId .. "\031" .. result.characterGuid)
                                return
                            end
                            selectedInventory = result.accountId .. "\031" .. result.characterGuid
                            activeLocation = result.locationKey
                            self.returnToSearch = true
                            self.searchMode = false
                            self:Refresh()
                        end)
                    end
                    button.openButton:ClearAllPoints()
                    button.openButton:SetPoint("RIGHT", button, "RIGHT", -8, 0)
                    UI.SetVisible(button.openButton, item.characterGuid ~= nil)
                else
                    local column = item.displayColumn or (index - 1) % columns
                    local x = (self.bagByBag or not self.oneBag) and item.displayX or column * ITEM_PITCH + 4
                    button:ClearAllPoints()
                    button:SetPoint("TOPLEFT", x, -y)
                    button:SetSize(ITEM_SIZE, ITEM_SIZE)
                    button.icon:ClearAllPoints()
                    button.icon:SetAllPoints(button)
                    button.qualityBorder:ClearAllPoints()
                    button.qualityBorder:SetAllPoints(button)
                    if button.label then button.label:Hide() end
                    if button.detailLabel then button.detailLabel:Hide() end
                    if button.openButton then button.openButton:Hide() end
                    button:SetScript("OnClick", function(self, mouseButton)
                        local item = self.item
                        if HandleItemModifiedClick(item, mouseButton) then return end
                        if mouseButton == "RightButton" and item and UI.state.itemCategoryOverrides[item.itemId] then
                            UI.Dialog(Text("resetItemCategory"), Text("resetItemCategoryPrompt"), {
                                primary = Text("reset"), onAccept = function()
                                    Groups.Assign(item.itemId, nil)
                                end,
                            })
                            return
                        end
                        RequestSavedItemDetails(self, item)
                    end)
                    button.count:SetText(item.count and item.count > 1 and tostring(item.count) or "")
                end
                button:Show()
            end
        end
        -- Empty category placeholders leave holes in this pool, so # cannot
        -- identify every stale icon after a category has been hidden.
        for index, button in pairs(itemButtons) do
            if index > #items then button.item = nil; button:Hide() end
        end
        if self.unresolvedHeading and not unresolvedHeadingShown then self.unresolvedHeading:Hide() end
        if not self.searchMode and not self.oneBag and not self.bagByBag then
            for index = categoryIndex + 1, #(self.categoryHeadings or {}) do
                self.categoryHeadings[index]:Hide()
            end
        else
            for _, heading in ipairs(self.categoryHeadings or {}) do heading:Hide() end
        end
        if self.searchMode or not self.bagByBag or not hasBagSnapshots then
            for _, heading in ipairs(self.bagHeadings or {}) do heading:Hide(); heading.icon:Hide() end
        end
        if self.searchMode then
            contentHeight = math.max(self.scroll:GetHeight(), cursorY)
        elseif self.bagByBag then
            contentHeight = math.max(self.scroll:GetHeight(), self.bagContentHeight or 0)
        elseif self.oneBag then
            contentHeight = math.max(self.scroll:GetHeight(), math.ceil(#items / columns) * rowHeight)
        else
            contentHeight = math.max(self.scroll:GetHeight(), cursorY + math.ceil(groupCount / groupColumns) * rowHeight)
        end
        self.list:SetHeight(contentHeight)
        UI.ClampScroll(self.scroll, contentHeight, self.scroll:GetHeight())
        ClipInventoryInputs()
    end
    frame:SetScript("OnShow", function()
        KeepItemWindowOnScreen(frame, "inventory")
        frame:Refresh()
    end)
    frame:SetScript("OnHide", function()
        StopResize()
        if frame.choiceMenu then frame.choiceMenu:Hide() end
        draggedItemId = nil
        if dragPreview then dragPreview:Hide() end
        if frame.detailLoading then ItemCollector.CancelItemDetails() end
        searchText, pendingSearch, pendingSearchElapsed = "", nil, nil
        expandedSearchKeys = {}
        wasSearchMode = false
        frame.searchMode = false
        frame.returnToSearch = false
        frame.query:SetText("")
        pendingSearch, pendingSearchElapsed = nil, nil
    end)
    frame:SetScript("OnUpdate", function(_, elapsed)
        UpdateResize()
        if pendingSearch == nil or not frame.searchMode then return end
        pendingSearchElapsed = pendingSearchElapsed + elapsed
        if pendingSearchElapsed >= 0.3 then
            searchText, pendingSearch, pendingSearchElapsed = pendingSearch, nil, nil
            frame:Refresh()
        end
    end)
    frame:SetScript("OnSizeChanged", function()
        if frame:IsShown() then frame:Refresh() end
    end)
    frame:Hide()
    return frame
end

local STAT_SECTIONS = {
    { key = "Base", title = "statSectionBase", side = 1, fields = {
        { "Strength", "statStrength" }, { "Agility", "statAgility" }, { "Stamina", "statStamina" },
        { "Intellect", "statIntellect" }, { "Spirit", "statSpirit" }, { "Armor", "statArmor" },
    } },
    { key = "Melee", title = "statSectionMelee", side = 1, fields = {
        { "Damage", "statDamage" }, { "Speed", "statSpeed" }, { "Power", "statAttackPower" },
        { "Hit", "statHitRating" }, { "Crit", "statCrit" }, { "Expertise", "statExpertise" },
    } },
    { key = "Ranged", title = "statSectionRanged", side = 1, fields = {
        { "Damage", "statDamage" }, { "Speed", "statSpeed" }, { "Power", "statAttackPower" },
        { "Hit", "statHitRating" }, { "Crit", "statCrit" },
    } },
    { key = "Spell", title = "statSectionSpell", side = 2, fields = {
        { "Damage", "statSpellDamage" }, { "Healing", "statHealing" }, { "Hit", "statHitRating" },
        { "Crit", "statCrit" }, { "Haste", "statHasteRating" }, { "ManaRegen", "statManaRegen" },
    } },
    { key = "Defenses", title = "statSectionDefenses", side = 2, fields = {
        { "Armor", "statArmor" }, { "Versatility", "statVersatility" }, { "Dodge", "statDodge" },
        { "Parry", "statParry" }, { "Block", "statBlock" }, { "Mastery", "statMastery" },
    } },
    { key = "Resistances", title = "statSectionResistances", side = 2, fields = {
        { "Holy", "statHoly" }, { "Fire", "statFire" }, { "Nature", "statNature" },
        { "Frost", "statFrost" }, { "Shadow", "statShadow" }, { "Arcane", "statArcane" },
    } },
}

local function FormatStat(value, key)
    if value == nil then return Text("unknown") end
    if type(value) == "string" then return value end
    if key == "Crit" or key == "Dodge" or key == "Parry" or key == "Block" then
        return string.format("%.2f%%", value)
    end
    if value == math.floor(value) then return tostring(value) end
    return string.format("%.2f", value)
end

local EQUIPMENT_STATS_WIDTH = 420

-- Keep the left edge fixed when possible. If expansion would go off-screen,
-- move the whole window left without changing the equipment panel's width.
local function ResizeEquipmentGeometry(geometry, showing)
    local function HorizontalAnchor(point)
        if string.find(point, "LEFT", 1, true) then return 0 end
        if string.find(point, "RIGHT", 1, true) then return 1 end
        return 0.5
    end
    local screenWidth = UIParent:GetWidth()
    local anchor = HorizontalAnchor(geometry.point)
    local relativeAnchor = HorizontalAnchor(geometry.relativePoint)
    local left = screenWidth * relativeAnchor + geometry.x - geometry.width * anchor
    local width = geometry.width + (showing and EQUIPMENT_STATS_WIDTH or -EQUIPMENT_STATS_WIDTH)
    width = math.min(width, screenWidth - 32)
    left = math.max(0, math.min(left, screenWidth - width))
    geometry.x = left - screenWidth * relativeAnchor + width * anchor
    geometry.width, geometry.statsVisible = width, showing
    return geometry
end

BuildEquipmentWindow = function()
    local frame = CreateFrame("Frame", "AshoholicEquipmentFrame", UIParent)
    local savedGeometry = Data.GetItemWindow("equipment")
    LoadItemWindowGeometry(frame, "equipment", 1120, 710)
    frame.statsVisible = not savedGeometry or savedGeometry.statsVisible ~= false
    local maxWidth, maxHeight = math.max(900, UIParent:GetWidth() - 32), math.max(560, UIParent:GetHeight() - 32)
    local function EquipmentWidths()
        if frame.statsVisible then return 900, 1120, 0 end
        return 480, 700, EQUIPMENT_STATS_WIDTH
    end
    local minimum, _, reserved = EquipmentWidths()
    frame:SetSize(math.max(minimum, math.min(frame:GetWidth(), math.max(minimum, maxWidth - reserved))),
        math.max(560, math.min(frame:GetHeight(), maxHeight)))
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(40)
    frame:SetToplevel(true)
    table.insert(UISpecialFrames, "AshoholicEquipmentFrame")
    frame:SetBackdrop(UI.Backdrop())
    frame:SetBackdropColor(unpack(UI.BACKGROUND))
    frame:SetBackdropBorderColor(unpack(UI.BORDER))
    UI.surfaces[frame] = UI.BACKGROUND
    UI.windowSurfaces[frame] = { "equipmentBackgroundOpacity", "equipmentBorderOpacity" }
    UI.PaintSurface(frame)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetMinResize(480, 560)
    frame:SetMaxResize(maxWidth, maxHeight)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnMouseDown", function(self)
        self:Raise()
        if self.choiceMenu then self.choiceMenu:Hide() end
    end)
    frame:SetScript("OnDragStart", function(self)
        self:Raise()
        if not self.maximizeButton.IsMaximized() then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if not self.maximizeButton.IsMaximized() then SaveItemWindowGeometry(self, "equipment") end
    end)
    UI.Label(frame, Text("equipment"), 18, 14, 460, 17, UI.GOLD)
    frame.closeButton = ItemButton(frame, "X", 0, 0, 24, 25, function() frame:Hide() end)
    frame.closeButton:ClearAllPoints()
    frame.closeButton:SetPoint("TOPRIGHT", -16, -12)
    frame.closeButton.text:ClearAllPoints()
    frame.closeButton.text:SetPoint("CENTER", frame.closeButton, "CENTER", 0, 0)
    frame.closeButton.text:SetWidth(20)
    frame.closeButton.text:SetJustifyH("CENTER")
    local StopResize, UpdateResize
    frame.maximizeButton = UI.MaximizeButton(frame, 0, 12, 25, function() return 1 end,
        function() StopResize(); SaveItemWindowGeometry(frame, "equipment") end, true)
    frame.maximizeButton:ClearAllPoints()
    frame.maximizeButton:SetPoint("TOPRIGHT", -48, -12)
    frame.settingsButton = ItemButton(frame, Text("settings"), 0, 0, 86, 25, function()
        UI.ShowSettings("Inventory")
    end)
    frame.settingsButton:ClearAllPoints()
    frame.settingsButton:SetPoint("RIGHT", frame.maximizeButton, "LEFT", -6, 0)
    frame.statsToggle = ItemButton(frame, "", 0, 0, 26, 25, function()
        local showing = not frame.statsVisible
        if frame.maximizeButton.IsMaximized() then
            local geometry = Data.GetItemWindow("equipment")
            if not geometry then error("Ashoholic cannot update Equipment preferences without normal geometry.") end
            Data.SaveItemWindow("equipment", ResizeEquipmentGeometry(geometry, showing))
        else
            SaveItemWindowGeometry(frame, "equipment")
            local geometry = ResizeEquipmentGeometry(Data.GetItemWindow("equipment"), showing)
            frame:ClearAllPoints()
            frame:SetPoint(geometry.point, UIParent, geometry.relativePoint, geometry.x, geometry.y)
            frame.statsVisible = showing
            frame:SetWidth(geometry.width)
            SaveItemWindowGeometry(frame, "equipment")
        end
        frame.statsVisible = showing
        if showing then frame.statsPanel:Show() else frame.statsPanel:Hide() end
        frame.statsToggle.text:SetText(showing and ">" or "<")
        UI.RefreshTip(frame.statsToggle)
        frame:Refresh()
    end)
    frame.statsToggle.text:ClearAllPoints()
    frame.statsToggle.text:SetPoint("CENTER", frame.statsToggle, "CENTER", 0, 0)
    frame.statsToggle.text:SetWidth(18)
    frame.statsToggle.text:SetJustifyH("CENTER")
    UI.TipProvider(frame.statsToggle, function()
        UI.TipTitle(Text(frame.statsVisible and "itemCollapseStats" or "itemExpandStats"))
    end)
    frame.inventoryButton = ItemButton(frame, Text("inventory"), 0, 0, 100, 25, function()
        inventoryFrame = inventoryFrame or BuildInventoryWindow()
        selectedInventory = selectedEquipment
        inventoryFrame.searchMode = false
        searchText = ""
        inventoryFrame.query:SetText("")
        if not inventoryFrame:IsShown() then inventoryFrame:Show() end
        inventoryFrame:Refresh()
        inventoryFrame:Raise()
    end)
    frame.inventoryButton:ClearAllPoints()
    frame.inventoryButton:SetPoint("RIGHT", frame.settingsButton, "LEFT", -6, 0)
    StopResize, UpdateResize = ConfigureItemResize(frame, "equipment", 900, 560, 1120, 710, EquipmentWidths)
    frame.maximizeButton:HookScript("OnClick", function()
        if frame.maximizeButton.IsMaximized() then return end
        local geometry = Data.GetItemWindow("equipment")
        if not geometry then error("Ashoholic cannot restore Equipment without normal geometry.") end
        frame:ClearAllPoints()
        frame:SetPoint(geometry.point, UIParent, geometry.relativePoint, geometry.x, geometry.y)
        frame:SetSize(geometry.width, geometry.height)
    end)
    frame.characterButton = ItemButton(frame, "", 18, 44, 340, 26, function()
        local characters = Characters()
        ChooseItemOption(frame, frame.characterButton, CharacterOptions(characters, false), selectedEquipment,
            function(value)
                for _, character in ipairs(Characters()) do
                    if CharacterKey(character) == value then selectedEquipment = value; break end
                end
            end)
    end)
    frame.characterLabel = frame.characterButton.text
    UI.AddDropdownArrow(frame.characterButton)
    frame.gearUpdated = UI.Label(frame, "", 18, 84, 450, 12, UI.MUTED)
    frame.itemLevelLabel = UI.Label(frame, "", 18, 101, 450, 12, UI.TEXT)
    frame.itemLevelTip = CreateFrame("Frame", nil, frame)
    frame.itemLevelTip:SetPoint("TOPLEFT", frame.itemLevelLabel, "TOPLEFT")
    UI.TipProvider(frame.itemLevelTip, function()
        local character = frame.selectedCharacter
        UI.TipTitle(Text("equippedItemLevel"))
        if character and character.itemLevel then
            -- The roster stores the source as fixed English; show it translated.
            local sourceKey = ({ ["Equipped gear"] = "itemLevelSourceEquipped",
                ["Call Board"] = "itemLevelSourceCallBoard" })[character.itemLevelSource]
            UI.TipLine(Text("source"), sourceKey and Text(sourceKey) or character.itemLevelSource or Text("observed"))
            UI.TipLine(Text("lastObserved"), UI.FormatLastSeen(character.itemLevelUpdatedAt))
        else
            UI.TipLine(Text("noObservedItemLevel"))
        end
    end)
    frame.slotPanel = UI.Surface(frame, 18, 126, 704, 530)
    frame.statsToggle:ClearAllPoints()
    frame.statsToggle:SetPoint("BOTTOMRIGHT", frame.slotPanel, "TOPRIGHT", 0, 4)
    -- The surface backdrop occupies BACKGROUND; draw the faded icon above it.
    frame.classIcon = frame.slotPanel:CreateTexture(nil, "ARTWORK")
    frame.classIcon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    frame.classIcon:SetPoint("CENTER", frame.slotPanel, "CENTER", 0, 40)
    frame.classIcon:SetAlpha(0.18)
    frame.classIcon:Hide()
    frame.statsPanel = UI.Surface(frame, 744, 126, 398, 530)
    frame.statsPanel:SetFrameLevel(frame:GetFrameLevel() + 1)
    UI.Label(frame.statsPanel, Text("characterStats"), 12, 10, 250, 13, UI.GOLD)
    frame.statsUpdated = UI.Label(frame.statsPanel, "", 12, 29, 369, 11, UI.MUTED)
    frame.statsUpdatedTip = CreateFrame("Frame", nil, frame.statsPanel)
    frame.statsUpdatedTip:SetPoint("TOPLEFT", frame.statsUpdated, "TOPLEFT")
    frame.statsUpdatedTip:SetSize(369, 16)
    UI.Tip(frame.statsUpdatedTip, Text("latestObservedStats"),
    Text("observedStatsTip"))
    frame.statsScroll, frame.statsList = UI.Scroll(frame.statsPanel, "AshoholicEquipmentStatsScroll",
        8, 48, 382, 468)
    frame.statsScroll:EnableMouseWheel(true)
    frame.statsScroll:SetScript("OnMouseWheel", function(self, delta) UI.ScrollBy(self, delta) end)
    frame.statsExpanded = {}
    frame.statsButtons, frame.statsValueLabels = {}, {}
    local function ClipStatTooltips()
        local top = frame.statsScroll:GetVerticalScroll()
        local bottom = top + frame.statsScroll:GetHeight()
        for _, pair in pairs(frame.statsValueLabels) do
            if pair.tip:IsShown() then
                UI.ClipScrollMouse(pair.tip, pair.scrollTop, 16, top, bottom)
            end
        end
    end
    frame.statsScroll:HookScript("OnVerticalScroll", ClipStatTooltips)

    local leftSlots = { 1, 2, 3, 15, 5, 4, 19, 9 }
    local rightSlots = { 10, 6, 7, 8, 11, 12, 13, 14 }
    local bottomSlots = { 16, 17, 18 }
    local function MakeSlot(slot, x, y, labelX, labelWidth, justify)
        local button = CreateFrame("Button", nil, frame.slotPanel)
        button:SetSize(ITEM_SIZE, ITEM_SIZE)
        button:SetPoint("TOPLEFT", x, -y)
        button:SetBackdrop(UI.Backdrop())
        button:SetBackdropColor(unpack(UI.BUTTON_BG))
        button:SetBackdropBorderColor(unpack(UI.BUTTON_BORDER))
        UI.surfaces[button] = UI.BUTTON_BG
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetAllPoints(button)
        button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        button.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        local _, emptyTexture = GetInventorySlotInfo(EQUIPMENT_SLOT_TEXTURE_NAMES[slot])
        button.emptyTexture = emptyTexture
        local highlight = button:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints(button.icon)
        highlight:SetTexture(UI.WHITE)
        highlight:SetVertexColor(1, 1, 1, 0.25)
        highlight:SetBlendMode("ADD")
        button.affixLabel = UI.Label(frame.slotPanel, "", labelX, y + 14, labelWidth, 10, UI.GOLD)
        button.affixLabel:SetJustifyH(justify)
        button.slot = slot
        button:SetScript("OnEnter", function(self)
            if self.item then
                ShowSavedItemTip(self, self.item, EquipmentSlotName(self.slot))
            else
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(EquipmentSlotName(self.slot))
                GameTooltip:AddLine(self.hasSnapshot and Text("emptySavedEquipmentSlot")
                    or Text("noEquipmentSnapshot"), 0.7, 0.7, 0.7)
                UI.ApplyTooltipFont(GameTooltip)
                GameTooltip:Show()
            end
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetScript("OnClick", function(self, mouseButton)
            if HandleItemModifiedClick(self.item, mouseButton) then return end
            if mouseButton == "LeftButton" then RequestSavedItemDetails(self, self.item, nil, true) end
        end)
        equipmentSlots[slot] = button
    end
    for index, slot in ipairs(leftSlots) do
        MakeSlot(slot, 8, 8 + (index - 1) * 43, 56, 154, "LEFT")
    end
    for index, slot in ipairs(rightSlots) do
        MakeSlot(slot, 654, 8 + (index - 1) * 43, 480, 166, "RIGHT")
    end
    for _, slot in ipairs(bottomSlots) do MakeSlot(slot, 0, 0, 0, 120, "CENTER") end

    local function RefreshStats(character)
        local stats = character and character.stats
        frame.statsUpdated:SetText(stats and ("~ " .. Text("latestObserved") .. " "
            .. UI.FormatLastSeen(stats.updatedAt)) or Text("statsNotObserved"))
        for _, pair in pairs(frame.statsValueLabels) do
            pair.name:Hide()
            pair.value:Hide()
            pair.tip:Hide()
        end
        local columns = { [1] = { y = 0 }, [2] = { y = 0 } }
        local sectionIndex = 0
        for _, section in ipairs(STAT_SECTIONS) do
            sectionIndex = sectionIndex + 1
            local column = columns[section.side]
            local header = frame.statsButtons[section.key]
            if not header then
                header = ItemButton(frame.statsList, "", (section.side - 1) * 176, 0, 172, 22, function()
                    frame.statsExpanded[section.key] = not frame.statsExpanded[section.key]
                    RefreshStats(frame.selectedCharacter)
                end)
                frame.statsButtons[section.key] = header
            end
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", (section.side - 1) * 176, -column.y)
            header.text:SetText((frame.statsExpanded[section.key] and "- " or "+ ") .. Text(section.title))
            header:Show()
            column.y = column.y + 24
            if frame.statsExpanded[section.key] then
                local values = stats and stats.values[section.key] or {}
                for _, field in ipairs(section.fields) do
                    local key = section.key .. ":" .. field[1]
                    local pair = frame.statsValueLabels[key]
                    if not pair then
                        local x = (section.side - 1) * 176
                        pair = {
                            name = UI.Label(frame.statsList, "", x + 2, column.y, 94, 10, UI.MUTED),
                            value = UI.Label(frame.statsList, "", x + 96, column.y, 76, 10, UI.GOLD),
                        }
                        pair.value:SetJustifyH("RIGHT")
                        pair.tip = CreateFrame("Frame", nil, frame.statsList)
                        pair.tip:SetPoint("TOPLEFT", pair.value, "TOPLEFT")
                        pair.tip:SetSize(76, 16)
                        pair.tip:EnableMouseWheel(true)
                        pair.tip:SetScript("OnMouseWheel", function(_, delta) UI.ScrollBy(frame.statsScroll, delta) end)
                        UI.Tip(pair.tip, Text("latestObservedStat"), Text("observedStatTip"))
                        frame.statsValueLabels[key] = pair
                    end
                    pair.name:SetText(Text(field[2]))
                    local value = values[field[1]]
                    pair.value:SetText(value == nil and Text("unknown") or ("~ " .. FormatStat(value, field[1])))
                    UI.Paint(pair.value, value == nil and UI.MUTED or UI.GOLD)
                    pair.name:ClearAllPoints()
                    pair.value:ClearAllPoints()
                    pair.name:SetPoint("TOPLEFT", (section.side - 1) * 176 + 2, -column.y)
                    pair.value:SetPoint("TOPLEFT", (section.side - 1) * 176 + 96, -column.y)
                    pair.name:Show()
                    pair.value:Show()
                    pair.scrollTop = column.y
                    pair.tip:Show()
                    column.y = column.y + 18
                end
            end
            column.y = column.y + 8
        end
        local contentHeight = math.max(columns[1].y, columns[2].y, frame.statsScroll:GetHeight())
        frame.statsList:SetHeight(contentHeight)
        UI.ClampScroll(frame.statsScroll, contentHeight, frame.statsScroll:GetHeight())
        ClipStatTooltips()
    end
    local function LayoutEquipment()
        local width, height = frame:GetWidth(), frame:GetHeight()
        local panelWidth = width - ((frame.statsVisible or frame.maximizeButton.IsMaximized()) and 456 or 36)
        local panelHeight = height - 144
        frame.slotPanel:SetSize(panelWidth, panelHeight)
        frame.itemLevelLabel:SetWidth(math.min(450, panelWidth - 32))
        local iconSize = math.min(280, math.max(80, panelWidth - 300), panelHeight - 120)
        frame.classIcon:SetSize(iconSize, iconSize)
        frame.statsPanel:ClearAllPoints()
        frame.statsPanel:SetPoint("TOPLEFT", frame.slotPanel, "TOPRIGHT", 22, 0)
        frame.statsPanel:SetHeight(panelHeight)
        frame.statsScroll:SetHeight(math.max(1, panelHeight - 62))
        for index, slot in ipairs(leftSlots) do
            local button = equipmentSlots[slot]
            local y = 8 + (index - 1) * 43
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", 8, -y)
            button.affixLabel:ClearAllPoints()
            button.affixLabel:SetPoint("TOPLEFT", 56, -(y + 14))
        end
        for index, slot in ipairs(rightSlots) do
            local button = equipmentSlots[slot]
            local y = 8 + (index - 1) * 43
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", panelWidth - ITEM_SIZE - 8, -y)
            button.affixLabel:ClearAllPoints()
            button.affixLabel:SetPoint("TOPLEFT", panelWidth - ITEM_SIZE - 180, -(y + 14))
        end
        -- Give every bottom item its own column, including when resized. The
        -- fixed label height keeps exceptionally long affixes inside the panel;
        -- the item tooltip still shows the complete affix.
        local columnWidth = (panelWidth - 16) / #bottomSlots
        local bottomY = math.max(panelHeight - 82, 8 + 7 * 43 + 43)
        for index, slot in ipairs(bottomSlots) do
            local button = equipmentSlots[slot]
            local columnLeft = 8 + (index - 1) * columnWidth
            local x = columnLeft + (columnWidth - ITEM_SIZE) / 2
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", x, -bottomY)
            button.affixLabel:ClearAllPoints()
            button.affixLabel:SetPoint("TOPLEFT", columnLeft + 4, -(bottomY + 40))
            button.affixLabel:SetWidth(columnWidth - 8)
            button.affixLabel:SetHeight(panelHeight - bottomY - 44)
        end
    end

    function frame:Refresh()
        LayoutEquipment()
        local characters = Characters()
        selectedEquipment = ChooseCharacter(selectedEquipment or Data.GetCurrentCharacterKey(), characters)
        if self.choiceMenu and self.choiceMenu:IsShown() and self.choiceMenu.anchor == self.characterButton then
            self.choiceMenu.SetOptions(CharacterOptions(characters, false), selectedEquipment)
        end
        local character = Selected(selectedEquipment, characters)
        self.selectedCharacter = character
        self.characterLabel:SetText(character
            and ((character.accountName or Text("account")) .. " / " .. character.name)
            or Text("noSavedCharacters"))
        local classCoords = character and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[character.class]
        if classCoords then
            self.classIcon:SetTexCoord(unpack(classCoords))
            self.classIcon:Show()
        else
            self.classIcon:Hide()
        end
        local gear = character and character.gear
        self.gearUpdated:SetText(gear and (Text("gearLastObserved") .. " " .. UI.FormatLastSeen(gear.updatedAt))
            or Text("gearNotObserved"))
        if character and character.itemLevel then
            self.itemLevelLabel:SetText(Text("equippedItemLevelValue", { value = character.itemLevel }))
        else
            self.itemLevelLabel:SetText(Text("equippedItemLevelUnknown"))
        end
        UI.FitFooter(self.itemLevelLabel, 14)
        self.itemLevelTip:SetSize(math.min(self.itemLevelLabel:GetWidth(), self.itemLevelLabel:GetStringWidth()), 14)
        UI.RefreshTip(self.itemLevelTip)
        local bySlot = {}
        for _, item in ipairs(gear and gear.slots or {}) do bySlot[item.slot] = item end
        for slot, button in pairs(equipmentSlots) do
            local item = bySlot[slot]
            button.item = item
            button.hasSnapshot = gear ~= nil
            if not item and button.hasSnapshot then
                button.icon:SetTexture(button.emptyTexture)
                button.icon:SetTexCoord(0, 1, 0, 1)
            else
                button.icon:SetTexture(item and item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            end
            if item and item.quality ~= nil and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.quality] then
                local color = ITEM_QUALITY_COLORS[item.quality]
                button:SetBackdropBorderColor(color.r, color.g, color.b, 1)
            else
                button:SetBackdropBorderColor(unpack(UI.BUTTON_BORDER))
            end
            button.affixLabel:SetText(item and item.affixState == "unknown" and Text("affixUnknown")
                or item and item.affixName or "")
            if item and item.affixState == "unknown" then
                UI.Paint(button.affixLabel, UI.MUTED)
            else
                UI.Paint(button.affixLabel, UI.GOLD)
            end
        end
        RefreshStats(character)
    end
    frame:SetScript("OnShow", function()
        if not frame.maximizeButton.IsMaximized() then KeepItemWindowOnScreen(frame, "equipment") end
        frame:Refresh()
    end)
    frame:SetScript("OnHide", function()
        if frame.choiceMenu then frame.choiceMenu:Hide() end
    end)
    frame:SetScript("OnUpdate", function() UpdateResize() end)
    frame:SetScript("OnSizeChanged", function()
        if frame:IsShown() then frame:Refresh() end
    end)
    frame.statsToggle.text:SetText(frame.statsVisible and ">" or "<")
    if not frame.statsVisible then frame.statsPanel:Hide() end
    for _, section in ipairs(STAT_SECTIONS) do frame.statsExpanded[section.key] = true end
    frame:Hide()
    return frame
end

function UI.RefreshItems()
    if inventoryFrame and inventoryFrame:IsShown() then inventoryFrame:Refresh() end
    if equipmentFrame and equipmentFrame:IsShown() then equipmentFrame:Refresh() end
end

function UI.ToggleItemsWindow(kind, character, accountId, initialQuery)
    if kind == "equipment" then
        equipmentFrame = equipmentFrame or BuildEquipmentWindow()
        if character and character.guid then
            selectedEquipment = accountId and (accountId .. "\031" .. character.guid) or character.guid
        end
        if equipmentFrame:IsShown() then equipmentFrame:Hide()
        else equipmentFrame:Show(); equipmentFrame:Raise() end
    else
        inventoryFrame = inventoryFrame or BuildInventoryWindow()
        if character and character.guid then
            selectedInventory = accountId and (accountId .. "\031" .. character.guid) or character.guid
        end
        if kind == "search" then
            inventoryFrame.searchMode = true
            searchText = initialQuery or ""
            pendingSearch, pendingSearchElapsed = searchText, 0
            inventoryFrame.query:SetText(searchText)
            if inventoryFrame:IsShown() then inventoryFrame:Refresh(); inventoryFrame:Raise(); return end
        elseif kind == "inventory" and inventoryFrame:IsShown() and inventoryFrame.searchMode then
            inventoryFrame.searchMode = false
            searchText = ""
            inventoryFrame.query:SetText("")
            inventoryFrame:Refresh()
            return
        end
        if inventoryFrame:IsShown() then inventoryFrame:Hide()
        else inventoryFrame:Show(); inventoryFrame:Raise() end
    end
end

function UI.OpenItemSearch(query)
    searchCharacters, selectedLocations, selectedClasses = nil, nil, nil
    for key in pairs(searchFilters) do searchFilters[key] = nil end
    searchResultMode = "items"
    UI.ToggleItemsWindow("search", nil, nil, query)
end

-- Search All shares its frame with Inventory, so only close it when Search
-- itself is already visible. Otherwise the shortcut opens or switches to it.
function UI.ToggleSearchWindow()
    if inventoryFrame and inventoryFrame:IsShown() and inventoryFrame.searchMode then
        inventoryFrame:Hide()
    else
        UI.ToggleItemsWindow("search")
    end
end

local function BuildItemsPage(parent)
    local page = UI.Page(parent, Text("items"), Text("itemsPageSubtitle"))
    ItemButton(page, Text("inventory"), 0, 66, 180, 34, function() UI.ToggleItemsWindow("inventory") end)
    ItemButton(page, Text("equipment"), 194, 66, 180, 34, function() UI.ToggleItemsWindow("equipment") end)
    ItemButton(page, Text("searchAll"), 388, 66, 180, 34, function() UI.ToggleItemsWindow("search") end)
    UI.Label(page, Text("inventoryCollectionNote"),
        0, 120, 760, 12, UI.MUTED)
    local inside = ItemButton(page, "", 0, 148, 280, 28, function()
        UI.state.itemTooltipOwnership = not UI.state.itemTooltipOwnership
        UI.SaveSettings()
        page:Refresh()
        if UI.RefreshSettings then UI.RefreshSettings() end
    end)
    local game = ItemButton(page, "", 294, 148, 280, 28, function()
        UI.state.gameTooltipOwnership = not UI.state.gameTooltipOwnership
        UI.SaveSettings()
        page:Refresh()
        if UI.RefreshSettings then UI.RefreshSettings() end
    end)
    UI.AddCheckbox(inside)
    UI.AddCheckbox(game)
    page.Refresh = function()
        inside.text:SetText(Text("ashoholicTooltipCounts"))
        game.text:SetText(Text("gameTooltipCounts"))
        UI.SetCheckbox(inside, UI.state.itemTooltipOwnership)
        UI.SetCheckbox(game, UI.state.gameTooltipOwnership)
    end
    page:Refresh()
    return page
end

UI.pageBuilders.Items = BuildItemsPage
function UI.GetInventoryCharacterKey()
    return selectedInventory
end

Data.OnRosterChanged(function()
    ownershipIndex = nil
    if inventoryFrame and inventoryFrame:IsShown() then inventoryFrame:Refresh() end
    if equipmentFrame and equipmentFrame:IsShown() then equipmentFrame:Refresh() end
end)

local function HookOwnershipTooltip(tooltip)
    if not tooltip or type(tooltip.HookScript) ~= "function" then return end
    tooltip:HookScript("OnTooltipCleared", function(self)
        self.ashoholicOwnershipAdded = nil
    end)
    tooltip:HookScript("OnTooltipSetItem", function(self)
        if renderingSavedTooltip or not UI.state.gameTooltipOwnership
            or self.ashoholicOwnershipAdded or type(self.GetItem) ~= "function" then return end
        local _, link = self:GetItem()
        local itemId = link and tonumber(string.match(link, "item:(%d+)"))
        if itemId then
            -- Only the lines Ashoholic adds below the game's item text need
            -- the Cyrillic font; the item's own lines keep the client font.
            local firstOwnershipLine = self:NumLines() + 1
            AppendOwnership(self, itemId)
            UI.ApplyTooltipFont(self, firstOwnershipLine)
            self.ashoholicOwnershipAdded = true
        end
    end)
end
for _, name in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2" }) do
    HookOwnershipTooltip(_G[name])
end
