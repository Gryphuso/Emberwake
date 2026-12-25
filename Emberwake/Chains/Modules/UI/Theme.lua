local ADDON, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)

-- The look of every window: the game's own. Window frames, insets, buttons, search boxes, scroll bars and quest
-- icons are the game's templates and art (as in its quest log, Options and Adventure Guide), the text uses the
-- game's fonts and colours (gold headings, white text, grey secondary text, the quest difficulty colours). The
-- windows only ask for these pieces by name, so a colour or a texture changes here for all of them.
-- (Emberwake: rewritten from Completao!!'s "Cartographic Codex" theme; same functions, native art.)
local T = {}
ns.Theme = T

T.MEDIA = ns.MEDIA or ("Interface\\AddOns\\" .. ADDON .. "\\Chains\\Icons\\")
local WHITE = "Interface\\Buttons\\WHITE8x8"

local function rgb(r, g, b, a) return { r, g, b, a or 1 } end

-- The game's own text and frame colours (NORMAL_FONT_COLOR gold, HIGHLIGHT white, GREEN/RED/GRAY_FONT_COLOR...).
-- The "ink" names come from the original parchment look; on the game's dark panels they are light too.
T.colors = {
    obsidian = rgb(0.03, 0.03, 0.03),   -- inset backgrounds (tree, tables)
    slate = rgb(0.07, 0.07, 0.07),      -- menus, header rows, the quest drawer
    card = rgb(0.12, 0.12, 0.12),       -- alternate rows, settings cards
    cardHover = rgb(0.20, 0.17, 0.10),
    gold = rgb(1.00, 0.82, 0.00),       -- NORMAL_FONT_COLOR: headings, selected tab, progress
    goldLight = rgb(1.00, 0.93, 0.55),
    brass = rgb(0.33, 0.31, 0.28),      -- thin borders and dividers (as the game's inset edges)
    edge = rgb(0.45, 0.45, 0.45),       -- the edge of drop-downs and boxes (the game's tooltip edge grey)
    ready = rgb(0.10, 1.00, 0.10),      -- GREEN_FONT_COLOR: done objectives, ready to turn in
    active = rgb(1.00, 0.66, 0.10),     -- in progress
    locked = rgb(0.50, 0.50, 0.50),     -- GRAY_FONT_COLOR
    muted = rgb(0.68, 0.68, 0.68),      -- secondary text
    text = rgb(1.00, 1.00, 1.00),       -- HIGHLIGHT_FONT_COLOR
    danger = rgb(1.00, 0.13, 0.13),     -- RED_FONT_COLOR
    dangerDim = rgb(0.55, 0.14, 0.14),
    ink = rgb(0.92, 0.92, 0.92),
    inkSoft = rgb(0.80, 0.80, 0.80),
    inkMuted = rgb(0.60, 0.60, 0.60),
    inkGreen = rgb(0.25, 0.90, 0.25),
    sienna = rgb(1.00, 0.82, 0.00),
}

-- The client's standard font (FRIZQT__ on Latin clients, its own on ruRU / koKR / zhCN / zhTW); ARIALN (the game's
-- number font) for tabular data where the client has it.
local STANDARD = _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local ASIAN = { koKR = true, zhCN = true, zhTW = true }
local asian = GetLocale and ASIAN[GetLocale()]

T.fonts = {
    logo = { STANDARD, 16 },
    title = { STANDARD, 14 },
    heading = { STANDARD, 12 },
    quest = { STANDARD, 11 },
    body = { STANDARD, 11 },
    small = { STANDARD, 10 },
    data = { asian and STANDARD or "Fonts\\ARIALN.TTF", 12 },
}

function T.rgba(name, alpha)
    local c = T.colors[name] or T.colors.text
    return c[1], c[2], c[3], alpha or c[4]
end

function T.code(name)
    local c = T.colors[name] or T.colors.text
    return ("|cff%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

-- A font from T.fonts on a font string, with the game's usual drop shadow (pass shadow = false for none).
function T.Font(fs, kind, color, shadow)
    local f = T.fonts[kind] or T.fonts.body
    if fs.SetFont then pcall(fs.SetFont, fs, f[1], f[2], "") end
    if color then fs:SetTextColor(T.rgba(color)) end
    if fs.SetShadowOffset then
        if shadow ~= false then
            fs:SetShadowOffset(1, -1)
            fs:SetShadowColor(0, 0, 0, 1)
        else
            fs:SetShadowOffset(0, 0)
        end
    end
    return fs
end

function T.Text(parent, kind, color, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY", "GameFontHighlight")
    return T.Font(fs, kind, color)
end

-- Creates a frame from one of the game's templates; when the client lacks it, a plain frame (with `fallback`
-- template, if any) so nothing breaks.
function T.TryTemplate(kind, name, parent, template, fallback)
    local ok, f = pcall(CreateFrame, kind, name, parent, template)
    if ok and f then return f, true end
    return CreateFrame(kind, name, parent, fallback), false
end

local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }
T.BACKDROP = BACKDROP
-- the game's tooltip edge: for the bigger boxes (menus, the focus window, node cards)
T.TOOLTIP_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- A flat panel: a dark background and a thin grey edge, as the game's own small boxes. On a BackdropTemplate frame.
function T.Style(f, bg, border, bgAlpha)
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(T.rgba(bg or "slate", bgAlpha))
    if border == false then
        f:SetBackdropBorderColor(0, 0, 0, 0)
    else
        f:SetBackdropBorderColor(T.rgba(border or "brass"))
    end
    return f
end

-- The same with the game's tooltip edge (rounded, grey), for menus and floating boxes.
function T.StyleTooltip(f, bg, bgAlpha)
    f:SetBackdrop(T.TOOLTIP_BACKDROP)
    f:SetBackdropColor(T.rgba(bg or "slate", bgAlpha or 0.95))
    f:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    return f
end

-- A colour gradient on a texture: "VERTICAL" goes from the bottom colour (c1) to the top one (c2), "HORIZONTAL" from
-- left to right. Where the client can't, the texture gets the colour halfway between.
function T.Gradient(tex, orient, c1, c2)
    tex:SetTexture(WHITE)
    tex:SetVertexColor(1, 1, 1, 1)
    local ok = false
    if tex.SetGradient and CreateColor then
        ok = pcall(tex.SetGradient, tex, orient, CreateColor(c1[1], c1[2], c1[3], c1[4] or 1),
            CreateColor(c2[1], c2[2], c2[3], c2[4] or 1))
    end
    if not ok then
        tex:SetVertexColor((c1[1] + c2[1]) / 2, (c1[2] + c2[2]) / 2, (c1[3] + c2[3]) / 2, ((c1[4] or 1) + (c2[4] or 1)) / 2)
    end
    return ok
end

-- A soft light with no visible edges: it fades in on the left, out to the right, and out at the top and bottom,
-- built from thin strips (a texture takes only a two-colour gradient). Returns a placeholder region to anchor
-- (SetPoint/ClearAllPoints) and to show or hide; `height` is the band's fixed height.
function T.SoftBand(parent, layer, sub, height, r, g, b, a, fadeIn)
    local box = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    box:SetColorTexture(0, 0, 0, 0)
    box:SetHeight(height)
    fadeIn = fadeIn or 60
    local strips, n = {}, math.max(4, math.floor(height / 2))
    local step = height / n
    for i = 1, n do
        local f = math.sin(math.pi * (i - 0.5) / n)
        f = f * f
        local y = -(i - 1) * step
        local left = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
        left:SetPoint("TOPLEFT", box, "TOPLEFT", 0, y)
        left:SetSize(fadeIn, step)
        T.Gradient(left, "HORIZONTAL", { r, g, b, 0 }, { r, g, b, a * f })
        local rest = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
        rest:SetPoint("TOPLEFT", left, "TOPRIGHT")
        rest:SetPoint("RIGHT", box, "RIGHT")
        rest:SetHeight(step)
        T.Gradient(rest, "HORIZONTAL", { r, g, b, a * f }, { r, g, b, 0 })
        strips[#strips + 1] = left
        strips[#strips + 1] = rest
    end
    local show, hide = box.Show, box.Hide
    box.Show = function(self) show(self); for _, t in ipairs(strips) do t:Show() end end
    box.Hide = function(self) hide(self); for _, t in ipairs(strips) do t:Hide() end end
    box.SetShown = function(self, on) if on then self:Show() else self:Hide() end end
    box.ewStrips = strips
    return box
end

-- A thin divider line, as between the sections of the game's own panels: its divider art where the client has it,
-- else a line that fades out at both ends.
function T.Divider(parent, layer)
    local d = parent:CreateTexture(nil, layer or "ARTWORK")
    if T.HasAtlas and T.HasAtlas("Options_HorizontalDivider") then
        d:SetAtlas("Options_HorizontalDivider")
        d:SetHeight(2)
    else
        d:SetHeight(1)
        T.Gradient(d, "HORIZONTAL", { 0.45, 0.40, 0.30, 0.9 }, { 0.45, 0.40, 0.30, 0.15 })
    end
    return d
end

-- The game's scroll bar made slim, as in its newer panels: no arrow buttons, a dark track and a gold-brown thumb
-- that lights up under the mouse. The wheel and dragging the thumb still work as before.
function T.SkinScrollBar(scroll)
    local name = scroll.GetName and scroll:GetName()
    local bar = scroll.ScrollBar or (name and _G[name .. "ScrollBar"])
    if type(bar) ~= "table" or bar.ewSkinned then return bar end
    bar.ewSkinned = true
    local barName = bar.GetName and bar:GetName()
    local up = bar.ScrollUpButton or (barName and _G[barName .. "ScrollUpButton"])
    local down = bar.ScrollDownButton or (barName and _G[barName .. "ScrollDownButton"])
    for _, b in ipairs({ up, down }) do
        if type(b) == "table" and b.SetAlpha then
            b:SetAlpha(0)
            b:EnableMouse(false)
        end
    end
    local thumb = bar.GetThumbTexture and bar:GetThumbTexture()
    -- whatever else the template draws on the bar (its old track art) goes
    local ok, regions = pcall(function() return { bar:GetRegions() } end)
    if ok and regions then
        for _, r in ipairs(regions) do
            if r ~= thumb and r.GetObjectType and r:GetObjectType() == "Texture" then r:SetAlpha(0) end
        end
    end
    -- (1.4.12) an engraved groove: a dark channel, a shadow on its left and a faint light on its right (cut into the
    -- panel), its ends fading out instead of stopping square
    local function grooveStrip(w, x, c1, c2)
        local t = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
        t:SetPoint("TOP", bar, "TOP", x, 8)
        t:SetPoint("BOTTOM", bar, "BOTTOM", x, -8)
        t:SetWidth(w)
        T.Gradient(t, "HORIZONTAL", c1, c2)
        return t
    end
    local track = grooveStrip(8, 0, { 0, 0, 0, 0.70 }, { 0.03, 0.02, 0.01, 0.55 })
    grooveStrip(1, -4.5, { 0, 0, 0, 0.85 }, { 0, 0, 0, 0.85 })
    grooveStrip(1, 4.5, { 0.55, 0.45, 0.30, 0.22 }, { 0.55, 0.45, 0.30, 0.22 })
    for _, top in ipairs({ true, false }) do
        local cap = bar:CreateTexture(nil, "BACKGROUND", nil, 2)
        cap:SetWidth(10)
        cap:SetHeight(10)
        if top then
            cap:SetPoint("TOP", bar, "TOP", 0, 8)
            T.Gradient(cap, "VERTICAL", { 0.07, 0.055, 0.035, 0 }, { 0.07, 0.055, 0.035, 1 })
        else
            cap:SetPoint("BOTTOM", bar, "BOTTOM", 0, -8)
            T.Gradient(cap, "VERTICAL", { 0.07, 0.055, 0.035, 1 }, { 0.07, 0.055, 0.035, 0 })
        end
        cap:SetAlpha(0.8)
    end
    bar.ewTrack = track
    if thumb then
        -- the grip: a rounded bronze bar (lit on its left, shaded on its right), a gold rim and a light line on top
        thumb:SetWidth(8)
        thumb:SetHeight(40)
        thumb:SetAlpha(1)
        local parts = {}
        local function paint(hover)
            local k = hover and 1.25 or 1
            T.Gradient(thumb, "HORIZONTAL", { 0.78 * k, 0.60 * k, 0.28 * k, 1 }, { 0.34 * k, 0.24 * k, 0.10 * k, 1 })
            for _, p in ipairs(parts) do p:SetAlpha(hover and 1 or 0.8) end
        end
        local function rim(p1, p2, w, h, r, g, b, a)
            local t = bar:CreateTexture(nil, "OVERLAY")
            t:SetPoint(p1, thumb, p1)
            if p2 then t:SetPoint(p2, thumb, p2) end
            if w then t:SetWidth(w) end
            if h then t:SetHeight(h) end
            t:SetColorTexture(r, g, b, a)
            parts[#parts + 1] = t
            return t
        end
        rim("TOPLEFT", "TOPRIGHT", nil, 1, 1, 0.86, 0.50, 0.9)      -- light on top
        rim("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1, 0.10, 0.06, 0.02, 1) -- shadow underneath
        rim("TOPLEFT", "BOTTOMLEFT", 1, nil, 0.95, 0.78, 0.40, 0.7)  -- lit left edge
        rim("TOPRIGHT", "BOTTOMRIGHT", 1, nil, 0.12, 0.08, 0.03, 1)  -- dark right edge
        -- three grip notches in the middle
        for n = -1, 1 do
            local g = bar:CreateTexture(nil, "OVERLAY")
            g:SetPoint("CENTER", thumb, "CENTER", 0, n * 3)
            g:SetSize(4, 1)
            g:SetColorTexture(0.18, 0.12, 0.05, 0.9)
            parts[#parts + 1] = g
        end
        paint(false)
        if bar.HookScript then
            bar:HookScript("OnEnter", function() paint(true) end)
            bar:HookScript("OnLeave", function() paint(false) end)
        end
    end
    return bar
end

-- A sunken dark panel filling `f`, as the game's inset panels (dark middle, a darker edge top and left, a lighter one
-- bottom and right), drawn on `f` itself under everything on it. The original drew a parchment sheet here; the extra
-- arguments are kept for the callers.
function T.Parchment(f, layer, sublevel, page, size)
    layer, sublevel = layer or "BACKGROUND", sublevel or 2
    local parts = {}
    local function tex(r, g, b, a, sub)
        local t = f:CreateTexture(nil, layer, nil, sub)
        t:SetColorTexture(r, g, b, a)
        parts[#parts + 1] = t
        return t
    end
    local bg = tex(0.02, 0.02, 0.02, 0.78, sublevel)
    bg:SetAllPoints()
    local top, left = tex(0, 0, 0, 0.9, sublevel + 1), tex(0, 0, 0, 0.9, sublevel + 1)
    local bottom, right = tex(0.32, 0.30, 0.26, 0.55, sublevel + 1), tex(0.32, 0.30, 0.26, 0.55, sublevel + 1)
    top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT") top:SetHeight(2)
    left:SetPoint("TOPLEFT") left:SetPoint("BOTTOMLEFT") left:SetWidth(2)
    bottom:SetPoint("BOTTOMLEFT") bottom:SetPoint("BOTTOMRIGHT") bottom:SetHeight(1)
    right:SetPoint("TOPRIGHT") right:SetPoint("BOTTOMRIGHT") right:SetWidth(1)
    parts.center = bg
    return parts
end

-- The background of the quest tree and of the tables: the game's dark inset colour. Returns nil (no sigil) and the
-- shade texture.
-- `out`: how far the edge stands outside the frame (a scroll frame cuts its contents at its own border, so with
-- the edge on it they would show over it).
function T.SigilBackground(f, out)
    out = out or 0
    local shade = f:CreateTexture(nil, "BACKGROUND", nil, -2)
    shade:SetAllPoints()
    shade:SetColorTexture(0.015, 0.015, 0.02, 0.82)
    -- a faint tiled stone, as behind the game's own panels
    local rock = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    rock:SetAllPoints()
    if pcall(rock.SetTexture, rock, "Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT") then
        rock:SetHorizTile(true)
        rock:SetVertTile(true)
        rock:SetAlpha(0.16)
    end
    -- a soft light from the top, so the area doesn't look flat
    local light = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    light:SetPoint("TOPLEFT")
    light:SetPoint("TOPRIGHT")
    light:SetHeight(90)
    T.Gradient(light, "VERTICAL", { 0.30, 0.25, 0.15, 0 }, { 0.30, 0.25, 0.15, 0.10 })
    f.ewBase = { shade, rock, light } -- (MapBackdrop hides them under a map)
    -- and the game's tooltip edge round it, over its contents (it takes no clicks)
    if f.GetFrameLevel then
        local edge = CreateFrame("Frame", nil, f, "BackdropTemplate")
        edge:SetPoint("TOPLEFT", -out, out)
        edge:SetPoint("BOTTOMRIGHT", out, -out)
        edge:SetFrameLevel(f:GetFrameLevel() + 8)
        if edge.SetBackdrop then
            edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
            edge:SetBackdropBorderColor(T.BRONZE[1], T.BRONZE[2], T.BRONZE[3], 1)
        end
        if edge.EnableMouse then edge:EnableMouse(false) end
        f.ewEdge = edge
    end
    return rock, shade
end

-- The map of a zone or dungeon behind the quest tree, as an old chart: the client's own map art (the tiles of its
-- world map), in sepia under a dark veil, scaled to cover the area and still while the tree moves. :SetMap(uiMapID)
-- shows one (nil or a map without art: nothing, the stone stays). Every map call is guarded: a client that has no
-- such map, or no art for it, raises errors there.
function T.MapBackdrop(f)
    local clip = CreateFrame("Frame", nil, f)
    clip:SetAllPoints()
    -- at the scroll frame's own level: under its scroll child (the tree), or the map's veil darkens the quests
    clip:SetFrameLevel(f:GetFrameLevel())
    -- and whenever the frame is raised later, again (a level set once is not kept relative to the parent)
    if f.HookScript then f:HookScript("OnShow", function() clip:SetFrameLevel(f:GetFrameLevel()) end) end
    clip:EnableMouse(false)
    -- everything is drawn on `clip` itself (no child frame, which would come out above the tree): the tiles are cut
    -- to the area with their texture coordinates
    local under = clip:CreateTexture(nil, "BACKGROUND", nil, -8)
    under:SetAllPoints()
    under:SetColorTexture(0.03, 0.025, 0.02, 0.95)
    local tiles = {}
    -- a dark veil over the map, darker at the edges, so the quests stay easy to read
    local veil = clip:CreateTexture(nil, "OVERLAY", nil, 1)
    veil:SetAllPoints()
    veil:SetColorTexture(0.02, 0.015, 0.01, 0.30)
    for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local e = clip:CreateTexture(nil, "OVERLAY", nil, 2)
        e:SetPoint(side)
        if i <= 2 then
            e:SetPoint("LEFT") e:SetPoint("RIGHT") e:SetHeight(60)
            T.Gradient(e, "VERTICAL", { 0, 0, 0, i == 1 and 0 or 0.65 }, { 0, 0, 0, i == 1 and 0.65 or 0 })
        else
            e:SetPoint("TOP") e:SetPoint("BOTTOM") e:SetWidth(80)
            T.Gradient(e, "HORIZONTAL", { 0, 0, 0, i == 3 and 0.65 or 0 }, { 0, 0, 0, i == 3 and 0 or 0.65 })
        end
    end
    clip:Hide()
    local layer -- the art layer shown: its size, to fit it to the area
    local function fit()
        if not layer then return end
        local w, h = clip:GetWidth() or 0, clip:GetHeight() or 0
        if w < 1 or h < 1 then return end
        local scale = math.max(w / layer.w, h / layer.h)
        -- the part of the map on show (in the map's pixels): centred, as wide and tall as the area
        local vx0, vy0 = (layer.w - w / scale) / 2, (layer.h - h / scale) / 2
        local vx1, vy1 = vx0 + w / scale, vy0 + h / scale
        for _, t in ipairs(tiles) do
            if t.inUse then
                local ix0, iy0 = math.max(t.tx, vx0), math.max(t.ty, vy0)
                local ix1, iy1 = math.min(t.tx + t.tw, vx1, layer.w), math.min(t.ty + t.th, vy1, layer.h)
                if ix1 > ix0 and iy1 > iy0 then
                    t:SetTexCoord((ix0 - t.tx) / t.tw, (ix1 - t.tx) / t.tw, (iy0 - t.ty) / t.th, (iy1 - t.ty) / t.th)
                    t:ClearAllPoints()
                    t:SetPoint("TOPLEFT", clip, "TOPLEFT", (ix0 - vx0) * scale, -(iy0 - vy0) * scale)
                    t:SetSize((ix1 - ix0) * scale, (iy1 - iy0) * scale)
                    t:Show()
                else
                    t:Hide()
                end
            end
        end
    end
    clip:SetScript("OnSizeChanged", fit)
    local api = {}
    api.frame = clip
    function api:SetVeil(alpha) veil:SetColorTexture(0.02, 0.015, 0.01, alpha) end
    function api:SetMap(mapID)
        if mapID == self.mapID then return end
        self.mapID = mapID
        layer = nil
        for _, t in ipairs(tiles) do t:Hide() t.inUse = false end
        local ok, layers, files = false, nil, nil
        if mapID and C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures then
            ok, layers = pcall(C_Map.GetMapArtLayers, mapID)
            if ok and type(layers) == "table" and layers[1] then
                ok, files = pcall(C_Map.GetMapArtLayerTextures, mapID, 1)
            else
                ok = false
            end
        end
        local L = ok and layers[1]
        local function base(shown)
            for _, t in ipairs(f.ewBase or {}) do t:SetShown(shown) end
        end
        if not (L and type(files) == "table" and #files > 0 and (L.tileWidth or 0) > 0 and (L.tileHeight or 0) > 0) then
            clip:Hide()
            base(true)
            return
        end
        base(false) -- the stone and its dark shade would lie over the map (same frame level)
        local cols = math.ceil(L.layerWidth / L.tileWidth)
        for i, file in ipairs(files) do
            local t = tiles[i]
            if not t then
                t = clip:CreateTexture(nil, "BACKGROUND", nil, 2)
                tiles[i] = t
            end
            t:SetTexture(file)
            if t.SetDesaturated then t:SetDesaturated(true) end
            t:SetVertexColor(0.95, 0.78, 0.52) -- sepia, as an old chart
            t:SetAlpha(0.50)
            t.tw, t.th = L.tileWidth, L.tileHeight
            t.tx, t.ty = ((i - 1) % cols) * L.tileWidth, math.floor((i - 1) / cols) * L.tileHeight
            t.inUse = true
        end
        layer = { w = L.layerWidth, h = L.layerHeight }
        clip:Show()
        fit()
    end
    return api
end

-- The window's frame: the game's metal window edge (the same as its own windows), or a dialog edge where the
-- client has no such template.
function T.ApplyGoldBorder(f, size, out, layer)
    local edge, native = T.TryTemplate("Frame", nil, f, "DialogBorderTemplate", "BackdropTemplate")
    edge:SetAllPoints()
    edge:SetFrameLevel(f:GetFrameLevel() + 1)
    if not native and edge.SetBackdrop then
        edge:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32,
            insets = { left = 11, right = 11, top = 11, bottom = 11 } })
    end
    -- only its edge: the template's own background would lie over what is drawn on `f`
    local bg = rawget(edge, "Bg")
    if type(bg) == "table" and bg.Hide then bg:Hide() end
    if edge.EnableMouse then edge:EnableMouse(false) end
    f.goldBorder = { edge }
    return f.goldBorder
end

-- Status icons: the game's own quest icons. "quest" (yellow !), "turnin" (yellow ?), "lock", "star".
local STATUS = {
    quest = { atlas = { "QuestNormal" }, file = "Interface\\GossipFrame\\AvailableQuestIcon" },
    turnin = { atlas = { "QuestTurnin" }, file = "Interface\\GossipFrame\\ActiveQuestIcon" },
    lock = { file = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK" },
    star = { atlas = { "PetJournal-FavoritesIcon" }, file = "Interface\\Common\\ReputationStar", coords = { 0, 0.5, 0, 0.5 } },
}
local function hasAtlas(name)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end
T.HasAtlas = hasAtlas

-- Puts an atlas (the first of `atlases` the client has) or else a file on a texture.
function T.SetArt(tex, atlases, file, coords)
    for _, name in ipairs(atlases or {}) do
        if tex.SetAtlas and hasAtlas(name) then
            tex:SetTexCoord(0, 1, 0, 1)
            tex:SetAtlas(name)
            return true
        end
    end
    tex:SetTexture(file)
    if coords then tex:SetTexCoord(unpack(coords)) else tex:SetTexCoord(0, 1, 0, 1) end
    return false
end

function T.SetStatusIcon(tex, kind)
    local s = STATUS[kind]
    if not s then tex:Hide() return end
    T.SetArt(tex, s.atlas, s.file, s.coords)
    tex:Show()
end

---------------------------------------------------------------------------------------------------------- buttons

-- One button for the whole addon (Emberwake 1.4.12): a dark bronze plate with the game's rounded tooltip edge in
-- bronze, a soft light along its top, gold text. Under the mouse the edge turns gold and the plate lightens.
-- "primary" (the main action of a panel) is the same plate in ember red; "danger" has red text. Every button, the
-- drop-downs and the switches use these same colours, so nothing on the window looks borrowed from elsewhere.
local EMBER_BACKDROP = {
    bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = false, edgeSize = 10,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}
T.EMBER_BACKDROP = EMBER_BACKDROP
T.BRONZE = { 0.66, 0.53, 0.32, 1 }
local PLATES = {
    -- { bottom, top } of the plate, at rest and under the mouse
    ghost = { { 0.05, 0.04, 0.03, 0.96 }, { 0.15, 0.12, 0.08, 0.96 }, { 0.09, 0.07, 0.04, 0.98 }, { 0.26, 0.20, 0.10, 0.98 } },
    danger = { { 0.05, 0.04, 0.03, 0.96 }, { 0.15, 0.12, 0.08, 0.96 }, { 0.12, 0.03, 0.02, 0.98 }, { 0.30, 0.08, 0.05, 0.98 } },
    primary = { { 0.24, 0.04, 0.02, 0.98 }, { 0.50, 0.11, 0.05, 0.98 }, { 0.34, 0.06, 0.03, 1 }, { 0.68, 0.17, 0.07, 1 } },
}
-- The plate of a box that is no button (switches, the zoom bar, the "Consolidate alts" toggle): the same edge and
-- colours. lit: the gold edge of a control that is on.
function T.EmberBox(f, lit)
    if not f.SetBackdrop then return f end
    f:SetBackdrop(EMBER_BACKDROP)
    f:SetBackdropColor(0.06, 0.05, 0.035, 0.96)
    if lit then f:SetBackdropBorderColor(T.rgba("gold")) else f:SetBackdropBorderColor(unpack(T.BRONZE)) end
    return f
end
function T.EmberFill(tex, on, hover)
    local p = PLATES[on and "primary" or "ghost"]
    T.Gradient(tex, "VERTICAL", hover and p[3] or p[1], hover and p[4] or p[2])
end

-- The ground of a window's contents (the quest chains, the settings, the play time report, the hidden quests): dark stone instead of the
-- template's grey, darker toward the edges, with a chiselled line round the inside. `top`: the height of the title
-- strip, which stays the game's own.
function T.WindowGround(body, top)
    local base = body:CreateTexture(nil, "BACKGROUND", nil, -8)
    base:SetPoint("TOPLEFT", 0, -(top or 0))
    base:SetPoint("BOTTOMRIGHT")
    base:SetColorTexture(0.035, 0.03, 0.024, 0.97)
    local stone = body:CreateTexture(nil, "BACKGROUND", nil, -7)
    stone:SetAllPoints(base)
    if pcall(stone.SetTexture, stone, "Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT") then
        stone:SetHorizTile(true)
        stone:SetVertTile(true)
        stone:SetVertexColor(0.80, 0.66, 0.50)
        stone:SetAlpha(0.22)
    end
    local function shade(p1, p2, w, h, orient, inFirst)
        local t = body:CreateTexture(nil, "BACKGROUND", nil, -6)
        t:SetPoint(p1, base, p1)
        t:SetPoint(p2, base, p2)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        local dark, clear = { 0, 0, 0, 0.55 }, { 0, 0, 0, 0 }
        if inFirst then T.Gradient(t, orient, dark, clear) else T.Gradient(t, orient, clear, dark) end
    end
    shade("TOPLEFT", "BOTTOMLEFT", 46, nil, "HORIZONTAL", true)
    shade("TOPRIGHT", "BOTTOMRIGHT", 46, nil, "HORIZONTAL", false)
    shade("BOTTOMLEFT", "BOTTOMRIGHT", nil, 40, "VERTICAL", true)
    -- the chiselled line: dark, with a faint bronze light just inside it
    local function line(inset, r, g, b, a)
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local t = body:CreateTexture(nil, "BORDER", nil, -7)
            t:SetColorTexture(r, g, b, a)
            if side == "TOP" or side == "BOTTOM" then
                t:SetPoint(side .. "LEFT", base, side .. "LEFT", inset, side == "TOP" and -inset or inset)
                t:SetPoint(side .. "RIGHT", base, side .. "RIGHT", -inset, side == "TOP" and -inset or inset)
                t:SetHeight(1)
            else
                t:SetPoint("TOP" .. side, base, "TOP" .. side, side == "LEFT" and inset or -inset, -inset)
                t:SetPoint("BOTTOM" .. side, base, "BOTTOM" .. side, side == "LEFT" and inset or -inset, inset)
                t:SetWidth(1)
            end
        end
    end
    line(3, 0, 0, 0, 0.85)
    line(4, 0.66, 0.53, 0.32, 0.22)
    return base
end

-- A check box (made from UICheckButtonTemplate) on the same dark bronze plate as the buttons: a square box with a
-- bronze edge, gold under the mouse, and the game's own gold check. `size`: the box (the check comes out a bit over it).
function T.StyleCheck(cb, size)
    size = size or 18
    cb:SetSize(size, size)
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture" }) do
        local t = cb[get] and cb[get](cb)
        if type(t) == "table" and t.SetAlpha then t:SetAlpha(0) end
    end
    local edge = cb:CreateTexture(nil, "BACKGROUND", nil, 1)
    edge:SetAllPoints()
    local fill = cb:CreateTexture(nil, "BACKGROUND", nil, 2)
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    T.Gradient(fill, "VERTICAL", { 0.05, 0.04, 0.03, 1 }, { 0.15, 0.12, 0.08, 1 })
    for _, get in ipairs({ "GetCheckedTexture", "GetDisabledCheckedTexture" }) do
        local t = cb[get] and cb[get](cb)
        if type(t) == "table" and t.ClearAllPoints then
            t:ClearAllPoints()
            t:SetPoint("CENTER", 0, 0)
            t:SetSize(size + 8, size + 8)
        end
    end
    local function paint()
        if cb.IsEnabled and cb:IsEnabled() == false then edge:SetColorTexture(0.30, 0.30, 0.30, 1)
        elseif cb.ewHover then edge:SetColorTexture(T.rgba("gold"))
        else edge:SetColorTexture(unpack(T.BRONZE)) end
    end
    cb:HookScript("OnEnter", function() cb.ewHover = true paint() end)
    cb:HookScript("OnLeave", function() cb.ewHover = false paint() end)
    cb:HookScript("OnEnable", paint)
    cb:HookScript("OnDisable", paint)
    paint()
    cb.ewBox = edge
    return cb
end

local function paintButton(b)
    local enabled = b:IsEnabled()
    local hover = enabled and b.hovered
    local fs = b:GetFontString()
    local style = b.themeStyle or "ghost"
    local p = PLATES[style] or PLATES.ghost
    if enabled then
        T.Gradient(b.fill, "VERTICAL", hover and p[3] or p[1], hover and p[4] or p[2])
    else
        T.Gradient(b.fill, "VERTICAL", { 0.04, 0.04, 0.04, 0.9 }, { 0.09, 0.09, 0.09, 0.9 })
    end
    if not enabled then
        b:SetBackdropBorderColor(0.30, 0.30, 0.30, 1)
    elseif hover then
        b:SetBackdropBorderColor(T.rgba("gold"))
    elseif style == "primary" then
        b:SetBackdropBorderColor(0.85, 0.62, 0.25, 1)
    else
        b:SetBackdropBorderColor(unpack(T.BRONZE))
    end
    if b.shine then b.shine:SetAlpha(enabled and (hover and 0.22 or 0.12) or 0.04) end
    if fs then
        if not enabled then fs:SetTextColor(T.rgba("locked"))
        elseif style == "danger" then fs:SetTextColor(1, hover and 0.35 or 0.25, hover and 0.30 or 0.20)
        elseif style == "primary" then fs:SetTextColor(1, hover and 1 or 0.92, hover and 0.9 or 0.70)
        else fs:SetTextColor(T.rgba(hover and "goldLight" or "gold")) end
    end
    if b.icon then b.icon:SetDesaturated(not enabled) end
    if b.shape and T.PaintShape then T.PaintShape(b) end
end
T.PaintButton = paintButton

local function addIcon(b, icon, h)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(h - 8, h - 8)
    b.icon:SetPoint("LEFT", 6, 0)
    b.icon:SetTexture(icon)
    if type(icon) == "string" and icon:find("^Interface\\Icons\\") then b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
end

local function flatButton(parent, text, w, h, style, icon)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w or 120, h or 22)
    b:SetBackdrop(EMBER_BACKDROP)
    b:SetBackdropColor(0, 0, 0, 0)
    b.themeStyle = style
    b.fill = b:CreateTexture(nil, "BACKGROUND")
    b.fill:SetPoint("TOPLEFT", 3, -3)
    b.fill:SetPoint("BOTTOMRIGHT", -3, 3)
    -- a thin light along the top, as on the game's own bevelled buttons
    b.shine = b:CreateTexture(nil, "BORDER")
    b.shine:SetPoint("TOPLEFT", 3, -3)
    b.shine:SetPoint("TOPRIGHT", -3, -3)
    b.shine:SetHeight(1)
    b.shine:SetColorTexture(1, 0.92, 0.70, 1)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    T.Font(fs, "body")
    fs:SetWordWrap(false)
    b:SetFontString(fs)
    fs:ClearAllPoints()
    if icon then
        addIcon(b, icon, h or 22)
        fs:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
        fs:SetPoint("RIGHT", -6, 0)
        fs:SetJustifyH("LEFT")
    else
        fs:SetPoint("LEFT", 6, 0)
        fs:SetPoint("RIGHT", -6, 0)
        fs:SetJustifyH("CENTER")
    end
    if b.SetPushedTextOffset then b:SetPushedTextOffset(1, -1) end
    if text then b:SetText(text) end
    b:HookScript("OnEnter", function(self) self.hovered = true; paintButton(self) end)
    b:HookScript("OnLeave", function(self) self.hovered = false; paintButton(self) end)
    b:HookScript("OnEnable", paintButton)
    b:HookScript("OnDisable", paintButton)
    b:HookScript("OnShow", paintButton)
    for _, method in ipairs({ "SetEnabled", "Enable", "Disable" }) do
        local original = b[method]
        b[method] = function(self, ...)
            original(self, ...)
            paintButton(self)
        end
    end
    paintButton(b)
    return b
end

-- The main action of a panel: the ember-red plate (it used to be the game's red UIPanelButtonTemplate, which mixed
-- a second button style into the window).
local function nativeButton(parent, text, w, h, icon)
    return flatButton(parent, text, w, h, "primary", icon)
end

function T.CreateGoldButton(parent, text, w, h, icon) return nativeButton(parent, text, w, h, icon) end
function T.CreateGhostButton(parent, text, w, h, icon) return flatButton(parent, text, w, h, "ghost", icon) end
-- turns a button into another of the three looks
function T.SetButtonStyle(b, style)
    b.themeStyle = style
    if b.fill then paintButton(b) end
end

-- Action icons: the game's own pictures for each action.
local ACTIONS = {
    waypoint = { atlas = { "Waypoint-MapPin-ChatIcon", "Waypoint-MapPin-Untracked" }, file = "Interface\\Minimap\\Tracking\\None" },
    chain = { file = "Interface\\Icons\\INV_Misc_Note_02", icon = true },
    open = { file = "Interface\\Icons\\INV_Misc_Book_09", icon = true },
    map = { file = "Interface\\Icons\\INV_Misc_Map02", icon = true },
    abandon = { atlas = { "common-icon-redx" }, file = "Interface\\Buttons\\UI-GroupLoot-Pass-Up" },
    focus = { atlas = { "QuestNormal" }, file = "Interface\\GossipFrame\\AvailableQuestIcon" },
}
function T.SetActionIcon(tex, kind)
    local a = ACTIONS[kind] or ACTIONS.waypoint
    T.SetArt(tex, a.atlas, a.file, a.icon and { 0.08, 0.92, 0.08, 0.92 } or nil)
end

function T.ActionIconText(kind, size)
    local a = ACTIONS[kind] or ACTIONS.waypoint
    for _, name in ipairs(a.atlas or {}) do
        if hasAtlas(name) then return ("|A:%s:%d:%d|a"):format(name, size, size) end
    end
    if a.icon then return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t"):format(a.file, size, size) end
    return ("|T%s:%d:%d|t"):format(a.file, size, size)
end

-- The quest drawer's action buttons: the game's red button with the action's icon on the left. `material` came
-- from the original look ("wood" / "stone") and is no longer used. A tooltip (b.tip) says what it does.
function T.CreatePlateButton(parent, text, w, h, material, iconKind)
    h = h or 24
    local b = flatButton(parent, nil, w or 150, h, "ghost")
    -- Emberwake: the game's own buttons carry a word only (an icon on a red button mixes two styles); the icon
    -- kind is kept for callers that ask for it, but not drawn
    if iconKind and false then
        b.icon = b:CreateTexture(nil, "OVERLAY")
        b.icon:SetSize(h - 8, h - 8)
        b.icon:SetPoint("LEFT", 6, 0)
        T.SetActionIcon(b.icon, iconKind)
        local fs = b:GetFontString()
        if fs then
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", b.icon, "RIGHT", 2, 0)
            fs:SetPoint("RIGHT", -6, 0)
            fs:SetJustifyH("CENTER")
        end
    end
    if text then b:SetText(text) end
    b:HookScript("OnEnter", function(self)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(type(self.tip) == "function" and self.tip() or self.tip)
            GameTooltip:Show()
        end
    end)
    b:HookScript("OnLeave", function(self)
        if self.tip then GameTooltip_Hide() end
    end)
    local function dim(self)
        if self.icon then
            local on = self:IsEnabled()
            self.icon:SetDesaturated(not on)
            self.icon:SetAlpha(on and 1 or 0.5)
        end
    end
    b:HookScript("OnShow", dim)
    for _, method in ipairs({ "SetEnabled", "Enable", "Disable" }) do
        local original = b[method]
        b[method] = function(self, ...)
            original(self, ...)
            dim(self)
        end
    end
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    return b
end

-- A small square button with a picture drawn by lines: "close" (X), "minimize" (_), "restore" (a box), "plus",
-- "minus", "center", chevrons... Grey, gold on hover, as the game's small controls.
local GLYPHS = {
    close = { { -4, 4, 4, -4 }, { -4, -4, 4, 4 } },
    minimize = { { -4, -3, 4, -3 } },
    restore = { { -4, 4, 4, 4 }, { 4, 4, 4, -4 }, { 4, -4, -4, -4 }, { -4, -4, -4, 4 }, { -4, 2, 4, 2 } },
    plus = { { -4, 0, 4, 0 }, { 0, -4, 0, 4 } },
    minus = { { -4, 0, 4, 0 } },
    center = { { -5, 0, -2, 0 }, { 2, 0, 5, 0 }, { 0, -5, 0, -2 }, { 0, 2, 0, 5 }, { -1, -1, 1, 1 }, { -1, 1, 1, -1 } },
    chevronRight = { { -2, 4, 2, 0 }, { 2, 0, -2, -4 } },
    chevronLeft = { { 2, 4, -2, 0 }, { -2, 0, 2, -4 } },
    collapseLeft = { { -1, 6, -7, 0 }, { -7, 0, -1, -6 }, { 6, 6, 0, 0 }, { 0, 0, 6, -6 } },
    expandRight = { { 1, 6, 7, 0 }, { 7, 0, 1, -6 }, { -6, 6, 0, 0 }, { 0, 0, -6, -6 } },
    chevronDown = { { -4, 2, 0, -2 }, { 0, -2, 4, 2 } },
    chevronUp = { { -4, -2, 0, 2 }, { 0, 2, 4, -2 } },
    -- (1.4.12) full screen: four corner brackets pointing out; back: the same brackets pointing in
    expand = { { -5, 5, -2, 5 }, { -5, 5, -5, 2 }, { 5, 5, 2, 5 }, { 5, 5, 5, 2 },
        { -5, -5, -2, -5 }, { -5, -5, -5, -2 }, { 5, -5, 2, -5 }, { 5, -5, 5, -2 } },
    collapse = { { -5, 2, -2, 2 }, { -2, 2, -2, 5 }, { 5, 2, 2, 2 }, { 2, 2, 2, 5 },
        { -5, -2, -2, -2 }, { -2, -2, -2, -5 }, { 5, -2, 2, -2 }, { 2, -2, 2, -5 } },
    plusBold = { { -5, 0, 5, 0 }, { 0, -5, 0, 5 } },
    minusBold = { { -5, 0, 5, 0 } },
}
function T.SetGlyph(b, glyph, anchor, ox, oy, color)
    b.glyphLines = b.glyphLines or {}
    anchor, ox, oy = anchor or b.glyphAnchor or "CENTER", ox or b.glyphX or 0, oy or b.glyphY or 0
    b.glyphAnchor, b.glyphX, b.glyphY, b.glyphColor = anchor, ox, oy, color or b.glyphColor
    for i, s in ipairs(GLYPHS[glyph] or {}) do
        local l = b.glyphLines[i]
        if not l then
            l = b:CreateLine(nil, "OVERLAY")
            l:SetThickness(b.glyphThickness or 1.5)
            b.glyphLines[i] = l
        end
        l:SetStartPoint(anchor, b, s[1] + ox, s[2] + oy)
        l:SetEndPoint(anchor, b, s[3] + ox, s[4] + oy)
        l:SetColorTexture(T.rgba(b.hovered and (b.glyphHover or "goldLight") or b.glyphColor or "gold"))
        l:Show()
    end
    for i = #(GLYPHS[glyph] or {}) + 1, #b.glyphLines do b.glyphLines[i]:Hide() end
    b.glyph = glyph
end

function T.CreateIconButton(parent, glyph, size, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or 18, size or 18)
    b.hl = b:CreateTexture(nil, "BACKGROUND")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0)
    T.SetGlyph(b, glyph)
    b:SetScript("OnEnter", function(self)
        self.hovered = true
        self.hl:SetColorTexture(1, 1, 1, 0.08)
        T.SetGlyph(self, self.glyph)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            GameTooltip:SetText(type(self.tip) == "function" and self.tip() or self.tip)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.hovered = false
        self.hl:SetColorTexture(1, 1, 1, 0)
        T.SetGlyph(self, self.glyph)
        GameTooltip_Hide()
    end)
    b.tip = tip
    return b
end

-- (1.4.12) Crisp icons for the small controls: solid bars snapped to the pixel grid (a drawn line blurs), gold
-- with a dark drop shadow, as the game's own icon glyphs. Each bar: centre x, y and width, height.
local SHAPES = { plus = { { 0, 0, 12, 2 }, { 0, 0, 2, 12 } }, minus = { { 0, 0, 12, 2 } } }
do
    local function corners(inward)
        local bars = {}
        for _, sx in ipairs({ -1, 1 }) do
            for _, sy in ipairs({ -1, 1 }) do
                if inward then
                    bars[#bars + 1] = { sx * 4.5, sy * 2, 5, 2 }
                    bars[#bars + 1] = { sx * 2, sy * 4.5, 2, 5 }
                else
                    bars[#bars + 1] = { sx * 3.5, sy * 6, 5, 2 }
                    bars[#bars + 1] = { sx * 6, sy * 3.5, 2, 5 }
                end
            end
        end
        return bars
    end
    SHAPES.expand, SHAPES.collapse = corners(false), corners(true)
end
SHAPES.plusBold, SHAPES.minusBold = SHAPES.plus, SHAPES.minus
SHAPES.minimize = { { 0, -4, 10, 2 } }
SHAPES.restore = { { 0, 4, 10, 2 }, { 0, -4, 10, 2 }, { -4, 0, 2, 10 }, { 4, 0, 2, 10 } }
-- an X from two bars turned a quarter each way (where the client can turn a texture; else the drawn glyph)
SHAPES.close = { { 0, 0, 13, 2, math.pi / 4 }, { 0, 0, 13, 2, -math.pi / 4 } }
do
    local q = math.pi / 4
    SHAPES.chevronDown = { { -2, -0.5, 6, 2, -q }, { 2, -0.5, 6, 2, q } }
    SHAPES.chevronUp = { { -2, 0.5, 6, 2, q }, { 2, 0.5, 6, 2, -q } }
    SHAPES.chevronRight = { { 0.5, 2, 6, 2, -q }, { 0.5, -2, 6, 2, q } }
    SHAPES.chevronLeft = { { -0.5, 2, 6, 2, q }, { -0.5, -2, 6, 2, -q } }
end
T.SHAPES = SHAPES

function T.SetShape(b, kind)
    b.shapeBars = b.shapeBars or {}
    local fitted = b.fitBars and b.fitBars[kind] -- (T.FitTool: measured in whole screen pixels)
    local bars = fitted or SHAPES[kind] or {}
    local n = 0
    for _, layer in ipairs({ "shadow", "main" }) do
        for _, r in ipairs(bars) do
            n = n + 1
            local t = b.shapeBars[n]
            if not t then
                t = b:CreateTexture(nil, "OVERLAY", nil, layer == "main" and 2 or 1)
                b.shapeBars[n] = t
            end
            t:SetDrawLayer("OVERLAY", layer == "main" and 2 or 1)
            t:ClearAllPoints()
            local dx, dy = 0, 0
            if layer == "shadow" then dx, dy = fitted and fitted.px or 1, -(fitted and fitted.px or 1) end
            local k = fitted and 1 or b.shapeScale or 1
            t:SetPoint("CENTER", b, b.glyphAnchor or "CENTER", r[1] * k + dx + (b.glyphX or 0), r[2] * k + dy + (b.glyphY or 0))
            local least = fitted and 0 or 1.5
            t:SetSize(math.max(least, r[3] * k), math.max(least, r[4] * k))
            if t.SetRotation then pcall(t.SetRotation, t, r[5] or 0) end
            if t.SetSnapToPixelGrid then pcall(t.SetSnapToPixelGrid, t, true) end
            t.isShadow = layer == "shadow"
            t:Show()
        end
    end
    for k = n + 1, #b.shapeBars do b.shapeBars[k]:Hide() end
    b.shape = kind
    T.PaintShape(b)
end

-- (1.4.12) every glyph that has a crisp shape is drawn as one (bars snapped to the pixel grid, with a shadow);
-- the others, and a client that can't turn a texture for the slanted ones, keep the drawn lines
local drawLines = T.SetGlyph
local function shapeUsable(kind)
    local bars = kind and SHAPES[kind]
    if not bars then return false end
    for _, r in ipairs(bars) do
        if r[5] then
            if T.canRotate == nil then
                local ok, probe = pcall(function() return UIParent:CreateTexture() end)
                T.canRotate = (ok and probe and probe.SetRotation) and true or false
                if ok and probe then probe:Hide() end
            end
            return T.canRotate
        end
    end
    return true
end
-- the arrows: the small refined arrow of the game's own drop-down buttons, turned to point the way; where the
-- client hasn't got it, a small crisp chevron
local ARROW_ATLAS = "common-dropdown-c-button-hover-arrow"
local ARROW_TURN = { chevronDown = 0, chevronUp = math.pi, chevronRight = math.pi / 2, chevronLeft = -math.pi / 2 }
local arrowOK
local function arrowUsable(glyph)
    if not ARROW_TURN[glyph] then return false end
    if arrowOK == nil then arrowOK = (T.HasAtlas(ARROW_ATLAS) and shapeUsable("close")) and true or false end
    return arrowOK
end
function T.SetGlyph(b, glyph, anchor, ox, oy, color)
    b.glyphAnchor = anchor or b.glyphAnchor or "CENTER"
    b.glyphX, b.glyphY = ox or b.glyphX or 0, oy or b.glyphY or 0
    b.glyphColor = color or b.glyphColor
    if b.arrowTex then b.arrowTex:Hide() end
    if not b.plainArrow and arrowUsable(glyph) then
        for _, l in ipairs(b.glyphLines or {}) do l:Hide() end
        for _, t in ipairs(b.shapeBars or {}) do t:Hide() end
        b.shape = nil
        if not b.arrowTex then b.arrowTex = b:CreateTexture(nil, "OVERLAY", nil, 3) end
        local t = b.arrowTex
        t:SetAtlas(ARROW_ATLAS)
        t:SetSize(11, 7)
        t:ClearAllPoints()
        t:SetPoint("CENTER", b, b.glyphAnchor, b.glyphX, b.glyphY)
        pcall(t.SetRotation, t, ARROW_TURN[glyph])
        if b.hovered then t:SetVertexColor(1, 1, 1) else t:SetVertexColor(1, 0.90, 0.65) end
        t:Show()
        b.glyph = glyph
        return
    end
    if shapeUsable(glyph) then
        for _, l in ipairs(b.glyphLines or {}) do l:Hide() end
        T.SetShape(b, glyph)
        b.glyph = glyph
    else
        for _, t in ipairs(b.shapeBars or {}) do t:Hide() end
        b.shape = nil
        drawLines(b, glyph, b.glyphAnchor, b.glyphX, b.glyphY, b.glyphColor)
    end
end
T.SetIcon = T.SetGlyph

-- (1.5.54) A small square button and the picture in it, both measured in whole screen pixels, with as many pixels
-- free on the left as on the right and above as below. (In interface units a button can come out 25 pixels wide with a
-- picture of 18 in it, which then sits a pixel to one side.)
-- `icon`: its texture, `iconSize` wide as seen; `shadow`: the part of that its art adds as a shadow at the right and
-- bottom. Without an icon: the drawn "minimize" line and "restore" box. Done again when the window's scale changes.
function T.FitTool(b, size, icon, iconSize, shadow)
    local ok, k = pcall(function() -- screen pixels in one unit of this button
        local _, high = GetPhysicalScreenSize()
        return high / 768 * b:GetEffectiveScale()
    end)
    if not ok or type(k) ~= "number" or k <= 0 then return end
    local n = math.floor(size * k + 0.5)
    local function pixels(units) -- the nearest whole number that leaves the same on both sides
        local v = math.floor(units * k + 0.5)
        if (n - v) % 2 ~= 0 then v = v + (v <= units * k and 1 or -1) end
        return math.max(1, v)
    end
    b:SetSize(n / k, n / k)
    if icon then
        local v = pixels(iconSize)
        local f = v + math.floor(v * (shadow or 0) + 0.5)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", (n - v) / 2 / k, -(n - v) / 2 / k)
        icon:SetSize(f / k, f / k)
    else
        local w, t = pixels(13) / k, pixels(2) / k
        local e = (w - t) / 2
        b.fitBars = {
            minimize = { { 0, 0, w, t }, px = 1 / k },
            restore = { { 0, e, w, t }, { 0, -e, w, t }, { -e, 0, t, w }, { e, 0, t, w }, px = 1 / k },
        }
        if b.glyph then T.SetGlyph(b, b.glyph) end
    end
end

-- (1.4.12) The arrow of a drop-down button (Filters, units): the same crisp gold chevron as the window's plus and
-- minus icons, centred in a small compartment at the button's right end, set off from the label by a thin bronze
-- line. The label should end at -labelRight (returned).
function T.DropArrow(b)
    local W = 20
    if not b.dropLine then
        b.dropLine = b:CreateTexture(nil, "ARTWORK", nil, 2)
        b.dropLine:SetColorTexture(T.BRONZE[1], T.BRONZE[2], T.BRONZE[3], 0.55)
        if b.dropLine.SetSnapToPixelGrid then pcall(b.dropLine.SetSnapToPixelGrid, b.dropLine, true) end
    end
    b.dropLine:ClearAllPoints()
    b.dropLine:SetPoint("TOPRIGHT", b, "TOPRIGHT", -W, -6)
    b.dropLine:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -W, 6)
    b.dropLine:SetWidth(1)
    b.plainArrow = true
    b.shapeScale = 0.9
    T.SetGlyph(b, "chevronDown", "RIGHT", -(W + 3) / 2, 0)
    return W + 4
end

function T.PaintShape(b)
    for _, t in ipairs(b.shapeBars or {}) do
        if t.isShadow then
            t:SetColorTexture(0, 0, 0, 0.85)
        elseif not (b.IsEnabled and b:IsEnabled()) and b.IsEnabled then
            t:SetColorTexture(0.45, 0.45, 0.45, 1)
        elseif b.hovered then
            t:SetColorTexture(T.rgba(b.glyphHover or "goldLight"))
        else
            t:SetColorTexture(T.rgba(b.glyphColor or "gold"))
        end
    end
end

-- (1.4.12) A small square control on the same ember plate as every other button: a picture from the game's own
-- art where the client has the file (`path`), else a glyph drawn in gold lines. Gold-light under the mouse.
function T.CreateToolButton(parent, glyph, size, tip, path)
    local b = flatButton(parent, nil, size or 24, size or 24, "ghost")
    b.glyphThickness, b.glyphColor = 2, "gold"
    b.shapeScale = 0.8 -- (1.4.12) every small control's picture about as big as the game's zoom magnifier
    local fileOK, atlas = false, nil
    if type(path) == "table" then
        -- the game's own art: the first atlas of the list the client has, else a file
        for _, name in ipairs(path.atlas or {}) do
            if not atlas and T.HasAtlas(name) then atlas = name end
        end
        if not atlas and path.file then
            local okID, id = pcall(function() return GetFileIDFromPath and GetFileIDFromPath(path.file) end)
            fileOK = okID and id ~= nil
        end
    elseif path then
        local okID, id = pcall(function() return GetFileIDFromPath and GetFileIDFromPath(path) end)
        fileOK = okID and id ~= nil
    end
    b.atlas = atlas
    if atlas or fileOK then
        local inner = (size or 24) - ((type(path) == "table" and path.inset) or 8)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(inner, inner)
        b.icon:SetPoint("CENTER", 0, 0)
        if atlas then
            b.icon:SetAtlas(atlas)
        else
            b.icon:SetTexture(type(path) == "table" and path.file or path)
            if type(path) == "table" and path.coords then b.icon:SetTexCoord(unpack(path.coords)) end
        end
    elseif glyph then
        T.SetIcon(b, glyph)
    end
    b.tip = tip
    b:HookScript("OnEnter", function(self)
        if self.shape then T.PaintShape(self) end
        if self.glyph then T.SetGlyph(self, self.glyph) end
        if self.icon then self.icon:SetVertexColor(1, 1, 1) end
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(type(self.tip) == "function" and self.tip() or self.tip)
            GameTooltip:Show()
        end
    end)
    b:HookScript("OnLeave", function(self)
        if self.shape then T.PaintShape(self) end
        if self.glyph then T.SetGlyph(self, self.glyph) end
        if self.icon then self.icon:SetVertexColor(0.90, 0.85, 0.75) end
        GameTooltip_Hide()
    end)
    if b.icon then b.icon:SetVertexColor(0.90, 0.85, 0.75) end
    return b
end

-- (1.4.12) The game's own round page-arrow button (the spell book's), "prev" or "next", where the client has the art;
-- else a tool plate with a chevron. For collapsing and opening the side panel.
function T.CreateArrowButton(parent, dir, size, tip)
    local base = dir == "prev" and "Interface\\Buttons\\UI-SpellbookIcon-PrevPage" or "Interface\\Buttons\\UI-SpellbookIcon-NextPage"
    local okID, id = pcall(function() return GetFileIDFromPath and GetFileIDFromPath(base .. "-Up") end)
    if not (okID and id) then
        return T.CreateToolButton(parent, dir == "prev" and "chevronLeft" or "chevronRight", size or 24, tip)
    end
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or 26, size or 26)
    b:SetNormalTexture(base .. "-Up")
    b:SetPushedTexture(base .. "-Down")
    b:SetDisabledTexture(base .. "-Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b.tip = tip
    b:SetScript("OnEnter", function(self)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(type(self.tip) == "function" and self.tip() or self.tip)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

---------------------------------------------------------------------------------------------------------- bars

-- A thin bar: a dark track and a fill. :SetProgress(done, total) or :SetValue(0-1); :SetFillColor(name).
-- With text = true, a centered label goes on it (:SetLabel).
function T.CreateProgressBar(parent, h, fillColor, withText)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(h or 4)
    bar.track = bar:CreateTexture(nil, "BACKGROUND")
    bar.track:SetAllPoints()
    bar.track:SetColorTexture(0, 0, 0, 0.45)
    bar.fill = bar:CreateTexture(nil, "ARTWORK")
    bar.fill:SetPoint("TOPLEFT")
    bar.fill:SetPoint("BOTTOMLEFT")
    bar.fill:SetWidth(0.001)
    bar.value = 0
    -- the game's status bar texture, tinted
    function bar:SetFillColor(name, alpha)
        self.fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
        self.fill:SetVertexColor(T.rgba(name, alpha))
    end
    function bar:SetValue(v)
        v = math.max(0, math.min(1, v or 0))
        self.value = v
        local w = (self:GetWidth() or 0) * v
        self.fill:SetWidth(math.max(0.001, w))
        self.fill:SetShown(v > 0)
    end
    function bar:SetProgress(done, total)
        self:SetValue(total and total > 0 and done / total or 0)
    end
    bar:SetScript("OnSizeChanged", function(self) self:SetValue(self.value) end)
    bar:SetFillColor(fillColor or "gold")
    if withText then
        bar.label = T.Text(bar, "small", "text")
        bar.label:SetPoint("CENTER", 0, 0)
        function bar:SetLabel(s) self.label:SetText(s) end
    end
    return bar
end

---------------------------------------------------------------------------------------------------------- inputs

-- The game's search box (SearchBoxTemplate: magnifier, grey hint text, clear button); a plain dark box where the
-- client lacks the template. box.Instructions is the hint, box.clearButton the clear button, as the callers expect.
function T.CreateSearchBox(parent, w, placeholder)
    -- (1.4.12) always our own box, on the same ember plate as the buttons beside it and as high (24): the game's
    -- search box art is lower and its end caps stick out past the frame, so it never lined up with them
    local box, native = CreateFrame("EditBox", nil, parent, "BackdropTemplate"), false
    box:SetSize(w or 200, 24)
    box:SetAutoFocus(false)
    if native then
        local hint = box.Instructions
        if not hint then
            hint = T.Text(box, "small", "locked", "ARTWORK")
            hint:SetPoint("LEFT", 20, 0)
            box.Instructions = hint
        end
        hint:SetText(placeholder or "")
        box.clearButton = box.clearButton or box.ClearButton
        if not box.clearButton then
            local clear = T.CreateIconButton(box, "close", 16)
            clear:SetPoint("RIGHT", -2, 0)
            clear:Hide()
            box.clearButton = clear
        end
        box.clearButton:HookScript("OnClick", function() box:SetText("") box:ClearFocus() end)
        box:HookScript("OnTextChanged", function(self)
            local empty = (self:GetText() or "") == ""
            box.Instructions:SetShown(empty)
            box.clearButton:SetShown(not empty)
        end)
        box:HookScript("OnEscapePressed", function(self) self:ClearFocus() end)
        return box
    end
    T.EmberBox(box)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(24, 20, 0, 0)
    local icon = box:CreateTexture(nil, "OVERLAY")
    icon:SetSize(13, 13)
    icon:SetPoint("LEFT", 7, 0)
    icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    icon:SetVertexColor(T.rgba("muted"))
    local hint = T.Text(box, "small", "locked", "ARTWORK")
    hint:SetPoint("LEFT", 24, 0)
    hint:SetText(placeholder or "")
    box.Instructions = hint
    local clear = T.CreateIconButton(box, "close", 16)
    clear:SetPoint("RIGHT", -4, 0)
    clear:Hide()
    clear:SetScript("OnClick", function()
        box:SetText("")
        box:ClearFocus()
    end)
    box.clearButton = clear
    box:HookScript("OnTextChanged", function(self)
        local empty = (self:GetText() or "") == ""
        hint:SetShown(empty)
        clear:SetShown(not empty)
    end)
    box:HookScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

-- The game's slider look: its bar and its knob.
function T.StyleSlider(slider)
    -- (1.4.12) the game's own options slider where the client has it (a slim bar with a round gold knob, as in its
    -- settings), else an engraved groove and a bronze knob; no more of the old silver one
    if T.HasAtlas("Minimal_SliderBar_Button") and T.HasAtlas("_Minimal_SliderBar_Middle") then
        local left = slider:CreateTexture(nil, "BACKGROUND")
        left:SetAtlas("Minimal_SliderBar_Left", true)
        left:SetPoint("LEFT", 0, 0)
        local right = slider:CreateTexture(nil, "BACKGROUND")
        right:SetAtlas("Minimal_SliderBar_Right", true)
        right:SetPoint("RIGHT", 0, 0)
        local mid = slider:CreateTexture(nil, "BACKGROUND")
        mid:SetAtlas("_Minimal_SliderBar_Middle", true)
        mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
        mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
        slider:SetThumbTexture("Interface\\Buttons\\WHITE8x8")
        local thumb = slider:GetThumbTexture()
        if thumb then
            thumb:SetAtlas("Minimal_SliderBar_Button", true)
        end
        return
    end
    local groove = slider:CreateTexture(nil, "BACKGROUND")
    groove:SetPoint("LEFT", 0, 0)
    groove:SetPoint("RIGHT", 0, 0)
    groove:SetHeight(6)
    T.Gradient(groove, "VERTICAL", { 0.10, 0.08, 0.05, 0.9 }, { 0, 0, 0, 0.9 })
    local lip = slider:CreateTexture(nil, "BORDER")
    lip:SetPoint("TOPLEFT", groove, "BOTTOMLEFT")
    lip:SetPoint("TOPRIGHT", groove, "BOTTOMRIGHT")
    lip:SetHeight(1)
    lip:SetColorTexture(0.66, 0.53, 0.32, 0.35)
    slider.track = groove
    slider:SetThumbTexture("Interface\\Buttons\\WHITE8x8")
    local thumb = slider:GetThumbTexture()
    if thumb then
        thumb:SetSize(10, 18)
        T.Gradient(thumb, "HORIZONTAL", { 0.80, 0.62, 0.28, 1 }, { 0.38, 0.27, 0.11, 1 })
    end
end
