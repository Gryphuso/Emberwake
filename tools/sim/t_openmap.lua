dofile(SIM .. "/lib.lua")
local function section(t) print("== " .. t) end
local function near(a, b, eps) return type(a) == "number" and math.abs(a - b) <= (eps or 0.02) end

-- OpenMap's public API, as a stand-in: a stitched world (0..1) with a few zones side by side
local RECTS = {
    [12] = { 0.50, 0.60, 0.54, 0.63 },    -- Elwynn Forest
    [40] = { 0.46, 0.62, 0.50, 0.65 },    -- Westfall, just west of it
    [10] = { 0.50, 0.63, 0.54, 0.66 },    -- Duskwood, just south
    [1]  = { 0.10, 0.10, 0.14, 0.13 },    -- Dun Morogh, far away (in this stand-in)
    [13] = { 0.40, 0.20, 0.70, 0.80 },    -- the continent
}
STITCHED, VIEW, CURSOR, OM_CB = true, { u = 0.52, v = 0.615, zoom = 2 }, nil, {}
local function makeAPI()
    OpenMapAPI = {
        major = 1, version = 4,
        IsStitched = function() return STITCHED end,
        GetView = function() if STITCHED then return VIEW.u, VIEW.v, VIEW.zoom end end,
        WorldFromMap = function(m, x, y)
            local r = RECTS[m]
            if not r then return end
            return r[1] + x * (r[3] - r[1]), r[2] + y * (r[4] - r[2])
        end,
        CursorPosition = function() if CURSOR then return CURSOR[1], CURSOR[2] end end,
        MapAt = function(u, v)
            for _, m in ipairs({ 12, 40, 10, 1, 13 }) do
                local r = RECTS[m]
                if u >= r[1] and u <= r[3] and v >= r[2] and v <= r[4] then return m end
            end
        end,
        RegisterCallback = function(owner, event, fn) OM_CB[event] = fn end,
    }
end

