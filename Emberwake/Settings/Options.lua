-- Emberwake settings: one window with tabs for everything Emberwake does.
--
-- Every part of the addon adds its own settings here while it loads:
--     local O = EW.Options
--     O.Add("map", "Look", { kind = "check", id = "nativeIcons", label = "...", tip = "...", get = fn, set = fn })
-- The pages (tabs) are listed below; a page's sections appear in the order they are first used, and rows in
-- the order they are added. The window itself is only built the first time it opens, so it costs nothing
-- until then. A new feature only has to add its rows to the right page: no window of its own.
--
-- Row kinds:
--   check   get() -> bool, set(bool)
--   slider  get() -> number, set(number), min, max, step, fmt(v) -> text
--   choice  get() -> value, set(value), options = { { value, text }, ... }   (a drop-down)
--   buttons buttons = { { text, onClick, tip, width, confirm }, ... }   (confirm: what a click would do; the button
--           then asks for a second click before it does it)
--   note    text (string or function -> string)
--   table   lines = { { left, right }, ... }   (two columns, e.g. a command and what it does)
--   custom  build(parent, width) -> frame (with optional :Refresh()), height
-- Any row: id (for tests and O.Find), label, tip, desc (a small grey line under the label), icon (function -> text;
-- false keeps its room free, so the labels stay in line), indent, enabled() -> bool, shown() -> bool.
--
-- O.Window(name, title, w, h, icon) makes the frame of any Emberwake window, so they all look the same.

local ADDON, EW = ...
EW = EW or {}
local O = {}
EW.Options = O

O.PAGES = {
    { id = "general",  title = "General",         icon = "Interface\\Icons\\INV_Misc_Gear_01" },
    { id = "map",      title = "Map & markers",   icon = "Interface\\Icons\\INV_Misc_Map_01" },
    { id = "tracker",  title = "Quest list",      icon = "Interface\\Icons\\INV_Misc_Note_01" },
    { id = "chains",   title = "Quest chains",    icon = "Interface\\Icons\\INV_Misc_Book_09" },
    { id = "graphics", title = "Graphics",        icon = "Interface\\Icons\\INV_Misc_Spyglass_03" },
    { id = "sound",    title = "Sound & fishing", icon = "Interface\\Icons\\Trade_Fishing" },
    { id = "playtime", title = "Play time",       icon = "Interface\\Icons\\INV_Misc_PocketWatch_01" },
    { id = "drops",    title = "Drop rates",      icon = "Interface\\Icons\\INV_Misc_Bag_10" },
}
-- where known sections go on their page (others follow, in the order they were first used)
O.SECTION_ORDER = {
    general = { "About Emberwake", "Other addons", "Troubleshooting", "Commands" },
    map = { "Quest markers", "Which quests are marked", "Look", "World map", "Minimap", "Quest givers" },
    tracker = { "Emberwake's quest list", "The game's quest tracker" },
    chains = { "Quest chains", "Window", "Quest log", "Focus and waypoints", "Saved per character", "Reset" },
    graphics = { "Extra graphics switches", "Against flicker" },
    sound = { "Fishing", "Sound" },
}
local byId = {}
for i, p in ipairs(O.PAGES) do p.index = i; p.sections = {}; byId[p.id] = p end

local WIDTH, HEIGHT = 840, 620
local SIDE_W = 190
local STRIP = 22                          -- the game's title strip
local TOP = 70                            -- the page starts here, under its title
local X = SIDE_W + 16
local CONTENT_W = WIDTH - X - 40          -- room for the scroll bar on the right
local LABEL_X = 12
local CONTROL_X, CONTROL_W = 348, 170     -- every check box, slider and drop-down starts on this line

local frame, current
local rows = {}                           -- every row made, for O.Refresh and O.Find

-- a setting that goes wrong never breaks the window: it goes into the error log (/emberwake report)
local function failed(err) if EW.LogError then EW.LogError("settings", err) end end
local function noted(ok, ...) if not ok then failed((...)) end return ok, ... end
local function call(fn, ...) if type(fn) == "function" then return noted(pcall(fn, ...)) end end
local function value(fn, ...) if type(fn) ~= "function" then return nil end local ok, v = noted(pcall(fn, ...)) if ok then return v end end
local function inCombat() return InCombatLockdown and InCombatLockdown() end
local function theme() return EW.Chains and EW.Chains.Theme end

