local _, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)

-- Our own dropdown menu (a popup list of buttons under a control): it doesn't depend on Blizzard's menus,
-- which change between client versions. options: { { name = , color = {r,g,b}, disabled = , checked = , line = } };
-- line: a thin line above it, between groups. With any `checked` given, the picked ones have a gold check in front.
-- Clicking the same control again closes it; picking an option closes it and calls onPick(option, index).
-- It opens under the control, or to its right with side = "right". title: a gold line on top (what the menu is about).
local ROW_H, PER_COL, PAD, LINE_H = 20, 18, 7, 9
local popup

local function build()
    local T = ns.Theme
    popup = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    T.EmberBox(popup) -- the bronze plate of Emberwake's own buttons and lists
    popup:SetBackdropColor(0.05, 0.04, 0.03, 0.99)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    popup.title = T.Text(popup, "body", "gold")
    popup.title:SetPoint("TOPLEFT", PAD + 5, -PAD - 3)
    popup.title:SetJustifyH("LEFT")
    popup.title:SetWordWrap(false)
    popup.buttons = {}
    -- a click anywhere else closes it (on its own control, that click toggles it)
    popup:SetScript("OnUpdate", function(self)
        if not IsMouseButtonDown then return end
        if (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) and not self:IsMouseOver()
            and not (self.anchor and self.anchor:IsMouseOver()) then
            self:Hide()
        end
    end)
    popup:Hide()
end

local function optionButton(i)
    local b = popup.buttons[i]
    if b then return b end
    b = CreateFrame("Button", nil, popup)
    b.text = ns.Theme.Text(b, "body")
    b.text:SetPoint("RIGHT", -5, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b.check = b:CreateTexture(nil, "ARTWORK")
    b.check:SetSize(16, 16)
    b.check:SetPoint("LEFT", 2, 0)
    b.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 3, math.floor(LINE_H / 2))
    b.line:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", -3, math.floor(LINE_H / 2))
    b.line:SetHeight(1)
    b.line:SetColorTexture(0.66, 0.53, 0.32, 0.45)
    b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    b:GetHighlightTexture():SetVertexColor(1, 0.80, 0.35, 0.14)
    popup.buttons[i] = b
    return b
end

function ns.PopupMenu(anchor, options, onPick, width, side, title)
    if not popup then build() end
    if popup:IsShown() and popup.anchor == anchor then popup:Hide() return end
    popup.anchor = anchor
    -- closes if the control that opened it goes away (the window closes, the view changes...)
    if not anchor.menuHooked then
        anchor.menuHooked = true
        anchor:HookScript("OnHide", function(self) if popup and popup.anchor == self then popup:Hide() end end)
    end
    local colW = width or 200
    local cols = math.max(1, math.ceil(#options / PER_COL))
    local top = -PAD
    popup.title:SetShown(title ~= nil)
    if title then
        popup.title:SetText(title)
        popup.title:SetWidth(cols * colW - 10)
        top = top - ROW_H
    end
    local checks = false
    for _, opt in ipairs(options) do if opt.checked ~= nil then checks = true end end
    local y, low = top, top
    for i, opt in ipairs(options) do
        local b = optionButton(i)
        if (i - 1) % PER_COL == 0 then y = top end
        local line = opt.line and (i - 1) % PER_COL > 0 or false
        if line then y = y - LINE_H end
        b.line:SetShown(line)
        b:SetSize(colW - 2, ROW_H)
        b.text:SetPoint("LEFT", checks and 20 or 5, 0)
        b.check:SetShown(opt.checked and true or false)
        b.text:SetText(opt.name)
        local c = opt.color or (opt.disabled and { 0.5, 0.5, 0.5 }) or { 1, 1, 1 }
        b.text:SetTextColor(c[1], c[2], c[3])
        b:SetEnabled(not opt.disabled)
        b:SetScript("OnClick", function()
            popup:Hide()
            onPick(opt, i)
        end)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", PAD + math.floor((i - 1) / PER_COL) * colW, y)
        b:Show()
        y = y - ROW_H
        low = math.min(low, y)
    end
    for i = #options + 1, #popup.buttons do popup.buttons[i]:Hide() end
    popup:SetSize(cols * colW + 2 * PAD - 2, PAD - low)
    popup:ClearAllPoints()
    if side == "right" then
        popup:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 2, 0)
    else
        popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    end
    popup:Show()
end

function ns.PopupMenu_Hide()
    if popup then popup:Hide() end
end

function ns.PopupMenu_Frame() return popup end -- (tests)

-- The menu is open and the mouse is over it (a click there is a pick, not a click elsewhere).
function ns.PopupMenu_IsMouseOver()
    return popup ~= nil and popup:IsShown() and popup:IsMouseOver() or false
end
