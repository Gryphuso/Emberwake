-- Widgets with real positions and sizes for tools/view/view.py: the mock clients only remember what they are told;
-- here anchors, sizes, scales, scroll frames and text sizes are worked out, so a window can be drawn as a picture.
-- Loaded after the mock (tools/sim/mock.lua) and before the addon. MEASURE(text, size, width) comes from view.py.

local Obj = getmetatable(UIParent)
local plainCreate = CreateFrame
local ORDER = 0
local V = 1                       -- goes up with every change that can move something: rects are kept until then
local function moved() V = V + 1 end
ROOT_W, ROOT_H = 1365, 768

local function touch(o) ORDER = ORDER + 1; o._order = ORDER return o end

local FONTS = { GameFontNormal = { 12, 1, .82, 0 }, GameFontHighlight = { 12, 1, 1, 1 }, GameFontDisable = { 12, .5, .5, .5 },
    GameFontNormalSmall = { 10, 1, .82, 0 }, GameFontHighlightSmall = { 10, 1, 1, 1 }, GameFontDisableSmall = { 10, .5, .5, .5 },
    GameFontNormalLarge = { 16, 1, .82, 0 }, GameFontHighlightLarge = { 16, 1, 1, 1 }, GameFontNormalHuge = { 20, 1, .82, 0 },
    GameFontGreen = { 12, .1, 1, .1 }, GameFontRed = { 12, 1, .1, .1 }, GameFontWhite = { 12, 1, 1, 1 }, ObjectiveFont = { 12, .8, .8, .8 },
    NumberFontNormal = { 14, 1, 1, 1 }, NumberFontNormalSmall = { 12, 1, 1, 1 }, SystemFont_Shadow_Small = { 10, 1, 1, 1 },
    GameTooltipText = { 12, 1, .82, 0 }, GameTooltipHeaderText = { 14, 1, .82, 0 }, ChatFontNormal = { 14, 1, 1, 1 } }
for n, f in pairs(FONTS) do
    _G[n] = { _font = f, GetFont = function() return "Fonts\\FRIZQT__.TTF", f[1], "" end, GetTextColor = function() return f[2], f[3], f[4], 1 end,
        GetObjectType = function() return "Font" end }
end
local function setFont(o, font)
    local f = type(font) == "table" and font._font or FONTS[font]
    if f then o._size = f[1]; if not o._ownColor then o._color = { f[2], f[3], f[4], 1 } end end
end
UNKNOWN_FONTS = {}

------------------------------------------------------------------ making
local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local function region(self, kind, name, layer, template, sub)
    local r = touch(setmetatable({ _kind = kind, _shown = true, _scripts = {}, _events = {}, _regions = {}, _children = {}, _lines = {},
        _w = 0, _h = 0, _alpha = 1, _parent = self, _layer = LAYERS[layer or "ARTWORK"] or 3, _sub = sub or 0 }, Obj))
    if name then _G[name] = r end
    self._regions[#self._regions + 1] = r
    return r
end
function Obj:CreateTexture(name, layer, template, sub) return region(self, "Texture", name, layer, template, sub) end
function Obj:CreateMaskTexture() local r = region(self, "MaskTexture") r._mask = true return r end
function Obj:CreateLine(name, layer, template, sub) return region(self, "Line", name, layer, template, sub) end
function Obj:CreateFontString(name, layer, font)
    local r = region(self, "FontString", name, layer)
    if font and not FONTS[font] then UNKNOWN_FONTS[font] = true end
    r._size = 12
    setFont(r, font)
    return r
end
function Obj:SetDrawLayer(l, sub) self._layer = LAYERS[l] or 3; self._sub = sub or 0 end
function Obj:GetDrawLayer() for n, i in pairs(LAYERS) do if i == self._layer then return n, self._sub end end end
function Obj:SetFont(_, size) self._size = size; moved() return true end
function Obj:GetFont() return "Fonts\\FRIZQT__.TTF", self._size or 12, "" end
function Obj:SetFontObject(f) setFont(self, f); if self._kind == "EditBox" or self._kind == "SimpleHTML" then setFont(self, f) end moved() end
function Obj:GetFontObject() return GameFontNormal end
function Obj:SetNormalFontObject(f) if self._fs then setFont(self._fs, f) end end

local function drawn(f, file, layer) local t = f:CreateTexture(nil, layer or "ARTWORK") t._art = file return t end
local TEMPLATES = {}
function TEMPLATES.UIPanelButtonTemplate(f)
    f._art = "redbutton"
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); f._fs, f.Text = fs, fs
    fs:SetPoint("CENTER")
