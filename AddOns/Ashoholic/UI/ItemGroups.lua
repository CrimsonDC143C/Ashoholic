-- Local, profile-backed grouping. Inventory, Settings and imports share these
-- operations; they never change observed items or send character-data packets.
local addonName = ...
local addon = _G[addonName]
local UI, Data = addon.UI, addon.Data
local Groups = {}
UI.ItemGroups = Groups

Groups.MAX_GROUPS, Groups.MAX_ASSIGNMENTS = 64, 1000
Groups.MAX_RULES, Groups.MAX_DEPTH, Groups.MAX_CODE = 16, 8, 524294
Groups.BUILTINS = {
    "Ammunition", "Bags", "Consumables", "Enchanting Materials", "Equipment",
    "Equipment - Armor", "Equipment - Jewelry", "Equipment - Weapons", "Gems",
    "Glyphs", "Junk", "Keys", "Miscellaneous", "Quest Items", "Recipes",
    "Trade Goods", "Unresolved",
    "Crafting (automatic)", "Reagents (automatic)", "Quiver (automatic)",
    "Hearthstone (automatic)", "Projectiles (automatic)", "Other (automatic)",
}
Groups.LABELS = {
    ["Crafting (automatic)"] = "Crafting", ["Reagents (automatic)"] = "Reagents",
    ["Quiver (automatic)"] = "Quiver", ["Hearthstone (automatic)"] = "Hearthstone",
    ["Projectiles (automatic)"] = "Projectiles", Bags = "Bag",
    ["Other (automatic)"] = "Other",
    ["Equipment - Armor"] = "Armor", ["Equipment - Weapons"] = "Weapons",
    ["Equipment - Jewelry"] = "Jewelry",
}
Groups.DEFAULT_ORDER = {
    "Quest Items", "Consumables", "Equipment", "Equipment - Weapons", "Equipment - Armor",
    "Equipment - Jewelry", "Crafting (automatic)", "Reagents (automatic)", "Trade Goods",
    "Enchanting Materials", "Recipes", "Bags",
    "Quiver (automatic)", "Keys", "Gems", "Glyphs", "Miscellaneous", "Hearthstone (automatic)",
    "Other (automatic)", "Junk",
}
local defaultParents = {
    ["Equipment - Weapons"] = "Equipment", ["Equipment - Armor"] = "Equipment",
    ["Equipment - Jewelry"] = "Equipment", ["Reagents (automatic)"] = "Crafting (automatic)",
    ["Trade Goods"] = "Crafting (automatic)", ["Enchanting Materials"] = "Crafting (automatic)",
    Recipes = "Crafting (automatic)",
}
local retired = { Ammunition = true, ["Projectiles (automatic)"] = true }
function Groups.IsRetired(name) return retired[name] == true end
local builtinFolders = { Equipment = true, ["Crafting (automatic)"] = true }
local defaultClasses = {
    ["Equipment - Armor"] = "armor", ["Equipment - Weapons"] = "weapon",
    Consumables = "consumable", Bags = "container", ["Quiver (automatic)"] = "quiver",
    ["Reagents (automatic)"] = "reagent", ["Trade Goods"] = "trade goods",
    Recipes = "recipe", Gems = "gem", Glyphs = "glyph",
}
local defaultPriority = { "Equipment - Jewelry", "Equipment - Weapons", "Equipment - Armor",
    "Consumables", "Bags", "Quiver (automatic)", "Reagents (automatic)", "Enchanting Materials",
    "Trade Goods", "Gems", "Recipes", "Glyphs", "Miscellaneous" }
