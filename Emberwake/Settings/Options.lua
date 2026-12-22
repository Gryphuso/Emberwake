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
--   choice  get() -> value, set(value), options = { { value, text }, ... }   (a click picks the next one)
--   buttons buttons = { { text, onClick, tip, width, confirm }, ... }   (confirm: what a click would do; the button
--           then asks for a second click before it does it)
--   note    text (string or function -> string)
--   custom  build(parent, width) -> frame (with optional :Refresh()), height
-- Any row: id (for tests and O.Find), label, tip, indent, enabled() -> bool, shown() -> bool.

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
    general = { "About Emberwake", "Other addons", "Troubleshooting" },
    map = { "Quest markers", "Which quests are marked", "Look", "World map", "Minimap", "Quest givers" },
    tracker = { "Emberwake's quest list", "The game's quest tracker" },
    chains = { "Quest chains", "Window", "Quest log", "Focus and waypoints", "Saved per character", "Reset" },
    graphics = { "Extra graphics switches", "Against flicker" },
    sound = { "Fishing", "Sound" },
}
local byId = {}
for i, p in ipairs(O.PAGES) do p.index = i; p.sections = {}; byId[p.id] = p end

local WIDTH, HEIGHT = 780, 580
local SIDE_W = 186
local TOP = 62
local X = SIDE_W + 16
local CONTENT_W = WIDTH - X - 40          -- room for the scroll bar on the right
local CONTROL_W = 230                     -- sliders and pick buttons on the right of a row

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
    local indent = def.indent and 18 or 0
    if def.label then
        local label = text(row, "GameFontHighlight")
        label:SetPoint("LEFT", 8 + indent, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(true)
        label:SetText(def.label)
        row.label = label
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
    end
    if row.control then
        if on then call(row.control.Enable, row.control) else call(row.control.Disable, row.control) end
    end
end

local MAKERS = {}
local SURE_TIME = 6            -- seconds in which the second click of a button that asks first counts

function MAKERS.check(parent, def)
    local row = newRow(parent, def, 28)
    local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("RIGHT", -8, 0)
    if row.label then row.label:SetWidth(CONTENT_W - 60 - (def.indent and 18 or 0)) end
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
    local row = newRow(parent, def, 40)
    local step = def.step or 1
    local fmt = def.fmt or function(v) return tostring(v) end
    -- name | value | slider: the name wraps before it reaches the value
    if row.label then row.label:SetWidth(CONTENT_W - CONTROL_W - 84 - (def.indent and 18 or 0)) end
    local shown = text(row, "GameFontNormal")
    shown:SetPoint("RIGHT", -CONTROL_W - 18, 0)
    shown:SetWidth(52)
    shown:SetJustifyH("RIGHT")
    local s = CreateFrame("Slider", nil, row, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(CONTROL_W, 17)
    s:SetPoint("RIGHT", -10, 0)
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
    if row.label then row.label:SetWidth(CONTENT_W - CONTROL_W - 30) end
    local b = button(row, "", CONTROL_W, 22)
    b:SetPoint("RIGHT", -10, 0)
    local function nowIndex()
        local v = value(def.get)
        for i, o in ipairs(def.options) do if o[1] == v then return i end end
        return 1
    end
    b:SetScript("OnClick", function()
        local nextOne = def.options[nowIndex() % #def.options + 1]
        call(def.set, nextOne[1])
        O.Refresh()
    end)
    row:SetScript("OnClick", function() b:Click() end)
    lightWith(row, b)
    row.control = b
    function row.Refresh() b:SetText(def.options[nowIndex()][2]) end
    return row
end

function MAKERS.buttons(parent, def)
    local row = newRow(parent, def, 30)
    local x = 8 + (def.indent and 18 or 0)
    if row.label then row.label:SetWidth(150); x = x + 160 end
    row.buttons = {}
    for i, spec in ipairs(def.buttons) do
        local width = spec[4] or math.max(110, math.min(220, #spec[1] * 7 + 24))
        local b = button(row, spec[1], width, 22)
        b:SetPoint("LEFT", x, 0)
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
        lightWith(row, b)
        if spec[3] then tip(b, spec[1], spec[3]) end
        row.buttons[i] = b
    end
    row:SetScript("OnClick", nil)
    return row
end

function MAKERS.note(parent, def)
    local row = CreateFrame("Frame", nil, parent)
    row.def = def
    local fs = text(row, def.font or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", 10 + (def.indent and 18 or 0), -2)
    fs:SetWidth(CONTENT_W - 20 - (def.indent and 18 or 0))
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    if def.color then fs:SetTextColor(def.color[1], def.color[2], def.color[3]) end
    row.text = fs
    row:SetSize(CONTENT_W, 20)
    function row.Refresh()
        local t = type(def.text) == "function" and value(def.text) or def.text
        fs:SetText(t or "")
        local h = fs:GetStringHeight()
        row:SetSize(CONTENT_W, (type(h) == "number" and h or 14) + 6)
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
        item.frame:SetShown(show)
        if show then
            if item.isHeading then y = y - 10 end
            item.frame:ClearAllPoints()
            item.frame:SetPoint("TOPLEFT", page.content, "TOPLEFT", 0, y)
            y = y - (item.frame:GetHeight() or 0) - (item.isHeading and 4 or 2)
        end
    end
    page.content:SetHeight(math.max(10, -y + 10))
end

local function refreshPage(page)
    if not page or not page.items then return end
    for _, item in ipairs(page.items) do
        local f, def = item.frame, item.frame.def
        -- a hidden row isn't filled in (layout leaves it out)
        if not (def and def.shown and not value(def.shown)) then
            if def and def.labelFn and f.label then f.label:SetText(value(def.labelFn) or def.label or "") end
            if f.Refresh then call(f.Refresh, f) end
            if def and def.enabled then setEnabled(f, value(def.enabled) and true or false) end
        end
    end
    layout(page)
end

local function buildPage(page)
    local sf = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", X, -TOP)
    sf:SetPoint("BOTTOMRIGHT", -34, 14)
    local T = theme()
    if T and T.SkinScrollBar then call(T.SkinScrollBar, sf) end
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
        head:SetSize(CONTENT_W, 24)
        local h = text(head, "GameFontNormal")
        h:SetPoint("TOPLEFT", 4, -2)
        h:SetText(section.title)
        local line = divider(head)
        line:SetPoint("TOPLEFT", 0, -20)
        line:SetWidth(CONTENT_W)
        local heading = { frame = head, isHeading = true, members = {} }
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
    refreshPage(page)
end

local function build()
    frame = CreateFrame("Frame", "EmberwakeSettingsFrame", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "EmberwakeSettingsFrame") end   -- Escape closes it

    local T = theme()
    local base = frame:CreateTexture(nil, "BACKGROUND", nil, -3)
    base:SetAllPoints()
    base:SetColorTexture(0.03, 0.025, 0.02, 0.97)
    if T and T.SigilBackground then
        call(T.SigilBackground, frame)
    else
        frame:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        frame:SetBackdropBorderColor(0.66, 0.53, 0.32, 1)
    end
    if T and T.SoftBand then
        local ok, band = pcall(T.SoftBand, frame, "BACKGROUND", 2, 44, 0.45, 0.25, 0.06, 0.38, 90)
        if ok and band then band:SetPoint("TOPLEFT", 6, -6); band:SetPoint("TOPRIGHT", -6, -6) end
    end
    local title = text(frame, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 22, -18)
    title:SetText("Emberwake")
    local sub = text(frame, "GameFontDisableSmall")
    sub:SetPoint("LEFT", title, "RIGHT", 10, -1)
    sub:SetText("Settings  " .. tostring(rawget(_G, "Emberwake_VERSION") or ""))
    frame.title = title
    local rule = divider(frame)
    rule:SetPoint("TOPLEFT", 12, -48)
    rule:SetPoint("RIGHT", frame, "RIGHT", -12, 0)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() frame:Hide() end)

    -- the tabs: a column on the left, on a darker strip
    local side = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    side:SetPoint("TOPLEFT", 6, -TOP + 6)
    side:SetPoint("BOTTOMLEFT", 6, 6)
    side:SetWidth(SIDE_W - 6)
    side:SetColorTexture(0, 0, 0, 0.3)
    local edge = frame:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT", SIDE_W, -TOP + 6)
    edge:SetPoint("BOTTOMLEFT", SIDE_W, 6)
    edge:SetWidth(1)
    edge:SetColorTexture(0.66, 0.53, 0.32, 0.5)
    for i, page in ipairs(O.PAGES) do
        local tab = button(frame, page.title, SIDE_W - 22, 32)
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
    frame:Hide()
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
