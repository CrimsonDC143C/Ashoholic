--[[
  Saved quest lists for the Activities tab.

  A list is a named set of Call Board contracts, for example "Daily route".
  Lists are shared by all characters (like favorites) and kept only in the
  local UI settings, never in profiles or character sync. Every entry keeps the
  contract's title, so it can still be named when the selected character's
  board does not offer it.

  This file manages the lists and the small "add to list" menu; Activities.lua
  draws the Lists tab.
]]
local addonName = ...
local addon = _G[addonName]
local UI = addon.UI
local Text = addon.Locale.Text

local Lists = {}
UI.ContractLists = Lists

Lists.MAX_LISTS, Lists.MAX_QUESTS, Lists.MAX_NAME = 12, 100, 32
local MENU_WIDTH, ROW_HEIGHT = 220, 24

local function Save(onChange)
    UI.SaveSettings()
    if onChange then onChange() end
end

function Lists.All()
    return UI.state.contractLists
end

-- The list shown on the Lists tab, and its position (nil when there are none).
function Lists.Selected()
    local lists = UI.state.contractLists
    local index = lists[UI.state.selectedContractList] and UI.state.selectedContractList or 1
    if lists[index] then return lists[index], index end
end

function Lists.IndexOf(list, questId)
    for index, quest in ipairs(list.quests) do
        if quest.id == questId then return index end
    end
end

function Lists.InAny(questId)
    for _, list in ipairs(UI.state.contractLists) do
        if Lists.IndexOf(list, questId) then return true end
    end
    return false
end

-- Add the contract to the list, or remove it when it is already there.
function Lists.Toggle(list, questId, title)
    local index = Lists.IndexOf(list, questId)
    if index then
        table.remove(list.quests, index)
    elseif #list.quests < Lists.MAX_QUESTS then
        list.quests[#list.quests + 1] = { id = questId, title = title }
    end
end

local function Trim(name)
    return (name:match("^%s*(.-)%s*$"))
end

-- The error text for a list name, or nil when it can be used. `list` is the
-- list being renamed, which may keep its own name.
function Lists.CheckName(name, list)
    name = Trim(name)
    if name == "" or #name > Lists.MAX_NAME or name:find("[%c|]") then
        return Text("listNameInvalid")
    end
    for _, other in ipairs(UI.state.contractLists) do
        if other ~= list and other.name == name then return Text("listNameExists") end
    end
end

-- Ask for a name, create the list and select it.
function Lists.NewDialog(onCreated)
    if #UI.state.contractLists >= Lists.MAX_LISTS then
        UI.Dialog(Text("newList"), Text("tooManyLists", { count = Lists.MAX_LISTS }))
        return
    end
    UI.Dialog(Text("newList"), Text("listNamePrompt"), {
        box = "", singleLine = true, primary = Text("createList"),
        validate = function(name) return Lists.CheckName(name) end,
        onAccept = function(name)
            local lists = UI.state.contractLists
            local list = { name = Trim(name), quests = {} }
            lists[#lists + 1] = list
            UI.state.selectedContractList = #lists
            -- onCreated may fill the list and redraw, so save after it.
            if onCreated then onCreated(list) end
            UI.SaveSettings()
        end,
    })
end

function Lists.RenameDialog(list, onChange)
    UI.Dialog(Text("renameList"), Text("listNamePrompt"), {
        box = list.name, singleLine = true, primary = Text("rename"),
        validate = function(name) return Lists.CheckName(name, list) end,
        onAccept = function(name)
            list.name = Trim(name)
            Save(onChange)
        end,
    })
end

function Lists.DeleteDialog(index, onChange)
    local list = UI.state.contractLists[index]
    UI.Dialog(Text("deleteList"), Text("deleteListPrompt", { name = list.name }), {
        primary = Text("deleteList"),
        onAccept = function()
            table.remove(UI.state.contractLists, index)
            UI.state.selectedContractList = math.max(1, index - 1)
            Save(onChange)
        end,
    })
end

-------------------------------------------------------------------------------
-- The "add to list" menu
-------------------------------------------------------------------------------

local menu

function Lists.CloseMenu()
    if menu then menu:Hide() end
end

local function BuildMenu(parent)
    menu = CreateFrame("Frame", "AshoholicContractListMenu", parent)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetToplevel(true)
    menu:EnableMouse(true)
    menu:SetClampedToScreen(true)
    menu:SetWidth(MENU_WIDTH)
    menu.rows = {}
    menu.title = UI.Label(menu, "", 10, 8, MENU_WIDTH - 20, 10, UI.MUTED)
    menu.newList = UI.Button(menu, Text("newListFor"), 6, 0, MENU_WIDTH - 12, ROW_HEIGHT - 2, function()
        local questId, title, onChange = menu.questId, menu.questTitle, menu.onChange
        menu:Hide()
        Lists.NewDialog(function(list)
            Lists.Toggle(list, questId, title)
            if onChange then onChange() end
        end)
    end)
    -- A click anywhere else closes the menu. It opens on a mouse release, so
    -- the button held at that moment must not count.
    local wasDown
    menu:SetScript("OnShow", function() wasDown = true end)
    menu:SetScript("OnUpdate", function(self)
        local down = IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")
        -- The + button that opened the menu closes it through OpenMenu.
        if down and not wasDown and not MouseIsOver(self) and not MouseIsOver(self.anchor) then
            self:Hide()
        end
        wasDown = down
    end)
    menu:Hide()
end

local function FillMenu()
    local lists = UI.state.contractLists
    for index, list in ipairs(lists) do
        local row = menu.rows[index]
        if not row then
            row = UI.Button(menu, "", 6, 0, MENU_WIDTH - 12, ROW_HEIGHT - 2, function(self)
                Lists.Toggle(UI.state.contractLists[self.index], menu.questId, menu.questTitle)
                FillMenu()
                Save(menu.onChange)
            end)
            UI.AddCheckbox(row)
            menu.rows[index] = row
        end
        row.index = index
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 6, -(24 + (index - 1) * ROW_HEIGHT))
        row.text:SetText(list.name .. " (" .. #list.quests .. ")")
        UI.SetCheckbox(row, Lists.IndexOf(list, menu.questId) ~= nil)
        row:Show()
    end
    for index = #lists + 1, #menu.rows do menu.rows[index]:Hide() end
    menu.newList:ClearAllPoints()
    menu.newList:SetPoint("TOPLEFT", 6, -(28 + #lists * ROW_HEIGHT))
    menu:SetHeight(28 + #lists * ROW_HEIGHT + ROW_HEIGHT + 4)
end

-- Open the menu under `anchor`. onChange redraws the page after a change.
function Lists.OpenMenu(anchor, parent, questId, title, onChange)
    if not menu then BuildMenu(parent) end
    if menu:IsShown() and menu.questId == questId then
        menu:Hide()
        return
    end
    menu.questId, menu.questTitle, menu.onChange = questId, title, onChange
    menu.anchor = anchor
    menu.title:SetText(Text("addToList"))
    menu:SetBackdrop(UI.Backdrop(1))
    UI.PaintPopup(menu)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    FillMenu()
    menu:Show()
    menu:Raise()
end
