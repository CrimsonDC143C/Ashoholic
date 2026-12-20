-- skillTree_realm.lua -- the skill tree shows each node's spell as this realm has it.
--
-- TalentDatabase.lua lists one set of node spells for every realm. When a spell differs between the
-- Legacy realm and the new realms, modules/realm/realm_spells.lua maps it (the server does the same in
-- Player::LearnSpell, RealmSpellMap.h): this swaps the ids once, at load, so the icons, names, tooltips
-- and "known" checks all read the spell this realm teaches. A spell this realm does not have keeps its
-- id, so the node still draws.

local tree = TalentDatabase and TalentDatabase[0]
if tree and tree.nodes and ProjectEbonhold.RealmSpell then
    for _, node in ipairs(tree.nodes) do
        if node.spells then
            for i, spellId in ipairs(node.spells) do
                node.spells[i] = ProjectEbonhold.RealmSpell(spellId) or spellId
            end
        end
    end
end