local function zones(ns) local n = {} for m in pairs(ns.WorldZones()) do n[#n + 1] = m end table.sort(n) return table.concat(n, ",") end
local function framesOf(ns, m) local z = ns.WorldZones()[m] return z and z.frames or {} end
local function shownShare(ns, m)
    local f = framesOf(ns, m)[1]
    if not f then return nil end
    if not f:IsShown() then return 0 end
    return f:GetAlpha() / (f.qrAlpha or 1)
end
local function openMap(m) WorldMapFrame._mapID = m; WorldMapFrame:Hide(); WorldMapFrame:Show() end

local ns
local function start()
    makeAPI()
    MAPS = { [12] = { "Elwynn Forest", 3, 13 }, [40] = { "Westfall", 3, 13 }, [10] = { "Duskwood", 3, 13 },
             [1] = { "Dun Morogh", 3, 13 }, [13] = { "Eastern Kingdoms", 2, 947 } }
    ns = boot({ level = 12 })
    STITCHED, VIEW, CURSOR, OM_CB = true, { u = 0.52, v = 0.615, zoom = 2 }, nil, OM_CB
    ns.HookOpenMap()
end
start()
local have = {}
for _, m in ipairs({ 12, 40, 10, 1 }) do
    local n = 0
    for _, s in ipairs(ns.mapIndex[m] or {}) do if s.state then n = n + 1 end end
    have[m] = n
end
check(have[12] > 0 and have[40] > 0 and have[10] > 0 and have[1] > 0,
    ("test set-up: markers in every zone (Elwynn %d, Westfall %d, Duskwood %d, Dun Morogh %d)"):format(have[12], have[40], have[10], have[1]))

---------------------------------------------------------------------------
section("zoomed out on OpenMap's map: every zone's markers on the map already, none seen")
openMap(13); ADVANCE(0.2)
check(ns.OpenMapActive() == true, "OpenMap is seen as stitched")
check(zones(ns) == "1,10,12,40", "every zone's markers put on the map (so none waits to load later): " .. zones(ns))
do
    local seen
    for m in pairs(ns.WorldZones()) do if (shownShare(ns, m) or 0) > 0 then seen = m end end
    check(not seen, "and none of them seen: " .. tostring(seen))
end
check(not next(PINS.worldmapPinRegistry[ns.REF_WORLD] or {}), "nothing of the map underneath either (the continent)")

section("zooming in: put on the map early, unseen, then faded in")
VIEW.zoom = 14; ADVANCE(0.2)            -- Elwynn fills 48% of the view (0.04 x 0.03: its size taken together)
check(ns.WorldZones()[12] ~= nil, "Elwynn's markers are on the map before they should show: " .. zones(ns))
check(shownShare(ns, 12) == 0, "and not seen yet")
check(not framesOf(ns, 12)[1]:IsMouseEnabled(), "an unseen marker doesn't catch the pointer")
check(ns.WorldZones()[1] ~= nil and shownShare(ns, 1) == 0, "a zone far away stays on the map, unseen")
local f12 = framesOf(ns, 12)[1]
local reg = PINS.worldmapPins[f12]
check(reg and reg.flag == 1 and reg.uiMapID == 12, "placed with 'not only on its own map' (so OpenMap places it beside the map underneath): " .. tostring(reg and reg.flag))
VIEW.zoom = 15; ADVANCE(1)              -- fills 52%
check(shownShare(ns, 12) == 0, "not shown yet at half: " .. tostring(shownShare(ns, 12)))
VIEW.zoom = 16.5; ADVANCE(1)            -- fills 57%
check(shownShare(ns, 12) == 0, "nor just short of 60% (none part way): " .. tostring(shownShare(ns, 12)))
VIEW.zoom = 18.5; ADVANCE(0.1)          -- fills 64%
local mid = shownShare(ns, 12)
check(mid and mid > 0 and mid < 1, "fades in, doesn't pop: " .. tostring(mid))
ADVANCE(1)
check(near(shownShare(ns, 12), 1, 0.001), "and then fully shown: " .. tostring(shownShare(ns, 12)))
VIEW.zoom = 15.5; ADVANCE(1)            -- 54%: a step back out
check(near(shownShare(ns, 12), 1, 0.001), "a small step back out doesn't blink them away")
VIEW.zoom = 13.5; ADVANCE(1)            -- 47%
check(shownShare(ns, 12) == 0, "further out: faded right out")
do  -- a long thin zone counts its size across and down together
    local fill = ns.OM.Measure({ 0, 0, 0.1, 0.9 }, 0.05, 0.45, 0.5, 0.5)
    check(near(fill, 0.3, 0.001), "a zone as tall as the view but a tenth as wide fills 30%, not all of it: " .. tostring(fill))
end
do  -- one zoom for every zone: a big zone beside the one in the centre doesn't show first
    local saveR = RECTS[40]
    RECTS[40] = { 0.30, 0.55, 0.50, 0.75 }    -- Westfall made five times as big, beside Elwynn
    ns.OM.ForgetRects()
    VIEW.u, VIEW.v, VIEW.zoom = 0.52, 0.615, 15; ADVANCE(1)   -- centred on Elwynn at 52%
    check(shownShare(ns, 40) == 0 or ns.WorldZones()[40] == nil, "the big zone beside waits for the zone in the centre: " .. tostring(shownShare(ns, 40)))
    RECTS[40] = saveR; ns.OM.ForgetRects()
end
do  -- at rest they are always fully shown or not at all, whatever the zoom
    local bad
    for z = 1, 40, 0.5 do
        VIEW.zoom = z; ADVANCE(1)
        for m in pairs(ns.WorldZones()) do
            local a = ns.OM.alpha[m] or 0
            if a > 0.001 and a < 0.999 then bad = ("zoom %.1f zone %d: %.2f"):format(z, m, a) end
        end
    end
    check(not bad, "never left half shown: " .. tostring(bad))
end
VIEW.zoom = 29; ADVANCE(1)              -- fills 100%
check(near(shownShare(ns, 12), 1, 0.001), "fully shown once zoomed in: " .. tostring(shownShare(ns, 12)))
for _, f in ipairs(framesOf(ns, 12)) do
    if f.qrAlpha < 1 and f:IsShown() then check(near(f:GetAlpha(), 0.45, 0.001), "a faded marker keeps its own fading") break end
end
check(near(shownShare(ns, 10), 1, 0.001), "Duskwood, in view beside it, shows too (it fills as much)")

section("the map underneath switches to the zone: nothing loads again")
local before = framesOf(ns, 12)[1]
WorldMapFrame._mapID = 12; WorldMapFrame.OnMapChanged(); ADVANCE(0.1)
check(framesOf(ns, 12)[1] == before and near(shownShare(ns, 12), 1, 0.001), "the same markers, still shown")
check(before:IsMouseEnabled(), "a shown marker takes the pointer")
-- HereBeDragons places every icon again on a map change, and shows each one as it does
VIEW.zoom = 30; VIEW.u = 0.52; ADVANCE(1)
local hidden = framesOf(ns, 40)[1]
check(hidden and not hidden:IsShown(), "Westfall's markers wait unseen beside the view")
for _, z in pairs(ns.WorldZones()) do for _, f in ipairs(z.frames) do f:Show() end end
WorldMapFrame._mapID = 13; WorldMapFrame.OnMapChanged(); WorldMapFrame._mapID = 12; WorldMapFrame.OnMapChanged()
ADVANCE(0.05)
check(hidden and not hidden:IsShown() and not hidden:IsMouseEnabled(), "shown again by the map library: hidden again at once")
VIEW.zoom = 25

section("zoomed in, moving the map: a zone coming into view fades in")
VIEW.zoom = 30; VIEW.u = 0.52; ADVANCE(1)  -- Westfall just off the left edge
check(ns.WorldZones()[40] ~= nil and shownShare(ns, 40) == 0, "Westfall, just out of view, is ready but unseen")
VIEW.u = 0.505; ADVANCE(0.1)
local w = shownShare(ns, 40)
check(w and w > 0 and w < 1, "coming into view: fading in: " .. tostring(w))
ADVANCE(0.5)
check(near(shownShare(ns, 40), 1, 0.001), "and then fully there")
VIEW.u = 0.60; ADVANCE(1)                -- away to the east
check(shownShare(ns, 40) == 0 or ns.WorldZones()[40] == nil, "out of view: gone")

section("a long pan: OpenMap's icons placed again for the new view at once, not after the map underneath switches")
do
    local calls = 0
    local saveP = ns.Pins.worldmapProvider
    ns.Pins.worldmapProvider = { RefreshAllData = function() calls = calls + 1 end }
    VIEW.u, VIEW.v, VIEW.zoom = 0.52, 0.615, 29; ADVANCE(0.5)
    calls = 0
    VIEW.u = 0.525; ADVANCE(0.5)               -- a small move: still inside what was placed
    check(calls == 0, "a small move: nothing placed again: " .. calls)
    VIEW.u = 0.12; VIEW.v = 0.115; ADVANCE(0.05)   -- across the world, to Dun Morogh
    check(calls == 1, "a long pan: placed again at once: " .. calls)
    for i = 1, 10 do VIEW.u = 0.12 + i * 0.002; ADVANCE(0.02) end
    check(calls >= 2 and calls <= 3, "a steady pan: kept up, but not every frame (10 frames): " .. calls)
    VIEW.zoom = 2; ADVANCE(1); calls = 0
    VIEW.u, VIEW.v = 0.52, 0.615; ADVANCE(0.5)
    check(calls == 0, "zoomed out (nothing shown): never: " .. calls)
    VIEW.zoom = 29; ADVANCE(0.5)
    check(calls == 1, "zoomed in there again: placed for that view: " .. calls)
    ns.Pins.worldmapProvider = saveP
end

section("zooming out again: they fade out but stay on the map")
VIEW.u, VIEW.zoom = 0.52, 2; ADVANCE(1)
check(zones(ns) == "1,10,12,40", "all still on the map: " .. zones(ns))
do
    local seen
    for m in pairs(ns.WorldZones()) do if (shownShare(ns, m) or 0) > 0 then seen = m end end
    check(not seen, "none seen: " .. tostring(seen))
end

section("opening the map already zoomed in: shown at once, no fade on opening")
VIEW.zoom = 30; WorldMapFrame:Hide(); ADVANCE(0.1)
openMap(12); ADVANCE(0.05)
check(near(shownShare(ns, 12), 1, 0.001), "Elwynn's markers are there straight away: " .. tostring(shownShare(ns, 12)))

section("the size of the view from the map's own canvas")
local sc, canvas = WorldMapFrame.ScrollContainer, WorldMapFrame:GetCanvas()
sc.GetCanvasScale = function() return 2 end
sc._w, sc._h, canvas._w, canvas._h = 1000, 600, 1000, 800
local u, v, hw, hh = ns.OM.View()
-- the window shows half of Elwynn's width (1000 / (1000 * 2)) and 600 / 1600 of its height
check(near(hw, 0.04 * 0.5 / 2, 1e-9) and near(hh, 0.03 * 0.375 / 2, 1e-9), ("view %.4f x %.4f"):format(hw or -1, hh or -1))
sc.GetCanvasScale = nil

section("a click on the empty map clears the selected spot only over that spot's own zone")
check(CANVAS_CLICK_PRIORITY and CANVAS_CLICK_PRIORITY > 1000, "our click handler comes before OpenMap's (1000): " .. tostring(CANVAS_CLICK_PRIORITY))
local sp = ns.starters[framesOf(ns, 12)[1].starter.key].spawns[12][1]
local removed
TomTom.RemoveWaypoint = function(_, uid) removed = uid; TOMTOM_CB("ArrowTargetChanged", nil) end
ns.SetWaypoint(12, sp[1], sp[2], "Our marker"); TOMTOM_CB("ArrowTargetChanged", ns.lastUid); ADVANCE(0.5)   -- a waypoint of ours (2.86: others are kept)
check(ns.target ~= nil, "a spot in Elwynn is selected")
WorldMapFrame._mapID = 12
CURSOR = { 0.48, 0.63 }                 -- over Westfall (the map underneath is Elwynn)
CANVAS_CLICK(WorldMapFrame, "LeftButton")
check(ns.target ~= nil, "a click over Westfall leaves it")
CURSOR = { 0.52, 0.615 }
check(CANVAS_CLICK(WorldMapFrame, "LeftButton") == false, "the click goes on to OpenMap (its zoom)")
ADVANCE(0.5)
check(ns.target == nil and removed ~= nil, "a click over Elwynn clears it")
TomTom.RemoveWaypoint = function() end

section("OpenMap's own pins: no second pin of ours on them")
TOMTOM_CB("ArrowTargetChanged", { 12, 0.9, 0.9, from = "OpenMap", title = "Pin" }); ADVANCE(0.5)
check(ns.HighlightInfo():find("world=OpenMap's pin", 1, true), "a pin dropped on OpenMap's map: " .. ns.HighlightInfo())
check(not next(PINS.worldmapPinRegistry["QuestReadyGlowWorld"] or {}), "no pin of ours there")
OpenMapDB = { worldmap = { pins = { list = { { id = 1, map = 12, x = 0.8, y = 0.8 } } } } }
TOMTOM_CB("ArrowTargetChanged", { 12, 0.8, 0.8 }); ADVANCE(0.5)
check(ns.HighlightInfo():find("world=OpenMap's pin", 1, true), "also found from OpenMap's saved pins: " .. ns.HighlightInfo())
TOMTOM_CB("ArrowTargetChanged", { 12, 0.7, 0.7 }); ADVANCE(0.5)
check(ns.HighlightInfo():find("world=own pin", 1, true), "a spot without any icon still gets our pin: " .. ns.HighlightInfo())
local round
for icon in pairs(PINS.worldmapPinRegistry["QuestReadyGlowWorld"] or {}) do round = icon end
check(round and PINS.worldmapPins[round].flag == 1, "on the stitched map it may show beside the map underneath too")
VIEW.zoom = 2; ADVANCE(1)
check(round and not round:IsShown(), "zoomed out: it goes with its zone's markers")
VIEW.zoom = 30; ADVANCE(1)
check(round and round:IsShown() and near(round:GetAlpha(), 1, 0.001), "zoomed in: back")
OpenMapDB = nil
TOMTOM_CB("ArrowTargetChanged", nil); ADVANCE(0.5)

section("Questie's own map icons fade with their zone")
do
    -- a stand-in for Questie's copy of the map library: two icons in Elwynn, one in Dun Morogh
    local pins, reg = {}, {}
    local function qpin(m)
        local pin, icon = CreateFrame("Frame"), CreateFrame("Frame")
        pin.icon = icon
        icon:SetAlpha(0.5)                 -- (Questie's own fading of the icon: left as it is)
        reg[icon] = { uiMapID = m }
        pin:Show()
        pins[#pins + 1] = pin
        return pin
    end
    local e1, e2, dm = qpin(12), qpin(12), qpin(1)
    local qmap = { EnumeratePinsByTemplate = function(_, t)
        local i = 0
        return function() i = i + 1 return pins[i] end
    end }
    QuestieLoader._modules = { HBDPins = { worldmapPins = reg, worldmapPinTemplate = "QuestiePin",
        worldmapProvider = { GetMap = function() return qmap end } } }
    VIEW.u, VIEW.v, VIEW.zoom = 0.52, 0.615, 12; openMap(12); ADVANCE(0.5)   -- Elwynn at 48%
    check(not e1:IsShown() and not e2:IsShown(), "zoomed out: Questie's Elwynn icons hidden with ours")
    check(not dm:IsShown(), "a far zone's icons hidden too")
    VIEW.zoom = 25; ADVANCE(0.1)
    local a = e1:GetAlpha()
    check(e1:IsShown() and a > 0 and a < 1, "zooming in: fading in with ours: " .. tostring(a))
    ADVANCE(1)
    check(e1:IsShown() and near(e1:GetAlpha(), 1, 0.001) and near(shownShare(ns, 12), 1, 0.001), "then fully shown, with ours")
    check(near(e1.icon:GetAlpha(), 0.5, 0.001), "Questie's own icon alpha untouched")
    e2:Hide(); ADVANCE(0.05)                -- (shown again or hidden by someone else: put right at once)
    check(e2:IsShown(), "a pin hidden by someone else while its zone shows: shown again")
    VIEW.zoom = 12; ADVANCE(1); e1:Show(); ADVANCE(0.05)
    check(not e1:IsShown(), "a pin shown by someone else while its zone is hidden: hidden again at once")
    VIEW.zoom = 25; ADVANCE(1)
    local late = qpin(12)                  -- an icon Questie adds while the map is open
    ADVANCE(0.5)
    check(late:IsShown() and near(late:GetAlpha(), 1, 0.001), "an icon added later shows as its zone does")
    WorldMapFrame:Hide(); ADVANCE(0.1)
    check(dm:IsShown() and near(dm:GetAlpha(), 1, 0.001), "map closed: every icon back to shown and full")
    QuestieLoader._modules = nil
    openMap(12); ADVANCE(0.2)
    noErrors("Questie icons")
end

section("the report line")
do
    local ok, info = pcall(ns.OM.Info)
    check(ok and type(info) == "string" and info:find("focus=", 1, true) and info:find("leatrix=", 1, true), "the OpenMap line says what decides: " .. tostring(info))
    print("   ", info)
end

section("Leatrix Maps' points of interest: drawn by QuestReady for every zone, with the markers")
do
    LOADED = LOADED or {}
    LOADED.Leatrix_Maps = true
    local canvas = WorldMapFrame:GetCanvas()
    local function lea(data)
        local pin = CreateFrame("Frame", nil, canvas)
        pin.isLeaMapsPin, pin.data = true, data
        pin:Show()
        return pin
    end
    local function ours(m)
        local z = ns.WorldZones()[m]
        return z and z.lea or {}
    end
    -- learned: Leatrix Maps draws Elwynn's points (the map underneath); QuestReady keeps them
    ns.db.leatrixPoints = nil
    local theirs = lea({ "Arrow", 10, 10, "Westfall", nil, nil, nil, nil, nil, nil, nil, 1.5, 40 })
    VIEW.u, VIEW.v, VIEW.zoom = 0.52, 0.615, 25; openMap(12); ADVANCE(0.5)
    check(ns.db.leatrixPoints and ns.db.leatrixPoints[12] and #ns.db.leatrixPoints[12] == 1, "Elwynn's points learned from Leatrix Maps")
    check(near(theirs:GetAlpha(), 0, 0.001), "Leatrix Maps' own pin kept unseen (ours stand in)")
    ADVANCE(1)
    local f = ours(12)[1]
    check(f and f:IsShown() and near(f:GetAlpha(), 1, 0.001), "ours shown with the markers: " .. tostring(f and f:GetAlpha()))
    check(f and PINS.worldmapPins[f] and PINS.worldmapPins[f].flag == 1, "put on the map for OpenMap to place beside the map underneath")
    VIEW.zoom = 12; ADVANCE(1)
    check(f and not f:IsShown(), "zoomed out: gone with the markers")
    -- Leatrix Maps' own list, when it offers one: a zone it has never drawn (Westfall) gets its points too
    LeatrixMapsIcons = { [40] = { { "Spirit", 50, 50, "Spirit Healer" } }, [12] = {} }
    LeatrixMapsShouldShow = function(kind) return kind == "Spirit" end
    WorldMapFrame:Hide(); ADVANCE(0.1)
    check(near(theirs:GetAlpha(), 1, 0.001), "map closed: Leatrix Maps' own back to full alpha")
    VIEW.u, VIEW.v, VIEW.zoom = 0.48, 0.635, 25; openMap(12); ADVANCE(1.5)
    local w = ours(40)[1]
    check(w and w:IsShown() and near(w:GetAlpha(), 1, 0.001), "Westfall's spirit healer shown at once, though the map underneath is Elwynn")
    -- only the zone in the view's centre shows its points
    LeatrixMapsIcons[12] = { { "Spirit", 20, 20, "Spirit Healer" } }
    WorldMapFrame:Hide(); ADVANCE(0.1); openMap(12); ADVANCE(1)
    local e, w2 = ours(12)[1], ours(40)[1]
    check(e and not e:IsShown(), "centred on Westfall: Elwynn's points beside it not shown")
    check(w2 and w2:IsShown(), "Westfall's shown")
    check(framesOf(ns, 12)[1] and (shownShare(ns, 12) or 0) > 0.99, "Elwynn's quest markers still shown (only the points are kept to the centre)")
    VIEW.u, VIEW.v = 0.52, 0.615; ADVANCE(1)
    check(e:IsShown() and near(e:GetAlpha(), 1, 0.001) and not w2:IsShown(), "the view moved to Elwynn: its points shown, Westfall's gone")
    -- a smaller neighbour's map rectangle reaching over the centre: the land under it decides
    local saveR = RECTS[40]
    RECTS[40] = { 0.515, 0.61, 0.525, 0.62 }
    ns.OM.ForgetRects(); ADVANCE(1)
    check(e:IsShown() and not w2:IsShown(), "over Elwynn's land, though Westfall's (smaller) map reaches here: Elwynn's points: " .. tostring(ns.OM.lastLeaFocus))
    check(ns.OM.lastFocus == 12, "and the markers' zoom is Elwynn's too: " .. tostring(ns.OM.lastFocus))
    RECTS[40] = saveR; ns.OM.ForgetRects(); ADVANCE(0.1)
    VIEW.v = 0.615
    LeatrixMapsIcons, LeatrixMapsShouldShow = nil, nil
    theirs:Hide(); theirs.isLeaMapsPin = nil
    LOADED.Leatrix_Maps = nil
    WorldMapFrame:Hide(); ADVANCE(0.1)
    VIEW.u = 0.52; openMap(12); ADVANCE(0.2)
    noErrors("Leatrix points")
end

section("markers are drawn over OpenMap's own icons (a fishing trainer covered a locked marker)")
do
    -- frame levels as in the game: the map's level types, OpenMap's icons at 2100 (its sets up to +5);
    -- a marker placed by the map library starts at its holder's level (2050, under OpenMap's icons)
    local levels = { PIN_FRAME_LEVEL_OPENMAP_ICONS = 2100 }
    WorldMapFrame.GetPinFrameLevelsManager = function()
        return { GetValidFrameLevel = function(_, t) return levels[t] end }
    end
    local function withLevels(f)
        f._lvl = f._lvl or 2050
        f.GetFrameLevel = function(self) return self._lvl end
        f.SetFrameLevel = function(self, l) self._lvl = l end
    end
    for _, z in pairs(ns.WorldZones()) do for _, f in ipairs(z.frames) do withLevels(f) end end
    ADVANCE(0.5)
    local n, low = 0, 0
    for _, z in pairs(ns.WorldZones()) do
        for _, f in ipairs(z.frames) do
            n = n + 1
            if f:GetFrameLevel() <= 2105 then low = low + 1 end
        end
    end
    check(n > 0 and low == 0, ("every marker over OpenMap's icons (%d markers, %d under)"):format(n, low))
    check(ns.OM.IconsTop() == 2106, "just above OpenMap's top icon level: " .. tostring(ns.OM.IconsTop()))
    -- placed again by the map library (its level reset to the holder's): raised again
    local z = ns.WorldZones()[12]
    local f = z and z.frames[1]
    if check(f, "Elwynn has a marker") then
        f._lvl = 2050
        ADVANCE(0.5)
        check(f:GetFrameLevel() == 2106, "raised again after being placed again: " .. tostring(f:GetFrameLevel()))
        -- already higher: never lowered
        f._lvl = 2500
        ADVANCE(0.5)
        check(f:GetFrameLevel() == 2500, "a higher level is left alone: " .. tostring(f:GetFrameLevel()))
    end
    check(ns.OM.Info():find("lift=2106", 1, true) ~= nil, "the report line shows the level: " .. ns.OM.Info())
    -- a client whose map has no such level type (OpenMap missing or older): nothing raised, no error
    levels.PIN_FRAME_LEVEL_OPENMAP_ICONS = nil
    if f then f._lvl = 2050 end
    ADVANCE(0.5)
    check(not f or f:GetFrameLevel() == 2050, "no OpenMap level: left as it is")
    check(ns.OM.Info():find("lift=none", 1, true) ~= nil, "report says none")
    WorldMapFrame.GetPinFrameLevelsManager = nil
    for _, zz in pairs(ns.WorldZones()) do for _, ff in ipairs(zz.frames) do ff.GetFrameLevel, ff.SetFrameLevel, ff._lvl = nil, nil, nil end end
    noErrors("frame levels")
end

section("/qready report names the map icons lying on our markers")
do
    local sc = WorldMapFrame.ScrollContainer
    sc._w, sc._h = 600, 400
    local fish = CreateFrame("Button", nil, sc)
    fish._w, fish._h = 20, 20
    local tex = fish:CreateTexture()
    tex:SetTexture("Interface\\Icons\\Trade_Fishing")
    local lines = ns.OverlapInfo()
    local all = table.concat(lines, "\n")
    check(#lines >= 2 and all:find("Trade_Fishing", 1, true) ~= nil, "the fishing icon over a marker is named:\n" .. all)
    check(all:find("ours map", 1, true) ~= nil, "with our marker's place and level")
    local report = table.concat(ns.BuildReport(), "\n")
    check(report:find("Map icons on ours: ", 1, true) ~= nil, "in the report")
    fish:Hide()
    lines = ns.OverlapInfo()
    check(table.concat(lines, " "):find("no other icon", 1, true) ~= nil, "a hidden icon isn't counted: " .. table.concat(lines, " | "))
    WorldMapFrame:Hide()
    check(ns.OverlapInfo()[1]:find("map closed", 1, true) ~= nil, "map closed: says so")
    WorldMapFrame:Show(); ADVANCE(0.2)
    sc._w, sc._h = 0, 0
    noErrors("overlap report")
end

section("a map OpenMap doesn't stitch (a dungeon): drawn the normal way")
STITCHED = false
WorldMapFrame._mapID = 12
OM_CB.OpenMap_StitchedChanged("OpenMap_StitchedChanged", false); ADVANCE(0.2)
local normal, other = 0, 0
for ref, list in pairs(PINS.worldmapPinRegistry) do
    for icon in pairs(list) do
        if ref == ns.REF_WORLD then
            normal = normal + 1
            check(PINS.worldmapPins[icon].flag == HBD_PINS_WORLDMAP_SHOW_CURRENT, "only on its own map, as before")
            check(icon:IsShown() and near(icon:GetAlpha(), icon.qrAlpha, 0.001), "shown in full, as before")
            break
        elseif type(ref) == "string" and ref:find("QuestReadyWorld@", 1, true) then other = other + 1 end
    end
end
check(normal > 0 and other == 0, ("the map's own markers only (%d, others %d)"):format(normal, other))
check(zones(ns) == "12", "one zone: " .. zones(ns))
noErrors("OpenMap")

section("without OpenMap nothing changes")
OpenMapAPI = nil
openMap(12); ADVANCE(0.2)
check(ns.OpenMapActive() == false and zones(ns) == "12", "only the map shown: " .. zones(ns))
check(ns.OpenMapCursorOn(12) == nil and ns.OpenMapPinAt({ m = 12, x = 1, y = 1 }) == false, "the helpers stand aside")
noErrors("without OpenMap")
MAPS = nil

local nm = {} for k in pairs(UNKNOWN_METHODS or {}) do nm[#nm + 1] = k end table.sort(nm) print("WIDGET METHODS CALLED: " .. table.concat(nm, " "))
print("FAILS", FAILS)
