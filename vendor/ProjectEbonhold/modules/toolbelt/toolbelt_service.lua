local addonName, addon = ...
local L, T = ProjectEbonhold.L, ProjectEbonhold.T

-- ── The Toolbelt: state + requests ───────────────────────────────────────────
-- Bank, Mailbox, Auction House, Guild Bank and the Enchanted Anvil (open them
-- anywhere), Portable Forge (a forge and an anvil set up beside you), Vendor
-- (sell / repair, no vendor creature),
-- Scavenger's Eye (loot every corpse around you, filtered) and Waystones (ten
-- checkpoint shortcuts). The server owns every setting except the two
-- "automatic" switches of the Vendor, which are addon options (they only
-- decide when the addon sends the request).

local CHAT_PREFIX = "|cff00ff00[Project Ebonhold]|r "

local State = {
    received = false,
    owned = { bank = false, vendor = false, loot = false, mail = false, auction = false, guildBank = false, callboard = false },
    -- qualityActions: 4 bits per item quality (0 Poor .. 7), 0 leave, 1 pick up, 2 disenchant, 3 destroy.
    loot = { on = false, qualityActions = 286331153, classMask = 4294967295, destroyClassMask = 4294967295 },
    repairCost = 0,
    waystones = {},   -- [slot 0-9] = checkpointId
}

local listeners = {}

local function Notify()
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, State)
        if not ok and DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff0000[ProjectEbonhold] toolbelt listener error:|r " .. tostring(err))
        end
    end
end

local function FormatMoney(copper)
    copper = tonumber(copper) or 0
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local s = ""
    if gold > 0 then s = gold .. "|cffffd700g|r " end
    if silver > 0 or gold > 0 then s = s .. silver .. "|cffc7c7c7s|r " end
    return s .. c .. "|cffeda55fc|r"
end

local function GetSetting(key)
    if ProjectEbonholdOptionsService then
        return ProjectEbonholdOptionsService:GetSetting(key)
    end
end

local function SetSetting(key, value)
    if ProjectEbonholdOptionsService then
        ProjectEbonholdOptionsService:SetSetting(key, value)
    end
end

-- ── State parsing ────────────────────────────────────────────────────────────
local function ParseState(body)
    local fields = {}
    for part in string.gmatch(body or "", "([^|]+)") do
        local k, v = part:match("^(%w+):(.*)$")
        if k then fields[k] = v end
    end

    State.owned.bank   = fields.bank == "1"
    State.owned.vendor = fields.vendor == "1"
    State.owned.loot   = fields.loot == "1"
    State.owned.mail   = fields.mail == "1"
    State.owned.auction = fields.ah == "1"
    State.owned.guildBank = fields.gbank == "1"
    State.owned.callboard = fields.cb == "1"
    State.owned.anvil = fields.anvil == "1"
    State.owned.forge = fields.forge == "1"
    State.loot.on = fields.on == "1"
    State.loot.classMask = tonumber(fields.t) or 4294967295
    State.loot.destroyClassMask = tonumber(fields.dt) or 4294967295
    if fields.qa then
        State.loot.qualityActions = tonumber(fields.qa) or 286331153
    else
        -- a server from before the quality grid: minimum quality picked up, destroy up to a quality
        local minQ, destroyMax = tonumber(fields.q) or 0, fields.d == "1" and (tonumber(fields.dq) or 0) or -1
        local qa = 0
        for q = 0, 7 do
            local action = (q <= destroyMax and 3) or (q >= minQ and 1) or 0
            qa = qa + action * 16 ^ q
        end
        State.loot.qualityActions = qa
    end
    State.repairCost = tonumber(fields.repair) or 0

    State.waystones = {}
    for slot, id in string.gmatch(fields.ways or "", "(%d+)=(%d+)") do
        State.waystones[tonumber(slot)] = tonumber(id)
    end
    State.received = true
end

-- ── Requests ─────────────────────────────────────────────────────────────────
local Service = {}

function Service.Request()
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_TOOLBELT_STATE, "")
end

function Service.OpenBank()
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_TOOLBELT_OPEN_BANK, "")
end

function Service.OpenMailbox()
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_TOOLBELT_OPEN_MAIL, "")
end

function Service.OpenAuctionHouse()
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_TOOLBELT_OPEN_AUCTION, "")
end

-- The client only opens the guild bank from a vault it clicks: the server
-- pushes the bank contents, then its GBANK reply makes us show the frame.
function Service.OpenGuildBank()
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_TOOLBELT_GUILD_BANK, "")
end

-- Portable Forge: the server sets up a forge and an anvil beside the player.
-- Opening Blacksmithing, Mining, Engineering or Jewelcrafting does it by itself.
function Service.PlaceForge()
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_TOOLBELT_FORGE, "")
end

