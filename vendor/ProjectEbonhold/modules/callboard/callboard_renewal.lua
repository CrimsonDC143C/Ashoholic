local L, T = ProjectEbonhold.L, ProjectEbonhold.T
-- callboard_renewal.lua -- the raid picker of the Elixir of Renewal (owner, 2026-11-23).
--
-- The elixir is the last step of the Call Board's weekly reward rail. Right-click on it: the
-- server sends the raids the character looted this week (SEND_RAID_RENEWAL "LIST|..."); this
-- window lists them, the player picks one and presses Renew (REQUEST_RAID_RENEWAL "<mapId>").
-- The server spends the elixir only when the raid is renewed and answers "OK|<mapId>|<name>",
-- or "FAIL|<reason>" and the elixir is kept. The same drink resets the account's hourly dungeon
-- limit (owner, 2026-12-21): the list ends with "|<dungeons this hour>~<cap>"; with no raid to
-- renew, the window offers the dungeons alone (map id 0). Raid names come from the server, in the client's
-- language when its Map.dbc has it.

local FRAME_NAME = "EbonholdRaidRenewalFrame"
local MAX_ROWS   = 10   -- rows on screen; more raids scroll (a 12-row cap with no scroll hid Sunwell, 2026-11-25)
local ROW_H      = 26
local FRAME_W    = 300
local ROW_X      = 20   -- left edge of the rows inside the frame
local BAR_W      = 24   -- room taken from the rows when the scroll bar shows

-- Release of each raid (server's ChallengeLedger RELEASE_RAIDS, docs/ai/RAID-PROGRESSION.md): the picker lists the
-- newest release first, so the raid a player most likely renews is on top and already picked. Unlisted maps
-- (Vault of Archavon, retired Trial of the Crusader) go last.
local RAID_RELEASE = {
    [409] = 1, [532] = 1, [533] = 1, [544] = 1, [565] = 1, [615] = 1, [616] = 1,
    [469] = 2, [548] = 2, [550] = 2, [603] = 2,
    [249] = 3, [309] = 3, [568] = 3,
    [509] = 4, [531] = 4, [534] = 4, [564] = 4, [631] = 4,
    [580] = 5, [724] = 5,
}

local frame, selected
local dungeons, dungeonCap   -- dungeons counted this hour and the limit, nil when the server does not send them

local FAIL_TEXT = {
    combat  = L["You cannot drink the Elixir of Renewal in combat."],
    dungeon = L["Leave the dungeon before drinking the Elixir of Renewal."],
    inside  = L["Leave that raid before renewing it."],
    nothing = L["No raid boss looted this week and no dungeon counted this hour: there is nothing to renew."],
    noitem  = L["You need an Elixir of Renewal."],
}

-- the highlight follows the picked raid, not a row: rows are reused while the list scrolls
local function RefreshHighlight()
    for _, r in ipairs(frame.rows) do
        if r.mapId and r.mapId == selected then r:LockHighlight() else r:UnlockHighlight() end
    end
    if selected or (dungeons or 0) > 0 then frame.renew:Enable() else frame.renew:Disable() end
end

local function SelectRow(row)
    selected = row and row.mapId or nil
    RefreshHighlight()
end

-- fills the visible rows from frame.raids at the scroll offset
local function UpdateRows()
    local raids = frame.raids or {}
    FauxScrollFrame_Update(frame.scroll, #raids, MAX_ROWS, ROW_H)
    local offset = FauxScrollFrame_GetOffset(frame.scroll)
    local width = FRAME_W - 2 * ROW_X - ((#raids > MAX_ROWS) and BAR_W or 0)
    for i, row in ipairs(frame.rows) do
        local raid = raids[offset + i]
        row:SetWidth(width)
        if raid then
            row.mapId = raid.mapId
            row.name:SetText(raid.name)
            local full = raid.looted >= raid.total
            row.count:SetText(T("{looted} / {total} looted", { looted = raid.looted, total = raid.total }))
            if full then row.count:SetTextColor(1, 0.82, 0) else row.count:SetTextColor(0.8, 0.8, 0.8) end
            row:Show()
        else
            row.mapId = nil
            row:Hide()
        end
    end
    RefreshHighlight()
end

local function CreateRow(parent, index)
    local row = CreateFrame("Button", nil, parent)
    row:SetWidth(FRAME_W - 2 * ROW_X)
    row:SetHeight(ROW_H - 2)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", ROW_X, -68 - (index - 1) * ROW_H)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight", "ADD")
    row:GetHighlightTexture():SetVertexColor(1, 0.75, 0.2)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(0, 0, 0, 0.45)

    local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    name:SetPoint("LEFT", row, "LEFT", 8, 0)
    name:SetJustifyH("LEFT")
    row.name = name

    local count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    count:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    count:SetJustifyH("RIGHT")
    row.count = count

    row:SetScript("OnClick", function(self) SelectRow(self) end)
    row:SetScript("OnDoubleClick", function(self)
        SelectRow(self)
        frame.renew:Click()
    end)
    row:Hide()
    return row
end

local function CreateFrameOnce()
    if frame then return frame end
    frame = CreateFrame("Frame", FRAME_NAME, UIParent)
    frame:SetWidth(FRAME_W)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })

    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetWidth(36)
    icon:SetHeight(36)
    icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -16)
    icon:SetTexture("Interface\\Icons\\INV_Potion_150")
    frame.icon = icon

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    title:SetText(L["Elixir of Renewal"])

    -- a fixed width and no height: the sentence wraps on as many lines as its language needs (French and German take
    -- three), and ShowList puts the list under its last line
    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    text:SetWidth(FRAME_W - 18 - 36 - 10 - 18)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    frame.text = text

    -- the hourly dungeon limit the same drink resets, under the list
    local count = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    count:SetPoint("BOTTOM", frame, "BOTTOM", 0, 48)
    count:SetWidth(FRAME_W - 2 * ROW_X)
    count:SetJustifyH("CENTER")
    frame.dungeons = count

    -- the scroll frame lies under the rows (wheel and bar only), the rows are drawn above it
    local scroll = CreateFrame("ScrollFrame", FRAME_NAME .. "Scroll", frame, "FauxScrollFrameTemplate")
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, UpdateRows)
    end)
    frame.scroll = scroll

    frame.rows = {}
    for i = 1, MAX_ROWS do
        frame.rows[i] = CreateRow(frame, i)
        frame.rows[i]:SetFrameLevel(scroll:GetFrameLevel() + 2)
    end

    local renew = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    renew:SetWidth(110)
    renew:SetHeight(22)
    renew:SetText(L["Renew"])
    renew:SetScript("OnClick", function()
        if not selected and (dungeons or 0) == 0 then return end
        ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_RAID_RENEWAL, tostring(selected or 0))
        frame:Hide()
    end)
    frame.renew = renew

    local cancel = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    cancel:SetWidth(110)
    cancel:SetHeight(22)
    cancel:SetText(CANCEL)
    cancel:SetScript("OnClick", function() frame:Hide() end)

    renew:SetPoint("BOTTOMRIGHT", frame, "BOTTOM", -4, 18)
    cancel:SetPoint("BOTTOMLEFT", frame, "BOTTOM", 4, 18)

    tinsert(UISpecialFrames, FRAME_NAME)
    frame:Hide()
    return frame
