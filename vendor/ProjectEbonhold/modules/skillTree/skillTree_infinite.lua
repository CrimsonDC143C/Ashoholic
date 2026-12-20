-- Infinite node tiers of the Soul Ash tree centre (owner, 2026-12-01).
-- Mirrors Ashendor::InfiniteTree (SkillTreeHandler.h) and SkillTreeNode::GetSoulPointsCostForRank:
-- change both sides together, or the budget preview and the locks stop matching the server.
--
--   * every infinite node is locked until the account has earned the last Soul Ash milestone
--     (lifetime ashes, sent as the 11th number of the loadout header);
--   * Stamina / Main Stat on Gear are open from there, 50 ranks each; every other node of the
--     tiers needs the nodes linked below it at rank 50 (IT.PARENTS: Stamina -> Critical Damage,
--     Main Stat -> Movement Speed, both -> Mastery on Gear -> Endless Vitality / Endless Growth);
--   * class nodes (32010-32039, one per spec) need their class at class level 90 in its class tree
--     (ProjectEbonhold.ClassTree, skillTree_classes.lua); rank r costs r x 1 M, no rank cap on Legacy,
--     IT.nodeRankCap elsewhere (Fresh, 2026-12-08, hard-coded with the realm, see below).
-- A rank the account already holds in any of its loadouts is never locked again (the server
-- checks only the ranks an update buys).
--
-- A table rather than locals in skillTree.lua, which sits close to Lua's 200-locals cap.
local L, T = ProjectEbonhold.L, ProjectEbonhold.T

ProjectEbonhold.SkillTree = ProjectEbonhold.SkillTree or {}
local IT = {}
ProjectEbonhold.SkillTree.InfiniteTiers = IT

IT.CAPPED_MAX_RANK = 50
IT.TIER3_CURVE_LAST_RANK = 49
IT.TIER3_TAIL_BASE = 100000000
IT.TIER3_TAIL_STEP = 1000000
-- Endless Vitality / Growth: flat bonus up to this rank, then +ENDLESS_PCT_PER_RANK % of the stat per rank.
IT.ENDLESS_PCT_FROM_RANK = 160
IT.ENDLESS_PCT_PER_RANK = 1

IT.TIER = {
    [32000] = 1, [32001] = 1,               -- Stamina on Gear, Main Stat on Gear
    [32002] = 2, [32003] = 2, [32004] = 2,  -- Critical Damage, Mastery on Gear, Movement Speed
    [32005] = 2, [32006] = 2,               -- Magic Resistance, Area Damage (side nodes)
    [2000] = 3, [2002] = 3,                 -- Endless Vitality, Endless Growth
}
-- What each node of the tiers needs at rank 50: exactly the links drawn in the tree (owner,
-- 2026-12-01; server Ashendor::InfiniteTree::ParentsOf). Stamina on Gear -> Critical Damage,
-- Main Stat on Gear -> Movement Speed, both of those -> Mastery on Gear -> each Endless node.
IT.PARENTS = {
    [32002] = { 32000 },          -- Critical Damage <- Stamina on Gear
    [32004] = { 32001 },          -- Movement Speed <- Main Stat on Gear
    [32005] = { 32000 },          -- Magic Resistance <- Stamina on Gear (side node, nothing needs it)
    [32006] = { 32001 },          -- Area Damage <- Main Stat on Gear (side node, nothing needs it)
    [32003] = { 32002, 32004 },   -- Mastery on Gear <- Critical Damage + Movement Speed
    [2000] = { 32003 },           -- Endless Vitality <- Mastery on Gear
    [2002] = { 32003 },           -- Endless Growth <- Mastery on Gear
}
-- The nodes of the rings around the Soul Ash Well, drawn at 32 px instead of 40 (skillTree.lua CreateNodes;
-- owner, 2026-12-02, layout C: rings at 120 / 200 / 270 units from the well).
IT.CENTRE = {
    [32000] = true, [32001] = true, [32002] = true, [32003] = true, [32004] = true, [32005] = true, [32006] = true,
    [2000] = true, [2002] = true, [30000] = true, [30112] = true, [31990] = true,
}
-- The spell each of those nodes teaches (its name names it in the lock line).
IT.SPELL = { [32000] = 120123, [32001] = 120124, [32002] = 120125, [32003] = 120126, [32004] = 120127,
    [32005] = 120128, [32006] = 120129 }

