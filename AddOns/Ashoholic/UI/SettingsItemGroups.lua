-- Item Groups settings: category placement, manual item icons and
-- explicit import review. All edits go through the shared local group API.
local addonName = ...
local addon = _G[addonName]
local UI, Data = addon.UI, addon.Data
local Settings, Groups = UI.Settings, UI.ItemGroups
local GOLD, MUTED = UI.GOLD, UI.MUTED
local qualityNames = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Artifact", "Heirloom" }
local locationNames = { bags = "Bags", keyring = "Keyring", personalBank = "Personal Bank",
    extendedBank = "Extended Bank", warbandItems = "Warband Bank", gear = "Equipment" }

local function Button(parent, text, x, y, width, action)
    local button = UI.Button(parent, text, x, y, width, 26, action)
    button.text:ClearAllPoints()
    button.text:SetPoint("LEFT", 9, 0)
    button.text:SetJustifyV("MIDDLE")
    return button
end
local function Position(widget, x, y, width)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", x, -y)
    if width then widget:SetWidth(width) end
end
local function SingleLine(label)
    UI.NoWrap(label)
    label:SetHeight(20)
end
local function Attempt(action, feedback)
    local ok, problem = pcall(action)
    if not ok then
        local text = Settings.CleanError(problem)
        Settings.Say(text)
        if feedback then feedback:SetText(text) end
        return false
    end
    Settings.Say("")
    return true
end
local function Input(parent, name, x, y, width, limit)
    local input = UI.EditBox(parent, name, x, y, width, 24)
    input:SetMaxLetters(limit)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return input
end