local empty = {}
Groups.DEFAULT_EXPRESSIONS = {
    ["Quest Items"] = "ANY ( class: Quest )", Consumables = "ANY ( class: Consumable )",
    ["Equipment - Weapons"] = "ANY ( class: Weapon )", ["Equipment - Armor"] = "ANY ( class: Armor )",
    ["Equipment - Jewelry"] = "ANY ( jewelry )", ["Reagents (automatic)"] = "ANY ( reagent )",
    ["Trade Goods"] = "ANY ( trade goods )", ["Enchanting Materials"] = "ALL ( trade goods, enchanting )",
    Recipes = "ANY ( recipe )", Bags = "ANY ( container )", ["Quiver (automatic)"] = "ANY ( quiver )",
    Keys = "ANY ( keys )", Gems = "ANY ( gem )", Glyphs = "ANY ( glyph )",
    ["Projectiles (automatic)"] = "ANY ( projectile )", Miscellaneous = "ALL ( NOT ( gear ) )",
    ["Hearthstone (automatic)"] = 'ALL ( "hearthstone", unique, soulbound )',
    Junk = "ANY ( junk )", ["Other (automatic)"] = "ANY ( unmatched or unknown item details )",
}
local builtinLabelKeys = {
    Ammunition = "itemCategoryAmmunition", Bags = "itemCategoryBags",
    Consumables = "itemCategoryConsumables", ["Enchanting Materials"] = "itemCategoryEnchantingMaterials",
    Equipment = "itemCategoryEquipment", ["Equipment - Armor"] = "itemCategoryArmor",
    ["Equipment - Jewelry"] = "itemCategoryJewelry", ["Equipment - Weapons"] = "itemCategoryWeapons",
    Gems = "itemCategoryGems", Glyphs = "itemCategoryGlyphs", Junk = "itemCategoryJunk",
    Keys = "itemCategoryKeys", Miscellaneous = "itemCategoryMiscellaneous",
    ["Quest Items"] = "itemCategoryQuestItems", Recipes = "itemCategoryRecipes",
    ["Trade Goods"] = "itemCategoryTradeGoods", Unresolved = "itemCategoryUnresolved",
    ["Crafting (automatic)"] = "itemCategoryCrafting", ["Reagents (automatic)"] = "itemCategoryReagents",
    ["Quiver (automatic)"] = "itemCategoryQuiver", ["Hearthstone (automatic)"] = "itemCategoryHearthstone",
    ["Projectiles (automatic)"] = "itemCategoryProjectiles", ["Other (automatic)"] = "itemCategoryOther",
}
local Text = addon.Locale.Text
function Groups.Label(name)
    local key = builtinLabelKeys[name]
    return key and Text(key) or Groups.LABELS[name] or name
end
local builtin, reserved = {}, {}
for _, name in ipairs(Groups.BUILTINS) do builtin[name], reserved[string.lower(name)] = true, true end
Groups.IsBuiltin = function(name) return builtin[name] == true end

local function Fail(text) error("Ashoholic item groups: " .. text, 0) end
local function Integer(value, low, high)
    return type(value) == "number" and value == math.floor(value) and value >= low and value <= high
end
local function PlainName(name)
    return type(name) == "string" and #name > 0 and #name <= 64
        and name == name:match("^%s*(.-)%s*$") and not name:find("[%c|]")
end
local function Fields(value, allowed, label)
    if type(value) ~= "table" then Fail(label .. " must be a table.") end
    for key in pairs(value) do if not allowed[key] then Fail("Unknown " .. label .. " field: " .. tostring(key)) end end
end
local function Array(value, maximum, label)
    if type(value) ~= "table" then Fail(label .. " must be a list.") end
    local count = 0
    for key in pairs(value) do
        if not Integer(key, 1, maximum) then Fail("Invalid " .. label .. " list.") end
        count = count + 1
    end
    if count ~= #value or count > maximum then Fail("Invalid or oversized " .. label .. " list.") end
end

