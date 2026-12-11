-- Soul Ash Well (owner, 2026-12-01): replaces the milestone bar at the top of the Soul Ash tree.
--
--   * a well at the centre of the tree fills with the Soul Ashes the account has earned
--     (lifetime, prestige-burned included: the same count as the infinite-node lock);
--   * its five gems are the old milestones, each one still granting its reward;
--   * the ten infinite nodes stand on rings around it (TalentDatabase.lua): the inner ring
--     (tier I, Bastion, Harvest, Craftsmanship) is joined to the well by a beam, gold once the
--     well is full, grey before;
--   * behind everything, one hairline thread per class runs from the well to the class hub, a
--     short beam in the class colour marking where it leaves; gold when the class is at class
--     level 90 (its class nodes can be bought), grey otherwise. Once the well is full a small
--     light glides along each thread (the owner's one accepted animation: the tier links stay
--     static, "retire l'animation").
--
-- A module of its own: skillTree.lua sits close to Lua's 200-locals cap. skillTree.lua calls
-- W.Create(api) while it builds the tree and W.Refresh() whenever the ashes change.
local L, T = ProjectEbonhold.L, ProjectEbonhold.T
local FormatThousands = ProjectEbonhold.FormatThousands or function(n) return tostring(n) end

ProjectEbonhold.SkillTree = ProjectEbonhold.SkillTree or {}
local W = {}
ProjectEbonhold.SkillTree.Well = W

local CENTER_X, CENTER_Y = -30, -37        -- node space: the centre of the rings (TalentDatabase.lua)
local RADIUS = 38                        -- node units
local INNER = { 32000, 32001, 30000, 31990, 30112 }   -- the ring the well opens
local STUB_LENGTH = 190                  -- node units of class colour where a thread leaves
local STUB_STEPS = 8
local THREAD_STEP = 160                  -- canvas units per thread piece (small boxes cull well)

local ASSET = "Interface\\AddOns\\ProjectEbonhold\\assets\\"
local GOLD = { 1, 0.77, 0.35 }

local api            -- { canvas, toCanvas, makeLine, cull, nodeCenter } from skillTree.lua
local frame          -- the well itself
local gems = {}
local beams = {}     -- [i] = { core, glow }
local threads = {}   -- [classId] = { pieces = {}, glow = {}, stub = {}, light, x1, y1, x2, y2, rgb }
local light = { on = false }

-- ---------------------------------------------------------------------------
-- Ashes and milestones
-- ---------------------------------------------------------------------------
local function milestoneList()
    local out = {}
    for i, m in ipairs(ProjectEbonhold.SoulAshesMilestones or {}) do
        if type(m) == "table" then out[i] = { ashes = m.soulAshes or 0, spellID = m.spellID }
        else out[i] = { ashes = m or 0 } end
    end
    return out
end

local function earnedAshes()
    local IT = ProjectEbonhold.SkillTree.InfiniteTiers
    return math.max(IT and IT.lifetimeAshes or 0, ProjectEbonhold.totalCommittedSoulAshes or 0)
end

-- Milestones reached and the fill, the gems evenly spaced: the fill crosses each gap in
-- proportion to the ashes between its two milestones (1 M and 215 M are far apart).
local function progress()
    local list = milestoneList()
    local earned = earnedAshes()
    local reached, prev = 0, 0
    for i, m in ipairs(list) do
        if earned >= m.ashes then reached, prev = i, m.ashes else break end
    end
    if #list == 0 then return 0, 1, list end
    if reached >= #list then return reached, 1, list end
    local nextAshes = list[reached + 1].ashes
    local seg = nextAshes > prev and (earned - prev) / (nextAshes - prev) or 0
    return reached, (reached + math.max(0, math.min(1, seg))) / #list, list
end

local function isFull()
    local reached, _, list = progress()
    return #list > 0 and reached >= #list
end

