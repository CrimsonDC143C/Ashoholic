local L, T = ProjectEbonhold.L, ProjectEbonhold.T
-- ==============================================================================
-- Dungeon Info (2026-12-06, player request): a button at the bottom of the Raid Information window
-- switches it to the dungeons. An account clears at most <cap> dungeons in any rolling hour (raids
-- excluded, Dungeon Finder included); until now the only way to know was to queue and read the error.
--
-- The server answers RequestRaidInfo() with SS.SEND_DUNGEON_INFO (Ashendor::InstanceTracker::SendDungeonInfo):
--   "<cap>|<seconds before a new dungeon>|<clears>|<saved>"
--   clears = "<map name>~<seconds before its slot frees>~<cleared 0/1>;..."  the account's dungeons of the hour
--   saved  = "<map name>~<bosses dead>~<bosses>~<cleared 0/1>;..."         this character's Normal dungeons
-- Map names come in English (Map.dbc), "" = not known. The window counts the time down by itself.
-- ==============================================================================
ProjectEbonhold = ProjectEbonhold or {}
local DI = {}
ProjectEbonhold.DungeonInfo = DI

local state = { cap = 10, clears = {}, saved = {}, received = false }
local active = false

local function DungeonName(name)
    if not name or name == "" then return L["A dungeon"] end
    return L[name]   -- the server sends the English map name; display only
end

local function Minutes(left)
    return T("{minutes} min", { minutes = math.max(1, math.ceil(left / 60)) })
end

-- The clears still inside the hour, soonest first (the server sends them sorted).
local function LiveClears()
    local now, live = GetTime(), {}
    for _, clear in ipairs(state.clears) do
        if clear.ends > now then live[#live + 1] = clear end
    end
    return live
end

-- ------------------------------------------------------------------ window content
local ROW = 18
local HEAD = 22
local content, scroll, child, status, footer, button
local rows = {}

local function BuildContent()
    if content or not RaidInfoFrame then return end

    content = CreateFrame("Frame", "ProjectEbonholdDungeonInfoFrame", RaidInfoFrame)
    content:SetPoint("TOPLEFT", RaidInfoFrame, "TOPLEFT", 16, -58)
    content:SetPoint("BOTTOMRIGHT", RaidInfoFrame, "BOTTOMRIGHT", -16, 52)
    content:Hide()

    status = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    status:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -2)
    status:SetPoint("RIGHT", content, "RIGHT", -2, 0)
    status:SetJustifyH("LEFT")

    scroll = CreateFrame("ScrollFrame", "ProjectEbonholdDungeonInfoScroll", content, "UIPanelScrollFrameTemplate")
    utils.UseDragonScrollBar(scroll)  -- DragonUI's scroll bar (utils.lua)
    scroll:SetPoint("TOPLEFT", 0, -20)
    scroll:SetPoint("BOTTOMRIGHT", -24, 0)
    child = CreateFrame("Frame", nil, scroll)
    child:SetWidth(280)
    child:SetHeight(1)
    scroll:SetScrollChild(child)

    footer = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    footer:SetPoint("BOTTOMLEFT", RaidInfoFrame, "BOTTOMLEFT", 18, 36)
    footer:SetWidth(RaidInfoFrame:GetWidth() - 36)
    footer:SetJustifyH("LEFT")
    footer:SetText(L["To redo a cleared dungeon: right-click your portrait, Reset all instances."])
end

local function Row(i)
    local row = rows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, child)
    row:SetPoint("LEFT", child, "LEFT", 0, 0)
    row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
    row.state = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.state:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.state:SetJustifyH("RIGHT")
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.name:SetJustifyH("LEFT")
    row.name:SetPoint("RIGHT", row.state, "LEFT", -6, 0)
    rows[i] = row
    return row
end

local function SetRow(row, y, height, indent, font, name, right)
    row:SetHeight(height)
    row:SetPoint("TOP", child, "TOP", 0, -y)
    row.name:SetPoint("LEFT", row, "LEFT", indent, 0)
    row.name:SetFontObject(font)
    row.name:SetText(name)
    row.state:SetText(right or "")
    row:Show()
end