function Groups.ValidateRule(rule)
    Fields(rule, { enabled = true, names = true, classes = true, qualities = true,
        minLevel = true, maxLevel = true, ids = true }, "rule")
    if type(rule.enabled) ~= "boolean" then Fail("A rule needs an enabled flag.") end
    local criteria = 0
    for _, field in ipairs({ "names", "classes", "qualities", "ids" }) do
        if rule[field] ~= nil then
            Array(rule[field], field == "ids" and 1000 or 64, field)
            if #rule[field] == 0 then Fail("Remove empty criteria from the rule.") end
            criteria = criteria + 1
            for _, value in ipairs(rule[field]) do
                if field == "names" then
                    if type(value) ~= "string" or #value == 0 or #value > 128 or value:find("[%c|]") then
                        Fail("Name criteria must contain plain text, up to 128 characters.")
                    end
                elseif field == "classes" then
                    Fields(value, { name = true, subclasses = true }, "class criterion")
                    if not PlainName(value.name) then Fail("Invalid item class.") end
                    if value.subclasses ~= nil then
                        Array(value.subclasses, 64, "subclasses")
                        if #value.subclasses == 0 then Fail("Remove empty subclass lists.") end
                        for _, name in ipairs(value.subclasses) do
                            if not PlainName(name) then Fail("Invalid item subclass.") end
                        end
                    end
                elseif field == "qualities" then
                    if not Integer(value, 0, 7) then Fail("Quality must be between 0 and 7.") end
                elseif not Integer(value, 1, 2147483647) then Fail("Invalid item ID.") end
            end
        end
    end
    for _, field in ipairs({ "minLevel", "maxLevel" }) do
        if rule[field] ~= nil then
            if not Integer(rule[field], 0, 100000) then Fail("Invalid item-level range.") end
            criteria = criteria + 1
        end
    end
    if rule.minLevel and rule.maxLevel and rule.minLevel > rule.maxLevel then Fail("Minimum level exceeds maximum.") end
    if criteria == 0 then Fail("Choose at least one rule criterion.") end
    return UI.Clone(rule)
end