end
function TEMPLATES.UIPanelCloseButton(f) f:SetSize(24, 24); f._art = "close" end
function TEMPLATES.UICheckButtonTemplate(f)
    f:SetSize(32, 32); f._art = "check"
    f:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    f.Text = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall"); f.Text:SetPoint("LEFT", f, "RIGHT", 0, 1); f.text = f.Text
end
function TEMPLATES.UIPanelScrollFrameTemplate(f)
    local bar = CreateFrame("Slider", nil, f)
    bar:SetWidth(16); bar:SetPoint("TOPLEFT", f, "TOPRIGHT", 6, -16); bar:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 6, 16)
    bar._scrolls = f
    bar.ScrollUpButton = CreateFrame("Button", nil, bar); bar.ScrollUpButton:SetSize(16, 16); bar.ScrollUpButton:SetPoint("BOTTOM", bar, "TOP"); bar.ScrollUpButton._art = "scrollup"
    bar.ScrollDownButton = CreateFrame("Button", nil, bar); bar.ScrollDownButton:SetSize(16, 16); bar.ScrollDownButton:SetPoint("TOP", bar, "BOTTOM"); bar.ScrollDownButton._art = "scrolldown"
    bar:GetThumbTexture():SetSize(16, 24)
    f.ScrollBar = bar
end
function TEMPLATES.PortraitFrameTemplate(f)
    f._art = "portraitframe"
    f.CloseButton = CreateFrame("Button", nil, f, "UIPanelCloseButton"); f.CloseButton:SetPoint("TOPRIGHT", 1, 0)
    f.TitleContainer = CreateFrame("Frame", nil, f); f.TitleContainer:SetPoint("TOPLEFT", 58, -1); f.TitleContainer:SetPoint("TOPRIGHT", -24, -1); f.TitleContainer:SetHeight(20)
    local t = f.TitleContainer:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("TOP", 0, -5); t:SetPoint("LEFT"); t:SetPoint("RIGHT"); f.TitleContainer.TitleText = t
    f.PortraitContainer = CreateFrame("Frame", nil, f); f.PortraitContainer:SetPoint("TOPLEFT"); f.PortraitContainer:SetSize(1, 1)
    local p = f.PortraitContainer:CreateTexture(nil, "ARTWORK"); p:SetSize(62, 62); p:SetPoint("TOPLEFT", -5, 7); p._round = true; f.PortraitContainer.portrait = p
    f.Bg = f:CreateTexture(nil, "BACKGROUND", nil, -6); f.Bg:SetPoint("TOPLEFT", 2, -21); f.Bg:SetPoint("BOTTOMRIGHT", -2, 2); f.Bg:SetColorTexture(.08, .07, .06, 1)
    function f:SetTitle(s) t:SetText(s) end
    function f:SetPortraitToAsset(a) p:SetTexture(a) end
    function f:GetPortrait() return p end
    function f:GetTitleText() return t end
end
function TEMPLATES.BasicFrameTemplateWithInset(f)
    f._art = "basicframe"
    f.CloseButton = CreateFrame("Button", nil, f, "UIPanelCloseButton"); f.CloseButton:SetPoint("TOPRIGHT", 0, 0)
    f.TitleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); f.TitleText:SetPoint("TOP", 0, -5)