-- ---------------------------------------------------------------------------
-- Tooltips
-- ---------------------------------------------------------------------------
local function wellTooltip(self)
    local reached, _, list = progress()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L["Soul Ash Well"], 1, 1, 1)
    -- Label left, count right, no "/ 215,000,000" (owner, 2026-12-01: "impossible à lire la quantité",
    -- "pas besoin de mettre X/215000000"); the next-milestone line below gives the next target.
    GameTooltip:AddDoubleLine(L["Soul Ashes earned"],
        FormatThousands(earnedAshes()) .. " |TInterface\\Icons\\inv_soulash:14:14:0:0|t", 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddLine(T("Milestones reached: {reached} / {count}", { reached = reached, count = #list }), 1, 1, 1)
    local nextM = list[reached + 1]
    if nextM then
        local reward = nextM.spellID and GetSpellInfo(nextM.spellID)
        if reward then
            GameTooltip:AddLine(T("Next: {reward} at {ashes} Soul Ashes.",
                { reward = reward, ashes = FormatThousands(nextM.ashes) }), 1, 1, 1, true)
        end
        GameTooltip:AddLine(L["When the well is full, the infinite nodes around it awaken."], 0.63, 0.63, 0.63, true)
    else
        GameTooltip:AddLine(L["The well is full: the infinite nodes around it are open."], 0.1, 1, 0.1, true)
    end
    GameTooltip:Show()
end

local function gemTooltip(self)
    local m = milestoneList()[self.index]
    if not m then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if m.spellID then GameTooltip:SetHyperlink("spell:" .. m.spellID) end
    GameTooltip:AddLine(FormatThousands(m.ashes) .. " |TInterface\\Icons\\inv_soulash:14:14:0:0|t", 1, 0.82, 0)
    GameTooltip:Show()
end

-- ---------------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------------
local function wellCenter()
    local x, y = api.toCanvas(CENTER_X, CENTER_Y)
    -- infinite nodes are centred 14 right / 9 down of their grid point (skillTree.lua CreateNodes)
    return x + 14, y - 9
end

local function canvasRadius(r)
    local x0 = api.toCanvas(CENTER_X, CENTER_Y)
    local x1 = api.toCanvas(CENTER_X + r, CENTER_Y)
    return x1 - x0
end

local function line(x1, y1, x2, y2, w, r, g, b, a, cull)
    local tex = api.makeLine(x1, y1, x2, y2, w)
    if not tex then return nil end
    tex:SetVertexColor(r, g, b, a)
    if cull then
        api.cull(tex, math.min(x1, x2), math.min(-y1, -y2), math.max(x1, x2), math.max(-y1, -y2))
    end
    return tex
end

local function classRGB(hub)
    local r, g, b = (hub.color or "ffffff"):match("(%x%x)(%x%x)(%x%x)")
    return { tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255 }
end

-- Threads first: skillTree.lua calls this before the links exist, so they draw under them.
local function createThreads(cx, cy, R)
    local tree = TalentDatabase and TalentDatabase[0]
    if not tree or not tree.classHubs then return end
    local stubLen = canvasRadius(STUB_LENGTH)
    for classId, hub in pairs(tree.classHubs) do
        local x2, y2 = api.toCanvas(hub.x, hub.y)
        local dx, dy = x2 - cx, y2 - cy
        local len = math.sqrt(dx * dx + dy * dy)
        if len > R then
            local ux, uy = dx / len, dy / len
            local x1, y1 = cx + ux * R, cy + uy * R
            local t = { pieces = {}, stub = {}, x1 = x1, y1 = y1, x2 = x2, y2 = y2, rgb = classRGB(hub) }
            -- the hairline, cut in short pieces so each one is culled with the view
            local n = math.max(1, math.ceil((len - R) / THREAD_STEP))
            for i = 0, n - 1 do
                local a, b = i / n, (i + 1) / n
                t.pieces[#t.pieces + 1] = line(x1 + (x2 - x1) * a, y1 + (y2 - y1) * a,
                    x1 + (x2 - x1) * b, y1 + (y2 - y1) * b, 1, 1, 1, 1, 1, true)
            end
            -- where it leaves: the class colour fading into the thread, same thickness
            for i = 0, STUB_STEPS - 1 do
                local a, b = stubLen * i / STUB_STEPS, stubLen * (i + 1) / STUB_STEPS
                local tex = line(x1 + ux * a, y1 + uy * a, x1 + ux * b, y1 + uy * b, 1,
                    t.rgb[1], t.rgb[2], t.rgb[3], 1, false)
                if tex then t.stub[#t.stub + 1] = { tex = tex, fade = (1 - i / STUB_STEPS) ^ 0.8 } end
            end
            -- the gliding light (canvas region: under every node)
            local lt = api.canvas:CreateTexture(nil, "BORDER")
            lt:SetTexture(ASSET .. "class_aura")
            lt:SetBlendMode("ADD")
            lt:Hide()
            t.light = lt
            t.phase = (classId * 0.137) % 1
            threads[classId] = t
        end
    end
end

local function createBeams(cx, cy, R)
    for i, nodeId in ipairs(INNER) do
        local nx, ny = api.nodeCenter(nodeId)
        if nx then
            local dx, dy = nx - cx, ny - cy
            local len = math.sqrt(dx * dx + dy * dy)
            if len > R then
                local x1, y1 = cx + dx / len * R, cy + dy / len * R
                beams[i] = {
                    glow = line(x1, y1, nx, ny, 9, GOLD[1], GOLD[2], GOLD[3], 0.3, false),
                    core = line(x1, y1, nx, ny, 3.5, 1, 0.94, 0.78, 0.9, false),
                }
            end
        end
    end
end

-- Look (owner, 2026-12-01: "pas très blizzlike" -> variant A of the review page, then "le border doit être plus fin
-- et utiliser celui des border"): the WotLK glyph window's sphere (Interface\Spellbook\UI-GlyphFrame), filled with
-- teal Soul Ash (the inv_soulash colour), inside the nodes' own ring thinned to a node's thickness (assets/well_ring*,
-- made from class_ring*); the glyph window's rune circle (UI-GlyphFrame-Glow) lights up behind it once full.
local GLYPH = "Interface\\Spellbook\\UI-GlyphFrame"
local GLYPH_GLOW = "Interface\\Spellbook\\UI-GlyphFrame-Glow"
local SPHERE_EMPTY = { 0.78125, 0.91015625, 0.69921875, 0.828125 }    -- Blizzard_GlyphUI GLYPH_SLOTS[0]
local SPHERE_ASH = { 0.130859375, 0.259765625, 0.87109375, 1 }        -- GLYPH_SLOTS[2], the silver-blue sphere
local SIGIL = { 0.015625, 0.71875, 0.041015625, 0.744140625 }         -- the rune circle of UI-GlyphFrame-Glow
local TEAL = { 0.42, 1, 0.92 }
local NODE_ORANGE = { 1.00, 0.70, 0.20 }                              -- COLOR_ORANGE of skillTree.lua (maxed node)

local function createWell(cx, cy, R)
    local f = CreateFrame("Frame", "skillTreeSoulAshWell", api.canvas)
    f:SetSize(R * 2, R * 2)
    f:SetPoint("CENTER", api.canvas, "TOPLEFT", cx, cy)
    f:EnableMouse(true)
    f:SetScript("OnEnter", wellTooltip)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- On the canvas itself, not the well frame: canvas regions draw under every node button,
    -- so the rune circle passes behind the icons around the well (owner, 2026-12-01).
    f.sigil = api.canvas:CreateTexture(nil, "BORDER")
    f.sigil:SetTexture(GLYPH_GLOW)
    f.sigil:SetTexCoord(unpack(SIGIL))
    f.sigil:SetBlendMode("ADD")
    f.sigil:SetVertexColor(0.30, 0.80, 0.85)
    f.sigil:SetSize(R * 2 * 2.5, R * 2 * 2.5)
    f.sigil:SetPoint("CENTER", api.canvas, "TOPLEFT", cx, cy)

    f.empty = f:CreateTexture(nil, "BORDER")
    f.empty:SetTexture(GLYPH)
    f.empty:SetTexCoord(unpack(SPHERE_EMPTY))
    f.empty:SetVertexColor(0.22, 0.24, 0.28)
    f.empty:SetSize(R * 2, R * 2)
    f.empty:SetPoint("CENTER", f, "CENTER", 0, 0)

    -- the liquid: the bottom part of the sphere, cut at the fill height (W.Refresh)
    f.inner = R
    f.liquid = f:CreateTexture(nil, "ARTWORK")
    f.liquid:SetTexture(GLYPH)
    f.liquid:SetVertexColor(TEAL[1], TEAL[2], TEAL[3])
    f.liquid:SetWidth(R * 2)
    f.liquid:SetPoint("BOTTOM", f, "CENTER", 0, -R)

    f.ring = f:CreateTexture(nil, "OVERLAY")
    f.ring:SetSize(R * 2 * 1.10, R * 2 * 1.10)
    f.ring:SetPoint("CENTER", f, "CENTER", 0, 0)

    -- one gem per milestone on the top arc of the ring: a small glyph sphere in a node ring
    local list = milestoneList()
    local n = #list
    local gs = math.max(8, R * 0.32)
    for i = 1, n do
        local deg = n > 1 and (150 - (i - 1) * 120 / (n - 1)) or 90
        local a = math.rad(deg)
        local gem = CreateFrame("Button", nil, f)
        gem:SetSize(gs, gs)
        gem:SetPoint("CENTER", f, "CENTER", math.cos(a) * R * 1.10, math.sin(a) * R * 1.10)
        gem:SetFrameLevel(f:GetFrameLevel() + 2)
        gem.index = i
        gem.fill = gem:CreateTexture(nil, "ARTWORK")
        gem.fill:SetTexture(GLYPH)
        gem.fill:SetSize(gs * 0.86, gs * 0.86)
        gem.fill:SetPoint("CENTER", gem, "CENTER", 0, 0)
        gem.rim = gem:CreateTexture(nil, "OVERLAY")
        gem.rim:SetSize(gs * 1.16, gs * 1.16)
        gem.rim:SetPoint("CENTER", gem, "CENTER", 0, 0)
        gem:SetScript("OnEnter", gemTooltip)
        gem:SetScript("OnLeave", function() GameTooltip:Hide() end)
        gems[i] = gem
    end
    frame = f
end

-- The light: one OnUpdate on a canvas child, so it only runs while the tree is on screen,
-- and only while the well is full. GetTime keeps it free of AnimationGroups (their float
-- clock froze the client past 2048 s, see MakeLinkTexture in skillTree.lua).
local LIGHT_INTERVAL = 1 / 40

-- The rune circle behind the full well turns slowly (owner, 2026-12-01: "fait animé l'effet du
-- cercle", opacity lowered to 0.5 the same evening). A 3.3.5 texture cannot rotate itself: its 4 texture coordinates are turned
-- around the centre of the sigil's rectangle in the atlas instead (the corners then sample the
-- atlas' transparent margin).
local SIGIL_TURN = 60        -- seconds per turn
local SIGIL_ALPHA = 0.5
local function turnSigil(tex, now)
    local l, r, t, b = SIGIL[1], SIGIL[2], SIGIL[3], SIGIL[4]
    local cu, cv, hu, hv = (l + r) / 2, (t + b) / 2, (r - l) / 2, (b - t) / 2
    local a = (now / SIGIL_TURN) % 1 * 2 * math.pi
    local c, s = math.cos(a), math.sin(a)
    local function uv(x, y) return cu + (x * c - y * s) * hu, cv + (x * s + y * c) * hv end
    local ulx, uly = uv(-1, -1)
    local llx, lly = uv(-1, 1)
    local urx, ury = uv(1, -1)
    local lrx, lry = uv(1, 1)
    tex:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
end

local function lightUpdate(self, elapsed)
    self.acc = (self.acc or 0) + elapsed
    if self.acc < LIGHT_INTERVAL then return end
    self.acc = 0
    local now = GetTime()
    if frame and frame.sigil then turnSigil(frame.sigil, now) end
    for _, t in pairs(threads) do
        local period = t.lit and 4.2 or 6.5
        local p = (now / period + t.phase) % 1
        local fade = math.sin(math.pi * p)
        t.light:SetPoint("CENTER", api.canvas, "TOPLEFT", t.x1 + (t.x2 - t.x1) * p, t.y1 + (t.y2 - t.y1) * p)
        t.light:SetAlpha((t.lit and 0.85 or 0.35) * fade)
    end
end

local function setLight(on)
    if light.on == on then return end
    light.on = on
    for _, t in pairs(threads) do
        if on then t.light:Show() else t.light:Hide() end
    end
    light.driver:SetScript("OnUpdate", on and lightUpdate or nil)
end

-- api.canvas, api.toCanvas(x, y), api.makeLine(x1, y1, x2, y2, w) -> texture on the canvas,
-- api.cull(obj, x0, d0, x1, d1), api.nodeCenter(nodeId) -> cx, cy. Called once the nodes exist
-- and before the links are drawn.
function W.Create(a)
    if frame then return end
    api = a
    local cx, cy = wellCenter()
    local R = canvasRadius(RADIUS)
    createThreads(cx, cy, R)
    createBeams(cx, cy, R)
    createWell(cx, cy, R)
    light.driver = CreateFrame("Frame", nil, api.canvas)
    light.driver:SetSize(1, 1)
    light.driver:SetPoint("TOPLEFT")
    local CT = ProjectEbonhold.ClassTree
    if CT and CT.RefreshHubs then hooksecurefunc(CT, "RefreshHubs", W.Refresh) end
    W.Refresh()
end

function W.Refresh()
    if not frame then return end
    local reached, fill = progress()
    local full = isFull()
    local f = frame

    -- the liquid: the bottom `fill` of the sphere
    local R = f.inner
    local h = R * 2 * fill
    if h < 0.5 then
        f.liquid:Hide()
    else
        local l, r, t, b = unpack(SPHERE_ASH)
        f.liquid:Show()
        f.liquid:SetHeight(h)
        f.liquid:SetTexCoord(l, r, b - (b - t) * fill, b)
    end
    -- the ring reads like a node's: grey while the well fills, the maxed-node orange once full
    if full then
        f.ring:SetTexture(ASSET .. "well_ring")
        f.ring:SetVertexColor(NODE_ORANGE[1], NODE_ORANGE[2], NODE_ORANGE[3])
        f.sigil:Show(); f.sigil:SetAlpha(SIGIL_ALPHA)
    else
        f.ring:SetTexture(ASSET .. "well_ring_grey")
        f.ring:SetVertexColor(1, 1, 1)
        f.sigil:Hide()
    end

    for i, gem in ipairs(gems) do
        if i <= reached then
            gem.fill:SetTexCoord(unpack(SPHERE_ASH))
            gem.fill:SetVertexColor(TEAL[1], TEAL[2], TEAL[3])
            gem.rim:SetTexture(ASSET .. "class_ring")
            gem.rim:SetVertexColor(NODE_ORANGE[1], NODE_ORANGE[2], NODE_ORANGE[3])
        else
            gem.fill:SetTexCoord(unpack(SPHERE_EMPTY))
            gem.fill:SetVertexColor(0.45, 0.45, 0.5)
            gem.rim:SetTexture(ASSET .. "class_ring_grey")
            gem.rim:SetVertexColor(1, 1, 1)
        end
    end

    for _, b in pairs(beams) do
        if full then
            if b.glow then b.glow:Show() end
            if b.core then b.core:SetVertexColor(1, 0.94, 0.78, 0.9) end
        else
            if b.glow then b.glow:Hide() end
            if b.core then b.core:SetVertexColor(0.55, 0.59, 0.69, 0.5) end
        end
    end

    local IT = ProjectEbonhold.SkillTree.InfiniteTiers
    for classId, t in pairs(threads) do
        local lit = full and IT and IT.ClassMaxed(classId)
        t.lit = lit
        for _, p in ipairs(t.pieces) do
            if lit then p:SetVertexColor(1, 0.93, 0.75, 0.59) else p:SetVertexColor(0.69, 0.73, 0.82, 0.22) end
        end
        for _, s in ipairs(t.stub) do
            s.tex:SetVertexColor(t.rgb[1], t.rgb[2], t.rgb[3], (lit and 0.75 or 0.41) * s.fade)
        end
        local size = lit and 18 or 13
        t.light:SetSize(size, size)
        if lit then t.light:SetVertexColor(1, 0.78, 0.43) else t.light:SetVertexColor(0.75, 0.78, 0.88) end
    end
    setLight(full)
end
