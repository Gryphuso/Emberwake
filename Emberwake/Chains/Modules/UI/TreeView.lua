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

-- (1.5.25) THE CARD'S FACE. Everything one sees of a card (its edge, its colours, its icon and its text) is on
-- b.face, a frame over the card that cancels the canvas' zoom: drawn at one size in SCREEN PIXELS at every zoom. The
-- zoom moves and stretches the card, and the face with it, but nothing on it is ever drawn again at a new size:
--   * the edge is lines of whole pixels (snapped to the pixel grid), the same on every side at every zoom;
--   * the text has one size (TITLE_PX) and lines broken once, by us, so no letter or word ever moves;
--   * zoomed out the card shows its icon and title (level with its middle); as the card gets smaller than it is at
--     REF_W_PX the icon and the title shrink along with it, a whole pixel of font size at a time (their lines kept,
--     their box shrinking with them, so no word ever changes line). Zoomed in they keep TITLE_PX;
--   * zoomed in further, the full card (title, its line, XP and rewards) fades in over it, as the card grows.
-- While the zoom glides, the faces get a new scale and alphas, and a new font size only when the size in whole
-- pixels changes: no edge, no line breaks.
-- (What came before, 1.5.3 to 1.5.24: the card and its text were scaled with the zoom, and the game redrew them at a
-- new size on every frame: edges a pixel thicker or thinner from side to side, letters shifting.)
local TITLE_PX, SUB_PX, DATA_PX = 13, 11, 11 -- (screen pixels)
local ICON_C_PX, ICON_F_PX, REWARD_PX = 16, 18, 14
local INSET_PX = 12 -- the content's left margin (past the edge and the strip)
local COMPACT_W_PX = 84 -- the zoomed-out title's box: its lines are broken for it, once
local FULL_W_PX = 190 -- the full card's title box
local FULL_FROM_PX, FULL_TO_PX = 250, 290 -- the card's width on screen over which the full card fades in
local LINE_SLACK = 10 -- a line may grow this much on screen before its box would cut it
local LINE_PX = TITLE_PX + 3
local REF_W_PX = 126 -- the card's width on screen from which the zoomed-out title has its full TITLE_PX
local MIN_TITLE_PX = 5

local function clamp01(v) if v < 0 then return 0 elseif v > 1 then return 1 end return v end
local function pxPerUnit(frame) -- screen pixels per unit of `frame`
    local ok, v = pcall(function()
        local _, physH = GetPhysicalScreenSize()
        local eff = frame:GetEffectiveScale()
        if not physH or physH <= 0 or not eff or eff <= 0 then return nil end
        return (physH / 768) * eff
    end)
    return ok and v or 1
end

-- `title` broken into lines (with "\n") of at most `boxW - LINE_SLACK` at font size `size`, at most `maxLines` (the
-- last one ending in "..." if the title is longer). Kept: the lines of a title never change.
local brokenLines, measurer = {}, nil
local function breakTitle(title, size, boxW, maxLines)
    if not title or title == "" then return title or "" end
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
    if #lines > maxLines then
        local last = table.concat(lines, " ", maxLines)
        while #last > 1 and width(last .. "...") > limit do last = last:sub(1, -2) end
        for k = #lines, maxLines + 1, -1 do lines[k] = nil end
        lines[maxLines] = last:gsub("%s+$", "") .. "..."
    end
    done = table.concat(lines, "\n")
    if measured then brokenLines[key] = done end
    return done
end

