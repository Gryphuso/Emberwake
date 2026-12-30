-- QuestReady: the selected spot, shown the way the game shows a tracked quest
-- The icon on the spot your waypoint arrow points to is drawn larger with a still, blue glow
-- that follows the icon's own shape, in the colour of the game's own highlight. That works for any icon placed through the shared map
-- library: QuestReady's markers and Questie's objective and turn-in icons alike. If there is no
-- icon on the spot, QuestReady puts a pin of its own there.
-- TomTom's own dots on the world map and the minimap are switched off (its arrow stays).

local ADDON, ns = ...

local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
local REF = "QuestReadyGlow"
local SCALE = 1.4            -- how much larger the selected icon is drawn
ns.CLICK_PRIORITY = 2000     -- (our map-click handler runs before OpenMap's, which is 1000)
local REACH = 25             -- yards: how far from the spot an icon may sit and still count
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 0.7, 0.7 }, { -0.7, 0.7 }, { 0.7, -0.7 }, { -0.7, -0.7 } }

ns.target = nil   -- { m, x, y (0-100), wx, wy, inst (world position) }

---------------------------------------------------------------------------
-- The overlay: an enlarged copy of the icon with glow copies behind it
---------------------------------------------------------------------------
local function copyArt(dst, src)
    local atlas = src.GetAtlas and src:GetAtlas()
    if atlas and atlas ~= "" then
        dst:SetTexCoord(0, 1, 0, 1)      -- (the game keeps an earlier crop, a dot's, through SetAtlas)
        dst:SetAtlas(atlas, false)
    else
        dst:SetTexture(src:GetTexture())
        dst:SetTexCoord(src:GetTexCoord())
    end
end
ns.CopyArt = copyArt

-- The game's own highlight is a soft, steel-blue halo, drawn in ordinary (not additive) blending.
local GLOW_R, GLOW_G, GLOW_B = 0.25, 0.44, 0.74
local RINGS = { { 0.07, 0.36 }, { 0.14, 0.22 }, { 0.22, 0.12 } }   -- reach (share of the icon), opacity

local function newOverlay()
    local g = CreateFrame("Frame", nil, UIParent)
    g.copies, g.glows, g.nCopies, g.nGlows = {}, {}, 0, 0
    g.hiddenRegions = {}
    g.canMask = g.CreateMaskTexture ~= nil
    g:Hide()
    return g
end

local function nextTex(g, list, counter, layer, sub)
    g[counter] = g[counter] + 1
    local t = list[g[counter]]
    if not t then
        t = g:CreateTexture(nil, layer)
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
        list[g[counter]] = t
    end
    t:SetDrawLayer(layer, sub or 0)
    t:ClearAllPoints()
    t:Show()
    return t
end

-- One piece of glow: the icon's silhouette in flat blue. The silhouette comes from using the
-- icon's own texture as a mask over a plain colour, so the glow has one even colour whatever
-- the icon looks like. Clients without masks get a tinted copy instead.
local function glowPiece(g, src, w, h, x, y, alpha, sub)
    local t = nextTex(g, g.glows, "nGlows", "BACKGROUND", sub)
    t:SetSize(w, h)
    t:SetPoint("CENTER", g, "CENTER", x, y)
    local masked = false
    if g.canMask then
        masked = pcall(function()
            if not t.mask then
                t.mask = g:CreateMaskTexture()
                t:AddMaskTexture(t.mask)
            end
            local atlas = src.GetAtlas and src:GetAtlas()
            if atlas and atlas ~= "" then
                t.mask:SetTexCoord(0, 1, 0, 1)
                t.mask:SetAtlas(atlas, false)
            else
                t.mask:SetTexture(src:GetTexture(), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                t.mask:SetTexCoord(src:GetTexCoord())
            end
            t.mask:ClearAllPoints()
            t.mask:SetAllPoints(t)
            t:SetColorTexture(GLOW_R, GLOW_G, GLOW_B, 1)
            t:SetDesaturated(false)
            t:SetVertexColor(1, 1, 1)
            t:SetBlendMode("BLEND")
        end)
        if not masked then g.canMask = false end
    end
    if not masked then
        copyArt(t, src)
        t:SetDesaturated(true)
        t:SetVertexColor(GLOW_R * 0.7, GLOW_G * 0.8, GLOW_B)
        t:SetBlendMode("ADD")
    end
    t:SetAlpha(alpha)
    g.glowMode = masked and "mask" or "tint"
end

local function detach(g)
    if not g or not g.icon then return end
    for region, alpha in pairs(g.hiddenRegions) do
        pcall(region.SetAlpha, region, alpha)
        g.hiddenRegions[region] = nil
    end
    for i = 1, #g.copies do g.copies[i]:Hide() end
    for i = 1, #g.glows do g.glows[i]:Hide() end
    g.nCopies, g.nGlows = 0, 0
    g.icon, g.sig = nil, nil
    g:Hide()
    g:SetParent(UIParent)
    g:ClearAllPoints()
end

-- The visible textures of an icon frame (at most three), in drawing order
local function artRegions(icon)
    local out = {}
    for _, r in ipairs({ icon:GetRegions() }) do
        if #out < 3 and not r.questReadyRim and r.GetObjectType and r:GetObjectType() == "Texture" and r:IsShown()
            and (r:GetAlpha() or 1) > 0.05 then
            local has = (r.GetAtlas and r:GetAtlas()) or r:GetTexture()
            if has and has ~= "" then out[#out + 1] = r end
        end
    end
    return out
end

local function signature(icon)
    local parts = { tostring(icon:GetWidth()) }
    for _, r in ipairs({ icon:GetRegions() }) do
        if not r.questReadyRim and r.GetObjectType and r:GetObjectType() == "Texture" and r:IsShown() then
            parts[#parts + 1] = tostring((r.GetAtlas and r:GetAtlas()) or r:GetTexture())
        end
    end
    return table.concat(parts, "|")
end

local function attach(g, icon)
    detach(g)
    local sig = signature(icon)       -- before the originals are faded out
    local regions = artRegions(icon)
    if #regions == 0 then return false end
    local w, h = icon:GetSize()
    if not w or w <= 0 then return false end
    local icx, icy = icon:GetCenter()
    g:SetParent(icon)
    g:SetPoint("CENTER", icon, "CENTER", 0, 0)
    g:SetSize(w * SCALE, h * SCALE)
    g:SetFrameLevel((icon:GetFrameLevel() or 1) + 6)
    for i, r in ipairs(regions) do
        local rw, rh = r:GetSize()
        local rcx, rcy = r:GetCenter()
        if not (rw and rw > 0) then rw, rh = w, h end
        local dx, dy = 0, 0
        if rcx and icx then dx, dy = rcx - icx, rcy - icy end
        dx, dy, rw, rh = dx * SCALE, dy * SCALE, rw * SCALE, rh * SCALE
        -- the glow: the silhouette pushed outwards in eight directions, three rings, fading out
        for ring, spec in ipairs(RINGS) do
            local d = math.max(ring * 1.1, w * SCALE * spec[1])
            for _, dir in ipairs(DIRS) do
                glowPiece(g, r, rw, rh, dx + dir[1] * d, dy + dir[2] * d, spec[2], ring)
            end
        end
        -- the icon itself, larger
        local t = nextTex(g, g.copies, "nCopies", "ARTWORK", i)
        copyArt(t, r)
        t:SetDesaturated(r.IsDesaturated and r:IsDesaturated() or false)
        t:SetVertexColor(r:GetVertexColor())
        t:SetBlendMode("BLEND")
        t:SetAlpha(1)
        t:SetSize(rw, rh)
        t:SetPoint("CENTER", g, "CENTER", dx, dy)
        -- the original sits underneath: fade it out for as long as it is selected
        g.hiddenRegions[r] = r:GetAlpha() or 1
        r:SetAlpha(0)
    end
    g.icon, g.sig = icon, sig
    g:Show()
    return true
end

---------------------------------------------------------------------------
-- Finding the icon on the selected spot
---------------------------------------------------------------------------
local function findIcon(registry, lowPriority, t)
    if not (registry and t and t.wx) then return nil end
    local best, bestScore
    for icon, data in pairs(registry) do
        if type(data) == "table" and data.x and data.y and not icon.questReadyGlow
            and (data.instanceID == nil or data.instanceID == t.inst)
            and icon.IsVisible and icon:IsVisible() then
            local dx, dy = data.x - t.wx, data.y - t.wy
            local d = math.sqrt(dx * dx + dy * dy)
            -- (a dot, one of many drop spots, only counts when the waypoint is that very dot)
            if d <= (icon.qrDot and 3 or REACH) then
                local score = d
                if lowPriority and lowPriority[icon] then score = score + 1000 end   -- TomTom's own dot: last choice
                if icon.questReady and d < 3 then score = score - 100 end           -- our marker on the spot: first
                if not bestScore or score < bestScore then best, bestScore = icon, score end
            end
        end
    end
    return best
end

---------------------------------------------------------------------------
-- Round glow: for a spot without an icon
---------------------------------------------------------------------------
-- A marker of its own: a gold map pin with its tip on the spot, and the waypoint's name on hover
local MARK = "Interface\\AddOns\\" .. ADDON .. "\\Media\\target"
local function newRound(size)
    local f = CreateFrame("Frame", nil, UIParent)
    f.questReadyGlow = true
    f.mark = f:CreateTexture(nil, "ARTWORK")
    f.mark:SetPoint("BOTTOM", f, "CENTER", 0, -1)      -- the pin's tip sits on the spot
    if f.mark.SetSnapToPixelGrid then f.mark:SetSnapToPixelGrid(false); f.mark:SetTexelSnappingBias(0) end
    f.Resize = function(self, s)
        self:SetSize(s, s)
        self.mark:SetSize(s, s)
        self.mark:SetTexture(MARK .. (s > 26 and "" or "_32") .. ".tga")
    end
    f:Resize(size)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        local t = ns.target
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(t and t.title or "Waypoint", 1, 0.82, 0)
        GameTooltip:AddLine("Where your waypoint arrow points. There is no quest icon on this spot, so it is marked with a pin.", 1, 1, 1, true)
        GameTooltip:AddLine("Click an empty part of the map to clear it.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:Hide()
    return f
end

-- Is one of the game's own quest pins on the spot? The game highlights its tracked quest itself.
local BLIZZARD_PINS = { "QuestPinTemplate", "QuestOfferPinTemplate", "QuestBlobPinTemplate", "SuperTrackedPinTemplate" }
local function gamePinOnSpot(t)
    local found = false
    pcall(function()
        if not (WorldMapFrame.EnumeratePinsByTemplate and WorldMapFrame:GetMapID() == t.m) then return end
        for _, template in ipairs(BLIZZARD_PINS) do
            if not (WorldMapFrame.pinPools and WorldMapFrame.pinPools[template] == nil) then
                for pin in WorldMapFrame:EnumeratePinsByTemplate(template) do
                    local x, y = pin:GetPosition()
                    if x and math.abs(x * 100 - t.x) < 1.5 and math.abs(y * 100 - t.y) < 2 then found = true end
                end
            end
        end
    end)
    return found
end

local views = {
    world = { ref = REF .. "World" },
    mini  = { ref = REF .. "Mini" },
}

local function showRound(view, kind, t)
    local Pins = ns.Pins
    if view.roundAt == t and (kind ~= "world" or view.round.qrStitched == (ns.OpenMapActive and ns.OpenMapActive() or false)) then return end
    if not view.round then view.round = newRound(kind == "world" and 22 or 16) end
    if kind == "world" then
        Pins:RemoveAllWorldMapIcons(view.ref)
        view.round:Resize(math.floor((ns.db.iconSize or 20) * 1.25))
        -- (on OpenMap's stitched map also when its zone is beside the one underneath; faded with that
        -- zone's markers: Pins.lua's OpenMap part)
        local stitched = ns.OpenMapActive and ns.OpenMapActive()
        view.round.qrAlpha = 1
        Pins:AddWorldMapIconMap(view.ref, view.round, t.m, t.x / 100, t.y / 100,
            stitched and (HBD_PINS_WORLDMAP_SHOW_PARENT or 1) or (HBD_PINS_WORLDMAP_SHOW_CURRENT or 0))
        view.round.qrStitched = stitched
        if not stitched then view.round:SetAlpha(1) end
    else
        Pins:RemoveAllMinimapIcons(view.ref)
        Pins:AddMinimapIconMap(view.ref, view.round, t.m, t.x / 100, t.y / 100, false, true)
    end
    view.round:Show()
    view.roundAt = t
    if kind == "world" and view.round.qrStitched and ns.OM then ns.OM.ApplyRound() end
end

-- the selected spot's own pin on the world map, and its map; nil when there's none
function ns.HighlightRoundPin()
    local view = views.world
    if view.roundAt and view.round then return view.round, view.roundAt.m end
end

local function hideRound(view, kind)
    if not view.roundAt then return end
    local Pins = ns.Pins
    if kind == "world" then Pins:RemoveAllWorldMapIcons(view.ref) else Pins:RemoveAllMinimapIcons(view.ref) end
    if view.round then view.round:Hide() end
    view.roundAt = nil
end

local function updateView(kind)
    local Pins, view = ns.Pins, views[kind]
    local t = ns.db and ns.db.glowTarget and ns.target or nil
    local visible = t and (kind == "mini" or (WorldMapFrame and WorldMapFrame:IsShown()))
    local icon
    if visible then
        local registry = kind == "world" and Pins.worldmapPins or Pins.minimapPins
        local byRef = kind == "world" and Pins.worldmapPinRegistry or Pins.minimapPinRegistry
        icon = findIcon(registry, TomTom and byRef and byRef[TomTom], t)
    end
    view.overlay = view.overlay or newOverlay()
    local g = view.overlay
    if icon then
        if g.icon ~= icon or g.sig ~= signature(icon) then
            if not attach(g, icon) then icon = nil end
        end
    end
    if not icon then detach(g) end
    local gamePin = visible and not icon and kind == "world" and gamePinOnSpot(t)
    view.kind = icon and (icon.questReady and "own marker" or "another addon's icon")
        or gamePin and "the game's own pin" or (visible and "own pin" or "none")
    if icon then view.kind = view.kind .. " (" .. tostring(g.glowMode) .. ")" end
    -- The own pin is for the world map only. On the minimap a spot without an icon gets nothing:
    -- a pin riding the minimap's edge adds little, the map shows where to go.
    -- Nor where one of OpenMap's own pins marks the spot already (Ctrl-click on its map: its pin is the mark)
    local openMapPin = visible and not icon and kind == "world" and ns.OpenMapPinAt and ns.OpenMapPinAt(t)
    if openMapPin then view.kind = "OpenMap's pin" end
    -- Nor where Completao's (small, still) pin marks its own waypoint already
    local completaoPin = visible and not icon and not openMapPin and kind == "world" and ns.CompletaoPinShown
        and not (ns.IsOwnWaypoint and ns.IsOwnWaypoint(t)) and ns.CompletaoPinShown()
    if completaoPin then view.kind = "Completao's pin" end
    local ownPin = visible and not icon and not gamePin and not openMapPin and not completaoPin and kind == "world"
    if not ownPin and view.kind == "own pin" then view.kind = "none" end
    if ownPin then showRound(view, kind, t) else hideRound(view, kind) end
end

function ns.UpdateHighlight()
    if not ns.Pins then return end
    updateView("world")
    updateView("mini")
end

-- Called before markers are redrawn: gives the faded originals their alpha back
function ns.DetachHighlights()
    for _, view in pairs(views) do detach(view.overlay) end
end

function ns.HighlightInfo()
    local t = ns.target
    if not t then return "no spot selected" end
    return ("map %s (%.1f, %.1f) world=%s minimap=%s click=%s"):format(tostring(t.m), t.x, t.y,
        tostring(views.world.kind), tostring(views.mini.kind), tostring(ns.mapClickHook))
end

---------------------------------------------------------------------------
-- Which spot is selected
---------------------------------------------------------------------------
local function setTarget(m, x, y)
    if m and x and y then
        local t = { m = m, x = x, y = y }
        if HBD and HBD.GetWorldCoordinatesFromZone then
            t.wx, t.wy, t.inst = ns.safe(HBD.GetWorldCoordinatesFromZone, HBD, x / 100, y / 100, m)
        end
        ns.target = t
    else
        ns.target = nil
    end
    ns.UpdateHighlight()
end

local function fromTomTom(uid)
    if type(uid) == "table" and uid[1] and uid[2] and uid[3] then
        setTarget(uid[1], uid[2] * 100, uid[3] * 100)
        if ns.target then ns.target.uid, ns.target.title = uid, type(uid.title) == "string" and uid.title or nil end
    else
        setTarget(nil)
    end
end

-- Is the selected spot's waypoint one QuestReady set itself (a click on one of its markers)?
-- Waypoints of other addons (Completao's above all) are never taken away by QuestReady.
local function isOwnWaypoint(t)
    if t.uid then return ns.lastUid ~= nil and t.uid == ns.lastUid end
    local p = ns.lastUserPoint
    return p ~= nil and p.m == t.m and math.abs(p.x - t.x) < 0.1 and math.abs(p.y - t.y) < 0.1
end
ns.IsOwnWaypoint = isOwnWaypoint

-- Clears the selected spot: the waypoint goes, and the glow with it. Only a waypoint QuestReady
-- set itself; another addon's waypoint (Completao's) stays, and so does its glow.
function ns.ClearSelection()
    local t = ns.target
    if not t or not isOwnWaypoint(t) then return end
    if t.uid and TomTom and TomTom.RemoveWaypoint then
        pcall(TomTom.RemoveWaypoint, TomTom, t.uid)
    elseif C_Map.ClearUserWaypoint then
        pcall(C_Map.ClearUserWaypoint)
    end
    ns.lastUserPoint = nil
    if ns.target == t then ns.target = nil; ns.UpdateHighlight() end
end

-- A click on an empty part of the map clears the selection, as the game does for a tracked quest.
-- Only on the map the spot is on, so clicking through zones on a continent map doesn't clear it.
function ns.HookMapClick()
    local function onClick(button)
        if button ~= "LeftButton" or not (ns.db and ns.target) then return end
        if IsModifierKeyDown and IsModifierKeyDown() then return end
        -- On OpenMap's stitched map: the zone under the cursor (it shows more than the map underneath)
        local over = ns.OpenMapCursorOn and ns.OpenMapCursorOn(ns.target.m)
        if over == nil then over = WorldMapFrame:GetMapID() == ns.target.m end
        if not over then return end
        ns.ClearSelection()
    end
    if WorldMapFrame.AddCanvasClickHandler then
        -- Before other addons' handlers: OpenMap's (priority 1000) takes every click on its map for its
        -- zoom and ends the round there. Ours never ends it, so theirs still runs right after.
        WorldMapFrame:AddCanvasClickHandler(function(_, button)
            ns.Protect("mapClick", onClick)(button)
            return false     -- never swallow the click: the game's own handling still runs
        end, ns.CLICK_PRIORITY)
        ns.mapClickHook = "canvas handler"
    elseif WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.HookScript then
        local downX, downY
        WorldMapFrame.ScrollContainer:HookScript("OnMouseDown", function() downX, downY = GetCursorPosition() end)
        WorldMapFrame.ScrollContainer:HookScript("OnMouseUp", ns.Protect("mapClick", function(_, button)
            local x, y = GetCursorPosition()
            if downX and math.abs(x - downX) < 4 and math.abs(y - downY) < 4 then onClick(button) end
        end))
        ns.mapClickHook = "mouse hook"
    end
end

local function fromBlizzard()
    if TomTom and TomTom.RegisterCallback then return end  -- TomTom decides then
    local p = C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
    if p and p.uiMapID and p.position then
        setTarget(p.uiMapID, p.position.x * 100, p.position.y * 100)
    else
        setTarget(nil)
    end
end

---------------------------------------------------------------------------
-- TomTom's green world map dot
---------------------------------------------------------------------------
-- TomTom's own waypoint icons (world map dot, minimap dot with its pointer) are switched off
-- while QuestReady marks the spot; what they were is remembered and put back.
local TOMTOM_PARTS = { { "worldmap", "tomtomDot" }, { "minimap", "tomtomMini" } }
function ns.ApplyTomTomDot(restore)
    if not (TomTom and TomTom.db and TomTom.db.profile) then return end
    for _, part in ipairs(TOMTOM_PARTS) do
        local settings, key = TomTom.db.profile[part[1]], part[2]
        if type(settings) == "table" then
            local want
            if restore or not ns.db.glowTarget then
                if ns.db.restore[key] ~= nil then
                    want = ns.db.restore[key]
                    ns.db.restore[key] = nil
                end
            else
                if ns.db.restore[key] == nil then ns.db.restore[key] = settings.enable ~= false end
                want = false
            end
            if want ~= nil and (settings.enable ~= false) ~= want then
                settings.enable = want
                if TomTom.FireMessage then
                    pcall(TomTom.FireMessage, TomTom, "TOMTOM_SETTING_CHANGED", part[1], "enable", want)
                end
            end
        end
    end
end

function ns.ApplyGlowSetting()
    ns.ApplyTomTomDot()
    ns.UpdateHighlight()
end

-- You picked another quest (the game's tracked quest changed) but nothing moved the waypoint,
-- because that quest has no spot to point at: the old waypoint would stay behind. Clear it, so
-- the marked spot always belongs to what you picked last. Only a waypoint QuestReady set itself:
-- another addon's waypoint (Completao's) is left alone.
local lastTracked
local function trackedQuestChanged()
    if not (C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID) then return end
    local q = C_SuperTrack.GetSuperTrackedQuestID()
    if not q or q == 0 or q == lastTracked then lastTracked = q return end
    lastTracked = q
    local before = ns.target and ns.target.uid
    if not before or not isOwnWaypoint(ns.target) then return end
    ns.After(1.2, "staleSelection", function()
        if ns.target and ns.target.uid == before then ns.ClearSelection() end
    end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
pcall(ev.RegisterEvent, ev, "USER_WAYPOINT_UPDATED")
pcall(ev.RegisterEvent, ev, "SUPER_TRACKING_CHANGED")
ev:SetScript("OnEvent", ns.Protect("highlight", function(_, event)
    if event == "SUPER_TRACKING_CHANGED" then
        trackedQuestChanged()
    elseif event == "PLAYER_LOGIN" then
        if C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID then lastTracked = C_SuperTrack.GetSuperTrackedQuestID() end
        if TomTom and TomTom.RegisterCallback then
            TomTom.RegisterCallback(ns, "ArrowTargetChanged", ns.Protect("arrowTarget", function(_, uid) fromTomTom(uid) end))
        end
        ns.After(2, "highlightStart", function()
            ns.ApplyTomTomDot()
            fromBlizzard()
        end)
        -- other addons move and recycle their icons: keep the overlay on the right one
        C_Timer.NewTicker(0.3, ns.Protect("highlightTick", function()
            if ns.target or views.world.overlay and views.world.overlay.icon or views.mini.overlay and views.mini.overlay.icon then
                ns.UpdateHighlight()
            end
        end))
    else
        fromBlizzard()
    end
end))
