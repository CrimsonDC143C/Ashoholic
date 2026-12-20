-- realm_spells.lua -- spells that differ between the Legacy realm and the new realms (Fresh, PTR).
--
-- Twin of the server table src/server/game/Ashendor/Utils/RealmSpellMap.h (owner, 2026-12-11): one
-- Spell.dbc serves every realm, so a spell that must differ gets a copy with its own id, and this table
-- says which id each side uses. Hard-coded on both sides, nothing is sent by the server: change both
-- together.
--   legacy = the id on the Legacy realm (0 = the spell does not exist there)
--   fresh  = the id on the new realms   (0 = the spell does not exist there)
--
-- ProjectEbonhold.RealmSpell(id) gives the id this realm uses: the id itself when it is not listed, nil
-- when the spell does not exist on this realm. The skill tree shows its spells through it, and takes its
-- realm rules (caps, value per rank) from ProjectEbonhold.RealmSkillTree below.

ProjectEbonhold = ProjectEbonhold or {}

ProjectEbonhold.RealmSpellEntries = {
    -- Racials (2026-12-10 / 2026-12-11): the new realms' passives are copies of the stock rows at 2420000-2420025
    -- (Player.h g_FreshRaceRacials). The stock ones stay on Legacy.
    { 20597, 2420000 }, -- Human: Sword Specialization -> Sword and Mace Specialization (+3% crit damage)
    { 20599, 2420001 }, -- Human: Diplomacy (reputation) -> Diplomacy (+1% Versatility)
    { 20595, 2420002 }, -- Dwarf: Gun Specialization (+1% crit) -> +3% crit damage with guns
    { 20594, 2420003 }, -- Dwarf: Stoneform (active) -> Stoneform (-3% damage taken)
    { 20596, 2420004 }, -- Dwarf: Frost Resistance -> -3% Frost damage taken
    { 20591, 2420005 }, -- Gnome: Expansive Mind -> +5% Intellect
    { 20592, 2420006 }, -- Gnome: Arcane Resistance -> -3% Arcane damage taken
    { 20582, 2420007 }, -- Night Elf: Quickness -> +2% dodge
    { 20583, 2420008 }, -- Night Elf: Nature Resistance -> -3% Nature damage taken
    { 20585, 2420009 }, -- Night Elf: Wisp Spirit -> Touch of Elune (+1% crit damage)
    { 6562, 2420010 }, -- Draenei: Heroic Presence (hit) -> +1% Versatility, party
    { 20579, 2420011 }, -- Undead: Shadow Resistance -> -3% Shadow damage taken (Draenei too, g_FreshRaceRacials)
    { 28875, 2420012 }, -- Draenei: Gemcutting -> +15 Jewelcrafting
    { 21563, 2420013 }, -- Orc: Command (pets) -> +3% damage, self and pet
    { 20574, 2420014 }, -- Orc: Axe Specialization (expertise) -> +3% crit damage
    { 20572, 2420015 }, -- Orc: Blood Fury (active) -> +1% attack power and spell power
    { 0, 2420016 }, -- Orc: Blood Fury's hidden +1% healing power (linked aura, never learned)
    { 20577, 2420017 }, -- Undead: Cannibalize (active) -> 1% health on kill
    { 7744, 2420018 }, -- Undead: Will of the Forsaken (active) -> +1% Mastery
    { 20550, 2420019 }, -- Tauren: Endurance -> +5% maximum health
    { 20551, 2420020 }, -- Tauren: Nature Resistance -> -3% Nature damage taken
    { 20555, 2420021 }, -- Troll: Regeneration -> 1% health every 2 s
    { 26290, 2420022 }, -- Troll: Bow Specialization (+1% crit) -> +3% crit damage with bows
    { 822, 2420023 }, -- Blood Elf: Magic Resistance -> -3% magic damage taken
    { 28877, 2420024 }, -- Blood Elf: Arcane Affinity -> +15 Enchanting
    { 28730, 2420025 }, -- Blood Elf: Arcane Torrent (active) -> +3% mana and energy regeneration
    -- Racials that only Legacy has (actives, dead passives, per-class variants of the rows above)
    { 20600, 0 }, { 58985, 0 }, { 20864, 0 }, { 59752, 0 }, -- Human: Perception (x2), Mace Specialization, Every Man for Himself
    { 2481, 0 }, { 59224, 0 }, -- Dwarf: Find Treasure, Mace Specialization
    { 20589, 0 }, -- Gnome: Escape Artist
    { 58984, 0 }, { 21009, 0 }, -- Night Elf: Shadowmeld, Elusiveness
    { 28878, 0 }, { 28880, 0 }, { 59542, 0 }, { 59543, 0 }, { 59544, 0 }, { 59545, 0 }, -- Draenei: Inspiring Presence, Gift of the Naaru
    { 59547, 0 }, { 59548, 0 },
    { 59221, 0 }, { 59535, 0 }, { 59536, 0 }, { 59538, 0 }, { 59539, 0 }, { 59540, 0 }, -- Draenei: Shadow Resistance per class
    { 59541, 0 },
    { 20573, 0 }, { 20575, 0 }, { 20576, 0 }, { 54562, 0 }, { 65222, 0 }, -- Orc: Hardiness, Command per class
    { 33697, 0 }, { 33702, 0 }, -- Orc: Blood Fury per class
    { 5227, 0 }, -- Undead: Underwater Breathing
    { 20549, 0 }, -- Tauren: War Stomp
    { 26297, 0 }, { 20558, 0 }, { 58943, 0 }, -- Troll: Berserking, Throwing Specialization, Da Voodoo Shuffle
    { 25046, 0 }, { 50613, 0 }, -- Blood Elf: Arcane Torrent (energy, runic power)
}