-- Same steps as UIParent's GUILDBANKFRAME_OPENED handler, minus the vault.
-- PTR bug 4275: Wow.exe sends no guild bank packet (deposit, withdraw, swap,
-- tab query) while its banker guid is empty, and only a vault click sets it.
-- ebonhold.dll's EbonholdGuildBankOpenSelf sets it to the player's own guid
-- (the server's CanUseGuildBank accepts it) and fires GUILDBANKFRAME_OPENED,
-- so the stock frame opens itself; without that DLL the frame stays view-only.
local function ShowGuildBankFrame()
    if EbonholdGuildBankOpenSelf then
        EbonholdGuildBankOpenSelf()
        return
    end
    if not GuildBankFrame then
        if GuildBankFrame_LoadUI then GuildBankFrame_LoadUI() else LoadAddOn("Blizzard_GuildBankUI") end
    end
    if GuildBankFrame then
        ShowUIPanel(GuildBankFrame)
    end
end

-- Same rules as the merchant Scrap button (scrap_service.lua): qualities, item
-- types and the Alt-click lists live in the addon options.
-- An item sent once is taken as sold: it leaves the preview and the button is
-- not offered again for it. One the server refuses (still refundable, quest...)
-- stays in the bag but is never sent twice - spamming the button for those sent
-- enough addon messages for the server's anti-flood kick.
local sentSlots = {}   -- ["bag:slot"] = the item link sent from that slot

local function GetUnsentSellable()
    if not (ScrapService and ScrapService.GetSellableItems) then return {} end
    -- a slot the item left (sold, moved) is forgotten, so what lands there later counts again
    for key, link in pairs(sentSlots) do
        local bag, slot = key:match("^(%d+):(%d+)$")
        if GetContainerItemLink(tonumber(bag), tonumber(slot)) ~= link then sentSlots[key] = nil end
    end
    local items = {}
    for _, item in ipairs(ScrapService.GetSellableItems()) do
        if sentSlots[item.bag .. ":" .. item.slot] ~= item.link then
            table.insert(items, item)
        end
    end
    return items
end

function Service.Sell()
    local items = GetUnsentSellable()
    if #items == 0 then return false end
    for _, item in ipairs(items) do
        sentSlots[item.bag .. ":" .. item.slot] = item.link
    end
    local body = ""
    if ScrapService and ScrapService.BuildSellRulesBody then
        body = ScrapService.BuildSellRulesBody()
    end
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_TOOLBELT_SELL, body)
    Notify()
    return true
end

-- Vendor: the server opens the stock merchant window with no creature (the player
-- stands in for the vendor): buy, sell anything by hand, buyback, repair.
local merchantRequestedAt   -- GetTime() of the last OpenMerchant, until its MERCHANT_SHOW
local portableMerchantOpen = false

-- One message per real opening: a click while the window is open, or while the previous
-- request is still on its way, sends nothing. Each reopened list fired MERCHANT_SHOW and
-- several modules wrote to the server on it, until the server's anti-flood kick dropped the player.
function Service.OpenMerchant()
    if portableMerchantOpen and MerchantFrame and MerchantFrame:IsShown() then return end
    if merchantRequestedAt and GetTime() - merchantRequestedAt < 2 then return end
    merchantRequestedAt = GetTime()
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_TOOLBELT_OPEN_MERCHANT, "")
end

-- True while the merchant window is the Toolbelt's (the player stands in for the vendor).
-- The request time covers Blizzard's own MERCHANT_SHOW handler, which runs before ours.
function Service.IsPortableMerchant()
    if portableMerchantOpen then return true end
    if merchantRequestedAt and GetTime() - merchantRequestedAt < 10 then return true end
    local npc = UnitGUID("npc")
    return npc ~= nil and npc == UnitGUID("player")
end

function Service.Repair()
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_TOOLBELT_REPAIR, "")
end

-- fields: any of on, qualityActions, classMask, destroyClassMask.
-- Unspecified fields keep their current value (the server replies with the full state).
function Service.SetLoot(fields)
    local l = State.loot
    local on = fields.on; if on == nil then on = l.on end
    -- Masks use %.0f: "%d" breaks on a 32-bit mask at or above 2^31 (all boxes ticked = 4294967295).
    -- A negative mask from bit.* is fine too: the server keeps the low 32 bits.
    local body = string.format("on:%d|qa:%.0f|t:%.0f|dt:%.0f",
        on and 1 or 0,
        fields.qualityActions or l.qualityActions,
        fields.classMask or l.classMask,
        fields.destroyClassMask or l.destroyClassMask)
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_TOOLBELT_LOOT_SET, body)
end

-- The Eye's action for one item quality (0 Poor .. 7): 0 leave, 1 pick up, 2 disenchant, 3 destroy.
function Service.GetQualityAction(qualityActions, quality)
    return math.floor((qualityActions or 0) / 16 ^ quality) % 16
