-- Rebuild the last tree after a Prestige (2026-11-25).
--
-- A Prestige wipes most of the Soul Ash Tree and the ashes come back slowly over the next run,
-- so players had to click their old build back node by node (a community add-on did it for
-- them). This module keeps a copy of the tree as the server validated it just before the
-- Prestige, and a "Rebuild" button next to Apply marks, in one click, as much of that copy as
-- the pools can pay right now: prerequisites first, cheapest first. The ranks are only
-- SELECTED, like hand clicks; nothing is spent until the player presses Apply, and the server
-- checks the price and the prerequisites of every rank as usual (SkillTreeHandler::
-- UpdateCurrentLoadout). The button goes away once the copy is fully applied again.
--
-- Storage: ProjectEbonholdDB.treeRebuild = { ranks = { [nodeId] = rank } }. SavedVariables are
-- per WoW account, like the tree itself; a reinstall loses the copy (the Export code is the
-- backup). Everything this file needs from skillTree.lua goes through ProjectEbonhold.SkillTree.
-- RebuildBridge (skillTree.lua is close to Lua's 200-locals cap, so it owns no new local here).

local L, T = ProjectEbonhold.L, ProjectEbonhold.T

local Rebuild = {}
ProjectEbonhold.SkillTreeRebuild = Rebuild

local captured = nil    -- copy taken when the Prestige was asked, kept once the server says OK
local button = nil

local function bridge()
    return ProjectEbonhold.SkillTree and ProjectEbonhold.SkillTree.RebuildBridge
end

local function savedTarget()
    local db = ProjectEbonholdDB
    return db and db.treeRebuild and db.treeRebuild.ranks
end

local function setSavedTarget(ranks)
    ProjectEbonholdDB = ProjectEbonholdDB or {}
    if ranks and next(ranks) then
        ProjectEbonholdDB.treeRebuild = { ranks = ranks }
    else
        ProjectEbonholdDB.treeRebuild = nil
    end
end

-- Nodes the rebuild can buy blind: ordinary ash-tree nodes. Class constellation nodes are kept
-- by a Prestige anyway; a choice or an Apex node needs the player's own pick (none exist in
-- the tree today, see TalentDatabase.lua).
local function rebuildable(btn)
    return btn and btn.spells and not btn.classId and not btn.isMultipleChoice and not btn.isApex
end

-- Target rank of a node: the saved rank, never above what the node can hold now (the tree may
-- have changed since the copy was taken).
local function targetRank(B, id, saved)
    local btn = B.NodeButton(id)
    if not rebuildable(btn) then return nil end
    return math.min(saved, B.MaxRank(id))
end

-- Nodes of the copy still below their target in the APPLIED tree (pending ranks not counted:
-- the copy is done only once the server has the ranks).
local function remainingNodes(B, target)
    local validated = B.ValidatedRanks() or {}
    local n = 0
    for id, saved in pairs(target) do
        local want = targetRank(B, id, saved)
        if want and want > (validated[id] or 0) then n = n + 1 end
    end
    return n
end

