-- One Ashoholic-owned color picker. It never changes Blizzard's shared picker,
-- so other addons can continue using that window independently.
local addonName = ...
local addon = _G[addonName]
local WIDTH, HEIGHT = 420, 270
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BUTTONS = "Interface\\Buttons\\UI-ColorPicker-Buttons"
local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }
local copiedColor, picker

local function BuildPicker()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetBackdrop(BACKDROP)
    frame:SetBackdropColor(0.035, 0.042, 0.058, 0.98)
    frame:SetBackdropBorderColor(0.24, 0.26, 0.31, 1)
    frame:EnableMouse(true)
    frame:EnableKeyboard(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()

    local function Label(text, x, y, width)
        local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", x, -y)
        label:SetWidth(width)
        label:SetJustifyH("LEFT")
        label:SetText(text)
        return label
    end
    Label("Color Picker", 16, 10, 200)
    local status = Label("", 16, 218, 388)

    -- Move only inside the window that opened the picker. Coordinates and
    -- cursor positions are both measured in the owner's scaled UI units.
    local function MoveTo(x, y)
        local owner = frame.owner
        x = math.max(0, math.min(math.max(0, owner:GetWidth() - WIDTH), x))
        y = math.max(0, math.min(math.max(0, owner:GetHeight() - HEIGHT), y))
        frame.x, frame.y = x, y
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", owner, "TOPLEFT", x, -y)
    end
    local function DragUpdate()
        local scale = frame.owner:GetEffectiveScale()
        local x, y = GetCursorPosition()
        MoveTo(frame.startX + x / scale - frame.cursorX,
            frame.startY - (y / scale - frame.cursorY))
    end
    frame:SetScript("OnDragStart", function()
        local scale = frame.owner:GetEffectiveScale()
        local x, y = GetCursorPosition()
        frame.cursorX, frame.cursorY = x / scale, y / scale
        frame.startX, frame.startY = frame.x, frame.y
        frame:SetScript("OnUpdate", DragUpdate)
    end)
    frame:SetScript("OnDragStop", function()
        DragUpdate()
        frame:SetScript("OnUpdate", nil)
    end)
    frame:SetScript("OnHide", function()
        frame:SetScript("OnUpdate", nil)
        frame.onChange, frame.onCancel, frame.owner, frame.classColor = nil, nil, nil, nil
    end)
    frame:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" and frame.onCancel then
            local cancel = frame.onCancel
            frame:Hide()
            cancel()
        end
    end)

    -- ColorSelect supplies WoW's native color wheel and value strip.
    local selector = CreateFrame("ColorSelect", nil, frame)
    selector:SetPoint("TOPLEFT", 16, -32)
    selector:SetSize(184, 128)
    selector:EnableMouse(true)
    local wheel = selector:CreateTexture(nil, "ARTWORK")
    wheel:SetPoint("TOPLEFT")
    wheel:SetSize(128, 128)
    selector:SetColorWheelTexture(wheel)
    local wheelThumb = selector:CreateTexture(nil, "OVERLAY")
    wheelThumb:SetTexture(BUTTONS)
    wheelThumb:SetSize(10, 10)
    wheelThumb:SetTexCoord(0, 0.15625, 0, 0.625)
    selector:SetColorWheelThumbTexture(wheelThumb)
    local value = selector:CreateTexture(nil, "ARTWORK")
    value:SetPoint("TOPLEFT", 152, 0)
    value:SetSize(32, 128)
    selector:SetColorValueTexture(value)
    local valueThumb = selector:CreateTexture(nil, "OVERLAY")
    valueThumb:SetTexture(BUTTONS)
    valueThumb:SetSize(48, 14)
    valueThumb:SetTexCoord(0.25, 1, 0, 0.875)
    selector:SetColorValueThumbTexture(valueThumb)

    local opacity = CreateFrame("Slider", nil, frame)
    opacity:SetPoint("TOPLEFT", 382, -32)
    opacity:SetSize(16, 128)
    opacity:SetOrientation("VERTICAL")
    opacity:SetMinMaxValues(0, 1)
    -- This step represents both whole percentages and 8-bit hex alpha.
    opacity:SetValueStep(1 / 25500)
    opacity:SetBackdrop(BACKDROP)
    opacity:SetBackdropColor(0.02, 0.025, 0.035, 1)
    opacity:SetBackdropBorderColor(0.24, 0.26, 0.31, 1)
    opacity:SetThumbTexture(WHITE)
    opacity:GetThumbTexture():SetSize(20, 8)
    opacity:GetThumbTexture():SetVertexColor(1, 0.8, 0.3, 1)
    Label("+", 400, 32, 12)
    Label("-", 400, 143, 12)

    local function Swatch(x)
        local background = CreateFrame("Frame", nil, frame)
        background:SetPoint("TOPLEFT", x, -34)
        background:SetSize(58, 25)
        background:SetBackdrop(BACKDROP)
        background:SetBackdropColor(0.25, 0.25, 0.25, 1)
        background:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
        local texture = background:CreateTexture(nil, "ARTWORK")
        texture:SetPoint("TOPLEFT", 1, -1)
        texture:SetPoint("BOTTOMRIGHT", -1, 1)
        texture:SetTexture(WHITE)
        return texture
    end
    local originalSwatch, newSwatch = Swatch(220), Swatch(290)
    Label("Original", 220, 62, 58)
    Label("New", 290, 62, 58)

    local fields, backgrounds, buttons = {}, {}, {}
    local function Field(key, title, x, width, maxLetters)
        Label(title, x, 173, width)
        local background = CreateFrame("Frame", nil, frame)
        background:SetPoint("TOPLEFT", x, -188)
        background:SetSize(width, 22)
        background:SetBackdrop(BACKDROP)
        background:SetBackdropColor(0.02, 0.025, 0.035, 1)
        background:SetBackdropBorderColor(0.24, 0.26, 0.31, 1)
        backgrounds[#backgrounds + 1] = background
        local input = CreateFrame("EditBox", nil, background)
        input:SetPoint("TOPLEFT", 5, -2)
        input:SetPoint("BOTTOMRIGHT", -5, 2)
        input:SetFontObject(GameFontHighlightSmall)
        input:SetAutoFocus(false)
        input:SetMaxLetters(maxLetters)
        input:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        input:SetScript("OnEscapePressed", function(self)
            self.discard = true
            self:ClearFocus()
        end)
        fields[key] = input
    end
    Field("r", "R", 16, 42, 3)
    Field("g", "G", 64, 42, 3)
    Field("b", "B", 112, 42, 3)
    Field("hex", "# (RRGGBB or RRGGBBAA)", 160, 162, 9)
    Field("a", "A %", 330, 66, 3)
    addon.UI.SetTabOrder({ fields.r, fields.g, fields.b, fields.hex, fields.a })

    local function ClearFocus(discard)
        for _, input in pairs(fields) do
            if input:HasFocus() then
                input.discard = discard
                input:ClearFocus()
            end
        end
    end

    local function Refresh()
        local color = frame.color
        newSwatch:SetVertexColor(unpack(color))
        local values = {
            r = tostring(math.floor(color[1] * 255 + 0.5)),
            g = tostring(math.floor(color[2] * 255 + 0.5)),
            b = tostring(math.floor(color[3] * 255 + 0.5)),
            a = tostring(math.floor(color[4] * 100 + 0.5)),
            hex = string.format("#%02X%02X%02X", math.floor(color[1] * 255 + 0.5),
                math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5)),
        }
        for key, input in pairs(fields) do
            if not input:HasFocus() then input:SetText(values[key]) end
        end
    end
    local function Apply()
        if frame.setting or not frame.onChange then return end
        local r, g, b = selector:GetColorRGB()
        frame.color = { r, g, b, opacity:GetValue() }
        Refresh()
        frame.onChange(unpack(frame.color))
    end
    local function SetColor(r, g, b, a)
        frame.setting = true
        selector:SetColorRGB(r, g, b)
        opacity:SetValue(a)
        frame.setting = nil
        Apply()
    end
    selector:SetScript("OnColorSelect", Apply)
    opacity:SetScript("OnValueChanged", Apply)

    for key, input in pairs(fields) do
        local field = key
        input:SetScript("OnEditFocusGained", function(self)
            self.beforeEdit = self:GetText()
            status:SetText("Press Enter to apply the value.")
        end)
        input:SetScript("OnEditFocusLost", function(self)
            if not frame.onChange then self.discard = nil; return end
            if self.discard or self:GetText() == self.beforeEdit then
                self.discard = nil
                Refresh()
                status:SetText("")
                return
            end
            local text = self:GetText():match("^%s*(.-)%s*$")
            local color = { unpack(frame.color) }
            if field == "hex" then
                local hex = text:match("^#?(%x+)$")
                if not hex or (#hex ~= 6 and #hex ~= 8) then
                    status:SetText("Use 6 or 8 hexadecimal digits.")
                    Refresh()
                    return
                end
                for index = 1, #hex / 2 do
                    color[index] = tonumber(hex:sub(index * 2 - 1, index * 2), 16) / 255
                end
            else
                local number = text:match("^%d+$") and tonumber(text)
                local maximum = field == "a" and 100 or 255
                if not number or number > maximum then
                    status:SetText(field == "a" and "Alpha must be 0-100." or "RGB values must be 0-255.")
                    Refresh()
                    return
                end
                local index = ({ r = 1, g = 2, b = 3, a = 4 })[field]
                color[index] = number / maximum
            end
            status:SetText("")
            SetColor(unpack(color))
        end)
    end

    local function Button(text, x, y, width, action)
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetPoint("TOPLEFT", x, -y)
        button:SetSize(width, 24)
        button:SetText(text)
        button:SetScript("OnClick", function()
            ClearFocus(text == "Cancel")
            action()
        end)
        buttons[#buttons + 1] = button
    end
    Button("Copy", 220, 91, 62, function()
        copiedColor = { unpack(frame.color) }
        status:SetText("Color copied for this session.")
    end)
    Button("Paste", 288, 91, 62, function()
        if not copiedColor then status:SetText("Copy a color first."); return end
        SetColor(unpack(copiedColor))
        status:SetText("Copied color applied.")
    end)
    Button("Class", 220, 121, 130, function()
        local color = frame.classColor
        if not color then status:SetText("Your class color is unavailable."); return end
        SetColor(color[1], color[2], color[3], frame.color[4])
        status:SetText("Your class color applied.")
    end)
    Button("Okay", 16, 239, 185, function() frame:Hide() end)
    Button("Cancel", 215, 239, 185, function()
        local cancel = frame.onCancel
        frame:Hide()
        if cancel then cancel() end
    end)

    frame.Open = function(owner, color, onChange, onCancel, classColor)
        frame:Hide()
        frame:SetParent(owner)
        -- Reparenting and raising a window can leave its child frames behind
        -- its backdrop on 3.3.5 clients. Set the complete stack after parenting.
        local level = owner:GetFrameLevel() + 10
        frame:SetFrameLevel(level)
        selector:SetFrameLevel(level + 1)
        opacity:SetFrameLevel(level + 1)
        originalSwatch:GetParent():SetFrameLevel(level + 1)
        newSwatch:GetParent():SetFrameLevel(level + 1)
        for _, background in ipairs(backgrounds) do
            background:SetFrameLevel(level + 1)
        end
        for _, input in pairs(fields) do
            input:SetFrameLevel(level + 2)
        end
        for _, button in ipairs(buttons) do
            button:SetFrameLevel(level + 1)
        end
        frame.owner, frame.onChange, frame.onCancel, frame.classColor = owner, onChange, onCancel, classColor
        frame.color = { color[1], color[2], color[3], math.max(0, math.min(1, color[4] or 1)) }
        frame.setting = true
        selector:SetColorRGB(frame.color[1], frame.color[2], frame.color[3])
        opacity:SetValue(frame.color[4])
        frame.setting = nil
        originalSwatch:SetVertexColor(unpack(frame.color))
        status:SetText("")
        Refresh()
        MoveTo((owner:GetWidth() - WIDTH) / 2, (owner:GetHeight() - HEIGHT) / 2)
        frame:Show()
    end
    return frame
end

function addon:CloseColorPicker(owner)
    if picker and picker.owner == owner then picker:Hide() end
end

function addon:OpenColorPicker(color, onChange, onCancel, owner, defaultColor, onDefault, classColor)
    if not picker then picker = BuildPicker() end
    picker.Open(owner or UIParent, color, onChange, onCancel, classColor)
end
