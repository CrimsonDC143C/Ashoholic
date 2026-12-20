local L, T = ProjectEbonhold.L, ProjectEbonhold.T
-- File: echo_visuals.lua
-- "Echoes" and "Class Spells" in Video > Effects, where "Death Effect" and "Projected Textures"
-- were. Each one is Shown / Hide others / Hide all. Lowering Spell Detail hides spell effects but
-- takes the boss telegraphs with them; these hide only players' echoes and class spells.
--
-- The server does the hiding (Player::GetHiddenSpellVisuals): it stops sending this client the
-- cast, missile and impact of those spells, and their ground effects. For echoes it is the whole
-- chain (Ashendor::EchoVisuals): the spells an echo's script casts, its auras on other units, its
-- summons and objects, its delayed effects. A world creature's spell is never filtered, so a
-- telegraph always shows. "Hide all" on my own spell cast from the action bar keeps
-- its cast bar and the animation on my character, only its projectile and impact go. The setting
-- is account-wide here and the server forgets it at logout, so it is sent at every entering world
-- and on every change.

local MODE_LABELS = { [0] = L["Shown"], [1] = L["Hide others"], [2] = L["Hide all"] }

-- PlayerHiddenSpellVisuals: a kind is its "others" bit, its "mine" bit is the next one up.
local KIND_BITS = { echo = 1, class = 4 }

local OPTIONS = {
    {
        key = "echoVisualsMode", kind = "echo", label = L["Echoes"],
        tooltip = L["Spell effects of echoes. Hide others: only other players' echoes. Hide all: yours too. Boss telegraphs always stay."],
    },
    {
        key = "classVisualsMode", kind = "class", label = L["Class Spells"],
        tooltip = L["Spell effects of class spells and procs. Hide others: only other players' spells. Hide all: yours too (your cast bar and casting animation stay). Boss telegraphs always stay."],
    },
}

local function GetMode(key)
    local mode = ProjectEbonholdOptionsService and ProjectEbonholdOptionsService:GetSetting(key)
    mode = tonumber(mode) or 0
    if mode < 0 or mode > 2 then mode = 0 end
    return mode
end

local function SendState()
    if not (ProjectEbonhold and ProjectEbonhold.sendToServer and ProjectEbonhold.CS) then return end
    local mask = 0
    for _, option in ipairs(OPTIONS) do
        local mode, bit = GetMode(option.key), KIND_BITS[option.kind]
        if mode >= 1 then mask = mask + bit end
        if mode == 2 then mask = mask + bit * 2 end
    end
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_HIDDEN_VISUALS_SET, tostring(mask))
end

-- ── Two drop-downs in Video > Effects ────────────────────────────────────
--
-- The Effects panel has no free room: its bottom box (Shaders) holds two columns of two boxes and
-- the sliders sit just above it. "Projected Textures" is forced on by projected_textures.lua (the
-- telegraphs need it) and "Death Effect" was given up for this (owner, 2026-10-28): both boxes are
-- hidden, their CVars keep their values, and the second column takes the two drop-downs. They
-- apply at once, Okay / Cancel do not touch them. The panel is stock FrameXML.

local panel = _G.VideoOptionsEffectsPanel
if panel then
    local name = panel:GetName()
    for _, suffix in ipairs({ "DeathEffect", "ProjectedTextures" }) do
        local box = _G[name .. suffix]
        if box then
            box:Hide()
            box:HookScript("OnShow", box.Hide)
        end
    end

    local shaders = _G[name .. "Shaders"]
    local dropDowns = {}
    local previous

    local items = {}
    for mode = 0, 2 do items[#items + 1] = { value = mode, text = MODE_LABELS[mode] } end

    for _, option in ipairs(OPTIONS) do
        local dropDown = utils.Dropdown(panel, {
            width = 165,
            items = items,
            get = function() return GetMode(option.key) end,
            set = function(mode)
                ProjectEbonholdOptionsService:SetSetting(option.key, mode)
                SendState()
            end,
            text = function() return option.label .. ": " .. MODE_LABELS[GetMode(option.key)] end,
        })
        if previous then
            dropDown:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -5)
        elseif shaders then
            -- Where "Death Effect" sat (Shaders + 180, -8).
            dropDown:SetPoint("TOPLEFT", shaders, "TOPLEFT", 180, -6)
        else
            dropDown:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 196, 47)
        end
        dropDown.option = option
        dropDowns[#dropDowns + 1] = dropDown
        previous = dropDown
    end

    -- The real drop-down button exists from PLAYER_LOGIN on, before the panel can first be shown:
    -- its tooltip is hooked on the first show.
    local function HookTooltip(dropDown)
        local button = dropDown.dropdown
        if not button or dropDown.tooltipHooked then return end
        dropDown.tooltipHooked = true
        local option = dropDown.option
        button:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(option.label, 1, 1, 1)
            GameTooltip:AddLine(option.tooltip, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        button:HookScript("OnLeave", function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
    end

    panel:HookScript("OnShow", function()
        for _, dropDown in ipairs(dropDowns) do
            HookTooltip(dropDown)
            dropDown:Refresh()
        end
    end)
end

-- ── Server state ─────────────────────────────────────────────────────────

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:SetScript("OnEvent", SendState)