---------------------------------------------------------------------------
-- Adding settings
---------------------------------------------------------------------------
function O.Add(pageId, sectionTitle, def)
    local page = byId[pageId]
    if not page or type(def) ~= "table" then return end
    local section
    for _, s in ipairs(page.sections) do if s.title == sectionTitle then section = s end end
    if not section then
        section = { title = sectionTitle, defs = {} }
        page.sections[#page.sections + 1] = section
    end
    section.defs[#section.defs + 1] = def
    def.page = pageId
    return def
end

-- a setting row by its id (after the window was built)
function O.Find(id)
    for _, r in ipairs(rows) do if r.def.id == id then return r end end
end

---------------------------------------------------------------------------
-- Pieces
---------------------------------------------------------------------------
local function tip(owner, title, text)
    if not text then return end
    owner:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title or "", 1, 1, 1)
        GameTooltip:AddLine(text, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    owner:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function text(parent, font, layer)
    return parent:CreateFontString(nil, layer or "ARTWORK", font or "GameFontHighlight")
end

local function button(parent, label, w, h)
    local T = theme()
    local b
    if T and T.CreateGhostButton then b = T.CreateGhostButton(parent, label, w, h or 24) end
    if not b then
        b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetSize(w, h or 22)
        b:SetText(label)
    end
    return b
end

local function divider(parent)
    local T = theme()
    if T and T.Divider then return T.Divider(parent) end
    local d = parent:CreateTexture(nil, "ARTWORK")
    d:SetHeight(1)
    d:SetColorTexture(0.45, 0.40, 0.30, 0.6)
    return d
end

-- a row: a soft light under the mouse, as the lines of the game's own settings
local function newRow(parent, def, h)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(CONTENT_W, h)
    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.80, 0.35, 0.07)
    hl:Hide()
    row.hl = hl
    row:SetScript("OnEnter", function() hl:Show() end)
    row:SetScript("OnLeave", function() hl:Hide() end)
    row.def = def
    row.baseH = h
    if def.label then
        local x = LABEL_X + (def.indent and 18 or 0)
        if def.icon ~= nil then
            if def.icon then
                row.icon = text(row, "GameFontHighlight")
                row.icon:SetPoint("CENTER", row, "LEFT", x + 9, 0)
            end
            x = x + 26
        end
        local label = text(row, "GameFontHighlight")
        label:SetJustifyH("LEFT")
        label:SetWordWrap(true)
        label:SetWidth(CONTROL_X - 16 - x)
        label:SetText(def.label)
        row.label = label
        if def.desc then
            label:SetPoint("BOTTOMLEFT", row, "LEFT", x, 1)
            row.desc = text(row, "GameFontDisableSmall")
            row.desc:SetPoint("TOPLEFT", row, "LEFT", x, -2)
            row.desc:SetWidth(CONTROL_X - 16 - x)
            row.desc:SetJustifyH("LEFT")
            row.desc:SetWordWrap(false)
            row.desc:SetText(def.desc)
            row.baseH = h + 8
            row:SetHeight(row.baseH)
        else
            label:SetPoint("LEFT", x, 0)
        end
    end
    tip(row, def.label, def.tip)
    rows[#rows + 1] = row
    return row
end

local function lightWith(row, control)
    control:HookScript("OnEnter", function() row.hl:Show() end)
    control:HookScript("OnLeave", function() row.hl:Hide() end)
    tip(control, row.def.label, row.def.tip)
end

local function setEnabled(row, on)
    if row.label then
        if on then row.label:SetTextColor(1, 1, 1) else row.label:SetTextColor(0.5, 0.5, 0.5) end
        if row.icon then row.icon:SetAlpha(on and 1 or 0.5) end
    end
    if row.control then
        if on then call(row.control.Enable, row.control) else call(row.control.Disable, row.control) end
    end
end

-- a label that needs two lines makes its row higher
local function fitRow(row)
    if not (row.label and row.baseH) or row.desc then return end
    local h = row.label:GetStringHeight()
    if type(h) == "number" then row:SetHeight(math.max(row.baseH, math.ceil(h) + 10)) end
end

local MAKERS = {}
local SURE_TIME = 6            -- seconds in which the second click of a button that asks first counts

function MAKERS.check(parent, def)
    local row = newRow(parent, def, 28)
    local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    local T = theme()
    if T and T.StyleCheck then T.StyleCheck(cb) end
    cb:SetPoint("LEFT", CONTROL_X, 0)
    cb:SetScript("OnClick", function(self)
        call(def.set, self:GetChecked() and true or false)
        O.Refresh()
    end)
    row:SetScript("OnClick", function() if cb:IsEnabled() ~= false then cb:Click() end end)
    lightWith(row, cb)
    row.control = cb
    function row.Refresh() cb:SetChecked(value(def.get) and true or false) end
    return row
end

function MAKERS.slider(parent, def)
    local row = newRow(parent, def, 30)
    local step = def.step or 1
    local fmt = def.fmt or function(v) return tostring(v) end
    -- name | slider | value, as in the game's own options
    local shown = text(row, "GameFontNormal")
    shown:SetPoint("LEFT", CONTROL_X + CONTROL_W + 10, 0)
    shown:SetWidth(CONTENT_W - CONTROL_X - CONTROL_W - 10)
    shown:SetJustifyH("LEFT")
    shown:SetWordWrap(false)
    local s = CreateFrame("Slider", nil, row, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(CONTROL_W, 17)
    s:SetPoint("LEFT", CONTROL_X, 0)
    local T = theme()
    if T and T.StyleSlider then
        T.StyleSlider(s)
    else
        s:SetBackdrop({
            bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
            edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
            tile = true, tileSize = 8, edgeSize = 8,
            insets = { left = 3, right = 3, top = 6, bottom = 6 },
        })
        s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    end
    s:SetMinMaxValues(def.min, def.max)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * step) end)
    local updating = false
    s:SetScript("OnValueChanged", function(_, v)
        v = math.max(def.min, math.min(def.max, math.floor(v / step + 0.5) * step))
        shown:SetText(fmt(v))
        if updating then return end
        if value(def.get) == v then return end
        call(def.set, v)
    end)
    lightWith(row, s)
    row.control = s
    function row.Refresh()
        local v = tonumber(value(def.get)) or def.min
        updating = true
        s:SetValue(v)
        updating = false
        shown:SetText(fmt(v))
    end
    return row
end

function MAKERS.choice(parent, def)
    local row = newRow(parent, def, 30)
    local b = button(row, "", CONTROL_W, 24)
    b:SetPoint("LEFT", CONTROL_X, 0)
    local T = theme()
    local menu = T and T.DropArrow and EW.Chains.PopupMenu
    if menu then
        local fs = b:GetFontString()
        if fs then
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", 9, 0)
            fs:SetPoint("RIGHT", -24, 0)
            fs:SetJustifyH("LEFT")
        end
        T.DropArrow(b)
    end
    local function nowIndex()
        local v = value(def.get)
        for i, o in ipairs(def.options) do if o[1] == v then return i end end
        return 1
    end
    local function pick(i)
        call(def.set, def.options[i][1])
        O.Refresh()
    end
    b:SetScript("OnClick", function()
        local at = nowIndex()
        if not menu then pick(at % #def.options + 1) return end      -- (no quest chains, so no menu: the next one)
        local list = {}
        for i, o in ipairs(def.options) do list[i] = { name = o[2], checked = i == at } end
        menu(b, list, function(_, i) pick(i) end, CONTROL_W)
    end)
    row:SetScript("OnClick", function() b:Click() end)
    lightWith(row, b)
    row.control = b
    function row.Refresh() b:SetText(def.options[nowIndex()][2]) end
    return row
end

function MAKERS.buttons(parent, def)
    local row = newRow(parent, def, 32)
    local x0 = LABEL_X + (def.indent and 18 or 0)
    if row.label then row.label:SetWidth(150); x0 = x0 + 160 end
    row.buttons = {}
    -- one width for all of a row's buttons; what doesn't fit goes on a next line
    local width = 140
    for _, spec in ipairs(def.buttons) do width = math.max(width, spec[4] or math.min(230, #spec[1] * 7 + 24)) end
    local x, y = x0, 0
    for i, spec in ipairs(def.buttons) do
        if x > x0 and x + width > CONTENT_W then x, y = x0, y + 30 end
        local b = button(row, spec[1], width, 24)
        b:SetPoint("TOPLEFT", x, -4 - y)
        x = x + width + 8
        local armed                        -- a button that asks first: the time of the first click
        local function disarm() if armed then armed = nil; b:SetText(spec[1]) end end
        b:SetScript("OnClick", function(self)
            if spec[5] and not (armed and GetTime() - armed <= SURE_TIME) then
                local at = GetTime()
                armed = at
                b:SetText("Sure? Click again")
                print("|cffff9933Emberwake|r: " .. spec[5] .. " Click the button again to do it.")
                if C_Timer and C_Timer.After then C_Timer.After(SURE_TIME, function() if armed == at then disarm() end end) end
                return
            end
            disarm()
            call(spec[2], self)
            O.Refresh()
        end)
        if spec[5] then b:HookScript("OnHide", disarm) end
        tip(b, spec[1], spec[3] or def.tip)
        row.buttons[i] = b
    end
    row.baseH = 32 + y
    row:SetHeight(row.baseH)
    row:SetScript("OnEnter", nil)          -- (nothing to light up: the buttons do that themselves)
    row:SetScript("OnClick", nil)
    return row
end

function MAKERS.table(parent, def)
    local row = CreateFrame("Frame", nil, parent)
    row.def, row.cells = def, {}
    local H = 19
    for i, line in ipairs(def.lines) do
        local left = text(row, "GameFontNormal")
        left:SetPoint("TOPLEFT", LABEL_X, -4 - (i - 1) * H)
        left:SetText(line[1])
        local right = text(row, "GameFontHighlight")
        right:SetPoint("TOPLEFT", LABEL_X + 190, -4 - (i - 1) * H)
        right:SetText(line[2])
        row.cells[i] = { left, right }
    end
    row:SetSize(CONTENT_W, #def.lines * H + 6)
    rows[#rows + 1] = row
    return row
end

function MAKERS.note(parent, def)
    local row = CreateFrame("Frame", nil, parent)
    row.def = def
    local fs = text(row, def.font or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", LABEL_X + (def.indent and 18 or 0), -4)
    fs:SetWidth(CONTENT_W - 2 * LABEL_X - (def.indent and 18 or 0))
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    if def.color then fs:SetTextColor(def.color[1], def.color[2], def.color[3]) end
    row.text = fs
    row:SetSize(CONTENT_W, 20)
    function row.Refresh()
        local t = type(def.text) == "function" and value(def.text) or def.text
        fs:SetText(t or "")
        local h = fs:GetStringHeight()
        row:SetSize(CONTENT_W, (type(h) == "number" and h or 14) + 10)
    end
    rows[#rows + 1] = row
    return row
end

function MAKERS.custom(parent, def)
    local f, h = def.build(parent, CONTENT_W)
    f.def = def
    f:SetSize(CONTENT_W, h or f:GetHeight())
    rows[#rows + 1] = f
    return f
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function layout(page)
    if not page.content then return end
    local y = -4
    for _, item in ipairs(page.items) do
        local show = true
        if item.def and item.def.shown then show = value(item.def.shown) and true or false end
        if item.isHeading then show = false
            for _, r in ipairs(item.members) do
                if not (r.def.shown and not value(r.def.shown)) then show = true end
            end
        end
        if item.hidden then show = false end   -- (a first section named as the page itself: said once is enough)
        item.frame:SetShown(show)
        if show then
            if item.isHeading and y < -4 then y = y - 14 end
            item.frame:ClearAllPoints()
            item.frame:SetPoint("TOPLEFT", page.content, "TOPLEFT", 0, y)
            y = y - (item.frame:GetHeight() or 0) - (item.isHeading and 4 or 2)
        end
    end
    page.content:SetHeight(math.max(10, -y + 10))
    call(page.updateBar)
end

local function refreshPage(page)
    if not page or not page.items then return end
    for _, item in ipairs(page.items) do
        local f, def = item.frame, item.frame.def
        -- a hidden row isn't filled in (layout leaves it out)
        if not (def and def.shown and not value(def.shown)) then
            if def and def.labelFn and f.label then f.label:SetText(value(def.labelFn) or def.label or "") end
            if f.icon and def.icon then f.icon:SetText(value(def.icon) or "") end
            fitRow(f)
            if f.Refresh then call(f.Refresh, f) end
            if def and def.enabled then setEnabled(f, value(def.enabled) and true or false) end
        end
    end
    layout(page)
end

local function buildPage(page)
    local sf = CreateFrame("ScrollFrame", nil, frame.body, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", X, -TOP)
    sf:SetPoint("BOTTOMRIGHT", -34, 14)
    local T = theme()
    -- (the slim bar, only when there is something to scroll)
    if T and EW.Chains.AutoScrollBar then page.updateBar = value(EW.Chains.AutoScrollBar, sf, function() end) end
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(CONTENT_W, 10)
    sf:SetScrollChild(content)
    page.scroll, page.content, page.items = sf, content, {}
    local rank = {}
    for i, title in ipairs(O.SECTION_ORDER[page.id] or {}) do rank[title] = i end
    local sections = {}
    for i, section in ipairs(page.sections) do sections[i] = section; section.first = i end
    table.sort(sections, function(a, b)
        local ra, rb = rank[a.title] or (100 + a.first), rank[b.title] or (100 + b.first)
        return ra < rb
    end)
    for _, section in ipairs(sections) do
        local head = CreateFrame("Frame", nil, content)
        head:SetSize(CONTENT_W, 28)
        local h = text(head, "GameFontNormal")
        if T and T.Font then T.Font(h, "title", "gold") end
        h:SetPoint("TOPLEFT", LABEL_X, -3)
        h:SetText(section.title)
        local line = divider(head)
        line:SetPoint("TOPLEFT", LABEL_X, -24)
        line:SetWidth(CONTENT_W - LABEL_X)
        local heading = { frame = head, isHeading = true, members = {}, hidden = #page.items == 0 and section.title == page.title }
        page.items[#page.items + 1] = heading
        for _, def in ipairs(section.defs) do
            local make = MAKERS[def.kind]
            if make then
                local ok, row = noted(pcall(make, content, def))
                if ok and row then
                    page.items[#page.items + 1] = { frame = row, def = def }
                    heading.members[#heading.members + 1] = row
                end
            end
        end
    end
    sf:Hide()
end

local function showPage(id)
    local page = byId[id] or byId.general
    for _, p in ipairs(O.PAGES) do
        local on = p == page
        if on and not p.scroll then buildPage(p) end
        if p.scroll then p.scroll:SetShown(on) end
        local T = theme()
        if p.tab then
            if T and T.SetButtonStyle then call(T.SetButtonStyle, p.tab, on and "primary" or "ghost")
            elseif p.tab.LockHighlight then if on then p.tab:LockHighlight() else p.tab:UnlockHighlight() end end
        end
    end
    current = page.id
    frame.pageTitle:SetText(page.title)
    frame.pageIcon:SetTexture(page.icon)
    refreshPage(page)
end

-- The frame of an Emberwake window: the game's own window (metal edge, title strip, round picture, close button) on
-- the dark stone of the quest chain window; a plain dark frame where that is missing. What goes in the window goes on
-- its .body, below the title strip (the first O.STRIP of it). Escape closes it, dragging moves it.
O.STRIP = STRIP
function O.Window(name, title, w, h, icon)
    local ok, f = pcall(CreateFrame, "Frame", name, UIParent, "PortraitFrameTemplate")
    local native = ok and f and true or false
    if not native then f = CreateFrame("Frame", name, UIParent, "BackdropTemplate") end
    f:SetSize(w, h)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, name) end   -- Escape closes it
    f:Hide()

    local body = CreateFrame("Frame", nil, f)
    if native then
        body:SetPoint("TOPLEFT", 4, 0)
        body:SetPoint("BOTTOMRIGHT", -3, 3)
    else
        body:SetAllPoints()
    end
    f.body = body
    local T = theme()
    if T and T.WindowGround then
        call(T.WindowGround, body, native and STRIP - 2 or 0)
    else
        local base = body:CreateTexture(nil, "BACKGROUND", nil, -3)
        base:SetPoint("TOPLEFT", 0, native and -(STRIP - 2) or 0)
        base:SetPoint("BOTTOMRIGHT")
        base:SetColorTexture(0.03, 0.025, 0.02, 0.97)
    end
    if not native and f.SetBackdrop then
        f:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        f:SetBackdropBorderColor(0.66, 0.53, 0.32, 1)
    end

    local function part(holder, key) -- the template's own piece, in the newer client's layout or the older one
        return native and (type(f[holder]) == "table" and f[holder][key] or f[key])
    end
    local fs = part("TitleContainer", "TitleText")
    if type(fs) ~= "table" then
        fs = text(body, "GameFontNormal", "OVERLAY")
        fs:SetPoint("TOP", 0, -6)
    end
    fs:SetText(title)
    f.title = fs
    local portrait = part("PortraitContainer", "portrait")
    if type(portrait) == "table" and icon then
        if f.SetPortraitToAsset then pcall(f.SetPortraitToAsset, f, icon)
        elseif SetPortraitToTexture then pcall(SetPortraitToTexture, portrait, icon)
        else portrait:SetTexture(icon) end
    end
    local close = native and f.CloseButton
    if type(close) ~= "table" then
        close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -2, -2)
    end
    close:SetScript("OnClick", function() f:Hide() end)
    f.closeButton = close
    return f
end

local function build()
    local version = tostring(rawget(_G, "Emberwake_VERSION") or "")
    frame = O.Window("EmberwakeSettingsFrame", "Emberwake: Settings |cffadadad" .. version .. "|r", WIDTH, HEIGHT,
        "Interface\\Icons\\INV_Misc_Gear_01")
    local body = frame.body
    local T = theme()

    -- the page's own title, on the soft ember light the quest chain window has behind its titles
    if T and T.SoftBand then
        local ok, band = pcall(T.SoftBand, body, "BACKGROUND", 2, 40, 0.45, 0.25, 0.06, 0.34, 70)
        if ok and band then
            band:SetPoint("TOPLEFT", SIDE_W + 4, -STRIP - 2)
            band:SetPoint("TOPRIGHT", -8, -STRIP - 2)
        end
    end
    local icon = body:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("TOPLEFT", X + LABEL_X, -STRIP - 10)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local pageTitle = text(body, "GameFontNormalLarge")
    pageTitle:SetPoint("LEFT", icon, "RIGHT", 9, 0)
    frame.pageIcon, frame.pageTitle = icon, pageTitle
    local rule = divider(body)
    rule:SetPoint("TOPLEFT", SIDE_W + 6, -TOP + 6)
    rule:SetPoint("RIGHT", body, "RIGHT", -8, 0)

    -- the tabs: a column on the left, on a darker strip
    local side = body:CreateTexture(nil, "BACKGROUND", nil, 1)
    side:SetPoint("TOPLEFT", 6, -STRIP - 3)
    side:SetPoint("BOTTOMLEFT", 6, 6)
    side:SetWidth(SIDE_W - 6)
    side:SetColorTexture(0, 0, 0, 0.3)
    local edge = body:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT", SIDE_W, -STRIP - 3)
    edge:SetPoint("BOTTOMLEFT", SIDE_W, 6)
    edge:SetWidth(1)
    edge:SetColorTexture(0.66, 0.53, 0.32, 0.5)
    for i, page in ipairs(O.PAGES) do
        local tab = button(body, page.title, SIDE_W - 22, 32)
        tab:SetPoint("TOPLEFT", 14, -TOP - (i - 1) * 38)
        local fs = tab.GetFontString and tab:GetFontString()
        if fs then
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", 38, 0)
            fs:SetPoint("RIGHT", -6, 0)
            fs:SetJustifyH("LEFT")
        end
        local icon = tab:CreateTexture(nil, "OVERLAY")
        icon:SetSize(22, 22)
        icon:SetPoint("LEFT", 9, 0)
        icon:SetTexture(page.icon)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        tab:SetScript("OnClick", function() showPage(page.id) end)
        page.tab = tab
    end
    frame:SetScript("OnShow", function() if current then refreshPage(byId[current]) end end)
end

---------------------------------------------------------------------------
-- Opening
---------------------------------------------------------------------------
-- (the window is the addon's own, not a protected one: it opens in combat too)
function O.Open(pageId)
    if not frame then
        local ok, err = pcall(build)
        if not ok then print("|cffff9933Emberwake|r: could not open its settings: " .. tostring(err)) return end
    end
    -- the game's options window would cover it
    if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() and not inCombat() then
        if not call(HideUIPanel, SettingsPanel) then call(SettingsPanel.Hide, SettingsPanel) end
    end
    showPage(pageId or current or "general")
    frame:Show()
    call(frame.Raise, frame)
end

function O.Toggle(pageId)
    if frame and frame:IsShown() and (pageId == nil or pageId == current) then frame:Hide() return end
    O.Open(pageId)
end

function O.IsShown() return frame ~= nil and frame:IsShown() end
function O.Current() return current end
function O.Frame() return frame end

-- something changed (here or elsewhere, e.g. in the map's Show menu): the open page shows it
function O.Refresh()
    if frame and frame:IsShown() and current then refreshPage(byId[current]) end
end

-- for key bindings, the addon list's button and other addons
-- (the addon list's button passes the addon's name: anything that isn't a page opens the last one)
function Emberwake_OpenSettings(pageId) O.Toggle(byId[pageId] and pageId or nil) end
