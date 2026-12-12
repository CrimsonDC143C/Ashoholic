--[[
================================================================================
 Collectors/Character.lua - COLLECT BASIC FACTS ABOUT THE LOGGED-IN CHARACTER
================================================================================

 This file listens for ordinary WoW events that can change a character's
 basics. It reads the live values from WoW and hands a small snapshot to
 addon.Data. It never writes AshoholicDB directly.

 This collector stores basics and a separately timestamped equipped item
 level. Collectors/Run.lua handles the Ebonhold run-currency snapshot.
]]

local addonName = ...
local addon = _G[addonName]
local Data = addon.Data

if not Data then
    error("Ashoholic Collectors/Character.lua loaded before Data/Store.lua.")
end

local CharacterCollector = {}
addon.Collectors = addon.Collectors or {}
addon.Collectors.Character = CharacterCollector

-- The WoW APIs can briefly return incomplete values while the world is
-- loading. In that case, wait for the next event instead of saving a partial
-- character under an empty or incorrect identity.
function CharacterCollector.Collect()
    local characterName = UnitName("player")
    local realmName = GetRealmName()
    local guid = UnitGUID("player")

    if type(characterName) ~= "string" or characterName == ""
        or type(realmName) ~= "string" or realmName == ""
        or type(guid) ~= "string" or guid == "" then
        return
    end

    local _, classToken = UnitClass("player")
    local level = UnitLevel("player")
    local gold = GetMoney()
    local location = GetRealZoneText()

    -- Wait until the game has supplied every Stage 2 field. This avoids
    -- replacing a previously complete snapshot with temporary loading values.
    if type(classToken) ~= "string" or classToken == ""
        or type(level) ~= "number" or level <= 0
        or type(gold) ~= "number"
        or type(location) ~= "string" or location == "" then
        return
    end

    Data.SetCurrentCharacter(realmName, characterName, guid)
    Data.SaveCharacterBasics(realmName, characterName, {
        guid = guid,
        class = classToken,
        level = level,
        gold = gold,
        location = location,
    })

    -- Other collectors can reuse this verified identity without guessing
    -- whether the basics collector has already received the same WoW event.
    return realmName, characterName, guid
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")

frame:SetScript("OnEvent", function(_, event, loadedAddonName)
    if event == "ADDON_LOADED" then
        if loadedAddonName ~= addonName then
            return
        end

        -- SavedVariables are ready by this event. Set up the database before
        -- registering the events that will collect character information.
        Data.Initialize()
        frame:UnregisterEvent("ADDON_LOADED")

        frame:RegisterEvent("PLAYER_LOGIN")
        frame:RegisterEvent("PLAYER_ENTERING_WORLD")
        frame:RegisterEvent("PLAYER_LEVEL_UP")
        frame:RegisterEvent("PLAYER_MONEY")
        frame:RegisterEvent("ZONE_CHANGED")
        frame:RegisterEvent("ZONE_CHANGED_INDOORS")
        frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        frame:RegisterEvent("PLAYER_LOGOUT")
        return
    end

    CharacterCollector.Collect()
end)

-- Wait for stable equipped-item information before saving the average.
-- The companion integration is loaded after this file, but before login.
local equipmentFrame = CreateFrame("Frame")
local elapsed, attempts, previousLevel, previousLinks, lastProblem = 0, 0, nil, nil, nil
local equipmentReady = false

local function RetryEquipment(_, delta)
    elapsed = elapsed + delta
    if elapsed < 1 then return end
    elapsed = 0
    attempts = attempts + 1
    local integration = addon.Integrations and addon.Integrations.ProjectEbonhold
    if not integration or type(integration.ReadEquippedItemLevel) ~= "function" then
        error("Ashoholic cannot collect equipment before the ProjectEbonhold integration loads.")
    end
    local level, result = integration.ReadEquippedItemLevel()
    if level and level == previousLevel and result == previousLinks then
        local realm, name, guid = CharacterCollector.Collect()
        if realm then
            Data.SaveCharacterEquipment(realm, name, guid, { itemLevel = level, updatedAt = time() })
            equipmentFrame:SetScript("OnUpdate", nil)
            return
        end
        lastProblem = addon.Locale.Text("chatProblemIdentityLoading")
    elseif level then
        previousLevel, previousLinks = level, result
        lastProblem = addon.Locale.Text("chatProblemEquipmentChanging")
    else
        previousLevel, previousLinks, lastProblem = nil, nil, result
    end
    if attempts >= 30 then
        equipmentFrame:SetScript("OnUpdate", nil)
        print("Ashoholic: " .. addon.Locale.Text("chatEquippedRefreshFailed", { problem = lastProblem }))
    end
end

local function ScheduleEquipment()
    if not equipmentReady then return end
    elapsed, attempts, previousLevel, previousLinks, lastProblem = 0, 0, nil, nil, nil
    equipmentFrame:SetScript("OnUpdate", RetryEquipment)
end

equipmentFrame:RegisterEvent("PLAYER_LOGIN")
equipmentFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
equipmentFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
equipmentFrame:RegisterEvent("PLAYER_LEVEL_UP")
equipmentFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then equipmentReady = true end
    ScheduleEquipment()
end)