--- What can be selected right now toward `target`, on top of the ranks already selected.
-- Waves: each wave takes the nodes whose prerequisites are met (every parent active at its max
-- rank, the same rule as a hand click, skillTree.lua hasPrerequisites), cheapest next rank
-- first, and raises each one toward its target while its currency lasts. A node maxed in one
-- wave opens its children for the next. Read only.
-- @return { steps = { {id, fromRank, toRank} ... } (parents first), nodes = n, ranks = n,
--           cost = { [currency] = n } }
local function computePlan(B, target)
    local sim, pool = {}, {}
    local function rank(id) return sim[id] or B.Rank(id) end
    local function poolOf(c)
        if pool[c] == nil then pool[c] = B.Pool(c) end
        return pool[c]
    end
    local function prereqsMet(id)
        if B.IsStart(id) then return true end
        local parents = B.ParentsOf(id)
        if not parents or #parents == 0 then return false end
        for _, parentId in ipairs(parents) do
            local r = rank(parentId)
            if not B.NodeButton(parentId) or r <= 0 or r < B.MaxRank(parentId) then return false end
        end
        return true
    end

    local wanted = {}
    for id, saved in pairs(target) do
        local want = targetRank(B, id, saved)
        if want and want > rank(id) then wanted[id] = want end
    end

    local plan = { steps = {}, nodes = 0, ranks = 0, cost = {} }
    local fromRank = {}
    for _ = 1, 500 do -- tree depth; the bound only guards against a broken parent loop
        local wave = {}
        for id in pairs(wanted) do
            if prereqsMet(id) then
                local btn = B.NodeButton(id)
                table.insert(wave, { id = id, btn = btn, next = B.Cost(btn, rank(id) + 1) })
            end
        end
        table.sort(wave, function(a, b)
            if a.next ~= b.next then return a.next < b.next end
            return a.id < b.id
        end)

        local progressed = false
        for _, e in ipairs(wave) do
            local c = B.Currency(e.btn)
            local r = rank(e.id)
            local start = r
            while r < wanted[e.id] do
                local cost = B.Cost(e.btn, r + 1)
                if poolOf(c) < cost then break end
                pool[c] = pool[c] - cost
                plan.cost[c] = (plan.cost[c] or 0) + cost
                r = r + 1
            end
            if r > start then
                progressed = true
                if fromRank[e.id] == nil then
                    fromRank[e.id] = start
                    plan.nodes = plan.nodes + 1
                end
                plan.ranks = plan.ranks + (r - start)
                sim[e.id] = r
            end
            if r >= wanted[e.id] then wanted[e.id] = nil end
        end
        if not progressed then break end
    end

    -- Parents first: a node is listed after every node it was waiting for.
    local order = {}
    for id, from in pairs(fromRank) do table.insert(order, { id = id, fromRank = from, toRank = sim[id] }) end
    local depthOf = {}
    local function depth(id, guard)
        if depthOf[id] then return depthOf[id] end
        if guard > 500 then return 0 end
        local d = 0
        for _, p in ipairs(B.ParentsOf(id) or {}) do
            if fromRank[p] ~= nil then d = math.max(d, depth(p, guard + 1) + 1) end
        end
        depthOf[id] = d
        return d
    end
    table.sort(order, function(a, b)
        local da, db = depth(a.id, 0), depth(b.id, 0)
        if da ~= db then return da < db end
        return a.id < b.id
    end)
    plan.steps = order
    return plan
end

-- Selects the plan's ranks, paying them from the pools exactly like hand clicks
-- (skillTree.lua upgradeNodeRank / unlockPath), then refreshes the tree once.
local function applyPlan(B, plan)
    for _, step in ipairs(plan.steps) do
        local btn = B.NodeButton(step.id)
        local c = B.Currency(btn)
        for r = step.fromRank + 1, step.toRank do
            B.PoolAdd(c, -B.Cost(btn, r))
        end
        B.SetRank(step.id, step.toRank)
    end
    B.AfterChange()
end

local function costText(B, cost)
    local parts = {}
    for _, c in ipairs(B.CurrencyOrder) do
        if cost[c] then
            table.insert(parts, B.FormatThousands(cost[c]) .. " " .. B.CurrencyIcon(c))
        end
    end
    return table.concat(parts, "  ")
end

------------------------------------------------------------------------------------------------
-- Prestige hooks (prestige_service.lua)
------------------------------------------------------------------------------------------------

--- Called right before the Prestige request is sent: copies the tree the server validated.
-- A copy not fully rebuilt yet is merged in (highest rank wins), so a second Prestige taken
-- halfway through a rebuild does not shrink the target to the half-built tree.
function Rebuild.CaptureBeforePrestige()
    local B = bridge()
    local validated = B and B.ValidatedRanks()
    if not validated then captured = nil return end
    local ranks = {}
    for id, r in pairs(savedTarget() or {}) do ranks[id] = r end
    for id, r in pairs(validated) do
        if r > 0 and r > (ranks[id] or 0) then ranks[id] = r end
    end
    captured = ranks
end

--- Called on the server's answer to the Prestige request. The server sends the wiped tree
-- (SEND_LOADOUTS) before this answer (PrestigeHandler::HandleDoPrestige), so the refresh
-- below already compares the copy with the post-Prestige tree.
function Rebuild.OnPrestigeResult(ok)
    if ok and captured then setSavedTarget(captured) end
    captured = nil
    local ST = ProjectEbonhold.SkillTree
    if ok and ST and ST.RefreshTreeIfShown then ST.RefreshTreeIfShown() end
