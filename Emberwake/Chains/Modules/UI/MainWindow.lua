local ADDON, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)
local C_QuestLog = ns.QuestLog or C_QuestLog -- never the game's table directly (QuestLogCompat.lua)
local T = ns.Theme

local LIST_W = 250
-- the node size (kept in sync with TreeView.lua, which owns the rest of the node/connector layout constants):
-- scrollToQuest needs it to center a quest in the view.
local NODE_W, NODE_H = ns.TREE_NODE_W, ns.TREE_NODE_H

-- by status: done green, in the log gold (it pulses in the tree), available to take now amber, locked slate
local STATUS_COLORS = {
    done      = { T.rgba("ready") },
    active    = { T.rgba("gold") },
    available = { T.rgba("active") },
    locked    = { T.rgba("locked") },
    missed    = { T.rgba("danger") },
}
local STATUS_LABELS = {
    done = ns.L["Completed"], active = ns.L["In progress"], available = ns.L["Available"], locked = ns.L["Locked"],
    missed = ns.L["No longer available"],
}
ns.STATUS_COLORS, ns.STATUS_LABELS = STATUS_COLORS, STATUS_LABELS

local HEADER_H, ENTRY_H, ENTRY_INDENT = 40, 40, 8 -- (1.4.12) room round the framed section icon
local NAV_H = 26 -- the four views at the top of the side panel
local BAR_H = 58 -- the window's header: the game's title strip (TITLE_H) and a row of controls under it
local TITLE_H = 22
local MEDALLION = 62 -- the round portrait in the top-left corner (the game's window template)
ns.TOOLBAR_Y = 44 -- the toolbar's first row, under the title, its line of levels and progress, and the divider
local LIST_TOP = 68 -- the side panel's list starts under the header bar (the collapse button sits beside its filter)
-- The side panel collapses to a strip of icons (a tooltip gives each one's name)
local COLLAPSED_W, ICON_BTN_H, TOGGLE_H = 64, 38, 26 -- (1.4.12) room for the round icons
local function collapsed() return ns.char and ns.char.sideCollapsed and true or false end
local function sideW() return collapsed() and COLLAPSED_W or LIST_W end
-- The side list's scroll bar sits between the list and the main area; when the list fits, there is no bar and
-- the main area takes its room (SCROLL_W) instead of leaving a gap. Set by refreshList, which knows the list's
-- height.
local SCROLL_W = 22
local fullscreen = false -- the tree on the whole screen (ns.UI_SetTreeFullscreen)
local searchMode = false -- a table view is open (the quest log, the search...) instead of the tree
local sideScrolls = false
-- The window's left column holds one thing at a time: the zones and categories ("side"), or the details of the quest
-- picked ("details", QuestPanel.lua), or nothing ("none": a table view with no quest open, or the tree on the whole
-- screen). Whatever is right of it (the tree, a table) always has the rest of the window.
local function leftColumn()
    if ns.Detail_IsOpen and ns.Detail_IsOpen() then return "details" end
    if fullscreen or searchMode then return "none" end
    return "side"
end
ns.UI_LeftColumn = leftColumn
local function mainLeft()
    local col = leftColumn()
    if col == "none" then return 14 end
    if col == "details" then return LIST_W + 30 end
    return sideW() + 30 - (sideScrolls and 0 or SCROLL_W)
end
local function treeLeft() return mainLeft() - 4 end
local treeBarUpdate -- re-checks whether the tree needs its scroll bar (see createFrame)
-- wide enough by default for the side panel, the tree and the quest drawer side by side
local MIN_W, MIN_H, DEFAULT_W, DEFAULT_H = 700, 380, 1120, 620

local selectedId, expandedCat, listInitialized, viewRestored
-- (1.5) expandedCat: the set of open sections ({ [catId] = true }); several may be open at once. Kept per character
-- in ns.char.categories (ns.char.category, the one open section of older versions, is read once).
expandedCat = {}
function ns.UI_SaveOpenSections()
    local saved = {}
    for id in pairs(expandedCat) do saved[id] = true end
    ns.char.categories = saved
    ns.char.category = nil
end
local headerButtons, listButtons = {}, {}
local frame, canvas, emptyText
local mainTreeView -- ns.NewTreeView instance (TreeView.lua) that draws the tree onto `canvas`
-- The scroll child. The canvas inside it is scaled by the zoom, but the client limits the scroll to the
-- child's own size (it ignores the scale), so the holder is kept at the size the canvas has on screen.
local holder
-- A tree smaller than the view sits in its middle: the holder is at least as big as the view, with the canvas
-- centered in it (offX, offY: where the canvas starts, in the view's units). Bigger, it starts at the top-left.
local offX, offY = 0, 0
ns.treeGoHome = true -- the first tree drawn starts at its top
local function syncHolder()
    if not holder then return end
    local scale = canvas:GetScale() or 1
    local cw, ch = canvas:GetWidth() * scale, canvas:GetHeight() * scale
    local view = frame and frame.treeScroll
    local vw, vh = view and view:GetWidth() or 0, view and view:GetHeight() or 0
    -- (1.4.12) room around the tree, so a drag moves it freely in every direction (also a small tree, which used to
    -- sit still); "home" is where the view used to start. (1.5.3) a whole view on every side: with half, zooming at
    -- the cursor near the view's edge ran into the end of the scroll range and the tree slid away from the cursor
    local mx, my = math.floor(vw), math.floor(vh)
    local w = math.max(cw, vw) + 2 * mx
    local h = math.max(ch, vh) + 2 * my
    holder:SetSize(math.max(1, w), math.max(1, h))
    offX, offY = (w - cw) / 2, (h - ch) / 2
    ns.TREE_HOME_X, ns.TREE_HOME_Y = mx, my
    canvas:ClearAllPoints()
    canvas:SetPoint("TOPLEFT", holder, "TOPLEFT", offX / scale, -offY / scale)
    if ns.treeGoHome and view then
        ns.treeGoHome = nil
        view:SetHorizontalScroll(mx)
        view:SetVerticalScroll(my)
    end
end
local openedWithLog = false -- the quest log opened the window (see the end)
-- Global search (Search.lua): with searchMode, the main area shows the form and the results table
-- instead of the tree; treeWidgets is what gets hidden then.
local treeWidgets = {}
local searchButtons = {}
local nodePos -- = mainTreeView.nodePos, once it exists (where canvas is created)
local sideToggle

-- Node/connector drawing (tooltip, click, the plate, the halo/pulse, the low-zoom compact title, rails/gems/arrows,
-- ns.UI_NodeTitleSize) moved to TreeView.lua, where it is instanced: the main tree's canvas and a pinned chain
-- window's (PinnedChains.lua) each get their own. mainTreeView, below (where canvas is created), is this window's.

-- Tree filters: options saved in ns.char.filters + the search text.
local ZOOM_MIN, ZOOM_MAX, ZOOM_STEP = 0.2, 1.6, 1.15 -- (1.4.12) further out than 35 %
local searchText = ""
local searchBox
-- Chain view: picking a quest of a chain (in the tree, a search result, "View chain", another addon) shows that chain
-- alone, whole, whatever the filters say (a set of quest ids). "Back" (or another entry, a filter, the search box)
-- goes back to the whole tree.
local focusChain

-- "List" (Tree | List in the toolbar, saved per character): the entry's quests in the table instead of the tree. The
-- chain view is always a tree.
local function listMode()
    return ns.char ~= nil and ns.char.entryView == "list" and not focusChain and not fullscreen
end

-- (The chains of an entry and the filters on them are in Filters.lua, shared by every view.)

-- The quests connected to `id` by prerequisites (itself included), as a set. A chain can cross entries (a
-- questline can run from one zone into the next, or out into a dungeon), so every registered quest is a
-- candidate, not just `d`'s own -- visibility is still judged as `d`'s view would (its category, e.g. "classes",
-- still waives the class/race check the same way it does for `d`'s own quests). `seen` dedupes a quest that is
-- registered in more than one entry (ns.AddQuests), keeping its first copy, as ns.FindQuestDef does.
local function chainMembers(d, id)
    local byId, kids, seen = {}, {}, {}
    for _, e in ipairs(ns.entryList) do
        for _, q in ipairs(e.quests) do
            if not seen[q.id] then
                seen[q.id] = true
                if ns.QuestVisible(q, d) then
                    byId[q.id] = q
                    for _, parent in ipairs(ns.ParentsOf(q)) do
                        kids[parent] = kids[parent] or {}
                        table.insert(kids[parent], q.id)
                    end
                end
            end
        end
    end
    local set, queue = {}, {}
    if byId[id] then
        set[id] = true
        queue[1] = id
    end
    local i = 1
    while queue[i] do
        local q = byId[queue[i]]
        i = i + 1
        local near = {}
        for _, parent in ipairs(ns.ParentsOf(q)) do near[#near + 1] = parent end
        for _, child in ipairs(kids[q.id] or {}) do near[#near + 1] = child end
        for _, other in ipairs(near) do
            if byId[other] and not set[other] then
                set[other] = true
                queue[#queue + 1] = other
            end
        end
    end
    return set
end
ns.ChainMembers = chainMembers -- read by PinnedChains.lua, to render a pinned chain on its own

-- The quest definitions of a chain set (ns.ChainMembers' return): since the set can span several entries, this
-- is what a tree needs to render it, in place of one entry's own `d.quests`.
local function questsOf(set)
    local list = {}
    for id in pairs(set) do
        local q = ns.FindQuestDef(id)
        if q then list[#list + 1] = q end
    end
    return list
end
ns.QuestsOf = questsOf -- read by PinnedChains.lua

-- The chain of quest `id` in entry `d`, for the chain view; nil for a loose quest (a chain of one).
local function chainFor(d, id)
    local set, n = chainMembers(d, id), 0
    for _ in pairs(set) do
        n = n + 1
        if n > 1 then return set end
    end
    return nil
end

-- The quest a chain starts with (none of its prerequisites in it; the lowest id if several), for the title. The
-- set can span several entries, so each id is looked up on its own (ns.FindQuestDef), not read off one `d.quests`.
local function chainHead(set)
    local head
    for id in pairs(set) do
        local q = ns.FindQuestDef(id)
        if q then
            local first = true
            for _, p in ipairs(ns.ParentsOf(q)) do
                if set[p] then first = false break end
            end
            if first and (not head or q.id < head.id) then head = q end
        end
    end
    return head
end

-- The predicate of an entry's tree and list: the filters every view shares (Filters.lua) with this view's own title box;
-- in the chain view, the chain alone, whole, whatever the filters say.
local function makeFilter(d)
    if focusChain then
        return function(q) return ns.QuestVisible(q, d) and focusChain[q.id] == true end
    end
    return ns.QuestFilter(d, { text = searchText })
end

local function renderTree(d)
    -- the chain view's quests can be of several entries (a chain can cross zones): the whole set, not just `d`'s
    local quests = focusChain and questsOf(focusChain) or d.quests
    local layout = mainTreeView:Render(quests, makeFilter(d), ns.Detail_Current())

    -- what is not used is hidden at the end, not everything up front: a frame hidden and shown again during a
    -- redraw loses the click that was in progress on it (Render itself does this for the nodes/rails/gems/arrows)
    emptyText:SetShown(layout.count == 0)
    if layout.count == 0 then
        local hasData = false
        for _, q in ipairs(quests) do
            if ns.QuestVisible(q, d) then hasData = true break end
        end
        emptyText:SetText(hasData and ns.L["No quests match the filters."] or ns.L["No quest data yet."])
    end
    syncHolder()
    if treeBarUpdate then treeBarUpdate() end
end

-- In zones, classes and professions only entries with some quest for this character (faction and race)
-- are listed; dungeons and raids always are, even with no data yet.
local HIDE_WHEN_EMPTY = {
    zones = true, classes = true, professions = true, battlegrounds = true, events = true, misc = true,
}

-- Alphabetical order by the shown name (in the client's language), ignoring case and accents.
local ACCENTS = {
    ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ú"] = "u", ["ü"] = "u", ["ñ"] = "n", ["à"] = "a",
    ["è"] = "e", ["ì"] = "i", ["ò"] = "o", ["ù"] = "u", ["â"] = "a", ["ê"] = "e", ["î"] = "i", ["ô"] = "o",
    ["û"] = "u", ["ç"] = "c", ["ä"] = "a", ["ë"] = "e", ["ï"] = "i", ["ö"] = "o",
    ["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ú"] = "u", ["Ü"] = "u", ["Ñ"] = "n", ["À"] = "a",
    ["È"] = "e", ["Ì"] = "i", ["Ò"] = "o", ["Ù"] = "u", ["Â"] = "a", ["Ê"] = "e", ["Î"] = "i", ["Ô"] = "o",
    ["Û"] = "u", ["Ç"] = "c", ["Ä"] = "a", ["Ë"] = "e", ["Ï"] = "i", ["Ö"] = "o",
}
local function fold(s)
    return (s:lower():gsub("[\195][\128-\191]", ACCENTS))
end
local function sortKey(d)
    return fold(ns.EntryName(d))
end

-- The side panel's mini filter ("Filter zone..."): only the entries whose name has the text, in every section.
local zoneFilter = ""

local function entriesOf(catId)
    local items = {}
    -- Preferences "hide categories with no quests available or all done": an entry with nothing left to do is
    -- left out -- except the one being looked at, so it doesn't vanish under the player as they finish it
    local hideDone = ns.char and ns.char.hideDone
    for _, d in ipairs(ns.entryList) do
        if d.category == catId and (zoneFilter == "" or sortKey(d):find(zoneFilter, 1, true))
            and (not HIDE_WHEN_EMPTY[catId] or select(2, ns.EntryProgress(d)) > 0)
            and not (hideDone and not (d.id == selectedId and not searchMode) and not ns.EntryHasWork(d)) then
            items[#items + 1] = d
        end
    end
    -- dungeons and raids by level (minimum, maximum); the rest alphabetically; ties by name
    local byLevel = false
    for _, c in ipairs(ns.categories) do
        if c.id == catId then byLevel = c.sortByLevel end
    end
    local keys = {}
    for _, d in ipairs(items) do keys[d] = sortKey(d) end
    table.sort(items, function(a, b)
        if byLevel then
            if a.minLevel ~= b.minLevel then return (a.minLevel or 0) < (b.minLevel or 0) end
            if a.maxLevel ~= b.maxLevel then return (a.maxLevel or 0) < (b.maxLevel or 0) end
        end
        if keys[a] ~= keys[b] then return keys[a] < keys[b] end
        return a.id < b.id
    end)
    return items
end

-- Collapsed: the side panel's buttons only show an icon, so their name is in the tooltip.
local function showSideTooltip(self)
    if not (collapsed() and self.label) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.label)
    GameTooltip:Show()
end

local function selectEntry(id)
    focusChain = nil
    ns.Detail_Hide()
    searchText = ""
    if searchBox then searchBox:SetText("") end
    selectedId = id
    ns.char.selected = id
    ns.treeGoHome = true -- the new tree starts at its top (syncHolder)
end

-- Collapsed side panel: a section's icon opens a menu with its entries, next to the strip.
local function openEntryMenu(self)
    local items = entriesOf(self.cat.id)
    local options = {}
    for i, d in ipairs(items) do
        local done, total = ns.EntryProgress(d)
        local sel = d.id == selectedId and not searchMode
        options[i] = { name = ("%s  %d/%d"):format(ns.EntryName(d), done, total), color = sel and { 1, 0.82, 0 } or nil }
    end
    ns.PopupMenu(self, options, function(_, i)
        searchMode = false
        expandedCat[self.cat.id] = true
        ns.UI_SaveOpenSections()
        selectEntry(items[i].id)
        ns.UI_Refresh()
    end, 230, "right")
end

local function onHeaderClick(self)
    if collapsed() then
        openEntryMenu(self)
        return
    end
    local catId = self.cat.id
    if expandedCat[catId] then
        expandedCat[catId] = nil
    else
        expandedCat[catId] = true
        local cur = ns.entries[selectedId]
        -- with the search open, opening a section only expands it (the search stays in view)
        if not searchMode and not (cur and cur.category == catId) then
            local items = entriesOf(catId)
            selectEntry(items[1] and items[1].id or nil)
        end
    end
    ns.UI_SaveOpenSections()
    ns.UI_Refresh()
end

local function onEntryClick(self)
    searchMode = false
    selectEntry(self.entry.id)
    ns.UI_Refresh()
end

-- The selected row of the side panel (an entry, a view): a gold glow from its left edge, fading out to the right,
-- and a gold bar on that edge, as the game marks the selected line of its own lists.
local function addSelection(b)
    b.sel = b:CreateTexture(nil, "BACKGROUND", nil, 2)
    b.sel:SetAllPoints()
    T.Gradient(b.sel, "HORIZONTAL", { 1, 0.82, 0, 0.22 }, { 1, 0.82, 0, 0 })
    b.sel:Hide()
end

-- (1.4.12) A section's icon (the collapsed strip, the sections' plates, the banner): square with cut corners in
-- the frame of the game's action buttons; lit (a gold frame and a soft glow) for the section you are on.
-- icon nil hides it.
function ns.UI_RoundIcon(b, icon, on, x, size)
    if not icon then
        if b.ring then b.ring:Hide() b.roundIcon:Hide() b.disc:Hide() b.roundGlow:Hide() end
        if b.GetHighlightTexture and b:GetHighlightTexture() then b:GetHighlightTexture():SetAlpha(1) end
        return
    end
    if not b.ring then
        -- (1.4.12) square, in the bevelled frame of the game's action buttons (its own art where the client has
        -- it, else the classic quick slot frame); the corners rounded off by the action buttons' own mask
        b.disc = b:CreateTexture(nil, "BACKGROUND", nil, 3)
        b.disc:SetColorTexture(0, 0, 0, 0)
        b.roundGlow = b:CreateTexture(nil, "BACKGROUND", nil, 2)
        b.roundGlow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        b.roundGlow:SetBlendMode("ADD")
        b.roundGlow:SetVertexColor(1, 0.80, 0.35, 0.9)
        b.roundIcon = b:CreateTexture(nil, "ARTWORK", nil, 1)
        b.roundIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.ring = b:CreateTexture(nil, "OVERLAY", nil, 1)
        b.modernFrame = T.HasAtlas("UI-HUD-ActionBar-IconFrame")
        if b.modernFrame then
            b.ring:SetAtlas("UI-HUD-ActionBar-IconFrame")
            if T.HasAtlas("UI-HUD-ActionBar-IconFrame-Mask") and b.CreateMaskTexture and b.roundIcon.AddMaskTexture then
                pcall(function()
                    local mask = b:CreateMaskTexture()
                    mask:SetAtlas("UI-HUD-ActionBar-IconFrame-Mask")
                    -- the mask at its own size (scaled as the icon is from 45), centred: stretched onto the icon
                    -- it cut a dark ring between the picture and the frame
                    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("UI-HUD-ActionBar-IconFrame-Mask")
                    b.maskW = info and info.width and info.width > 0 and info.width or 64
                    b.maskH = info and info.height and info.height > 0 and info.height or 64
                    mask:SetPoint("CENTER", b.roundIcon, "CENTER")
                    b.roundIcon:AddMaskTexture(mask)
                    b.roundMask = mask
                end)
            end
        else
            b.ring:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        end
        function b:paintRing()
            if self.ringOn then self.ring:SetVertexColor(1, 0.88, 0.55) else self.ring:SetVertexColor(0.85, 0.74, 0.58) end
        end
    end
    -- placed on every call: centred (the collapsed strip) or at `x` from the left (a section's plate, the banner)
    local S = size or 22
    b.roundIcon:ClearAllPoints()
    if x then b.roundIcon:SetPoint("CENTER", b, "LEFT", x, 0) else b.roundIcon:SetPoint("CENTER", 0, 0) end
    b.roundIcon:SetSize(S, S)
    if b.roundMask then b.roundMask:SetSize(b.maskW * S / 45, b.maskH * S / 45) end
    b.disc:ClearAllPoints()
    b.disc:SetPoint("CENTER", b.roundIcon, "CENTER")
    b.disc:SetSize(S, S)
    b.roundGlow:ClearAllPoints()
    b.roundGlow:SetPoint("CENTER", b.roundIcon, "CENTER")
    b.roundGlow:SetSize(S * 1.9, S * 1.9)
    b.ring:ClearAllPoints()
    if b.modernFrame then
        -- as on the game's action buttons: the frame from the icon's top-left corner, 46 by 45 for a 45 icon
        b.ring:SetPoint("TOPLEFT", b.roundIcon, "TOPLEFT", 0, 0)
        b.ring:SetSize(S * 46 / 45, S)
    else
        b.ring:SetPoint("CENTER", b.roundIcon, "CENTER")
        b.ring:SetSize(S * 1.78, S * 1.78)
    end
    b.roundIcon:SetTexture(icon)
    b.ringOn = on and true or false
    b:paintRing()
    b.roundIcon:SetAlpha((on or x) and 1 or 0.85)
    b.roundGlow:SetShown(on and not x and true or false)
    b.ring:Show() b.roundIcon:Show() b.disc:Show()
    if not x and b.GetHighlightTexture and b:GetHighlightTexture() then b:GetHighlightTexture():SetAlpha(0) end
end

local function getHeaderButton(i)
    local b = headerButtons[i]
    if b then return b end
    b = CreateFrame("Button", nil, frame.listChild, "BackdropTemplate")
    b:SetHeight(HEADER_H)
    T.EmberBox(b) -- (1.4.12) a whole plate with the bronze edge, as the window's buttons
    -- a brass divider under each section
    b.divider = b:CreateTexture(nil, "BORDER")
    b.divider:SetPoint("BOTTOMLEFT", 0, 0)
    b.divider:SetPoint("BOTTOMRIGHT", 0, 0)
    b.divider:SetHeight(1)
    b.divider:SetColorTexture(T.rgba("inkSoft", 0.5))
    b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    b:GetHighlightTexture():SetVertexColor(1, 0.85, 0.4, 0.08)
    b:GetHighlightTexture():ClearAllPoints()
    b:GetHighlightTexture():SetPoint("TOPLEFT", 3, -3)
    b:GetHighlightTexture():SetPoint("BOTTOMRIGHT", -3, 3)
    b:HookScript("OnEnter", function(self)
        if self.narrow then
            if self.ring then self.ring:SetVertexColor(1, 0.92, 0.6) end
            return
        end
        self:SetBackdropBorderColor(T.rgba("gold"))
    end)
    b:HookScript("OnLeave", function(self)
        if self.narrow then
            if self.paintRing then self:paintRing() end
            return
        end
        if self.open then self:SetBackdropBorderColor(T.rgba("gold")) else self:SetBackdropBorderColor(unpack(T.BRONZE)) end
    end)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- a thin frame of ink around the icon, as if drawn on the page
    b.iconFrame = b:CreateTexture(nil, "BORDER")
    b.iconFrame:SetPoint("TOPLEFT", b.icon, "TOPLEFT", -1, 1)
    b.iconFrame:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 1, -1)
    b.iconFrame:SetColorTexture(0, 0, 0, 0.85)
    -- collapsed: the section you are on gets a sienna bar on its left
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetPoint("TOPLEFT")
    b.mark:SetPoint("BOTTOMLEFT")
    b.mark:SetWidth(3)
    b.mark:SetColorTexture(T.rgba("sienna"))
    b.mark:Hide()
    -- a dark band, lighter at its top, as the headers of the game's quest log
    b.band = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.band:SetPoint("TOPLEFT", 3, -3)
    b.band:SetPoint("BOTTOMRIGHT", -3, 3)
    T.Gradient(b.band, "VERTICAL", { 0.04, 0.04, 0.04, 0.9 }, { 0.17, 0.15, 0.11, 0.9 })
    -- open / closed: the game's + and - buttons
    b.expander = b:CreateTexture(nil, "ARTWORK")
    b.expander:SetSize(14, 14)
    b.expander:SetPoint("RIGHT", -8, 0)
    b.text = T.Text(b, "heading", "gold")
    b.count = T.Text(b, "small", "muted")
    b.count:SetPoint("RIGHT", b, "RIGHT", -34, 0)
    b:SetScript("OnClick", onHeaderClick)
    b:SetScript("OnEnter", showSideTooltip)
    b:SetScript("OnLeave", GameTooltip_Hide)
    headerButtons[i] = b
    return b
end

local function getEntryButton(i)
    local b = listButtons[i]
    if b then return b end
    b = CreateFrame("Button", nil, frame.listChild, "BackdropTemplate")
    b:SetHeight(ENTRY_H)
    -- (1.4.12) a small card with the game's rounded edge, a dark warm fill; gold edge under the mouse and when picked
    T.EmberBox(b)
    b:SetBackdropColor(0, 0, 0, 0)
    b.fill = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.fill:SetPoint("TOPLEFT", 3, -3)
    b.fill:SetPoint("BOTTOMRIGHT", -3, 3)
    T.Gradient(b.fill, "VERTICAL", { 0.04, 0.03, 0.02, 0.85 }, { 0.11, 0.09, 0.06, 0.85 })
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b:GetHighlightTexture():ClearAllPoints()
    b:GetHighlightTexture():SetPoint("TOPLEFT", 3, -3)
    b:GetHighlightTexture():SetPoint("BOTTOMRIGHT", -3, 3)
    b:GetHighlightTexture():SetAlpha(0.45)
    b:HookScript("OnEnter", function(self) self:SetBackdropBorderColor(T.rgba("gold")) end)
    b:HookScript("OnLeave", function(self)
        if self.selected then self:SetBackdropBorderColor(T.rgba("gold"))
        else self:SetBackdropBorderColor(T.BRONZE[1], T.BRONZE[2], T.BRONZE[3], 0.55) end
    end)
    -- the selected entry: a dark bar on its left
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetPoint("TOPLEFT")
    b.mark:SetPoint("BOTTOMLEFT")
    b.mark:SetWidth(3)
    b.mark:SetColorTexture(T.rgba("gold"))
    b.mark:Hide() -- (1.4.12) the gold edge says it now
    addSelection(b)
    b.sel:ClearAllPoints()
    b.sel:SetPoint("TOPLEFT", 3, -3)
    b.sel:SetPoint("BOTTOMRIGHT", -3, 3)
    -- the picked entry in a soft gold, apart from its section's ember-red plate above it
    T.Gradient(b.sel, "VERTICAL", { 0.14, 0.11, 0.04, 0.92 }, { 0.34, 0.28, 0.10, 0.92 })
    -- how many of its quests are done, on the right of the name
    b.count = T.Text(b, "small", "muted")
    b.count:SetPoint("TOPRIGHT", -9, -7)
    b.count:SetJustifyH("RIGHT")
    b.name = T.Text(b, "body", "ink")
    b.name:SetPoint("TOPLEFT", 10, -6)
    b.name:SetPoint("RIGHT", b.count, "LEFT", -4, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.sub = T.Text(b, "small", "inkSoft")
    b.sub:SetPoint("BOTTOMLEFT", 10, 9)
    -- how much of it is done: a 2 px bar along its bottom edge
    b.bar = T.CreateProgressBar(b, 3, "gold")
    b.bar.track:SetColorTexture(0, 0, 0, 0.5)
    b.bar:SetPoint("BOTTOMLEFT", 8, 5)
    b.bar:SetPoint("BOTTOMRIGHT", -8, 5)
    b:SetScript("OnClick", onEntryClick)
    listButtons[i] = b
    return b
end

-- The sections to list, each with its entries; with "hide categories with no quests available or all done" on,
-- the ones left without any entry are not.
local function visibleCategories()
    local list = {}
    for _, cat in ipairs(ns.categories) do
        local items = entriesOf(cat.id)
        if #items > 0 or not ((ns.char and ns.char.hideDone) or zoneFilter ~= "") then list[#list + 1] = { cat = cat, items = items } end
    end
    return list
end

-- The badges of the views at the top of the side panel: how many quests the log, the tracked ones and the ones ready
-- to turn in hold (the search has none). Saved Quests counts its own list instead: it isn't limited to the log.
local function navCounts()
    local counts = { log = 0, tracked = 0, turnin = 0, saved = 0 }
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        local id = info and not info.isHeader and info.questID
        if id and id > 0 then
            counts.log = counts.log + 1
            if ns.IsQuestTracked and ns.IsQuestTracked(id) then counts.tracked = counts.tracked + 1 end
            if ns.IsReadyToTurnIn(id) then counts.turnin = counts.turnin + 1 end
        end
    end
    for _ in pairs(ns.SavedQuestIds and ns.SavedQuestIds() or {}) do counts.saved = counts.saved + 1 end
    return counts
end

local zoneBox -- the mini filter's box (createFrame)

local function refreshList()
    local narrow = collapsed()
    local listW = sideW() - 26
    local y, hi, ei = 0, 0, 0

    -- expanded, the panel collapses with the double arrow in its top-right corner; collapsed (that corner is under the
    -- emblem), it expands with the first icon of the strip
    frame.collapseButton:SetShown(not narrow and leftColumn() == "side")
    sideToggle:SetShown(narrow)
    if narrow then
        sideToggle:ClearAllPoints()
        sideToggle:SetPoint("TOPLEFT", 0, -y)
        sideToggle:SetWidth(listW)
        sideToggle.label = ns.L["Expand menu"]
        y = y + TOGGLE_H + 4
    end

    -- first block: the four views (the global search, the quest log, the tracked quests and the ones to turn in, all in
    -- the same table, Search.lua), the one open marked with a gold bar, each with its count
    local counts = navCounts()
    if frame.updateTabs then frame.updateTabs(counts) end
    for _, b in ipairs(searchButtons) do b:Hide() end
    for _, b in ipairs(frame.tabs and {} or searchButtons) do
        local on = searchMode and ns.Search_Mode() == b.kind
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -y)
        b:SetWidth(listW)
        b:SetHeight(narrow and ICON_BTN_H or NAV_H)
        b.tex:ClearAllPoints()
        b.tex:SetPoint(narrow and "CENTER" or "LEFT", narrow and 0 or 10, 0)
        b.text:SetShown(not narrow)
        b.label = narrow and b.title or nil
        b:SetBackdropColor(0, 0, 0, 0)
        b.sel:SetShown(on)
        b.mark:SetShown(on)
        b.text:SetTextColor(T.rgba(on and "gold" or "ink"))
        local n = counts[b.kind]
        b.badge:SetShown(not narrow and n ~= nil and n > 0)
        if n then
            b.badge.text:SetText(tostring(n))
            b.badge:SetWidth(math.max(20, b.badge.text:GetStringWidth() + 10))
            b.badge.text:SetTextColor(T.rgba(b.kind == "turnin" and "ready" or "muted"))
        end
        b:Show()
        y = y + b:GetHeight() + 2
    end
    if not frame.tabs then y = y + 6 end

    -- second block: the catalogue, with the mini filter on top (not on the strip of icons)
    zoneBox:ClearAllPoints()
    zoneBox:SetShown(not narrow)
    if not narrow then
        -- (the search box's rounded left end reaches past its frame: it starts a little in, or the list's edge cuts it)
        zoneBox:SetPoint("TOPLEFT", 4, -(y + 2))
        zoneBox:SetWidth(listW - 36) -- the collapse button is on its right, in the same row
        local cb = frame.collapseButton
        if cb then
            if cb:GetParent() ~= frame.listChild then cb:SetParent(frame.listChild) end
            cb:ClearAllPoints()
            cb:SetPoint("LEFT", zoneBox, "RIGHT", 6, 0)
            cb:SetFrameLevel(zoneBox:GetFrameLevel() + 1)
        end
        y = y + zoneBox:GetHeight() + 10
    end

    local filtering = zoneFilter ~= "" and not narrow
    local current = ns.entries[selectedId]
    for _, shown in ipairs(visibleCategories()) do
        local cat, items = shown.cat, shown.items
        -- filtering, every section with a match is open
        local open = (expandedCat[cat.id] or filtering) and not narrow

        hi = hi + 1
        local h = getHeaderButton(hi)
        h.cat, h.open, h.narrow = cat, open, narrow
        h.label = narrow and ("%s (%d)"):format(cat.name, #items) or nil
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", 0, -y)
        h:SetWidth(listW)
        h:SetHeight(narrow and ICON_BTN_H or HEADER_H)
        h.icon:SetTexture(cat.icon)
        h.icon:ClearAllPoints()
        h.text:ClearAllPoints()
        if narrow then
            -- (1.4.12) collapsed: each section a round icon in the game's gold ring (as the buttons round the
            -- minimap), the one you are on lit, with a soft glow; no square plates or bars
            local on = current and current.category == cat.id and not searchMode
            if h.SetBackdrop then h:SetBackdrop(nil) end
            ns.UI_RoundIcon(h, cat.icon, on, nil, 28)
            h.mark:Hide()
            h.divider:Hide()
            h.band:Hide()
            h.expander:Hide()
            h.count:Hide()
            h.icon:Hide()
            h.iconFrame:Hide()
            if h.fold then h.fold:Hide() end
            T.SetGlyph(h, nil)
        else
            -- expanded: words only (the section icons stay for the narrow strip, where they are all there is)
            -- (1.4.12) a plate: the section's icon in a dark frame, its name in gold, the count and a chevron
            -- (1.4.12) the section's icon round in its small gold ring, as on the collapsed strip
            ns.UI_RoundIcon(h, cat.icon, open, 22, 26)
            h.icon:Hide()
            h.iconFrame:Hide()
            h.mark:Hide()
            h.text:SetPoint("LEFT", h, "LEFT", 44, 0)
            h.text:SetPoint("RIGHT", h.count, "LEFT", -4, 0)
            h.text:SetJustifyH("LEFT")
            h.text:SetWordWrap(false)
            T.EmberBox(h, open)
            h:SetBackdropColor(0, 0, 0, 0)
            h.divider:Hide()
            h.band:Show()
            if open then
                T.Gradient(h.band, "VERTICAL", { 0.16, 0.07, 0.02, 0.95 }, { 0.42, 0.21, 0.06, 0.95 })
            else
                T.Gradient(h.band, "VERTICAL", { 0.05, 0.04, 0.03, 0.95 }, { 0.17, 0.14, 0.09, 0.95 })
            end
            h.expander:Hide()
            -- (1.4.12) the game's own quest log fold buttons (+ / -) where the client has them, else a chevron
            local foldAtlas = open and "QuestLog-icon-shrink" or "QuestLog-icon-expand"
            if T.HasAtlas(foldAtlas) then
                T.SetGlyph(h, nil)
                if not h.fold then h.fold = h:CreateTexture(nil, "OVERLAY") end
                h.fold:SetAtlas(foldAtlas)
                h.fold:SetSize(16, 16)
                h.fold:ClearAllPoints()
                h.fold:SetPoint("CENTER", h, "RIGHT", -16, 0)
                h.fold:Show()
            else
                if h.fold then h.fold:Hide() end
                T.SetGlyph(h, open and "chevronDown" or "chevronRight", "RIGHT", -14, 0, "gold")
            end
            h.count:Show()
        end
        h.text:SetShown(not narrow)
        h.text:SetText(cat.name)
        h.count:SetText(tostring(#items))
        h:Show()
        y = y + h:GetHeight() + (narrow and 2 or 4)

        if open then
            for _, d in ipairs(items) do
                ei = ei + 1
                local b = getEntryButton(ei)
                b.entry = d
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", ENTRY_INDENT, -y)
                b:SetWidth(listW - ENTRY_INDENT)
                local done, total = ns.EntryProgress(d)
                b.name:SetText(ns.EntryName(d))
                local level = ""
                if d.minLevel then
                    local lv = (d.minLevel == d.maxLevel) and tostring(d.minLevel) or ("%s-%s"):format(d.minLevel, d.maxLevel or "?")
                    level = ns.L["Lv"] .. " " .. lv .. "   "
                end
                b.sub:SetText(("%s%s%s"):format(
                    d.new and (T.code("inkGreen") .. ns.L["NEW"] .. "|r  ") or "", level,
                    d.size and (ns.L["%d-man"]:format(d.size) .. "   ") or ""))
                local complete = total > 0 and done >= total
                b.count:SetText(("%d/%d"):format(done, total))
                b.count:SetTextColor(T.rgba(complete and "ready" or "muted"))
                b.bar:SetProgress(done, total)
                b.bar:SetFillColor(complete and "ready" or "gold", complete and 0.8 or 0.9)
                local sel = d.id == selectedId and not searchMode
                b:SetBackdropColor(0, 0, 0, 0)
                b.selected = sel
                if sel then b:SetBackdropBorderColor(T.rgba("gold"))
                else b:SetBackdropBorderColor(T.BRONZE[1], T.BRONZE[2], T.BRONZE[3], 0.55) end
                b.sel:SetShown(sel)
                b.mark:Hide()
                b.name:SetTextColor(T.rgba(sel and "gold" or "ink"))
                b:Show()
                y = y + ENTRY_H + 3
            end
            y = y + 4
        end
    end
    for k = hi + 1, #headerButtons do headerButtons[k]:Hide() end
    for k = ei + 1, #listButtons do listButtons[k]:Hide() end
    frame.listChild:SetSize(listW, math.max(1, y))
    local needed = y > frame:GetHeight() - (frame.listTop or 0) - 14
    if needed ~= sideScrolls then
        sideScrolls = needed
        if ns.UI_ApplySideWidth then ns.UI_ApplySideWidth() end
    end
end

-- The header's right side: "Lv 17-30   38 / 52 done", or in a chain view "Chain: 3 / 11 done" (green once all are).
local function headerStats(d, chain)
    local done, total = 0, 0
    if chain then
        for id in pairs(chain) do
            total = total + 1
            if ns.IsQuestDone(id) then done = done + 1 end
        end
    else
        done, total = ns.EntryProgress(d)
    end
    local count = (total > 0 and done >= total and T.code("ready") or T.code("text")) .. ("%d / %d"):format(done, total) .. "|r"
    if chain then return ns.L["Chain:"] .. " " .. ns.L["%s done"]:format(count) end
    local level = ""
    if d.minLevel then
        local lv = (d.minLevel == d.maxLevel) and tostring(d.minLevel) or ("%s-%s"):format(d.minLevel, d.maxLevel or "?")
        level = ns.L["Lv"] .. " " .. lv .. "     "
    end
    return level .. ns.L["%s done"]:format(count)
end

-- The client's map of an entry, for the chart behind its tree: a zone by its area (as the waypoints find it), any
-- other entry (a dungeon, a raid, a city) by its name among the client's maps. nil when there is none.
local mapsByName
function ns.EntryMap(d)
    if not d then return nil end
    if d.entryMap ~= nil then return d.entryMap or nil end
    local map
    if d.area and ns.ResolveZone then
        local ok, m = pcall(ns.ResolveZone, { area = d.area })
        map = ok and m or nil
    end
    if not map and C_Map and C_Map.GetMapInfo then
        if not mapsByName then
            mapsByName = {}
            for id = 1, 4000 do
                local ok, info = pcall(C_Map.GetMapInfo, id)
                if ok and info and info.name and not mapsByName[info.name] then mapsByName[info.name] = id end
            end
        end
        local name = ns.EntryName and ns.EntryName(d) or d.name
        map = name and mapsByName[name]
    end
    -- no map of its own (a class, a profession, a race, an event, the tram...): the map of the world, the same old chart
    if not map and C_Map then
        local ok, world = false, nil
        if C_Map.GetFallbackWorldMapID then ok, world = pcall(C_Map.GetFallbackWorldMapID) end
        map = ok and world or (mapsByName and (mapsByName["Azeroth"] or mapsByName["Eastern Kingdoms"])) or 947
    end
    d.entryMap = map or false
    return map
end

local appliedColumn -- the left column as last laid out (see leftColumn)

function ns.UI_Refresh()
    if not frame then return end
    if leftColumn() ~= appliedColumn and ns.UI_ApplySideWidth then
        appliedColumn = leftColumn()
        ns.UI_ApplySideWidth()
    end
    if frame.consolidateSwitch then frame.consolidateSwitch.Update() end
    if frame.updateProgress then frame.updateProgress() end
    ns.RefreshFilterMenus() -- each view has its own filters: the menus show those of the one on show
    -- remember where you are, to come back to it (the view, "tree" | "search" | "log" | "tracked" | "saved" | "turnin";
    -- the entry is ns.char.selected)
    ns.char.view = searchMode and ns.Search_Mode() or "tree"
    refreshList()
    if searchMode then
        for _, w in ipairs(treeWidgets) do w:Hide() end
        frame.chainBack:Hide()
        frame.pinButton:Hide() -- (it stayed behind the table's "Group by")
        frame.placeSearchPanel()
        frame.searchPanel:Show()
        ns.Search_FiltersChanged() -- (its own form: the filters line may have changed)
        ns.Detail_Layout() -- with a quest's panel open, the table ends above it
        return
    end
    local d = ns.entries[selectedId]
    if focusChain and not d then focusChain = nil end
    local list = listMode()
    for _, w in ipairs(treeWidgets) do
        w:SetShown((not list or w.keepInList == true) and not (fullscreen and w.hideFull))
    end
    frame.viewSwitch.Update()
    frame.refreshSummary() -- (the widgets above were all shown: the line shows only with filters on)
    if frame.chainBack:IsShown() ~= (focusChain ~= nil) then
        frame.chainBack:SetShown(focusChain ~= nil)
        frame.pinButton:SetShown(focusChain ~= nil)
        ns.UI_DrawerChanged() -- the title makes room for them, or takes it back
    end
    if focusChain then
        local cur = ns.Detail_Current()
        local pinned = cur and ns.Pin_IsPinned and ns.Pin_IsPinned(cur.id)
        frame.pinButton:SetText(pinned and ns.L["Unpin"] or ns.L["Pin"])
        frame.pinButton:SetEnabled(cur ~= nil)
    end
    -- in the chain view the title says which chain: its first quest
    local head = focusChain and chainHead(focusChain)
    frame.header:SetText(d and (ns.EntryName(d) .. (head and ("  -  " .. ns.QuestTitle(head.id, head.name)) or "")) or "")
    frame.headerStats:SetText(d and headerStats(d, focusChain) or "")
    local catIcon
    for _, c in ipairs(ns.categories) do
        if d and c.id == d.category then catIcon = c.icon end
    end
    frame.bannerIcon.tex:Hide()
    ns.UI_RoundIcon(frame.bannerIcon, catIcon, false, 17, 30)
    frame.bannerIcon:SetShown(catIcon ~= nil)
    if frame.bannerIcon.hasIcon ~= (catIcon ~= nil) then
        frame.bannerIcon.hasIcon = catIcon ~= nil
        ns.UI_DrawerChanged()
    end
    if frame.treeMap then frame.treeMap:SetMap(d and ns.EntryMap(d)) end
    frame.placeSearchPanel()
    if list then
        -- the List view: the entry's quests in the table, under the toolbar
        frame.searchPanel:Show()
        if ns.Search_Mode() ~= "entry" then ns.Search_SetMode("entry") else ns.Search_Refresh() end
        ns.Detail_Layout()
        ns.Detail_Refresh()
        return
    end
    frame.searchPanel:Hide()
    renderTree(d or { quests = {} })
    if frame.placeHelp then frame.placeHelp() end
    ns.Detail_Refresh()
end

-- The quests of the entry on show that its filters let through: the List view's rows (Search.lua).
function ns.UI_EntryQuests()
    local d = ns.entries[selectedId]
    if not d then return {} end
    local visible, out = makeFilter(d), {}
    for _, q in ipairs(d.quests) do
        if visible(q) then out[#out + 1] = { quest = q, entry = d } end
    end
    return out
end

-- Tree | List (the toolbar's switch): saved per character; picking one leaves the chain view.
function ns.UI_SetEntryView(kind)
    ns.char.entryView = kind == "list" and "list" or nil
    focusChain = nil
    ns.UI_Refresh()
end

-- The tree on the whole screen: the window takes the screen, with no side panel, list or hints; the toolbar stays (the
-- filters, and the way back from a chain). Again (or closing the window) puts it back as it was.
function ns.UI_SetTreeFullscreen(on)
    if not frame then return end
    on = on and true or false
    if on == fullscreen then return end
    if on then
        if frame.minimized then ns.UI_SetMinimized(false) end
        local point, _, relPoint, x, y = frame:GetPoint()
        frame.beforeFull = { point = point, relPoint = relPoint, x = x, y = y, w = frame:GetWidth(), h = frame:GetHeight() }
        searchMode = false
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -16)
        frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -16, 16)
    else
        local g = frame.beforeFull
        frame:ClearAllPoints()
        if g then
            frame:SetSize(g.w, g.h)
            frame:SetPoint(g.point, UIParent, g.relPoint, g.x, g.y)
        else
            frame:SetSize(DEFAULT_W, DEFAULT_H)
            frame:SetPoint("CENTER")
        end
    end
    fullscreen = on
    T.SetIcon(frame.fullButton, on and "collapse" or "expand")
    ns.UI_ApplySideWidth()
    ns.UI_Refresh()
end

-- The world map is about to open (a pin, "Map"): the window goes back to its normal size, the tree off the whole screen
-- and the quest page off maximized, or the map would open under it, unseen.
function ns.UI_RestoreForMap()
    if fullscreen then ns.UI_SetTreeFullscreen(false) end
    ns.Detail_Restore()
end

-- The List view is on show (the tree's area holds the table).
function ns.UI_IsListMode()
    return frame ~= nil and not searchMode and listMode()
end

-- Collapses the side panel to its icons (or expands it back); remembered with the settings.
function ns.UI_SetSideCollapsed(on)
    ns.char.sideCollapsed = on and true or false
    ns.PopupMenu_Hide()
    GameTooltip:Hide()
    if frame then
        ns.UI_ApplySideWidth()
        frame.listScroll:SetVerticalScroll(0)
        ns.UI_Refresh()
    end
end

function ns.UI_IsSearchMode()
    return searchMode
end

-- A filter changed in some view's menu: every view redraws with it (the chain view ends, the menus all show the same).
function ns.UI_FiltersChanged()
    focusChain = nil
    ns.RefreshFilterMenus()
    ns.UI_Refresh()
end

-- The chain view: a quest of a chain (in the entry on show) leaves the tree with that chain alone. Returns whether
-- it changed to it (a loose quest, or one of the chain already on show, changes nothing).
function ns.UI_EnterChain(q)
    if focusChain and focusChain[q.id] then return false end
    local d = ns.entries[selectedId]
    local set = d and chainFor(d, q.id)
    if not set then return false end
    focusChain = set
    return true
end

-- Back from the chain view to the whole tree, with the quest whose details are open in view.
function ns.UI_LeaveChain()
    focusChain = nil
    ns.treeGoHome = true
    ns.UI_Refresh()
    local cur = ns.Detail_Current()
    if cur and frame and frame.scrollToQuest then frame.scrollToQuest(cur.id) end
end

-- Entering the search (side panel entry): the quest panel closes and the tree is hidden.
function ns.UI_SetSearchMode(on, kind)
    searchMode = on and true or false
    if searchMode then
        for k in pairs(expandedCat) do expandedCat[k] = nil end -- going to the search or the log collapses the sections
        ns.UI_SaveOpenSections()
        ns.Detail_Hide()
        ns.Search_SetMode(kind or "search")
    end
    ns.UI_Refresh()
    if searchMode then ns.Search_Focus() end
end

-- Shows an entry's tree (or list) by its id, as a click on it in the side panel does (also for /completao shots).
function ns.UI_SelectEntry(id)
    local d = ns.entries[id]
    if not (d and frame) then return false end
    searchMode = false
    expandedCat[d.category] = true
    ns.UI_SaveOpenSections()
    selectEntry(id)
    ns.UI_Refresh()
    return true
end

-- A search result: opens its entry's tree with the quest selected (green path, panel open) and centers it
-- in the view.
function ns.UI_OpenQuest(entryId, questId)
    local d = ns.entries[entryId]
    if not d then return end
    searchMode = false
    expandedCat[d.category] = true
    ns.UI_SaveOpenSections()
    selectEntry(entryId)
    focusChain = chainFor(d, questId)
    ns.UI_Refresh()
    for _, q in ipairs(d.quests) do
        if q.id == questId then ns.Detail_Show(q) break end
    end
    ns.UI_Refresh()
    if frame.scrollToQuest then frame.scrollToQuest(questId) end
end

local function saveGeometry()
    local point, _, relPoint, x, y = frame:GetPoint()
    -- minimized, the height to keep is the one it comes back to
    local h = frame.minimized and frame.restoreH or frame:GetHeight()
    ns.char.window = { point = point, relPoint = relPoint, x = x, y = y, w = frame:GetWidth(), h = h }
end

-- Hooks for the preferences (Preferences.lua): reset window, zoom and filters.
function ns.UI_ResetWindow()
    ns.Focus_ResetPosition()
    ns.char.window = nil
    if frame then
        frame:ClearAllPoints()
        frame:SetPoint("CENTER")
        frame:SetSize(DEFAULT_W, DEFAULT_H)
    end
end

-- Redefined when the window is created, once there is a canvas to scale.
function ns.UI_SetZoom(z)
    ns.char.zoom = z
end

function ns.UI_SyncFilters()
    if frame and frame.updateFilters then frame.updateFilters() end
    if frame then ns.UI_Refresh() end
end

-- After switching between character and shared settings (Settings.lua): the new store's window, zoom and
-- filters.
function ns.UI_ApplySettings()
    ns.Focus_ApplySettings()
    ns.Tracker_Apply()
    if frame then
        local saved = ns.char.window
        frame:ClearAllPoints()
        if saved then
            frame:SetSize(math.max(MIN_W, saved.w), math.max(MIN_H, saved.h))
            frame:SetPoint(saved.point, UIParent, saved.relPoint, saved.x, saved.y)
        else
            frame:SetSize(DEFAULT_W, DEFAULT_H)
            frame:SetPoint("CENTER")
        end
        ns.UI_SetZoom(ns.char.zoom or 1)
        ns.UI_ApplySideWidth()
    end
    ns.UI_SyncFilters()
end

-- Like the world map: while the character moves (not on a flight path), the window turns semi-transparent so it doesn't hide
-- what's ahead (50 % by default; `/completao fade <10-100>` changes it, 100 = no effect), and turns opaque
-- again when you stop or while the cursor is over it, so it can be used on the move. The change is smooth.
-- Only the transparency changes, which the game allows even in combat.
local DEFAULT_FADE_ALPHA = 0.5

-- Click-through (Preferences: in combat / while moving): the window and everything in it stops taking the
-- mouse, so clicks reach the game world. Mouse and wheel are switched off on the window and on every frame
-- inside it (a child takes clicks even when its parent doesn't), and put back as they were afterwards.
local mouseOrig, clickThrough, sinceWalk = {}, false, 0
local function walk(f, fn)
    fn(f)
    for _, child in ipairs({ f:GetChildren() }) do walk(child, fn) end
end

local function setClickThrough(on)
    if on then
        walk(frame, function(f)
            if not mouseOrig[f] then mouseOrig[f] = { mouse = f:IsMouseEnabled(), wheel = f:IsMouseWheelEnabled() } end
            f:EnableMouse(false)
            f:EnableMouseWheel(false)
        end)
    else
        for f, o in pairs(mouseOrig) do
            f:EnableMouse(o.mouse)
            f:EnableMouseWheel(o.wheel)
        end
        mouseOrig = {}
    end
    clickThrough = on
end

local function inCombat()
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    return InCombatLockdown and InCombatLockdown() and true or false
end

-- The window's resting opacity (Preferences: Opacity); moving and combat fade it from there, never above it.
local function baseAlpha()
    return ns.char.windowAlpha or 1
end

local function fadeOnUpdate(self, elapsed)
    local target = baseAlpha()
    -- the client hides some values in combat ("secret" values): comparing them errors, so in that case the
    -- window stays opaque
    local speed = GetUnitSpeed("player")
    local known = speed ~= nil and not (issecretvalue and issecretvalue(speed))
    -- on a flight path the character "moves" but isn't steering: the window stays as it is, to read on the trip
    local onTaxi = UnitOnTaxi and UnitOnTaxi("player")
    local moving = known and speed > 0 and not onTaxi
    local combat = inCombat()
    local wantClickThrough = (ns.char.clickThroughCombat and combat) or (ns.char.clickThroughMoving and moving) or false
    if wantClickThrough ~= clickThrough then
        setClickThrough(wantClickThrough)
        sinceWalk = 0
    elseif clickThrough then
        -- frames made while it is on (table rows...) are caught too
        sinceWalk = sinceWalk + elapsed
        if sinceWalk > 1 then
            sinceWalk = 0
            setClickThrough(true)
        end
    end
    -- the cursor over it brings it back to opaque so it can be used -- unless it is click-through: it can't
    -- be used then, and stays as transparent as set
    if clickThrough or not self:IsMouseOver() then
        if moving then target = math.min(target, ns.char.fadeAlpha or DEFAULT_FADE_ALPHA) end
        if combat then target = math.min(target, ns.char.fadeAlphaCombat or 1) end
    end
    local current = self:GetAlpha()
    if math.abs(current - target) < 0.01 then
        if current ~= target then self:SetAlpha(target) end
        return
    end
    self:SetAlpha(current + (target - current) * math.min(1, elapsed * 8))
end

-- The character's progress over everything (each quest once, however many entries it is in), for the header's bar.
-- Worked out again at most once a second: every quest of the data is looked at.
local progressCache, progressAt
-- Ignoring a quest changes the counts at once: the next bar drawn works them out again.
function ns.UI_ProgressChanged()
    progressCache = nil
end

local function globalProgress()
    local now = GetTime()
    if progressCache and progressAt and now - progressAt < 1 then return progressCache[1], progressCache[2] end
    local seen, done, total = {}, 0, 0
    for _, d in ipairs(ns.entryList) do
        for _, q in ipairs(d.quests) do
            if not seen[q.id] and not q.repeatable and ns.QuestVisible(q, d) then
                local isDone = ns.IsQuestDone(q.id)
                if isDone or not (ns.QuestLostTo(q) or ns.IsQuestIgnored(q.id)) then
                    seen[q.id] = true
                    total = total + 1
                    if isDone then done = done + 1 end
                end
            end
        end
    end
    progressCache, progressAt = { done, total }, now
    return done, total
end

local function number(n)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

-- The window is put together by the functions below, in this order (createFrame, at the end). `W` holds the parts one of
-- them makes and another needs; what the rest of this file uses is on `frame`.
local CONTENT_TOP = BAR_H + 10 -- the content starts below the header bar

-- the room the quest drawer takes on the right while it is open (QuestPanel.lua sets it)
local function drawerInset() return ns.DETAIL_INSET or 0 end

-- The ground everything stands on
local function paintGround(W)
    local body = W.body
    -- (1.4.12) the window's own ground: dark stone instead of the template's grey, darker toward the edges, a
    -- chiselled line round the inside and bronze corner ornaments, as on the game's older panels
    do
        local base = body:CreateTexture(nil, "BACKGROUND", nil, -8)
        base:SetPoint("TOPLEFT", 0, -(TITLE_H - 2))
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
        -- bronze corner ornaments: an L with a shadow and a small diamond at its point
        for _, c in ipairs({ { "TOPLEFT", 1, -1 }, { "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, 1 }, { "BOTTOMRIGHT", -1, 1 } }) do
            local pt, sx, sy = c[1], c[2], c[3]
            for _, sh in ipairs({ true, false }) do
                local dx, dy = sh and 1 or 0, sh and -1 or 0
                local hbar = body:CreateTexture(nil, "BORDER", nil, sh and -6 or -5)
                hbar:SetPoint(pt, base, pt, sx * 7 + dx, sy * 7 + dy)
                hbar:SetSize(26, 2)
                local vbar = body:CreateTexture(nil, "BORDER", nil, sh and -6 or -5)
                vbar:SetPoint(pt, base, pt, sx * 7 + dx, sy * 7 + dy)
                vbar:SetSize(2, 26)
                local gem = body:CreateTexture(nil, "BORDER", nil, sh and -6 or -5)
                gem:SetPoint("CENTER", base, pt, sx * 8 + dx, sy * 8 + dy)
                gem:SetSize(6, 6)
                if gem.SetRotation then pcall(gem.SetRotation, gem, math.pi / 4) end
                for _, t in ipairs({ hbar, vbar, gem }) do
                    if sh then t:SetColorTexture(0, 0, 0, 0.8) else t:SetColorTexture(0.78, 0.62, 0.34, 0.9) end
                end
            end
        end
    end
end

-- Minimizing, the resize grip and, without the game's template, a background and edge
local function buildFrameParts(W)
    local native, body = W.native, W.body
    function ns.UI_SetMinimized(on)
        on = on and true or false
        if on == (frame.minimized or false) then return end
        if on then
            frame.restoreH = frame:GetHeight()
            frame.minimized = true
            body:Hide()
            frame:SetHeight(BAR_H + 4)
        else
            frame.minimized = false
            frame:SetHeight(frame.restoreH or DEFAULT_H)
            body:Show()
            ns.UI_Refresh()
        end
        T.SetIcon(frame.minimizeButton, on and "restore" or "minimize")
    end

    local grip = CreateFrame("Button", nil, body)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        saveGeometry()
        ns.UI_Refresh()
    end)

    -- Background and edge: the template's own; without it, a dark panel with the game's dialog edge.
    if not native then
        local backing = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        backing:SetColorTexture(T.rgba("obsidian", 1))
        backing:SetAllPoints()
        T.ApplyGoldBorder(frame, 16, 3)
    end
end

-- The title, the portrait and the controls on the right
local function buildHeader(W)
    local native = W.native
    -- Header: the title in the game's title strip, the portrait (a quest book), and under the strip a row with the
    -- progress bar and the controls on the right.
    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT", 0, -TITLE_H)
    bar:SetPoint("TOPRIGHT", 0, -TITLE_H)
    bar:SetHeight(BAR_H - TITLE_H)
    frame.headerBar = bar

    local getMeta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local version = getMeta and getMeta(ADDON, "Version") or "?"
    local titleText = "Emberwake: " .. ns.L["Quest Chains"] .. " " .. T.code("muted") .. "v" .. version .. "|r"
    local title
    if native then
        if frame.SetTitle then pcall(frame.SetTitle, frame, titleText) end
        title = (frame.TitleContainer and frame.TitleContainer.TitleText) or frame.TitleText
    end
    if not title then
        title = T.Text(frame, "title", "gold")
        title:SetPoint("TOP", frame, "TOP", 0, -6)
        title:SetText(titleText)
    end
    frame.titleText = title

    local portrait = native and ((frame.PortraitContainer and frame.PortraitContainer.portrait) or frame.portrait)
    if portrait then
        local book = "Interface\\Icons\\INV_Misc_Book_08"
        if frame.SetPortraitToAsset then
            pcall(frame.SetPortraitToAsset, frame, book)
        elseif SetPortraitToTexture then
            pcall(SetPortraitToTexture, portrait, book)
        else
            portrait:SetTexture(book)
        end
    end
    frame.medallion = portrait

    -- controls, from the right edge: close, minimize, preferences and "Consolidate alts"
    local close = native and frame.CloseButton
    if not close then
        close = T.CreateIconButton(frame, "close", 20, CLOSE or ns.L["Close"])
        close:SetPoint("TOPRIGHT", -8, -2)
        close:SetScript("OnClick", function() frame:Hide() end)
    end
    frame.closeButton = close

    -- (1.4.12) minimize and the gear on the same small ember plates as the zoom controls
    local minimize = T.CreateToolButton(bar, "minimize", 24, function()
        return frame.minimized and ns.L["Restore"] or ns.L["Minimize"]
    end)
    minimize:SetPoint("RIGHT", bar, "RIGHT", -12, 0)
    minimize:SetScript("OnClick", function() ns.UI_SetMinimized(not frame.minimized) end)
    frame.minimizeButton = minimize

    -- A double click on the header bar minimizes or restores, as the button does. The bar takes no mouse of its own
    -- (a drag on it moves the window), so the window's clicks are timed, and a drag is no click.
    local DOUBLE_CLICK = 0.35
    local lastClick, dragged = 0, false
    frame:HookScript("OnMouseDown", function() dragged = false end)
    frame:HookScript("OnDragStart", function() dragged = true end)
    frame:HookScript("OnMouseUp", function(self, which)
        if which ~= "LeftButton" or dragged or not bar:IsMouseOver() then return end
        local now = GetTime()
        if now - lastClick <= DOUBLE_CLICK then
            lastClick = 0
            ns.UI_SetMinimized(not self.minimized)
        else
            lastClick = now
        end
    end)

    -- Preferences: the game's gear (as on its own map and options), grey, gold on hover
    local gear = T.CreateToolButton(bar, nil, 24, ns.L["Preferences"],
        { atlas = { "QuestLog-icon-setting", "GM-icon-settings" }, file = "Interface\\Buttons\\UI-OptionsButton", inset = 12 })
    gear:SetPoint("RIGHT", minimize, "LEFT", -6, 0)
    gear:SetScript("OnClick", function() ns.Prefs_Toggle() end)
    W.bar, W.gear = bar, gear
end

-- The switch that looks at all your characters as one
local function buildAltsSwitch(W)
    local bar, gear = W.bar, W.gear
    -- "Consolidate alts": a pill with the account's icon, for the whole addon (so in the header and not with the
    -- tree's filters). On: green border and text, and a check.
    local switch = CreateFrame("Button", nil, bar, "BackdropTemplate")
    switch:SetSize(24, 24)
    switch:SetPoint("RIGHT", gear, "LEFT", -10, 0)
    T.EmberBox(switch)
    switch:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    switch:GetHighlightTexture():SetVertexColor(1, 0.85, 0.4, 0.10)
    local pillIcon = switch:CreateTexture(nil, "ARTWORK")
    pillIcon:SetSize(13, 13)
    pillIcon:SetPoint("CENTER")
    -- (1.4.12) the game's own "friends" picture (two figures), not the old addon's icon
    do
        local pick = "Interface\\Icons\\INV_Misc_GroupNeedMore"
        for _, f in ipairs({ "Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon", "Interface\\FriendsFrame\\UI-Toast-ChatInviteIcon" }) do
            local ok, id = pcall(function() return GetFileIDFromPath and GetFileIDFromPath(f) end)
            if ok and id then pick = f break end
        end
        pillIcon:SetTexture(pick)
        if pick:find("Icons") then pillIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    end
    local pillCheck = switch:CreateTexture(nil, "OVERLAY")
    pillCheck:SetSize(12, 12)
    pillCheck:SetPoint("BOTTOMRIGHT", 3, -3)
    pillCheck:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    function switch.Update()
        local on = ns.Consolidated()
        switch.on = on
        T.EmberBox(switch, on)
        pillIcon:SetDesaturated(not on)
        pillIcon:SetAlpha(on and 1 or 0.6)
        pillCheck:SetShown(on)
    end
    switch:SetScript("OnClick", function()
        ns.SetConsolidated(not ns.Consolidated())
        switch.Update()
    end)
    switch:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText(ns.L["Consolidate alts"])
        GameTooltip:AddLine(ns.Consolidated() and ns.L["On"] or ns.L["Off"], T.rgba(ns.Consolidated() and "ready" or "muted"))
        for _, line in ipairs({
            ns.L["Looks at all your characters as one: what any of them has done counts as completed, also for the quests it unlocks."],
            ns.L["The classes, races, professions and factions of all of them are shown; too low or too high goes by the character you play."],
            ns.L["Only the characters of your realm go together (never another ruleset's); each one is remembered once it logs in."],
        }) do
            GameTooltip:AddLine(line, 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    switch:SetScript("OnLeave", GameTooltip_Hide)
    switch.Update()
    frame.consolidateSwitch = switch
    W.switch = switch
end

-- The bar of quests done in the header
local function buildProgress(W)
    local bar, switch = W.bar, W.switch
    -- Global progress, from the portrait to the controls: the character's quests done over all of them.
    local progress = T.CreateProgressBar(bar, 16, "gold", true) -- 24 with its frame, as the rest of the row
    progress:SetPoint("RIGHT", switch, "LEFT", -14, 0)
    progress:SetWidth(240)
    progress:EnableMouse(true)
    progress:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(ns.L["Quests completed by this character"])
        GameTooltip:Show()
    end)
    progress:SetScript("OnLeave", GameTooltip_Hide)
    progress.track:SetColorTexture(T.rgba("obsidian", 0.85))
    -- a frame round it, as round the game's experience and reputation bars
    local progressEdge = CreateFrame("Frame", nil, progress, "BackdropTemplate")
    progressEdge:SetPoint("TOPLEFT", -4, 4)
    progressEdge:SetPoint("BOTTOMRIGHT", 4, -4)
    progressEdge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
    progressEdge:SetBackdropBorderColor(unpack(T.BRONZE))
    progress.fill:SetVertexColor(0.85, 0.62, 0.05, 1)
    frame.progress = progress
    function frame.updateProgress()
        local done, total = globalProgress()
        progress:SetProgress(done, total)
        progress:SetLabel(ns.L["%s / %s quests (%.1f%%)"]:format(number(done), number(total),
            total > 0 and done * 100 / total or 0))
        -- too narrow to say anything: no bar (only transparent, so its size keeps being followed)
        progress:SetAlpha((progress:GetWidth() or 0) >= 140 and 1 or 0)
    end
    progress:HookScript("OnSizeChanged", function() frame.updateProgress() end)
    W.progress = progress
end

-- The left column's background, edge and collapse button
local function buildSidePanel(W)
    local body = W.body
    -- the side panel is a sheet of parchment with burnt edges (written in ink), from under the header bar; a brass
    -- line where the main area starts
    local sideBg = CreateFrame("Frame", nil, body)
    sideBg:SetFrameLevel(body:GetFrameLevel()) -- under the list and everything else of the body
    T.Parchment(sideBg, "BACKGROUND", 3, true)
    frame.sideParchment = sideBg
    do
        -- (1.4.12) not plain black: the game's stone, warm and faint (quieter than the map behind the tree), and a
        -- soft ember light from the top
        local stone = sideBg:CreateTexture(nil, "BACKGROUND", nil, 5)
        stone:SetAllPoints()
        if pcall(stone.SetTexture, stone, "Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT") then
            stone:SetHorizTile(true)
            stone:SetVertTile(true)
            stone:SetVertexColor(0.85, 0.68, 0.48)
            stone:SetAlpha(0.30)
        end
        local glow = sideBg:CreateTexture(nil, "BACKGROUND", nil, 6)
        glow:SetPoint("TOPLEFT")
        glow:SetPoint("TOPRIGHT")
        glow:SetHeight(220)
        T.Gradient(glow, "VERTICAL", { 0.40, 0.20, 0.05, 0 }, { 0.40, 0.20, 0.05, 0.16 })
    end
    local sideLine = body:CreateTexture(nil, "BORDER")
    sideLine:SetColorTexture(T.rgba("brass"))
    sideLine:SetWidth(1)
    -- collapses the side panel: a double arrow in ink in the parchment's top-right corner, its name in the tooltip
    -- (1.4.12) in the zone filter's row, left of the list's scroll bar (refreshList places it)
    local collapseButton = T.CreateArrowButton(body, "prev", 24, ns.L["Collapse menu"])
    collapseButton:SetFrameLevel(body:GetFrameLevel() + 5)
    collapseButton:SetScript("OnClick", function() ns.UI_SetSideCollapsed(true) end)
    frame.collapseButton = collapseButton
    local function placeSide()
        local right = mainLeft() - 10
        sideBg:ClearAllPoints()
        sideBg:SetPoint("TOPLEFT", body, "TOPLEFT", 2, -(BAR_H - 2))
        sideBg:SetPoint("BOTTOMRIGHT", body, "BOTTOMLEFT", right - 2, 4)
        sideLine:ClearAllPoints()
        sideLine:SetPoint("TOPLEFT", body, "TOPLEFT", right, -BAR_H)
        sideLine:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", right, 0)
    end
    placeSide()
    W.sideBg, W.sideLine, W.collapseButton, W.placeSide = sideBg, sideLine, collapseButton, placeSide
end

-- The title of the zone or dungeon on show
local function buildBanner(W)
    local body = W.body
    local top = CONTENT_TOP
    frame.header = T.Text(body, "title", "gold")
    frame.header:SetPoint("TOPLEFT", mainLeft(), -top)
    frame.header:SetPoint("RIGHT", body, "RIGHT", -(16 + drawerInset()), 0)
    frame.header:SetJustifyH("LEFT")
    frame.header:SetWordWrap(false)
    T.Font(frame.header, "logo", "gold")
    -- on the title's right, in grey: the entry's levels and how much of it is done (in a chain: the chain's)
    frame.headerStats = T.Text(body, "small", "muted")
    frame.headerStats:SetJustifyH("LEFT")
    frame.headerStats:SetWordWrap(false)
    -- a fine line under the title, as under the headings of the game's own panels
    frame.headerLine = T.Divider(body)
    -- the banner: a warm light behind the title that fades to the right, and the section's icon in a gold frame
    ns.BANNER_H = 42
    -- (soft on every side: a plain gradient showed its rectangle's top and bottom edges)
    frame.headerBand = T.SoftBand(body, "BACKGROUND", 2, ns.BANNER_H + 2, 0.45, 0.25, 0.06, 0.34, 70)
    frame.bannerIcon = CreateFrame("Frame", nil, body, "BackdropTemplate")
    frame.bannerIcon:SetSize(34, 34) -- (1.4.12) its icon round in a gold ring (UI_RefreshHeader), no square box
    frame.bannerIcon.tex = frame.bannerIcon:CreateTexture(nil, "ARTWORK")
    frame.bannerIcon.tex:SetPoint("TOPLEFT", 3, -3)
    frame.bannerIcon.tex:SetPoint("BOTTOMRIGHT", -3, 3)
    frame.bannerIcon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

-- Search box, filters and the Tree | List switch
local function buildToolbar(W)
    local body = W.body
    -- Filter bar under the title: search by title and the filters, placed in rows that rearrange with the
    -- window's width (layoutToolbar, below).
    local toolbarItems = {}
    local box = T.CreateSearchBox(body, 200, ns.L["Search all quests"])
    searchBox = box
    toolbarItems[#toolbarItems + 1] = { frame = box, w = 200, h = 24, dy = 0 }
    -- (1.5.32) the box searches every quest, in a list that drops down under it (ns.QuickSearch_Attach, at the end of this file); it no longer
    -- filters the tree on show
    if ns.QuickSearch_Attach then ns.QuickSearch_Attach(box) end

    -- The filters live in a "Filters" drop-down next to the search box (FilterMenu.lua).
    -- (the same menu, store and words as in every table: Filters.lua)
    local filtersButton = ns.CreateFilterMenu(body, function() ns.UI_FiltersChanged() end)
    -- under the toolbar, in words, which filters are on (the button only counts them); a click opens the filters
    local filterSummary = ns.FilterSummary(body, filtersButton)
    W.summaryOn = false
    function frame.refreshSummary()
        local was = W.summaryOn
        W.summaryOn = filterSummary.Refresh()
        if searchMode then filterSummary:Hide() end
        if was ~= W.summaryOn and frame.layoutToolbar then frame.layoutToolbar() end -- the tree starts under it
    end
    frame.filterSummary = filterSummary
    toolbarItems[#toolbarItems + 1] = { frame = filtersButton, w = 110, h = 24, dy = 0 }
    frame.filtersButton, frame.filtersMenu, frame.clearFilters = filtersButton, filtersButton.menu, filtersButton.clear
    frame.updateFilters = function()
        ns.RefreshFilterMenus()
        frame.refreshSummary()
    end

    -- Tree | List: how the entry's quests are shown (saved per character); the chain view is always a tree
    -- one dark box with two halves, the one on show lit (gold text, a gold line under it), as the game's tabs
    local switchBox = CreateFrame("Frame", nil, body, "BackdropTemplate")
    switchBox:SetSize(128, 24)
    T.EmberBox(switchBox)
    local function viewButton(kind, label, tip, x)
        local b = CreateFrame("Button", nil, switchBox)
        b:SetSize(60, 18)
        b:SetPoint("LEFT", x + 3, 0)
        b.kind, b.tip = kind, tip
        b.fill = b:CreateTexture(nil, "BACKGROUND")
        b.fill:SetAllPoints()
        b.under = b:CreateTexture(nil, "ARTWORK")
        b.under:SetPoint("BOTTOMLEFT", 4, 0)
        b.under:SetPoint("BOTTOMRIGHT", -4, 0)
        b.under:SetHeight(2)
        b.under:SetColorTexture(T.rgba("gold"))
        b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
        b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
        b.text = T.Text(b, "small")
        b.text:SetPoint("CENTER")
        b.text:SetText(label)
        b:SetScript("OnClick", function() ns.UI_SetEntryView(kind) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(self.tip)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        return b
    end
    switchBox.tree = viewButton("tree", ns.L["Tree"], ns.L["The quests as chain trees"], 0)
    switchBox.list = viewButton("list", ns.L["List"], ns.L["The quests as a list, like the search"], 62)
    -- the thin line between the halves
    local split = switchBox:CreateTexture(nil, "ARTWORK")
    split:SetSize(1, 14)
    split:SetPoint("CENTER", 0, 0)
    split:SetColorTexture(T.BRONZE[1], T.BRONZE[2], T.BRONZE[3], 0.7)
    function switchBox.Update()
        local list = listMode()
        for _, b in ipairs({ switchBox.tree, switchBox.list }) do
            local on = (b.kind == "list") == list
            if on then T.EmberFill(b.fill, true) else b.fill:SetColorTexture(0, 0, 0, 0) end
            b.under:SetShown(false)
            if on then b.text:SetTextColor(1, 0.92, 0.70) else b.text:SetTextColor(T.rgba("muted")) end
        end
    end
    switchBox.Update()
    toolbarItems[#toolbarItems + 1] = { frame = switchBox, w = 128, h = 24, dy = 0 }
    frame.viewSwitch = switchBox
    W.toolbarItems, W.filterSummary = toolbarItems, filterSummary
end

-- What the tree's icons mean, and the help icon
local function buildLegend(W)
    local body = W.body
    -- hint at the bottom: takes the tree area's width and is cut ("...") if it doesn't fit
    local hint = T.Text(body, "small", "locked")
    hint:SetPoint("BOTTOMLEFT", mainLeft(), 12)
    hint:SetPoint("BOTTOMRIGHT", -(26 + drawerInset()), 12)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    -- under the tree: what its icons mean (the same icons as on the quests), and how to move around in it in the
    -- tooltip of the "i" after it
    local legendParts = {}
    for _, it in ipairs({
        { "available", ns.L["Available"] }, { "active", ns.L["In progress"] }, { "ready", ns.L["Ready to turn in"] },
        { "done", ns.L["Completed"] }, { "locked", ns.L["Locked"] },
    }) do
        legendParts[#legendParts + 1] = (ns.TreeIconText and ns.TreeIconText(it[1], 14) or "") .. " " .. it[2]
    end
    local function legendText(n) return table.concat(legendParts, "     ", 1, n or #legendParts) end
    hint:SetText(legendText())
    hint:SetTextColor(T.rgba("muted"))
    local help = CreateFrame("Button", nil, body)
    help:SetSize(16, 16)
    help:SetPoint("LEFT", hint, "LEFT", 0, 0) -- placed after the text by placeRight
    help.tex = help:CreateTexture(nil, "ARTWORK")
    help.tex:SetAllPoints()
    help.tex:SetTexture("Interface\\FriendsFrame\\InformationIcon")
    help:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(ns.L["Moving around the tree"])
        for _, line in ipairs({
            ns.L["Drag: pan"], ns.L["Wheel: zoom"], ns.L["Shift+wheel: sideways"], ns.L["Ctrl+wheel: vertical"],
            ns.L["Click a quest: its details"], ns.L["Right-click a quest: more options"],
        }) do
            GameTooltip:AddLine(line, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    help:SetScript("OnLeave", GameTooltip_Hide)
    frame.treeHelp, frame.treeLegend = help, hint
    -- the "i" right after the legend's text (or at its end, when the text is cut)
    -- as many of the legend's states as fit whole (never one cut in half), then the "i"
    function frame.placeHelp()
        local room = (hint:GetWidth() or 0) - 24
        local measure = hint.GetUnboundedStringWidth or hint.GetStringWidth
        local n = #legendParts
        hint:SetText(legendText(n))
        while n > 1 and room > 0 and (measure(hint) or 0) > room do
            n = n - 1
            hint:SetText(legendText(n))
        end
        help:ClearAllPoints()
        help:SetPoint("LEFT", hint, "LEFT", math.min(measure(hint) or 0, math.max(0, room)) + 8, 0)
    end
    W.hint, W.help = hint, help
end

-- The left column's list, with the views on top
local function buildSideList(W)
    local body = W.body
    local listScroll = CreateFrame("ScrollFrame", nil, body, "UIPanelScrollFrameTemplate")
    listScroll:SetPoint("TOPLEFT", 14, -LIST_TOP)
    listScroll:SetPoint("BOTTOMLEFT", 14, 18)
    frame.listTop = LIST_TOP
    listScroll:SetWidth(sideW() - 22)
    frame.listChild = CreateFrame("Frame", nil, listScroll)
    frame.listChild:SetSize(sideW() - 26, 1)
    listScroll:SetScrollChild(frame.listChild)
    frame.listScroll = listScroll
    -- the bar hides by itself; the room it leaves goes to the main area through refreshList (sideScrolls)
    ns.AutoScrollBar(listScroll, function() end)

    -- The views, first in the side panel; they open the table in the main area (the search with its form, or
    -- the quests you carry in your log). The open one gets a gold bar on its left; each counts its quests.
    local function sideButton(kind, icon, label)
        local b = CreateFrame("Button", nil, frame.listChild, "BackdropTemplate")
        b.kind, b.title = kind, label
        b:SetHeight(NAV_H)
        T.Style(b, "slate", false)
        b:SetBackdropColor(0, 0, 0, 0)
        b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
        b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
        b.mark = b:CreateTexture(nil, "ARTWORK")
        b.mark:SetPoint("TOPLEFT")
        b.mark:SetPoint("BOTTOMLEFT")
        b.mark:SetWidth(3)
        b.mark:SetColorTexture(T.rgba("gold"))
        addSelection(b)
        local tex = b:CreateTexture(nil, "ARTWORK")
        tex:SetSize(16, 16)
        tex:SetTexture(icon)
        -- the magnifier is white: in ink, like the writing around it
        if kind == "search" then tex:SetVertexColor(T.rgba("ink")) end
        local text = T.Text(b, "heading", "ink")
        text:SetPoint("LEFT", tex, "RIGHT", 7, 0)
        text:SetText(label)
        b.tex, b.text = tex, text
        -- the count: a plain number on the right, as the game's own lists show theirs
        b.badge = CreateFrame("Frame", nil, b)
        b.badge:SetSize(20, 15)
        b.badge:SetPoint("RIGHT", -8, 0)
        b.badge.text = T.Text(b.badge, "small", "muted")
        b.badge.text:SetPoint("RIGHT", 0, 0)
        b.badge:Hide()
        b:SetScript("OnClick", function() ns.UI_SetSearchMode(true, kind) end)
        b:SetScript("OnEnter", showSideTooltip)
        b:SetScript("OnLeave", GameTooltip_Hide)
        searchButtons[#searchButtons + 1] = b
    end
    sideButton("search", "Interface\\Common\\UI-Searchbox-Icon", ns.L["Search quests..."])
    sideButton("log", "Interface\\GossipFrame\\ActiveQuestIcon", ns.L["Quest Log"])
    sideButton("tracked", "Interface\\GossipFrame\\AvailableQuestIcon", ns.L["Tracked Quests"])
    sideButton("saved", "Interface\\Icons\\INV_Misc_Book_09", ns.L["Saved Quests"])
    sideButton("turnin", "Interface\\RaidFrame\\ReadyCheck-Ready", ns.L["Quests to Turn In"])
    W.listScroll = listScroll
end

-- The tabs under the window
local function buildTabs(W)
    local body = W.body
    -- The views as tabs under the window, as the game's own windows have them (Character, Collections...): the
    -- quest chains, then the tables. The open one is raised; the tables' tabs count their quests.
    local TABS = {
        { kind = "chains", label = ns.L["Quest Chains"] },
        { kind = "log", label = ns.L["Quest Log"] },
        { kind = "tracked", label = ns.L["Tracked"] },
        { kind = "turnin", label = ns.L["To Turn In"] },
        { kind = "saved", label = ns.L["Saved"] },
        { kind = "search", label = ns.L["Search"] },
    }
    frame.tabs = {}
    local function paintTab(tab, on)
        if tab.native then
            local fn = on and _G.PanelTemplates_SelectTab or _G.PanelTemplates_DeselectTab
            if fn then pcall(fn, tab) end
        else
            tab:SetBackdropColor(on and 0.16 or 0.05, on and 0.13 or 0.05, on and 0.06 or 0.05, 0.95)
            tab:SetBackdropBorderColor(T.rgba(on and "gold" or "edge"))
            local fs = tab:GetFontString()
            if fs then fs:SetTextColor(T.rgba(on and "goldLight" or "gold")) end
        end
    end
    for i, spec in ipairs(TABS) do
        local tab, native = T.TryTemplate("Button", "EmberwakeChainsFrameTab" .. i, body, "PanelTabButtonTemplate", "BackdropTemplate")
        tab.native, tab.kind, tab.label = native, spec.kind, spec.label
        if not native then
            tab:SetBackdrop(T.TOOLTIP_BACKDROP)
            tab:SetHeight(26)
            local fs = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            tab:SetFontString(fs)
            fs:SetPoint("CENTER", 0, 1)
        end
        tab:SetID(i)
        if i == 1 then
            tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, native and 2 or 0)
        else
            tab:SetPoint("LEFT", frame.tabs[i - 1], "RIGHT", native and -6 or 2, 0)
        end
        tab:SetScript("OnClick", function(self)
            if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then pcall(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_TAB) end
            if self.kind == "chains" then
                ns.UI_SetSearchMode(false)
            else
                ns.UI_SetSearchMode(true, self.kind)
            end
        end)
        frame.tabs[i] = tab
    end
    -- labels (with the counts), widths and which one is up; called with each refresh of the side panel
    function frame.updateTabs(counts)
        local open = searchMode and ns.Search_Mode() or "chains"
        if open == "entry" then open = "chains" end
        for _, tab in ipairs(frame.tabs) do
            local n = counts and counts[tab.kind]
            tab:SetText(n and n > 0 and ("%s (%d)"):format(tab.label, n) or tab.label)
            if tab.native and _G.PanelTemplates_TabResize then pcall(_G.PanelTemplates_TabResize, tab, 0) end
            -- never narrower than its words (the template's own sizing can leave them cut)
            local fs = tab:GetFontString()
            local need = (fs and fs:GetStringWidth() or 60) + (tab.native and 40 or 24)
            if (tab:GetWidth() or 0) < need then tab:SetWidth(math.max(70, need)) end
            paintTab(tab, tab.kind == open)
        end
    end
end

-- The zone filter, the strip's button and the table
local function buildSideTools(W)
    local body = W.body
    local top = CONTENT_TOP
    -- the catalogue's mini filter: by name, in every section at once (34 zones are a long scroll)
    zoneBox = T.CreateSearchBox(frame.listChild, 180, ns.L["Filter zone..."])
    zoneBox:HookScript("OnTextChanged", function(self)
        local text = fold(strtrim(self:GetText() or ""))
        if text == zoneFilter then return end
        zoneFilter = text
        frame.listScroll:SetVerticalScroll(0)
        refreshList()
    end)
    frame.zoneFilter = zoneBox

    -- collapsed, the first row of the strip expands the panel back (a double arrow, its name in the tooltip)
    sideToggle = CreateFrame("Button", nil, frame.listChild)
    sideToggle:SetHeight(TOGGLE_H)
    -- (1.4.12) the game's round page arrow in the middle of the row, as the button that collapsed the panel
    do
        local arrow = T.CreateArrowButton(sideToggle, "next", 24)
        arrow:SetPoint("CENTER")
        arrow:EnableMouse(false)
        sideToggle.arrow = arrow
    end
    sideToggle:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    sideToggle:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
    sideToggle:SetScript("OnClick", function() ns.UI_SetSideCollapsed(false) end)
    sideToggle:SetScript("OnEnter", showSideTooltip)
    sideToggle:SetScript("OnLeave", GameTooltip_Hide)

    frame.searchPanel = ns.Search_Create(body)
    -- the table: under the title in the search and log views; under the tree's toolbar in an entry's List view
    function frame.placeSearchPanel()
        frame.searchPanel:ClearAllPoints()
        -- (1.4.12) clear of the window's edges: the title and "Group by" no longer touch them
        frame.searchPanel:SetPoint("TOPLEFT", mainLeft(), -((not searchMode and listMode()) and (ns.TREE_TOP or top) or (top + 4)))
        frame.searchPanel:SetPoint("BOTTOMRIGHT", -(16 + drawerInset()), 30)
    end
    frame.placeSearchPanel()
end

-- The tree's view, with Back and Pin over it
local function buildTree(W)
    local body = W.body
    local treeScroll = CreateFrame("ScrollFrame", nil, body, "UIPanelScrollFrameTemplate")
    treeScroll:SetPoint("TOPLEFT", treeLeft(), -ns.TREE_TOP)
    treeScroll:SetPoint("BOTTOMRIGHT", -32, 30)
    holder = CreateFrame("Frame", nil, treeScroll)
    holder:SetSize(1, 1)
    mainTreeView = ns.NewTreeView(holder, {
        -- a click on a node: enters its chain if it has one, toggles its details, scrolls it into view
        onClick = function(quest)
            local entered = ns.UI_EnterChain(quest)
            ns.Detail_Toggle(quest)
            ns.UI_Refresh()
            if entered and frame.scrollToQuest then frame.scrollToQuest(quest.id) end
        end,
        -- dragging a node pans the view, same as dragging the background
        onDragStart = function() if frame.startPan then frame.startPan() end end,
        onDragStop = function() if frame.stopPan then frame.stopPan() end end,
        wholeChainLit = function() return focusChain end,
    })
    canvas, nodePos = mainTreeView.canvas, mainTreeView.nodePos
    canvas:SetPoint("TOPLEFT")
    canvas:SetSize(1, 1)
    treeScroll:SetScrollChild(holder)
    frame.treeScroll = treeScroll
    -- behind the tree, still as it scrolls and zooms: the runic sigil over a dark veil (the same as behind the tables)
    frame.treeSigil = T.SigilBackground(treeScroll)
    -- and over that, faded like an old chart, the map of the entry's zone or dungeon (when the client has one)
    frame.treeMap = T.MapBackdrop(treeScroll)

    -- the chain view's way back to the whole tree: in the toolbar, after the filters (never over the tree)
    local back = T.CreateGhostButton(body, ns.L["Back to all quests"], 150, 24)
    do
        local fs = back:GetFontString()
        if fs then fs:SetPoint("LEFT", 18, 0) end
        T.SetGlyph(back, "chevronLeft", "LEFT", 10, 0)
    end
    back:SetScript("OnClick", function() ns.UI_LeaveChain() end)
    back:Hide()
    frame.chainBack = back

    -- beside it, in the chain view: pins the chain into its own small floating window (PinnedChains.lua)
    local pin = T.CreateGhostButton(body, ns.L["Pin"], 80, 24)
    pin:SetScript("OnClick", function()
        local d, cur = ns.entries[selectedId], ns.Detail_Current()
        if d and cur then
            ns.Pin_Toggle(d.id, cur.id)
            ns.UI_Refresh() -- the button's label (Pin/Unpin) follows
        end
    end)
    pin:Hide()
    frame.pinButton = pin
    ns.Detail_Create(body, treeScroll, treeLeft(), frame.searchPanel)
    -- the tree's scroll bar only when it is taller than the view (the canvas is scaled by the zoom, which the
    -- client's own scroll range ignores)
    treeBarUpdate = ns.AutoScrollBar(treeScroll, function(has)
        ns.TREE_RIGHT = has and 32 or 8
        treeScroll:SetPoint("BOTTOMRIGHT", -(ns.TREE_RIGHT + drawerInset()), 30)
        ns.Detail_Layout()
    end, function()
        -- (1.4.12) no scroll bar: the tree moves freely by dragging (and the wheel with Shift / Ctrl)
        return false
    end)
    W.treeScroll = treeScroll
end

-- Places everything by the window's size and what is open
local function buildLayout(W)
    local body, listScroll, treeScroll, sideBg, sideLine, collapseButton = W.body, W.listScroll, W.treeScroll, W.sideBg, W.sideLine, W.collapseButton
    local placeSide, toolbarItems, filterSummary, progress, hint, help = W.placeSide, W.toolbarItems, W.filterSummary, W.progress, W.hint, W.help
    local top = CONTENT_TOP
    -- filters in rows by width; the tree starts under the last row
    local function layoutToolbar()
        local toolbarLeft = mainLeft()
        -- search, filters and Tree | List in the header bar, after the portrait (Emberwake 1.4.12: they used to be
        -- rows of their own over the tree)
        -- (1.4.12) everything in this row 24 high on one centre line, 10 apart, clear of the portrait
        local x, y = MEDALLION + 16, -(TITLE_H + math.floor((BAR_H - TITLE_H - 24) / 2))
        ns.HEADER_TOOL_X, ns.HEADER_TOOL_Y = x, y -- the tables' search and filters go in the same place
        local lastRight = x
        for _, it in ipairs(toolbarItems) do
            local f = it.frame
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", body, "TOPLEFT", x, y - (it.dy or 0))
            if f:IsShown() then lastRight = x + it.w end
            x = x + it.w + 10
        end
        -- the character's progress fills what is left before the controls on the right (at most 260)
        local room = (frame:GetWidth() or 0) - lastRight - 24 - 112
        progress:SetWidth(math.max(1, math.min(260, room)))
        frame.updateProgress()
        -- the banner of the entry: its icon and name, the levels and done; under it a line of the filters on
        local h = 0
        if W.summaryOn then
            filterSummary:ClearAllPoints()
            filterSummary:SetPoint("TOPLEFT", body, "TOPLEFT", toolbarLeft + 2, -(top + ns.BANNER_H + 2))
            filterSummary:SetPoint("RIGHT", body, "RIGHT", -(32 + drawerInset()), 0)
            h = 18
        end
        ns.TREE_TOP = top + ns.BANNER_H + 4 + h
        treeScroll:SetPoint("TOPLEFT", treeLeft(), -ns.TREE_TOP)
        frame.placeSearchPanel()
        ns.Detail_Layout()
    end
    layoutToolbar()
    frame:HookScript("OnSizeChanged", layoutToolbar)
    frame.layoutToolbar = layoutToolbar

    -- what ends at the right edge of the main area: the title, the hint and the toolbar's rows
    local function placeRight()
        local right = -(16 + drawerInset())
        local x = mainLeft()
        local icon = frame.bannerIcon
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", body, "TOPLEFT", x + 2, -(top + 3))
        if icon.hasIcon ~= false then x = x + 40 end -- (not IsShown: the search hides it, and the title stays put)
        -- Back and Pin on the banner's right, in the chain view
        frame.pinButton:ClearAllPoints()
        frame.pinButton:SetPoint("TOPRIGHT", body, "TOPRIGHT", right, -(top + 5))
        frame.chainBack:ClearAllPoints()
        frame.chainBack:SetPoint("RIGHT", frame.pinButton, "LEFT", -6, 0)
        local textRight = frame.chainBack:IsShown() and (right - 250) or right
        frame.header:ClearAllPoints()
        frame.header:SetPoint("TOPLEFT", body, "TOPLEFT", x, -(top + 2))
        frame.header:SetPoint("RIGHT", body, "RIGHT", textRight, 0)
        frame.headerStats:ClearAllPoints()
        frame.headerStats:SetPoint("TOPLEFT", body, "TOPLEFT", x, -(top + 22))
        frame.headerStats:SetPoint("RIGHT", body, "RIGHT", textRight, 0)
        frame.headerBand:ClearAllPoints()
        frame.headerBand:SetPoint("TOPLEFT", body, "TOPLEFT", mainLeft() - 4, -(top - 4))
        frame.headerBand:SetPoint("TOPRIGHT", body, "TOPRIGHT", right + 6, -(top - 4))
        frame.headerLine:ClearAllPoints()
        frame.headerLine:SetPoint("TOPLEFT", body, "TOPLEFT", mainLeft() - 4, -(top + ns.BANNER_H - 2))
        frame.headerLine:SetPoint("RIGHT", body, "RIGHT", right + 6, 0)
        hint:ClearAllPoints()
        hint:SetPoint("BOTTOMLEFT", mainLeft(), 11)
        if frame.zoomBar then
            hint:SetPoint("RIGHT", frame.zoomBar, "LEFT", -30, 0)
        else
            hint:SetPoint("BOTTOMRIGHT", -(26 + drawerInset()), 11)
        end
        frame.placeHelp()
    end

    W.placeRight = placeRight

    -- everything that starts where the side panel ends moves with it when it collapses or expands
    function ns.UI_ApplySideWidth()
        -- the zones only when the left column holds them; its background and edge also behind the quest's details
        local col = ns.UI_LeftColumn()
        listScroll:SetShown(col == "side")
        sideBg:SetShown(col == "side")
        sideLine:SetShown(col ~= "none")
        collapseButton:SetShown(col == "side" and not (ns.char and ns.char.sideCollapsed))
        placeSide()
        placeRight()
        listScroll:SetWidth(sideW() - 22)
        frame.listChild:SetWidth(sideW() - 26)
        frame.placeSearchPanel()
        ns.Detail_SetOffset(treeLeft())
        layoutToolbar()
    end

    -- the quest drawer opened or closed (or was maximized): the main area ends where it starts
    function ns.UI_DrawerChanged()
        placeRight()
        layoutToolbar()
    end

    -- what is hidden while the search is open
    treeWidgets = { frame.header, frame.headerStats, frame.headerLine, frame.headerBand, frame.bannerIcon, searchBox, hint, help, treeScroll }
    frame.headerBand.keepInList, frame.bannerIcon.keepInList = true, true
    treeWidgets[#treeWidgets + 1] = frame.filtersButton
    treeWidgets[#treeWidgets + 1] = frame.viewSwitch
    treeWidgets[#treeWidgets + 1] = frame.filterSummary
    frame.filterSummary.keepInList = true
    -- hidden with the tree on the whole screen: the hint and the Tree | List switch (it is always the tree there)
    hint.hideFull, help.hideFull, frame.viewSwitch.hideFull = true, true, true
    -- kept in the List view: the title, the search box, the filters and the Tree | List switch
    frame.headerStats.keepInList, frame.headerLine.keepInList = true, true
    frame.header.keepInList, searchBox.keepInList, frame.filtersButton.keepInList, frame.viewSwitch.keepInList = true, true, true, true
end

-- Zooming and scrolling to a quest
local function buildZoom(W)
    local treeScroll = W.treeScroll
    -- Tree zoom: the canvas is scaled; saved with the settings.
    local zoom = math.max(ZOOM_MIN, math.min(ZOOM_MAX, ns.char.zoom or 1))
    canvas:SetScale(zoom)
    mainTreeView:SetZoom(zoom)
    syncHolder()
    -- the nodes' text follows the zoom (see COMPACT_ZOOM)
    local function setNodeZoom(z, now) mainTreeView:SetZoom(z, now) end

    local function maxScroll(self)
        return math.max(0, holder:GetWidth() - self:GetWidth()), math.max(0, holder:GetHeight() - self:GetHeight())
    end
    local function scrollTo(self, x, y)
        local maxX, maxY = maxScroll(self)
        self:SetHorizontalScroll(math.max(0, math.min(x, maxX)))
        self:SetVerticalScroll(math.max(0, math.min(y, maxY)))
    end

    local function showZoom()
        local zoomLabel = W.zoomLabel -- the zoom controls' "100%" (buildZoomBar)
        if zoomLabel then -- (1.4.12) a plain 0-100 scale: all the way out 0 %, all the way in 100 %
            zoomLabel:SetText(("%d%%"):format(math.floor((zoom - ZOOM_MIN) / (ZOOM_MAX - ZOOM_MIN) * 100 + 0.5))) end
    end

    function ns.UI_SetZoom(z)
        zoom = math.max(ZOOM_MIN, math.min(ZOOM_MAX, z))
        ns.char.zoom = zoom
        canvas:SetScale(zoom)
        setNodeZoom(zoom)
        syncHolder()
        treeBarUpdate()
        scrollTo(treeScroll, ns.TREE_HOME_X or 0, ns.TREE_HOME_Y or 0)
        showZoom()
    end

    -- centers a tree quest in the view (search results). (1.5.33) Exactly: it measures where the quest's button really
    -- is on screen against the middle of the view and scrolls by the difference, and does that again for a moment
    -- after (the next frames, a new scroll range, the view resized by the details panel), since the scroll frame takes
    -- the tree's new size a frame late and used to cut the scroll short. A drag or the wheel ends it.
    local function centerNow(id)
        local b
        for _, nb in ipairs(mainTreeView.nodeButtons or {}) do
            if nb.quest and nb.quest.id == id and nb:IsShown() then b = nb break end
        end
        local x, y = treeScroll:GetHorizontalScroll(), treeScroll:GetVerticalScroll()
        local bx, by, vx, vy
        if b then
            local ok
            ok, bx, by = pcall(b.GetCenter, b)
            if not ok then bx = nil end
            ok, vx, vy = pcall(treeScroll.GetCenter, treeScroll)
            if not ok then vx = nil end
        end
        if type(bx) == "number" and type(by) == "number" and type(vx) == "number" and type(vy) == "number" then
            local bs, vs = b:GetEffectiveScale(), treeScroll:GetEffectiveScale()
            scrollTo(treeScroll, x + (bx * bs - vx * vs) / vs, y - (by * bs - vy * vs) / vs)
        else
            local p = nodePos[id]
            if not p then return end
            local cx, cy = offX + (p.x + NODE_W / 2) * zoom, offY + (p.y + NODE_H / 2) * zoom
            scrollTo(treeScroll, cx - treeScroll:GetWidth() / 2, cy - treeScroll:GetHeight() / 2)
        end
    end
    local function centerPending()
        local c = treeScroll.centerTarget
        if not c then return end
        if GetTime and GetTime() - c[2] > 0.6 then treeScroll.centerTarget = nil return end
        centerNow(c[1])
    end
    function frame.scrollToQuest(id)
        if not nodePos[id] then return end
        treeScroll.zoomTarget = nil
        treeScroll.centerTarget = { id, GetTime and GetTime() or 0 }
        centerNow(id)
        if C_Timer then
            C_Timer.After(0, centerPending)
            C_Timer.After(0.1, centerPending)
            C_Timer.After(0.3, centerPending)
        end
    end
    treeScroll:HookScript("OnScrollRangeChanged", centerPending)
    treeScroll:HookScript("OnSizeChanged", function() if C_Timer then C_Timer.After(0, centerPending) end end)

    -- Zooms to `newZoom` keeping the point at (cx, cy) of the view where it is. (1.5.5) Smoothly: the zoom glides there
    -- in a short animation (a wheel turned on during it heads further). While it glides only the canvas' scale and the
    -- scroll change, cheap; the cards' text, edges and the links are fitted once, when it comes to rest.
    -- (1.5.7) the glide eases toward its goal every frame (a little more of what is left each time), so wheel turns in
    -- a row flow into one another instead of each starting over; ZOOM_EASE: how fast (most of the way in ~0.2 s)
    local ZOOM_EASE = 14
    local glide -- { to, cx, cy, contentX, contentY } while gliding
    local glider = CreateFrame("Frame")
    local function placeZoom(z, cx, cy, contentX, contentY)
        zoom = z
        ns.char.zoom = zoom
        canvas:SetScale(zoom)
        syncHolder()
        -- the scroll frame learns the new size of what it scrolls only later: told now, and the spot set again as soon
        -- as it has (OnScrollRangeChanged), else the scroll got cut to the old size and the zoom drifted off the cursor
        if treeScroll.UpdateScrollChildRect then pcall(treeScroll.UpdateScrollChildRect, treeScroll) end
        local tx, ty = offX + contentX * zoom - cx, offY + contentY * zoom - cy
        treeScroll.zoomTarget = { tx, ty, GetTime and GetTime() or 0 }
        scrollTo(treeScroll, tx, ty)
    end
    local function zoomRest()
        setNodeZoom(zoom, true)
        treeBarUpdate()
        showZoom()
        local t = treeScroll.zoomTarget
        if t then scrollTo(treeScroll, t[1], t[2]) end
    end
    glider:Hide()
    glider:SetScript("OnUpdate", function(self, elapsed)
        local g = glide
        if not g then self:Hide() return end
        local f = 1 - math.exp(-(elapsed or 0.016) * ZOOM_EASE)
        local left = math.log(g.to / zoom)
        local k = math.abs(left) < 0.003 and 1 or 0
        placeZoom(k == 1 and g.to or zoom * math.exp(left * f), g.cx, g.cy, g.contentX, g.contentY)
        mainTreeView:GlideText(zoom) -- (1.5.6) the titles grow and shrink along
        showZoom()
        if k >= 1 then
            glide = nil
            self:Hide()
            zoomRest()
        end
    end)
    local function zoomAt(newZoom, cx, cy)
        newZoom = math.max(ZOOM_MIN, math.min(ZOOM_MAX, newZoom))
        if newZoom == (glide and glide.to or zoom) then return end
        local x, y = treeScroll:GetHorizontalScroll(), treeScroll:GetVerticalScroll()
        -- the point of the tree under (cx, cy), in the canvas' own units (the centering margin left out)
        local contentX, contentY = (x + cx - offX) / zoom, (y + cy - offY) / zoom
        if not (C_Timer and GetTime) then -- (no clock: straight there)
            placeZoom(newZoom, cx, cy, contentX, contentY)
            zoomRest()
            return
        end
        glide = { to = newZoom, cx = cx, cy = cy, contentX = contentX, contentY = contentY }
        glider:Show()
    end
    -- where a wheel turn or a zoom button heads from: the end of the glide under way, else the zoom now
    local function zoomGoal() return glide and glide.to or zoom end
    local function zoomAtCenter(newZoom)
        zoomAt(newZoom, (treeScroll:GetWidth() or 0) / 2, (treeScroll:GetHeight() or 0) / 2)
    end

    -- Wheel: zoom, centered on the cursor (the point under the cursor doesn't move). Shift+wheel: scrolls
    -- sideways; Ctrl+wheel: scrolls vertically. Drag the background to move the view.
    treeScroll:HookScript("OnScrollRangeChanged", function(self)
        local t = self.zoomTarget
        if t then
            self.zoomTarget = nil
            if not GetTime or GetTime() - t[3] < 0.5 then scrollTo(self, t[1], t[2]) end
        end
    end)
    treeScroll:SetScript("OnMouseWheel", function(self, delta)
        self.centerTarget = nil
        local x, y = self:GetHorizontalScroll(), self:GetVerticalScroll()
        if IsShiftKeyDown() then
            scrollTo(self, x - delta * 60, y)
        elseif IsControlKeyDown() then
            scrollTo(self, x, y - delta * 60)
        else
            local px, py = GetCursorPosition()
            local scale = self:GetEffectiveScale()
            zoomAt(zoomGoal() * (delta > 0 and ZOOM_STEP or 1 / ZOOM_STEP),
                px / scale - (self:GetLeft() or 0), (self:GetTop() or 0) - py / scale)
        end
    end)

    -- "Center on my current quest": the focused quest (opening its tree if it is another one), else a quest of this
    -- tree that is in the log, else the one whose details are open.
    local function centerOnCurrent()
        local id = ns.Focus_Quest()
        if id and nodePos[id] then frame.scrollToQuest(id) return end
        local def = id and ns.FindQuestDef(id)
        if def and ns.entries[def.entryId] then
            ns.UI_OpenQuest(def.entryId, def.id)
            return
        end
        local ids = {}
        for qid in pairs(nodePos) do
            if C_QuestLog.IsOnQuest(qid) then ids[#ids + 1] = qid end
        end
        table.sort(ids)
        if ids[1] then frame.scrollToQuest(ids[1]) return end
        local cur = ns.Detail_Current()
        if cur and nodePos[cur.id] then frame.scrollToQuest(cur.id) end
    end

    W.scrollTo, W.showZoom, W.zoomGoal, W.zoomAtCenter, W.centerOnCurrent = scrollTo, showZoom, zoomGoal, zoomAtCenter, centerOnCurrent
end

-- The zoom controls under the tree
local function buildZoomBar(W)
    local body, treeScroll, placeRight = W.body, W.treeScroll, W.placeRight
    local showZoom, zoomGoal, zoomAtCenter, centerOnCurrent = W.showZoom, W.zoomGoal, W.zoomAtCenter, W.centerOnCurrent
    -- Zoom controls in the tree's bottom-right corner: center, -, the zoom (a click goes back to 100 %), +.
    -- under the tree's bottom-right corner, beside the legend (over the tree it covered quests)
    -- (1.4.12) one row of matching ember plates, evenly spaced: no box round them (a box in a box), the zoom
    -- in its own plate in the middle
    local zoomBar = CreateFrame("Frame", nil, body)
    local TOOL, GAP, ZW = 24, 4, 54
    zoomBar:SetSize(4 * TOOL + ZW + 4 * GAP, TOOL)
    zoomBar:SetPoint("TOPRIGHT", treeScroll, "BOTTOMRIGHT", -14, -3) -- clear of the resize grip
    zoomBar:SetFrameLevel(treeScroll:GetFrameLevel() + 20)
    local centerButton = T.CreateToolButton(zoomBar, "center", TOOL, ns.L["Center on my current quest"],
        { file = "Interface\\GossipFrame\\AvailableQuestIcon", inset = 12 })
    centerButton:SetPoint("LEFT", 0, 0)
    centerButton:SetScript("OnClick", centerOnCurrent)
    local zoomOut = T.CreateToolButton(zoomBar, "minusBold", TOOL, ns.L["Zoom out"],
        { atlas = { "common-icon-zoomout" }, inset = 10 })
    zoomOut:SetPoint("LEFT", centerButton, "RIGHT", GAP, 0)
    zoomOut:SetScript("OnClick", function() zoomAtCenter(zoomGoal() / ZOOM_STEP) end)
    local zoomReset = T.CreateGhostButton(zoomBar, "", ZW, TOOL)
    zoomReset:SetPoint("LEFT", zoomOut, "RIGHT", GAP, 0)
    local zoomLabel = zoomReset:GetFontString()
    W.zoomLabel = zoomLabel
    T.Font(zoomLabel, "data")
    zoomReset:SetScript("OnClick", function() zoomAtCenter(1) end)
    zoomReset:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(ns.L["Reset zoom"])
        GameTooltip:Show()
    end)
    zoomReset:HookScript("OnLeave", function() GameTooltip_Hide() end)
    local zoomIn = T.CreateToolButton(zoomBar, "plusBold", TOOL, ns.L["Zoom in"],
        { atlas = { "common-icon-zoomin" }, inset = 10 })
    zoomIn:SetPoint("LEFT", zoomReset, "RIGHT", GAP, 0)
    zoomIn:SetScript("OnClick", function() zoomAtCenter(zoomGoal() * ZOOM_STEP) end)
    -- the tree on the whole screen (and back)
    local fullButton = T.CreateToolButton(zoomBar, "expand", TOOL, function()
        return fullscreen and ns.L["Exit full screen"] or ns.L["Full-screen tree"]
    end)
    fullButton:SetPoint("LEFT", zoomIn, "RIGHT", GAP, 0)
    fullButton:SetScript("OnClick", function() ns.UI_SetTreeFullscreen(not fullscreen) end)
    frame.fullButton = fullButton
    treeScroll:HookScript("OnSizeChanged", syncHolder) -- a smaller or bigger view centers the tree again
    frame.zoomBar, frame.centerOnCurrent = zoomBar, centerOnCurrent
    treeWidgets[#treeWidgets + 1] = zoomBar
    placeRight() -- the legend now ends at the zoom controls
    showZoom()
end

-- Dragging the tree
local function buildPan(W)
    local treeScroll, scrollTo = W.treeScroll, W.scrollTo
    -- Drag with the left button to move the view: from the background, or from a quest (frame.startPan; a press that
    -- moves is a drag, one that doesn't is the quest's click).
    local dragger = CreateFrame("Frame", nil, treeScroll)
    dragger:Hide()
    dragger:SetScript("OnUpdate", function(self)
        local cx, cy = GetCursorPosition()
        local scale = treeScroll:GetEffectiveScale()
        scrollTo(treeScroll,
            self.startH - (cx - self.startX) / scale,
            self.startV + (cy - self.startY) / scale)
    end)
    treeScroll:EnableMouse(true)
    treeScroll:RegisterForDrag("LeftButton")
    function frame.startPan()
        treeScroll.centerTarget = nil
        dragger.startX, dragger.startY = GetCursorPosition()
        dragger.startH, dragger.startV = treeScroll:GetHorizontalScroll(), treeScroll:GetVerticalScroll()
        dragger:Show()
    end
    function frame.stopPan() dragger:Hide() end
    treeScroll:SetScript("OnDragStart", frame.startPan)
    treeScroll:SetScript("OnDragStop", frame.stopPan)
    treeScroll:SetScript("OnHide", function() dragger:Hide() end)

    emptyText = canvas:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("TOPLEFT", 20, -20)
    emptyText:SetText(ns.L["No quest data yet."])
end

-- What the window shows when it opens
local function buildOnShow()
    frame:SetScript("OnShow", function()
        selectedId = selectedId or ns.char.selected
        if not ns.entries[selectedId] then
            local first = entriesOf(ns.categories[1].id)[1] or ns.entryList[1]
            selectedId = first and first.id
        end
        if not listInitialized then
            listInitialized = true
            local cur = ns.entries[selectedId]
            for k in pairs(expandedCat) do expandedCat[k] = nil end
            local saved, savedCat = ns.char.categories, ns.char.category
            if type(saved) == "table" then
                for id in pairs(saved) do expandedCat[id] = true end
            elseif savedCat ~= nil then
                if savedCat then expandedCat[savedCat] = true end
            else
                expandedCat[(cur and cur.category) or ns.categories[1].id] = true
            end
        end
        -- Preferences -> "Always open on the Quest Log": every time it opens. Otherwise, the first time in
        -- a session it comes back to the view it was left on (later, the window is just as it was hidden).
        if ns.char.openOnQuestLog then
            ns.Detail_Hide()
            searchMode = true
            ns.Search_SetMode("log")
        elseif not viewRestored and (ns.char.view == "log" or ns.char.view == "search" or ns.char.view == "tracked"
            or ns.char.view == "saved" or ns.char.view == "turnin") then
            searchMode = true
            ns.Search_SetMode(ns.char.view)
        end
        viewRestored = true
        ns.UI_Refresh()
        frame.placeHelp() -- the legend's "i" goes after its text, now that the text has a width
    end)
end

local function createFrame()
    -- Our own frame ("Cartographic Codex"): obsidian, a fine gold frame, a header bar with the compass medallion
    -- The game's own window (PortraitFrameTemplate: metal edge, title strip, round portrait, close button); a plain
    -- frame with a dialog edge where the client lacks the template.
    local native
    frame, native = T.TryTemplate("Frame", "EmberwakeChainsFrame", UIParent, "PortraitFrameTemplate", "BackdropTemplate")
    frame.native = native
    ns.CONTENT_TOP = CONTENT_TOP
    ns.TREE_TOP = CONTENT_TOP + 46
    local saved = ns.char.window
    frame:SetSize(saved and math.max(MIN_W, saved.w) or DEFAULT_W, saved and math.max(MIN_H, saved.h) or DEFAULT_H)
    if saved then
        frame:SetPoint(saved.point, UIParent, saved.relPoint, saved.x, saved.y)
    else
        frame:SetPoint("CENTER")
    end
    frame:SetFrameStrata("HIGH")
    -- raised above the other addons' windows when shown or clicked, with all its children: otherwise another
    -- window of the same strata draws its contents over this one's background
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(MIN_W, MIN_H)
    else
        frame:SetMinResize(MIN_W, MIN_H)
    end
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if not fullscreen then self:StartMoving() end -- on the whole screen it stays put
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        saveGeometry()
    end)
    tinsert(UISpecialFrames, "EmberwakeChainsFrame")
    frame:SetScript("OnUpdate", ns.Guard("window update", fadeOnUpdate))
    frame:HookScript("OnHide", function(self)
        self:SetAlpha(baseAlpha()) -- opens at its resting opacity next time
        if clickThrough then setClickThrough(false) end
        openedWithLog = false
        if self.minimized then ns.UI_SetMinimized(false) end -- opens whole next time
        if fullscreen then ns.UI_SetTreeFullscreen(false) end -- and at its own size
    end)
    frame:Hide()

    -- Everything under the header bar lives in `body`, which minimizing hides (the window shrinks to its bar).
    local body = CreateFrame("Frame", nil, frame)
    if native then
        -- inside the template's metal edge
        body:SetPoint("TOPLEFT", 4, 0)
        body:SetPoint("BOTTOMRIGHT", -3, 3)
    else
        body:SetAllPoints()
    end
    frame.body = body

    local W = { native = native, body = body }
    paintGround(W)
    buildFrameParts(W)
    buildHeader(W)
    buildAltsSwitch(W)
    buildProgress(W)
    buildSidePanel(W)
    buildBanner(W)
    buildToolbar(W)
    buildLegend(W)
    buildSideList(W)
    buildTabs(W)
    buildSideTools(W)
    buildTree(W)
    buildLayout(W)
    buildZoom(W)
    buildZoomBar(W)
    buildPan(W)
    buildOnShow()
    ns.UI = frame
end

function ns.UI_Toggle()
    if not frame then createFrame() end
    frame:SetShown(not frame:IsShown())
end

-- Opens the window (if it isn't) on a quest: its tree, with the quest selected and its panel open (CompletaoAPI.ShowQuest).
-- Returns false when the addon doesn't know the quest.
function ns.UI_ShowQuest(questID)
    local def = ns.FindQuestDef(questID)
    if not (def and ns.entries[def.entryId]) then return false end
    if not frame then createFrame() end
    frame:Show()
    ns.UI_OpenQuest(def.entryId, def.id)
    return true
end

-- Opens the window (if it isn't) on the Tracked Quests view (the focus window's right click).
function ns.UI_OpenTracked()
    if not frame then createFrame() end
    frame:Show()
    ns.UI_SetSearchMode(true, "tracked")
end

-- Preferences -> "Sync with Blizzard Quest Log": opening the log (the L key or its button, both through
-- ToggleQuestLog) also opens this window, and if it was opened that way it closes with it. The log can be
-- the classic one (QuestLogFrame) or the map's (QuestMapFrame); checked after the game shows it.
local function questLogShown()
    if QuestLogFrame and QuestLogFrame:IsShown() then return true end
    return QuestMapFrame ~= nil and QuestMapFrame:IsVisible() and true or false
end

local function onQuestLogToggled()
    C_Timer.After(0, function()
        if not (ns.char and ns.char.openWithQuestLog) then return end
        if questLogShown() then
            if not (frame and frame:IsShown()) then
                if not frame then createFrame() end
                frame:Show()
                openedWithLog = true
            end
        elseif openedWithLog and frame then
            frame:Hide()
        end
    end)
end

-- Preferences -> "Sync with Blizzard Quest Log": selecting a quest in the game's log opens it (and its
-- chain) in the tree, when the addon knows it. Only while this window is open.
local function onQuestSelected(questID)
    if not (ns.char and ns.char.openWithQuestLog and frame and frame:IsShown()) then return end
    if ns.QuestSelectMuted() then return end
    local def = questID and ns.FindQuestDef(questID)
    if def and ns.entries[def.entryId] then ns.UI_OpenQuest(def.entryId, def.id) end
end

ns.UI_QuestSelected = onQuestSelected
if QuestMapFrame_ShowQuestDetails then hooksecurefunc("QuestMapFrame_ShowQuestDetails", onQuestSelected) end
-- Whatever the log's UI is, clicking a quest ends up selecting it here (our own selections are flagged).
-- The game's own table: a hook on ns.QuestLog would only see the addon's calls.
if _G.C_QuestLog and _G.C_QuestLog.SetSelectedQuest then
    hooksecurefunc(_G.C_QuestLog, "SetSelectedQuest", function(questID)
        if not ns.quietSelect and questID and questID > 0 then onQuestSelected(questID) end
    end)
end
if QuestLog_SetSelection then
    hooksecurefunc("QuestLog_SetSelection", function(index)
        local info = index and index > 0 and C_QuestLog.GetInfo(index)
        if info and not info.isHeader then onQuestSelected(info.questID) end
    end)
end

ns.UI_QuestLogChanged = onQuestLogToggled
if ToggleQuestLog then hooksecurefunc("ToggleQuestLog", onQuestLogToggled) end
local logFrame = QuestLogFrame or WorldMapFrame
if logFrame then logFrame:HookScript("OnHide", onQuestLogToggled) end

-- (1.5.32) the search box above the tree: every quest, in a list that drops down under it
do

-- (1.5.32) The search box above the tree searches every quest of the addon (every zone, dungeon, raid, class...):
-- while you type, a list of matching quests drops down under it (icon, title, level, where it is). A click on one, or
-- Enter on the one lit (arrow keys move it), opens its tree with the quest picked in its chain (ns.UI_OpenQuest).
-- ns.QuickSearch_Attach(box) is called for the toolbar box (above, in createFrame); the box no longer filters the tree itself.

local MAX_ROWS, ROW_H, LIST_W, MIN_CHARS = 12, 22, 420, 2

-- the quests meant for this character, once each (as the Search tab has them), with their lowercase titles
local candidates, candidatesKey
local function allQuests()
    local key = #ns.entryList .. ":" .. tostring(ns.char and ns.char.filters and ns.char.filters.otherFaction)
    if candidates and candidatesKey == key then return candidates end
    candidates, candidatesKey = {}, key
    local seen = {}
    for _, d in ipairs(ns.entryList) do
        for _, q in ipairs(d.quests or {}) do
            if not seen[q.id] then
                seen[q.id] = true
                local ok, visible = pcall(ns.QuestVisible, q, nil)
                if not ok or visible then candidates[#candidates + 1] = { q = q, d = d } end
            end
        end
    end
    return candidates
end

local lowerTitles = {}
local function lowerTitle(q)
    local t = lowerTitles[q.id]
    if t then return t end
    local live = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(q.id)
    if live and live ~= "" then
        lowerTitles[q.id] = live:lower()
        return lowerTitles[q.id]
    end
    return (q.name or ""):lower()
end

-- the quests whose title holds `needle`: the ones that start with it first, then by level
local function find(needle)
    local found = {}
    for _, c in ipairs(allQuests()) do
        local title = lowerTitle(c.q)
        local at = title:find(needle, 1, true)
        if not at and c.q.name then at = c.q.name:lower():find(needle, 1, true) end
        if at then found[#found + 1] = { q = c.q, d = c.d, starts = at == 1 } end
    end
    table.sort(found, function(a, b)
        if a.starts ~= b.starts then return a.starts end
        local la, lb = a.q.level or a.q.minLevel or 0, b.q.level or b.q.minLevel or 0
        if la ~= lb then return la < lb end
        return (a.q.name or "") < (b.q.name or "")
    end)
    return found
end

local function statusIcon(q)
    local ok, status = pcall(ns.QuestStatus, q)
    if not ok then return "available" end
    if status == "active" and ns.IsReadyToTurnIn and ns.IsReadyToTurnIn(q.id) then return "ready" end
    local looks = ns.TREE_LOOKS or {}
    return looks[status] and looks[status].icon or "available"
end

function ns.QuickSearch_Attach(box)
    local list = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    list:SetFrameStrata("DIALOG")
    list:SetToplevel(true)
    list:SetClampedToScreen(true)
    list:SetWidth(LIST_W)
    list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
    T.EmberBox(list)
    list:EnableMouse(true)
    list:Hide()
    local rows, shown, lit = {}, {}, 1
    local more = T.Text(list, "small", "muted")
    more:SetPoint("BOTTOMLEFT", 10, 6)
    more:SetJustifyH("LEFT")

    local function open(r)
        if not r then return end
        list:Hide()
        box:ClearFocus()
        ns.UI_OpenQuest(r.d.id, r.q.id)
    end
    local function light()
        for i, row in ipairs(rows) do row.lit:SetShown(i == lit and row:IsShown()) end
    end
    local function getRow(i)
        local row = rows[i]
        if row then return row end
        row = CreateFrame("Button", nil, list)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
        row:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * ROW_H)
        row.lit = row:CreateTexture(nil, "BACKGROUND")
        row.lit:SetAllPoints()
        row.lit:SetColorTexture(1, 0.82, 0.2, 0.14)
        row.lit:Hide()
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(14, 14)
        row.icon:SetPoint("LEFT", 6, 0)
        row.where = T.Text(row, "small", "muted")
        row.where:SetPoint("RIGHT", -6, 0)
        row.where:SetJustifyH("RIGHT")
        row.where:SetWidth(150)
        row.where:SetWordWrap(false)
        row.title = T.Text(row, "body")
        row.title:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.title:SetPoint("RIGHT", row.where, "LEFT", -8, 0)
        row.title:SetJustifyH("LEFT")
        row.title:SetWordWrap(false)
        row:SetScript("OnEnter", function() lit = i light() end)
        row:SetScript("OnClick", function() open(shown[i]) end)
        rows[i] = row
        return row
    end

    local function update()
        local text = strtrim(box:GetText() or ""):lower()
        if #text < MIN_CHARS then list:Hide() return end
        local found = find(text)
        for k in pairs(shown) do shown[k] = nil end
        for i = 1, math.min(MAX_ROWS, #found) do shown[i] = found[i] end
        for i, row in ipairs(rows) do row:SetShown(shown[i] ~= nil) end
        local n = #shown
        if n == 0 then
            more:SetText(ns.L["No quests match the filters."] or "No quests found")
        elseif #found > n then
            more:SetText(("+%d more: type more of the title"):format(#found - n))
        else
            more:SetText("")
        end
        for i, r in ipairs(shown) do
            local row = getRow(i)
            row:Show()
            ns.SetTreeIcon(row.icon, statusIcon(r.q))
            local level = r.q.level or r.q.minLevel
            local title = ns.QuestTitle(r.q.id, r.q.name) or r.q.name or ""
            row.title:SetText(level and ("[%d] %s"):format(level, title) or title)
            if level and ns.QuestLevelColorRGB then
                local cr, cg, cb = ns.QuestLevelColorRGB(level)
                row.title:SetTextColor(cr, cg, cb)
            else
                row.title:SetTextColor(1, 0.82, 0)
            end
            local other = ns.QuestOtherFaction and ns.QuestOtherFaction(r.q)
            if other then -- (1.5.39) a quest of the other faction says so in red
                row.title:SetText(row.title:GetText() .. "  |cffff4040(" .. ns.L[ns.FACTION_ONLY[other]] .. ")|r")
            end
            row.where:SetText(ns.EntryName and ns.EntryName(r.d) or r.d.name or "")
        end
        local extra = (more:GetText() or "") ~= "" and 20 or 4
        list:SetHeight(8 + n * ROW_H + extra)
        lit = math.min(math.max(1, lit), math.max(1, n))
        light()
        list:Show()
    end

    box:HookScript("OnTextChanged", function(_, userInput)
        if userInput then lit = 1 end
        update()
    end)
    box:HookScript("OnEditFocusGained", update)
    -- (a click on the list takes the focus from the box first: it hides a moment later, unless the mouse is on it)
    box:HookScript("OnEditFocusLost", function()
        C_Timer.After(0.25, function()
            if not box:HasFocus() and not list:IsMouseOver() then list:Hide() end
        end)
    end)
    box:HookScript("OnEnterPressed", function() if list:IsShown() then open(shown[lit]) end end)
    box:HookScript("OnEscapePressed", function() list:Hide() end)
    box:HookScript("OnHide", function() list:Hide() end)
    if box.SetAltArrowKeyMode then box:SetAltArrowKeyMode(false) end
    box:HookScript("OnArrowPressed", function(_, key)
        if not list:IsShown() or #shown == 0 then return end
        if key == "DOWN" then lit = lit % #shown + 1 elseif key == "UP" then lit = (lit - 2) % #shown + 1 end
        light()
    end)
    box.quickList = list
    return list
end
end