function Groups.CleanConfig(value)
    Fields(value, { order = true, parents = true, rules = true, folders = true, layout = true, hidden = true }, "configuration")
    Array(value.order, Groups.MAX_GROUPS, "group order")
    if type(value.parents) ~= "table" or type(value.rules) ~= "table" then Fail("Invalid group configuration.") end
    local seen = {}
    for _, name in ipairs(value.order) do
        if not PlainName(name) or reserved[string.lower(name)] or seen[string.lower(name)] then Fail("Invalid group order.") end
        seen[string.lower(name)] = true
    end
    for name, parent in pairs(value.parents) do
        if not PlainName(name) or parent ~= false and not PlainName(parent) then Fail("Invalid parent group.") end
    end
    for name, rules in pairs(value.rules) do
        if not PlainName(name) then Fail("Invalid rule group.") end
        Array(rules, Groups.MAX_RULES, "rules")
        for _, rule in ipairs(rules) do Groups.ValidateRule(rule) end
    end
    local folders, layout = value.folders or {}, value.layout or {}
    if type(folders) ~= "table" then Fail("Invalid parent-folder configuration.") end
    for name, enabled in pairs(folders) do
        if not PlainName(name) or type(enabled) ~= "boolean" then Fail("Invalid parent folder.") end
    end
    local hidden = value.hidden or {}
    if type(hidden) ~= "table" then Fail("Invalid category visibility.") end
    local hiddenCount = 0
    for name, enabled in pairs(hidden) do
        if not PlainName(name) or enabled ~= true then Fail("Invalid hidden category.") end
        hiddenCount = hiddenCount + 1
    end
    if hiddenCount > Groups.MAX_GROUPS + #Groups.BUILTINS then Fail("Too many hidden categories.") end
    Array(layout, Groups.MAX_GROUPS + #Groups.BUILTINS, "category layout")
    local layoutNames = {}
    for _, name in ipairs(layout) do
        if not PlainName(name) or layoutNames[name] then Fail("Invalid category layout.") end
        layoutNames[name] = true
    end
    local clean = UI.Clone(value)
    clean.folders, clean.layout, clean.hidden = UI.Clone(folders), UI.Clone(layout), UI.Clone(hidden)
    return clean
end

-- Old profiles keep their flat names/assignments. Missing ordering is filled
-- alphabetically, so no saved-character schema migration is necessary.
function Groups.Read(state)
    state = state or UI.state
    local result = {
        groups = UI.Clone(state.itemCustomGroups or {}),
        overrides = UI.Clone(state.itemCategoryOverrides or {}),
        config = Groups.CleanConfig(state.itemGroupConfig or { order = {}, parents = {}, rules = {} }),
    }
    -- Unresolved was the old catch-all; retain its placement, visibility and
    -- assignments under the new built-in name, without renaming custom Other.
    local other = "Other (automatic)"
    if result.config.parents.Unresolved ~= nil then
        if result.config.parents[other] == nil then result.config.parents[other] = result.config.parents.Unresolved end
        result.config.parents.Unresolved = nil
    end
    for name, parent in pairs(result.config.parents) do
        if parent == "Unresolved" then result.config.parents[name] = other end
    end
    if result.config.hidden.Unresolved then result.config.hidden[other] = true end
    result.config.hidden.Unresolved = nil
    local converted, seen = {}, {}
    for _, name in ipairs(result.config.layout) do
        if name == "Unresolved" then name = other end
        if not seen[name] then converted[#converted + 1], seen[name] = name, true end
    end
    result.config.layout = converted
    for id, name in pairs(result.overrides) do
        if name == "Unresolved" then result.overrides[id] = other end
    end
    -- Older profiles may still refer to the removed ammunition groups. Keep
    -- manual assignments, and move their children to the top level.
    local layout = {}
    for _, name in ipairs(result.config.layout) do
        if not retired[name] then layout[#layout + 1] = name end
    end
    result.config.layout = layout
    for name, parent in pairs(result.config.parents) do
        if retired[name] then result.config.parents[name] = nil
        elseif retired[parent] then result.config.parents[name] = false end
    end
    for name in pairs(retired) do result.config.hidden[name] = nil end
    for id, name in pairs(result.overrides) do
        if retired[name] then result.overrides[id] = "Miscellaneous" end
    end
    local names, count = {}, 0
    for name, enabled in pairs(result.groups) do
        if not PlainName(name) or reserved[string.lower(name)] or enabled ~= true or names[string.lower(name)] then
            Fail("Invalid or duplicate custom group name.")
        end
        names[string.lower(name)], count = true, count + 1
    end
    if count > Groups.MAX_GROUPS then Fail("At most 64 custom groups are supported.") end
    local ordered, missing = {}, {}
    for _, name in ipairs(result.config.order) do
        if not result.groups[name] then Fail("The group order references a missing group.") end
        ordered[name] = true
    end
    for name in pairs(result.groups) do if not ordered[name] then missing[#missing + 1] = name end end
    table.sort(missing)
    for _, name in ipairs(missing) do result.config.order[#result.config.order + 1] = name end
    result.parents, result.layout = UI.Clone(defaultParents), {}
    local function Exists(name) return result.groups[name] or builtin[name] end
    for name in pairs(result.config.hidden) do
        if not Exists(name) then Fail("Visibility references a missing category.") end
    end
    for name, parent in pairs(result.config.parents) do
        if not Exists(name) or parent and not Exists(parent) then Fail("A parent references a missing group.") end
        result.parents[name] = parent or nil
    end
    for name in pairs(result.config.rules) do if not result.groups[name] then Fail("Rules reference a missing group.") end end
    for name, folder in pairs(result.config.folders) do
        if not result.groups[name] then Fail("A folder references a missing custom group.") end
        if folder and #(result.config.rules[name] or {}) > 0 then Fail("Parent folders cannot have item rules.") end
    end
    local layoutSeen = {}
    for _, list in ipairs({ result.config.layout, result.config.order, Groups.DEFAULT_ORDER }) do
        for _, name in ipairs(list) do
            if not Exists(name) then Fail("The category layout references a missing group.") end
            if not layoutSeen[name] then
                result.layout[#result.layout + 1], layoutSeen[name] = name, true
            end
        end
    end
    for _, name in ipairs(result.layout) do
        local seen, depth, current = {}, 0, name
        while current do
            if seen[current] then Fail("Groups cannot contain a cycle.") end
            seen[current], depth = true, depth + 1
            if depth > Groups.MAX_DEPTH then Fail("Groups may be nested at most eight levels deep.") end
            current = result.parents[current]
        end
    end
    count = 0
    for id, name in pairs(result.overrides) do
        if not Integer(id, 1, 2147483647) or not (result.groups[name] or builtin[name]) then
            Fail("An item assignment references an invalid item or group.")
        end
        if result.config.folders[name] then Fail("Parent folders cannot contain manual item assignments.") end
        count = count + 1
    end
    if count > Groups.MAX_ASSIGNMENTS then Fail("At most 1000 manual assignments are supported.") end
    result.children = {}
    for _, name in ipairs(result.layout) do
        local parent = result.parents[name] or ""
        result.children[parent] = result.children[parent] or {}
        table.insert(result.children[parent], name)
    end
    return result
end

function Groups.Commit(value)
    local clean = Groups.Read({
        itemCustomGroups = value.groups, itemCategoryOverrides = value.overrides, itemGroupConfig = value.config,
    })
    UI.state.itemCustomGroups, UI.state.itemCategoryOverrides = clean.groups, clean.overrides
    UI.state.itemGroupConfig = clean.config
    UI.SaveSettings()
    if UI.RefreshItems then UI.RefreshItems() end
    local body = UI.Settings and UI.Settings.bodies["Item Groups"]
    if body and body:IsShown() and body.Refresh then body.Refresh() end
end

function Groups.CheckName(name, previous, value)
    if not PlainName(name) then return Text("itemGroupNameInvalid") end
    if reserved[string.lower(name)] then return Text("itemGroupNameReserved") end
    value = value or Groups.Read()
    for existing in pairs(value.groups) do
        if existing ~= previous and string.lower(existing) == string.lower(name) then
            return Text("itemGroupNameDuplicate")
        end
    end
    if not previous and #value.config.order >= Groups.MAX_GROUPS then return Text("itemGroupLimitReached") end
end

function Groups.Create(name, folder)
    local value = Groups.Read()
    local problem = Groups.CheckName(name, nil, value)
    if problem then Fail(problem) end
    value.groups[name] = true
    value.config.order[#value.config.order + 1] = name
    if folder ~= nil and type(folder) ~= "boolean" then Fail("Invalid parent-folder choice.") end
    if folder ~= nil then value.config.folders[name] = folder end
    Groups.Commit(value)
end

function Groups.Rename(name, replacement)
    local value = Groups.Read()
    if not value.groups[name] then Fail("Only custom groups may be renamed.") end
    local problem = Groups.CheckName(replacement, name, value)
    if problem then Fail(problem) end
    if name == replacement then return end
    value.groups[name], value.groups[replacement] = nil, true
    for index, current in ipairs(value.config.order) do if current == name then value.config.order[index] = replacement end end
    value.config.parents[replacement], value.config.parents[name] = value.config.parents[name], nil
    value.config.rules[replacement], value.config.rules[name] = value.config.rules[name], nil
    value.config.folders[replacement], value.config.folders[name] = value.config.folders[name], nil
    value.config.hidden[replacement], value.config.hidden[name] = value.config.hidden[name], nil
    for index, current in ipairs(value.config.layout) do if current == name then value.config.layout[index] = replacement end end
    for child, parent in pairs(value.config.parents) do if parent == name then value.config.parents[child] = replacement end end
    for id, group in pairs(value.overrides) do if group == name then value.overrides[id] = replacement end end
    UI.state.itemCollapsedCategories[name] = nil
    Groups.Commit(value)
end

function Groups.Delete(name)
    local value = Groups.Read()
    if not value.groups[name] then Fail("Only custom groups may be deleted.") end
    for child, parent in pairs(value.parents) do
        if parent == name then value.config.parents[child] = value.parents[name] or false end
    end
    value.groups[name], value.config.parents[name], value.config.rules[name] = nil, nil, nil
    value.config.folders[name] = nil
    value.config.hidden[name] = nil
    for index = #value.config.layout, 1, -1 do
        if value.config.layout[index] == name then table.remove(value.config.layout, index) end
    end
    for index = #value.config.order, 1, -1 do if value.config.order[index] == name then table.remove(value.config.order, index) end end
    for id, group in pairs(value.overrides) do if group == name then value.overrides[id] = nil end end
    UI.state.itemCollapsedCategories[name] = nil
    Groups.Commit(value)
end

function Groups.Assign(id, name)
    local value = Groups.Read()
    if not Integer(id, 1, 2147483647) then Fail("Enter a valid item ID or link.") end
    if name ~= nil and not (value.groups[name] or builtin[name]) then Fail("Choose an existing group.") end
    if Groups.IsFolder(name, value) then Fail("Choose an item category, not a parent folder.") end
    value.overrides[id] = name
    Groups.Commit(value)
end

function Groups.SetRule(name, index, rule)
    local value = Groups.Read()
    if not value.groups[name] then Fail("Only custom groups may have rules.") end
    if value.config.folders[name] then Fail("Parent folders cannot have item rules.") end
    local rules = value.config.rules[name] or {}
    if not Integer(index, 1, math.min(#rules + 1, Groups.MAX_RULES)) then Fail("The rule limit has been reached.") end
    if rule then rules[index] = Groups.ValidateRule(rule) else table.remove(rules, index) end
    value.config.rules[name] = rules
    Groups.Commit(value)
end

function Groups.LayoutTree(value)
    value = value or Groups.Read()
    local result = {}
    local function Visit(parent, depth)
        for _, name in ipairs(value.children[parent or ""] or empty) do
            result[#result + 1] = { name = name, depth = depth, parent = parent }
            Visit(name, depth + 1)
        end
    end
    Visit(nil, 0)
    return result
end

function Groups.Tree(value)
    value = value or Groups.Read()
    local result = {}
    for _, entry in ipairs(Groups.LayoutTree(value)) do
        if value.groups[entry.name] then result[#result + 1] = entry end
    end
    return result
end

function Groups.IsFolder(name, value)
    value = value or Groups.Read()
    return builtinFolders[name] or value.config.folders[name] == true
end

function Groups.CanContain(name, value)
    value = value or Groups.Read()
    if Groups.IsFolder(name, value) then return true end
    if value.groups[name] and value.config.folders[name] == nil then return true end
    for _, parent in pairs(value.parents) do if parent == name then return true end end
    return false
end

function Groups.Move(name, parent, before)
    local value = Groups.Read()
    local function Exists(current) return value.groups[current] or builtin[current] end
    if not Exists(name) or parent and not Exists(parent) then Fail("Choose existing groups for movement.") end
    if before == name then return end
    if before and (not Exists(before) or value.parents[before] ~= parent) then Fail("Invalid move target.") end
    value.config.parents[name] = parent or false
    local layout = UI.Clone(value.layout)
    for index, current in ipairs(layout) do if current == name then table.remove(layout, index); break end end
    local index = #layout + 1
    for position, current in ipairs(layout) do if current == before then index = position; break end end
    table.insert(layout, index, name)
    value.config.layout, value.config.order = layout, {}
    for _, current in ipairs(layout) do
        if value.groups[current] then value.config.order[#value.config.order + 1] = current end
    end
    Groups.Commit(value)
end

local function Has(list, value)
    for _, candidate in ipairs(list) do if candidate == value then return true end end
    return false
end
function Groups.Matches(rule, item)
    if not rule.enabled then return false end
    if rule.ids and not Has(rule.ids, item.itemId) then return false end
    if rule.qualities and not Has(rule.qualities, item.quality) then return false end
    if rule.minLevel or rule.maxLevel then
        if item.itemLevel == nil or rule.minLevel and item.itemLevel < rule.minLevel
            or rule.maxLevel and item.itemLevel > rule.maxLevel then return false end
    end
    if rule.names then
        if not item.name then return false end
        local match = false
        for _, text in ipairs(rule.names) do if string.find(string.lower(item.name), string.lower(text), 1, true) then match = true end end
        if not match then return false end
    end
    if rule.classes then
        if not item.itemType then return false end
        local match = false
        for _, class in ipairs(rule.classes) do
            if string.lower(class.name) == string.lower(item.itemType) then
                if not class.subclasses then match = true
                elseif item.itemSubType then
                    for _, name in ipairs(class.subclasses) do
                        if string.lower(name) == string.lower(item.itemSubType) then match = true end
                    end
                end
            end
        end
        if not match then return false end
    end
    return true
end

local function IsGear(item)
    local class = item.itemType and string.lower(item.itemType)
    if item.locationKey == "gear" or class == "armor" or class == "weapon"
        or item.equipLoc and item.equipLoc ~= "" and item.equipLoc ~= "INVTYPE_BAG"
            and item.equipLoc ~= "INVTYPE_AMMO" and item.equipLoc ~= "INVTYPE_QUIVER" then return true end
    if class or item.equipLoc == "" then return false end
end

-- Built-in expressions are fallback categories, not competing custom rules.
-- Unknown flags never satisfy a positive predicate or its negation.
function Groups.MatchesBuiltin(name, item)
    local class = item.itemType and string.lower(item.itemType)
    local subclass = item.itemSubType and string.lower(item.itemSubType)
    if name == "Hearthstone (automatic)" then
        local contains = item.name and string.find(string.lower(item.name), "hearthstone", 1, true) ~= nil
        if contains == false or item.unique == false or item.soulbound == false then return false end
        if contains == nil or item.unique == nil or item.soulbound == nil then return nil end
        return true
    elseif name == "Miscellaneous" then
        local gear = IsGear(item)
        if gear ~= nil then return not gear end
    elseif name == "Junk" then
        if item.quality ~= nil then return item.quality == 0 end
    elseif name == "Keys" then
        if item.locationKey == "keyring" then return true end
        if class then return string.find(class, "key", 1, true) ~= nil end
    elseif name == "Quest Items" then
        if class then return string.find(class, "quest", 1, true) ~= nil end
    elseif name == "Equipment - Jewelry" then
        if item.equipLoc ~= nil then
            return item.equipLoc == "INVTYPE_FINGER" or item.equipLoc == "INVTYPE_TRINKET"
                or item.equipLoc == "INVTYPE_NECK"
        end
    elseif name == "Enchanting Materials" then
        if class and class ~= "trade goods" then return false end
        if class and subclass then return string.find(subclass, "enchant", 1, true) ~= nil end
    else
        if defaultClasses[name] and class then return class == defaultClasses[name] end
    end
end

function Groups.DefaultCategory(item)
    if Groups.MatchesBuiltin("Hearthstone (automatic)", item) then return "Hearthstone (automatic)" end
    if Groups.MatchesBuiltin("Keys", item) then return "Keys" end
    if Groups.MatchesBuiltin("Quest Items", item) then return "Quest Items" end
    if Groups.MatchesBuiltin("Junk", item) then return "Junk" end
    if UI.state.combineEquipmentCategories and IsGear(item) then return "Equipment" end
    for _, name in ipairs(defaultPriority) do
        if Groups.MatchesBuiltin(name, item) then return name end
    end
    return "Other (automatic)"
end

-- The editor's Items box lists assignments, never rule matches or quantities.
-- Prefer the newest saved example for its icon/link without querying game data.
function Groups.ManualItems(name)
    local records, result, overrides = {}, {}, Groups.Read().overrides
    local function Add(item, updatedAt)
        if overrides[item.itemId] ~= name then return end
        local previous = records[item.itemId]
        local stamp = item.itemInfoUpdatedAt or updatedAt or 0
        if not previous or stamp > previous.stamp then
            records[item.itemId] = { item = UI.Clone(item), stamp = stamp }
        end
    end
    for _, account in ipairs(Data.GetRoster()) do
        for _, character in ipairs(account.characters) do
            for _, key in ipairs({ "bags", "keyring", "personalBank", "extendedBank" }) do
                local snapshot = character[key]
                for _, container in ipairs(snapshot and snapshot.containers or {}) do
                    for _, item in ipairs(container.items) do Add(item, snapshot.updatedAt) end
                end
            end
            for _, item in ipairs(character.gear and character.gear.slots or {}) do Add(item, character.gear.updatedAt) end
        end
        for _, container in ipairs(account.warbandItems and account.warbandItems.containers or {}) do
            for _, item in ipairs(container.items) do Add(item, account.warbandItems.updatedAt) end
        end
    end
    for id, group in pairs(overrides) do
        if group == name then
            local item = records[id] and records[id].item
            if not item then
                local link = "item:" .. id .. ":0:0:0:0:0:0:0"
                item = Data.GetCachedItemDetails(link) or {}
                item.itemId, item.link, item.variantComplete = id, link, false
            end
            item.count, item.sources = nil, nil
            result[#result + 1] = item
        end
    end
    table.sort(result, function(left, right) return left.itemId < right.itemId end)
    return result
end

function Groups.Category(item, fallback, value)
    value = value or Groups.Read()
    if value.overrides[item.itemId] then return value.overrides[item.itemId] end
    local function Match(parent)
        for _, name in ipairs(value.children[parent or ""] or empty) do
            local child = Match(name)
            if child then return child end
            for _, rule in ipairs(value.config.rules[name] or empty) do
                if Groups.Matches(rule, item) then return name end
            end
        end
    end
    return Match(nil) or fallback(item)
end

function Groups.Hidden(name, value)
    value = value or Groups.Read()
    while name do
        if UI.state.itemCollapsedCategories[name] then return true end
        name = value.parents[name]
    end
    return false
end

-- Unlike folding a heading, visibility removes the category itself. It never
-- changes assignments or automatic rule priority, and applies only to Categories.
function Groups.IsInventoryHidden(name, value)
    value = value or Groups.Read()
    while name do
        if value.config.hidden[name] then return true end
        name = value.parents[name]
    end
    return false
end

function Groups.ToggleHidden(name)
    local value = Groups.Read()
    if not value.groups[name] and not builtin[name] then Fail("Choose an existing category.") end
    value.config.hidden[name] = not value.config.hidden[name] or nil
    Groups.Commit(value)
end

function Groups.ItemId(text)
    if type(text) ~= "string" then return nil end
    local id = tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$"))
    if Integer(id, 1, 2147483647) then return id end
end

-- Preview uses saved snapshots only. Shared banks are traversed once per
-- included account, not once for every character that can access them.
function Groups.Preview(name, all, selectedKey, fallback)
    local value, rows = Groups.Read(), {}
    for _, account in ipairs(Data.GetRoster()) do
        if all or Data.IsAccountVisible(account.id) then
            local included = all
            local function Add(item, owner, location, ownerKey)
                if Groups.Category(item, fallback, value) ~= name then return end
                local key = account.id .. "\031" .. ownerKey .. "\031" .. location .. "\031" .. item.itemId
                local row = rows[key]
                if not row then
                    row = { itemId = item.itemId, name = item.name, count = 0, owner = owner,
                        location = location, accountName = account.name }
                    rows[key] = row
                end
                row.count = row.count + (item.count or 1)
            end
            local function Snapshot(snapshot, owner, location, ownerKey)
                for _, container in ipairs(snapshot and snapshot.containers or {}) do
                    for _, saved in ipairs(container.items) do
                        local item = UI.Clone(saved)
                        item.locationKey = location
                        Add(item, owner, location, ownerKey)
                    end
                end
            end
            for _, character in ipairs(account.characters) do
                local key = account.id .. "\031" .. character.guid
                if all or key == selectedKey or character.isPlayer and not selectedKey then
                    included = true
                    for _, location in ipairs({ "bags", "keyring", "personalBank", "extendedBank" }) do
                        if location ~= "keyring" or UI.state.showKeyringItems then
                            Snapshot(character[location], character.name, location, character.guid)
                        end
                    end
                    for _, item in ipairs(character.gear and character.gear.slots or {}) do
                        Add(item, character.name, "gear", character.guid)
                    end
                end
            end
            if included then Snapshot(account.warbandItems, "Account-wide", "warbandItems", "account-bank") end
        end
    end
    local result = {}
    for _, row in pairs(rows) do result[#result + 1] = row end
    table.sort(result, function(a, b)
        local left, right = (a.name or tostring(a.itemId)) .. a.accountName .. a.owner .. a.location,
            (b.name or tostring(b.itemId)) .. b.accountName .. b.owner .. b.location
        return left < right
    end)
    return result
end
