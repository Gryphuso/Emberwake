local ADDON, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)
local C_QuestLog = ns.QuestLog or C_QuestLog -- never the game's table directly (QuestLogCompat.lua)
local T = ns.Theme

-- The chain-tree renderer (nodes, their connectors, the status halo and pulse, the compact title at low zoom): one
-- instance per canvas that needs to show it. The main window owns one (its tree, search results aside); a pinned
-- chain window (PinnedChains.lua) owns a smaller one of its own. Each instance keeps its own node/rail/gem/arrow
-- pools and node positions, so several can be on screen at once without stepping on each other.
--
-- ns.NewTreeView(parent, opts) -> instance
--   opts.onClick(quest, button, instance)    -- a node's click (left: usually toggle its details; right: its menu)
--   opts.onDragStart(instance), opts.onDragStop(instance)   -- dragging a node (nil: dragging it does nothing)
--   opts.wholeChainLit() -> set or nil   -- when the selected quest is in this set, the whole set lights up (not
--     just the path to it); called on each Render, since what it returns can change between one and the next
-- instance:Render(quests, filterFn, selected) -> layout
--   quests: the entry's quest list; filterFn(q) -> shown or not; selected: the quest whose chain to highlight
--   (its path lit, the rest of what's shown dimmed), or nil for none. Returns BuildLayout's layout (row/col counts
--   included, for the caller to size its own scroll holder).
-- instance.canvas -- the frame everything is drawn onto; the caller places, scales and scrolls it
-- instance.nodePos -- { [questId] = {x, y} }, in canvas units, kept from the last Render
-- instance:SetZoom(z) -- for the compact low-zoom title (see COMPACT_ZOOM); purely cosmetic, does not scale canvas

-- (1.4.12) bigger cards, so whole quest names fit, and more room (and longer lines) between them
local NODE_W, NODE_H, GAP_X, GAP_Y, PAD = 260, 96, 44, 72, 30
local NODE_ICON, NODE_ICONS = 14, 5
local NODE_CORNER, NODE_PAD_X, NODE_PAD_TOP, NODE_PAD_BOTTOM = 18, 25, 14, 13
ns.TREE_NODE_W, ns.TREE_NODE_H = NODE_W, NODE_H -- read by callers that must place things around the canvas

local function itemIcon(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local icon = f and select(5, f(id))
    return icon or 134400
end

-- ns.STATUS_COLORS / ns.STATUS_LABELS: set by MainWindow.lua; read live below (load order between the two
-- files is not guaranteed), never snapshotted into a local at this top level.
local REPEATABLE_COLOR = { 0.45, 0.80, 1.00 }

-- A node is a card in the game's tooltip style. Its state shows four ways at once, so it reads at any zoom: the
-- quest icon on its left (! to take, ? in progress, a gold ? ready to turn in, a tick done, a lock locked), a colour
-- strip along its left edge, the colour of its title and its edge. Each look: edge, strip, the card's bottom and top
-- colours, the title's colour.
local LOOKS = {
    -- (1.4.12) fuller colours, so the cards stand out on the map behind them
    available = { edge = { 0.90, 0.72, 0.28 }, strip = { 1.00, 0.82, 0.00 }, bottom = { 0.10, 0.07, 0.02 }, top = { 0.34, 0.25, 0.07 }, title = { 1.00, 0.85, 0.20 }, icon = "available" },
    active = { edge = { 1.00, 0.62, 0.12 }, strip = { 1.00, 0.66, 0.10 }, bottom = { 0.12, 0.06, 0.01 }, top = { 0.40, 0.22, 0.04 }, title = { 1.00, 1.00, 1.00 }, icon = "active" },
    ready = { edge = { 0.36, 0.86, 0.30 }, strip = { 0.20, 1.00, 0.20 }, bottom = { 0.04, 0.10, 0.02 }, top = { 0.12, 0.32, 0.06 }, title = { 0.50, 1.00, 0.50 }, icon = "ready" },
    done = { edge = { 0.42, 0.58, 0.40 }, strip = { 0.30, 0.80, 0.30 }, bottom = { 0.04, 0.07, 0.04 }, top = { 0.13, 0.20, 0.12 }, title = { 0.78, 0.92, 0.76 }, icon = "done" },
    locked = { edge = { 0.40, 0.40, 0.40 }, strip = { 0.40, 0.40, 0.40 }, bottom = { 0.05, 0.05, 0.05 }, top = { 0.15, 0.15, 0.15 }, title = { 0.70, 0.70, 0.70 }, icon = "locked" },
    missed = { edge = { 0.60, 0.20, 0.18 }, strip = { 0.85, 0.18, 0.15 }, bottom = { 0.07, 0.02, 0.02 }, top = { 0.22, 0.07, 0.06 }, title = { 0.75, 0.60, 0.60 }, icon = "missed" },
}
local PICKED_EDGE = { 1.00, 0.82, 0.00 }
ns.TREE_LOOKS = LOOKS -- the legend under the tree (MainWindow.lua) uses the same colours and icons

-- The quest icons of the looks, from the game's own art.
local ICONS = {
    available = { atlas = { "QuestNormal" }, file = "Interface\\GossipFrame\\AvailableQuestIcon" },
    active = { atlas = { "QuestTurnin" }, file = "Interface\\GossipFrame\\ActiveQuestIcon", grey = true },
    ready = { atlas = { "QuestTurnin" }, file = "Interface\\GossipFrame\\ActiveQuestIcon" },
    done = { file = "Interface\\RaidFrame\\ReadyCheck-Ready" },
    locked = { file = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK" },
    missed = { file = "Interface\\RaidFrame\\ReadyCheck-NotReady" },
}
function ns.SetTreeIcon(tex, kind)
    local i = ICONS[kind] or ICONS.available
    T.SetArt(tex, i.atlas, i.file)
    if tex.SetDesaturated then tex:SetDesaturated(i.grey == true) end
    tex:SetVertexColor(1, 1, 1, i.grey and 0.85 or 1)
end
function ns.TreeIconText(kind, size)
    local i = ICONS[kind] or ICONS.available
    for _, name in ipairs(i.atlas or {}) do
        if T.HasAtlas(name) then
            return i.grey and ("|A:%s:%d:%d:0:0:160:160:160|a"):format(name, size, size) or ("|A:%s:%d:%d|a"):format(name, size, size)
        end
    end
    return ("|T%s:%d:%d|t"):format(i.file, size, size)
end

-- zoomed out, the title is drawn bigger so it stays about 10 px on screen (sharp, not a blur); up to 28 (at 35 %)
-- (1.4.12) at most 22: three lines of it still fit inside the card's height, so far out the name never runs out of it
local COMPACT_ZOOM, TITLE_SCREEN_SIZE, TITLE_MAX_SIZE = 0.75, 10, 22
function ns.UI_NodeTitleSize(zoom)
    local base = T.fonts.quest[2]
    if zoom >= COMPACT_ZOOM then return base end
    return math.min(TITLE_MAX_SIZE, math.max(base, TITLE_SCREEN_SIZE / zoom))
end

local HIGH_LEVEL_ALPHA, LOW_LEVEL_ALPHA = 0.75, 0.88
local IGNORED_ALPHA = 0.45 -- ignored and not done (QuestState.lua): still there, but out of the way
local OFF_CHAIN_ALPHA, OFF_CHAIN_LINE_ALPHA = 0.55, 0.35
-- connectors: thin lines, gold where the chain is lit or done, grey elsewhere
local RAIL_W = 3
local RAIL_LIT, RAIL_PLAIN = { 0.85, 0.68, 0.20 }, { 0.48, 0.46, 0.42 }

local function showNodeTooltip(btn)
    local q, status, reasons = btn.quest, btn.status, btn.reasons
    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
    GameTooltip:AddLine(ns.QuestTitle(q.id, q.name), 1, 1, 1)
    local c = ns.STATUS_COLORS[status]
    local alt = status == "done" and not C_QuestLog.IsQuestFlaggedCompleted(q.id) and ns.DoneByAltsText(q.id)
    GameTooltip:AddLine(alt and ns.L["Completed by %s"]:format(alt) or ns.STATUS_LABELS[status], c[1], c[2], c[3])
    if btn.readyToTurnIn then GameTooltip:AddLine(ns.L["Ready to turn in"], 0.35, 1, 0.35) end
    if ns.QuestSetAside(q.id) then GameTooltip:AddLine(ns.L["Ignored: left out of the progress"], 0.62, 0.62, 0.62) end
    if q.repeatable then GameTooltip:AddLine(ns.L["Repeatable"], REPEATABLE_COLOR[1], REPEATABLE_COLOR[2], REPEATABLE_COLOR[3]) end
    for _, w in ipairs(ns.QuestWarnings(q)) do GameTooltip:AddLine(w, 1, 0.55, 0.1, true) end
    if q.level then
        GameTooltip:AddLine(ns.L["Level %d%s"]:format(q.level, q.minLevel and ns.L[" (min %d)"]:format(q.minLevel) or ""), 0.8, 0.8, 0.8)
    end
    if q.giver then
        GameTooltip:AddLine(ns.L["Starts at: "] .. q.giver, 0.8, 0.8, 0.8)
    end
    if btn.elite then
        GameTooltip:AddLine(ns.L["Elite: recommended with a group"], 1, 0.4, 0.4)
    end
    if q.dungeon then
        local e = ns.entries[q.dungeon]
        GameTooltip:AddLine(ns.L["Done inside the instance: %s"]:format(e and ns.EntryName(e) or "?"), 1, 0.82, 0.2)
    end
    for _, r in ipairs(reasons or {}) do
        GameTooltip:AddLine(r, 1, 0.3, 0.3)
    end
    if q.note then
        GameTooltip:AddLine(q.note, 1, 0.82, 0, true)
    end
    GameTooltip:AddLine("ID " .. q.id, 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

-- What a node says under its title, and in which color (see MainWindow.lua's original comment).
local entryIds = {}
local function inEntry(entryId, id)
    local set = entryIds[entryId]
    if not set then
        set = {}
        local d = ns.entries[entryId]
        for _, other in ipairs(d and d.quests or {}) do set[other.id] = true end
        entryIds[entryId] = set
    end
    return set[id] == true
end

local function outsideRequirement(q)
    for _, id in ipairs(q.requires or {}) do
        if not ns.IsQuestDone(id) and not inEntry(q.entryId, id) then
            local def = ns.FindQuestDef(id)
            return ns.L["Requires: "] .. ns.QuestTitle(id, def and def.name)
        end
    end
end

local function nodeSubtitle(q, status, ready)
    if status == "done" then
        local alt = not C_QuestLog.IsQuestFlaggedCompleted(q.id) and ns.DoneByAltsText(q.id)
        return alt and ns.L["Completed by %s"]:format(alt) or ns.STATUS_LABELS.done, { T.rgba("gold") }
    elseif status == "locked" then
        local outside = outsideRequirement(q)
        if outside then return outside, { T.rgba("danger") } end
        if q.minLevel and UnitLevel("player") < q.minLevel then
            return ns.L["Level %d required"]:format(q.minLevel), { T.rgba("danger") }
        end
        return ns.STATUS_LABELS.locked, { T.rgba("danger") }
    elseif status == "missed" then
        return ns.STATUS_LABELS[status], { T.rgba("danger") }
    elseif ready then
        return ns.L["Ready to turn in"], { T.rgba("ready") }
    elseif status == "active" then
        return ns.STATUS_LABELS.active, { T.rgba("active") }
    end
    local level = q.level or q.minLevel
    local zone = q.start and q.start.area and C_Map.GetAreaInfo(q.start.area)
    local text = ((level and ("[" .. level .. "] ") or "") .. (zone or "")):gsub(" $", "")
    return text, level and { ns.QuestLevelColorRGB(level) } or { T.rgba("muted") }
end

local Instance = {}
Instance.__index = Instance

-- (1.5.11) Zoomed out the title grows as the zoom goes out, in a box of the same width: left to the game it wrapped
-- differently at nearly every step (a word hopping between lines while zooming). Instead its lines are broken once,
-- for the largest size and the narrowest box it gets, so it keeps the same lines at every zoomed-out step.
-- (1.5.19) The game itself never wraps a title any more (word wrap off, the lines are ours, with "\n"): it measures
-- text in screen pixels, so at one zoom a line fitted its box and at the next it didn't, and a word hopped to the
-- next line (or, for a frame, the title ran over the next card). The lines are measured a bit narrower than the
-- box they get, so a line is never cut short either. The same for the full card's title, zoomed in.
local COMPACT_TEXT_W = NODE_W - (NODE_H * 0.2 + 6) - 40 - 8 - 14 - 4
local FULL_TEXT_W = NODE_W - (NODE_H * 0.2 + 6) - 20 - 8 - 14 -- (the icon is 20 on the full card)
local LINE_SLACK = 10 -- what a line may grow on screen before the box would cut it
local brokenLines, measurer = {}, nil
local function breakTitle(title, size, boxW, maxLines)
    if not title or title == "" then return title end
    local key = size .. ":" .. boxW .. ":" .. maxLines .. ":" .. title
    local done = brokenLines[key]
    if done then return done end
    if not measurer then
        local ok, fs = pcall(function()
            local holder = CreateFrame("Frame", nil, UIParent)
            holder:Hide()
            local f = holder:CreateFontString(nil, "ARTWORK")
            if f.SetWordWrap then f:SetWordWrap(false) end
            return f
        end)
        if not ok or not fs then return title end
        measurer = fs
    end
    local measured = true
    measurer:SetFont(T.fonts.quest[1], size, "")
    local function width(text)
        measurer:SetText(text)
        local w = measurer.GetUnboundedStringWidth and measurer:GetUnboundedStringWidth() or measurer:GetStringWidth()
        w = tonumber(w) or 0
        if w <= 0 then -- (no font yet: a rough guess, not kept)
            measured = false
            w = #text * size * 0.5
        end
        return w
    end
    local limit = boxW - LINE_SLACK
    local lines, line = {}, nil
    for word in title:gmatch("%S+") do
        if not line then
            line = word
        elseif width(line .. " " .. word) <= limit then
            line = line .. " " .. word
        else
            lines[#lines + 1] = line
            line = word
        end
    end
    if line then lines[#lines + 1] = line end
    if #lines > maxLines then -- what doesn't fit ends in "..."
        local last = table.concat(lines, " ", maxLines)
        while #last > 1 and width(last .. "...") > limit do last = last:sub(1, -2) end
        for k = #lines, maxLines + 1, -1 do lines[k] = nil end
        lines[maxLines] = last:gsub("%s+$", "") .. "..."
    end
    done = table.concat(lines, "\n")
    if measured then brokenLines[key] = done end
    return done
end
local function compactTitle(title) return breakTitle(title, TITLE_MAX_SIZE, COMPACT_TEXT_W + LINE_SLACK, 3) end

-- (1.5.13) The icon's size and the title's place and scale for zoom `z`. Zoomed out the title is set once in the
-- largest size, with its lines fixed (compactTitle), on a frame of its own that is scaled down smoothly with the
-- zoom: no new font size and no new line breaks while zooming (setting a new font size every few frames made the
-- text flicker), it just grows and shrinks. Zoomed in the title is in the usual size, at scale 1.
-- (1.5.22) one layout of the card at every zoom: the icon and the title keep one size on the card and simply zoom
-- with it, like a picture (growing them as the zoom went out kept the text moving about on the card)
-- (1.5.23) The title and its icon are drawn at a fixed size in SCREEN PIXELS, on a frame that cancels the zoom
-- (like the plate): text scaled with the zoom is drawn again by the game at a new size on every frame, and its
-- letters and spacing shifted by a pixel here and there all the time. Now the title only moves along with its card
-- while zooming; its size changes only when the zoom stops, and only zoomed far out, where the card got too small
-- for it (whole pixel sizes, its lines kept). Zoomed in, it stays TITLE_PX.
local TITLE_PX, ICON_PX = 13, 16 -- (screen pixels)
local TITLE_REF_W = 100 -- (the title's box at TITLE_PX, in pixels: its lines are broken for this, once)
local function pxPerUnit(frame) -- screen pixels per unit of `frame`
    local ok, v = pcall(function()
        local _, physH = GetPhysicalScreenSize()
        local eff = frame:GetEffectiveScale()
        if not physH or physH <= 0 or not eff or eff <= 0 then return nil end
        return (physH / 768) * eff
    end)
    return ok and v or 1
end
-- (1.5.20) the card's plate and (1.5.23) its title cancel the canvas' zoom
local function setPlateScale(b)
    local cs = math.max(0.05, b.view.canvas:GetScale() or 1)
    if b.plateScale ~= cs then
        b.plateScale = cs
        b.plate:SetScale(1 / cs)
        b.titleFrame:SetScale(1 / cs)
    end
    return cs
end
-- the title's place: its left end where the icon's left was on the card (scaling with the card), centred on the
-- card's height; set on every frame of a zoom (a point, no new font)
local function placeTitle(b)
    local cs = setPlateScale(b)
    local x = (NODE_H * 0.2 + 6) * cs -- (title frame units: a card unit is `cs` of them)
    if b.titleX ~= x then
        b.titleX = x
        b.titleFrame:SetPoint("LEFT", b, "LEFT", x, 0)
    end
end

-- The node's text: the title alone, at a fixed pixel size (see TITLE_PX).
function Instance:fitNodeText(b)
    local compact = true
    local cs = setPlateScale(b)
    local unit = pxPerUnit(b.titleFrame)
    -- the size: TITLE_PX, smaller (whole pixels) only when the card is too small for it on screen
    local cardPx = cs * pxPerUnit(self.canvas:GetParent() or b)
    local roomW = (NODE_W - (NODE_H * 0.2 + 6) - 12) * cardPx - ICON_PX - 6
    local roomH = NODE_H * cardPx * 0.85
    local fit = math.min(1, roomW / (TITLE_REF_W + ICON_PX + 6), roomH / (TITLE_PX * 3.6))
    local px = math.max(5, math.floor(TITLE_PX * fit + 0.5))
    if self.deferEdges and b.titlePx then px = b.titlePx end -- (while gliding: kept, see SetZoom)
    if b.titlePx ~= px or b.titleUnit ~= unit then
        b.titlePx, b.titleUnit = px, unit
        local iconPx = math.max(6, math.floor(ICON_PX * px / TITLE_PX + 0.5))
        b.text:SetFont(T.fonts.quest[1], px / unit, "")
        b.text:SetWidth((TITLE_REF_W + LINE_SLACK) * px / TITLE_PX / unit)
        b.statusIcon:SetSize(iconPx / unit, iconPx / unit)
        b.statusIcon:ClearAllPoints()
        b.statusIcon:SetPoint("LEFT", b.titleFrame, "LEFT", 0, 0)
        b.text:ClearAllPoints()
        b.text:SetPoint("LEFT", b.titleFrame, "LEFT", (iconPx + 6) / unit, 0)
    end
    b.titleX = nil
    placeTitle(b)
    local title = breakTitle(b.fullTitle, TITLE_PX, TITLE_REF_W + LINE_SLACK, 3)
    if b.titleShown ~= title then
        b.titleShown = title
        b.text:SetText(title or "")
    end
    if b.compact ~= compact then
        b.compact = compact
        -- the whole name: up to three lines zoomed out, two on the full card
        -- (1.5.21) word wrap stays on (off, the game showed only the first line), but the lines are ours (breakTitle)
        -- and fit their box with room to spare, so the game never breaks a line itself
        b.text:SetWordWrap(true)
        if b.text.SetMaxLines then b.text:SetMaxLines(compact and 3 or 2) end
        -- zoomed out the name may not grow past the card: what doesn't fit ends in "..."
        b.text:SetHeight(0)
        b.veil:SetPoint("BOTTOMRIGHT", compact and b.text or b.sub, "BOTTOMRIGHT", 6, -2)
        b.sub:SetShown(not compact)
        b.xp:SetShown(not compact)
        b.money:SetShown(not compact)
    end
    -- (1.4.12) the card's edge: the game's rounded tooltip edge, as on every other button of the window.
    -- (1.5.20) On the plate, which cancels the zoom: a whole number of screen pixels at every zoom, set once, not on
    -- every zoom step.
    local edge = 1 / pxPerUnit(b.plate) -- (one screen pixel; the rings are whole pixels of it)
    edge = math.floor(edge * 10000 + 0.5) / 10000
    if b.edgeWidth ~= edge then
        b.edgeWidth = edge
        b:SetCardEdge(edge)
    end
    for _, icon in ipairs(b.icons) do icon:SetShown(icon.wanted and not compact) end
    b.badge:SetShown(b.badgeWanted == true and not compact) -- (elite, dungeon) too small to read when zoomed out
end

-- While the main window's zoom glides: the titles and icons follow the zoom on every frame (a scale and a size, no
-- new font), so the text grows and shrinks smoothly with it.
function Instance:GlideText(z)
    self.nodeZoom = z
    self.deferEdges = true
    local compact = true
    for _, b in ipairs(self.nodeButtons) do
        if b:IsShown() then
            if b.compact ~= compact then self:fitNodeText(b) else placeTitle(b) end
        end
    end
    -- (1.5.21) the links too, every frame: each one stays the same whole number of screen pixels wide (scaled along
    -- with the zoom they were a pixel thicker or thinner from frame to frame)
    self:RefitRails()
end

-- Resizes the title for every node already drawn, for the zoom now in effect (see SetZoom).
function Instance:RefitNodes()
    for _, b in ipairs(self.nodeButtons) do self:fitNodeText(b) end
end

-- (1.4.12) the links' widths: 3 canvas units (its dark bed 2 more), so they scale with the zoom like the cards and
-- arrowheads, rounded to whole screen pixels at the zoom in effect so every link is exactly as thick as the others
function Instance:railWidths()
    local core, bed = RAIL_W, RAIL_W + 2
    pcall(function()
        local _, physH = GetPhysicalScreenSize()
        local eff = self.canvas:GetEffectiveScale()
        if not physH or physH <= 0 or not eff or eff <= 0 then return end
        local perUnit = physH / 768
        -- (the canvas's scale holds the zoom, so the lines grow and shrink with the cards and arrowheads)
        local n = math.max(1, math.floor(RAIL_W * perUnit * eff + 0.5))
        local nb = math.max(n + 1, math.floor((RAIL_W + 2) * perUnit * eff + 0.5))
        core, bed = n / (perUnit * eff), nb / (perUnit * eff)
    end)
    self.railCore, self.railBed = core, bed
end

function Instance:placeRail(t)
    local g = t.geo
    if not g then return end
    local w = g.core and (self.railCore or RAIL_W) or (self.railBed or RAIL_W + 2)
    local half = w / 2
    t:ClearAllPoints()
    if g.y1 == g.y2 then
        t:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", math.min(g.x1, g.x2) - half, -(g.y1 - half))
        t:SetSize(math.abs(g.x2 - g.x1) + w, w)
    else
        t:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", g.x1 - half, -(math.min(g.y1, g.y2) - half))
        t:SetSize(w, math.abs(g.y2 - g.y1) + w)
    end
end

function Instance:RefitRails(force)
    local core, bed = self.railCore, self.railBed
    self:railWidths()
    if not force and core == self.railCore and bed == self.railBed then return end -- (nothing to move)
    for _, t in ipairs(self.rails) do
        if t:IsShown() then self:placeRail(t) end
    end
end

-- `now`: the zoom has come to rest (the main window's glide): everything fitted at once
function Instance:SetZoom(z, now)
    self.nodeZoom = z
    if now then
        self.zoomRest, self.deferEdges = nil, false
        self:RefitNodes()
        self:RefitRails()
        return
    end
    self.deferEdges = true
    self:RefitNodes()
    self:RefitRails()
    local token = {}
    self.zoomRest = token
    if C_Timer and C_Timer.After then
        C_Timer.After(0.15, function()
            if self.zoomRest ~= token then return end
            self.deferEdges = false
            self:RefitNodes()
        end)
    else
        self.deferEdges = false
        self:RefitNodes()
    end
end

local function onNodeClick(self, button)
    local view = self.view
    if self.dragged then
        self.dragged = false
        return
    end
    if button == "RightButton" then
        ns.QuestMenu(self, self.quest)
        return
    end
    if view.onClick then view.onClick(self.quest, button, view) end
end

function Instance:getNodeButton(i)
    local b = self.nodeButtons[i]
    if b then return b end
    local canvas = self.canvas
    b = CreateFrame("Button", nil, canvas)
    b.view = self
    b:SetFrameLevel(canvas:GetFrameLevel() + 3) -- (room under it for the plate and the halo)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local hl = b:GetHighlightTexture()
    if hl then hl:ClearAllPoints() hl:SetPoint("TOPLEFT", 4, -4) hl:SetPoint("BOTTOMRIGHT", -4, 4) hl:SetAlpha(0.35) end
    b:SetSize(NODE_W, NODE_H)
    b.glowFrame = CreateFrame("Frame", nil, b)
    b.glowFrame:SetAllPoints()
    b.glowFrame:SetFrameLevel(math.max(0, b:GetFrameLevel() - 2))
    -- (1.5.20) the card's plate (its edge, dark middle, shine and strip) on a frame of its own, just under the card's
    -- text, that cancels the zoom (setPlateScale): its edge is the same whole number of screen pixels on every side
    -- at every zoom, also while the zoom glides, and is never rebuilt. (On the zoomed card the edge's sides were
    -- rounded to pixels each on their own, so each side grew and shrank by a pixel at a time while zooming.)
    b.plate = CreateFrame("Frame", nil, b)
    b.plate:SetAllPoints()
    b.plate:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
    b.glow = T.Halo(b.glowFrame, 7, "BACKGROUND", 0)
    b.pulse = b.glowFrame:CreateAnimationGroup()
    local fade = b.pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.3)
    fade:SetDuration(0.9)
    fade:SetSmoothing("IN_OUT")
    b.pulse:SetLooping("BOUNCE")
    -- the card: the plate of the window's buttons (the game's rounded tooltip edge, a dark middle and a thin light
    -- along its top), its edge in the state's colour. fitNodeText keeps the edge one size on screen at any zoom.
    b.bg = b.plate:CreateTexture(nil, "BACKGROUND", nil, 0)
    b.bg:SetColorTexture(0, 0, 0, 1)
    b.shine = b.plate:CreateTexture(nil, "BORDER", nil, 2)
    b.shine:SetColorTexture(1, 0.92, 0.70, 1)
    b.shine:SetAlpha(0.14)
    b.edgeColor = { 0.66, 0.53, 0.32, 1 }
    -- (1.5.23) the edge, in the window's button style: a dark outer line, the state's colour, a lit inner line. Plain
    -- lines on the plate (which cancels the zoom), each a whole number of screen pixels and snapped to the pixel grid,
    -- so every side stays exactly as thick as the others at every zoom (1.5.21; the game's tooltip edge texture is
    -- resampled at every zoom step and shimmers)
    local RINGS = { { px = 1, kind = "dark" }, { px = 2, kind = "edge" }, { px = 1, kind = "lit" } }
    b.rings = {}
    for k, ring in ipairs(RINGS) do
        local lines = {}
        for side = 1, 4 do
            local t = b.plate:CreateTexture(nil, "ARTWORK", nil, 3 + k)
            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true) end
            if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
            lines[side] = t
        end
        b.rings[k] = { px = ring.px, kind = ring.kind, lines = lines }
    end
    local function paintRings()
        local c = b.edgeColor
        for _, ring in ipairs(b.rings) do
            local r, g, bl, a
            if ring.kind == "dark" then r, g, bl, a = 0, 0, 0, 0.85
            elseif ring.kind == "lit" then
                r, g, bl, a = math.min(1, c[1] * 1.35 + 0.08), math.min(1, c[2] * 1.35 + 0.08), math.min(1, c[3] * 1.35 + 0.08), 0.45
            else r, g, bl, a = c[1], c[2], c[3], c[4] or 1 end
            for _, t in ipairs(ring.lines) do t:SetColorTexture(r, g, bl, a) end
        end
    end
    function b.SetEdgeColor(_, r, g, bl, a)
        b.edgeColor = { r, g, bl, a or 1 }
        paintRings()
    end
    -- unit: one screen pixel, in the plate's units (see fitNodeText)
    function b.SetCardEdge(_, unit)
        local at = 0
        for _, ring in ipairs(b.rings) do
            local w, e = ring.px * unit, ring.lines
            for _, t in ipairs(e) do t:ClearAllPoints() end
            e[1]:SetPoint("TOPLEFT", at, -at) e[1]:SetPoint("TOPRIGHT", -at, -at) e[1]:SetHeight(w)
            e[2]:SetPoint("BOTTOMLEFT", at, at) e[2]:SetPoint("BOTTOMRIGHT", -at, at) e[2]:SetHeight(w)
            e[3]:SetPoint("TOPLEFT", at, -(at + w)) e[3]:SetPoint("BOTTOMLEFT", at, at + w) e[3]:SetWidth(w)
            e[4]:SetPoint("TOPRIGHT", -at, -(at + w)) e[4]:SetPoint("BOTTOMRIGHT", -at, at + w) e[4]:SetWidth(w)
            at = at + w
        end
        local inner = at
        for _, t in ipairs({ b.bg, b.shade }) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", unit, -unit)
            t:SetPoint("BOTTOMRIGHT", -unit, unit)
        end
        b.shine:ClearAllPoints()
        b.shine:SetPoint("TOPLEFT", inner, -inner)
        b.shine:SetPoint("TOPRIGHT", -inner, -inner)
        b.shine:SetHeight(unit)
        b.strip:ClearAllPoints()
        b.strip:SetPoint("TOPLEFT", inner, -inner)
        b.strip:SetPoint("BOTTOMLEFT", inner, inner)
        b.strip:SetWidth(3 * unit)
    end
    b.card = b
    -- a shadow under the card, down and to the right, so it lifts off the map
    b.drop = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    b.drop:SetPoint("TOPLEFT", 5, -7)
    b.drop:SetPoint("BOTTOMRIGHT", 7, -9)
    b.drop:SetColorTexture(0, 0, 0, 0.55)
    b.drop:Hide() -- (1.4.12) its hard-edged block showed beside the card
    b.cardState = nil
    -- the card's colour: darker at the bottom, as the game's own buttons and frames are lit from above
    b.shade = b.plate:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.shade:SetAllPoints()
    -- the state's colour strip along the left edge, and its quest icon
    b.strip = b.plate:CreateTexture(nil, "ARTWORK", nil, 1)
    b.strip:SetWidth(3)
    -- (1.5.13) the title and (1.5.23) its icon on a frame of their own, which cancels the zoom (see placeTitle)
    b.titleFrame = CreateFrame("Frame", nil, b)
    b.titleFrame:SetSize(1, 1)
    b.statusIcon = b.titleFrame:CreateTexture(nil, "OVERLAY")
    b.statusIcon:SetSize(16, 16)
    b.statusIcon:SetPoint("LEFT", b.titleFrame, "LEFT", 0, 0)
    b.text = T.Text(b.titleFrame, "quest")
    b.text:SetPoint("LEFT", b.titleFrame, "LEFT", 22, 0)
    if b.text.SetJustifyV then b.text:SetJustifyV("MIDDLE") end
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(true)
    b.sub = T.Text(b, "small")
    b.sub:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -2)
    b.sub:SetPoint("TOPRIGHT", b.text, "BOTTOMRIGHT", 0, -2)
    b.sub:SetJustifyH("LEFT")
    b.sub:SetWordWrap(false)
    b.veil = b:CreateTexture(nil, "BACKGROUND", nil, 3)
    b.veil:SetPoint("TOPLEFT", b.text, "TOPLEFT", -6, 2)
    b.veil:SetPoint("BOTTOMRIGHT", b.sub, "BOTTOMRIGHT", 6, -2)
    b.veil:SetColorTexture(0, 0, 0, 0)
    b.xp = T.Text(b, "data", "muted")
    b.xp:SetPoint("BOTTOMRIGHT", -NODE_PAD_X, NODE_PAD_BOTTOM)
    b.xp:SetJustifyH("RIGHT")
    b.money = T.Text(b, "data", "muted")
    b.money:SetPoint("BOTTOMLEFT", NODE_PAD_X, NODE_PAD_BOTTOM)
    b.money:SetJustifyH("LEFT")
    b.icons = {}
    for k = 1, NODE_ICONS do
        local icon = CreateFrame("Button", nil, b)
        icon:SetSize(NODE_ICON, NODE_ICON)
        icon.tex = icon:CreateTexture(nil, "ARTWORK")
        icon.tex:SetAllPoints()
        icon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        icon:SetScript("OnEnter", function(self2)
            GameTooltip:SetOwner(self2, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self2.itemID)
            GameTooltip:Show()
        end)
        icon:SetScript("OnLeave", GameTooltip_Hide)
        icon:SetScript("OnClick", function(self2, btn2) onNodeClick(self2:GetParent(), btn2) end)
        icon:RegisterForDrag("LeftButton")
        icon:SetScript("OnMouseDown", function(self2) self2:GetParent().dragged = false end)
        icon:SetScript("OnDragStart", function(self2) self2:GetParent():GetScript("OnDragStart")(self2:GetParent()) end)
        icon:SetScript("OnDragStop", function() if b.view.onDragStop then b.view.onDragStop(b.view) end end)
        icon:Hide()
        b.icons[k] = icon
    end
    b.badge = b:CreateTexture(nil, "OVERLAY")
    b.badge:SetSize(16, 16)
    b.badge:SetPoint("TOPLEFT", -6, 6)
    b.badge:Hide()
    b.ready = b:CreateTexture(nil, "OVERLAY")
    b.ready:SetSize(18, 18)
    b.ready:SetPoint("TOPRIGHT", 6, 6)
    b.ready:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    b.ready:Hide()
    b:SetScript("OnEnter", showNodeTooltip)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", onNodeClick)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnMouseDown", function(self2) self2.dragged = false end)
    b:SetScript("OnDragStart", function(self2)
        self2.dragged = true
        GameTooltip:Hide()
        if self.onDragStart then self.onDragStart(self) end
    end)
    b:SetScript("OnDragStop", function() if self.onDragStop then self.onDragStop(self) end end)
    self.nodeButtons[i] = b
    return b
end

local function pooled(instance, pool, i, layer, file)
    local t = pool[i]
    if t then return t end
    t = instance.canvas:CreateTexture(nil, layer)
    if file then t:SetTexture(file) end
    pool[i] = t
    return t
end

function Instance:Render(quests, filterFn, selected)
    local layout = ns.BuildLayout(quests, filterFn)
    local canvas = self.canvas

    canvas:SetSize(
        math.max(1, PAD * 2 + layout.rows * NODE_W + (layout.rows - 1) * GAP_X),
        math.max(1, PAD * 2 + layout.cols * NODE_H + (layout.cols - 1) * GAP_Y))
    local across = {}
    for _, n in pairs(layout.nodes) do
        across[n.col] = across[n.col] or {}
        table.insert(across[n.col], n.row)
    end
    local function posOf(n)
        return PAD + n.row * (NODE_W + GAP_X), PAD + n.col * (NODE_H + GAP_Y)
    end

    local chainSet
    if selected and layout.nodes[selected.id] then
        local kids, parents = {}, {}
        for _, e in ipairs(layout.edges) do
            kids[e.from] = kids[e.from] or {}
            table.insert(kids[e.from], e.to)
            parents[e.to] = parents[e.to] or {}
            table.insert(parents[e.to], e.from)
        end
        chainSet = { [selected.id] = true }
        local function walk(adjacent, id)
            for _, n in ipairs(adjacent[id] or {}) do
                if not chainSet[n] then
                    chainSet[n] = true
                    walk(adjacent, n)
                end
            end
        end
        walk(parents, selected.id)
        walk(kids, selected.id)
        -- in the chain view (opts.wholeChainLit(), if given) the whole chain is lit, branches included, not only
        -- the path through it; a function, since what it returns can change between one Render and the next
        local whole = self.wholeChainLit and self.wholeChainLit()
        if whole and whole[selected.id] then
            for id in pairs(whole) do
                if layout.nodes[id] then chainSet[id] = true end
            end
        end
    end

    local byId, i, nodePos = {}, 0, self.nodePos
    for k in pairs(nodePos) do nodePos[k] = nil end
    for id, n in pairs(layout.nodes) do
        local nx, ny = posOf(n)
        nodePos[id] = { x = nx, y = ny }
        i = i + 1
        local b = self:getNodeButton(i)
        local status, reasons = ns.QuestStatus(n.quest)
        b.quest, b.status, b.reasons = n.quest, status, reasons
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", canvas, "TOPLEFT", nx, -ny)
        local picked = ns.Detail_Current() and ns.Detail_Current().id == n.quest.id
        if b.picked ~= (picked and true or false) then
            b.picked = picked and true or false
            b.edgeWidth = nil
        end
        local ready = status == "active" and ns.IsReadyToTurnIn(n.quest.id)
        local lookKey = ready and "ready" or LOOKS[status] and status or "available"
        local state = lookKey .. (picked and ":picked" or "")
        if b.cardState ~= state then
            local look = LOOKS[lookKey]
            local e = picked and PICKED_EDGE or look.edge
            -- (1.4.12) the picked card's edge in gold; the others' in their state's colour, a little quieter
            b:SetEdgeColor(e[1], e[2], e[3], picked and 1 or 0.8)
            b.shine:SetAlpha(picked and 0.3 or 0.14)
            T.Gradient(b.shade, "VERTICAL", { look.bottom[1], look.bottom[2], look.bottom[3], 0.96 },
                { look.top[1], look.top[2], look.top[3], 0.96 })
            b.strip:SetColorTexture(look.strip[1], look.strip[2], look.strip[3], 0.9)
            ns.SetTreeIcon(b.statusIcon, look.icon)
            b.cardState = state
        end
        b.look = LOOKS[lookKey]
        -- a soft glow only where it helps: the selected quest (gold) and the quest in progress (amber, pulsing)
        local halo, haloAlpha
        -- (1.4.12) no glow round the picked card (its bands showed hard corners): its thick gold edge says it
        -- (and none round the quest in progress either: its amber icon and strip say it)
        b.glowFrame:SetShown(halo ~= nil)
        if halo then T.HaloColor(b.glow, T.rgba(halo, haloAlpha)) end
        if status == "active" and not picked then
            if not b.pulse:IsPlaying() then b.pulse:Play() end
        else
            b.pulse:Stop()
            b.glowFrame:SetAlpha(1)
        end
        local elite = ns.IsEliteQuest(n.quest.id)
        b.elite = elite
        if elite then
            b.badge:SetTexture("Interface\\Icons\\INV_Misc_Head_Dragon_01")
            b.badge:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            b.badge:SetVertexColor(1, 1, 1)
            b.badgeWanted = true
        elseif n.quest.dungeon then
            T.SetArt(b.badge, { "Dungeon" }, "Interface\\LFGFrame\\LFGIcon-Dungeon")
            b.badge:SetVertexColor(1, 1, 1)
            b.badgeWanted = true
        else
            b.badgeWanted = false
        end
        b.readyToTurnIn = ready
        b.ready:Hide() -- the quest icon says it now (a gold ?)
        b.fullTitle = ns.QuestTitle(n.quest.id, n.quest.name) or ""
        b.titleShown = nil -- (set by fitNodeText, below)
        local sub, subColor = nodeSubtitle(n.quest, status, b.readyToTurnIn)
        b.sub:SetText(sub)
        b.sub:SetTextColor(subColor[1], subColor[2], subColor[3])
        local xp = ns.QuestXP(n.quest.id)
        b.xp:SetText(xp > 0 and ("%s %s"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or xp, ns.L["XP"]) or "")
        local reward = ns.REWARDS and ns.REWARDS[n.quest.id]
        b.money:SetText(reward and reward.money and ns.CoinString(reward.money) or "")
        local x = NODE_PAD_X + (reward and reward.money and b.money:GetStringWidth() + 4 or 0)
        local limit = NODE_W - NODE_PAD_X - (xp > 0 and b.xp:GetStringWidth() + 4 or 0)
        local ids = reward and ns.RewardItemIds(reward) or {}
        for k, icon in ipairs(b.icons) do
            local itemId = ids[k]
            icon.wanted = itemId and x + NODE_ICON <= limit
            if icon.wanted then
                icon:ClearAllPoints()
                icon:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", x, NODE_PAD_BOTTOM - 2)
                icon.itemID = itemId
                icon.tex:SetTexture(itemIcon(itemId))
                x = x + NODE_ICON + 2
            end
        end
        self:fitNodeText(b)
        if ns.QuestSetAside(n.quest.id) then
            b.text:SetTextColor(T.rgba("muted"))
        elseif n.quest.repeatable and status ~= "done" and status ~= "locked" and status ~= "missed" then
            b.text:SetTextColor(REPEATABLE_COLOR[1], REPEATABLE_COLOR[2], REPEATABLE_COLOR[3])
        else
            local c = b.look.title
            b.text:SetTextColor(c[1], c[2], c[3])
        end
        local alpha = 1
        if status ~= "done" and status ~= "active" then
            if ns.IsTooHigh(n.quest) then alpha = HIGH_LEVEL_ALPHA
            elseif ns.IsLowLevel(n.quest) then alpha = LOW_LEVEL_ALPHA end
        end
        if ns.QuestSetAside(n.quest.id) then alpha = alpha * IGNORED_ALPHA end
        if chainSet and not chainSet[id] then alpha = alpha * OFF_CHAIN_ALPHA end
        b:SetAlpha(alpha)
        b:Show()
        byId[id] = b
    end

    local rails, gems, arrows = self.rails, self.gems, self.arrows
    local railCount, gemCount, arrowCount = 0, 0, 0
    local railColor, railAlpha = RAIL_PLAIN, 1
    -- (1.4.12) the links drawn with some depth: a dark bed under each line, the line itself lit on one side and
    -- shaded on the other (a rounded bar), small diamonds where it bends, and a crisp arrowhead whose tip just
    -- touches the card it leads to
    local function tex(pool, n, layer, sub)
        local t = pool[n]
        if not t then
            t = canvas:CreateTexture(nil, layer, nil, sub)
            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true) end -- (1.5.21) whole pixels, every side alike
            if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
            pool[n] = t
        end
        t:SetDrawLayer(layer, sub)
        t:ClearAllPoints()
        if t.SetRotation then pcall(t.SetRotation, t, 0) end
        t:Show()
        return t
    end
    local function lit(k) return { math.min(1, railColor[1] * k), math.min(1, railColor[2] * k), math.min(1, railColor[3] * k), 1 } end
    self:railWidths()
    local function rail(x1, y1, x2, y2)
        if x1 == x2 and y1 == y2 then return end
        for pass = 1, 2 do
            railCount = railCount + 1
            local core = pass == 2
            local t = tex(rails, railCount, "BORDER", core and 2 or 1)
            t.isCore = core
            t.geo = { x1 = x1, y1 = y1, x2 = x2, y2 = y2, core = core }
            self:placeRail(t)
            if core then
                if y1 == y2 then T.Gradient(t, "VERTICAL", lit(0.62), lit(1.2))
                else T.Gradient(t, "HORIZONTAL", lit(1.2), lit(0.62)) end
            end
            if not core then t:SetColorTexture(0, 0, 0, 0.6) end
            t:SetAlpha(railAlpha)
        end
    end
    local function gem(x, y)
        for pass = 1, 2 do
            gemCount = gemCount + 1
            local core = pass == 2
            local t = tex(gems, gemCount, "ARTWORK", core and 2 or 1)
            local size = core and 5 or 8
            t:SetSize(size, size)
            t:SetPoint("CENTER", canvas, "TOPLEFT", x, -y)
            if t.SetRotation then pcall(t.SetRotation, t, math.pi / 4) end
            if core then
                local c = lit(1.25)
                t:SetColorTexture(c[1], c[2], c[3], 1)
            else
                t:SetColorTexture(0, 0, 0, 0.7)
            end
            t:SetAlpha(railAlpha)
        end
    end
    -- where a link enters a card: a small arrowhead (two lit bars in a "v" with their shadow) whose tip just
    -- touches the card's top edge
    local function arrow(x, y)
        local q = math.pi / 4
        local ARMS = { { -3, 3, -q }, { 3, 3, q } }
        for pass = 1, 2 do
            local core = pass == 2
            for _, a in ipairs(ARMS) do
                arrowCount = arrowCount + 1
                local t = tex(arrows, arrowCount, "ARTWORK", core and 4 or 3)
                t:SetSize(core and 10 or 12, core and 3 or 5)
                t:SetPoint("CENTER", canvas, "TOPLEFT", x + a[1], -(y - a[2] - 1))
                if t.SetRotation then pcall(t.SetRotation, t, a[3]) end
                if core then
                    local c = lit(1.2)
                    t:SetColorTexture(c[1], c[2], c[3], 1)
                else
                    t:SetColorTexture(0, 0, 0, 0.65)
                end
                t:SetAlpha(railAlpha)
            end
        end
    end
    local function lane(k) return ((k % 5) - 2) * 5 end
    local function depthY(depth) return PAD + depth * (NODE_H + GAP_Y) end
    local function corridorX(depth, x)
        local places = across[depth]
        if not places then return x end
        local best
        for _, place in ipairs(places) do
            local left = PAD + place * (NODE_W + GAP_X)
            for _, cx in ipairs({ left - GAP_X / 2, left + NODE_W + GAP_X / 2 }) do
                if not best or math.abs(cx - x) < math.abs(best - x) then best = cx end
            end
        end
        return best
    end
    -- (1.4.12) the links from one row to the next share one bar per group of quests they join (one "comb": a line
    -- down from each parent, one bar, a line down to each child) instead of a bar per parent at staggered heights,
    -- which drew a bundle of parallel lines where many quests lead to many. Groups side by side get their own height.
    local busOffset = {}
    do
        local parentOf, comps = {}, {}
        local function find(k) while parentOf[k] ~= k do parentOf[k] = parentOf[parentOf[k]]; k = parentOf[k] end return k end
        local function key(id) return id end
        for _, e in ipairs(layout.edges) do
            local na, nb = layout.nodes[e.from], layout.nodes[e.to]
            if na and nb and nb.col == na.col + 1 then
                for _, id in ipairs({ e.from, e.to }) do if not parentOf[key(id)] then parentOf[key(id)] = key(id) end end
                local ra, rb = find(e.from), find(e.to)
                if ra ~= rb then parentOf[ra] = rb end
            end
        end
        for _, e in ipairs(layout.edges) do
            local na, nb = layout.nodes[e.from], layout.nodes[e.to]
            if na and nb and nb.col == na.col + 1 then
                local r = find(e.from)
                local c = comps[r]
                if not c then
                    c = { col = na.col, left = math.huge, right = -math.huge, edges = {} }
                    comps[r] = c
                end
                c.left = math.min(c.left, na.row, nb.row)
                c.right = math.max(c.right, na.row, nb.row)
                c.edges[#c.edges + 1] = e
            end
        end
        -- per row gap: groups whose spans overlap get different heights; the others share the middle
        local byCol = {}
        for _, c in pairs(comps) do
            byCol[c.col] = byCol[c.col] or {}
            table.insert(byCol[c.col], c)
        end
        for _, list in pairs(byCol) do
            table.sort(list, function(x, y) return x.left < y.left end)
            local levels = {} -- the rightmost end taken on each height
            for _, c in ipairs(list) do
                local lv = 1
                while levels[lv] and levels[lv] >= c.left - 0.01 do lv = lv + 1 end
                levels[lv] = c.right
                c.level = lv
            end
            local n = #levels
            for _, c in ipairs(list) do
                local off = (c.level - (n + 1) / 2) * 7
                off = math.max(-(GAP_Y / 2 - 10), math.min(GAP_Y / 2 - 10, off))
                for _, e in ipairs(c.edges) do busOffset[e] = off end
            end
        end
    end
    local function drawEdge(e)
        local a, b = layout.nodes[e.from], layout.nodes[e.to]
        local ax, ay = posOf(a)
        local bx, by = posOf(b)
        local xA, yA = ax + NODE_W / 2, ay + NODE_H
        local xB, yB = bx + NODE_W / 2, by
        if b.col <= a.col then
            rail(xA, yA, xB, yA)
            rail(xB, yA, xB, yB)
        else
            local yGap = yA + GAP_Y / 2 + (busOffset[e] or lane(a.row))
            if b.col == a.col + 1 then
                rail(xA, yA, xA, yGap)
                rail(xA, yGap, xB, yGap)
                rail(xB, yGap, xB, yB)
                if xA ~= xB then
                    gem(xA, yGap)
                    gem(xB, yGap)
                end
            else
                local x, y = xA, yGap
                rail(xA, yA, xA, yGap)
                for depth = a.col + 1, b.col - 1 do
                    local cx = corridorX(depth, x) + lane(a.row + a.col) / 2
                    if cx ~= x then
                        rail(x, y, cx, y)
                        gem(x, y)
                        gem(cx, y)
                        x = cx
                    end
                    local below = depthY(depth) + NODE_H + GAP_Y / 2 + lane(a.row)
                    rail(x, y, x, below)
                    y = below
                end
                if x ~= xB then
                    rail(x, y, xB, y)
                    gem(x, y)
                    gem(xB, y)
                end
                rail(xB, y, xB, yB)
            end
        end
        arrow(xB, yB - 1)
    end

    for _, e in ipairs(layout.edges) do
        local inChain = chainSet and chainSet[e.from] and chainSet[e.to]
        if not inChain and byId[e.from].status ~= "done" then
            railColor, railAlpha = RAIL_PLAIN, chainSet and OFF_CHAIN_LINE_ALPHA or 0.9
            drawEdge(e)
        end
    end
    for _, e in ipairs(layout.edges) do
        local inChain = chainSet and chainSet[e.from] and chainSet[e.to]
        if inChain or byId[e.from].status == "done" then
            railColor, railAlpha = RAIL_LIT, (chainSet and not inChain) and OFF_CHAIN_LINE_ALPHA or 1
            drawEdge(e)
        end
    end
    for k = i + 1, #self.nodeButtons do self.nodeButtons[k]:Hide() end
    for k = railCount + 1, #rails do rails[k]:Hide() end
    for k = gemCount + 1, #gems do gems[k]:Hide() end
    for k = arrowCount + 1, #arrows do arrows[k]:Hide() end
    return layout
end

-- parent: the frame the canvas is created on (a ScrollFrame's scroll child, or any plain frame for a non-scrolling
-- pinned window). opts: see the file comment.
function ns.NewTreeView(parent, opts)
    opts = opts or {}
    local self = setmetatable({
        nodeButtons = {}, rails = {}, gems = {}, arrows = {}, nodePos = {},
        nodeZoom = 1, onClick = opts.onClick, onDragStart = opts.onDragStart, onDragStop = opts.onDragStop,
        wholeChainLit = opts.wholeChainLit,
    }, Instance)
    self.canvas = CreateFrame("Frame", nil, parent)
    return self
end
