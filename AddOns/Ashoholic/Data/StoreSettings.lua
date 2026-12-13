--[[
================================================================================
 Data/StoreSettings.lua - local settings and account display names
================================================================================

 This module implements the existing Data API for account display names and
 local preferences. UI settings stay on this installation and are never
 included in account snapshots.
]]

local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local Store = Data._StoreInternal

if not Store then
    error("Ashoholic Data/StoreSettings.lua loaded before Data/Store.lua.")
end

local Schema = Store.Schema
local ROSTER_ANCHOR_POINTS = Store.ROSTER_ANCHOR_POINTS
local RequireTable = Store.RequireTable
local RequireName = Store.RequireName
local CopyTree = Store.CopyTree
local NotifyRosterChanged = Store.NotifyRosterChanged
local CopySharedAccountNames = Store.CopySharedAccountNames
local AccountSyncTimes = Store.AccountSyncTimes

local function LanguageSettings()
    local database = Store.GetDatabase()
    if not database then error("Ashoholic language settings require initialization.") end
    return database.settings
end

function Data.GetLanguage()
    local code = LanguageSettings().language
    if code ~= nil and not addon.Locale.IsSupported(code) then
        error("Ashoholic saved an unsupported language.")
    end
    return code
end

function Data.NeedsSetup()
    return LanguageSettings().setupPending == true
end

function Data.SaveLanguage(code)
    if not addon.Locale.IsSupported(code) then error("Ashoholic cannot save an unsupported language.") end
    LanguageSettings().language = code
end

function Data.CompleteSetup(code)
    Data.SaveLanguage(code)
    LanguageSettings().setupPending = nil
end

local function SyncSettings(create)
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
    if not database then error("Ashoholic cannot rename an account before Data.Initialize().") end
    RequireName(accountId, "account ID")
    RequireName(name, "account name")
    local account = RequireTable(database.accounts[accountId], "account to rename")
    local names = CopySharedAccountNames(database.sharedAccountNames)
    local previous = names[accountId]
    local updatedAt = math.max(time(), previous and previous.updatedAt or 0)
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
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
    if not database then error("Ashoholic default tab was requested before Data.Initialize().") end
    local ui = database.settings.ui
    if ui == nil then return "Roster" end
    RequireTable(ui, "UI settings")
    if ui.defaultTab == nil then return "Roster" end
    if not LIVE_TABS[ui.defaultTab] then error("Ashoholic saved an invalid default tab.") end
    return ui.defaultTab
end

function Data.SaveDefaultTab(name)
    local database = Store.GetDatabase()
    if not database then error("Ashoholic default tab was saved before Data.Initialize().") end
    if not LIVE_TABS[name] then error("Ashoholic cannot save an unknown default tab.") end
    if database.settings.ui == nil then database.settings.ui = {} end
    RequireTable(database.settings.ui, "UI settings").defaultTab = name
end

function Data.IsAccountVisible(accountId)
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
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

-- UI settings cross the Data boundary only as copies, never as SavedVariables.
function Data.GetDashboardSettings()
    local database = Store.GetDatabase()
    if not database then error("Ashoholic dashboard settings requested before initialization.") end
    local ui = database.settings.ui
    return ui and CopyTree(ui.dashboard) or nil
end

function Data.SaveDashboardSettings(settings)
    local database = Store.GetDatabase()
    if not database then error("Ashoholic dashboard settings saved before initialization.") end
    RequireTable(settings, "dashboard settings")
    if not database.settings.ui then database.settings.ui = {} end
    database.settings.ui.dashboard = CopyTree(settings)
end

function Data.GetUIProfiles()
    local database = Store.GetDatabase()
    if not database then error("Ashoholic profiles requested before initialization.") end
    local ui = database.settings.ui
    return ui and CopyTree(ui.profiles) or { saved = {}, characters = {} }
end

function Data.SaveUIProfiles(profiles)
    local database = Store.GetDatabase()
    if not database then error("Ashoholic profiles saved before initialization.") end
    RequireTable(profiles.saved, "saved profiles")
    RequireTable(profiles.characters, "character profile assignments")
    if not database.settings.ui then database.settings.ui = {} end
    database.settings.ui.profiles = CopyTree(profiles)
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
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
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
    local copy = {
        width = geometry.width, height = geometry.height,
        point = geometry.point, relativePoint = geometry.relativePoint,
        x = geometry.x, y = geometry.y,
    }
    if name == "Equipment" and geometry.statsVisible ~= nil then
        if type(geometry.statsVisible) ~= "boolean" then
            error("Ashoholic cannot use invalid Equipment stats-panel visibility.")
        end
        copy.statsVisible = geometry.statsVisible
    end
    return copy
end

local ITEM_WINDOW_RULES = {
    inventory = { name = "Inventory", width = Schema.INVENTORY_WINDOW_WIDTH,
        height = Schema.INVENTORY_WINDOW_HEIGHT },
    equipment = { name = "Equipment", width = Schema.EQUIPMENT_WINDOW_WIDTH,
        height = Schema.EQUIPMENT_WINDOW_HEIGHT },
}

local function ItemWindows(create)
    local database = Store.GetDatabase()
    if not database then error("Ashoholic item window settings were requested before Data.Initialize().") end
    local ui = database.settings.ui
    if ui == nil then
        if not create then return nil end
        database.settings.ui = {}
        ui = database.settings.ui
    end
    RequireTable(ui, "UI settings")
    if ui.itemWindows == nil and create then ui.itemWindows = {} end
    if ui.itemWindows ~= nil then RequireTable(ui.itemWindows, "item window settings") end
    return ui.itemWindows
end

function Data.GetItemWindow(kind)
    local rule = ITEM_WINDOW_RULES[kind]
    if not rule then error("Ashoholic cannot read geometry for an unknown item window.") end
    local windows = ItemWindows(false)
    local geometry = windows and windows[kind]
    return geometry ~= nil and CopyWindowGeometry(geometry, rule.name,
        rule.width, rule.height) or nil
end

function Data.SaveItemWindow(kind, geometry)
    local rule = ITEM_WINDOW_RULES[kind]
    if not rule then error("Ashoholic cannot save geometry for an unknown item window.") end
    local copy = CopyWindowGeometry(geometry, rule.name, rule.width, rule.height)
    ItemWindows(true)[kind] = copy
end

function Data.GetSettingsWindow()
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
    if not database then error("Ashoholic Settings geometry saved before initialization.") end
    local copy = CopyWindowGeometry(geometry, "Settings", Schema.SETTINGS_WINDOW_WIDTH, Schema.SETTINGS_WINDOW_HEIGHT)
    if database.settings.ui == nil then database.settings.ui = {} end
    RequireTable(database.settings.ui, "UI settings").settingsWindow = copy
end

function Data.GetRosterWindow()
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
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
    local database = Store.GetDatabase()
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