end

local function ShowList(raids)
    CreateFrameOnce()
    local icon = GetItemIcon(600945)
    if icon then frame.icon:SetTexture(icon) end
    -- newest release first, then by map id inside a release
    table.sort(raids, function(a, b)
        local ra, rb = RAID_RELEASE[a.mapId] or 0, RAID_RELEASE[b.mapId] or 0
        if ra ~= rb then return ra > rb end
        return a.mapId < b.mapId
    end)
    frame.raids = raids
    local n = math.min(#raids, MAX_ROWS)
    if n == 0 then
        frame.text:SetText(L["You have no raid to renew. The elixir resets your hourly dungeon limit."])
    elseif dungeons then
        frame.text:SetText(L["Choose the raid to renew. Its bosses can be looted again this week."]
            .. "\n" .. L["The elixir also resets your hourly dungeon limit."])
    else
        frame.text:SetText(L["Choose the raid to renew. Its bosses can be looted again this week."])
    end
    if dungeons then
        frame.dungeons:SetText(T("Dungeons this hour (account): {count}/{cap}", { count = dungeons, cap = dungeonCap }))
        frame.dungeons:Show()
    else
        frame.dungeons:Hide()
    end
    -- the list starts under the text's last line (title 18 px + gap above it, 10 px under it), never above 68
    local top = math.max(68, math.ceil(39 + frame.text:GetStringHeight() + 10))
    for i, row in ipairs(frame.rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame, "TOPLEFT", ROW_X, -top - (i - 1) * ROW_H)
    end
    -- the scroll frame covers the visible rows; its bar sits in the BAR_W strip on their right
    frame.scroll:ClearAllPoints()
    frame.scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", ROW_X, -top)
    frame.scroll:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -ROW_X - BAR_W, -top - n * ROW_H)
    frame:SetHeight(top + n * ROW_H + (dungeons and 72 or 52))
    FauxScrollFrame_SetOffset(frame.scroll, 0)
    frame.scroll:SetVerticalScroll(0)
    -- the first raid is picked already: one click on Renew does the common case
    selected = raids[1] and raids[1].mapId or nil
    UpdateRows()
    frame:Show()
end

ProjectEbonhold.onEventReceived(ProjectEbonhold.SS.SEND_RAID_RENEWAL, function(body)
    body = body or ""
    local kind, rest = string.match(body, "^(%u+)|(.*)$")
    if kind == "LIST" then
        local raids = {}
        for part in string.gmatch(rest, "[^;]+") do
            local mapId, name, looted, total = string.match(part, "^(%d+)~([^~]*)~(%d+)~(%d+)$")
            if mapId then
                table.insert(raids, { mapId = tonumber(mapId), name = name, looted = tonumber(looted), total = tonumber(total) })
            end
        end
        local count, cap = string.match(rest, "|(%d+)~(%d+)$")
        dungeons, dungeonCap = tonumber(count), tonumber(cap)
        if #raids > 0 or (dungeons or 0) > 0 then ShowList(raids) end
    elseif kind == "OK" then
        local mapId, name = string.match(rest, "^(%d+)|(.*)$")
        PlaySound("igQuestListComplete")
        local function Announce(msg)
            UIErrorsFrame:AddMessage(msg, 0.25, 0.85, 0.76, 1.0)
            DEFAULT_CHAT_FRAME:AddMessage("|cFF66CCFF[Call Board]|r " .. msg)
        end
        if mapId ~= "0" then
            Announce(T("{raid} is renewed: its bosses can be looted again this week.", { raid = name or "" }))
        end
        if (dungeons or 0) > 0 then Announce(L["Your hourly dungeon limit is reset."]) end
    elseif kind == "FAIL" then
        local text = FAIL_TEXT[rest]
        if text then UIErrorsFrame:AddMessage(text, 1.0, 0.3, 0.3, 1.0) end
    end
    -- anything else is our own REQUEST_RAID_RENEWAL self-whisper coming back: ignored
end)