function DI.Refresh()
    BuildContent()
    if not content or not content:IsShown() then return end

    local clears = LiveClears()
    if not state.received then
        status:SetText(L["Asking the server..."])
    elseif state.held == false then
        status:SetText(L["|cff1eff00No hourly limit below level 80:|r this character can start a new dungeon."])
    elseif #clears >= state.cap then
        status:SetText(T("|cffff4040Hourly limit reached ({cap} dungeons).|r Next dungeon in {minutes}.",
            { cap = state.cap, minutes = Minutes(clears[1].ends - GetTime()) }))
    else
        status:SetText(T("|cff1eff00You can start a new dungeon:|r {left} of {cap} left this hour.",
            { left = state.cap - #clears, cap = state.cap }))
    end

    local n, y = 0, 0
    n = n + 1
    SetRow(Row(n), y, HEAD, 2, GameFontNormal, T("Dungeons this hour (account): {count}/{cap}", { count = #clears, cap = state.cap }))
    y = y + HEAD
    if #clears == 0 then
        n = n + 1
        SetRow(Row(n), y, ROW, 12, GameFontDisableSmall, L["None in the last hour."])
        y = y + ROW
    end
    for _, clear in ipairs(clears) do
        n = n + 1
        local name = clear.cleared and DungeonName(clear.name)
            or T("{name} (in progress)", { name = DungeonName(clear.name) })
        SetRow(Row(n), y, ROW, 12, GameFontHighlightSmall, name,
            T("slot back in {minutes}", { minutes = Minutes(clear.ends - GetTime()) }))
        y = y + ROW
    end

    y = y + 8
    n = n + 1
    SetRow(Row(n), y, HEAD, 2, GameFontNormal, L["Saved dungeons (this character)"])
    y = y + HEAD
    if #state.saved == 0 then
        n = n + 1
        SetRow(Row(n), y, ROW, 12, GameFontDisableSmall, L["None: every dungeon starts fresh."])
        y = y + ROW
    end
    for _, saved in ipairs(state.saved) do
        local right
        if saved.cleared then
            right = L["|cffff4040Cleared|r"]
        elseif saved.total > 0 then
            right = T("{dead}/{total} bosses", { dead = saved.dead, total = saved.total })
        else
            right = L["Saved"]
        end
        n = n + 1
        SetRow(Row(n), y, ROW, 12, GameFontHighlightSmall, DungeonName(saved.name), right)
        y = y + ROW
    end

    for i = n + 1, #rows do rows[i]:Hide() end
    child:SetHeight(math.max(y, 1))
end

-- ------------------------------------------------------------------ switching views
local function SetLabels()
    local raidLabel = RaidInfoInstanceLabel and RaidInfoInstanceLabel.text
    local idLabel = RaidInfoIDLabel and RaidInfoIDLabel.text
    if active then
        if raidLabel then raidLabel:SetText(L["Dungeon"]) end
        if idLabel then idLabel:SetText(L["Status"]) end
    else
        if raidLabel then raidLabel:SetText(L["Raid"]) end
        if idLabel then idLabel:SetText(L["Item level, looted"]) end
    end
end

local function Apply()
    BuildContent()
    if not content then return end
    local raid = ProjectEbonhold.RaidLockout
    if raid and raid.SetVisible then raid.SetVisible(not active) end
    if active then content:Show() else content:Hide() end
    if button then button:SetText(active and L["Raid Info"] or L["Dungeon Info"]) end
    SetLabels()
    DI.Refresh()
end

function DI.IsActive()
    return active
end

-- Called by raid_lockout.lua each time the window opens (it sends RequestRaidInfo itself).
function DI.OnWindowShown()
    Apply()
end

local function BuildButton()
    if button or not RaidInfoFrame then return end
    button = CreateFrame("Button", "ProjectEbonholdDungeonInfoButton", RaidInfoFrame, "UIPanelButtonTemplate")
    button:SetWidth(120)
    button:SetHeight(RaidInfoCancelButton and RaidInfoCancelButton:GetHeight() or 22)
    -- The stock "Extend Raid Lock" slot: raids have no ID any more, raid_lockout.lua hides that button.
    if RaidInfoExtendButton then
        button:SetPoint("BOTTOMLEFT", RaidInfoExtendButton, "BOTTOMLEFT", 0, 0)
    else
        button:SetPoint("BOTTOMLEFT", RaidInfoFrame, "BOTTOMLEFT", 12, 8)
    end
    button:SetText(L["Dungeon Info"])
    button:SetScript("OnClick", function()
        active = not active
        Apply()
        if active and RequestRaidInfo then RequestRaidInfo() end
    end)
end

-- Counts the minutes down while the window is open.
local elapsed = 0
local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 1 then return end
    elapsed = 0
    if content and content:IsShown() then DI.Refresh() end
end)

BuildButton()

-- ------------------------------------------------------------------ server
if ProjectEbonhold.onEventReceived and ProjectEbonhold.SS and ProjectEbonhold.SS.SEND_DUNGEON_INFO then
    ProjectEbonhold.onEventReceived(ProjectEbonhold.SS.SEND_DUNGEON_INFO, function(body)
        local cap, _, clears, saved, held = strsplit("|", body or "")
        local now = GetTime()
        state.cap = tonumber(cap) or state.cap
        wipe(state.clears)
        for entry in string.gmatch(clears or "", "[^;]+") do
            local name, secs, cleared = strsplit("~", entry)
            state.clears[#state.clears + 1] = { name = name, ends = now + (tonumber(secs) or 0), cleared = cleared == "1" }
        end
        wipe(state.saved)
        for entry in string.gmatch(saved or "", "[^;]+") do
            local name, dead, total, cleared = strsplit("~", entry)
            state.saved[#state.saved + 1] = { name = name, dead = tonumber(dead) or 0, total = tonumber(total) or 0,
                cleared = cleared == "1" }
        end
        state.held = held ~= "0"   -- an older server sends no flag: held, as before
        state.received = true
        DI.Refresh()
    end)
end
