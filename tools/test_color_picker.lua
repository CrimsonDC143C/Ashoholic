-- Focused interaction checks; the live client is still needed for UI testing.
local env = setmetatable({}, { __index = _G })
env._G = env
env.Ashoholic = { UI = {
    SetTabOrder = function(fields) assert(#fields == 5) end,
    GOLD = { 1, 0.3, 0.4, 1 }, MUTED = { 0.5, 0.5, 0.5, 1 },
    TEXT = { 0.9, 0.9, 0.9, 1 }, BUTTON_BG = { 0.1, 0.1, 0.1, 1 },
    popups = {}, surfaces = {}, themeTextures = {}, labels = {},
} }
local objects, cursorX, cursorY = {}, 0, 0
local methods = {}
local function Noop() end
local function New(kind, parent)
    local object = setmetatable({ kind = kind, parent = parent, scripts = {}, shown = true },
        { __index = methods })
    objects[#objects + 1] = object
    return object
end
function methods:SetScript(name, callback) self.scripts[name] = callback end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:GetEffectiveScale() return self.scale or 1 end
function methods:SetParent(parent) self.parent = parent end
function methods:GetParent() return self.parent end
function methods:SetFrameLevel(level) self.level = level end
function methods:GetFrameLevel() return self.level or 0 end
function methods:SetPoint(...) self.point = { ... } end
function methods:Show() self.shown = true end
function methods:Hide()
    if self.shown then
        self.shown = false
        if self.scripts.OnHide then self.scripts.OnHide(self) end
    end
end
function methods:CreateTexture() return New("Texture", self) end
function methods:CreateFontString() return New("FontString", self) end
function methods:SetThumbTexture() self.thumb = New("Texture", self) end
function methods:GetThumbTexture() return self.thumb end
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text end
function methods:HasFocus() return self.focus end
function methods:SetFocus()
    self.focus = true
    self.scripts.OnEditFocusGained(self)
end
function methods:ClearFocus()
    self.focus = false
    self.scripts.OnEditFocusLost(self)
end
function methods:SetColorRGB(r, g, b)
    self.rgb = { r, g, b }
    if self.scripts.OnColorSelect then self.scripts.OnColorSelect(self, r, g, b) end
end
function methods:GetColorRGB() return unpack(self.rgb) end
function methods:SetValue(value)
    self.value = value
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
end
function methods:GetValue() return self.value end
for _, name in ipairs({
    "SetWidth", "SetJustifyH", "SetTexture", "SetVertexColor", "SetTexCoord",
    "SetColorWheelTexture", "SetColorWheelThumbTexture", "SetColorValueTexture",
    "SetColorValueThumbTexture", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor",
    "SetFrameStrata", "SetToplevel", "SetClampedToScreen",
    "EnableMouse", "EnableKeyboard", "RegisterForDrag", "ClearAllPoints", "Raise",
    "SetOrientation", "SetMinMaxValues", "SetValueStep", "SetFontObject", "SetAutoFocus",
    "SetMaxLetters",
}) do methods[name] = Noop end
function env.CreateFrame(kind, name, parent) return New(kind, parent) end
local UI = env.Ashoholic.UI
function UI.Backdrop() return {} end
function UI.PaintPopup(frame) frame.paintedPopup = true end
function UI.PaintSurface(frame) frame.paintedSurface = true end
function UI.ApplyFont(input, role, size) input.fontRole, input.fontSize = role, size end
-- Edit boxes pick a font that can draw the active language's letters.
function UI.ApplyEditBoxFont(input) input.editBoxFont = true end
function UI.Paint(input, color) input.themeColor = color end
function UI.Label(parent, text, x, y, width, size, color)
    local label = New("FontString", parent)
    label:SetText(text)
    label.themeColor = color
    UI.labels[label] = { color = color, size = size }
    return label
end
function UI.Surface(parent, x, y, width, height)
    local surface = New("Frame", parent)
    surface:SetPoint("TOPLEFT", x, -y)
    surface:SetSize(width, height)
    UI.surfaces[surface] = true
    return surface
end
function env.Ashoholic.UI.Button(parent, text, x, y, width, height, onClick)
    local button = New("Button", parent)
    button:SetPoint("TOPLEFT", x, -y)
    button:SetSize(width, height)
    button.label, button.themed = text, true
    button:SetScript("OnClick", onClick)
    return button
end
function env.GetCursorPosition() return cursorX, cursorY end
env.UIParent = New("Frame")
env.UIParent:SetSize(1920, 1080)
local owner = New("Frame")
owner:SetSize(900, 600)
owner.scale = 0.5
owner:SetFrameLevel(40)
-- ColorPicker reads translated labels, so load the locale module and English first.
env.GetLocale = function() return "enUS" end
for _, file in ipairs({ "Locale", "enUS" }) do
    local chunk = assert(loadfile("AddOns\\Ashoholic\\Localization\\" .. file .. ".lua"))
    setfenv(chunk, env)
    chunk("Ashoholic", env.Ashoholic)
end
local load = assert(loadfile("AddOns\\Ashoholic\\UI\\ColorPicker.lua"))
setfenv(load, env)
load("Ashoholic")

local picked, changes, cancelled = nil, 0, 0
local function Open()
    env.Ashoholic:OpenColorPicker({ 0.1, 0.2, 0.3, 0.4 }, function(...)
        picked, changes = { ... }, changes + 1
    end, function() cancelled = cancelled + 1 end, owner, nil, nil, { 0.7, 0.8, 0.9 })
end
local function Near(a, b) assert(math.abs(a - b) < 0.00001, tostring(a) .. " ~= " .. tostring(b)) end
Open()
local picker, selector, slider, fields, buttons = nil, nil, nil, {}, {}
for _, object in ipairs(objects) do
    if object.owner == owner then picker = object end
    if object.kind == "ColorSelect" then selector = object end
    if object.kind == "Slider" then slider = object end
    if object.kind == "EditBox" then fields[#fields + 1] = object end
    if object.kind == "Button" then buttons[object.label] = object end
end
assert(picker and selector and slider and #fields == 5)
assert(UI.popups[picker] and picker.paintedPopup and UI.surfaces[slider] == UI.BUTTON_BG
    and slider.paintedSurface and UI.themeTextures[slider:GetThumbTexture()] == UI.GOLD,
    "The picker, slider and thumb must participate in theme repainting.")
for _, input in ipairs(fields) do
    assert(UI.surfaces[input:GetParent()] and UI.labels[input].color == UI.TEXT
        and input.editBoxFont and UI.labels[input].role == "body", "Color fields must use the active theme.")
end
for _, label in ipairs({ "Copy", "Paste", "Class", "Okay", "Cancel" }) do
    assert(buttons[label] and buttons[label].themed, "Color picker buttons must use the shared themed control.")
end
assert(changes == 0 and picker.x == 240 and picker.y == 165)
assert(picker:GetFrameLevel() > owner:GetFrameLevel())
for _, object in ipairs(objects) do
    if object.kind ~= "Texture" and object.kind ~= "FontString" and object.parent == picker then
        assert(object:GetFrameLevel() > picker:GetFrameLevel())
    end
end
for _, input in ipairs(fields) do
    assert(input:GetFrameLevel() > input:GetParent():GetFrameLevel())
end
local function Edit(index, value)
    local field = fields[index]
    field:SetFocus()
    field:SetText(value)
    field.scripts.OnEnterPressed(field)
end
Edit(4, "#FF804020")
Near(picked[1], 1); Near(picked[2], 128 / 255); Near(picked[4], 32 / 255)
buttons.Copy.scripts.OnClick()
Edit(5, "75")
Near(picked[4], 0.75)
buttons.Class.scripts.OnClick()
Near(picked[1], 0.7); Near(picked[4], 0.75)
buttons.Paste.scripts.OnClick()
Near(picked[2], 128 / 255); Near(picked[4], 32 / 255)
local before = changes
Edit(1, "999")
assert(changes == before and fields[1]:GetText() == "255")
fields[1]:SetFocus()
fields[1]:SetText("0")
fields[1].scripts.OnEscapePressed(fields[1])
assert(changes == before and fields[1]:GetText() == "255")
cursorX, cursorY = 100, 100
picker.scripts.OnDragStart()
cursorX, cursorY = 2000, -2000
picker.scripts.OnUpdate()
assert(picker.x == 480 and picker.y == 330)
cursorX, cursorY = -2000, 2000
picker.scripts.OnDragStop()
assert(picker.x == 0 and picker.y == 0)
buttons.Cancel.scripts.OnClick()
assert(cancelled == 1 and not picker.shown)
Open()
assert(picker.x == 240 and picker.y == 165)
env.Ashoholic:CloseColorPicker(env.UIParent)
assert(picker.shown)
env.Ashoholic:CloseColorPicker(owner)
assert(not picker.shown and cancelled == 1)
Open()
slider:SetValue(0.6)
Near(picked[4], 0.6)
selector:SetColorRGB(0.2, 0.4, 0.6)
Near(picked[3], 0.6); Near(picked[4], 0.6)
buttons.Okay.scripts.OnClick()
assert(not picker.shown and cancelled == 1)
print("Color picker checks passed.")