-- Same rule as the prestige rewards (prestige_data.lua): a realm whose name says neither "fresh" nor
-- "ptr" is the Legacy realm. The server decides by realm id (Ashendor::InfiniteTree::IsLegacyRealm).
local function IsLegacyRealm()
    local realm = string.lower(GetRealmName() or "")
    return realm:find("fresh", 1, true) == nil and realm:find("ptr", 1, true) == nil
end
ProjectEbonhold.IsLegacyRealm = IsLegacyRealm

-- Skill tree rules that differ between the realms (server: SkillTreeHandler.h, Ashendor::InfiniteTree::
-- FRESH_*). Legacy: no cap, the 12/05 values of TalentDatabase.lua. New realms: class nodes +0.5 % and
-- branches +1 % per rank on their spells, both counted up to 100 ranks (links included), Bastion up to
-- 50. skillTree_infinite.lua reads them.
ProjectEbonhold.RealmSkillTree = {
    nodeRankCap         = 100,                -- FRESH_NODE_RANK_CAP (class nodes, branches, healing nodes)
    branchPctPerRank    = 1,                  -- FRESH_BRANCH_PCT_PER_RANK
    classNodePctPerRank = 0.5,                -- FRESH_CLASS_NODE_PCT_PER_RANK
    nodeCaps            = { [30000] = 50 },   -- FRESH_BASTION_RANK_CAP: Bastion (node 30000, spell 120120)
    -- HARVEST_RANK_CAP (owner, 2026-12-13): Endless Harvest (node 30112) stops at 119 on PTR and the
    -- Fresh realms, not on Legacy. Past it its price stops rising while its gain keeps doubling.
    harvestNodeId       = 30112,
    harvestRankCap      = 119,
}

--- Rank cap of the class nodes and branches on this realm, 0 on Legacy (no cap).
function ProjectEbonhold.RealmNodeRankCap()
    return IsLegacyRealm() and 0 or ProjectEbonhold.RealmSkillTree.nodeRankCap
end

--- Rank cap of Endless Harvest on this realm, 0 on Legacy (no cap).
function ProjectEbonhold.RealmHarvestRankCap()
    return IsLegacyRealm() and 0 or ProjectEbonhold.RealmSkillTree.harvestRankCap
end

local legacyToFresh, freshToLegacy

local function BuildMaps()
    legacyToFresh, freshToLegacy = {}, {}
    for _, entry in ipairs(ProjectEbonhold.RealmSpellEntries) do
        local legacy, fresh = entry[1], entry[2]
        if legacy ~= 0 and legacyToFresh[legacy] == nil then legacyToFresh[legacy] = fresh end
        if fresh ~= 0 and freshToLegacy[fresh] == nil then freshToLegacy[fresh] = legacy end
    end
end

---@param spellId number
---@return number|nil the id this realm uses, nil when the spell does not exist on this realm
function ProjectEbonhold.RealmSpell(spellId)
    if not spellId then return spellId end
    if not legacyToFresh then BuildMaps() end
    local map = IsLegacyRealm() and freshToLegacy or legacyToFresh
    local mapped = map[spellId]
    if mapped == nil then return spellId end
    if mapped == 0 then return nil end
    return mapped
end