end

function Service.WithQualityAction(qualityActions, quality, action)
    return (qualityActions or 0) + (action - Service.GetQualityAction(qualityActions, quality)) * 16 ^ quality
end

function Service.SetWaystone(slot, checkpointId)
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_WAYSTONE_SET, string.format("%d:%d", slot, checkpointId or 0))
end

function Service.ClearWaystone(slot)
    Service.SetWaystone(slot, 0)
end

-- Travels like a click on the world map (REQUEST_USE_CHECKPOINT): that handler stores
-- the destination the travel spell teleports to once cast. REQUEST_WAYSTONE_USE only
-- casts the spell, so the cast finished and nothing happened.
function Service.UseWaystone(slot)
    local id = State.waystones[slot]
    if not id then return end
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_USE_CHECKPOINT, tostring(id))
end

function Service.GetState()
    return State
end

function Service.OnChange(fn)
    table.insert(listeners, fn)
end

function Service.FormatMoney(copper)
    return FormatMoney(copper)
end

-- ── Local helpers for the panels ─────────────────────────────────────────────
-- Number of items and total value the current rules would sell (client-side
-- estimate from the bags; the server decides the real list).
function Service.GetSellPreview()
    local items = GetUnsentSellable()
    local value = 0
    for _, item in ipairs(items) do value = value + item.value end
    return #items, value
end

-- Average durability of the equipped gear, in percent (nil when nothing has durability).
function Service.GetDurabilityPct()
    local cur, max = 0, 0
    for slot = 1, 18 do
        local c, m = GetInventoryItemDurability(slot)
        if c and m and m > 0 then
            cur = cur + c
            max = max + m
        end
    end
    if max == 0 then return nil end
    return math.floor(cur * 100 / max + 0.5)
end

-- ── Server replies ───────────────────────────────────────────────────────────
ProjectEbonhold.onEventReceived(ProjectEbonhold.SS.SEND_TOOLBELT_STATE, function(body)
    ParseState(body)
    Notify()
end)

local FAIL_TEXT = {
    locked  = L["This is not unlocked on this character. It is sold in the shop."],
    dead    = L["You cannot do that while dead."],
    goldcap = L["You are carrying too much gold to sell anything."],
    invalid = L["Invalid waystone slot."],
    empty   = L["That waystone slot is empty."],
    refused = L["You cannot travel right now."],
    noguild = L["You are not in a guild."],
    here    = L["You cannot do that here."],
}

ProjectEbonhold.onEventReceived(ProjectEbonhold.SS.SEND_TOOLBELT_RESULT, function(body)
    local parts = {}
    -- Each field ends with a comma: in WoW's Lua 5.1, "([^,]*)" alone also yields an empty
    -- match after every comma, which shifted the fields (FAIL reasons showed "Request refused").
    for p in string.gmatch((body or "") .. ",", "([^,]*),") do table.insert(parts, p) end
    local kind = parts[1]

    if kind == "SELL" then
        local count, copper = tonumber(parts[2]) or 0, tonumber(parts[3]) or 0
        if count > 0 then
            DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. T("Sold {count} item{s} for {money}. Any vendor's buyback tab still has them.", { count = count, s = (count > 1 and "s" or ""), money = FormatMoney(copper) }))
        elseif not Service._silentSell then
            DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. L["Nothing to sell."])
        end
        Service._silentSell = false
        Notify()
    elseif kind == "REPAIR" then
        local spent, remaining = tonumber(parts[2]) or 0, tonumber(parts[3]) or 0
        State.repairCost = remaining
        if spent > 0 then
            DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. T("Gear repaired for {money}.", { money = FormatMoney(spent) }))
        elseif remaining > 0 then
            DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. T("Not enough money to repair ({money} needed).", { money = FormatMoney(remaining) }))
        elseif not Service._silentRepair then
            DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. L["Nothing to repair."])
        end
        Service._silentRepair = false
        Notify()
        Service.RefreshMerchantRepair()
    elseif kind == "GBANK" then
        ShowGuildBankFrame()
    elseif kind == "FORGE" then
        local minutes = math.floor((tonumber(parts[2]) or 0) / 60)
        DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. T("A forge and an anvil stand beside you for {minutes} minutes.", { minutes = minutes }))
    elseif kind == "FAIL" then
        local what, reason = parts[2], parts[3]
        if what == "WAYSTONE" and reason == "locked" then
            DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. L["Your account has not discovered that waystone."])
        else
            DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. (FAIL_TEXT[reason] or T("Request refused ({reason})", { reason = tostring(reason) })))
        end
    end
end)

-- ── Automatic sale / repair when combat ends ─────────────────────────────────
local function RunAutoSell()
    if not State.received or not State.owned.vendor or not GetSetting("vendorAutoSell") then return end
    if InCombatLockdown() or UnitAffectingCombat("player") then return end
    local count = Service.GetSellPreview()
    if count > 0 then
        Service._silentSell = true
        Service.Sell()
    end
