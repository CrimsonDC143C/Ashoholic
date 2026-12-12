-- First-login wizard. Only Install changes the active preset or saved language.
local addon = _G[...]
local UI, Data, Locale = addon.UI, addon.Data, addon.Locale
local frame
local WIDTH, HEIGHT = 1160, 544
local CONTENT_X = 190

local function BuildPreview(parent)
    local panel = UI.Surface(parent, 648, 26, 290, 260)
    local bar = UI.Surface(panel, 0, 0, 290, 40)
    local sidebar = UI.Surface(panel, 0, 40, 90, 220)
    local roster = UI.Label(sidebar, "", 8, 15, 74, 10)
    local raids = UI.Label(sidebar, "", 8, 50, 74, 10)
    local items = UI.Label(sidebar, "", 8, 85, 74, 10)
    local settings = UI.Label(sidebar, "", 8, 120, 74, 10)
    local title = UI.Label(bar, "Ashoholic", 12, 11, 220, 15)
    local heading = UI.Label(panel, "", 104, 54, 174, 12)
    local ash = UI.Label(panel, "", 104, 84, 82, 10)
    local gold = UI.Label(panel, "", 191, 84, 82, 10)
    local rows = {
        UI.Label(panel, "Aria                            80", 104, 134, 174, 11),
        UI.Label(panel, "Rowan                       80", 104, 162, 174, 11),
    }
    local actionPanel = UI.Surface(panel, 104, 202, 135, 30)
    local action = UI.Label(actionPanel, "", 8, 7, 115, 11)
    return function(preset, code)
        local function Text(key) return Locale.Text(key, nil, code) end
        for _, label in ipairs({ roster, raids, items, settings, heading, ash, gold, action }) do
            UI.SetLabelLocale(label, code)
        end
        panel:SetBackdropColor(unpack(preset.background))
        panel:SetBackdropBorderColor(unpack(preset.border))
        for _, surface in ipairs({ bar, sidebar, actionPanel }) do
            surface:SetBackdropColor(unpack(preset.panel))
            surface:SetBackdropBorderColor(unpack(preset.border))
        end
        for _, label in ipairs({ title, heading, roster, action }) do
            label:SetTextColor(unpack(preset.accent))
        end
        for _, label in ipairs({ raids, items, settings, ash, gold, rows[1], rows[2] }) do
            label:SetTextColor(unpack(preset.text or UI.TEXT))
        end
        roster:SetText(Text("roster"))
        raids:SetText(Text("raids"))
        items:SetText(Text("items"))
        settings:SetText(Text("settings"))
        heading:SetText(Text("roster"))
        ash:SetText(Text("soulAsh") .. "\n1,240")
        gold:SetText(Text("gold") .. "\n862")
        action:SetText(Text("details"))
    end
end