-- Class nodes: node id -> class id (server Ashendor::InfiniteTree::ClassOfClassNode).
IT.CLASS_NODE_RANK_STEP = 1000000
IT.CLASS_NODE = {
    [32010] = 1, -- Warrior Arms
    [32011] = 1, -- Warrior Fury
    [32012] = 1, -- Warrior Protection
    [32013] = 2, -- Paladin Holy
    [32014] = 2, -- Paladin Protection
    [32015] = 2, -- Paladin Retribution
    [32016] = 3, -- Hunter Beast Mastery
    [32017] = 3, -- Hunter Marksmanship
    [32018] = 3, -- Hunter Survival
    [32019] = 4, -- Rogue Assassination
    [32020] = 4, -- Rogue Combat
    [32021] = 4, -- Rogue Subtlety
    [32022] = 5, -- Priest Discipline
    [32023] = 5, -- Priest Holy
    [32024] = 5, -- Priest Shadow
    [32025] = 6, -- Death Knight Blood
    [32026] = 6, -- Death Knight Frost
    [32027] = 6, -- Death Knight Unholy
    [32028] = 7, -- Shaman Elemental
    [32029] = 7, -- Shaman Enhancement
    [32030] = 7, -- Shaman Restoration
    [32031] = 8, -- Mage Arcane
    [32032] = 8, -- Mage Fire
    [32033] = 8, -- Mage Frost
    [32034] = 9, -- Warlock Affliction
    [32035] = 9, -- Warlock Demonology
    [32036] = 9, -- Warlock Destruction
    [32037] = 11, -- Druid Balance
    [32038] = 11, -- Druid Feral
    [32039] = 11, -- Druid Restoration
}

-- Fresh realms (owner, 2026-12-08; server Ashendor::InfiniteTree::FRESH_*): on every realm but Legacy a
-- branch rank gives +1 % to its spell and a class node rank +0.5 % to each spell of its list, whatever the
-- spell's share, and neither counts more than the cap (links included). The healing nodes keep their value
-- per rank, capped too. Ranks held above the cap stay, they give nothing more; buying past it is refused.
-- Cap 0 = Legacy: 12/05 values. Hard-coded with the realm (modules/realm/realm_spells.lua, owner
-- 2026-12-11), no longer read from the loadout header (its 12th number is still sent, for older add-ons).
local realmRules = ProjectEbonhold.RealmSkillTree
IT.FRESH_BRANCH_PCT_PER_RANK = realmRules.branchPctPerRank
IT.FRESH_CLASS_NODE_PCT_PER_RANK = realmRules.classNodePctPerRank
IT.HEALER_NODE = { [32013] = true, [32022] = true, [32023] = true, [32030] = true, [32039] = true }
IT.nodeRankCap = ProjectEbonhold.RealmNodeRankCap()
-- Other infinite nodes capped on the same realms, at their own rank (server Ashendor::InfiniteTree::
-- BastionRankCap, owner 2026-12-09): applied when IT.nodeRankCap > 0, i.e. everywhere but Legacy.
IT.FRESH_NODE_CAP = realmRules.nodeCaps
-- Endless Harvest: capped on PTR and Fresh, not on Legacy (server Ashendor::InfiniteTree::HarvestRankCap).
IT.harvestRankCap = ProjectEbonhold.RealmHarvestRankCap()

--- Realm rank cap of a node that is not a class node (Bastion and Harvest off Legacy), nil
--- when this realm does not cap it or for any other node.
local function freshNodeCap(nodeId)
    if nodeId == realmRules.harvestNodeId then
        return (IT.harvestRankCap or 0) > 0 and IT.harvestRankCap or nil
    end
    if (IT.nodeRankCap or 0) <= 0 then return nil end
    return IT.FRESH_NODE_CAP[nodeId]
