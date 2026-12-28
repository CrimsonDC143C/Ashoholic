-- Focused Lua 5.1 checks for the live raid collector and data contract.
-- Run from the repository root; the game client is still needed for live tests.
local environment = setmetatable({}, { __index = _G })
environment._G = environment
local frames, errors = {}, {}
local clock, uptime, identityReady, raidInfoRequests = 1000, 0, false, 0
local instanceType = "none"
local instanceName = "The Stockade"
local methods = {}
local function Noop() end

local function NewObject(kind, name, parent)
    local object = setmetatable({
        kind = kind, parent = parent, shown = true, scripts = {}, events = {},
        width = 100, height = 400, value = 0, points = {},
    }, { __index = methods })
    if kind == "Frame" or kind == "Button" or kind == "ScrollFrame" or kind == "Slider" then
        frames[#frames + 1] = object
    end
    if name then environment[name] = object end
    return object
end

function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
function methods:ClearAllPoints() self.points = {} end
function methods:SetWidth(value) self.width = value end
function methods:SetHeight(value) self.height = value end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetScale(value) self.scale = value end
function methods:Show() self.shown = true end
function methods:Hide()
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:IsShown() return self.shown end
function methods:IsVisible()
    return self.shown and (not self.parent or self.parent:IsVisible())
end
function methods:CreateTexture(name) return NewObject("Texture", name, self) end
function methods:CreateFontString(name) return NewObject("FontString", name, self) end
function methods:SetNormalTexture() self.normal = NewObject("Texture", nil, self) end
function methods:GetNormalTexture() return self.normal end
function methods:SetHighlightTexture() self.highlight = NewObject("Texture", nil, self) end
function methods:GetHighlightTexture() return self.highlight end
function methods:SetThumbTexture() self.thumb = NewObject("Texture", nil, self) end
function methods:GetThumbTexture() return self.thumb end
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text end
function methods:SetScrollChild(child) self.child = child end
function methods:GetVerticalScroll() return self.vertical or 0 end
function methods:SetVerticalScroll(value) self.vertical = value end
function methods:GetVerticalScrollRange()
    return math.max(0, (self.child and self.child.height or 0) - self.height)
end
function methods:SetMinMaxValues(low, high) self.low, self.high = low, high end
function methods:SetValue(value)
    value = math.max(self.low or value, math.min(self.high or value, value))
    local changed = value ~= self.value
    self.value = value
    if changed and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
end
function methods:SetOwner(owner) self.owner = owner end
function methods:IsOwned(owner) return self.owner == owner end
for _, name in ipairs({
    "SetAllPoints", "SetTexture", "SetVertexColor", "SetBackdrop", "SetBackdropColor",
    "SetBackdropBorderColor", "SetFont", "SetTextColor", "SetJustifyH", "SetJustifyV",
    "SetWordWrap", "EnableMouse", "EnableMouseWheel", "SetOrientation", "SetValueStep",
    "UpdateScrollChildRect", "SetFrameStrata", "SetClampedToScreen", "SetMovable",
    "RegisterForDrag", "StartMoving", "StopMovingOrSizing", "AddLine", "AddDoubleLine",
}) do methods[name] = Noop end

function environment.CreateFrame(kind, name, parent) return NewObject(kind, name, parent) end
function environment.time() return clock end
function environment.GetTime() return uptime end
function environment.GetCVar() return "Account" end
function environment.IsInInstance() return instanceType ~= "none", instanceType end
function environment.GetInstanceInfo() return instanceName end
environment.INSTANCE_RESET_SUCCESS = "%s has been reset."
function environment.RequestRaidInfo() raidInfoRequests = raidInfoRequests + 1 end
function environment.IsShiftKeyDown() return false end
function environment.geterrorhandler() return function(problem) errors[#errors + 1] = problem end end
environment.tinsert, environment.UISpecialFrames = table.insert, {}
environment.UIParent = NewObject("Frame")
environment.UIParent:SetSize(1920, 1080)
environment.GameTooltip = NewObject("Frame")
environment.GameTooltip:Hide()
environment.RAID_CLASS_COLORS = { MAGE = { r = 0.4, g = 0.6, b = 1 } }
environment.ProjectEbonhold = { SS = {
    SEND_RAID_LOOT_LOCKOUTS = 1292, SEND_DUNGEON_INFO = 1298, SEND_INSTANCE_TRACKER = 1293,
} }
environment.ProjectEbonhold.sendToServer = function() error("Unexpected server request") end
environment.Ashoholic = { Collectors = { Currencies = { RequestBalancesIfNeeded = Noop } } }
environment.Ashoholic.Collectors.Character = {
    Collect = function()
        if not identityReady then return end
        environment.Ashoholic.Data.SaveCharacterBasics("Realm", "Main", {
            guid = "main-guid", class = "MAGE", level = 80, gold = 100, location = "Dalaran",
        })
        return "Realm", "Main", "main-guid"
    end,
}

local function Load(path)
    setfenv(assert(loadfile(path)), environment)("Ashoholic")
end

local function Fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end

local function Tick(elapsed)
    uptime = uptime + elapsed
    for _, frame in ipairs(frames) do
        if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, elapsed) end
    end
end

local function Send(body)
    Fire("CHAT_MSG_ADDON", "AAM0x9", "1292\t" .. body)
end

local function Character(name)
    for _, account in ipairs(environment.Ashoholic.Data.GetRoster()) do
        for _, character in ipairs(account.characters) do
            if character.name == name then return character end
        end
    end
    error("Character not found: " .. name)
end

Load("vendor/ProjectEbonhold/modules/raidLockout/raid_lockout_data.lua")
Load("AddOns/Ashoholic/Data/Schema.lua")
Load("AddOns/Ashoholic/Data/Encounters.lua")
Load("AddOns/Ashoholic/Data/Store.lua")
Load("AddOns/Ashoholic/Data/StoreSync.lua")
Load("AddOns/Ashoholic/Data/StoreSettings.lua")
Load("AddOns/Ashoholic/Data/StoreRoster.lua")
Load("AddOns/Ashoholic/Integrations/ProjectEbonhold.lua")
Load("AddOns/Ashoholic/Collectors/Raids.lua")

do
    local integration = environment.Ashoholic.Integrations.ProjectEbonhold
    local raidBoss = { enc = 673, name = "Anub'Rekhan" }
    local dungeonBoss = { enc = 594, name = "Ghaz'rilla" }
    local pitBoss = { enc = 613, name = "Scourgelord Tyrannus" }
    local raid = { isRaid = true, map = 533, bosses = { raidBoss } }
    local dungeon = { name = "Zul'Farrak", bosses = { dungeonBoss } }
    local pit = { name = "Pit of Saron", bosses = { pitBoss } }
    local opened
    local journalWindow = { strata = "HIGH", raises = 0 }
    function journalWindow:GetFrameStrata() return self.strata end
    function journalWindow:SetFrameStrata(strata) self.strata = strata end
    function journalWindow:Raise() self.raises = self.raises + 1 end
    function journalWindow:HookScript(event, callback)
        assert(event == "OnHide" and not self.onHide, "The restore hook must be installed only once.")
        self.onHide = callback
    end
    local journalFrame = { strata = "HIGH" }
    function journalFrame:GetParent() return journalWindow end
    function journalFrame:GetFrameStrata() return self.strata end
    function journalFrame:SetFrameStrata(strata) self.strata = strata end
    function journalFrame:HookScript(event, callback)
        assert(event == "OnHide" and not self.onHide, "The restore hook must be installed only once.")
        self.onHide = callback
    end
    environment.ProjectEbonhold.Journal = {
        INSTANCES = { raid, dungeon, pit },
        frame = journalFrame,
        OpenBoss = function(boss) opened = boss end,
    }
    assert(integration.OpenEncounterJournal({ kind = "Raids", key = "Raids:map:533" },
        { id = 673, name = "Anub'Rekhan" }) and opened == raidBoss)
    assert(journalWindow.strata == "DIALOG" and journalFrame.strata == "DIALOG"
        and journalWindow.raises == 1, "Opening a boss must raise the entire journal above Ashoholic.")
    assert(not integration.OpenEncounterJournal({ kind = "Raids", key = "Raids:map:999" },
        { id = 673, name = "Anub'Rekhan" }), "Raid IDs must be scoped to the correct instance.")
    assert(integration.OpenEncounterJournal({ kind = "Dungeons", name = "Zul'Farrak" },
        { name = "Gahz'rilla" }) and opened == dungeonBoss)
    assert(integration.OpenEncounterJournal({ kind = "Dungeons", name = "Alternate dungeon" },
        { name = "GAHZ'RILLA" }, "Zul'Farrak") == false,
        "Unknown spellings must not be guessed.")
    assert(integration.OpenEncounterJournal({ kind = "Dungeons", name = "Alternate dungeon" },
        { name = "Ghaz'rilla" }, "Zul'Farrak") and opened == dungeonBoss)
    assert(integration.OpenEncounterJournal({ kind = "Dungeons", name = "Pit of Saron" },
        { name = "Overlord Tyrannus" }) and opened == pitBoss)
    dungeon.bosses[2] = { enc = 595, name = "Gahz'rilla" }
    assert(not integration.OpenEncounterJournal({ kind = "Dungeons", name = "Zul'Farrak" },
        { name = "Gahz'rilla" }), "Conflicting spelling variants must not open the wrong boss.")
    journalFrame.onHide()
    assert(journalWindow.strata == "HIGH" and journalFrame.strata == "HIGH",
        "Closing or leaving the journal must restore the original strata.")
    dungeon.bosses[2] = nil
    assert(integration.OpenEncounterJournal({ kind = "Dungeons", name = "Zul'Farrak" },
        { name = "Gahz'rilla" }))
    journalWindow.onHide()
    assert(journalWindow.strata == "HIGH" and journalFrame.strata == "HIGH",
        "Closing the whole Collections window must restore the original strata.")
    assert(integration.OpenEncounterJournal({ kind = "Dungeons", name = "Zul'Farrak" },
        { name = "Gahz'rilla" }))
    journalWindow.strata = "FULLSCREEN"
    journalFrame.onHide()
    assert(journalWindow.strata == "FULLSCREEN" and journalFrame.strata == "HIGH",
        "Restoring the journal must not overwrite another addon's later layer change.")
    environment.ProjectEbonhold.Journal = nil
    assert(not integration.OpenEncounterJournal({ kind = "Dungeons", name = "Zul'Farrak" },
        { name = "Gahz'rilla" }), "A missing journal must be reported to the caller.")
end

do
    local integration = environment.Ashoholic.Integrations.ProjectEbonhold
    local companion = environment.ProjectEbonhold
    local checkpointEnv = setmetatable({}, { __index = environment })
    checkpointEnv.ProjectEbonhold = {
        SS = { SEND_CHECKPOINTS_DATA = 1 },
        CS = { REQUEST_USE_CHECKPOINT = 2 },
    }
    checkpointEnv.hooksecurefunc = Noop
    checkpointEnv.CreateFrame = function() return { RegisterEvent = Noop, SetScript = Noop } end
    local update, requests = nil, {}
    function checkpointEnv.ProjectEbonhold.onEventReceived(_, handler) update = handler end
    function checkpointEnv.ProjectEbonhold.sendToServer(message, body)
        assert(message == 2)
        requests[#requests + 1] = body
    end
    setfenv(assert(loadfile("vendor/ProjectEbonhold/modules/checkpoint/checkpoint_service.lua")), checkpointEnv)()
    companion.CheckpointService = checkpointEnv.ProjectEbonhold.CheckpointService

    local catalog = environment.Ashoholic.Data.EncounterCatalog.Build(companion.RaidLockoutData)
    local instances = {}
    for _, category in ipairs(catalog) do
        for _, expansion in ipairs(category.children) do
            for _, instance in ipairs(expansion.children) do
                instances[instance.name] = instance
                local name, unlocked = integration.GetEncounterWaystone(instance)
                if instance.name == "Vault of Archavon" then
                    assert(name == nil)
                else
                    assert(name and unlocked == false, instance.name)
                end
            end
        end
    end
    assert(#requests == 0)
    assert(not integration.TravelToEncounterWaystone(instances["The Deadmines"]))
    update("10007;g10011;10035;310;10025")
    assert(integration.GetEncounterWaystone(instances["The Stockade"]) == "The Stockade")
    assert(integration.GetEncounterWaystone(instances["Mana-Tombs"]) == "Auchindoun")
    assert(integration.GetEncounterWaystone(instances["The Violet Hold"]) == "Dalaran")
    assert(integration.GetEncounterWaystone(instances["Ahn'Qiraj Temple"]) == "Ahn'Qiraj")
    assert(integration.TravelToEncounterWaystone(instances["The Stockade"]))
    assert(integration.TravelToEncounterWaystone(instances["The Violet Hold"]))
    update("10007;10035;310;10025")
    assert(not integration.TravelToEncounterWaystone(instances["The Stockade"]))
    assert(not integration.TravelToEncounterWaystone(instances["Vault of Archavon"]))
    assert(#requests == 2 and requests[1] == "10011" and requests[2] == "310")
    companion.CheckpointService = nil
end

-- A complete reply can arrive in pieces, out of order, before login and before
-- the character identity is ready. No partial observation should be saved.
Send("@CAFE\t002/002\t674:20")
Send("@CAFE\t001/002\t673:10;")
environment.AshoholicDB = {
    schemaVersion = 3,
    myAccountId = "account",
    accounts = {
        account = {
            name = "Account",
            realms = {
                Realm = {
                    Legacy = {
                        basics = { guid = "legacy-guid", class = "MAGE", level = 80, gold = 0, location = "Dalaran", updatedAt = 900 },
                        raids = { looted = { [673] = true }, resetAt = 1050, updatedAt = 900 },
                    },
                },
            },
        },
    },
    settings = {},
}
local Data = environment.Ashoholic.Data
Data.Initialize()
local dungeonNames = {
    ["Dungeons:name:The Temple of Atal'Hakkar"] = { "Sunken Temple", "Atal'alarion" },
    ["Dungeons:name:Old Hillsbrad Foothills"] = { "The Escape From Durnholde", "Lieutenant Drake" },
}
local encounterCatalog = Data.GetEncounterCatalog()
local upperBlackrockFound = false
local stockadeWardKey
for _, category in ipairs(encounterCatalog) do
    for _, group in ipairs(category.children) do
        for _, instance in ipairs(group.children) do
            assert(instance.name ~= "Lower Blackrock Spire", "Lower Blackrock Spire must not be selectable.")
            -- Ebonhold reuses both Argent Tournament instances as Trials arenas.
            assert(instance.name ~= "Trial of the Champion", "Trial of the Champion must not be selectable.")
            assert(instance.key ~= "Raids:map:649", "Trial of the Crusader must not be selectable.")
            if instance.name == "The Stockade" then
                for _, boss in ipairs(instance.bosses) do
                    if boss.name == "Dextren Ward" then stockadeWardKey = boss.key end
                end
            end
            if instance.name == "Upper Blackrock Spire" then
                upperBlackrockFound = true
                local bosses = { "Pyroguard Emberseer", "Warchief Rend Blackhand", "The Beast", "General Drakkisath" }
                assert(#instance.bosses == #bosses, "Upper Blackrock Spire must list only the tracked bosses.")
                for index, name in ipairs(bosses) do
                    assert(instance.bosses[index].name == name, "Unexpected Upper Blackrock Spire boss.")
                end
            end
            if instance.name == "Zul'Farrak" then
                local bosses = {
                    "Gahz'rilla",
                    "Hydromancer Velratha",
                    "Shadowpriest Sezz'ziz",
                    "Theka the Martyr",
                    "Chief Ukorz Sandscalp",
                    "Witch Doctor Zum'rah",
                }
                assert(#instance.bosses == #bosses, "Zul'Farrak must list only Ebonhold-tracked bosses.")
                for index, name in ipairs(bosses) do
                    assert(instance.bosses[index].name == name, "Unexpected Zul'Farrak boss.")
                end
            end
            local expected = dungeonNames[instance.key]
            if expected then
                assert(instance.name == expected[1])
                local oldName = instance.key:sub(#"Dungeons:name:" + 1)
                assert(instance.bosses[1].key == "dungeon:" .. #oldName .. ":" .. oldName .. ":" .. expected[2],
                    "Changing a dungeon display name must preserve saved watchlist keys.")
                dungeonNames[instance.key] = nil
            end
        end
    end
end
assert(not next(dungeonNames), "Both renamed dungeons must remain in the catalogue.")
assert(upperBlackrockFound, "Upper Blackrock Spire must remain selectable.")

do
    -- Names are from the player's Normal Adventure Journal screenshots.
    local journal = {
        ["Ahn'kahet: The Old Kingdom"] = "Elder Nadox;Prince Taldaram;Jedoga Shadowseeker;Herald Volazj",
        ["Gundrak"] = "Slad'ran;Drakkari Colossus;Moorabi;Gal'darah",
        ["Mana-Tombs"] = "Pandemonius;Tavarok;Nexus-Prince Shaffar",
        ["Ragefire Chasm"] = "Taragaman the Hungerer;Jergosh the Invoker;Bazzalan",
        ["Uldaman"] = "Revelosh;Ironaya;Ancient Stone Keeper;Archaedas",
        ["Maraudon"] = "Lord Vyletongue;Celebras the Cursed;Princess Theradras",
        ["Sunken Temple"] = "Atal'alarion;Jammal'an the Prophet;Morphaz;Avatar of Hakkar;Shade of Eranikus",
        ["Blackrock Depths"] = "Phalanx;Ambassador Flamelash;The Seven;Magmus;Emperor Dagran Thaurissan",
        ["Dire Maul"] = "Illyanna Ravenoak;Immol'thar;Tendris Warpwood",
        ["Scholomance"] = "Kirtonos the Herald;Marduk Blackpool;Vectus;Ras Frostwhisper;Darkmaster Gandling",
        ["Stratholme"] = "Hearthsinger Forresten;Timmy the Cruel;Malor the Zealous;Archivist Galford;"
            .. "Balnazzar;Baroness Anastari;Maleki the Pallid;Magistrate Barthilas;Ramnstein the Gorger;Baron Rivendare",
    }
    for _, category in ipairs(encounterCatalog) do
        for _, group in ipairs(category.children) do
            for _, instance in ipairs(group.children) do
                local names = journal[instance.name]
                if category.key == "Dungeons" and names then
                    local expected, count = {}, 0
                    for name in string.gmatch(names, "[^;]+") do
                        expected[name] = true
                        count = count + 1
                    end
                    assert(#instance.bosses == count, "Unexpected boss count for " .. instance.name)
                    for _, boss in ipairs(instance.bosses) do
                        assert(expected[boss.name], "Unexpected boss in " .. instance.name .. ": " .. boss.name)
                        expected[boss.name] = nil
                    end
                    assert(not next(expected), "Missing journal boss in " .. instance.name)
                    journal[instance.name] = nil
                end
            end
        end
    end
    assert(not next(journal), "Every pictured dungeon must remain in the catalogue.")
end

do
    local function Key(dungeon, boss)
        return "dungeon:" .. #dungeon .. ":" .. dungeon .. ":" .. boss
    end
    local removedByJournal = {
        ["Ahn'kahet: The Old Kingdom"] = "Amanitar",
        ["Gundrak"] = "Eck the Ferocious",
        ["Mana-Tombs"] = "Yor",
        ["Ragefire Chasm"] = "Oggleflint",
        ["Uldaman"] = "The Lost Dwarves;Galgann Firehammer;Grimlok",
        ["Maraudon"] = "Noxxion;Razorlash;Landslide;Tinkerer Gizlock;Rotgrip",
        ["The Temple of Atal'Hakkar"] = "Dreamscythe;Weaver;Hazzas",
        ["Blackrock Depths"] = "High Interrogator Gerstahn;Lord Roccor;Houndmaster Grebmar;Ring of Law;"
            .. "Pyromancer Loregrain;Lord Incendius;Warder Stilgiss;Fineous Darkvire;"
            .. "Bael'Gar;General Angerforge;Golem Lord Argelmach;Hurley Blackbreath;"
            .. "Ribbly Screwspigot;Plugger Spazzring",
        ["Dire Maul"] = "Zevrim Thornhoof;Hydrospawn;Lethtendris;Alzzin the Wildshaper;Magister Kalendris;"
            .. "Prince Tortheldrin;Guard Mol'dar;Stomper Kreeg;Guard Fengus;Guard Slip'kik;"
            .. "Captain Kromcrush;Cho'Rush the Observer;King Gordok",
        ["Scholomance"] = "Jandice Barov;Rattlegore;Instructor Malicia;Doctor Theolen Krastinov;"
            .. "Lorekeeper Polkelt;The Ravenian;Lord Alexei Barov;Lady Illucia Barov",
        ["Stratholme"] = "The Unforgiven;Cannon Master Willey;Nerub'enkan",
    }
    local removedKeys, selections, preset = {}, {}, {}
    for dungeon, names in pairs(removedByJournal) do
        for name in string.gmatch(names, "[^;]+") do
            local key = Key(dungeon, name)
            removedKeys[#removedKeys + 1] = key
            selections[key], preset[key] = true, true
        end
    end
    local retained = Key("Stratholme", "Baron Rivendare")
    selections[retained], preset[retained], selections["raid:673"] = true, true, true
    local journalOld = { schemaVersion = 49, settings = { ui = { raids = {
        watched = selections, presets = { Weekly = preset },
    } } } }
    environment.Ashoholic.Schema.Migrate(journalOld)
    for _, watched in ipairs({ journalOld.settings.ui.raids.watched, journalOld.settings.ui.raids.presets.Weekly }) do
        for _, key in ipairs(removedKeys) do
            assert(not watched[key], "An omitted journal boss must leave the saved selection: " .. key)
        end
        assert(watched[retained], "Remaining boss selections must be preserved.")
    end
    assert(journalOld.settings.ui.raids.watched["raid:673"], "Raid selections must be preserved.")
    local brokenJournalWatchlist = { [removedKeys[1]] = true }
    local brokenJournal = { schemaVersion = 49, settings = { ui = { raids = {
        watched = brokenJournalWatchlist, presets = { Broken = { [retained] = false } },
    } } } }
    assert(not pcall(environment.Ashoholic.Schema.Migrate, brokenJournal))
    assert(brokenJournal.schemaVersion == 49 and brokenJournal.settings.ui.raids.watched == brokenJournalWatchlist
        and brokenJournalWatchlist[removedKeys[1]], "Invalid presets must not partially migrate the watchlist.")

    local oldPair = Key("Zul'Farrak", "Nekrum & Sezz'ziz")
    local oldGhaz = Key("Zul'Farrak", "Ghaz'rilla")
    local untrackedZulBoss = Key("Zul'Farrak", "Antu'sul")
    local oldPrisoner = Key("The Violet Hold", "Erekem")
    local oldCommander = Key("The Nexus", "Commander Stoutbeard / Commander Kolurg")
    local removed = Key("The Culling of Stratholme", "Infinite Corruptor")
    local old = {
        schemaVersion = 47,
        settings = { ui = { raids = {
            watched = { [oldPair] = true, [oldGhaz] = true, [untrackedZulBoss] = true,
                [oldPrisoner] = true, [oldCommander] = true, [removed] = true, ["raid:673"] = true },
            presets = { Weekly = { [oldPair] = true, [oldPrisoner] = true } },
        } } },
    }
    environment.Ashoholic.Schema.Migrate(old)
    local raids = old.settings.ui.raids
    for _, watched in ipairs({ raids.watched, raids.presets.Weekly }) do
        assert(not watched[oldPair] and not watched[Key("Zul'Farrak", "Nekrum Gutchewer")]
            and watched[Key("Zul'Farrak", "Shadowpriest Sezz'ziz")],
            "The old paired encounter must retain only the boss Ebonhold tracks.")
        assert(watched[Key("The Violet Hold", "First Prisoner")]
            and watched[Key("The Violet Hold", "Second Prisoner")],
            "An old random prisoner selection must preserve both possible slots.")
        assert(not watched[oldPair] and not watched[oldPrisoner])
    end
    assert(raids.watched[Key("Zul'Farrak", "Gahz'rilla")]
        and not raids.watched[oldGhaz] and not raids.watched[untrackedZulBoss]
        and raids.watched[Key("The Nexus", "Frozen Commander")] and raids.watched["raid:673"]
        and not raids.watched[oldCommander] and not raids.watched[removed],
        "Migration must rename encounters, preserve raid choices and remove untracked bosses.")
    local supported = {}
    for _, category in ipairs(Data.GetEncounterCatalog()) do
        for _, boss in ipairs(category.bosses) do supported[boss.key] = true end
    end
    for key in pairs(raids.watched) do
        assert(supported[key], "Migrated selections must resolve to selectable encounters: " .. key)
    end
    local brokenWatchlist = { [oldCommander] = true }
    local broken = { schemaVersion = 47, settings = { ui = { raids = {
        watched = brokenWatchlist, presets = { Broken = { [oldPair] = false } },
    } } } }
    assert(not pcall(environment.Ashoholic.Schema.Migrate, broken))
    assert(broken.schemaVersion == 47 and broken.settings.ui.raids.watched == brokenWatchlist
        and brokenWatchlist[oldCommander], "Invalid presets must not partially migrate the watchlist.")

    -- Both spellings occur in the companion's normal/heroic encounter rows.
    for canonical, alternate in pairs({
        ["Gahz'rilla"] = "Ghaz'rilla",
        ["Ormorok the Tree-Shaper"] = "Ormrok the Tree-Shaper",
        ["Overlord Tyrannus"] = "Overlrod Tyrannus",
    }) do
        Data.SetLiveDungeonTracker({ name = "Test", zone = "Test", bosses = { [alternate] = true } })
        assert(Data.IsLiveDungeonBossSlayed(canonical), "An Ebonhold spelling variant must match its boss.")
        Data.SetLiveDungeonTracker({ name = "Test", zone = "Test",
            bosses = { [alternate:upper()] = true } })
        assert(Data.IsLiveDungeonBossSlayed(canonical), "Spelling aliases must also ignore capitalization.")
        assert(Data.IsLiveDungeonBossObserved(canonical), "Live roster membership must use the same aliases.")
        Data.SetLiveDungeonTracker({ name = "Test", zone = "Test",
            bosses = { [canonical] = false, [alternate:upper()] = true } })
        assert(not Data.IsLiveDungeonBossSlayed(canonical), "Conflicting variants must not claim a kill.")
    end
    Data.SetLiveDungeonTracker({ name = "The Deadmines", zone = "The Deadmines", bosses = {
        ["Rhahk'Zor"] = true, ["  MR.   SMITE  "] = true, ["Sneed"] = false,
    } })
    assert(Data.IsLiveDungeonBossSlayed("Rhahk'zor"), "Boss matching must ignore capitalization.")
    assert(Data.IsLiveDungeonBossSlayed("Mr. Smite"), "Boss matching must normalize whitespace.")
    assert(not Data.IsLiveDungeonBossSlayed("Sneed"), "An alive boss must remain tracked.")
    assert(Data.IsLiveDungeonBossObserved("Sneed"), "Alive bosses must remain in the live roster.")
    assert(Data.IsLiveDungeonBossObserved("Rhahk'zor"), "Roster membership must ignore capitalization.")
    assert(not Data.IsLiveDungeonBossObserved("Gilnid"), "Absent bosses must not enter the live roster.")
    assert(not Data.IsLiveDungeonBossSlayed("Rhahkzor"), "Punctuation must remain significant.")
    assert(not Data.IsLiveDungeonBossSlayed("Smite"), "Partial names must not match.")
    for _, duplicateDead in ipairs({ true, false }) do
        Data.SetLiveDungeonTracker({ name = "The Deadmines", zone = "The Deadmines", bosses = {
            ["Rhahk'Zor"] = true, [" RHAHK'ZOR "] = duplicateDead,
        } })
        assert(not Data.IsLiveDungeonBossSlayed("Rhahk'zor"),
            "Duplicate normalized names must not claim a kill, even when their states agree.")
        assert(not Data.IsLiveDungeonBossObserved("Rhahk'zor"), "Ambiguous roster matches must remain unknown.")
    end
    Data.SetLiveDungeonTracker(nil)
    assert(not Data.IsLiveDungeonBossObserved("Sneed"), "Clearing the tracker must clear live roster membership.")
end
assert(environment.AshoholicDB.schemaVersion == environment.Ashoholic.Schema.VERSION)
assert(Character("Legacy").raids.lockedUntil[673] == 1050)
Fire("PLAYER_LOGIN")
assert(environment.AshoholicDB.accounts.account.realms.Realm.Main == nil)
identityReady = true
Tick(1)
assert(raidInfoRequests == 1, "Login must request Dungeon Info without opening Raid Info")
assert(Character("Main").raids.lockedUntil[673] == 1010)
assert(Character("Main").raids.lockedUntil[674] == 1020)

Send("673:40;674:0;")
assert(Character("Main").raids.lockedUntil[673] == 1040)
assert(Character("Main").raids.lockedUntil[674] == nil)
Send("673:40;invalid")
assert(#errors == 0 and Character("Main").raids.lockedUntil[673] == 1040)
Send("@BEEF\t001/002\t673:")
Send("@BEEF\t002/003\t40")
assert(#errors == 0 and Character("Main").raids.lockedUntil[673] == 1040)
Send("@BABE\t001/002\t673:")
Send("future raid layout")
Send("@BABE\t002/002\t45")
assert(#errors == 0 and Character("Main").raids.lockedUntil[673] == 1045)
Send("@FACE\t001/002\t673:")
Send("673:50")
Send("@FACE\t002/002\t10")
assert(Character("Main").raids.lockedUntil[673] == 1050)
Send("")
assert(next(Character("Main").raids.lockedUntil) == nil)
Send("673:40")

Data.SaveCharacterBasics("Realm", "Available", {
    guid = "available-guid", class = "MAGE", level = 80, gold = 0, location = "Dalaran",
})
Data.SaveCharacterRaids("Realm", "Available", "available-guid", { lockedUntil = {}, updatedAt = clock })
Data.SaveCharacterBasics("Realm", "Unknown", {
    guid = "unknown-guid", class = "MAGE", level = 80, gold = 0, location = "Dalaran",
})
local copy = Character("Main")
copy.raids.lockedUntil[673] = 9999
assert(Character("Main").raids.lockedUntil[673] == 1040)

local raidKey = "raid:673"
local dungeonKey = "dungeon:12:Utgarde Keep:Prince Keleseth"
assert(stockadeWardKey, "Dextren Ward must be selectable in the Stockade watchlist.")
Data.SaveEncounterWatchlist({ [raidKey] = true, [dungeonKey] = true, [stockadeWardKey] = true })
local watched = Data.GetEncounterWatchlist()
watched[raidKey] = nil
assert(Data.GetEncounterWatchlist()[raidKey])
Data.Initialize()
assert(Data.GetEncounterWatchlist()[raidKey] and Data.GetEncounterWatchlist()[dungeonKey])
assert(Data.GetEncounterWatchlist()[stockadeWardKey], "Dextren Ward's watchlist selection must survive reload.")
Data.SaveEncounterWatchlist({})
assert(next(Data.GetEncounterWatchlist()) == nil)
Data.SaveEncounterPresets({ Weekly = { [raidKey] = true, [dungeonKey] = true } })
local presets = Data.GetEncounterPresets()
presets.Weekly[raidKey] = nil
assert(Data.GetEncounterPresets().Weekly[raidKey])
Data.Initialize()
assert(Data.GetEncounterPresets().Weekly[dungeonKey])
assert(not pcall(Data.SaveEncounterPresets, { ["bad|name"] = {} }))
assert(not pcall(Data.SaveEncounterPresets, { Weekly = { [raidKey] = false } }))
assert(Data.GetEncounterPresets().Weekly[raidKey])

-- A Dungeon Info reply must be complete before either scope is saved.
Fire("CHAT_MSG_ADDON", "AAM0x9", "1298\t@CAFE\t001/002\t10|60|Utgarde Keep~60~0|")
assert(Character("Main").dungeons == nil)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1298\t@CAFE\t002/002\tUtgarde Keep~1~3~0|1")
local dungeon = Character("Main").dungeons
assert(dungeon.held and dungeon.entries[1].name == "Utgarde Keep"
    and dungeon.entries[1].dead == 1 and dungeon.entries[1].total == 3)
local account = Data.GetRoster()[1]
assert(account.dungeonHour.cap == 10 and account.dungeonHour.entries[1].endsAt == 1060)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1298\t10|60|bad~x~0||1")
assert(#errors == 0 and Character("Main").dungeons.entries[1].dead == 1)

-- Full sync carries both observations without changing their timestamps.
local packet = Data.ExportCurrentAccount()
packet.accountId = "other-account"
Data.ImportAccount(packet)
local imported
for _, entry in ipairs(Data.GetRoster()) do
    if entry.id == "other-account" then imported = entry end
end
assert(imported and imported.dungeonHour.entries[1].endsAt == 1060)
local importedMain
for _, character in ipairs(imported.characters) do
    if character.name == "Main" then importedMain = character end
end
assert(importedMain and importedMain.dungeons.entries[1].dead == 1)
local version44Packet = Data.ExportCurrentAccount()
version44Packet.accountId, version44Packet.schemaVersion = "schema-44-account", 44
Data.ImportAccount(version44Packet)
local foundVersion44
for _, entry in ipairs(Data.GetRoster()) do
    if entry.id == "schema-44-account" then foundVersion44 = entry end
end
assert(foundVersion44, "Full sync from schema 44 must remain importable.")

local mask = {}
for index, category in ipairs(Data.Schema.SYNC_CATEGORIES) do
    mask[index] = category.key == "raids" and "1" or "0"
end
local selected = Data.ExportCurrentAccount(table.concat(mask))
assert(selected.account.dungeonHour and selected.account.realms.Realm.Main.dungeons)
local excludedMask = {}
for index, category in ipairs(Data.Schema.SYNC_CATEGORIES) do
    excludedMask[index] = category.key == "basics" and "1" or "0"
end
local excluded = Data.ExportCurrentAccount(table.concat(excludedMask))
assert(not excluded.account.dungeonHour and not excluded.account.realms.Realm.Main.dungeons)

local legacyPacket = Data.ExportCurrentAccount()
legacyPacket.accountId, legacyPacket.schemaVersion = "schema-33-account", 33
legacyPacket.account.dungeonHour = nil
legacyPacket.account.realms.Realm.Main.dungeons = nil
Data.ImportAccount(legacyPacket)
local previousPacket = Data.ExportCurrentAccount()
previousPacket.accountId, previousPacket.schemaVersion = "schema-34-account", 34
Data.ImportAccount(previousPacket)
local previousAccount
for _, entry in ipairs(Data.GetRoster()) do
    if entry.id == "schema-34-account" then previousAccount = entry end
end
assert(previousAccount and previousAccount.dungeonHour.entries[1].endsAt == 1060)
local previousMain
for _, character in ipairs(previousAccount.characters) do
    if character.name == "Main" then previousMain = character end
end
assert(previousMain and previousMain.dungeons.entries[1].dead == 1)

local older = {
    cap = 1, entries = {}, updatedAt = clock - 1,
}
local oldSaves = { entries = {}, updatedAt = clock - 1 }
Data.SaveDungeonInfo("Realm", "Main", "main-guid", older, oldSaves)
assert(Character("Main").dungeons.entries[1].dead == 1)
assert(Data.GetRoster()[1].dungeonHour.cap == 10)

-- A newer observation of one scope must not overwrite the other scope.
Data.SaveDungeonInfo("Realm", "Main", "main-guid",
    { cap = 11, entries = {}, updatedAt = clock + 1 }, oldSaves)
assert(Data.GetRoster()[1].dungeonHour.cap == 11 and Character("Main").dungeons.entries[1].dead == 1)
Data.SaveDungeonInfo("Realm", "Main", "main-guid", older,
    { entries = {}, updatedAt = clock + 1 })
assert(Data.GetRoster()[1].dungeonHour.cap == 11 and #Character("Main").dungeons.entries == 0)

-- Older servers omit the limit flag; unknown map names and empty lists are valid.
clock = clock + 2
Fire("CHAT_MSG_ADDON", "AAM0x9", "1298\t10|0||")
assert(Character("Main").dungeons.held == nil and #Character("Main").dungeons.entries == 0)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1298\t10|0|~60~0|~1~0~0|0")
assert(Character("Main").dungeons.held == false and Character("Main").dungeons.entries[1].name == nil)

-- Reset messages share one request. The old observation remains until reply.
Fire("CHAT_MSG_SYSTEM", "The Stockade cannot be reset.")
Fire("CHAT_MSG_SYSTEM", "The Stockade has been reset!")
Fire("CHAT_MSG_SAY", "The Stockade has been reset.")
assert(raidInfoRequests == 1)
Fire("CHAT_MSG_SYSTEM", "The Stockade has been reset.")
Tick(0.6)
Fire("CHAT_MSG_SYSTEM", "Gnomeregan has been reset.")
Tick(0.6)
assert(raidInfoRequests == 1 and #Character("Main").dungeons.entries == 1)
Tick(3.8)
assert(raidInfoRequests == 2 and #Character("Main").dungeons.entries == 1)
Tick(2)
assert(raidInfoRequests == 2)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1298\t10|60|The Stockade~60~1||1")
assert(#Character("Main").dungeons.entries == 0 and #Data.GetRoster()[1].dungeonHour.entries == 1)

-- Dungeon entry, tracker progress and exit refresh without opening Raid Info.
-- Repeated tracker replies and raid activity do not cause repeated requests.
instanceType = "party"
Fire("PLAYER_ENTERING_WORLD")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~0~0")
Tick(1)
assert(raidInfoRequests == 2, "Requests must respect the five-second cooldown")
Tick(2)
assert(raidInfoRequests == 3)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~0~0")
Tick(5)
assert(raidInfoRequests == 3, "Unchanged tracker replies must not request refresh")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~1~0")
Tick(1)
assert(raidInfoRequests == 4, "Boss progress must request a fresh Dungeon Info reply")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1298\t10|60|The Stockade~60~0|The Stockade~1~5~0|1")
assert(Character("Main").dungeons.entries[1].dead == 1)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tTest Raid|1|0|0|0|0|0|0|Boss~1~0")
Tick(5)
assert(raidInfoRequests == 4, "Raid tracker updates must not request Dungeon Info")
instanceType = "none"
Fire("PLAYER_ENTERING_WORLD")
Tick(1)
assert(raidInfoRequests == 5, "Leaving a dungeon must request a fresh reply")
Fire("PLAYER_ENTERING_WORLD")
Tick(5)
assert(raidInfoRequests == 5, "Unrelated world transitions must not request a refresh")

-- A chunked tracker update must be complete, and malformed or repeated
-- updates must not schedule requests. Boss bursts still respect the cooldown.
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\t@ABCD\t001/002\tThe Stockade|0|0|0|0|0|0|0|")
Tick(1)
assert(raidInfoRequests == 5)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\t@ABCD\t002/002\tBoss~0~0")
Tick(4)
assert(raidInfoRequests == 6)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~bad~0")
Tick(1)
assert(raidInfoRequests == 6)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~1~0")
Tick(1)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|1|0|0|0|0|Boss~1~0")
Tick(3)
assert(raidInfoRequests == 7, "Rapid boss updates must coalesce into one delayed refresh")
Tick(5)
assert(raidInfoRequests == 7)

-- Individual deaths are live only; partial, ambiguous and stale replies cannot
-- claim a kill, and leaving or a hide/raid reply clears the observation.
instanceType = "party"
Fire("PLAYER_ENTERING_WORLD")
local currentName, currentKind = Data.GetCurrentInstance()
assert(currentName == "The Stockade" and currentKind == "party")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~1~0;Alive~0~0")
local liveName, liveZone = Data.GetLiveDungeonName()
assert(liveName == "The Stockade" and liveZone == "The Stockade")
assert(Data.IsLiveDungeonBossSlayed("Boss") and not Data.IsLiveDungeonBossSlayed("Alive"))
assert(not Data.ExportCurrentAccount().account.liveDungeonTracker)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0| Boss ~1~0")
assert(Data.IsLiveDungeonBossSlayed("Boss"), "Tracker names may include surrounding spaces.")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~1~0; Boss ~0~0")
assert(not Data.IsLiveDungeonBossSlayed("Boss"), "Duplicate trimmed names must remain ambiguous.")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~1~0;Boss~0~0")
assert(not Data.IsLiveDungeonBossSlayed("Boss"))
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~1~0")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~bad~0")
assert(Data.IsLiveDungeonBossSlayed("Boss") and #errors == 0)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~1~0")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\t@invalid")
assert(Data.IsLiveDungeonBossSlayed("Boss") and #errors == 0)
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~1~0")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\t")
assert(not Data.GetLiveDungeonName())
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~1~0")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tTest Raid|1|0|0|0|0|0|0|Boss~1~0")
assert(not Data.GetLiveDungeonName())
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\t@1234\t001/002\tThe Stockade|0|0|0|0|0|0|0|")
Fire("PLAYER_ENTERING_WORLD")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\t@1234\t002/002\tBoss~1~0")
assert(not Data.GetLiveDungeonName(), "A pre-zone partial reply must not apply after zoning.")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~1~0")
instanceType = "none"
Fire("PLAYER_ENTERING_WORLD")
assert(not Data.GetLiveDungeonName())
assert(not Data.GetCurrentInstance(), "Leaving must clear the current instance.")
Fire("CHAT_MSG_ADDON", "AAM0x9", "1293\tThe Stockade|0|0|0|0|0|0|0|Boss~1~0")
assert(not Data.GetLiveDungeonName(), "A late reply outside a dungeon must not apply.")
instanceType, instanceName = "raid", "Test Raid"
Fire("ZONE_CHANGED_NEW_AREA")
currentName, currentKind = Data.GetCurrentInstance()
assert(currentName == "Test Raid" and currentKind == "raid")
instanceType = "none"
Fire("ZONE_CHANGED_NEW_AREA")
assert(not Data.GetCurrentInstance(), "Zone changes must clear the focused raid.")

-- Historical kills survive zoning, but never override fresh alive sightings or resets.
do
    local monastery, deadmines = "Scarlet Monastery", "Deadmines"
    local seenAt = clock
    Data.SetLiveDungeonTracker({ name = monastery, zone = monastery, bosses = {
        ["Interrogator Vishas"] = true, ["Bloodmage Thalnos"] = true,
    } })
    Data.SetLiveDungeonTracker(nil)
    assert(not Data.IsLiveDungeonBossSlayed("Interrogator Vishas"))
    assert(Data.GetDungeonBossLastSeen(monastery, "Interrogator Vishas") == seenAt,
        "Leaving must retain the original observation time, separate from live status.")

    clock = clock + 1
    Data.SetLiveDungeonTracker({ name = deadmines, zone = deadmines, bosses = { ["Rhahk'Zor"] = true } })
    assert(Data.GetDungeonBossLastSeen("The Deadmines", "Rhahk'zor", deadmines) == clock,
        "Historical sightings must support instance aliases and normalized boss names.")
    assert(Data.GetDungeonBossLastSeen(monastery, "Bloodmage Thalnos") == seenAt,
        "Visiting another dungeon must not erase prior sightings.")

    Data.SetLiveDungeonTracker({ name = monastery, zone = monastery, bosses = { ["Herod"] = true } })
    Data.SetLiveDungeonTracker(nil)
    assert(Data.GetDungeonBossLastSeen(monastery, "Interrogator Vishas") == seenAt
        and Data.GetDungeonBossLastSeen(monastery, "Herod") == clock,
        "Different wings must retain separate historical sightings.")
    Data.SetLiveDungeonTracker({ name = monastery, zone = monastery, bosses = {
        ["INTERROGATOR VISHAS"] = false, ["Bloodmage Thalnos"] = true,
    } })
    Data.SetLiveDungeonTracker(nil)
    assert(not Data.GetDungeonBossLastSeen(monastery, "Interrogator Vishas")
        and Data.GetDungeonBossLastSeen(monastery, "Bloodmage Thalnos") == clock,
        "A fresh alive report must remove a remembered kill without erasing other bosses.")

    local zul = "Zul'Farrak"
    Data.SetLiveDungeonTracker({ name = zul, zone = zul, bosses = { ["Ghaz'rilla"] = true } })
    assert(Data.GetDungeonBossLastSeen(zul, "Gahz'rilla") == clock)
    Data.SetLiveDungeonTracker({ name = zul, zone = zul, bosses = { ["Gahz'rilla"] = false } })
    assert(not Data.GetDungeonBossLastSeen(zul, "Gahz'rilla"),
        "An alive report using another spelling must clear the old kill.")
    Data.SetLiveDungeonTracker({ name = zul, zone = zul, bosses = {
        ["Gahz'rilla"] = true, ["Ghaz'rilla"] = false,
    } })
    assert(not Data.GetDungeonBossLastSeen(zul, "Gahz'rilla"),
        "Conflicting spelling aliases must not create historical kills.")

    Data.SetLiveDungeonTracker({ name = deadmines, zone = deadmines, bosses = {
        ["Rhahk'Zor"] = true, [" RHAHK'ZOR "] = true,
    } })
    assert(not Data.GetDungeonBossLastSeen("The Deadmines", "Rhahk'zor", deadmines),
        "Ambiguous normalized names must clear, not preserve, an older historical kill.")
    Data.SetLiveDungeonTracker({ name = deadmines, zone = deadmines, bosses = { ["Rhahk'Zor"] = true } })
    Fire("CHAT_MSG_SYSTEM", monastery .. " cannot be reset.")
    Fire("CHAT_MSG_SYSTEM", monastery .. " has been reset!")
    Fire("CHAT_MSG_SAY", monastery .. " has been reset.")
    assert(Data.GetDungeonBossLastSeen(monastery, "Bloodmage Thalnos") == clock,
        "Failed resets, malformed notices and other channels must not clear history.")
    Fire("CHAT_MSG_SYSTEM", monastery .. " has been reset.")
    assert(not Data.GetDungeonBossLastSeen(monastery, "Bloodmage Thalnos")
        and not Data.GetDungeonBossLastSeen(monastery, "Herod"),
        "A confirmed reset must clear every wing of that dungeon.")
    assert(Data.GetDungeonBossLastSeen("The Deadmines", "Rhahk'zor", deadmines) == clock,
        "Resetting one dungeon must not erase another dungeon's history.")
    Fire("CHAT_MSG_SYSTEM", deadmines .. " has been reset.")
    assert(not Data.GetLiveDungeonName()
        and not Data.GetDungeonBossLastSeen("The Deadmines", "Rhahk'zor", deadmines),
        "A reset must invalidate both live and historical observations of that dungeon.")
end
print("Live raid collector and watchlist checks passed.")