local function VisibilityIcon(button)
    button.eyeParts = {}
    local function Line(parent, x, y, width, height)
        local texture = parent:CreateTexture(nil, "OVERLAY")
        texture:SetTexture(UI.WHITE)
        texture:SetPoint("CENTER", button, "CENTER", x, y)
        texture:SetSize(width, height)
        UI.themeTextures[texture] = GOLD
        button.eyeParts[#button.eyeParts + 1] = texture
    end
    Line(button, 0, 3, 6, 2); Line(button, 0, -3, 6, 2)
    for _, side in ipairs({ -1, 1 }) do
        Line(button, side * 4, 2, 2, 2); Line(button, side * 4, -2, 2, 2)
        Line(button, side * 6, 0, 2, 2)
    end
    Line(button, 0, 0, 3, 3)
    button.slash = CreateFrame("Frame", nil, button)
    button.slash:SetAllPoints(button)
    button.slash:SetFrameLevel(button:GetFrameLevel() + 1)
    button.slash:EnableMouse(false)
    for index = 0, 8 do Line(button.slash, -8 + index * 2, 4 - index, 2, 2) end
    button.slash:Hide()
end

local function Parts(text)
    if Settings.Trim(text) == "" then return nil end
    local result = {}
    for part in (text .. ","):gmatch("(.-),") do
        part = Settings.Trim(part)
        if part == "" then error("Remove empty values between commas.", 0) end
        result[#result + 1] = part
    end
    return result
end

-- Inputs describe alternatives with commas, while separate fields are ANDed.
-- Class/Subclass pairs keep subclasses attached to their actual parent class.
function Groups.RuleFromInputs(fields, enabled)
    local rule = { enabled = enabled, names = Parts(fields.names) }
    local classes = Parts(fields.classes)
    if classes then
        rule.classes = {}
        for _, text in ipairs(classes) do
            local name, subclass = text:match("^([^/]+)/(.+)$")
            rule.classes[#rule.classes + 1] = { name = Settings.Trim(name or text),
                subclasses = subclass and { Settings.Trim(subclass) } or nil }
        end
    end
    local qualities = Parts(fields.qualities)
    if qualities then
        rule.qualities = {}
        for _, text in ipairs(qualities) do
            local quality = tonumber(text)
            for number, name in pairs(qualityNames) do if name:lower() == text:lower() then quality = number end end
            if quality == nil then error("Use quality names such as Rare, Epic, or numbers 0-7.", 0) end
            rule.qualities[#rule.qualities + 1] = quality
        end
    end
    for _, field in ipairs({ "minLevel", "maxLevel" }) do
        if Settings.Trim(fields[field]) ~= "" then
            rule[field] = tonumber(fields[field])
            if rule[field] == nil then error("Item levels must be numbers.", 0) end
        end
    end
    local ids = Parts(fields.ids)
    if ids then
        rule.ids = {}
        for _, text in ipairs(ids) do
            local id = Groups.ItemId(text)
            if not id then error("Use valid item IDs or item links.", 0) end
            rule.ids[#rule.ids + 1] = id
        end
    end
    return Groups.ValidateRule(rule)
end

local rulePopup
local function EditRule(group, index, rule)
    if not rulePopup then
        rulePopup = UI.Popup("AshoholicItemRuleEditor", 620, 484)
        local frame = rulePopup
        frame.title = UI.Label(frame, "", 18, 16, 580, 15, GOLD)
        UI.Label(frame, "All filled criteria must match. Commas mean alternative values within a field.",
            18, 46, 580, 11, MUTED)
        frame.fields, frame.fieldLabels = {}, {}
        local definitions = {
            { "names", "Name contains", "Example: eternal, crystallized" },
            { "classes", "Class / subclass", "Example: Armor/Cloth, Armor/Leather, Trade Goods" },
            { "qualities", "Quality", "Example: Rare, Epic (or numbers 0-7)" },
            { "minLevel", "Minimum item level", "Leave blank for no minimum." },
            { "maxLevel", "Maximum item level", "Leave blank for no maximum." },
            { "ids", "Item IDs or links", "Example: 37700, 35623. This criterion also requires the other fields." },
        }
        local tabOrder = {}
        for index, definition in ipairs(definitions) do
            UI.Label(frame, definition[2], 18, 80 + (index - 1) * 54, 170, 11, GOLD)
            local input = Input(frame, nil, 196, 76 + (index - 1) * 54, 394, 16000)
            frame.fields[definition[1]] = input
            UI.Tip(input, definition[2], definition[3])
            UI.Label(frame, definition[3], 196, 102 + (index - 1) * 54, 394, 10, MUTED)
            tabOrder[#tabOrder + 1] = input
        end
        UI.SetTabOrder(tabOrder)
        frame.save = Button(frame, "Save rule", 18, 432, 200, function()
            Attempt(function()
                local fields = {}
                for key, input in pairs(frame.fields) do fields[key] = input:GetText() end
                Groups.SetRule(frame.group, frame.index, Groups.RuleFromInputs(fields, frame.enabled))
                frame:Hide()
            end, frame.problem)
        end)
        frame.problem = UI.Label(frame, "", 18, 402, 580, 11, GOLD)
        frame.problem:SetHeight(28)
        frame.cancel = Button(frame, "Cancel", 402, 432, 200, function() frame:Hide() end)
        frame:HookScript("OnHide", function()
            for _, input in pairs(frame.fields) do input:ClearFocus() end
            frame.group = nil
        end)
    end
    local frame = rulePopup
    frame.group, frame.index, frame.enabled = group, index, rule == nil or rule.enabled
    frame.title:SetText("RULE / " .. group)
    frame.problem:SetText("")
    local fields = { names = "", classes = "", qualities = "", minLevel = "", maxLevel = "", ids = "" }
    if rule then
        fields.names = table.concat(rule.names or {}, ", ")
        local classes, qualities, ids = {}, {}, {}
        for _, class in ipairs(rule.classes or {}) do
            if class.subclasses then
                for _, subclass in ipairs(class.subclasses) do classes[#classes + 1] = class.name .. "/" .. subclass end
            else classes[#classes + 1] = class.name end
        end
        for _, quality in ipairs(rule.qualities or {}) do qualities[#qualities + 1] = qualityNames[quality] end
        for _, id in ipairs(rule.ids or {}) do ids[#ids + 1] = tostring(id) end
        fields.classes, fields.qualities, fields.ids = table.concat(classes, ", "), table.concat(qualities, ", "), table.concat(ids, ", ")
        fields.minLevel, fields.maxLevel = tostring(rule.minLevel or ""), tostring(rule.maxLevel or "")
    end
    for key, input in pairs(frame.fields) do input:SetText(fields[key]) end
    frame:SetScale(UI.settingsFrame:GetScale())
    frame:Show()
end

local function RuleSummary(rule)
    local parts = {}
    if rule.names then parts[#parts + 1] = "Name: " .. table.concat(rule.names, ", ") end
    if rule.classes then
        local names = {}
        for _, class in ipairs(rule.classes) do
            names[#names + 1] = class.name .. (class.subclasses and ("/" .. table.concat(class.subclasses, "/")) or "")
        end
        parts[#parts + 1] = table.concat(names, ", ")
    end
    if rule.qualities then
        local names = {}
        for _, quality in ipairs(rule.qualities) do names[#names + 1] = qualityNames[quality] end
        parts[#parts + 1] = table.concat(names, ", ")
    end
    if rule.minLevel or rule.maxLevel then parts[#parts + 1] = "iLvl " .. (rule.minLevel or "*") .. "-" .. (rule.maxLevel or "*") end
    if rule.ids then
        local ids = {}
        for _, id in ipairs(rule.ids) do ids[#ids + 1] = tostring(id) end
        parts[#parts + 1] = "IDs: " .. table.concat(ids, ", ")
    end
    return table.concat(parts, " AND ")
end

local importPopup
local function ReviewImport(packet)
    if not importPopup then
        importPopup = UI.Popup("AshoholicItemGroupImport", 760, 570)
        local frame = importPopup
        frame.title = UI.Label(frame, "REVIEW ITEM GROUP IMPORT", 18, 16, 720, 15, GOLD)
        frame.status = UI.Label(frame, "", 18, 48, 720, 11, MUTED)
        frame.scroll, frame.list = UI.Scroll(frame, "AshoholicItemGroupImportScroll", 18, 88, 716, 380)
        frame.rows = {}
        local function ChangeChoices(action)
            local previous = UI.Clone(frame.decisions)
            if not Attempt(function() action(); frame:Refresh() end, frame.status) then
                frame.decisions = previous
            end
        end
        local function Bulk(action)
            ChangeChoices(function()
                for _, conflict in ipairs(frame.conflicts or {}) do
                    if conflict.kind == "group" then frame.decisions.groups[conflict.name] = { action = action }
                    else frame.decisions.items[conflict.id] = action end
                end
            end)
        end
        frame.keep = Button(frame, "Keep all conflicts", 18, 478, 220, function() Bulk("keep") end)
        frame.replace = Button(frame, "Replace all conflicts", 246, 478, 220, function() Bulk("replace") end)
        frame.apply = Button(frame, "Apply import", 18, 520, 220, function()
            Attempt(function() Groups.ApplyImport(frame.packet, frame.decisions); frame:Hide() end, frame.status)
        end)
        frame.cancel = Button(frame, "Cancel", 514, 520, 220, function() frame:Hide() end)
        function frame:Refresh()
            local _, conflicts = Groups.PlanImport(self.packet, self.decisions)
            -- Retain resolved rows so individual choices remain reversible.
            local known = {}
            for index, conflict in ipairs(self.conflicts) do known[conflict.kind .. tostring(conflict.name or conflict.id)] = index end
            for _, conflict in ipairs(conflicts) do
                local key = conflict.kind .. tostring(conflict.name or conflict.id)
                if known[key] then self.conflicts[known[key]] = conflict
                else self.conflicts[#self.conflicts + 1] = conflict end
            end
            self.status:SetText(#self.packet.groups .. " groups | " .. #conflicts .. " unresolved conflicts. "
                .. "No changes until Apply. Groups are listed first, then item assignments.")
            if #conflicts > 0 then self.apply:Disable() else self.apply:Enable() end
            local entries = {}
            for _, group in ipairs(self.packet.groups) do
                entries[#entries + 1] = { text = (group.parent and ("  " .. Groups.Label(group.parent) .. " / ") or "")
                    .. Groups.Label(group.name) .. (group.folder and " | parent folder" or (" | " .. #(group.rules or {}) .. " rules"))
                    .. (group.hidden and " | hidden in Inventory" or "") }
                for _, rule in ipairs(group.rules or {}) do
                    entries[#entries + 1] = { text = "  " .. (rule.enabled and "[On] " or "[Off] ") .. RuleSummary(rule) }
                end
            end
            local ids = {}
            for id in pairs(self.packet.assignments) do ids[#ids + 1] = id end
            table.sort(ids)
            for _, id in ipairs(ids) do
                entries[#entries + 1] = { text = "Item " .. id .. " -> " .. Groups.Label(self.packet.assignments[id]) }
            end
            for _, conflict in ipairs(self.conflicts) do
                entries[#entries + 1] = { conflict = conflict }
            end
            for index, entry in ipairs(entries) do
                local row = self.rows[index]
                if not row then
                    row = CreateFrame("Frame", nil, self.list)
                    row:SetSize(self.list:GetWidth(), 32)
                    row.text = UI.Label(row, "", 0, 6, 370, 11)
                    SingleLine(row.text)
                    row.choice = Button(row, "", 390, 0, 294, function()
                        local conflict = row.conflict
                        if not conflict then return end
                        if conflict.kind == "item" then
                            local current = self.decisions.items[conflict.id]
                            ChangeChoices(function()
                                self.decisions.items[conflict.id] = current == "keep" and "replace" or "keep"
                            end)
                        else
                            local current = self.decisions.groups[conflict.name]
                            if not current or current.action == "rename" then
                                ChangeChoices(function() self.decisions.groups[conflict.name] = { action = "keep" } end)
                            elseif current.action == "keep" then
                                ChangeChoices(function() self.decisions.groups[conflict.name] = { action = "replace" } end)
                            else
                                UI.Dialog("Rename imported group", "Use a globally unique name.", {
                                    box = conflict.name, singleLine = true, primary = "Rename",
                                    validate = function(name) return Groups.CheckName(name) end,
                                    onAccept = function(name)
                                        ChangeChoices(function() self.decisions.groups[conflict.name] = { action = "rename", name = name } end)
                                    end,
                                })
                            end
                        end
                    end)
                    UI.Tip(row.choice, "Conflict choice",
                        "Click to cycle Keep / Replace. Group conflicts also offer Rename. Bulk buttons affect conflicts only.")
                    self.rows[index] = row
                end
                row.conflict = entry.conflict
                row.scrollTop = (index - 1) * 34
                Position(row, 0, row.scrollTop)
                if entry.conflict then
                    local conflict = entry.conflict
                    local choice = conflict.kind == "group" and self.decisions.groups[conflict.name] or self.decisions.items[conflict.id]
                    local label = type(choice) == "table" and (choice.action == "rename" and ("Rename: " .. choice.name) or choice.action) or choice
                    row.text:SetText(conflict.kind == "group" and ("Group: " .. conflict.name)
                        or ("Item " .. conflict.id .. ": " .. conflict.existing .. " -> " .. conflict.incoming))
                    row.choice.text:SetText(label or (conflict.kind == "group"
                        and "Choose: Keep / Replace / Rename" or "Choose: Keep / Replace"))
                    row.choice:Show()
                else row.text:SetText(entry.text); row.choice:Hide() end
                UI.Tip(row, "Import preview", row.text:GetText())
                row:Show()
            end
            for index = #entries + 1, #self.rows do self.rows[index]:Hide() end
            self.list:SetHeight(math.max(self.scroll:GetHeight(), #entries * 34))
            UI.ClampScroll(self.scroll, self.list:GetHeight(), self.scroll:GetHeight())
            self:Clip()
        end
        function frame:Clip()
            local top = self.scroll:GetVerticalScroll()
            for _, row in ipairs(self.rows) do
                if row:IsShown() then
                    UI.ClipScrollMouse(row, row.scrollTop, 32, top, top + self.scroll:GetHeight())
                    UI.ClipScrollMouse(row.choice, row.scrollTop, 26, top, top + self.scroll:GetHeight())
                end
            end
        end
        frame.scroll:HookScript("OnVerticalScroll", function() frame:Clip() end)
        frame:HookScript("OnHide", function() frame.packet, frame.decisions, frame.conflicts = nil, nil, nil end)
    end
    local frame = importPopup
    frame.packet, frame.decisions = packet, { groups = {}, items = {} }
    local _, conflicts = Groups.PlanImport(packet, frame.decisions)
    frame.conflicts = conflicts
    frame:SetScale(UI.settingsFrame:GetScale())
    frame:Refresh()
    frame:Show()
end

local exportPopup
local function ChooseExport(selected)
    if not exportPopup then
        exportPopup = UI.Popup("AshoholicItemGroupExport", 500, 220)
        local frame = exportPopup
        UI.Label(frame, "EXPORT ITEM GROUPS", 18, 16, 464, 15, GOLD)
        frame.selection = UI.Label(frame, "", 18, 48, 464, 11, MUTED)
        SingleLine(frame.selection)
        frame.choices = {}
        for index, choice in ipairs({ { "Selected group", "single" }, { "Group + subgroups", "branch" }, { "All groups", "all" } }) do
            local mode = choice[2]
            frame.choices[index] = Button(frame, choice[1], 18 + (index - 1) * 156, 86, 152, function()
                Attempt(function()
                    local code = Groups.Export(frame.selected, mode)
                    frame:Hide()
                    UI.Dialog("Export item groups", "Copy the complete code (Ctrl+C). This contains configuration only.", {
                        box = code, largeBox = true,
                    })
                end, frame.problem)
            end)
        end
        frame.problem = UI.Label(frame, "", 18, 126, 464, 11, GOLD)
        frame.problem:SetHeight(28)
        Button(frame, "Cancel", 330, 172, 152, function() frame:Hide() end)
        frame:HookScript("OnHide", function() frame.selected = nil end)
    end
    local frame = exportPopup
    frame.selected = selected
    frame.selection:SetText("Selected: " .. (selected and Groups.Label(selected) or "None") .. " / configuration only")
    frame.problem:SetText("")
    for index = 1, 2 do
        if selected then frame.choices[index]:Enable() else frame.choices[index]:Disable() end
    end
    frame:SetScale(UI.settingsFrame:GetScale())
    frame:Show()
end

local function Build(body)
    body.treeRows, body.ruleRows, body.itemButtons, body.collapsed = {}, {}, {}, {}
    body.treeScroll, body.tree = UI.Scroll(body, "AshoholicItemGroupTree", 0, 36, 250, 360)
    body.editorScroll, body.editor = UI.Scroll(body, "AshoholicItemGroupEditor", 276, 0, 440, 440)
    local placement = UI.Popup("AshoholicItemGroupPlacement", 230, 30)
    placement:SetFrameStrata("TOOLTIP")
    placement:EnableMouse(false)
    placement:EnableKeyboard(true)
    placement:SetScript("OnKeyDown", function(self, key) if key == "ESCAPE" then self:Hide() end end)
    placement.text = UI.Label(placement, "", 8, 4, 214, 11, GOLD)
    SingleLine(placement.text)
    body.placement = placement
    body.indicatorLayer = CreateFrame("Frame", nil, body.tree)
    body.indicatorLayer:SetAllPoints(body.tree)
    body.indicatorLayer:SetFrameLevel(body.tree:GetFrameLevel() + 5)
    body.indicatorLayer:EnableMouse(false)
    body.indicator = body.indicatorLayer:CreateTexture(nil, "OVERLAY")
    body.indicator:SetTexture(UI.WHITE)
    body.indicator:SetVertexColor(unpack(GOLD))
    UI.themeTextures[body.indicator] = GOLD
    body.indicator:SetHeight(4)
    body.indicator:Hide()
    placement:HookScript("OnHide", function()
        body.moving = nil
        body.indicator:Hide()
        if body.endPlacement then body.endPlacement:Hide() end
        body.editor:SetAlpha(1)
        if body.Clip then body:Clip() end
    end)
    local menu = UI.Popup("AshoholicItemGroupMenu", 260, 180)
    menu.scroll, menu.content = UI.Scroll(menu, "AshoholicItemGroupMenuScroll", 6, 6, 246, 168)
    menu.rows = {}
    body.menu = menu
    menu:HookScript("OnHide", function() menu.owner = nil end)
    local menuMouseDown = true
    menu:HookScript("OnShow", function() menuMouseDown = true end)
    menu:SetScript("OnUpdate", function()
        local down = IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")
        if down and not menuMouseDown and not MouseIsOver(menu) and not MouseIsOver(menu.owner) then menu:Hide() end
        menuMouseDown = down
    end)
    local function Choose(owner, choices)
        if menu:IsShown() and menu.owner == owner then menu:Hide(); return end
        menu.owner = owner
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -3)
        menu:SetScale(UI.settingsFrame:GetScale())
        menu:SetHeight(math.min(244, #choices * 28 + 12))
        menu.scroll:SetHeight(menu:GetHeight() - 12)
        for index, choice in ipairs(choices) do
            local row = menu.rows[index]
            if not row then
                row = Button(menu.content, "", 0, 0, menu.content:GetWidth(), function()
                    local action = row.action
                    menu:Hide()
                    action()
                end)
                menu.rows[index] = row
            end
            row.action, row.scrollTop = choice.action, (index - 1) * 28
            Position(row, 0, row.scrollTop)
            row.text:SetText(choice.label)
            UI.Tip(row, choice.label, choice.help)
            row:Show()
        end
        for index = #choices + 1, #menu.rows do menu.rows[index]:Hide() end
        menu.content:SetHeight(math.max(menu.scroll:GetHeight(), #choices * 28))
        menu.scroll:SetVerticalScroll(0)
        for _, row in ipairs(menu.rows) do
            UI.ClipScrollMouse(row, row.scrollTop, 26, 0, menu.scroll:GetHeight())
        end
        menu:Show()
    end
    local function CreateGroup(folder)
        UI.Dialog(folder and "New parent group" or "New item category",
            folder and "A parent folder contains categories, not items or rules." or "Choose a unique category name.", {
            box = "", singleLine = true, primary = "Create", validate = Groups.CheckName,
            onAccept = function(name)
                if Attempt(function() Groups.Create(name, folder) end) then
                    body.selected = name
                    body.Refresh()
                end
            end,
        })
    end
    body.insert = Button(body, "Insert or create", 0, 0, 250, function()
        if body.moving then
            Choose(body.insert, { { label = "Cancel move", action = function() placement:Hide() end } })
            return
        end
        Choose(body.insert, {
            { label = "New category", action = function() CreateGroup(false) end },
            { label = "New parent group", action = function() CreateGroup(true) end },
        })
    end)
    UI.AddDropdownArrow(body.insert)
    body.endPlacement = Button(body.tree, "+ Place at end", 0, 0, 250, function()
        if body.moving and Attempt(function() Groups.Move(body.moving, nil, nil) end) then placement:Hide() end
    end)
    local function Place(row)
        local value, name = Groups.Read(), body.moving
        if name == row.group then placement:Hide(); return end
        local inside = IsShiftKeyDown() and Groups.CanContain(row.group, value)
        if Attempt(function()
            Groups.Move(name, inside and row.group or value.parents[row.group], not inside and row.group or nil)
        end) then placement:Hide() end
    end
    body.title = UI.Label(body.editor, "Name", 0, 0, 400, 11, GOLD)
    body.nameInput = Input(body.editor, "AshoholicGroupName", 4, 26, 270, 64)
    body.rename = Button(body.editor, "Save", 280, 24, 64, function()
        local name = body.nameInput:GetText()
        if Attempt(function() Groups.Rename(body.selected, name) end) then
            body.selected = name; body.Refresh()
        end
    end)
    body.nameInput:SetScript("OnEnterPressed", function() body.rename:GetScript("OnClick")(body.rename) end)
    body.delete = Button(body.editor, "X", 352, 24, 30, function()
        local name = body.selected
        UI.Dialog("Delete item group", "Delete " .. Groups.Label(name)
            .. "? Subgroups move up one level; manual assignments return to automatic grouping.", {
            primary = "Delete", onAccept = function() Attempt(function() Groups.Delete(name) end) end,
        })
    end)
    UI.Tip(body.delete, "Delete category", "Delete this custom category or parent group.")
    body.parentTitle = UI.Label(body.editor, "Parent group", 0, 66, 400, 11, GOLD)
    body.parent = Button(body.editor, "", 0, 90, 400, function()
        local selected, value = body.selected, Groups.Read()
        local choices = { { label = "None", action = function()
            Attempt(function() Groups.Move(selected, nil, nil) end)
        end } }
        for _, group in ipairs(Groups.LayoutTree(value)) do
            local ancestor, descendant = group.name, false
            while ancestor do
                if ancestor == selected then descendant = true; break end
                ancestor = value.parents[ancestor]
            end
            if not descendant and Groups.CanContain(group.name, value) then
                local name = group.name
                choices[#choices + 1] = { label = string.rep("  ", group.depth) .. Groups.Label(name),
                    action = function() Attempt(function() Groups.Move(selected, name, nil) end) end }
            end
        end
        Choose(body.parent, choices)
    end)
    UI.AddDropdownArrow(body.parent)
    body.priority = UI.Label(body.editor, "", 0, 120, 400, 10, MUTED)
    body.rulePanel = UI.Surface(body.editor, 0, 66, 400, 86)
    body.ruleTitle = UI.Label(body.rulePanel, "Search rules", 10, 4, 260, 12, GOLD)
    SingleLine(body.ruleTitle)
    body.builtinRule = UI.Label(body.rulePanel, "", 10, 38, 380, 11)
    body.builtinRule:SetHeight(44)
    body.addRule = Button(body.rulePanel, "+ Rule", 310, 4, 80, function()
        EditRule(body.selected, #(Groups.Read().config.rules[body.selected] or {}) + 1)
    end)
    body.itemsPanel = UI.Surface(body.editor, 0, 234, 400, 180)
    body.itemsTitle = UI.Label(body.editor, "Items", 0, 0, 260, 12, GOLD)
    SingleLine(body.itemsTitle)
    body.clearItems = Button(body.editor, "X", 360, 0, 30, function()
        local name = body.selected
        UI.Dialog("Clear manual items", "Remove all manual assignments from " .. Groups.Label(name) .. "?", {
            primary = "Clear", onAccept = function()
                Attempt(function()
                    local value = Groups.Read()
                    for id, group in pairs(value.overrides) do if group == name then value.overrides[id] = nil end end
                    Groups.Commit(value)
                end)
            end,
        })
    end)
    UI.Tip(body.clearItems, "Clear manual items", "Automatic rules are not changed.")
    body.items = CreateFrame("Button", nil, body.itemsPanel)
    body.items:SetPoint("TOPLEFT", 10, -10)
    body.items:SetSize(380, 100)
    body.items:RegisterForClicks("LeftButtonUp")
    local function AddCursor()
        local kind, id = GetCursorInfo()
        if kind == "item" and Attempt(function() Groups.Assign(id, body.selected) end) then
            ClearCursor()
            body.holdingItem = false
            body.Refresh()
        end
    end
    body.items:SetScript("OnReceiveDrag", AddCursor)
    body.items:SetScript("OnClick", AddCursor)
    body.emptyItems = UI.Label(body.items, "Only manually added items appear here.", 0, 34, 380, 11, MUTED)
    body.emptyItems:SetJustifyH("CENTER")
    body.plus = CreateFrame("Button", nil, body.items)
    body.plus:SetSize(76, 76)
    body.plus:SetScript("OnClick", AddCursor)
    body.plus.text = UI.Label(body.plus, "+", 0, 0, 76, 54, GOLD)
    body.plus.text:ClearAllPoints()
    body.plus.text:SetPoint("CENTER", 0, 0)
    body.plus.text:SetJustifyH("CENTER")
    body.plus.text:SetJustifyV("MIDDLE")
    body.plus.text:SetHeight(76)
    body.plus:SetScript("OnReceiveDrag", AddCursor)
    UI.Tip(body.plus, "Add held item", "Drop or click to assign it. The item returns to its original location.")
    body.plus:Hide()
    body.itemInput = Input(body.editor, "AshoholicGroupItemInput", 4, 426, 286, 1024)
    UI.Tip(body.itemInput, "Item ID or link", "Paste an item ID/link, or drop a real item into Items.")
    local function AddItem()
        if Attempt(function() Groups.Assign(Groups.ItemId(body.itemInput:GetText()), body.selected) end) then
            body.itemInput:SetText("")
        end
    end
    body.addItem = Button(body.editor, "Add item", 306, 424, 94, AddItem)
    body.itemInput:SetScript("OnEnterPressed", AddItem)
    body.itemInput:SetScript("OnReceiveDrag", function(self)
        local kind, id = GetCursorInfo()
        if kind == "item" then self:SetText(tostring(id)) end
    end)
    UI.SetTabOrder({ body.nameInput, body.itemInput })
    body.help = UI.Label(body.editor, "", 0, 466, 400, 10, MUTED)
    body.help:SetHeight(52)
    body.import = Button(body, "Import...", 0, 460, 120, function()
        UI.Dialog("Import item groups", "Paste the complete ASHG1 code. You will review it before applying.", {
            box = "", largeBox = true, primary = "Review",
            validate = function(code)
                local ok, problem = pcall(Groups.DecodeImport, code)
                return not ok and Settings.CleanError(problem) or nil
            end,
            onAccept = function(code) Attempt(function() ReviewImport(Groups.DecodeImport(code)) end) end,
        })
    end)
    body.export = Button(body, "Export...", 128, 460, 120, function() ChooseExport(body.selected) end)
    function body:Clip()
        local top, bottom = self.treeScroll:GetVerticalScroll(), self.treeScroll:GetVerticalScroll() + self.treeScroll:GetHeight()
        for _, row in ipairs(self.treeRows) do
            if row:IsShown() then
                for _, widget in ipairs({ row, row.move, row.fold, row.visibility }) do
                    UI.ClipScrollMouse(widget, row.scrollTop, 28, top, bottom)
                end
            end
        end
        UI.ClipScrollMouse(self.endPlacement, self.endPlacement.scrollTop or 0, 26, top, bottom)
        top, bottom = self.editorScroll:GetVerticalScroll(), self.editorScroll:GetVerticalScroll() + self.editorScroll:GetHeight()
        for _, widget in ipairs({ self.nameInput, self.rename, self.delete, self.parent, self.addRule,
            self.clearItems, self.itemInput, self.addItem }) do
            UI.ClipScrollMouse(widget, widget.scrollTop or 0, 26, top, bottom)
        end
        for _, row in ipairs(self.ruleRows) do
            if row:IsShown() then
                for _, widget in ipairs({ row.choice, row.edit, row.remove }) do
                    UI.ClipScrollMouse(widget, row.scrollTop, 26, top, bottom)
                end
            end
        end
        UI.ClipScrollMouse(self.items, self.items.scrollTop or 0, self.items:GetHeight(), top, bottom)
        for _, button in ipairs(self.itemButtons) do
            if button:IsShown() then UI.ClipScrollMouse(button, button.scrollTop, 32, top, bottom) end
        end
        UI.ClipScrollMouse(self.plus, self.plus.scrollTop or 0, 76, top, bottom)
        if self.moving or UI.state.itemCustomGroups[self.selected] ~= true then self.nameInput:EnableMouse(false) end
        if self.moving then
            for _, widget in ipairs({ self.nameInput, self.rename, self.delete, self.parent, self.addRule,
                self.clearItems, self.itemInput, self.addItem, self.items, self.plus }) do widget:EnableMouse(false) end
            for _, row in ipairs(self.ruleRows) do
                row.choice:EnableMouse(false); row.edit:EnableMouse(false); row.remove:EnableMouse(false)
            end
            for _, button in ipairs(self.itemButtons) do button:EnableMouse(false) end
        end
    end
    body.treeScroll:HookScript("OnVerticalScroll", function() body:Clip(); body.indicator:Hide() end)
    body.editorScroll:HookScript("OnVerticalScroll", function() body:Clip() end)
    menu.scroll:HookScript("OnVerticalScroll", function()
        local top = menu.scroll:GetVerticalScroll()
        for _, row in ipairs(menu.rows) do UI.ClipScrollMouse(row, row.scrollTop, 26, top, top + menu.scroll:GetHeight()) end
    end)
    body.Refresh = function(narrow)
        local value, entries = Groups.Read(), {}
        for _, group in ipairs(Groups.LayoutTree(value)) do
            local ancestor, hidden = group.parent, false
            while ancestor do
                if body.collapsed[ancestor] then hidden = true; break end
                ancestor = value.parents[ancestor]
            end
            if not hidden then entries[#entries + 1] = group end
        end
        local treeWidth = Settings.ScrollWidth(body.treeAvailable, #entries * 30 + 36, body.treeScroll:GetHeight())
        body.treeScroll:SetWidth(treeWidth)
        body.tree:SetWidth(treeWidth)
        local width = body.editorAvailable - (narrow == true and 16 or 0)
        body.editorScroll:SetWidth(width)
        body.editor:SetWidth(width)
        if not body.selected or not (value.groups[body.selected] or Groups.IsBuiltin(body.selected)) then
            body.selected = entries[1].name
        end
        for index, group in ipairs(entries) do
            local row = body.treeRows[index]
            if not row then
                row = Button(body.tree, "", 0, 0, body.tree:GetWidth(), function()
                    if body.moving then Place(row)
                    else
                        body.selected = row.group
                        body.itemInput:SetText(""); body.nameInput:ClearFocus(); body.itemInput:ClearFocus()
                        body.editorScroll:SetVerticalScroll(0)
                        body.Refresh()
                    end
                end)
                row.move = CreateFrame("Button", nil, row)
                row.move:SetPoint("TOPLEFT", 2, -1)
                row.move:SetSize(22, 26)
                row.move:SetScript("OnClick", function()
                    if body.moving == row.group then placement:Hide(); return end
                    body.moving = row.group
                    menu:Hide(); body.nameInput:ClearFocus(); body.itemInput:ClearFocus()
                    placement.text:SetText("Move " .. Groups.Label(row.group))
                    body.endPlacement:Show()
                    placement:Show()
                    body.Refresh()
                end)
                row.move.icon = UI.Label(row.move, "^", 5, 1, 12, 12, GOLD)
                row.move.down = UI.Label(row.move, "v", 5, 11, 12, 12, GOLD)
                UI.Tip(row.move, "Move category", "Click, then click its new position. Shift-click a parent to nest inside. Escape cancels.")
                row.fold = CreateFrame("Button", nil, row)
                row.fold:SetPoint("TOPLEFT", 26, -1)
                row.fold:SetSize(22, 26)
                row.fold:SetScript("OnClick", function()
                    if body.moving then Place(row)
                    else body.collapsed[row.group] = not body.collapsed[row.group] or nil; body.Refresh() end
                end)
                row.fold.folder = row.fold:CreateTexture(nil, "BACKGROUND")
                row.fold.folder:SetTexture(UI.WHITE)
                row.fold.folder:SetPoint("CENTER", 0, -1)
                row.fold.folder:SetSize(14, 10)
                row.fold.folder:SetVertexColor(unpack(GOLD))
                UI.themeTextures[row.fold.folder] = GOLD
                row.fold.tab = row.fold:CreateTexture(nil, "BACKGROUND")
                row.fold.tab:SetTexture(UI.WHITE)
                row.fold.tab:SetPoint("BOTTOMLEFT", row.fold.folder, "TOPLEFT", 0, 0)
                row.fold.tab:SetSize(6, 3)
                row.fold.tab:SetVertexColor(unpack(GOLD))
                UI.themeTextures[row.fold.tab] = GOLD
                UI.TipProvider(row.fold, function()
                    UI.TipTitle(body.collapsed[row.group] and "Expand group" or "Collapse group")
                    UI.TipLine(Groups.Label(row.group))
                end)
                row.visibility = CreateFrame("Button", nil, row)
                row.visibility:SetSize(23, 26)
                row.visibility:SetScript("OnClick", function()
                    Attempt(function() Groups.ToggleHidden(row.group) end)
                end)
                VisibilityIcon(row.visibility)
                UI.TipProvider(row.visibility, function(self)
                    UI.TipTitle(self.hidden and "Show in Inventory" or "Hide from Inventory")
                    UI.TipLine(Groups.Label(row.group))
                    if self.inherited then UI.TipLine("A hidden parent still hides this category.") end
                    UI.TipLine("Categories layout only. Items and assignments stay saved.")
                end)
                row.hiddenText = UI.Label(row, "", 0, 4, 74, 9, MUTED)
                SingleLine(row.hiddenText)
                row.hiddenText:SetJustifyH("RIGHT")
                row:SetScript("OnEnter", function()
                    if not body.moving then return end
                    body.indicator:ClearAllPoints()
                    body.indicator:SetPoint("TOPLEFT", row, "TOPLEFT", 26 + row.depth * 16, 1)
                    body.indicator:SetWidth(math.max(1, row:GetWidth() - 26 - row.depth * 16))
                    body.indicator:Show()
                end)
                row:SetScript("OnLeave", function() body.indicator:Hide() end)
                row:SetScript("OnReceiveDrag", function()
                    local kind, id = GetCursorInfo()
                    if kind == "item" then Attempt(function() Groups.Assign(id, row.group) end) end
                end)
                body.treeRows[index] = row
            end
            row.group, row.depth, row.scrollTop = group.name, group.depth, (index - 1) * 30
            Position(row, 0, row.scrollTop, body.tree:GetWidth())
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", 52 + group.depth * 16, 0)
            local hidden = Groups.IsInventoryHidden(group.name, value)
            local ownHidden = value.config.hidden[group.name] == true
            local statusWidth = ownHidden and 42 or 74
            row.text:SetWidth(math.max(1, row:GetWidth() - 85 - group.depth * 16
                - (hidden and statusWidth + 5 or 0)))
            row.text:SetText(Groups.Label(group.name) .. (value.groups[group.name] and " (*)" or ""))
            UI.Paint(row.text, hidden and MUTED or UI.STYLE.buttonText)
            row.visibility.hidden, row.visibility.inherited = ownHidden, hidden and not ownHidden
            row.visibility:ClearAllPoints()
            row.visibility:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -1)
            if body.moving then row.visibility:Disable() else row.visibility:Enable() end
            UI.SetVisible(row.visibility.slash, ownHidden)
            for _, texture in ipairs(row.visibility.eyeParts) do
                UI.themeTextures[texture] = hidden and MUTED or GOLD
                texture:SetVertexColor(unpack(UI.themeTextures[texture]))
            end
            row.hiddenText:ClearAllPoints()
            row.hiddenText:SetPoint("RIGHT", row.visibility, "LEFT", -5, 0)
            row.hiddenText:SetWidth(statusWidth)
            row.hiddenText:SetText(ownHidden and "Hidden" or "Parent hidden")
            UI.SetVisible(row.hiddenText, hidden)
            Position(row.fold, 26 + group.depth * 16, 1)
            UI.SetVisible(row.fold, Groups.IsFolder(group.name, value)
                or value.children[group.name] ~= nil)
            row.fold.folder:SetAlpha(body.collapsed[group.name] and 0.55 or 1)
            row:SetBackdropBorderColor(unpack(group.name == body.selected and GOLD or UI.BUTTON_BORDER))
            row:Show()
        end
        for index = #entries + 1, #body.treeRows do body.treeRows[index]:Hide() end
        body.endPlacement.scrollTop = #entries * 30 + 4
        Position(body.endPlacement, 0, body.endPlacement.scrollTop, body.tree:GetWidth())
        UI.SetVisible(body.endPlacement, body.moving ~= nil)
        body.tree:SetHeight(math.max(body.treeScroll:GetHeight(), #entries * 30 + 36))
        UI.ClampScroll(body.treeScroll, body.tree:GetHeight(), body.treeScroll:GetHeight())
        local name, custom = body.selected, value.groups[body.selected]
        local manual = Groups.ManualItems(name)
        local folder = Groups.IsFolder(name, value)
        local showItems = not folder or #manual > 0
        body.editor:SetAlpha(body.moving and 0.35 or 1)
        if body.editingName ~= name or not body.nameInput:HasFocus() then body.nameInput:SetText(Groups.Label(name)) end
        body.editingName = name
        body.nameInput:EnableMouse(custom == true); body.nameInput:EnableKeyboard(custom == true)
        UI.SetVisible(body.rename, custom == true); UI.SetVisible(body.delete, custom == true)
        Position(body.nameInput, 4, 26, math.max(60, width - (custom and 118 or 8)))
        Position(body.rename, width - 108, 24); Position(body.delete, width - 36, 24)
        body.nameInput.scrollTop, body.rename.scrollTop, body.delete.scrollTop = 26, 24, 24
        body.title:SetWidth(width); body.parentTitle:SetWidth(width); body.parent:SetWidth(width)
        local parent = value.parents[name]
        body.parent.text:SetText(parent and Groups.Label(parent) or "None")
        local rules, rulesHeight = value.config.rules[name] or {}, 86
        UI.SetVisible(body.rulePanel, not folder)
        UI.SetVisible(body.addRule, custom and not folder)
        UI.SetVisible(body.builtinRule, not custom)
        body.builtinRule:SetText(Groups.DEFAULT_EXPRESSIONS[name] or "")
        body.builtinRule:SetWidth(width - 20)
        if custom then rulesHeight = math.max(74, 38 + #rules * 30) end
        body.rulePanel:SetSize(width, rulesHeight)
        Position(body.addRule, width - 90, 4)
        body.addRule.scrollTop = 70
        if #rules < Groups.MAX_RULES then body.addRule:Enable() else body.addRule:Disable() end
        for index, rule in ipairs(rules) do
            local row = body.ruleRows[index]
            if not row then
                row = CreateFrame("Frame", nil, body.rulePanel)
                row:SetHeight(28)
                row.choice = Button(row, "", 8, 0, 28, function()
                    Attempt(function()
                        local current = Groups.Read().config.rules[body.selected][row.index]
                        current.enabled = not current.enabled
                        Groups.SetRule(body.selected, row.index, current)
                    end)
                end)
                UI.AddCheckbox(row.choice)
                row.text = UI.Label(row, "", 42, 4, 220, 10)
                SingleLine(row.text)
                row.edit = Button(row, "Edit", 300, 0, 50, function()
                    EditRule(body.selected, row.index, Groups.Read().config.rules[body.selected][row.index])
                end)
                row.remove = Button(row, "X", 356, 0, 28, function()
                    Attempt(function() Groups.SetRule(body.selected, row.index, nil) end)
                end)
                body.ruleRows[index] = row
            end
            row.index, row.scrollTop = index, 104 + (index - 1) * 30
            Position(row, 0, 38 + (index - 1) * 30, width)
            Position(row.edit, width - 90, 0); Position(row.remove, width - 34, 0)
            row.text:SetWidth(math.max(1, width - 140))
            row.text:SetText(RuleSummary(rule)); UI.SetCheckbox(row.choice, rule.enabled)
            UI.Tip(row.edit, "Edit rule " .. index, RuleSummary(rule))
            row:Show()
        end
        for index = #rules + 1, #body.ruleRows do body.ruleRows[index]:Hide() end
        local parentY = 80 + rulesHeight
        Position(body.parentTitle, 0, parentY, width)
        Position(body.parent, 0, parentY + 24, width)
        body.parent.scrollTop = parentY + 24
        Position(body.priority, 0, parentY + 60, width)
        body.priority:SetText(custom and "Rule priority: Tree order" or "Fallback priority: Specific categories first")
        UI.SetVisible(body.parentTitle, not folder); UI.SetVisible(body.parent, not folder)
        UI.SetVisible(body.priority, not folder)
        local itemsY = folder and 66 or parentY + 84
        local columns = math.max(1, math.floor((width - 20) / 38))
        local gridHeight = math.max(100, math.ceil((#manual + 1) / columns) * 38)
        Position(body.itemsTitle, 0, itemsY, width - 40)
        Position(body.itemsPanel, 0, itemsY + 24, width)
        body.itemsPanel:SetHeight(gridHeight + 20)
        body.items:SetSize(width - 20, gridHeight)
        body.items.scrollTop = itemsY + 34
        Position(body.clearItems, width - 34, itemsY - 2)
        body.clearItems.scrollTop = itemsY - 2
        UI.SetVisible(body.itemsTitle, showItems)
        UI.SetVisible(body.clearItems, showItems)
        UI.SetVisible(body.itemsPanel, showItems)
        body.emptyItems:SetWidth(width - 20)
        UI.SetVisible(body.emptyItems, #manual == 0 and not body.holdingItem)
        for index, item in ipairs(manual) do
            local button = body.itemButtons[index]
            if not button then
                button = UI.MakeSavedItemButton(body.items, function() if body:IsShown() then body.Refresh() end end)
                local nativeClick = button:GetScript("OnClick")
                button:SetScript("OnClick", function(self, mouse)
                    local kind = GetCursorInfo()
                    if kind == "item" then AddCursor()
                    elseif mouse == "RightButton" and not IsShiftKeyDown() and not IsControlKeyDown() then
                        Attempt(function() Groups.Assign(self.item.itemId, nil) end)
                        GameTooltip:Hide()
                    else nativeClick(self, mouse) end
                end)
                button:SetScript("OnReceiveDrag", AddCursor)
                body.itemButtons[index] = button
            end
            local y = math.floor((index - 1) / columns) * 38
            Position(button, (index - 1) % columns * 38, y)
            button:SetSize(32, 32)
            button.item, button.scrollTop = item, body.items.scrollTop + y
            button.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            button.count:SetText("")
            local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.quality]
            if color then button.qualityBorder:SetBackdropBorderColor(color.r, color.g, color.b, 1)
            else button.qualityBorder:SetBackdropBorderColor(unpack(UI.BUTTON_BORDER)) end
            button:Show()
        end
        for index = #manual + 1, #body.itemButtons do
            body.itemButtons[index].item = nil; body.itemButtons[index]:Hide()
        end
        local plusY = math.max(0, (gridHeight - 76) / 2)
        body.plus:ClearAllPoints()
        body.plus:SetPoint("CENTER", body.items, "CENTER", 0, 0)
        body.plus.scrollTop = body.items.scrollTop + plusY
        UI.SetVisible(body.plus, showItems and body.holdingItem == true and not folder and not body.moving)
        local inputY = itemsY + gridHeight + 62
        Position(body.itemInput, 4, inputY, math.max(60, width - 110))
        Position(body.addItem, width - 94, inputY - 2)
        body.itemInput.scrollTop, body.addItem.scrollTop = inputY, inputY - 2
        UI.SetVisible(body.itemInput, showItems and not folder); UI.SetVisible(body.addItem, showItems and not folder)
        Position(body.help, 0, not showItems and 66 or inputY + 36, width)
        body.help:SetText(folder and "Parent group: organize categories here; items and rules belong to its children."
            or "Drop held items into Items. Right-click an icon to remove its assignment.\n"
            .. "Manual items win over custom rules. Specific built-in categories precede Miscellaneous.")
        local editorHeight = not showItems and 210 or inputY + 94
        if narrow ~= true and editorHeight > body.editorScroll:GetHeight() then
            body.Refresh(true)
            return
        end
        body.editor:SetHeight(math.max(body.editorScroll:GetHeight(), editorHeight))
        UI.ClampScroll(body.editorScroll, body.editor:GetHeight(), body.editorScroll:GetHeight())
        body:Clip()
    end
    local elapsed = 0
    body:SetScript("OnUpdate", function(_, delta)
        if body.moving then
            local x, y = GetCursorPosition()
            placement:ClearAllPoints()
            placement:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
                x / UIParent:GetEffectiveScale() + 12, y / UIParent:GetEffectiveScale() - 12)
        end
        elapsed = elapsed + delta
        if elapsed < 0.1 then return end
        elapsed = 0
        local kind = type(GetCursorInfo) == "function" and GetCursorInfo() or nil
        local holding = kind == "item"
        if holding ~= body.holdingItem then body.holdingItem = holding; body.Refresh() end
    end)
    body:HookScript("OnHide", function()
        placement:Hide(); menu:Hide(); body.plus:Hide(); body.holdingItem = nil
        body.nameInput:ClearFocus(); body.itemInput:ClearFocus()
        if rulePopup then rulePopup:Hide() end
        if importPopup then importPopup:Hide() end
        if exportPopup then exportPopup:Hide() end
    end)
    body.Layout = function(width, height)
        local treeWidth = math.min(280, math.floor(width * 0.36))
        body.treeAvailable = treeWidth
        body.insert:SetWidth(treeWidth)
        body.treeScroll:SetWidth(treeWidth - UI.SCROLLBAR_WIDTH)
        body.treeScroll:SetHeight(math.max(100, height - 78))
        body.tree:SetWidth(body.treeScroll:GetWidth())
        local editorX = treeWidth + 22
        body.editorAvailable = width - editorX
        Position(body.editorScroll, editorX, 0, math.max(220, width - editorX - UI.SCROLLBAR_WIDTH))
        body.editorScroll:SetHeight(math.max(100, height - 8))
        body.editor:SetWidth(body.editorScroll:GetWidth())
        Position(body.import, 0, height - 30, treeWidth / 2 - 4)
        Position(body.export, treeWidth / 2 + 4, height - 30, treeWidth / 2 - 4)
        body.Refresh()
    end
    body.SearchTarget = function()
        return Settings.SearchArea(body, 0, 0, body:GetWidth(), body:GetHeight())
    end
    body.Layout(body:GetWidth(), body:GetHeight())
end

Settings.sections["Item Groups"] = {
    build = Build,
    reset = function()
        UI.state.itemCollapsedCategories = {}
        Groups.Commit({ groups = {}, overrides = {}, config = { order = {}, parents = {}, rules = {} } })
    end,
    search = { "Create item group", "Manual item assignments", "Automatic grouping rules",
        "Nested item groups", "Parent groups", "Hide Inventory categories", "Import item groups", "Export item groups" },
}
Data.OnRosterChanged(function()
    local body = Settings.bodies["Item Groups"]
    if body and body:IsShown() then body:Refresh() end
end)
