-- The minimap button opens the live roster. Its placement and visibility are
-- local preferences saved through Data, not part of an account snapshot.
local addonName = ...
local addon = _G[addonName]
local Data = addon.Data
local MinimapButton = {}
addon.Minimap = MinimapButton

local button
local angle
local selectedIcon

function MinimapButton.SetIcon(path)
    selectedIcon = path
    if button then button.icon:SetTexture(path) end
end

local function Position()
    if not button then return end
    local radians = math.rad(angle)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", 80 * math.cos(radians), 80 * math.sin(radians))
end

function MinimapButton.Refresh()
    if not button then return end
    local settings = Data.GetMinimapSettings()
    angle = settings.angle
    Position()
    if settings.hidden then button:Hide() else button:Show() end
end

local function CreateButton()
    button = CreateFrame("Button", "AshoholicMinimapButton", Minimap)
    button:SetSize(33, 33)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(10)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local icon = button:CreateTexture(nil, "BACKGROUND")
    button.icon = icon
    -- The dashboard sets the chosen logo one frame after login. Until then,
    -- show the saved logo; damaged saved settings fall back to the default.
    local saved = Data.GetDashboardSettings()
    local savedLogo = type(saved) == "table" and type(saved.state) == "table" and saved.state.logo
    icon:SetTexture(selectedIcon or (type(savedLogo) == "string" and savedLogo) or "Interface\\Icons\\inv_soulash")
    icon:SetSize(21, 21)
    icon:SetPoint("CENTER")
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", 0, 0)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button:SetScript("OnMouseDown", function(self) self.dragged = nil end)
    button:SetScript("OnClick", function(self, mouseButton)
        if self.dragged then return end
        if mouseButton == "RightButton" then
            if IsShiftKeyDown() then
                addon.UI.ToggleItemsWindow("equipment")
            else
                addon.UI.ToggleSettings()
            end
        elseif mouseButton == "LeftButton" and not IsAltKeyDown() then
            if IsShiftKeyDown() then
                addon.UI.ToggleSearchWindow()
            else
                addon:ToggleRosterUI()
            end
        end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Ashoholic", 1, 0.79, 0.39)
        local Text = addon.Locale.Text
        GameTooltip:AddLine(Text("minimapRoster"), 1, 1, 1)
        GameTooltip:AddLine(Text("minimapSettings"), 1, 1, 1)
        GameTooltip:AddLine(Text("minimapSearch"), 1, 1, 1)
        GameTooltip:AddLine(Text("minimapEquipment"), 1, 1, 1)
        GameTooltip:AddLine(Text("minimapMove"), 0.7, 0.7, 0.7)
        addon.UI.ApplyTooltipFont(GameTooltip)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self)
        if not IsAltKeyDown() then return end
        self.dragged, self.dragging = true, true
        self:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            local centerX, centerY = Minimap:GetCenter()
            if centerX and centerY then
                local scale = Minimap:GetEffectiveScale()
                angle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX))
                Position()
            end
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        if not self.dragging then return end
        self.dragging = nil
        self:SetScript("OnUpdate", nil)
        local settings = Data.GetMinimapSettings()
        Data.SaveMinimapSettings(angle, settings.hidden)
    end)
    MinimapButton.Refresh()
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function(self)
    CreateButton()
    self:UnregisterEvent("PLAYER_LOGIN")
end)
