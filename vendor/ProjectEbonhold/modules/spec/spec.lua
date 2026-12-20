local L, T = ProjectEbonhold.L, ProjectEbonhold.T
local addonName, addon = ...






local specDropdown = nil
local resetButton = nil
local selectedSpecIndex = nil


SpecCustomNames = SpecCustomNames or {}

-- Other windows showing the specs (the talent frame's spec tabs) register here
-- and are told when the selected spec or a spec name changes.
local listeners = {}

local function NotifyListeners()
    for _, fn in ipairs(listeners) do
        fn(selectedSpecIndex)
    end
end


local function GetSpecName(specIndex)
    if SpecCustomNames[specIndex] and SpecCustomNames[specIndex] ~= "" then
        return SpecCustomNames[specIndex]
    end
    local defaultNames = { "Primary", "Secondary", L["Third"], L["Fourth"], L["Fifth"] }
    return T("{specIndex} Specialization", { specIndex = defaultNames[specIndex] })
end


local function EditSpecName(specIndex)
    local defaultNames = { "Primary", "Secondary", L["Third"], L["Fourth"], L["Fifth"] }
    local currentName = SpecCustomNames[specIndex] or ""

    StaticPopupDialogs["EDIT_SPEC_NAME"] = {
        text = T("Edit name for {specIndex} Specialization:", { specIndex = defaultNames[specIndex] }),
        button1 = SAVE,
        button2 = CANCEL,
        hasEditBox = true,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        OnShow = function(self)
            self.editBox:SetText(currentName)
            self.editBox:SetFocus()
        end,
        OnAccept = function(self)
            local newName = self.editBox:GetText()
            if newName and newName ~= "" then
                SpecCustomNames[specIndex] = newName
                print(T("|cff00FF00Spec name updated to: {newName}|r", { newName = newName }))
            else
                SpecCustomNames[specIndex] = nil
            end

            
            if specDropdown and selectedSpecIndex == specIndex then
                specDropdown:Refresh()
            end
            NotifyListeners()
        end,
        EditBoxOnEnterPressed = function(self)
            local newName = self:GetText()
            if newName and newName ~= "" then
                SpecCustomNames[specIndex] = newName
                print(T("|cff00FF00Spec name updated to: {newName}|r", { newName = newName }))
            else
                SpecCustomNames[specIndex] = nil
            end

            if specDropdown and selectedSpecIndex == specIndex then
                specDropdown:Refresh()
            end
            NotifyListeners()
            self:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(self)
            self:GetParent():Hide()
        end,
        preferredIndex = 3
    }
    StaticPopup_Show("EDIT_SPEC_NAME")
end

-- The rename cog the old list hung on each row (Interface\WorldMap\GEAR_64GREY)
-- is now the icon of a "Rename" row under the specs, whose submenu lists the
-- five specs: renaming stays one hover + one click away, without borrowing
-- another menu's row buttons.
local GEAR_TEXTURE = [[Interface\WorldMap\GEAR_64GREY]]

-- Asks the server to switch to this spec. Shared by the dropdown on the stock
-- talent frame and the spec tabs of the three-tree talent frame.
local function SelectSpec(specIndex)
    if not specIndex or specIndex == selectedSpecIndex then return end
    if not (ProjectEbonhold and ProjectEbonhold.SpecService and ProjectEbonhold.SpecService.ApplySpec) then return end
    selectedSpecIndex = specIndex
    ProjectEbonhold.SpecService.ApplySpec(specIndex)
    if specDropdown then
        specDropdown:Refresh()
    end
    print(T("|cff00FF00Switching to {specIndex}...|r", { specIndex = GetSpecName(specIndex) }))
    NotifyListeners()
end

local function SpecItems()
    local items = {}
    for i = 1, 5 do
        items[i] = { value = i, text = GetSpecName(i) }
    end
    return items
end

local function SpecMenuEntries()
    local entries = {}
    for i = 1, 5 do
        entries[#entries + 1] = {
            text = GetSpecName(i),
            checked = function() return selectedSpecIndex == i end,
            func = function()
                SelectSpec(i)
            end,
        }
    end
    entries[#entries + 1] = { isDivider = true }
    entries[#entries + 1] = {
        text = L["Rename"],
        icon = GEAR_TEXTURE,
        tooltip = function(tip)
            tip:AddLine(L["Rename"], 1, 1, 1)
            tip:AddLine(L["Give this specialization your own name."], 0.8, 0.8, 0.8, true)
        end,
        menu = function()
            local names = {}
            for i = 1, 5 do
                names[i] = {
                    text = GetSpecName(i),
                    func = function()
                        EditSpecName(i)
                    end,
                }
            end
            return names
        end,
    }
    return entries
end

local function CreateSpecDropdown()
    if specDropdown then return specDropdown end

    -- DragonUI drop-down: the box shows the selected spec's name (get), the list
    -- is SpecMenuEntries.
    local dropdown = utils.Dropdown(PlayerTalentFrame, {
        width = 180,
        builder = SpecItems,
        get = function() return selectedSpecIndex end,
        set = SelectSpec,
        placeholder = L["Select Specialization"],
        menu = SpecMenuEntries,
    })
    dropdown:SetPoint("TOP", PlayerTalentFrame, "TOP", -38, -42)

    specDropdown = dropdown
    return dropdown
end

-- Confirmation popup, then the server resets the selected spec's talents.
local function ConfirmResetTalents()
    
    if not selectedSpecIndex then
        print(L["|cffFF0000Please select a specialization first|r"])
        return
    end
    local selectedSpec = GetSpecName(selectedSpecIndex)
    StaticPopupDialogs["RESET_TALENTS_CONFIRM"] = {
        text = T("Are you sure you want to reset all your talents?\n\n|cffFFD700Current Spec: {selectedSpec}|r", { selectedSpec = selectedSpec }),
        button1 = YES,
        button2 = NO,
        OnAccept = function()
            if ProjectEbonhold and ProjectEbonhold.SpecService and ProjectEbonhold.SpecService.ResetTalents then
                ProjectEbonhold.SpecService.ResetTalents(selectedSpecIndex)
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3
    }
    StaticPopup_Show("RESET_TALENTS_CONFIRM")
end

local function CreateResetButton()
    if resetButton then return resetButton end

    -- The shell's own button art (utils.CreateSimpleCustomButton: the red
    -- 9-sliced button the Prestige, Extraction and Objectives panels use)
    -- rather than the stock UIPanelButtonTemplate, which read as a leftover
    -- next to everything else the addon draws.
    -- Sized to the spec dropdown next to it, which is the only thing it sits
    -- beside; the art reads big at any size, so the label drops a point to keep
    -- its margins inside 100px.
    local button = utils.CreateSimpleCustomButton(PlayerTalentFrame, L["Reset Talents"], nil, 100, 32)
    -- Sits a few pixels below the dropdown line rather than centred on it,
    -- which is what keeps it clear of the frame header above.
    button:SetPoint("TOPRIGHT", PlayerTalentFrame, "TOPRIGHT", -40, -40)
    if button.text then
        local font, size, flags = button.text:GetFont()
        button.text:SetFont(font, (size or 12) - 1, flags)
    end

    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Reset Talents"], 1, 1, 1)
        GameTooltip:AddLine(L["Resets all talent points for the selected specialization."], 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["|cffFFD700This will refund all spent talent points, allowing you to redistribute them.|r"], 1,
            1, 0, true)
        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
    end)

    button:SetScript("OnClick", ConfirmResetTalents)

    resetButton = button
    return button
