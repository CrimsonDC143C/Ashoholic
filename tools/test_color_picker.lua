-- Focused interaction checks; the live client is still needed for UI testing.
local env = setmetatable({}, { __index = _G })
env._G = env
env.Ashoholic = { UI = { SetTabOrder = function(fields) assert(#fields == 5) end } }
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
function env.GetCursorPosition() return cursorX, cursorY end
env.UIParent = New("Frame")
env.UIParent:SetSize(1920, 1080)
local owner = New("Frame")
owner:SetSize(900, 600)
owner.scale = 0.5
owner:SetFrameLevel(40)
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
    if object.kind == "Button" then buttons[object.text] = object end
end
assert(picker and selector and slider and #fields == 5)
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
