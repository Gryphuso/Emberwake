-- QuestReady: map and minimap markers, their tooltips, waypoints, Shift-click to hide

local ADDON, ns = ...

local Pins, pinsMinor
if LibStub then Pins, pinsMinor = LibStub("HereBeDragons-Pins-2.0", true) end
ns.Pins = Pins
local REF_WORLD, REF_MINI = "QuestReadyWorld", "QuestReadyMini"
ns.REF_WORLD, ns.REF_MINI = REF_WORLD, REF_MINI

function ns.PinsLibInfo()
    return Pins and ("HereBeDragons-Pins-2.0 r" .. tostring(pinsMinor)) or "MISSING"
end

---------------------------------------------------------------------------
-- Icon art
---------------------------------------------------------------------------
-- A marker is a base icon (! or ?) plus an optional badge (lock, loot bag). The base is the
-- game's own quest icon when the client has it, else QuestReady's own drawing of it.
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local ATLAS = { available = "QuestNormal", handin = "QuestTurnin" }
local LOOK = {
    available     = { base = "available" },
    handin        = { base = "handin" },
    drop          = { base = "available", badge = "badge_bag" },
    locked        = { base = "available", badge = "badge_lock", grey = true },
    handinMissing = { base = "available", badge = "badge_lock", grey = true },
}
ns.LOOK = LOOK

local atlasOK = {}
local function hasAtlas(name)
    if atlasOK[name] == nil then
        local info = C_Texture and C_Texture.GetAtlasInfo and ns.safe(C_Texture.GetAtlasInfo, name)
        atlasOK[name] = info and true or false
    end
    return atlasOK[name]
end

local function useNative(base)
    return ns.db and ns.db.nativeIcons and ATLAS[base] and hasAtlas(ATLAS[base])
end

function ns.NativeIconInfo()
    return ("setting=%s QuestNormal=%s QuestTurnin=%s"):format(tostring(ns.db and ns.db.nativeIcons),
        tostring(hasAtlas("QuestNormal")), tostring(hasAtlas("QuestTurnin")))
end

-- How many screen pixels a size in UI units covers: picks the 32 or 64 pixel drawing, so the
-- icon is never shrunk far below its drawn size (that is what makes icons look pixelated).
local function file(name, size)
    local px = size
    local _, h = GetPhysicalScreenSize and GetPhysicalScreenSize()
    if h and UIParent and UIParent.GetEffectiveScale then px = size * UIParent:GetEffectiveScale() * h / 768 end
    return MEDIA .. name .. (px > 40 and "" or "_32") .. ".tga"
end

local function smooth(tex)
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
end

local function setArt(tex, name, size)
    if useNative(name) then
        tex:SetTexCoord(0, 1, 0, 1)      -- (the game keeps an earlier crop through SetAtlas)
        tex:SetAtlas(ATLAS[name], false)
    else
        tex:SetTexture(file(name, size))
        tex:SetTexCoord(0, 1, 0, 1)
    end
end

-- Quest types with a colour of their own (the ! or ? is tinted; locked markers stay grey)
ns.TYPE_COLOR = {
    profession = { 0.95, 0.56, 0.22 },   -- copper
    dungeon    = { 1.00, 0.36, 0.20 },   -- red-orange
    repeatable = { 0.38, 0.68, 1.00 },   -- blue
}
ns.TYPE_NAME = { class = "Class", profession = "Profession", dungeon = "Dungeon", repeatable = "Repeatable" }

function ns.TypeColor(qtype)
    if qtype == "class" then
        local _, class = UnitClass("player")
        local c = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
        return 0.6, 0.85, 0.6
    end
    local c = qtype and ns.TYPE_COLOR[qtype]
    if c then return c[1], c[2], c[3] end
end

function ns.TypeTag(qid)
    local qtype = ns.QuestType(qid)
    if not qtype then return "" end
    local r, g, b = ns.TypeColor(qtype)
    return (" |cff%02x%02x%02x(%s)|r"):format(r * 255, g * 255, b * 255, ns.TYPE_NAME[qtype])
end