end

-- A second pass a moment later: what landed in the bags with the kill (a boss's loot taken by the loot cards' Auto
-- mode, a card picked out of combat) is not known to the client yet when combat ends, and the rules skip an item
-- whose info is not cached (owner, 2026-11-29: "fait que le loot bot auto sell fonctionne").
local AUTO_SELL_DELAY = 1.5
local autoSellTimer = CreateFrame("Frame")
autoSellTimer:Hide()
autoSellTimer:SetScript("OnUpdate", function(self, elapsed)
    self.left = (self.left or 0) - elapsed
    if self.left > 0 then return end
    self:Hide()
    RunAutoSell()
end)

--- Runs the automatic sale (Vendor owned, "Sell when combat ends" on) once the items just received are cached.
function Service.AutoSellSoon()
    autoSellTimer.left = AUTO_SELL_DELAY
    autoSellTimer:Show()
end

local auto = CreateFrame("Frame")
auto:RegisterEvent("PLAYER_REGEN_ENABLED")
auto:RegisterEvent("PLAYER_ENTERING_WORLD")
auto:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_ENTERING_WORLD" then
        Service.Request()
        return
    end
    if not State.received or not State.owned.vendor then return end

    RunAutoSell()
    if GetSetting("vendorAutoSell") then Service.AutoSellSoon() end
    if GetSetting("vendorAutoRepair") then
        local pct = Service.GetDurabilityPct()
        if pct and pct < 100 then
            Service._silentRepair = true
            Service.Repair()
        end
    end
end)

-- ── Repair in the Toolbelt's merchant window ─────────────────────────────────
-- The client shows the repair buttons only for a merchant with the repair flag, and
-- the Toolbelt's merchant is the player itself, so CanMerchantRepair() said no and the
-- buttons stayed hidden. While that window is open the repair calls below answer for
-- it: "Repair all" (and the guild button) runs the Toolbelt's repair on the server
-- (own gold, full price), and the per-item repair button is hidden. Every other
-- merchant keeps the client's own answers.
local Stock = {
    CanMerchantRepair  = CanMerchantRepair,
    CanGuildBankRepair = CanGuildBankRepair,
    GetRepairAllCost   = GetRepairAllCost,
    RepairAllItems     = RepairAllItems,
}

local function Portable()
    return State.owned.vendor and MerchantFrame and MerchantFrame:IsShown() and Service.IsPortableMerchant()
end

function CanMerchantRepair(...)
    if Portable() then return 1 end
    return Stock.CanMerchantRepair(...)
end

function CanGuildBankRepair(...)
    if Portable() then return nil end
    return Stock.CanGuildBankRepair(...)
end

function GetRepairAllCost(...)
    if Portable() then
        local cost = Stock.GetRepairAllCost(...) or 0
        cost = math.max(cost, State.repairCost or 0)
        return cost, cost > 0 and 1 or nil
    end
    return Stock.GetRepairAllCost(...)
end

function RepairAllItems(...)
    if Portable() then
        Service.Repair()
        return
    end
    return Stock.RepairAllItems(...)
end

local function HidePerItemRepair()
    if Portable() then
        if MerchantRepairItemButton then MerchantRepairItemButton:Hide() end
        if MerchantGuildBankRepairButton then MerchantGuildBankRepairButton:Hide() end
    end
end

if MerchantFrame_UpdateRepairButtons then
    hooksecurefunc("MerchantFrame_UpdateRepairButtons", HidePerItemRepair)
end

-- Redraws the repair row once the server's repair cost changed.
function Service.RefreshMerchantRepair()
    if not Portable() then return end
    if MerchantFrame_UpdateRepairButtons then MerchantFrame_UpdateRepairButtons() end
    if MerchantFrame_UpdateCanRepairAll then MerchantFrame_UpdateCanRepairAll() end
end

local merchantWatch = CreateFrame("Frame")
merchantWatch:RegisterEvent("MERCHANT_SHOW")
merchantWatch:RegisterEvent("MERCHANT_CLOSED")
merchantWatch:SetScript("OnEvent", function(self, event)
    if event == "MERCHANT_SHOW" then
        portableMerchantOpen = Service.IsPortableMerchant()
        merchantRequestedAt = nil
        if portableMerchantOpen then
            -- the server sends the state (repair cost) with the list: nothing to ask here,
            -- the buttons redraw when it arrives
            Service.RefreshMerchantRepair()
        end
    else
        portableMerchantOpen = false
    end
end)

Service.OnChange(function() Service.RefreshMerchantRepair() end)

_G.ToolbeltService = Service
ProjectEbonhold.ToolbeltService = Service