end

-- Filled from the loadout packet (skillTree.lua, after skillTree_service.lua parsed it).
IT.lifetimeAshes = 0
IT.ownedRanks = {}

--- Lifetime Soul Ashes asked by the last milestone of the bar at the top of the tree.
function IT.LastMilestone()
    local list = ProjectEbonhold.SoulAshesMilestones
    local last = list and list[#list]
    if type(last) == "table" then return last.soulAshes or 0 end
    return last or 0
end

function IT.MilestonesReached()
    return (IT.lifetimeAshes or 0) >= IT.LastMilestone()
end

--- Max rank of an infinite node: 50 on tiers I and II, the realm's cap on class nodes and branches
--- (Fresh), nil when it has no cap.
function IT.MaxRank(nodeId)
    local tier = IT.TIER[nodeId]
    if tier == 1 or tier == 2 then return IT.CAPPED_MAX_RANK end
    if IT.CLASS_NODE[nodeId] and (IT.nodeRankCap or 0) > 0 then return IT.nodeRankCap end
    return freshNodeCap(nodeId)
end

--- True for a class node or a branch on a capped (Fresh) realm.
function IT.IsCappedClassNode(nodeId)
    return IT.CLASS_NODE[nodeId] ~= nil and (IT.nodeRankCap or 0) > 0
end

--- Fresh value per rank of a damage class node or a branch, nil on Legacy and for the healing nodes
--- (they keep the value of TalentDatabase.lua).
function IT.FreshPctPerRank(nodeId)
    if not IT.IsCappedClassNode(nodeId) or IT.HEALER_NODE[nodeId] then return nil end
    return IT.BRANCH and IT.BRANCH[nodeId] and IT.FRESH_BRANCH_PCT_PER_RANK or IT.FRESH_CLASS_NODE_PCT_PER_RANK
end

--- The rank a node's bonus is computed at: held to the realm's cap on class nodes and branches.
function IT.CountedRank(nodeId, rank)
    if IT.IsCappedClassNode(nodeId) then return math.min(rank, IT.nodeRankCap) end
    local cap = freshNodeCap(nodeId)
    if cap then return math.min(rank, cap) end
    return rank
end

--- True for a node capped on this realm whose ranks above the cap are simply not shown (Bastion, owner
--- 2026-12-10: "juste limiter à 50/50", no "ranks above" line).
function IT.HidesRanksOverCap(nodeId)
    return freshNodeCap(nodeId) ~= nil
end

--- The rank shown on screen ("N/50", tooltip): held to the cap for those nodes, the real rank otherwise.
function IT.ShownRank(nodeId, rank)
    local cap = freshNodeCap(nodeId)
    if cap then return math.min(rank, cap) end
    return rank
end

--- Price of one rank, or nil to fall back to the generic infinite formula.
function IT.Cost(nodeId, base, growth, rank)
    if IT.CLASS_NODE[nodeId] then return rank * IT.CLASS_NODE_RANK_STEP end
    local tier = IT.TIER[nodeId]
    if tier == 3 and rank > IT.TIER3_CURVE_LAST_RANK then
        return IT.TIER3_TAIL_BASE + (rank - IT.TIER3_CURVE_LAST_RANK) * IT.TIER3_TAIL_STEP
    end
    if tier == 1 or tier == 2 then
        return math.max(math.ceil(base * growth ^ (rank - 1) - 0.000001), 1)
    end
    return nil
end

--- Endless Vitality / Growth: the rank the flat bonus is computed at, and the % of the stat past it.
function IT.EndlessFlatRank(rank) return math.min(rank, IT.ENDLESS_PCT_FROM_RANK) end
function IT.EndlessPct(rank) return math.max(rank - IT.ENDLESS_PCT_FROM_RANK, 0) * IT.ENDLESS_PCT_PER_RANK end

--- True when the account has class level 90 (the last) in that class's tree.
function IT.ClassMaxed(classId)
    local CT = ProjectEbonhold.ClassTree
    if not CT or not CT.Level then return false end
    return CT.Level(classId) >= (CT.MAX_LEVEL or 90)
end

--- Why the next rank of an infinite node cannot be bought ("milestones", "classlevel", "parents"),
--- or nil when it can. rankOf(nodeId) gives the rank selected on screen.
function IT.BlockReason(nodeId, nextRank, rankOf)
    if nextRank <= (IT.ownedRanks[nodeId] or 0) then return nil end
    if not IT.MilestonesReached() then return "milestones" end
    local classId = IT.CLASS_NODE[nodeId]
    if classId and not IT.ClassMaxed(classId) then return "classlevel" end
    for _, id in ipairs(IT.PARENTS[nodeId] or {}) do
        if (rankOf(id) or 0) < IT.CAPPED_MAX_RANK then return "parents" end
    end
    return nil
end

-- A prerequisite as the player reads it: its spell's name in the client's language.
local function parentName(nodeId)
    local spellId = IT.SPELL[nodeId] and ProjectEbonhold.RealmSpell(IT.SPELL[nodeId])
    return (spellId and GetSpellInfo(spellId)) or tostring(nodeId)
end

--- The red tooltip line for a lock reason (nodeId: the locked node, for "parents"; rankOf: the rank
--- selected on screen, as for BlockReason). Worded "Requires ...", like the rest of the tree's
--- prerequisites (owner, 2026-12-02: "c'est pas Locked, c'est Require").
function IT.BlockText(reason, nodeId, rankOf)
    if reason == "milestones" then
        return T("Requires every Soul Ash milestone ({ashes} Soul Ashes earned).",
            { ashes = ProjectEbonhold.FormatThousands(IT.LastMilestone()) })
    elseif reason == "classlevel" then
        return L["Requires class level 90 in this node's class tree."]
    elseif reason == "parents" then
        -- The nodes still under rank 50, each with its rank: "Requires Critical Damage (12/50), ..."
        local parts = {}
        for _, id in ipairs(IT.PARENTS[nodeId] or {}) do
            local rank = rankOf and rankOf(id) or 0
            if rank < IT.CAPPED_MAX_RANK then
                table.insert(parts, parentName(id) .. " (" .. rank .. "/" .. IT.CAPPED_MAX_RANK .. ")")
            end
        end
        return T("Requires {parts}", { parts = table.concat(parts, ", ") })
    end
    return nil
end

--- "Soul Ashes earned: X / Y" under the milestone lock.
function IT.ProgressText()
    return T("Soul Ashes earned: {earned} / {needed}", {
        earned = ProjectEbonhold.FormatThousands(IT.lifetimeAshes or 0),
        needed = ProjectEbonhold.FormatThousands(IT.LastMilestone()),
    })
end


--- Called with the parsed loadout packet: lifetime ashes and the highest rank of each node over
--- every loadout of the account (the ranks the server will never lock again).
function IT.OnLoadoutData(parsed)
    if not parsed then return end
    IT.lifetimeAshes = parsed.lifetimeSoulAshes or IT.lifetimeAshes or 0
    -- lifetime = banked + burned by prestiges; the burned part only moves with a prestige (which resends
    -- this packet), so the pool packets can keep the lifetime current (IT.OnBankedChanged)
    IT.burnedAshes = math.max(0, IT.lifetimeAshes - (parsed.totalCommitedSoulPoints or 0))
    local owned = {}
    for _, loadout in ipairs(parsed.loadouts or {}) do
        for nodeId, rank in pairs(loadout.nodeRanks or {}) do
            if rank > (owned[nodeId] or 0) then owned[nodeId] = rank end
        end
    end
    IT.ownedRanks = owned
end

--- Called with the banked Soul Ashes of every pool packet (an offering, a Callboard claim...): the loadout
--- packet comes only when the tree is first opened, so without this the Soul Ash Well and the infinite
--- node lock stayed at the login value until a relog (bug 4830).
function IT.OnBankedChanged(banked)
    if not banked or not IT.burnedAshes then return end
    IT.lifetimeAshes = math.max(IT.lifetimeAshes or 0, banked + IT.burnedAshes)
end