end


-- The stock window only shows pet talents now (the player's talents have their own
-- window, talent_frame.lua): the spec drop-down and this Reset button act on the
-- player's tree, so they stay hidden over the pet tree (bug #4910: Reset there wiped
-- the main talents and left the pet's untouched).
local function UpdateStockWidgets()
    local show = PlayerTalentFrame and not PlayerTalentFrame.pet
    for _, w in ipairs({ specDropdown, resetButton }) do
        if w then
            if show then w:Show() else w:Hide() end
        end
    end
end

-- PlayerTalentFrame_Open refreshes once before it sets .pet: look again next frame.
local stockWidgetsDefer = CreateFrame("Frame")
stockWidgetsDefer:Hide()
stockWidgetsDefer:SetScript("OnUpdate", function(self)
    self:Hide()
    UpdateStockWidgets()
end)

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("ADDON_LOADED")
initFrame:SetScript("OnEvent", function(self, event, loadedAddon)
    if loadedAddon == "Blizzard_TalentUI" or PlayerTalentFrame then
        if PlayerTalentFrame then
            PlayerTalentFrame:HookScript("OnShow", function()
                CreateSpecDropdown()
                CreateResetButton()

                if selectedSpecIndex and specDropdown then
                    specDropdown:Refresh()
                end
                UpdateStockWidgets()
                stockWidgetsDefer:Show()
            end)
            if PlayerTalentFrame_Refresh then
                hooksecurefunc("PlayerTalentFrame_Refresh", UpdateStockWidgets)
            end
            self:UnregisterEvent("ADDON_LOADED")
        end
    end
end)


local function UpdateSelectedSpec(specIndex)
    if not specIndex or specIndex < 1 or specIndex > 5 then
        print(L["|cffFF0000Invalid spec index received from server|r"])
        return
    end

    selectedSpecIndex = specIndex

    
    if specDropdown then
        specDropdown:Refresh()
        
    end
    NotifyListeners()
end


ProjectEbonhold = ProjectEbonhold or {}
ProjectEbonhold.Spec = ProjectEbonhold.Spec or {}
ProjectEbonhold.Spec.UpdateSelectedSpec = UpdateSelectedSpec
ProjectEbonhold.Spec.MAX_SPECS = 5
ProjectEbonhold.Spec.GetSpecName = GetSpecName
ProjectEbonhold.Spec.EditSpecName = EditSpecName
ProjectEbonhold.Spec.SelectSpec = SelectSpec
ProjectEbonhold.Spec.ConfirmResetTalents = ConfirmResetTalents
ProjectEbonhold.Spec.GetSelectedSpec = function() return selectedSpecIndex end
-- fn(selectedSpecIndex) runs whenever the selected spec or a spec name changes.
ProjectEbonhold.Spec.AddListener = function(fn) table.insert(listeners, fn) end