-- A thin light rim around the icon, for colours that sink into the map (copper on brown ground).
-- It is the icon's own silhouette in cream, pushed out a little in eight directions.
local RIM = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 0.7, 0.7 }, { -0.7, 0.7 }, { 0.7, -0.7 }, { -0.7, -0.7 } }
local function setRim(f, base, size, show)
    f.rim = f.rim or {}
    if not (show and f.CreateMaskTexture) then
        for _, t in ipairs(f.rim) do t:Hide() end
        return
    end
    local ok = pcall(function()
        local d = math.max(1, size * 0.06)
        for i, dir in ipairs(RIM) do
            local t = f.rim[i]
            if not t then
                t = f:CreateTexture(nil, "BACKGROUND")
                t.questReadyRim = true
                t.mask = f:CreateMaskTexture()
                t:AddMaskTexture(t.mask)
                f.rim[i] = t
            end
            t:SetColorTexture(1, 0.96, 0.84, 0.5)
            t:SetSize(size, size)
            t:ClearAllPoints()
            t:SetPoint("CENTER", f, "CENTER", dir[1] * d, dir[2] * d)
            if useNative(base) then
                t.mask:SetAtlas(ATLAS[base], false)
            else
                t.mask:SetTexture(file(base, size), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                t.mask:SetTexCoord(0, 1, 0, 1)
            end
            t.mask:ClearAllPoints()
            t.mask:SetAllPoints(t)
            t:Show()
        end
    end)
    if not ok then for _, t in ipairs(f.rim) do t:Hide() end end
end

-- Dresses a frame that has .tex and .badge as the marker of `state`
function ns.ApplyLook(f, state, size, qtype)
    local look = LOOK[state] or LOOK.available
    f:SetSize(size, size)
    setArt(f.tex, look.base, size)
    local r, g, b
    if not look.grey and qtype and ns.db.typeColors then r, g, b = ns.TypeColor(qtype) end
    f.tex:SetDesaturated((look.grey or r) and true or false)
    if look.grey then f.tex:SetVertexColor(0.82, 0.82, 0.88)
    elseif r then f.tex:SetVertexColor(r, g, b)
    else f.tex:SetVertexColor(1, 1, 1) end
    setRim(f, look.base, size, r ~= nil and qtype == "profession")
    if look.badge then
        local b = size * 0.62
        f.badge:SetSize(b, b)
        f.badge:SetTexture(file(look.badge, b))
        f.badge:ClearAllPoints()
        f.badge:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", size * 0.22, -size * 0.12)
        f.badge:Show()
    else
        f.badge:Hide()
    end
end

-- Dresses a marker frame as a small dot: one of the other places where an item that starts a quest
-- drops. A little gold stud with a soft shadow (drawn by tools/art/dot.py); the shadow takes a third of it.
function ns.ApplyDotLook(f, state, size, qtype)
    local look = LOOK[state] or LOOK.drop
    f:SetSize(size, size)
    f.tex:SetTexture(MEDIA .. "dot.tga")
    local r, g, b
    if not look.grey and qtype and ns.db.typeColors then r, g, b = ns.TypeColor(qtype) end
    f.tex:SetDesaturated((look.grey or r) and true or false)
    if look.grey then f.tex:SetVertexColor(0.82, 0.82, 0.88)
    elseif r then f.tex:SetVertexColor(r, g, b)
    else f.tex:SetVertexColor(1, 1, 1) end
    setRim(f, look.base, size, false)
    f.badge:Hide()
end

-- The same marker as text, for tooltips and menus
function ns.IconTag(state, size)
    size = size or 14
    local look = LOOK[state] or LOOK.available
    if look.badge then
        return "|T" .. MEDIA .. look.badge .. "_32.tga:" .. size .. "|t"
    elseif useNative(look.base) then
        return "|A:" .. ATLAS[look.base] .. ":" .. size .. ":" .. size .. "|a"
    end
    return "|T" .. MEDIA .. look.base .. "_32.tga:" .. size .. "|t"
end
local iconTag = ns.IconTag

function ns.NewMarkerFrame(parent, kind)
    local f = CreateFrame(kind or "Frame", nil, parent or UIParent)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.badge = f:CreateTexture(nil, "OVERLAY")
    smooth(f.tex); smooth(f.badge)
    return f
end

---------------------------------------------------------------------------
-- Frame pool
---------------------------------------------------------------------------
-- (dots have frames of their own: with a wider reach for the mouse, and nothing of theirs can end up on an icon)
local pool, dotPool, usedWorld, usedMini = {}, {}, {}, {}

local function acquire(dot)
    local f = table.remove(dot and dotPool or pool)
    if not f then
        f = ns.NewMarkerFrame(UIParent, "Button")
        f.qrDot = dot
        if dot and f.SetHitRectInsets then f:SetHitRectInsets(-2, -2, -2, -2) end   -- (small to see, easier to point at)
        f.questReady = true
        f:RegisterForClicks("LeftButtonUp")
        f:SetScript("OnEnter", ns.Protect("tooltip", function(self) ns.ShowTooltip(self) end))
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f:SetScript("OnClick", ns.Protect("click", function(self) ns.PinClicked(self) end))
    end
    return f
end

local function release(list)
    for i = #list, 1, -1 do
        local f = list[i]
        f:Hide()
        f:ClearAllPoints()
        if f.qrFixedLevel then     -- (fixed by 2.65: let go)
            f.qrFixedLevel = nil
            if f.SetFixedFrameLevel then pcall(f.SetFixedFrameLevel, f, false) end
        end
        f.cluster, f.starter = nil, nil
        local to = f.qrDot and dotPool or pool
        to[#to + 1] = f
        list[i] = nil
    end
end

-- An item that starts a quest drops all over the place: it gets one icon per map, on the drop spot
-- closest to the middle of them all, and small dots on the others (ns.DotsFor).
-- `taken`: spots of quest givers. The icon goes to the next most central spot rather than on top of
-- one of those, where it would no longer look like an item drop.
local ICON_X, ICON_Y = 1.3, 1.9        -- (map %) closer than this, two icons cover each other
function ns.CentralSpot(spots, taken)
    local n, mx, my = #spots, 0, 0
    if n == 0 then return nil end
    for _, p in ipairs(spots) do mx, my = mx + p[1] / n, my + p[2] / n end
    local best, bestD, free, freeD
    for _, p in ipairs(spots) do
        local dx, dy = (p[1] - mx) * 1.5, p[2] - my     -- (a zone's map is half as wide again as it is high)
        local d = dx * dx + dy * dy
        if not bestD or d < bestD then best, bestD = p, d end
        if not freeD or d < freeD then
            local ok = true
            for _, t in ipairs(taken or {}) do
                if math.abs(t.x - p[1]) < ICON_X and math.abs(t.y - p[2]) < ICON_Y then ok = false break end
            end
            if ok then free, freeD = p, d end
        end
    end
    return free or best
end

-- The spot of each drop starter's icon on a map: { [starter] = spot }, and the quest givers' points
local function iconSpots(mapId)
    local givers, center = {}, {}
    for _, s in ipairs(ns.mapIndex[mapId] or {}) do
        if s.state and s.kind ~= "drop" then
            for _, p in ipairs(s.spawns[mapId] or {}) do givers[#givers + 1] = { s = s, x = p[1], y = p[2] } end
        end
    end
    -- (items that start the same quest share one icon)
    local groups, groupOf = {}, {}
    for _, s in ipairs(ns.mapIndex[mapId] or {}) do
        if s.state and s.kind == "drop" and s.spawns[mapId] then
            local g
            for _, q in ipairs(s.quests) do g = g or groupOf[q] end
            if not g then g = { starters = {}, spots = {} }; groups[#groups + 1] = g end
            for _, q in ipairs(s.quests) do groupOf[q] = groupOf[q] or g end
            g.starters[#g.starters + 1] = s
            for _, p in ipairs(s.spawns[mapId]) do g.spots[#g.spots + 1] = p end
        end
    end
    for _, g in ipairs(groups) do
        local at = ns.CentralSpot(g.spots, givers)
        for _, s in ipairs(g.starters) do center[s] = at end
    end
    return center, givers
end

local function weight(s) return (s.faded and 0 or 10) + (ns.RANK[s.state] or 0) end

-- Markers of one map, merged where they would sit on top of each other.
-- Returns clusters, least important first (so the important ones are drawn on top).
local function merge(points, tolX, tolY)
    table.sort(points, function(a, b)
        local wa, wb = weight(a.s), weight(b.s)
        if wa ~= wb then return wa > wb end
        if a.s.key ~= b.s.key then return a.s.key < b.s.key end
        if a.x ~= b.x then return a.x < b.x end
        return a.y < b.y
    end)
    local clusters = {}
    for _, p in ipairs(points) do
        local home
        for _, c in ipairs(clusters) do
            if math.abs(c.x - p.x) < tolX and math.abs(c.y - p.y) < tolY then home = c break end
        end
        if home then
            local dup = false
            for _, s in ipairs(home.starters) do if s == p.s then dup = true end end
            if not dup then
                home.starters[#home.starters + 1] = p.s
                -- quest givers of different kinds on one marker: plain yellow
                if p.s.state == home.state and p.s.qtype ~= home.qtype then home.qtype = nil end
            end
        else
            clusters[#clusters + 1] = { x = p.x, y = p.y, starters = { p.s }, state = p.s.state, faded = p.s.faded, qtype = p.s.qtype }
        end
    end
    local out = {}
    for i = #clusters, 1, -1 do out[#out + 1] = clusters[i] end
    return out
end

function ns.ClustersFor(mapId, tolX, tolY)
    local center, points = iconSpots(mapId)
    for s, p in pairs(center) do points[#points + 1] = { s = s, x = p[1], y = p[2] } end
    return merge(points, tolX, tolY)
end

-- The dots of one map: where else the items that start quests drop. Not every spot, which made a
-- cloud: a few, spread evenly. Each next dot is the drop spot farthest from its quest's icon and
-- from the dots there are, until every spot has one of those within `gap` (% of the map's width).
-- So no two dots are closer than `gap`, and no place is left out. Quests that share a place share the dot.
local DOT_GAP = 6
local function apart(x1, y1, x2, y2)
    local dx, dy = x1 - x2, (y1 - y2) / 1.5          -- (a map is half as wide again as it is high)
    return math.sqrt(dx * dx + dy * dy)
end
function ns.DotsFor(mapId, gap)
    gap = gap or DOT_GAP
    local center = iconSpots(mapId)
    local points = {}
    for s, at in pairs(center) do
        for _, p in ipairs(s.spawns[mapId]) do
            local d = apart(p[1], p[2], at[1], at[2])
            for _, other in pairs(center) do         -- (nor a dot under another item quest's icon)
                if apart(p[1], p[2], other[1], other[2]) < 3 then d = 0 break end
            end
            points[#points + 1] = { s = s, x = p[1], y = p[2], d = d }
        end
    end
    table.sort(points, function(a, b)
        if a.x ~= b.x then return a.x < b.x end
        if a.y ~= b.y then return a.y < b.y end
        return a.s.key < b.s.key
    end)
    local dots = {}
    while true do
        local far
        for _, p in ipairs(points) do if p.d >= gap and (not far or p.d > far.d) then far = p end end
        if not far then break end
        local dot, has = { x = far.x, y = far.y, starters = {}, dot = true }, {}
        for _, p in ipairs(points) do
            local d = apart(p.x, p.y, far.x, far.y)
            if d < gap and not has[p.s] then has[p.s] = true; dot.starters[#dot.starters + 1] = p.s end
            if d < p.d then p.d = d end
        end
        table.sort(dot.starters, function(a, b)
            local wa, wb = weight(a), weight(b)
            if wa ~= wb then return wa > wb end
            return a.key < b.key
        end)
        local first = dot.starters[1]
        dot.state, dot.faded, dot.qtype = first.state, first.faded, first.qtype
        for _, s in ipairs(dot.starters) do
            if s.state == first.state and s.qtype ~= first.qtype then dot.qtype = nil end
        end
        dots[#dots + 1] = dot
    end
    return dots
end

-- (2.80) The game's own quest icons on a map (quests in your log: where to go, where to hand in),
-- in percent. Ours goes next to one at the same spot instead of half under it.
function ns.GameQuestSpots(mapId)
    local out = {}
    local QL = C_QuestLog
    if not (QL and type(QL.GetQuestsOnMap) == "function") or type(mapId) ~= "number" then return out end
    local ok, list = pcall(QL.GetQuestsOnMap, mapId)
    if not ok or type(list) ~= "table" then return out end
    for _, q in ipairs(list) do
        local x, y = type(q) == "table" and q.x, type(q) == "table" and q.y
        if type(x) == "number" and type(y) == "number" and not (issecretvalue and (issecretvalue(x) or issecretvalue(y))) then
            out[#out + 1] = { x = x * 100, y = y * 100 }
        end
    end
    return out
end
function ns.BesideGameQuest(spots, x, y, tolX, tolY)
    for _, p in ipairs(spots or {}) do
        if math.abs(p.x - x) < tolX and math.abs(p.y - y) < tolY then
            -- to the right of the game's icon, a little higher: both can be seen and clicked
            return p.x + tolX * 1.6, p.y - tolY * 0.5
        end
    end
    return x, y
end

local function dress(f, cluster, mapId, size)
    f.cluster, f.starter, f.uiMap, f.x, f.y = cluster, cluster.starters[1], mapId, cluster.x, cluster.y
    if cluster.dot then
        ns.ApplyDotLook(f, cluster.state, math.max(6, math.floor(size * 0.4 + 0.5)), cluster.qtype)
    else
        ns.ApplyLook(f, cluster.state, size, cluster.qtype)
    end
    f.qrAlpha = cluster.faded and 0.45 or 1      -- its own alpha (the OpenMap part below fades it on top of this)
    f:SetAlpha(f.qrAlpha)
    if f.EnableMouse then f:EnableMouse(true) end
    f:Show()
end

---------------------------------------------------------------------------
-- World map (the zone you are looking at) and minimap (the zone you are in)
---------------------------------------------------------------------------
-- The markers on the world map, by the map they belong to. Normally that's only the map shown.
-- On OpenMap's stitched map, the OpenMap part at the end of this file adds and takes away the zones round the view as it moves.
local worldZones = {}     -- uiMapID -> { ref = HereBeDragons reference, frames = { ... } }
local function rebuildUsed()
    for i = #usedWorld, 1, -1 do usedWorld[i] = nil end
    for _, z in pairs(worldZones) do
        for _, f in ipairs(z.frames) do usedWorld[#usedWorld + 1] = f end
    end
end

-- Takes one map's markers off the world map
function ns.ClearWorldZone(mapId)
    local z = worldZones[mapId]
    if not (z and Pins) then return end
    if ns.DetachHighlights then ns.DetachHighlights() end
    Pins:RemoveAllWorldMapIcons(z.ref)
    release(z.frames)
    if z.lea and ns.ReleaseLeatrixPoints then ns.ReleaseLeatrixPoints(z.lea) end
    worldZones[mapId] = nil
    rebuildUsed()
end

-- Puts one map's markers on the world map. `flag`: HereBeDragons' show flag; `ref`: its reference
-- (one per map on the stitched map, so a map can be taken off on its own)
function ns.DrawWorldZone(mapId, flag, ref)
    if not Pins or type(mapId) ~= "number" then return 0 end
    if worldZones[mapId] then ns.ClearWorldZone(mapId) end
    local z = { ref = ref or REF_WORLD, frames = {} }
    worldZones[mapId] = z
    -- (the dots first: the icons lie over them)
    for _, dot in ipairs(ns.DotsFor(mapId)) do
        local f = acquire(true)
        dress(f, dot, mapId, ns.db.iconSize)
        if ns.OnWorldMarkerDressed then ns.OnWorldMarkerDressed(f) end
        z.frames[#z.frames + 1] = f
        Pins:AddWorldMapIconMap(z.ref, f, mapId, dot.x / 100, dot.y / 100, flag or HBD_PINS_WORLDMAP_SHOW_CURRENT or 0)
    end
    local poi = ns.GameQuestSpots(mapId)
    for _, cluster in ipairs(ns.ClustersFor(mapId, ICON_X, ICON_Y)) do
        local f = acquire()
        dress(f, cluster, mapId, ns.db.iconSize)
        if ns.OnWorldMarkerDressed then ns.OnWorldMarkerDressed(f) end
        z.frames[#z.frames + 1] = f
        local x, y = ns.BesideGameQuest(poi, cluster.x, cluster.y, 1.3, 1.9)
        Pins:AddWorldMapIconMap(z.ref, f, mapId, x / 100, y / 100, flag or HBD_PINS_WORLDMAP_SHOW_CURRENT or 0)
        if f.GetFrameLevel and f.SetFrameLevel then     -- over the dots
            local ok, lvl = pcall(f.GetFrameLevel, f)
            if ok and type(lvl) == "number" then pcall(f.SetFrameLevel, f, lvl + 1) end
        end
    end
    -- (on OpenMap's map: Leatrix Maps' points of the zone too, OpenMap part below)
    if ns.DrawLeatrixPoints and flag and flag ~= (HBD_PINS_WORLDMAP_SHOW_CURRENT or 0) then ns.DrawLeatrixPoints(z, mapId, flag) end
    rebuildUsed()
    return #z.frames
end

function ns.WorldZones() return worldZones end
function ns.WorldMarkers() return usedWorld end

function ns.RedrawWorld()
    if not Pins then return end
    if ns.DetachHighlights then ns.DetachHighlights() end
    for m in pairs(worldZones) do ns.ClearWorldZone(m) end
    Pins:RemoveAllWorldMapIcons(REF_WORLD)
    if not (ns.ready and ns.db.enabled and WorldMapFrame and WorldMapFrame:IsShown()) then return end
    local mapId = WorldMapFrame:GetMapID()
    if not mapId then return end
    if ns.OpenMapActive and ns.OpenMapActive() then
        ns.OpenMapRedraw()               -- the zones round the view (OpenMap part below)
    else
        ns.DrawWorldZone(mapId, HBD_PINS_WORLDMAP_SHOW_CURRENT or 0, REF_WORLD)
    end
    if ns.UpdateHighlight then ns.UpdateHighlight() end
end

local lastMiniMap
function ns.RedrawMinimap()
    if not Pins then return end
    if ns.DetachHighlights then ns.DetachHighlights() end
    Pins:RemoveAllMinimapIcons(REF_MINI)
    release(usedMini)
    if not (ns.ready and ns.db.enabled and ns.db.showMinimap) then return end
    local here = C_Map.GetBestMapForUnit("player")
    lastMiniMap = here
    if not here then return end
    local maps = { here }
    local info = C_Map.GetMapInfo(here)
    if info and info.parentMapID and info.mapType and info.mapType > 3 then maps[2] = info.parentMapID end
    local size = math.max(12, math.floor(ns.db.iconSize * 0.8))
    for _, m in ipairs(maps) do
        for _, dot in ipairs(ns.DotsFor(m)) do
            local f = acquire(true)
            dress(f, dot, m, size)
            Pins:AddMinimapIconMap(REF_MINI, f, m, dot.x / 100, dot.y / 100, false, false)
            usedMini[#usedMini + 1] = f
        end
        for _, cluster in ipairs(ns.ClustersFor(m, 0.15, 0.2)) do
            local f = acquire()
            dress(f, cluster, m, size)
            Pins:AddMinimapIconMap(REF_MINI, f, m, cluster.x / 100, cluster.y / 100, false, false)
            usedMini[#usedMini + 1] = f
        end
    end
    if ns.UpdateHighlight then ns.UpdateHighlight() end
end

function ns.RedrawAll()
    ns.RedrawWorld()
    ns.RedrawMinimap()
end

function ns.HookMaps()
    if not Pins then
        ns.Print("the map library HereBeDragons did not load: no markers can be drawn. Restart the game; if this stays, install Emberwake again.")
        return
    end
    local hooked = false
    local function hook()
        if hooked then return true end
        if not WorldMapFrame then return false end
        hooked = true
        local redraw = ns.Protect("worldmap", function() ns.RedrawWorld() end)
        WorldMapFrame:HookScript("OnShow", redraw)
        -- (on OpenMap's stitched map the zones round the view are on it already: OpenMap part below)
        local changed = ns.Protect("worldmap", function()
            if ns.OpenMapOnMapChanged and ns.OpenMapOnMapChanged() then
                if ns.UpdateHighlight then ns.UpdateHighlight() end
                return
            end
            ns.RedrawWorld()
        end)
        if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", changed) end
        if ns.OnWorldMapReady then ns.Protect("worldmapReady", ns.OnWorldMapReady)() end
        return true
    end
    if not hook() then
        local f = CreateFrame("Frame")
        f:RegisterEvent("ADDON_LOADED")
        f:SetScript("OnEvent", function(self)
            if hook() then self:UnregisterAllEvents() end
        end)
    end
    -- the minimap follows the map you are on (cities and sub-maps included)
    local z = CreateFrame("Frame")
    for _, e in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_ENTERING_WORLD" }) do pcall(z.RegisterEvent, z, e) end
    z:SetScript("OnEvent", ns.Protect("zone", function()
        if ns.ready and C_Map.GetBestMapForUnit("player") ~= lastMiniMap then ns.RedrawMinimap() end
    end))
end

---------------------------------------------------------------------------
-- Tooltip text
---------------------------------------------------------------------------
local STANDINGS = {
    { -42000, "Hated" }, { -6000, "Hostile" }, { -3000, "Unfriendly" }, { 0, "Neutral" },
    { 3000, "Friendly" }, { 9000, "Honored" }, { 21000, "Revered" }, { 42000, "Exalted" },
}
local function standingName(value)
    local name = "Neutral"
    for _, st in ipairs(STANDINGS) do if value >= st[1] then name = st[2] end end
    return name
end

local function factionName(id)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local d = ns.safe(C_Reputation.GetFactionDataByID, id)
        if d and d.name then return d.name end
    end
    if GetFactionInfoByID then
        local n = ns.safe(GetFactionInfoByID, id)
        if n then return n end
    end
    return "faction " .. id
end

local function where(qid, state)
    if state == "active" then return "in your quest log" end
    local s, m, x, y = ns.QuestLocation(qid)
    if s and m then
        return ("%s, %s (%.0f, %.0f)"):format(s.name, ns.MapName(m), x, y)
    elseif s then
        return s.name
    end
    local item = ns.itemStart[qid]
    if item then return "starts from the item " .. ns.ItemName(item) end
end

local function statusText(c, p)
    local pr = ns.Evaluate(c, p, true)
    if not pr then return "|cff808080not for you|r" end
    if pr.state == "done" then return "|cff00ff00done|r" end
    if pr.state == "active" then return "|cffffff00in your quest log|r" end
    if pr.state == "available" then
        local w = where(p, "available")
        return "|cff00ff00can accept now|r" .. (w and (" |cffaaaaaa- " .. w .. "|r") or "")
    end
    return "|cffff8000locked itself|r"
end

local HEADERS = {
    anyOf     = { one = "First complete:", many = "Complete one of:" },
    allOf     = { one = "First complete:", many = "Complete all of:" },
    startWith = { one = "Accept or complete:", many = "Accept or complete:" },
}
local GREY_TEXT = {
    profession = "profession quest", class = "class quest", special = "special quest",
    event = "holiday event", reputation = "reputation quest", repeatable = "repeatable quest",
    ["hand-in"] = "hand-in", chain = "it unlocks quests that are still worth doing",
}

-- Adds the lines of one quest to a tooltip. `brief`: title and one reason line only.
function ns.AddQuestLines(tt, c, qid, r, brief)
    local title = ns.QuestLevelText(qid) .. ns.QuestName(qid) .. ns.TypeTag(qid)
    local state = r.state
    if state == "available" then
        tt:AddLine(iconTag("available") .. " " .. title, 1, 0.82, 0)
        tt:AddLine(r.learned and "      Can accept now (seen on offer here)" or "      Can accept now", 0.2, 1, 0.2)
    elseif state == "drop" then
        local item = r.item
        local src = item and ns.dropSources[item]
        tt:AddLine(iconTag("drop") .. " " .. title, 1, 0.82, 0)
        tt:AddLine("      Starts from an item: |cffffffff" .. (item and ns.ItemName(item) or "?") .. "|r", 0.2, 1, 0.2)
        if not brief then
            if src and #src.names > 0 then
                local list = {}
                for i, n in ipairs(src.names) do
                    if i > 5 then list[#list + 1] = ("and %d more"):format(#src.names - 5) break end
                    list[#list + 1] = n
                end
                tt:AddLine("      " .. (src.sold and "Sold by: " or "Drops from: ") .. table.concat(list, ", "), 0.85, 0.85, 0.85, true)
            end
            tt:AddLine("      Right-click the item in your bags to start the quest", 0.6, 0.6, 0.6)
        end
    elseif state == "handin" or state == "handinMissing" then
        local items, anyOf = ns.HandinItems(qid)
        if state == "handin" then
            tt:AddLine(iconTag("handin") .. " " .. title, 1, 0.82, 0)
            tt:AddLine("      Hand-in: you carry what it asks for", 0.2, 1, 0.2)
        else
            tt:AddLine(iconTag("handinMissing") .. " " .. title, 0.65, 0.65, 0.7)
            tt:AddLine("      Hand-in: bring " .. (anyOf and "one of:" or (#items > 1 and "all of:" or "")), 1, 0.35, 0.35)
        end
        if #items == 0 then tt:AddLine("        (which items is not known)", 0.6, 0.6, 0.6) end
        local sorted = {}
        for i, item in ipairs(items) do sorted[i] = item end
        table.sort(sorted, function(a, b)
            local ha, hb = ns.ItemCount(a) > 0, ns.ItemCount(b) > 0
            if ha ~= hb then return ha end
            return a < b
        end)
        local limit = brief and 2 or 6
        for i, item in ipairs(sorted) do
            if i > limit then
                tt:AddLine(("        ... and %d more"):format(#sorted - limit), 0.6, 0.6, 0.6)
                break
            end
            local have = ns.ItemCount(item)
            local need, known = 1, false
            if not anyOf then need, known = ns.Amount(qid, item) end
            local color = have >= need and "|cff00ff00" or "|cffff5555"
            local amount
            if anyOf or (need == 1 and not known) then
                amount = ("you have %d"):format(have)   -- how many it wants isn't known yet
            else
                amount = ("%d/%d"):format(have, need)
            end
            tt:AddLine(("        - %s  %s(%s)|r"):format(ns.ItemName(item), color, amount), 1, 1, 1)
        end
    else
        tt:AddLine(iconTag("locked") .. " " .. title, 0.65, 0.65, 0.7)
        for _, reason in ipairs(r.reasons or {}) do
            if reason.kind == "level" then
                tt:AddLine(("      Requires level %d (you are %d)"):format(reason.level, c.level), 1, 0.35, 0.35)
            elseif reason.kind == "rep" then
                tt:AddLine(("      Requires %s with %s"):format(standingName(reason.value), factionName(reason.faction)), 1, 0.35, 0.35)
            elseif reason.kind == "skill" then
                local prof = ns.QProf and ns.safe(ns.QProf.GetProfessionName, ns.QProf, reason.skill) or ("skill " .. reason.skill)
                tt:AddLine(("      Requires %s %d"):format(prof, reason.value), 1, 0.35, 0.35)
            else
                local h = HEADERS[reason.kind]
                tt:AddLine("      " .. (#reason.quests > 1 and h.many or h.one), 1, 0.35, 0.35)
                for i, p in ipairs(reason.quests) do
                    if i > (brief and 2 or 4) then tt:AddLine(("        ... and %d more"):format(#reason.quests - i + 1), 0.6, 0.6, 0.6) break end
                    tt:AddLine("        - " .. ns.QuestLevelText(p) .. ns.QuestName(p) .. "  " .. statusText(c, p), 1, 1, 1, true)
                end
            end
        end
        if not brief then
            local nextQ, st = ns.NextStep(c, r)
            if nextQ then
                local w = where(nextQ, st)
                tt:AddLine("      Next step: " .. ns.QuestLevelText(nextQ) .. ns.QuestName(nextQ), 0.35, 0.8, 1)
                if w then tt:AddLine("        " .. w, 0.35, 0.8, 1) end
            end
        end
    end
    if brief then return end
    local why = c.keptGrey and c.keptGrey[qid]
    if type(why) == "table" then
        tt:AddLine(("      Low-level, but its reward is still useful: %s (%s)")
            :format(ns.ItemName(why.item), why.kind == "bag" and "a bag" or "an upgrade for you"), 0.4, 0.9, 1, true)
    elseif why then
        tt:AddLine("      Low-level, still shown: " .. (GREY_TEXT[why] or why), 0.6, 0.6, 0.6)
    end
    if r.hidden == "user" then
        tt:AddLine("      Hidden by you", 1, 0.6, 0.2)
    elseif r.hidden == "npc" then
        tt:AddLine("      Hidden: the quest giver didn't offer it last time", 1, 0.6, 0.2)
    end
end

-- The quests of a quest giver that have a marker right now, best first
function ns.ShownQuests(s, c)
    local list = {}
    for _, qid in ipairs(s.quests) do
        local r = ns.ResultAt(s, qid, c)
        if r and ns.TypeShown(r) then list[#list + 1] = { id = qid, r = r } end
    end
    table.sort(list, function(a, b)
        local ha, hb = a.r.hidden and 1 or 0, b.r.hidden and 1 or 0
        if ha ~= hb then return ha < hb end
        local ra, rb = ns.RANK[a.r.state] or 0, ns.RANK[b.r.state] or 0
        if ra ~= rb then return ra > rb end
        if (a.r.qLevel or 0) ~= (b.r.qLevel or 0) then return (a.r.qLevel or 0) < (b.r.qLevel or 0) end
        return a.id < b.id
    end)
    return list
end

function ns.ShowTooltip(frame)
    local cluster, c = frame.cluster, ns.ctx
    if not (cluster and c) then return end
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    local budget, first, drops = 8, true, false
    for _, s in ipairs(cluster.starters) do
        local list = ns.ShownQuests(s, c)
        if #list > 0 then
            if not first then GameTooltip:AddLine(" ") end
            first = false
            if s.kind == "drop" then
                local src = ns.dropSources[s.id]
                drops = drops or #(s.spawns[frame.uiMap] or {}) > 1
                GameTooltip:AddLine(s.name .. (src and src.sold and " |cffaaaaaa(item, sold here)|r" or " |cffaaaaaa(item, drops here)|r"), 1, 1, 1)
            else
                GameTooltip:AddLine(s.name, 1, 1, 1)
            end
            for i, e in ipairs(list) do
                if budget <= 0 then
                    GameTooltip:AddLine(("+%d more quests"):format(#list - i + 1), 0.6, 0.6, 0.6)
                    break
                end
                budget = budget - 1
                ns.AddQuestLines(GameTooltip, c, e.id, e.r)
            end
        end
    end
    GameTooltip:AddLine(" ")
    if drops then
        GameTooltip:AddLine(cluster.dot and "The quest's icon is in the middle of these dots" or "Small dots: the other places to get the item", 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine((cluster.state == "locked" and "Click: waypoint to the next step" or "Click: waypoint here")
        .. (cluster.faded and "  |  Shift-click: show again" or "  |  Shift-click: hide"), 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Clicks: waypoint, or Shift to hide / show again
---------------------------------------------------------------------------
function ns.SetWaypoint(m, x, y, title)
    if TomTom and TomTom.AddWaypoint then
        if ns.lastUid and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, ns.lastUid) end
        ns.lastUid = TomTom:AddWaypoint(m, x / 100, y / 100,
            { title = title, persistent = false, minimap = true, world = true, crazy = true })
    elseif C_Map.SetUserWaypoint and UiMapPoint then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(m, x / 100, y / 100))
        ns.lastUserPoint = { m = m, x = x, y = y }     -- ours: QuestReady may clear it again later
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
    else
        ns.Print("no waypoint could be set (install TomTom for an arrow).")
        return
    end
    ns.Print("Waypoint: " .. title)
end

local function toggleHidden(cluster)
    local c = ns.ctx
    local n = 0
    if cluster.faded then
        for _, s in ipairs(cluster.starters) do
            for _, e in ipairs(ns.ShownQuests(s, c)) do
                if e.r.hidden then ns.UnhideQuest(e.id); n = n + 1 end
            end
        end
        ns.Print(("%d quest%s shown again."):format(n, n == 1 and "" or "s"))
    else
        for _, s in ipairs(cluster.starters) do
            for _, e in ipairs(ns.ShownQuests(s, c)) do
                if not e.r.hidden then ns.HideQuest(e.id); n = n + 1 end
            end
        end
        ns.Print(("%d quest%s hidden. Bring them back from the map button > |cffffffffHidden quests|r (or /emberwake hidden).")
            :format(n, n == 1 and "" or "s"))
    end
    GameTooltip:Hide()
    ns.ScheduleRefresh(0)
    if ns.RefreshHiddenPanel then ns.RefreshHiddenPanel() end
end

function ns.PinClicked(frame)
    local cluster, c = frame.cluster, ns.ctx
    if not (cluster and c) then return end
    if IsShiftKeyDown and IsShiftKeyDown() then
        toggleHidden(cluster)
        return
    end
    local s = cluster.starters[1]
    if cluster.state == "locked" then
        for _, st in ipairs(cluster.starters) do
            for _, qid in ipairs(st.quests) do
                local nextQ, state = ns.NextStep(c, c.cache[qid])
                if nextQ and state == "available" then
                    local giver, m, x, y = ns.QuestLocation(nextQ)
                    if m then
                        ns.SetWaypoint(m, x, y, ns.QuestName(nextQ) .. " (" .. giver.name .. ")")
                        return
                    end
                end
            end
        end
    end
    ns.SetWaypoint(frame.uiMap, frame.x, frame.y, s.name)
end

-- QuestReady alongside OpenMap (one seamless world map: every zone stitched together)
--
-- On OpenMap's stitched map you see more than the one zone the map is "on" underneath, and that
-- zone only changes once the view has stood still for a moment. Drawing only that zone's markers
-- made them pop in late, and left the neighbouring zones empty. So, while the map is stitched:
--   * every zone round the view gets its markers, put on the map early (unseen) so nothing has
--     to load at the moment they should show
--   * a zone's markers fade in as you zoom in on it, once it fills most of the view (OpenMap itself
--     switches over at about 90%); they are always fully shown or not at all, never left part way
--   * zoomed in, a zone that comes into view while you move the map fades in
--   * zoomed out (continents, the whole world) there are none, as on the game's own map
-- Everything goes through OpenMap's public API (OpenMapAPI); without OpenMap, or on a map it
-- doesn't stitch (dungeons), the markers are drawn exactly as before.
-- Also here: which zone the cursor is over (a click on the empty map clears the selected spot only
-- on that spot's own zone), and whether one of OpenMap's own pins marks a spot already.
do

    local OM = {}
    ns.OM = OM

    OM.SHOW_FILL = 0.6        -- they fade in (fully, never part way) once the zone fills this much of the view
    OM.HIDE_FILL = 0.5        -- ... and fade out below this (a gap, so a zoom step back and forth doesn't blink)
    OM.MARGIN = 0.6           -- on opening, zones up to this far past the view's edge (in view sizes) are put on
                              -- the map at once; every other zone follows a few a frame, and all stay on (unseen)
    OM.FADE_TIME = 0.3        -- seconds a fade takes
    OM.LOADS_PER_FRAME = 3    -- zones put on the map per frame after opening (no hitch)
    OM.REFILL_MOVE = 0.4      -- OpenMap places map-library icons only round the view it had when the map underneath
                              -- last changed (out to 1.5 view half-sizes): once the view has moved this many
                              -- half-sizes from there (or zoomed out a quarter), the icons are placed again for the view
    OM.REFILL_EVERY = 0.2     -- ... at most this often (seconds), and only while markers show

    local SHOW_PARENT = HBD_PINS_WORLDMAP_SHOW_PARENT or 1   -- (not "current map only": OpenMap places those on neighbouring zones)
    local REF = "QuestReadyWorld@"

    local function num(x)
        if type(x) ~= "number" then return nil end
        if issecretvalue and issecretvalue(x) then return nil end
        if x ~= x or x == math.huge or x == -math.huge then return nil end
        return x
    end

    local function API()
        local a = _G.OpenMapAPI
        if type(a) == "table" and type(a.IsStitched) == "function" and type(a.GetView) == "function"
            and type(a.WorldFromMap) == "function" then
            return a
        end
    end

    local function call(fn, ...)
        local ok, a, b, c = pcall(fn, ...)
        if ok then return a, b, c end
    end

    -- OpenMap's stitched map is up (and the world map shown)
    function ns.OpenMapActive()
        local api = API()
        if not (api and WorldMapFrame and WorldMapFrame:IsShown()) then return false end
        return call(api.IsStitched) == true
    end

    ---------------------------------------------------------------------------
    -- Where zones are, and what the view shows (OpenMap's world: 0..1 across and down)
    ---------------------------------------------------------------------------
    local rects = {}          -- uiMapID -> { l, t, r, b } on the stitched world, or false (not part of it)
    local function Rect(m)
        local r = rects[m]
        if r ~= nil then return r or nil end
        local api = API()
        r = false
        if api and type(m) == "number" then
            local l, t = call(api.WorldFromMap, m, 0, 0)
            local rr, b = call(api.WorldFromMap, m, 1, 1)
            l, t, rr, b = num(l), num(t), num(rr), num(b)
            if l and t and rr and b and rr > l and b > t then r = { l, t, rr, b } end
        end
        rects[m] = r
        return r or nil
    end
    OM.Rect = Rect
    function OM.ForgetRects() wipe(rects) end   -- (measured again: the map closed, or OpenMap's world changed)

    -- the view: its centre and half its size, in world units; nil when not known
    local function View()
        local api = API()
        if not api then return end
        local u, v, zoom = call(api.GetView)
        u, v, zoom = num(u), num(v), num(zoom)
        if not (u and v and zoom and zoom > 0) then return end
        -- the size from the map's own canvas: how much of the map underneath the window shows
        local hw, hh
        local host = WorldMapFrame:GetMapID()
        local r = host and Rect(host)
        local sc = WorldMapFrame.ScrollContainer
        local canvas = WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas()
        if r and sc and canvas and sc.GetCanvasScale then
            local scale = num(call(sc.GetCanvasScale, sc))
            local cw, ch = num(canvas:GetWidth()), num(canvas:GetHeight())
            local sw, sh = num(sc:GetWidth()), num(sc:GetHeight())
            if scale and cw and ch and sw and sh and scale > 0 and cw > 0 and ch > 0 and sw > 0 and sh > 0 then
                hw = sw / (cw * scale) * (r[3] - r[1]) / 2
                hh = sh / (ch * scale) * (r[4] - r[2]) / 2
            end
        end
        if not hw then hw, hh = 0.5 / zoom, 0.5 / zoom end   -- (zoom 1: the whole world fits)
        return u, v, hw, hh
    end
    OM.View = View

    -- how much of the view a zone fills (1: as big as the view), and how far it is from the view
    -- (0: in view; 1: one view size past its edge). Its size across and down taken together
    -- (their geometric mean), so a long thin zone (the Barrens) doesn't count as filling the view
    -- as soon as its length does, and show long before a square one
    local function Measure(r, u, v, hw, hh)
        local fill = math.sqrt(((r[3] - r[1]) / (2 * hw)) * ((r[4] - r[2]) / (2 * hh)))
        local dx = math.max(0, r[1] - (u + hw), (u - hw) - r[3]) / (2 * hw)
        local dy = math.max(0, r[2] - (v + hh), (v - hh) - r[4]) / (2 * hh)
        return fill, math.max(dx, dy)
    end
    OM.Measure = Measure

    -- shown or not, nothing in between: in view and big enough (with a gap, see HIDE_FILL)
    local function Shown(fill, away, was)
        if away > 0 then return false end
        return fill >= (was and OM.HIDE_FILL or OM.SHOW_FILL)
    end
    OM.Shown = Shown

    ---------------------------------------------------------------------------
    -- The zones on the map, and their fade
    ---------------------------------------------------------------------------
    local alpha = {}          -- uiMapID -> how far its markers are shown (0..1), now (between only while fading)
    local target = {}         -- uiMapID -> where that's heading: 0 or 1
    local leaAlpha = {}       -- the same for its Leatrix Maps points (only the zone in the view's centre shows them)
    local leaTarget = {}
    local candidates          -- the maps that have markers and are on the stitched world (nil: to be listed)
    local drawnStitched = false
    local placedAgain = false  -- HereBeDragons placed every icon again (the map underneath changed): fade applied anew
    OM.alpha, OM.target, OM.leaAlpha = alpha, target, leaAlpha

    local function Candidates()
        if candidates then return candidates end
        candidates = {}
        local seen = {}
        for m in pairs(ns.mapIndex or {}) do
            if Rect(m) then candidates[#candidates + 1] = m seen[m] = true end
        end
        -- (zones with Leatrix Maps' points: drawn with the markers, OpenMap part below)
        for m in pairs(ns.LeatrixPointMaps and ns.LeatrixPointMaps() or {}) do
            if not seen[m] and Rect(m) then candidates[#candidates + 1] = m seen[m] = true end
        end
        table.sort(candidates)
        return candidates
    end

    -- Our markers over OpenMap's own icons: its townsfolk (a fishing trainer, vendors ...) were drawn
    -- on top and covered a marker at the same NPC. OpenMap's icon sets sit at its frame level type
    -- PIN_FRAME_LEVEL_OPENMAP_ICONS and up to 5 levels over it; Questie's quest icons are put just above
    -- them (OpenMap's Extras.lua), ours go there too. Only our own marker frame is raised, never the
    -- map's pin that holds it; never lowered. HereBeDragons placing it again resets it (SetParent), so
    -- it is raised again in Apply, which runs then (placedAgain) and on every fade step.
    OM.ICONS_ABOVE = 6
    local function IconsTop()
        local map = WorldMapFrame
        local fl = map and type(map.GetPinFrameLevelsManager) == "function" and map:GetPinFrameLevelsManager()
        if type(fl) ~= "table" or type(fl.GetValidFrameLevel) ~= "function" then return end
        local ok, lvl = pcall(fl.GetValidFrameLevel, fl, "PIN_FRAME_LEVEL_OPENMAP_ICONS")
        if not ok or type(lvl) ~= "number" or (issecretvalue and issecretvalue(lvl)) then return end
        return lvl + OM.ICONS_ABOVE
    end
    OM.IconsTop = IconsTop
    local function Lift(f)
        if not (f.GetFrameLevel and f.SetFrameLevel) then return end
        local top = IconsTop()
        if not top then return end
        if not f.qrDot then top = top + 1 end      -- (an icon lies over the dots)
        local ok, lvl = pcall(f.GetFrameLevel, f)
        if ok and type(lvl) == "number" and lvl < top then
            -- (not fixed: 2.65 fixed it, and the report showed markers kept below their own map pin)
            f:SetFrameLevel(top)
            OM.lifted = top
        end
    end

    -- (unseen also means no mouse: HereBeDragons shows its icons again itself each time it places
    -- them, so a marker faded right out must not catch the pointer either)
    local function Apply(f, a)
        Lift(f)
        local own = f.qrAlpha or 1
        if a <= 0.01 then
            f:SetAlpha(0)
            f:Hide()
            if f.EnableMouse then f:EnableMouse(false) end
        else
            f:SetAlpha(own * a)
            if f.EnableMouse then f:EnableMouse(true) end
            f:Show()
        end
    end

    local function ApplyZone(m)
        local z = ns.WorldZones()[m]
        if not z then return end
        local a = alpha[m] or 0
        for _, f in ipairs(z.frames) do Apply(f, a) end
        local la = leaAlpha[m] or 0
        for _, f in ipairs(z.lea or {}) do Apply(f, la) end
    end

    -- the selected spot's own pin (Highlight.lua), faded with its zone
    local function ApplyRound()
        if not drawnStitched then return end
        if not ns.HighlightRoundPin then return end
        local f, m = ns.HighlightRoundPin()
        -- (a spot on a map that isn't part of OpenMap's world: only ever on its own map, shown in full)
        if f and m and f.qrStitched then Apply(f, Rect(m) and (alpha[m] or 0) or 1) end
    end
    OM.ApplyRound = ApplyRound

    -- a marker just put on the map: as shown as its zone is (none yet for a zone just loaded)
    function ns.OnWorldMarkerDressed(f)
        if not (drawnStitched and ns.OpenMapActive()) then return end
        Apply(f, alpha[f.uiMap] or 0)
    end

    ---------------------------------------------------------------------------
    -- Questie's own map icons, shown with ours: on the stitched map each one fades in and out with
    -- its zone, as QuestReady's markers do (the player asked for it: they appeared long before ours).
    -- Only the map's pin that holds the icon is faded or hidden (its alpha multiplies the icon's, so
    -- Questie's own fading of an icon stays as it is); the icon itself, and Questie's data, are
    -- never touched. Every pin goes back to shown and full alpha when the map closes or stops being
    -- stitched.
    ---------------------------------------------------------------------------
    OM.QUESTIE_EVERY = 0.2    -- seconds between looks for icons Questie has put on the map since
    local questieTouched = {} -- pin -> true: pins we've faded or hidden
    local questieWait = 0
    local questiePins         -- the last look's { pin, uiMapID } list (nil: look again)
    local questieMaps = {}    -- the zones those icons are on: their fades kept every frame

    -- Questie's copy of the map library (its own, not the shared one), or nil
    local function QuestieHBD()
        local loader = _G.QuestieLoader
        local mods = type(loader) == "table" and rawget(loader, "_modules")
        local hbd = type(mods) == "table" and rawget(mods, "HBDPins")
        if type(hbd) == "table" and type(hbd.worldmapPins) == "table" and type(hbd.worldmapProvider) == "table"
            and hbd.worldmapPinTemplate then
            return hbd
        end
    end
    OM.QuestieHBD = QuestieHBD

    -- Questie's pins on the map now, each with the zone its icon is on: { { pin, uiMapID }, ... }
    local function QuestiePins()
        local hbd = QuestieHBD()
        local out = {}
        if not hbd then return out end
        local map = call(hbd.worldmapProvider.GetMap, hbd.worldmapProvider)
        if not (map and type(map.EnumeratePinsByTemplate) == "function") then return out end
        pcall(function()
            for pin in map:EnumeratePinsByTemplate(hbd.worldmapPinTemplate) do
                local icon = pin.icon
                local info = icon and hbd.worldmapPins[icon]
                local m = type(info) == "table" and num(info.uiMapID)
                if m then out[#out + 1] = { pin, m } end
            end
        end)
        return out
    end

    local function ApplyQuestie(pins)
        for _, e in ipairs(pins) do
            local pin, m = e[1], e[2]
            local a = Rect(m) and (alpha[m] or 0) or 1
            -- (set only where it differs: looked at every frame, so a pin shown again by someone else,
            -- OpenMap's zoom fade or the map library placing it, is hidden again at once)
            if a < 0.999 or questieTouched[pin] then
                questieTouched[pin] = true
                if a <= 0.01 then
                    if pin:IsShown() then pin:SetAlpha(0) pin:Hide() end
                else
                    if not pin:IsShown() then pin:Show() end
                    local now = num(pin:GetAlpha())
                    if not now or math.abs(now - a) > 0.001 then pin:SetAlpha(a) end
                end
            end
        end
    end

    local function ReleaseQuestie()
        for pin in pairs(questieTouched) do
            pcall(pin.SetAlpha, pin, 1)
            pcall(pin.Show, pin)
        end
        wipe(questieTouched)
        wipe(questieMaps)
        questieWait, questiePins = 0, nil
    end
    OM.ReleaseQuestie = ReleaseQuestie

    ---------------------------------------------------------------------------
    -- Leatrix Maps' points of interest (zone crossing arrows, spirit healers, flight points ...).
    -- Leatrix Maps draws them only for the map underneath, which OpenMap switches once the view has
    -- stood still a moment: so they came late, and only for one zone. On the stitched map QuestReady
    -- draws them itself, put on the map with the markers; only the zone in the view's centre shows
    -- them, faded in at the markers' zoom; Leatrix Maps' own are kept unseen there (alpha only: they take no mouse,
    -- and get full alpha back when the map closes or stops being stitched).
    -- Where the points come from: Leatrix Maps' own list when it offers one (_G.LeatrixMapsIcons, with
    -- _G.LeatrixMapsShouldShow for its settings), else the points it has drawn for a zone, learned
    -- (kept in QuestReadyDB.leatrixPoints: a zone shows them early once its map has been open once).
    ---------------------------------------------------------------------------
    OM.LEA_SCALE = 0.45       -- their size against Leatrix Maps' own (theirs: its art's size x 0.7 on the canvas)
    local LEA_ICONS = {       -- (Leatrix Maps' own: POIIcons)
        Dungeon = { atlas = "Dungeon", size = 46 },
        Raid = { atlas = "Raid", size = 46 },
        FlightA = { atlas = "TaxiNode_Alliance", size = 30 },
        FlightH = { atlas = "TaxiNode_Horde", size = 30 },
        FlightN = { atlas = "TaxiNode_Neutral", size = 30 },
        Spirit = { atlas = "Vehicle-TempleofKotmogu-GreenBall", size = 28 },
        TravelA = { texture = "Interface\\AddOns\\Leatrix_Maps\\Leatrix_Maps.blp", size = 46, coords = { 0, 0.125, 0.375, 0.5 } },
        TravelH = { texture = "Interface\\AddOns\\Leatrix_Maps\\Leatrix_Maps.blp", size = 46, coords = { 0.125, 0.25, 0.375, 0.5 } },
        TravelN = { texture = "Interface\\AddOns\\Leatrix_Maps\\Leatrix_Maps.blp", size = 46, coords = { 0.25, 0.375, 0.375, 0.5 } },
        PortalA = { atlas = "MagePortalAlliance", size = 32 },
        PortalH = { atlas = "MagePortalHorde", size = 32 },
        PortalN = { atlas = "MagePortalAlliance", size = 32 },
        Dunraid = { texture = "Interface\\AddOns\\Leatrix_Maps\\Leatrix_Maps.blp", size = 46, coords = { 0.375, 0.5, 0.375, 0.5 } },
        Arrow = { atlas = "Garr_LevelUpgradeArrow", width = 48, height = 54 },
    }
    local leaPool = {}
    local leaOwn = {}          -- Leatrix Maps' own pins we've made unseen -> true
    local leaPins              -- the last look's list of them (nil: look again)
    local leaMapsCache         -- uiMapID -> true: zones with points (nil: list again)

    local function LeatrixLoaded()
        local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
        return loaded and call(loaded, "Leatrix_Maps") and true or false
    end

    -- a zone's points: { { kind, x, y, name, sub, rotation, destination }, ... } (x, y 0-100)
    local function LeaRows(m)
        local icons = rawget(_G, "LeatrixMapsIcons")
        if type(icons) == "table" then
            local should = rawget(_G, "LeatrixMapsShouldShow")
            local out = {}
            for _, row in ipairs(type(icons[m]) == "table" and icons[m] or {}) do
                if type(row) == "table" and LEA_ICONS[row[1]] and (type(should) ~= "function" or call(should, row[1])) then
                    out[#out + 1] = { row[1], row[2], row[3], row[4], row[5], row[12], row[13] }
                end
            end
            return out
        end
        local learned = ns.db and type(ns.db.leatrixPoints) == "table" and ns.db.leatrixPoints[m]
        return type(learned) == "table" and learned or {}
    end

    function ns.LeatrixPointMaps()
        if not LeatrixLoaded() then return {} end
        if leaMapsCache then return leaMapsCache end
        leaMapsCache = {}
        local icons = rawget(_G, "LeatrixMapsIcons")
        local from = type(icons) == "table" and icons or (ns.db and ns.db.leatrixPoints) or {}
        for m in pairs(from) do if type(m) == "number" then leaMapsCache[m] = true end end
        return leaMapsCache
    end

    local function LeaFrame()
        local f = table.remove(leaPool)
        if f then return f end
        f = CreateFrame("Button", nil, UIParent)
        f.tex = f:CreateTexture(nil, "ARTWORK")
        f.tex:SetAllPoints()
        f:SetScript("OnEnter", function(self)
            local row = self.leaRow
            if not row then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(tostring(row[4] or ""), 1, 1, 1)
            if row[5] then GameTooltip:AddLine(tostring(row[5]), 0.8, 0.8, 0.8, true) end
            GameTooltip:Show()
        end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f:RegisterForClicks("LeftButtonUp")
        -- (a zone crossing or a portal: its map, as Leatrix Maps does)
        f:SetScript("OnClick", ns.Protect("leatrixClick", function(self)
            local row = self.leaRow
            local dest = row and num(row[7])
            if dest and (row[1] == "Arrow" or tostring(row[1]):find("^Portal")) and WorldMapFrame.SetMapID then
                WorldMapFrame:SetMapID(dest)
            end
        end))
        return f
    end

    function ns.DrawLeatrixPoints(z, m, flag)
        if not (Pins and LeatrixLoaded()) then return end
        z.lea = z.lea or {}
        for _, row in ipairs(LeaRows(m)) do
            local icon, x, y = LEA_ICONS[row[1]], num(row[2]), num(row[3])
            if icon and x and y then
                local f = LeaFrame()
                f.leaRow = row
                local k = OM.LEA_SCALE
                f:SetSize((icon.width or icon.size) * k, (icon.height or icon.size) * k)
                f.tex:SetTexCoord(0, 1, 0, 1)
                if icon.atlas then f.tex:SetAtlas(icon.atlas) else
                    f.tex:SetTexture(icon.texture)
                    local c = icon.coords
                    if c then f.tex:SetTexCoord(c[1], c[2], c[3], c[4]) end
                end
                if f.tex.SetRotation then f.tex:SetRotation(num(row[6]) or 0) end
                f.qrAlpha = nil
                Apply(f, leaAlpha[m] or 0)
                z.lea[#z.lea + 1] = f
                Pins:AddWorldMapIconMap(z.ref, f, m, x / 100, y / 100, flag)
            end
        end
    end

    function ns.ReleaseLeatrixPoints(list)
        for i = #list, 1, -1 do
            local f = list[i]
            f:Hide()
            f:ClearAllPoints()
            f.leaRow = nil
            leaPool[#leaPool + 1] = f
            list[i] = nil
        end
    end

    -- Leatrix Maps' own pins on the map now
    local function LeatrixPins()
        local out = {}
        local canvas = WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas()
        if not (canvas and canvas.GetChildren) then return out end
        for _, f in ipairs({ canvas:GetChildren() }) do
            if type(f) == "table" and rawget(f, "isLeaMapsPin") then out[#out + 1] = f end
        end
        return out
    end

    -- theirs unseen (ours stand in for them), and the points they show learned for the map underneath
    local function StepLeatrix(rescan)
        if rescan or not leaPins then
            leaPins = LeatrixPins()
            if rawget(_G, "LeatrixMapsIcons") == nil and ns.db then
                local host = WorldMapFrame:GetMapID()
                local rows = {}
                for _, pin in ipairs(leaPins) do
                    local d = rawget(pin, "data")
                    if pin:IsShown() and type(d) == "table" and LEA_ICONS[d[1]] then
                        rows[#rows + 1] = { d[1], d[2], d[3], d[4], d[5], d[12], d[13] }
                    end
                end
                if host and #rows > 0 then
                    ns.db.leatrixPoints = type(ns.db.leatrixPoints) == "table" and ns.db.leatrixPoints or {}
                    local had = ns.db.leatrixPoints[host]
                    ns.db.leatrixPoints[host] = rows
                    if not had then
                        -- (a zone learned: its points drawn from now on, starting with this one)
                        leaMapsCache, candidates = nil, nil
                        local z = ns.WorldZones()[host]
                        if z and not (z.lea and #z.lea > 0) then ns.DrawLeatrixPoints(z, host, SHOW_PARENT) end
                    end
                end
            end
        end
        for _, pin in ipairs(leaPins) do
            if not leaOwn[pin] or pin:GetAlpha() > 0 then
                leaOwn[pin] = true
                pin:SetAlpha(0)
            end
        end
    end

    local function LeaSource()
        if not LeatrixLoaded() then return "none (not loaded)" end
        if rawget(_G, "LeatrixMapsIcons") then return "its list" end
        local n = 0
        for _ in pairs(ns.db and ns.db.leatrixPoints or {}) do n = n + 1 end
        return ("learned, %d zones"):format(n)
    end

    local function ReleaseLeatrix()
        for pin in pairs(leaOwn) do pcall(pin.SetAlpha, pin, 1) end
        wipe(leaOwn)
        leaPins = nil
    end

    -- The zone the view is centred on (a zone, not a city or a continent: the smallest one under the
    -- centre among those with markers, Questie's icons or the selected spot), and how much of the view
    -- it fills; nil over the sea or nothing known (then each zone goes by its own size)
    local isZone = {}             -- uiMapID -> whether the game calls it a zone
    local focusWas = false        -- whether the last look showed them (the gap between SHOW and HIDE)
    local function IsZone(m)
        local z = isZone[m]
        if z == nil then
            local info = C_Map and C_Map.GetMapInfo and call(C_Map.GetMapInfo, m)
            z = type(info) == "table" and info.mapType == 3 or false
            isZone[m] = z
        end
        return z
    end
    local function FocusFill(u, v, hw, hh, tm)
        local best, bestArea
        local function try(m)
            local r = Rect(m)
            if not (r and u >= r[1] and u <= r[3] and v >= r[2] and v <= r[4] and IsZone(m)) then return end
            local area = (r[3] - r[1]) * (r[4] - r[2])
            if not bestArea or area < bestArea then best, bestArea = r, area end
        end
        -- (the zone whose land is under the centre, asked of OpenMap: a neighbour's map rectangle can
        -- reach over it and be smaller; else the smallest rectangle round the centre)
        local api = API()
        if api and type(api.MapAt) == "function" then
            local at = call(api.MapAt, u, v)
            for _ = 1, 8 do
                if type(at) ~= "number" or at == 0 then break end
                if IsZone(at) then try(at) break end
                local info = C_Map and C_Map.GetMapInfo and call(C_Map.GetMapInfo, at)
                if not (type(info) == "table" and info.mapType and info.mapType > 3) then break end
                at = info.parentMapID
            end
        end
        if not best then
            for _, m in ipairs(Candidates()) do try(m) end
            for m in pairs(questieMaps) do try(m) end
            if tm then try(tm) end
        end
        if not best then OM.lastFocus = nil return nil end
        local fill = Measure(best, u, v, hw, hh)
        for m, r in pairs(rects) do if r == best then OM.lastFocus = m break end end
        OM.lastFill = fill
        return fill
    end

    -- the zone whose Leatrix Maps points show: the smallest one with points under the view's centre
    -- (a zone's map is a rectangle that takes in some of its neighbours too: Stonetalon's reaches into
    -- Ashenvale, and is smaller, so the zone under the centre is asked of OpenMap first: its land)
    local function LeaFocus(u, v)
        local api = API()
        local points = ns.LeatrixPointMaps and ns.LeatrixPointMaps() or {}
        if api and type(api.MapAt) == "function" then
            local at = call(api.MapAt, u, v)
            for _ = 1, 8 do
                if type(at) ~= "number" or at == 0 then break end
                if points[at] then OM.lastLeaFocus = at return at end
                local info = C_Map and C_Map.GetMapInfo and call(C_Map.GetMapInfo, at)
                if not (type(info) == "table" and info.mapType and info.mapType > 3) then break end   -- (up from a city or a part, not past the zone)
                at = info.parentMapID
            end
            if type(at) == "number" and at ~= 0 then OM.lastLeaFocus = nil return nil end   -- (a zone without points)
        end
        local best, bestArea
        for m in pairs(ns.LeatrixPointMaps and ns.LeatrixPointMaps() or {}) do
            local r = Rect(m)
            if r and u >= r[1] and u <= r[3] and v >= r[2] and v <= r[4] then
                local area = (r[3] - r[1]) * (r[4] - r[2])
                if not bestArea or area < bestArea then best, bestArea = m, area end
            end
        end
        OM.lastLeaFocus = best
        return best
    end

    -- OpenMap puts map-library icons (ours, Questie's) on its map only round the view it had when the
    -- map underneath last changed, so after a long pan (the other side of the world) they came only
    -- once it switched the map underneath, ~0.6 s after the view stood still. Asking the libraries to
    -- place them again (what a map change does) puts the ones round the view now on at once.
    local refillView          -- { u, v, hw, hh }: the view the icons were last placed for
    local refillWait = 0
    local function Placed(u, v, hw, hh) refillView = { u, v, hw, hh } end
    OM.refills = 0
    local function Refill(u, v, hw, hh, elapsed)
        refillWait = refillWait - (elapsed or 0)
        local r = refillView
        if not r then Placed(u, v, hw, hh) return false end
        local moved = math.abs(u - r[1]) > r[3] * OM.REFILL_MOVE or math.abs(v - r[2]) > r[4] * OM.REFILL_MOVE
            or hw > r[3] * 1.25
        if not moved or refillWait > 0 then return false end
        refillWait = OM.REFILL_EVERY
        Placed(u, v, hw, hh)
        local any = false
        for _, lib in ipairs({ Pins, QuestieHBD() }) do
            local prov = type(lib) == "table" and lib.worldmapProvider
            if type(prov) == "table" and type(prov.RefreshAllData) == "function" then
                pcall(prov.RefreshAllData, prov)
                any = true
            end
        end
        if any then OM.refills = OM.refills + 1 end
        return any
    end

    -- One look at the view: which zones should be on the map, how shown, and the fades a step on.
    -- instant: a zone not seen before gets its place at once (the map just opened: no fade on opening)
    local function Step(elapsed, instant, loadAll)
        local u, v, hw, hh = View()
        if not u then return end
        local zones = ns.WorldZones()
        local loads = 0
        local tm = ns.target and ns.target.m
        -- (one zoom for every zone in view: the zone the view is centred on decides; a big zone beside a
        -- small one doesn't show first because it fills the view sooner)
        local focusFill = FocusFill(u, v, hw, hh, tm)
        local focusShown
        if focusFill then
            focusShown = Shown(focusFill, 0, focusWas)
            focusWas = focusShown
        end
        if instant then Placed(u, v, hw, hh)
        elseif focusShown and Refill(u, v, hw, hh, elapsed) then
            placedAgain = true   -- (every icon placed again, shown: the fades applied anew below)
        end
        local function consider(m, hasMarkers)
            local r = Rect(m)
            if not r then return end
            local fill, away = Measure(r, u, v, hw, hh)
            if focusFill then
                fill = focusFill
                target[m] = (focusShown and away <= 0) and 1 or 0
            else
                target[m] = Shown(fill, away, target[m] == 1) and 1 or 0
            end
            -- (every zone's markers stay on the map while it's open, unseen until their fade: the ones
            -- near the view at once on opening, the rest a few a frame after)
            if hasMarkers and zones[m] == nil
                and ((loadAll and away <= OM.MARGIN) or loads < OM.LOADS_PER_FRAME) then
                loads = loads + 1
                if alpha[m] == nil then alpha[m] = instant and target[m] or 0 end
                ns.DrawWorldZone(m, SHOW_PARENT, REF .. m)
            end
            if alpha[m] == nil then alpha[m] = instant and target[m] or 0 end
            local a, t = alpha[m], target[m]
            if a ~= t then
                local d = (elapsed or 0) / OM.FADE_TIME
                if instant then a = t elseif a < t then a = math.min(t, a + d) else a = math.max(t, a - d) end
                alpha[m] = a
                ApplyZone(m)
            end
        end
        local seen = {}
        for _, m in ipairs(Candidates()) do seen[m] = true; consider(m, true) end
        if tm and not seen[tm] then seen[tm] = true; consider(tm, false) end
        -- (Questie's icons: listed again when the map underneath changed, or now and then for icons it
        -- has added; their zones' fades kept as ours are, and applied every frame)
        for m in pairs(questieMaps) do
            if not seen[m] then seen[m] = true; consider(m, false) end
        end
        questieWait = questieWait - (elapsed or 0)
        local rescan = placedAgain or instant or questieWait <= 0 or not questiePins
        if rescan then
            questieWait = OM.QUESTIE_EVERY
            questiePins = QuestiePins()
            wipe(questieMaps)
            for _, e in ipairs(questiePins) do
                local m = e[2]
                questieMaps[m] = true
                if not seen[m] then seen[m] = true; consider(m, false) end
            end
        end
        ApplyQuestie(questiePins)
        if LeatrixLoaded() then
            StepLeatrix(rescan)
            -- (Leatrix Maps' points: only the zone in the centre of the view, at the markers' zoom)
            local lf = LeaFocus(u, v)
            for m, z in pairs(zones) do
                if z.lea and #z.lea > 0 then
                    local t = 0
                    if m == lf then
                        if focusFill then t = focusShown and 1 or 0
                        else
                            local r = Rect(m)
                            t = (r and Shown((Measure(r, u, v, hw, hh)), 0, leaTarget[m] == 1)) and 1 or 0
                        end
                    end
                    leaTarget[m] = t
                    local a = leaAlpha[m] or (instant and t or 0)
                    if a ~= t or leaAlpha[m] == nil then
                        local d = (elapsed or 0) / OM.FADE_TIME
                        if instant then a = t elseif a < t then a = math.min(t, a + d) else a = math.max(t, a - d) end
                        leaAlpha[m] = a
                        ApplyZone(m)
                    end
                end
            end
        end
        if placedAgain then
            placedAgain = false
            for m in pairs(zones) do ApplyZone(m) end
        elseif rescan then
            -- (a marker OpenMap placed a few frames late, after its zone's fade was done: raised too)
            for _, z in pairs(zones) do
                for _, f in ipairs(z.frames) do Lift(f) end
                for _, f in ipairs(z.lea or {}) do Lift(f) end
            end
        end
        ApplyRound()
    end
    OM.Step = Step

    local driver = CreateFrame("Frame")
    driver:Hide()
    driver:SetScript("OnUpdate", ns.Protect("openmapFade", function(self, elapsed)
        if not (drawnStitched and ns.OpenMapActive()) then self:Hide() return end
        Step(elapsed, false, false)
    end))

    -- the world map's markers on the stitched map (Pins.lua's RedrawWorld, its zones just cleared)
    function ns.OpenMapRedraw()
        candidates, leaMapsCache = nil, nil
        drawnStitched = true
        Step(0, true, true)
        for m in pairs(ns.WorldZones()) do ApplyZone(m) end
        driver:Show()
    end

    -- the map underneath changed: on the stitched map the zones are already there (HereBeDragons places
    -- them again itself); true when that's so and nothing needs drawing again
    function ns.OpenMapOnMapChanged()
        if drawnStitched and ns.OpenMapActive() then
            placedAgain = true
            local u, v, hw, hh = View()
            if u then Placed(u, v, hw, hh) end
            driver:Show()
            -- (Leatrix Maps has just put the new map's points on it, in its own hook: unseen at once,
            -- before they're drawn: ours stand in for them)
            if LeatrixLoaded() then StepLeatrix(true) end
            return true
        end
        return false
    end

    -- the map closed, or OpenMap stopped stitching (a dungeon's map): back to the normal way
    local function Reset()
        drawnStitched = false
        driver:Hide()
        ReleaseQuestie()
        ReleaseLeatrix()
        wipe(alpha)
        wipe(target)
        wipe(leaAlpha)
        wipe(leaTarget)
        wipe(rects)
        focusWas = false
        refillView = nil
    end

    function OM.Info()
        if not API() then return "not loaded" end
        local n, shown = 0, 0
        for m in pairs(ns.WorldZones()) do
            n = n + 1
            if (alpha[m] or 0) > 0.01 then shown = shown + 1 end
        end
        local q = 0
        for _ in pairs(questieTouched) do q = q + 1 end
        local u, v, hw, hh = View()
        return ("stitched=%s zones=%d shown=%d questie=%s/%d leatrix=%d theirs, ours from %s (%s) focus=%s fill=%.2f view=%s refills=%d lift=%s"):format(
            tostring(ns.OpenMapActive()), n, shown, QuestieHBD() and "found" or "none", q,
            #(leaPins or LeatrixPins()), LeaSource(), tostring(OM.lastLeaFocus), tostring(OM.lastFocus), OM.lastFill or -1,
            u and ("%.3f,%.3f %.4fx%.4f"):format(u, v, hw * 2, hh * 2) or "?", OM.refills, tostring(IconsTop() or "none"))
    end

    ---------------------------------------------------------------------------
    -- The zone under the cursor, and OpenMap's own pins
    ---------------------------------------------------------------------------
    -- whether the cursor is over map m (or a part of it, a city in it) on the stitched map;
    -- nil when that can't be told (not stitched, cursor off the map)
    function ns.OpenMapCursorOn(m)
        local api = API()
        if not (api and type(api.CursorPosition) == "function" and type(api.MapAt) == "function") then return nil end
        if not ns.OpenMapActive() then return nil end
        local u, v = call(api.CursorPosition)
        u, v = num(u), num(v)
        if not (u and v) then return nil end
        local at = call(api.MapAt, u, v)
        for _ = 1, 8 do
            if type(at) ~= "number" or at == 0 then return false end
            if at == m then return true end
            local info = C_Map and C_Map.GetMapInfo and call(C_Map.GetMapInfo, at)
            at = type(info) == "table" and info.parentMapID or nil
        end
        return false
    end

    -- whether one of OpenMap's own pins (Ctrl-click on its map) marks the spot t = { m, x, y (0-100), uid }
    function ns.OpenMapPinAt(t)
        if type(t) ~= "table" then return false end
        if type(t.uid) == "table" and t.uid.from == "OpenMap" then return true end
        local db = _G.OpenMapDB
        local pins = type(db) == "table" and type(db.worldmap) == "table" and type(db.worldmap.pins) == "table"
            and db.worldmap.pins.list
        if type(pins) ~= "table" then return false end
        for _, p in ipairs(pins) do
            if type(p) == "table" and p.map == t.m and num(p.x) and num(p.y)
                and math.abs(p.x * 100 - t.x) < 0.5 and math.abs(p.y * 100 - t.y) < 0.5 then
                return true
            end
        end
        return false
    end

    ---------------------------------------------------------------------------
    -- Hooks
    ---------------------------------------------------------------------------
    local hooked = false
    function ns.HookOpenMap()
        if hooked then return end
        local api = API()
        if not (api and type(api.RegisterCallback) == "function") then return end
        hooked = true
        -- stitched or not (OpenMap shows dungeons and battlegrounds as the game does): drawn again
        pcall(api.RegisterCallback, ns, "OpenMap_StitchedChanged", ns.Protect("openmapStitched", function()
            if not ns.OpenMapActive() then Reset() end
            if ns.ready and ns.RedrawWorld then ns.RedrawWorld() end
        end))
        WorldMapFrame:HookScript("OnHide", function() Reset() end)
    end

    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:SetScript("OnEvent", ns.Protect("openmapHook", function() ns.HookOpenMap() end))
end