end

------------------------------------------------------------------------------------------------
-- Import (skillTree.lua ApplyImportedLoadout)
------------------------------------------------------------------------------------------------

--- Makes an imported build the rebuild target and selects what is affordable now.
-- @param ranks { [nodeId] = rank }
-- @return nodes selected now, nodes still missing after them
function Rebuild.ImportTarget(ranks)
    local B = bridge()
    if not B then return 0, 0 end
    setSavedTarget(ranks)
    local plan = computePlan(B, ranks)
    if plan.ranks > 0 then applyPlan(B, plan) else Rebuild.Refresh() end
    local left = 0
    for id, saved in pairs(ranks) do
        local want = targetRank(B, id, saved)
        if want and want > B.Rank(id) then left = left + 1 end
    end
    return plan.nodes, left
end

------------------------------------------------------------------------------------------------
-- The button
------------------------------------------------------------------------------------------------

--- Shows or hides the button from the copy. Called at the end of every tree refresh
-- (skillTree.lua refreshAccessibility: clicks, pool packets, Apply answers, tree opening).
-- The plan itself is NOT computed here (2026-11-27, client freezes): computePlan sorts the
-- ~1 600 nodes once per wave, 100-300 ms on this client, and a pool packet per kill while the
-- tree is open ran it every time. It is computed only on hover (tooltip) and on click.
function Rebuild.Refresh()
    if not button then return end
    local B = bridge()
    local target = savedTarget()
    if not B or not target then
        button:Hide()
        return
    end
    -- Before the first Apply answer of the session there is nothing validated to compare to.
    if not B.ValidatedRanks() then button:Hide() return end
    if remainingNodes(B, target) == 0 then
        setSavedTarget(nil)
        button:Hide()
        return
    end

    button:SetText(L["Rebuild"])
    button:GetFontString():SetTextColor(1, 0.82, 0)
    button:Show()
end

local function showTooltip(self)
    local B = bridge()
    local target = savedTarget()
    if not B or not target then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["Rebuild your last tree"], 1, 1, 1)
    GameTooltip:AddLine(L["Selects the nodes of the tree you had before your last Prestige, as far as your Soul Ashes go. Nothing is spent until you press Apply."], 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(" ")
    local plan = computePlan(B, target)   -- once per hover, see Rebuild.Refresh
    if plan.ranks > 0 then
        GameTooltip:AddLine(T("Ready now: {nodes} nodes ({ranks} ranks) for {cost}", { nodes = plan.nodes, ranks = plan.ranks, cost = costText(B, plan.cost) }), 0, 1, 0, true)
    else
        GameTooltip:AddLine(L["Nothing affordable yet: earn more to continue."], 1, 0.5, 0.3, true)
    end
    GameTooltip:AddLine(T("Still missing from your last tree: {nodes} nodes", { nodes = remainingNodes(B, target) }), 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(L["Right-click: forget this tree"], 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

StaticPopupDialogs["EBONHOLD_SKILLTREE_FORGET_REBUILD"] = {
    text = L["Forget the tree saved before your last Prestige? The Rebuild button will go away."],
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        setSavedTarget(nil)
        Rebuild.Refresh()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

--- Creates the button on the tree's bottom bar, left of Apply (skillTree.lua CreateBottomBar).
function Rebuild.CreateButton(bottomBar, applyButton)
    if button then return end
    button = CreateFrame("Button", "skillTreeRebuildButton", bottomBar, "UIPanelButtonTemplate")
    button:SetSize(104, 24)
    button:SetPoint("RIGHT", applyButton, "LEFT", -6, 0)
    button:SetFrameLevel(bottomBar:GetFrameLevel() + 6)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then
            StaticPopup_Show("EBONHOLD_SKILLTREE_FORGET_REBUILD")
            return
        end
        local B = bridge()
        local target = savedTarget()
        if not B or not target then return end
        local plan = computePlan(B, target)
        if plan.ranks > 0 then applyPlan(B, plan) end
        if GameTooltip:IsOwned(self) then showTooltip(self) end
    end)
    button:SetScript("OnEnter", showTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:Hide()
    Rebuild.Refresh()
end