local function Build()
    local window = CreateFrame("Frame", nil, UIParent)
    frame = window
    window:Hide()
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:EnableMouse(true)
    local function Fit()
        window:SetScale(math.max(0.1, math.min(1, (UIParent:GetWidth() - 24) / WIDTH,
            (UIParent:GetHeight() - 24) / HEIGHT)))
    end
    window:RegisterEvent("DISPLAY_SIZE_CHANGED")
    window:SetScript("OnEvent", Fit)
    Fit()

    local background = UI.Surface(window, 0, 0, WIDTH, HEIGHT, UI.BACKGROUND)
    local header = UI.Surface(background, 0, 0, WIDTH, 59)
    UI.Label(header, "Ashoholic", 20, 16, 200, 20, UI.GOLD)
    UI.Button(header, "X", WIDTH - 49, 14, 30, 29, function() window:Hide() end)
    local sidebar = UI.Surface(background, 0, 59, 171, HEIGHT - 59)
    local setup = UI.Label(sidebar, "", 14, 20, 145, 11, UI.GOLD)
    local first = UI.Label(sidebar, "", 14, 69, 142, 13)
    local second = UI.Label(sidebar, "", 14, 103, 142, 13)
    local note = UI.Label(sidebar, "", 14, 163, 142, 11, UI.MUTED)
    local welcome = UI.Label(background, "", CONTENT_X, 75, 700, 11, UI.GOLD)
    local heading = UI.Label(background, "", CONTENT_X, 94, 700, 22, UI.GOLD)
    local intro = UI.Label(background, "", CONTENT_X, 126, 760, 12, UI.MUTED)
    local progress = UI.Label(background, "", WIDTH - 170, 82, 150, 11, UI.MUTED)
    progress:SetJustifyH("RIGHT")

    local languagePage = CreateFrame("Frame", nil, background)
    local themePage = CreateFrame("Frame", nil, background)
    for _, page in ipairs({ languagePage, themePage }) do
        page:SetPoint("TOPLEFT", CONTENT_X, -153)
        page:SetSize(WIDTH - CONTENT_X - 20, 330)
    end
    local preview = UI.Label(themePage, "", 648, 1, 285, 11, UI.GOLD)
    local sample = UI.Label(themePage, "", 648, 299, 285, 11, UI.MUTED)
    local paintPreview = BuildPreview(themePage)
    local languageCards, themeCards = {}, {}
    local page, code, selected
    local back, nextButton

    local function Refresh()
        local isLanguage = page == 1
        local function Text(key, fields) return Locale.Text(key, fields, code) end
        for _, label in ipairs({ setup, first, second, note, welcome, heading, intro, progress,
            nextButton.text, back.text, preview, sample }) do
            UI.SetLabelLocale(label, code)
        end
        setup:SetText(Text("setup"))
        first:SetText("1. " .. Text("language"))
        second:SetText("2. " .. Text("theme"))
        UI.Paint(first, isLanguage and UI.GOLD or UI.MUTED)
        UI.Paint(second, isLanguage and UI.MUTED or UI.GOLD)
        note:SetText(Text("changeLater"))
        welcome:SetText(Text("welcome"))
        heading:SetText(Text(isLanguage and "chooseLanguage" or "chooseTheme"))
        intro:SetText(Text(isLanguage and "languageIntro" or "themeIntro"))
        progress:SetText(Text("progress", { page = page }))
        nextButton.text:SetText(Text(isLanguage and "next" or "install"))
        back.text:SetText("< " .. Text("back"))
        UI.SetVisible(back, not isLanguage)
        UI.SetVisible(languagePage, isLanguage)
        UI.SetVisible(themePage, not isLanguage)
        for id, card in pairs(languageCards) do
            card:SetBackdropBorderColor(unpack(id == code and UI.GOLD or UI.BUTTON_BORDER))
        end
        if not isLanguage then
            preview:SetText(Text("preview"))
            sample:SetText(Text("sample"))
            for index, card in ipairs(themeCards) do
                UI.SetLabelLocale(card.description, code)
                card.description:SetText(Text(UI.THEMES[index].description))
                card:SetBackdropBorderColor(unpack(index == selected and UI.GOLD or UI.BUTTON_BORDER))
            end
            paintPreview(UI.THEMES[selected], code)
        end
    end

    for index, language in ipairs(Locale.languages) do
        local id = language[1]
        languageCards[id] = UI.Button(languagePage, language[2],
            ((index - 1) % 2) * 320, 20 + math.floor((index - 1) / 2) * 72, 310, 60, function()
                code = id
                Refresh()
            end)
        UI.SetLabelLocale(languageCards[id].text, id)
    end
    for index, preset in ipairs(UI.THEMES) do
        local choice = index
        themeCards[index] = UI.DefaultPresetCard(themePage, preset,
            ((index - 1) % 2) * 320, math.floor((index - 1) / 2) * 82, function()
                selected = choice
                Refresh()
            end)
    end
    back = UI.Button(background, "", WIDTH - 338, HEIGHT - 48, 148, 32, function()
        page = 1
        Refresh()
    end)
    nextButton = UI.Button(background, "", WIDTH - 176, HEIGHT - 48, 156, 32, function()
        if page == 1 then
            page = 2
            Refresh()
            return
        end
        UI.ApplyPreset(UI.THEMES[selected])
        UI.SaveSettings()
        Data.CompleteSetup(code)
        window:Hide()
        ReloadUI()
    end)
    window:SetScript("OnShow", function()
        page, code, selected = 1, Locale.Suggested(), 1
        Refresh()
    end)
end

function UI.ShowSetup()
    if not frame then Build() end
    frame:Show()
end

UI.Settings.sections.Language = {
    build = function(body)
        UI.Label(body, Locale.Text("chooseLanguage"), 0, 4, 530, 14, UI.GOLD)
        local buttons = {}
        local function Update()
            local saved = Data.GetLanguage() or Locale.Active()
            for id, button in pairs(buttons) do
                button:SetBackdropBorderColor(unpack(saved == id and UI.GOLD or UI.BUTTON_BORDER))
            end
        end
        for index, language in ipairs(Locale.languages) do
            local id, name = language[1], language[2]
            buttons[id] = UI.Button(body, name, 0, 32 + (index - 1) * 38, 230, 31, function()
                if id ~= (Data.GetLanguage() or Locale.Active()) then
                    Data.SaveLanguage(id)
                    Update()
                    if id ~= Locale.Active() then
                        UI.Dialog(Locale.Text("language"), Locale.Text("reloadLanguage", { language = name }), {
                            primary = Locale.Text("reload"), secondary = Locale.Text("later"),
                            onAccept = function() ReloadUI() end,
                        })
                    end
                end
            end)
            UI.SetLabelLocale(buttons[id].text, id)
        end
        UI.Settings.AddGroup({ Update = Update })
        body.SearchTarget = function()
            return UI.Settings.SearchArea(body, 0, 32, 230, 183)
        end
    end,
    search = { function() return Locale.Text("language") end },
}