-- screen pixels per unit of the faces (the canvas' parent: no zoom in it)
function Instance:faceUnit()
    return pxPerUnit(self.canvas:GetParent() or self.canvas)
end

-- Lays the face out for `u` (screen pixels per face unit): fonts, sizes and places, all in whole pixels. Only when
-- `u` changes (the UI scale, the window's scale), not with the zoom.
-- The zoomed-out title's size for the zoom: TITLE_PX, smaller as the card gets smaller than REF_W_PX on screen
local function compactPx(wpx)
    return math.max(MIN_TITLE_PX, math.min(TITLE_PX, math.floor(TITLE_PX * wpx / REF_W_PX + 0.5)))
end
-- the zoomed-out icon and title for title size `tpx` (all of it in the same proportion, whole pixels)
local function layoutCompact(b, u, tpx)
    local key = u .. ":" .. tpx
    if b.compactKey == key then return end
    b.compactKey = key
    local k = tpx / TITLE_PX
    local function px(n) return math.max(1, math.floor(n * k + 0.5)) / u end
    b.iconC:SetSize(px(ICON_C_PX), px(ICON_C_PX))
    b.iconC:ClearAllPoints()
    b.iconC:SetPoint("LEFT", b.face, "LEFT", px(INSET_PX), 0)
    b.text:SetFont(T.fonts.quest[1], tpx / u, "")
    -- (its box a good deal wider than its lines: the lines were measured at TITLE_PX, and a smaller font isn't
    -- exactly in proportion; the game must never break a line itself)
    b.text:SetWidth(px(COMPACT_W_PX * 1.25 + LINE_SLACK))
    b.text:ClearAllPoints()
    b.text:SetPoint("LEFT", b.face, "LEFT", px(INSET_PX + ICON_C_PX + 6), 0)
end

function Instance:layoutFace(b, u)
    if b.faceU == u then return end
    b.faceU = u
    b.compactKey = nil
    local function px(n) return n / u end
    b:SetCardEdge(px(1))
    local font = T.fonts.quest[1]
    -- zoomed in: the full card
    b.iconF:SetSize(px(ICON_F_PX), px(ICON_F_PX))
    b.iconF:ClearAllPoints()
    b.iconF:SetPoint("TOPLEFT", b.face, "TOPLEFT", px(INSET_PX), -px(10))
    b.titleF:SetFont(font, px(TITLE_PX), "")
    b.titleF:SetWidth(px(FULL_W_PX + LINE_SLACK))
    b.titleF:ClearAllPoints()
    b.titleF:SetPoint("TOPLEFT", b.face, "TOPLEFT", px(INSET_PX + ICON_F_PX + 6), -px(11))
    b.sub:SetFont(font, px(SUB_PX), "")
    b.sub:SetWidth(px(FULL_W_PX + LINE_SLACK))
    b.sub:ClearAllPoints()
    b.sub:SetPoint("TOPLEFT", b.titleF, "BOTTOMLEFT", 0, -px(3))
    local dataFont = (T.fonts.data and T.fonts.data[1]) or font
    b.xp:SetFont(dataFont, px(DATA_PX), "")
    b.xp:ClearAllPoints()
    b.xp:SetPoint("BOTTOMRIGHT", b.face, "BOTTOMRIGHT", -px(10), px(9))
    b.money:SetFont(dataFont, px(DATA_PX), "")
    b.money:ClearAllPoints()
    b.money:SetPoint("BOTTOMLEFT", b.face, "BOTTOMLEFT", px(INSET_PX), px(9))
    b.hover:ClearAllPoints()
    b.hover:SetPoint("TOPLEFT", px(3), -px(3))
    b.hover:SetPoint("BOTTOMRIGHT", -px(3), px(3))
    b.rewardsU = nil
end

-- The face for the zoom in effect: its scale, and which layout shows how much. Cheap: on every frame of a zoom.
function Instance:fitFace(b, cs, u)
    if b.faceScale ~= cs then
        b.faceScale = cs
        b.face:SetScale(1 / cs)
    end
    local wpx, hpx = NODE_W * cs * u, NODE_H * cs * u
    local full = clamp01((wpx - FULL_FROM_PX) / (FULL_TO_PX - FULL_FROM_PX))
    local tpx = compactPx(wpx)
    layoutCompact(b, u, tpx)
    local k = tpx / TITLE_PX
    -- (only on the very smallest cards, where even the smallest title is too tall for it: faded out)
    local fitText = clamp01((hpx - 4 - (b.compactLines or 1) * LINE_PX * k) / 4 + 1)
    local fitIcon = clamp01((hpx - ICON_C_PX * k - 2) / 4 + 1)
    local aText, aIcon = (1 - full) * fitText, (1 - full) * fitIcon
    if b.aText ~= aText then b.aText = aText b.text:SetAlpha(aText) b.text:SetShown(aText > 0.01) end
    if b.aIcon ~= aIcon then b.aIcon = aIcon b.iconC:SetAlpha(aIcon) b.iconC:SetShown(aIcon > 0.01) end
    if b.aFull ~= full then b.aFull = full b.fullGroup:SetAlpha(full) b.fullGroup:SetShown(full > 0.01) end
end

-- The node's text and layouts (on Render), and the face for the zoom now.
function Instance:fitNodeText(b)
    local u = self:faceUnit()
    self:layoutFace(b, u)
    local compact = breakTitle(b.fullTitle, TITLE_PX, COMPACT_W_PX + LINE_SLACK, 3)
    if b.titleShown ~= compact then
        b.titleShown = compact
        b.text:SetText(compact)
        local lines = 1
        for _ in compact:gmatch("\n") do lines = lines + 1 end
        b.compactLines = lines
    end
    local fullTitle = breakTitle(b.fullTitle, TITLE_PX, FULL_W_PX + LINE_SLACK, 2)
    if b.fullShown ~= fullTitle then
        b.fullShown = fullTitle
        b.titleF:SetText(fullTitle)
    end
    self:fitFace(b, math.max(0.05, self.canvas:GetScale() or 1), u)
end

-- While the main window's zoom glides (every frame) and when it stops: the faces follow (a scale and alphas), the
-- links keep their width in whole pixels. Nothing is redrawn at a new size.
function Instance:GlideText(z)
    self.nodeZoom = z
    local cs, u = math.max(0.05, self.canvas:GetScale() or 1), self:faceUnit()
    for _, b in ipairs(self.nodeButtons) do
        if b:IsShown() then
            if b.faceU ~= u then self:fitNodeText(b) else self:fitFace(b, cs, u) end
        end
    end
    self:RefitRails()
end

function Instance:RefitNodes()
    for _, b in ipairs(self.nodeButtons) do
        if b:IsShown() then self:fitNodeText(b) end
    end
end

-- (1.4.12) the links' widths: 3 canvas units (its dark bed 2 more), so they scale with the zoom like the cards and
-- arrowheads, rounded to whole screen pixels at the zoom in effect so every link is exactly as thick as the others.
-- (1.5.25) worked out again on every frame of a zoom (RefitRails), and the lines snapped to the pixel grid
function Instance:railWidths()
    local core, bed = RAIL_W, RAIL_W + 2
    pcall(function()
        local _, physH = GetPhysicalScreenSize()
        local eff = self.canvas:GetEffectiveScale()
        if not physH or physH <= 0 or not eff or eff <= 0 then return end
        local perUnit = physH / 768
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

function Instance:RefitRails()
    local core, bed = self.railCore, self.railBed
    self:railWidths()
    if core == self.railCore and bed == self.railBed then return end -- (nothing to move)
    for _, t in ipairs(self.rails) do
        if t:IsShown() then self:placeRail(t) end
    end
end

-- The zoom in effect (`now`: it has come to rest). The same as a glide's frame: nothing waits for the rest.
function Instance:SetZoom(z, now)
    self:GlideText(z)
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
    b:SetSize(NODE_W, NODE_H)
    b.glowFrame = CreateFrame("Frame", nil, b)
    b.glowFrame:SetAllPoints()
    b.glowFrame:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
    b.glow = T.Halo(b.glowFrame, 7, "BACKGROUND", 0)
    b.pulse = b.glowFrame:CreateAnimationGroup()
    local fade = b.pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.3)
    fade:SetDuration(0.9)
    fade:SetSmoothing("IN_OUT")
    b.pulse:SetLooping("BOUNCE")
    -- (1.5.25) the card's face: all one sees of the card, drawn in screen pixels (see layoutFace / fitFace)
    b.face = CreateFrame("Frame", nil, b)
    b.face:SetAllPoints()
    local face = b.face
    -- the plate of the window's buttons: a dark middle lit from above, a light line along its top, the state's
    -- colour strip on the left and the edge (a dark outer line, the state's colour, a lit inner line)
    b.bg = face:CreateTexture(nil, "BACKGROUND", nil, 0)
    b.bg:SetColorTexture(0, 0, 0, 1)
    b.shade = face:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.shine = face:CreateTexture(nil, "BORDER", nil, 2)
    b.shine:SetColorTexture(1, 0.92, 0.70, 1)
    b.shine:SetAlpha(0.14)
    b.strip = face:CreateTexture(nil, "ARTWORK", nil, 1)
    b.hover = face:CreateTexture(nil, "ARTWORK", nil, 2)
    b.hover:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    b.hover:SetBlendMode("ADD")
    b.hover:SetAlpha(0.35)
    b.hover:Hide()
    local RINGS = { { px = 1, kind = "dark" }, { px = 2, kind = "edge" }, { px = 1, kind = "lit" } }
    b.rings = {}
    for k, ring in ipairs(RINGS) do
        local lines = {}
        for side = 1, 4 do
            local t = face:CreateTexture(nil, "ARTWORK", nil, 3 + k)
            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true) end
            if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
            lines[side] = t
        end
        b.rings[k] = { px = ring.px, kind = ring.kind, lines = lines }
    end
    for _, t in ipairs({ b.bg, b.shade, b.shine, b.strip }) do
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    end
    b.edgeColor = { 0.66, 0.53, 0.32, 1 }
    local function paintRings()
        local c = b.edgeColor
        for _, ring in ipairs(b.rings) do
            local r, g, bl, a
            if ring.kind == "dark" then
                r, g, bl, a = 0, 0, 0, 0.85
            elseif ring.kind == "lit" then
                r, g, bl, a = math.min(1, c[1] * 1.3 + 0.1), math.min(1, c[2] * 1.3 + 0.1), math.min(1, c[3] * 1.3 + 0.1), 0.5
            else
                r, g, bl, a = c[1], c[2], c[3], c[4] or 1
            end
            for _, t in ipairs(ring.lines) do t:SetColorTexture(r, g, bl, a) end
        end
    end
    function b.SetEdgeColor(_, r, g, bl, a)
        b.edgeColor = { r, g, bl, a or 1 }
        paintRings()
    end
    -- unit: one screen pixel, in the face's units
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
        for _, t in ipairs({ b.bg, b.shade }) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", unit, -unit)
            t:SetPoint("BOTTOMRIGHT", -unit, unit)
        end
        b.shine:ClearAllPoints()
        b.shine:SetPoint("TOPLEFT", at, -at)
        b.shine:SetPoint("TOPRIGHT", -at, -at)
        b.shine:SetHeight(unit)
        b.strip:ClearAllPoints()
        b.strip:SetPoint("TOPLEFT", at, -at)
        b.strip:SetPoint("BOTTOMLEFT", at, at)
        b.strip:SetWidth(3 * unit)
    end
    b.card = b
    b.cardState = nil
    -- zoomed out: the icon and the title
    b.iconC = face:CreateTexture(nil, "OVERLAY")
    b.statusIcon = b.iconC
    b.text = T.Text(face, "quest")
    b.text:SetJustifyH("LEFT")
    if b.text.SetJustifyV then b.text:SetJustifyV("MIDDLE") end
    b.text:SetWordWrap(true)
    if b.text.SetMaxLines then b.text:SetMaxLines(3) end
    -- zoomed in: the full card, its own frame (it holds the reward icons' buttons)
    b.fullGroup = CreateFrame("Frame", nil, face)
    b.fullGroup:SetAllPoints()
    local fg = b.fullGroup
    b.iconF = fg:CreateTexture(nil, "OVERLAY")
    b.titleF = T.Text(fg, "quest")
    b.titleF:SetJustifyH("LEFT")
    if b.titleF.SetJustifyV then b.titleF:SetJustifyV("TOP") end
    b.titleF:SetWordWrap(true)
    if b.titleF.SetMaxLines then b.titleF:SetMaxLines(2) end
    b.sub = T.Text(fg, "small")
    b.sub:SetJustifyH("LEFT")
    b.sub:SetWordWrap(false)
    b.xp = T.Text(fg, "data", "muted")
    b.xp:SetJustifyH("RIGHT")
    b.money = T.Text(fg, "data", "muted")
    b.money:SetJustifyH("LEFT")
    b.icons = {}
    for k = 1, NODE_ICONS do
        local icon = CreateFrame("Button", nil, b.fullGroup)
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
        icon:SetScript("OnClick", function(_, btn2) onNodeClick(b, btn2) end)
        icon:RegisterForDrag("LeftButton")
        icon:SetScript("OnMouseDown", function() b.dragged = false end)
        icon:SetScript("OnDragStart", function() b:GetScript("OnDragStart")(b) end)
        icon:SetScript("OnDragStop", function() if b.view.onDragStop then b.view.onDragStop(b.view) end end)
        icon:Hide()
        b.icons[k] = icon
    end
    b.badge = b.fullGroup:CreateTexture(nil, "OVERLAY")
    b.badge:SetSize(16, 16)
    b.badge:SetPoint("TOPLEFT", -6, 6)
    b.badge:Hide()
    b.ready = face:CreateTexture(nil, "OVERLAY")
    b.ready:SetSize(18, 18)
    b.ready:SetPoint("TOPRIGHT", 6, 6)
    b.ready:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    b.ready:Hide()
    b:SetScript("OnEnter", function(self2) b.hover:Show() showNodeTooltip(self2) end)
    b:SetScript("OnLeave", function() b.hover:Hide() GameTooltip_Hide() end)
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
            ns.SetTreeIcon(b.iconC, look.icon)
            ns.SetTreeIcon(b.iconF, look.icon)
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
        local sub, subColor = nodeSubtitle(n.quest, status, b.readyToTurnIn)
        b.sub:SetText(sub)
        b.sub:SetTextColor(subColor[1], subColor[2], subColor[3])
        local xp = ns.QuestXP(n.quest.id)
        b.xp:SetText(xp > 0 and ("%s %s"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or xp, ns.L["XP"]) or "")
        local reward = ns.REWARDS and ns.REWARDS[n.quest.id]
        b.money:SetText(reward and reward.money and ns.CoinString(reward.money) or "")
        self:fitNodeText(b) -- (the face laid out first: the reward icons go in its pixels)
        do
            local u = b.faceU or 1
            local function px(v) return v / u end
            -- in face units: from the money on, up to the XP, on the smallest full card (FULL_FROM_PX wide)
            local x = px(INSET_PX) + (reward and reward.money and b.money:GetStringWidth() + px(4) or 0)
            local limit = px(FULL_FROM_PX - 10) - (xp > 0 and b.xp:GetStringWidth() + px(4) or 0)
            local ids = reward and ns.RewardItemIds(reward) or {}
            for k, icon in ipairs(b.icons) do
                local itemId = ids[k]
                icon.wanted = itemId and x + px(REWARD_PX) <= limit
                if icon.wanted then
                    icon:SetSize(px(REWARD_PX), px(REWARD_PX))
                    icon:ClearAllPoints()
                    icon:SetPoint("BOTTOMLEFT", b.face, "BOTTOMLEFT", x, px(7))
                    icon.itemID = itemId
                    icon.tex:SetTexture(itemIcon(itemId))
                    x = x + px(REWARD_PX + 2)
                end
                icon:SetShown(icon.wanted and true or false)
            end
            b.badge:SetSize(px(16), px(16))
            b.badge:ClearAllPoints()
            b.badge:SetPoint("TOPRIGHT", b.face, "TOPRIGHT", -px(8), -px(8))
            b.badge:SetShown(b.badgeWanted == true)
        end
        local tr, tg, tb
        if ns.QuestSetAside(n.quest.id) then
            tr, tg, tb = T.rgba("muted")
        elseif n.quest.repeatable and status ~= "done" and status ~= "locked" and status ~= "missed" then
            tr, tg, tb = REPEATABLE_COLOR[1], REPEATABLE_COLOR[2], REPEATABLE_COLOR[3]
        else
            local c = b.look.title
            tr, tg, tb = c[1], c[2], c[3]
        end
        b.text:SetTextColor(tr, tg, tb)
        b.titleF:SetTextColor(tr, tg, tb)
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
            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true) end -- (1.5.25) whole pixels, every side alike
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