end
function TEMPLATES.DialogBorderTemplate(f) f._art = "dialogborder"; f.Bg = f:CreateTexture(nil, "BACKGROUND") end
function TEMPLATES.PanelTabButtonTemplate(f)
    f:SetSize(10, 32); f._art = "tab"
    f.Text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); f.Text:SetPoint("CENTER", 0, 2); f._fs = f.Text
    for _, k in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive", "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do
        local t = f:CreateTexture(nil, "BACKGROUND"); t:SetSize(1, 1); f[k] = t; t._art = "none"
    end
end
TEMPLATES_USED = {}
function CreateFrame(kind, name, parent, template)
    local f = touch(plainCreate(kind, name, parent))
    f._template, f._name = template, name
    f._level = parent and ((parent._level or 1) + 1) or 1
    for t in (template or ""):gmatch("[%w_]+") do
        TEMPLATES_USED[t] = true
        if TEMPLATES[t] then TEMPLATES[t](f) end
    end
    if kind == "EditBox" then f._size = 12; f._color = { 1, 1, 1, 1 } end
    if kind == "GameTooltip" then f._strata = "TOOLTIP" end
    return f
end

------------------------------------------------------------------ where things are
function Obj:SetPoint(point, rel, relPoint, x, y)
    self._points = self._points or {}
    if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint
    elseif type(relPoint) == "number" then relPoint, x, y = nil, relPoint, x end
    if type(rel) == "string" then rel = _G[rel] end
    moved()
    for _, p in ipairs(self._points) do if p[1] == point then p[2], p[3], p[4], p[5] = rel, relPoint, x, y return end end
    self._points[#self._points + 1] = { point, rel, relPoint, x, y }
end
function Obj:SetAllPoints(rel) self._points = { { "TOPLEFT", rel }, { "BOTTOMRIGHT", rel } } moved() end
function Obj:ClearAllPoints() self._points = {} moved() end
function Obj:SetSize(w, h) self._w, self._h = w, h; moved(); if self._scripts.OnSizeChanged then self._scripts.OnSizeChanged(self, w, h) end end
function Obj:SetWidth(w) if self._w ~= w then self._w = w; moved(); if self._scripts.OnSizeChanged then self._scripts.OnSizeChanged(self, w, self._h) end end end
function Obj:SetHeight(h) if self._h ~= h then self._h = h; moved(); if self._scripts.OnSizeChanged then self._scripts.OnSizeChanged(self, self._w, h) end end end
function Obj:SetScale(s) self._scale = s moved() end
function Obj:GetScale() return self._scale or 1 end
function Obj:GetEffectiveScale() local s, o = 1, self while o do s = s * (o._scale or 1); o = o._parent end return s end
function Obj:SetParent(p)
    if self._parent and self._parent._children then for i, c in ipairs(self._parent._children) do if c == self then table.remove(self._parent._children, i) break end end end
    self._parent = p; if p and p._children then p._children[#p._children + 1] = self end; moved()
end

local FX = { LEFT = 0, TOPLEFT = 0, BOTTOMLEFT = 0, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local FY = { TOP = 1, TOPLEFT = 1, TOPRIGHT = 1, BOTTOM = 0, BOTTOMLEFT = 0, BOTTOMRIGHT = 0 }
local XSET = { LEFT = 1, TOPLEFT = 1, BOTTOMLEFT = 1, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local busy = {}
local function textSize(o, w)
    if not o._text or o._text == "" then return 0, 0 end
    local wrap = o._wrap ~= false and w and w > 0 and w or 0
    local tw, th, n = MEASURE(tostring(o._text), o._size or 12, wrap, o._spacing or 0)
    if o._maxLines and o._maxLines > 0 and n > o._maxLines then th = th * o._maxLines / n end
    return tw, th, n
end
local rect
-- left, bottom, right, top in the screen's units
rect = function(o)
    if o == nil then o = UIParent end
    if o == UIParent or o == WorldFrame then return 0, 0, ROOT_W, ROOT_H end
    if o._rv == V then return o._l, o._b, o._r, o._t end
    if busy[o] then return nil end
    busy[o] = true
    local s = o:GetEffectiveScale()
    local xs, ys = {}, {}
    local points = o._points
    local sf = o._scrollOf
    if sf then
        local l, b, r, t = rect(sf)
        if l then xs[1], ys[1] = { 0, l - (sf._hs or 0) * s }, { 1, t + (sf._vs or 0) * s } end
    else
        if (not points or #points == 0) and o._thumbOf then points = nil end
        for _, p in ipairs(points or {}) do
            local l, b, r, t = rect(p[2] or o._parent)
            if l then
                local rp = p[3] or p[1]
                local fx, fy = FX[rp] or .5, FY[rp] or .5
                xs[#xs + 1] = { FX[p[1]] or .5, l + (r - l) * fx + (p[4] or 0) * s }
                ys[#ys + 1] = { FY[p[1]] or .5, b + (t - b) * fy + (p[5] or 0) * s }
            end
        end
    end
    busy[o] = nil
    local l, b, r, t
    if #xs > 0 then
        local function span(list, size)
            local lo, hi, mid
            for _, e in ipairs(list) do if e[1] == 0 then lo = lo or e[2] elseif e[1] == 1 then hi = hi or e[2] else mid = mid or e[2] end end
            if lo and hi then return lo, hi end
            if lo and mid and not size then return lo, 2 * mid - lo end
            size = size or 0
            if lo then return lo, lo + size end
            if hi then return hi - size, hi end
            return mid - size / 2, mid + size / 2
        end
        local w = (o._w or 0) > 0 and o._w * s or nil
        local both = 0
        for _, e in ipairs(xs) do if e[1] == 0 then both = both % 2 + (both >= 2 and 2 or 0) + (both % 2 == 0 and 1 or 0) elseif e[1] == 1 and both < 2 then both = both + 2 end end
        if o._kind == "FontString" and not w and both ~= 3 then w = (textSize(o)) * s end
        l, r = span(xs, w)
        local h = (o._h or 0) > 0 and o._h * s or nil
        if o._kind == "FontString" and not h then local _, th = textSize(o, (r - l) / s) h = th * s end
        b, t = span(ys, h)
    end
    o._l, o._b, o._r, o._t, o._rv = l, b, r, t, V
    return l, b, r, t
end
RECT = rect
local function own(o, i) local v = select(i, rect(o)); return v and v / o:GetEffectiveScale() end
function Obj:GetLeft() return own(self, 1) end
function Obj:GetBottom() return own(self, 2) end
function Obj:GetRight() return own(self, 3) end
function Obj:GetTop() return own(self, 4) end
function Obj:GetRect() local l, b, r, t = rect(self) if not l then return end local s = self:GetEffectiveScale() return l / s, b / s, (r - l) / s, (t - b) / s end
function Obj:GetCenter() local l, b, r, t = rect(self) if not l then return end local s = self:GetEffectiveScale() return (l + r) / 2 / s, (b + t) / 2 / s end
function Obj:GetWidth()
    if self._scrollOf or not self._points or #self._points == 0 then return self._w or 0 end
    local l, _, r = rect(self); return l and (r - l) / self:GetEffectiveScale() or self._w or 0
end
function Obj:GetHeight()
    if self._scrollOf or not self._points or #self._points == 0 then return self._h or 0 end
    local _, b, _, t = rect(self); return b and (t - b) / self:GetEffectiveScale() or self._h or 0
end
function Obj:GetSize() return self:GetWidth(), self:GetHeight() end
function Obj:IsMouseOver() return self == HOVER end
function Obj:GetFrameLevel() return self._level or 1 end
function Obj:SetFrameLevel(l) local d = l - (self._level or 1); self._level = l; for _, c in ipairs(self._children) do if c._level then c:SetFrameLevel(c._level + d) end end end
function Obj:SetFrameStrata(s) self._strata = s end
function Obj:GetFrameStrata() local o = self while o do if o._strata then return o._strata end o = o._parent end return "MEDIUM" end
function Obj:Raise() end
function Obj:GetName() for _, n in ipairs({ self._name }) do return n end end
function Obj:GetNumChildren() return #self._children end
function Obj:SetClipsChildren(v) self._clips = v end

------------------------------------------------------------------ text, buttons, edit boxes
function Obj:SetText(t) if self._kind == "Button" or self._kind == "CheckButton" then
        if not self._fs then self._fs = self:CreateFontString(nil, "OVERLAY", "GameFontNormal"); self._fs:SetPoint("CENTER") end
        self._fs:SetText(t)
    end
    self._text = t; moved()
    if self._kind == "EditBox" and self._scripts.OnTextChanged then self._scripts.OnTextChanged(self, false) end
end
function Obj:SetFormattedText(f, ...) self:SetText(f:format(...)) end
function Obj:SetFontString(fs) self._fs = fs; if not fs._points or #fs._points == 0 then fs:SetPoint("CENTER") end end
function Obj:GetFontString() return self._fs end
function Obj:GetStringWidth() return (textSize(self, (self._w or 0) > 0 and self._w or (self._points and #self._points > 1 and self:GetWidth()) or nil)) end
function Obj:GetUnboundedStringWidth() return (textSize(self)) end
function Obj:GetWrappedWidth() return self:GetStringWidth() end
function Obj:GetTextWidth() return self._fs and textSize(self._fs) or 0 end
function Obj:GetStringHeight() local _, h = textSize(self, (self._w or 0) > 0 and self._w or (self._points and #self._points > 1 and self:GetWidth()) or nil) return h end
function Obj:GetNumLines() local _, _, n = textSize(self, self:GetWidth()) return n or 0 end
function Obj:IsTruncated() return self._wrap == false and self:GetWidth() + .5 < (textSize(self)) end
function Obj:SetWordWrap(v) self._wrap = v moved() end
function Obj:SetMaxLines(n) self._maxLines = n moved() end
function Obj:SetSpacing(n) self._spacing = n moved() end
function Obj:SetJustifyH(j) self._jh = j end
function Obj:SetJustifyV(j) self._jv = j end
function Obj:SetTextColor(r, g, b, a) self._color = { r, g, b, a or 1 }; self._ownColor = true end
function Obj:GetTextColor() local c = self._color or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end
function Obj:SetShadowColor() end
function Obj:SetTextInsets(l, r, t, b) self._insets = { l, r, t, b } end
function Obj:HasFocus() return false end
function Obj:SetAutoFocus() end
function Obj:IsEnabled() return self._enabled ~= false end
function Obj:Enable() if self._enabled == false then self._enabled = true; if self._scripts.OnEnable then self._scripts.OnEnable(self) end end end
function Obj:Disable() if self._enabled ~= false then self._enabled = false; if self._scripts.OnDisable then self._scripts.OnDisable(self) end end end
function Obj:SetEnabled(v) if v then self:Enable() else self:Disable() end end

------------------------------------------------------------------ pictures
function Obj:SetTexture(t) self._tex, self._atlas, self._fill, self._grad = t, nil, nil, nil end
function Obj:SetAtlas(a) self._atlas, self._tex, self._fill = a, "atlasfile", nil end
function Obj:SetColorTexture(r, g, b, a) self._fill = { r, g, b, a or 1 }; self._tex, self._grad, self._atlas = nil, nil, nil end
function Obj:SetVertexColor(r, g, b, a) self._vc = { r, g, b, a or 1 }; self._grad = nil; if self._kind == "FontString" then self:SetTextColor(r, g, b, a) end end
function Obj:GetVertexColor() local c = self._vc or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end
function Obj:SetGradient(o, c1, c2) self._grad = { o, c1.r, c1.g, c1.b, c1.a, c2.r, c2.g, c2.b, c2.a } end
function Obj:SetTexCoord(...) self._tc = { ... } end
function Obj:GetTexCoord() return 0, 0, 0, 1, 1, 0, 1, 1 end
function Obj:SetRotation(r) self._rot = r end
function Obj:SetBackdrop(b) self._bd = b; self._bdc = self._bdc or { 1, 1, 1, 1 }; self._bbc = self._bbc or { 1, 1, 1, 1 }; if b then self._bdc, self._bbc = { 1, 1, 1, 1 }, { 1, 1, 1, 1 } end end
function Obj:SetBackdropColor(r, g, b, a) self._bdc = { r, g, b, a or 1 } end
function Obj:SetBackdropBorderColor(r, g, b, a) self._bbc = { r, g, b, a or 1 } end
function Obj:GetBackdropBorderColor() return unpack(self._bbc or { 1, 1, 1, 1 }) end
function Obj:GetBackdropColor() return unpack(self._bdc or { 1, 1, 1, 1 }) end
local function part(key, layer, sub)
    return function(self) if not self[key] then self[key] = self:CreateTexture(nil, layer, nil, sub); self[key]:SetAllPoints() end return self[key] end,
        function(self, t, blend)
            if type(t) == "table" then self[key] = t if not t._points or #t._points == 0 then t:SetAllPoints() end if layer == "HIGHLIGHT" then t._layer = 5 end return end
            if t == nil then if self[key] then self[key]:SetTexture(nil) end return end
            local o = self[key]; if not o then o = self:CreateTexture(nil, layer, nil, sub); o:SetAllPoints(); self[key] = o end
            o:SetTexture(t) end
end
Obj.GetNormalTexture, Obj.SetNormalTexture = part("_nt", "ARTWORK", -1)
Obj.GetPushedTexture, Obj.SetPushedTexture = part("_pt", "HIGHLIGHT")
Obj.GetHighlightTexture, Obj.SetHighlightTexture = part("_ht", "HIGHLIGHT")
Obj.GetDisabledTexture, Obj.SetDisabledTexture = part("_dt", "HIGHLIGHT")
Obj.GetCheckedTexture, Obj.SetCheckedTexture = part("_ct", "OVERLAY")
function Obj:SetNormalAtlas(a) self:GetNormalTexture():SetAtlas(a) end
function Obj:SetHighlightAtlas(a) self:GetHighlightTexture():SetAtlas(a) end
function Obj:SetPushedAtlas(a) self:GetPushedTexture():SetAtlas(a) end
function Obj:SetStartPoint(p, rel, x, y) self._p1 = { p, rel, x or 0, y or 0 } end
function Obj:SetEndPoint(p, rel, x, y) self._p2 = { p, rel, x or 0, y or 0 } end
function Obj:SetThickness(t) self._thick = t end

------------------------------------------------------------------ sliders and scroll frames
function Obj:GetThumbTexture() if not self._th then self._th = self:CreateTexture(nil, "OVERLAY"); self._th._thumbOf = self; self._th._art = "thumb" end return self._th end
function Obj:SetThumbTexture(t) local th = self:GetThumbTexture() if type(t) == "table" then self._th = t; t._thumbOf = self else th:SetTexture(t) end end
function Obj:SetOrientation(o) self._orient = o end
function Obj:SetValue(v) self._value = v; if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, v) end end
function Obj:SetStatusBarTexture(t) self._sb = t end
function Obj:GetStatusBarTexture() self._sbt = self._sbt or self:CreateTexture() return self._sbt end
function Obj:SetStatusBarColor(r, g, b, a) self._sbc = { r, g, b, a or 1 } end
function Obj:SetScrollChild(c) self._child = c; c._scrollOf = self; if c._parent ~= self then c:SetParent(self) end moved() end
function Obj:GetScrollChild() return self._child end
function Obj:SetVerticalScroll(v) self._vs = v; moved() end
function Obj:SetHorizontalScroll(v) self._hs = v; moved() end
function Obj:GetVerticalScroll() return self._vs or 0 end
function Obj:GetHorizontalScroll() return self._hs or 0 end
function Obj:GetVerticalScrollRange() local c = self._child if not c then return 0 end return math.max(0, c:GetHeight() * c:GetScale() - self:GetHeight()) end
function Obj:GetHorizontalScrollRange() local c = self._child if not c then return 0 end return math.max(0, c:GetWidth() * c:GetScale() - self:GetWidth()) end
function Obj:IsPlaying() return false end
function Obj:GetID() return 1 end

------------------------------------------------------------------ the tooltip, as lines of text (drawn by view.py)
function Obj:SetOwner(o, anchor) self._lines = {}; self._owner, self._anchor = o, anchor; self._shown = true end
function Obj:AddLine(t, r, g, b, wrap) self._lines[#self._lines + 1] = { tostring(t), nil, r or 1, g or .82, b or 0, wrap } end
function Obj:AddDoubleLine(t, u, r, g, b, r2, g2, b2) self._lines[#self._lines + 1] = { tostring(t), tostring(u), r or 1, g or .82, b or 0, nil, r2 or 1, g2 or .82, b2 or 0 } end
function Obj:GetOwner() return self._owner end

RELAYOUT = moved
UIParent._level, UIParent._order = 0, 0

------------------------------------------------------------------ everything to draw, from back to front
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
function COLLECT(...)
    local frames = {}
    local function walk(f, alpha, clip)
        if not f._shown then return end
        alpha = alpha * (f._alpha or 1)
        frames[#frames + 1] = { f = f, alpha = alpha, clip = clip }
        local inner = clip
        if f._kind == "ScrollFrame" or f._clips then
            local l, b, r, t = rect(f)
            if l then
                if clip then l, b, r, t = math.max(l, clip[1]), math.max(b, clip[2]), math.min(r, clip[3]), math.min(t, clip[4]) end
                inner = { l, b, r, t }
            end
        end
        for _, c in ipairs(f._children) do walk(c, alpha, (c._scrollOf == f or f._clips) and inner or clip) end
    end
    for _, f in ipairs({ ... }) do walk(f, 1) end
    table.sort(frames, function(a, b)
        local sa, sb = STRATA[a.f:GetFrameStrata()] or 3, STRATA[b.f:GetFrameStrata()] or 3
        if sa ~= sb then return sa < sb end
        if a.f._level ~= b.f._level then return (a.f._level or 0) < (b.f._level or 0) end
        return (a.f._order or 0) < (b.f._order or 0)
    end)
    local out = {}
    local function add(e, op)
        op.alpha, op.clip = e.alpha * (op.alpha or 1), e.clip
        out[#out + 1] = op
    end
    for _, e in ipairs(frames) do
        local f = e.f
        local l, b, r, t = rect(f)
        local s = f:GetEffectiveScale()
        if l then
            if f._art and not (f._art == "check" and f.ewBox) then add(e, { kind = "art", art = f._art, l = l, b = b, r = r, t = t, s = s, on = f._checked and true or false, off = f._enabled == false }) end
            if f._bd then add(e, { kind = "backdrop", l = l, b = b, r = r, t = t, s = s, bg = f._bd.bgFile, edge = f._bd.edgeFile, size = f._bd.edgeSize or 0, bgc = f._bdc, edgec = f._bbc,
                inset = f._bd.insets and f._bd.insets.left or 0 }) end
            if f._kind == "StatusBar" and f._max then
                local v = math.max(0, math.min(1, ((f._value or 0) - (f._min or 0)) / math.max(.0001, f._max - (f._min or 0))))
                add(e, { kind = "tex", l = l, b = b, r = l + (r - l) * v, t = t, s = s, fill = f._sbc or { 1, 1, 1, 1 } })
            end
        end
        local regions = {}
        for _, g in ipairs(f._regions) do if g._shown and (g._layer ~= 5 or f == HOVER) and not g._mask and (g ~= f._ct or f._checked) then regions[#regions + 1] = g end end
        table.sort(regions, function(x, y)
            if x._layer ~= y._layer then return x._layer < y._layer end
            if x._sub ~= y._sub then return x._sub < y._sub end
            local tx, ty = x._kind == "FontString" and 1 or 0, y._kind == "FontString" and 1 or 0
            if tx ~= ty then return tx < ty end
            return x._order < y._order
        end)
        for _, g in ipairs(regions) do
            local gl, gb, gr, gt
            if g._thumbOf and l then
                local lo, hi, v = f._min or 0, f._max or 1, f._value or 0
                if f._scrolls then hi = f._scrolls:GetVerticalScrollRange(); lo, v = 0, f._scrolls._vs or 0 end
                local k = hi > lo and (v - lo) / (hi - lo) or 0
                local w, h = (g._w or 0) > 0 and g._w * s or 16 * s, (g._h or 0) > 0 and g._h * s or 16 * s
                if f._orient == "HORIZONTAL" then
                    local x = l + (r - l - w) * k; gl, gr, gb, gt = x, x + w, (b + t - h) / 2, (b + t + h) / 2
                else
                    local y = t - (t - b - h) * k; gl, gr, gb, gt = (l + r - w) / 2, (l + r + w) / 2, y - h, y
                end
                if not f._scrolls or hi > 0 then g._l, g._b, g._r, g._t, g._rv = gl, gb, gr, gt, -1 else gl = nil end
            elseif g._kind == "Line" and g._p1 and g._p2 then
                local function at(p) local a1, a2, a3, a4 = rect(p[2] or f); if a1 then return a1 + (a3 - a1) * (FX[p[1]] or .5) + p[3] * s, a2 + (a4 - a2) * (FY[p[1]] or .5) + p[4] * s end end
                local x1, y1 = at(g._p1); local x2, y2 = at(g._p2)
                if x1 and x2 then add(e, { kind = "line", l = x1, b = y1, r = x2, t = y2, w = (g._thick or 1) * s, fill = g._fill or g._vc or { 1, 1, 1, 1 }, alpha = g._alpha }) end
            else
                gl, gb, gr, gt = rect(g)
            end
            if gl and g._kind == "FontString" then
                if g._text and g._text ~= "" then
                    add(e, { kind = "text", l = gl, b = gb, r = gr, t = gt, s = s, text = tostring(g._text), size = (g._size or 12), color = g._color or { 1, 1, 1, 1 }, jh = g._jh or "CENTER", jv = g._jv or "MIDDLE",
                        wrap = g._wrap ~= false, spacing = g._spacing or 0, alpha = g._alpha, fixed = (g._w or 0) > 0 or (g._points and #g._points > 1), maxLines = g._maxLines or 0 })
                end
            elseif gl and (g._kind == "Texture") and g._art ~= "none" then
                add(e, { kind = "tex", l = gl, b = gb, r = gr, t = gt, s = s, tex = g._tex and tostring(g._tex) or nil, atlas = g._atlas, fill = g._fill, grad = g._grad, vc = g._vc, alpha = g._alpha,
                    tc = g._tc, rot = g._rot, desat = g._desat, art = g._art, round = g._round })
            end
        end
        if l and f._kind == "EditBox" and f._text and f._text ~= "" then
            local i = f._insets or { 0, 0, 0, 0 }
            add(e, { kind = "text", l = l + i[1] * s, b = b, r = r - i[2] * s, t = t, s = s, text = f._text, size = f._size or 12, color = f._color or { 1, 1, 1, 1 }, jh = "LEFT", jv = "MIDDLE", wrap = false, spacing = 0, fixed = true, maxLines = 0 })
        end
        if f._kind == "GameTooltip" and #f._lines > 0 then
            local ol, ob, orr, ot = rect(f._owner or UIParent)
            add(e, { kind = "tooltip", l = ol or 0, b = ob or 0, r = orr or 0, t = ot or 0, lines = f._lines, s = 1, anchor = f._anchor or "ANCHOR_RIGHT" })
        end
    end
    return out
end
