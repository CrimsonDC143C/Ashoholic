-- Group sharing is a versioned, data-only copy/paste format, independent of Sync transport.
local addonName = ...
local addon = _G[addonName]
local UI, Groups, Codec = addon.UI, addon.UI.ItemGroups, addon.Sync.Codec
local PREFIX = "ASHG1:"

local function Fail(text) error("Ashoholic item groups: " .. text, 0) end
local function CheckPacket(packet)
    if type(packet) ~= "table" or packet.version ~= 1 or type(packet.groups) ~= "table"
        or type(packet.assignments) ~= "table" then Fail("Unsupported or incomplete group export.") end
    for key in pairs(packet) do
        if key ~= "version" and key ~= "groups" and key ~= "assignments" and key ~= "layout" then Fail("Unknown export field.") end
    end
    if packet.layout ~= nil and packet.layout ~= true then Fail("Invalid export layout.") end
    local value = { groups = {}, overrides = UI.Clone(packet.assignments),
        config = { order = {}, parents = {}, rules = {}, folders = {}, layout = {}, hidden = {} } }
    local count, included = 0, {}
    for key in pairs(packet.groups) do
        if type(key) ~= "number" or key ~= math.floor(key) or key < 1
            or key > Groups.MAX_GROUPS + #Groups.BUILTINS then Fail("Invalid export group list.") end
        count = count + 1
    end
    if count ~= #packet.groups then Fail("Invalid export group list.") end
    for _, group in ipairs(packet.groups) do
        if type(group) ~= "table" or type(group.name) ~= "string" or included[group.name] then Fail("Invalid or duplicate exported group.") end
        for key in pairs(group) do
            if key ~= "name" and key ~= "parent" and key ~= "rules" and key ~= "folder" and key ~= "hidden" then Fail("Unknown exported group field.") end
        end
        if group.folder ~= nil and type(group.folder) ~= "boolean" then Fail("Invalid exported parent folder.") end
        if group.hidden ~= nil and type(group.hidden) ~= "boolean" then Fail("Invalid exported category visibility.") end
        if group.parent ~= nil and group.parent ~= false and type(group.parent) ~= "string" then Fail("Invalid exported parent.") end
        included[group.name] = true
        if Groups.IsBuiltin(group.name) then
            if group.rules or group.folder ~= nil then Fail("Built-in rules and folder types cannot be redefined.") end
            if (group.parent ~= nil or group.hidden ~= nil) and not packet.layout then Fail("Built-in placement and visibility require a layout export.") end
        else
            value.groups[group.name] = true
            value.config.order[#value.config.order + 1] = group.name
            value.config.rules[group.name] = group.rules
            value.config.folders[group.name] = group.folder
        end
        if included.Unresolved and included["Other (automatic)"] then
            Fail("An export cannot include both the old and new catch-all categories.")
        end
        value.config.parents[group.name] = group.parent
        if group.hidden then value.config.hidden[group.name] = true end
        if packet.layout then value.config.layout[#value.config.layout + 1] = group.name end
    end
    for _, group in ipairs(packet.groups) do
        if group.parent and not included[group.parent] then Fail("A parent references a group outside the export.") end
    end
    for _, name in pairs(packet.assignments) do if not included[name] then Fail("An assignment references a group outside the export.") end end
    Groups.Read({ itemCustomGroups = value.groups, itemCategoryOverrides = value.overrides, itemGroupConfig = value.config })
    return UI.Clone(packet)
end

function Groups.Export(name, mode)
    if mode ~= "single" and mode ~= "branch" and mode ~= "all" then Fail("Choose an export scope.") end
    local value, included = Groups.Read(), {}
    if mode == "all" then
        for group in pairs(value.groups) do included[group] = true end
        for _, group in ipairs(Groups.BUILTINS) do included[group] = true end
    else
        if not value.groups[name] and not Groups.IsBuiltin(name) then Fail("Select a group to export.") end
        included[name] = true
        if mode == "branch" then
            for _, group in ipairs(Groups.LayoutTree(value)) do
                local parent = group.parent
                while parent do
                    if parent == name then included[group.name] = true; break end
                    parent = value.parents[parent]
                end
            end
        end
    end
    local packet = { version = 1, layout = true, groups = {}, assignments = {} }
    for _, group in ipairs(Groups.LayoutTree(value)) do
        if included[group.name] then
            local parent = value.parents[group.name]
            packet.groups[#packet.groups + 1] = { name = group.name,
                parent = included[parent] and parent or false, rules = UI.Clone(value.config.rules[group.name]),
                folder = value.config.folders[group.name], hidden = value.config.hidden[group.name] == true }
        end
    end
    for id, group in pairs(value.overrides) do if included[group] then packet.assignments[id] = group end end
    local code = PREFIX .. Codec.Encode(CheckPacket(packet))
    if #code > Groups.MAX_CODE then Fail("The group export is too large.") end
    return code
end

function Groups.DecodeImport(code)
    if type(code) ~= "string" then Fail("Paste a complete group export code.") end
    code = code:match("^%s*(.-)%s*$")
    if #code > Groups.MAX_CODE or code:sub(1, #PREFIX) ~= PREFIX then Fail("Paste a supported ASHG1 group export.") end
    return CheckPacket(Codec.Decode(code:sub(#PREFIX + 1)))
end

-- Decisions are held separately from live settings. Revalidate against the
-- current profile at confirmation, so cancellation and failed imports do not mutate it.
function Groups.PlanImport(packet, decisions)
    packet, decisions = CheckPacket(packet), decisions or { groups = {}, items = {} }
    local value, mapping, conflicts, applyConfig = Groups.Read(), {}, {}, {}
    for _, group in ipairs(packet.groups) do
        local decision = decisions.groups[group.name]
        local existing
        for name in pairs(value.groups) do if name:lower() == group.name:lower() then existing = name end end
        if group.name == "Unresolved" then
            mapping[group.name] = "Other (automatic)"
            if packet.layout then applyConfig[group.name] = true end
        elseif Groups.IsRetired(group.name) then
            mapping[group.name] = "Miscellaneous"
        elseif Groups.IsBuiltin(group.name) then
            mapping[group.name] = group.name
            if packet.layout then applyConfig[group.name] = true end
        elseif existing and not decision then
            conflicts[#conflicts + 1] = { kind = "group", name = group.name, existing = existing }
            mapping[group.name] = existing
        else
            local action = decision and decision.action or "replace"
            if action ~= "keep" and action ~= "replace" and action ~= "rename" then Fail("Invalid group conflict choice.") end
            if action == "keep" then
                if not existing then Fail("A kept group no longer exists; review the import again.") end
                mapping[group.name] = existing
            else
                local target = action == "rename" and decision.name or existing or group.name
                local problem = Groups.CheckName(target, action == "replace" and existing or nil, value)
                if problem then Fail(problem) end
                if action == "rename" then
                    for _, incoming in ipairs(packet.groups) do
                        if incoming.name ~= group.name and incoming.name:lower() == target:lower() then
                            Fail("Choose a rename different from every other imported group.")
                        end
                    end
                end
                mapping[group.name] = target
                applyConfig[group.name] = true
                if not value.groups[target] then
                    value.groups[target] = true
                    value.config.order[#value.config.order + 1] = target
                end
            end
        end
    end
    for _, group in ipairs(packet.groups) do
        if applyConfig[group.name] then
            local target = mapping[group.name]
            value.config.parents[target] = group.parent and not Groups.IsRetired(group.parent)
                and mapping[group.parent] or false
            if group.hidden ~= nil then value.config.hidden[target] = group.hidden and true or nil end
            if not Groups.IsBuiltin(group.name) then
                value.config.rules[target] = UI.Clone(group.rules)
                value.config.folders[target] = group.folder
            end
        end
    end
    if packet.layout then
        local moved, layout = {}, {}
        for source in pairs(applyConfig) do moved[mapping[source]] = true end
        for _, name in ipairs(value.layout) do if not moved[name] then layout[#layout + 1] = name end end
        for _, group in ipairs(packet.groups) do
            if applyConfig[group.name] then layout[#layout + 1] = mapping[group.name] end
        end
        value.config.layout = layout
    end
    for id, source in pairs(packet.assignments) do
        local target, existing = mapping[source], value.overrides[id]
        local decision = decisions.items[id]
        if existing and existing ~= target and not decision then
            conflicts[#conflicts + 1] = { kind = "item", id = id, existing = existing, incoming = target }
        elseif decision == "keep" then
            if not existing then Fail("A kept assignment no longer exists; review the import again.") end
        elseif decision == nil or decision == "replace" then value.overrides[id] = target
        else Fail("Invalid item conflict choice.") end
    end
    table.sort(conflicts, function(a, b)
        if a.kind ~= b.kind then return a.kind == "group" end
        return tostring(a.name or a.id) < tostring(b.name or b.id)
    end)
    -- An unresolved parent conflict can temporarily produce a cycle. Let the
    -- user finish choosing Keep/Replace before validating the combined tree.
    if #conflicts == 0 then
        Groups.Read({ itemCustomGroups = value.groups, itemCategoryOverrides = value.overrides, itemGroupConfig = value.config })
    end
    return value, conflicts
end

function Groups.ApplyImport(packet, decisions)
    local value, conflicts = Groups.PlanImport(packet, decisions)
    if #conflicts > 0 then Fail("Resolve every import conflict before applying.") end
    Groups.Commit(value)
end
