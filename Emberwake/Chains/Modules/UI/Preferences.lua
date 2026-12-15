local _, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)
local L = ns.L
local T = ns.Theme

-- Preferences window (opened with the main window's gear or with /chains prefs).
-- Basic settings, in ns.char: per character or shared by the account, as "Profile / Data" says.
-- (1.4.12, made anew) Laid out as the game's own settings: the sections in a column on the left, each a plate with
-- its icon; on the right the section's settings as rows, the name on the left and its control (a checkbox, a slider
-- with its value) on the right, a row lighting up under the mouse and a click anywhere on it ticking it. The window
-- is the main window's: dark stone, a bronze edge, the title on a soft ember light. The maintenance buttons (reset
-- the window, the zoom, the filters) are at the foot, under every section.
local WIDTH, HEIGHT = 720, 520
local SIDE_W = 176                 -- the column of sections
local PANEL_TOP, PANEL_H = 64, 360 -- where the pages start, and how tall they are
local X = SIDE_W + 18              -- the pages' left margin
local CONTENT_W = WIDTH - X - 22
local LABEL_W = CONTENT_W - 52     -- a setting's name: from the row's left to its control
local STEP = 34                    -- between rows: room for a name that wraps to a second line
local TRACKER_STEP = 30            -- the Tracker page has the most rows
local prefs

local function hasAtlas(name) return T.HasAtlas and T.HasAtlas(name) end

local function makeHeading(parent, y, text)
    local heading = T.Text(parent, "heading", "gold", "ARTWORK")
    heading:SetPoint("TOPLEFT", X + 4, y)
    heading:SetText(text)
    local line = T.Divider(parent)
    line:SetPoint("TOPLEFT", X, y - 19)
    line:SetWidth(CONTENT_W)
end

-- a setting's row: a soft light under the mouse, as the lines of the game's settings
local function makeRow(parent, y, h)
    local row = CreateFrame("Button", nil, parent)
    row:SetPoint("TOPLEFT", X, y)
    row:SetSize(CONTENT_W, h)
    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetPoint("TOPLEFT", 0, 0)
    hl:SetPoint("BOTTOMRIGHT", 0, 0)
    T.Gradient(hl, "HORIZONTAL", { 1, 0.80, 0.35, 0.10 }, { 1, 0.80, 0.35, 0.02 })
    hl:Hide()
    row:SetScript("OnEnter", function() hl:Show() end)
    row:SetScript("OnLeave", function() hl:Hide() end)
    row.hl = hl
    return row
end

-- A slider row: the name and its value on the left, the game's options slider on the right.
local function makeSlider(parent, y, getValue, setValue, labelFor)
    local row = makeRow(parent, y, 40)
    local label = T.Text(row, "body", "text", "ARTWORK")
    label:SetPoint("LEFT", 8, 0)
    label:SetWidth(CONTENT_W * 0.42)
    label:SetJustifyH("LEFT")

    local slider = CreateFrame("Slider", nil, row)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(CONTENT_W * 0.52, 18)
    slider:SetPoint("RIGHT", -10, 0)
    slider:SetMinMaxValues(0.1, 1.0)
    slider:SetValueStep(0.05)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    T.StyleSlider(slider)
    slider:HookScript("OnEnter", function() row.hl:Show() end)
    slider:HookScript("OnLeave", function() row.hl:Hide() end)

    local refreshing = false
    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value * 20 + 0.5) / 20 -- in 5 % steps
        label:SetText(labelFor(value))
        if not refreshing then setValue(value) end
    end)
    function slider.Refresh()
        refreshing = true
        local value = getValue()
        slider:SetValue(value)
        label:SetText(labelFor(value))
        refreshing = false
    end
    return slider
end

-- A checkbox row: the name on the left (wrapping if long), the game's slim checkbox on the right; a click anywhere on
-- the row ticks it.
local function makeCheck(parent, y, text, getValue, setValue)
    local row = makeRow(parent, y, 28)
    local minimal = hasAtlas("checkbox-minimal") and hasAtlas("checkmark-minimal")
    local check = CreateFrame("CheckButton", nil, row, (not minimal) and "UICheckButtonTemplate" or nil)
    check:SetSize(minimal and 20 or 24, minimal and 20 or 24)
    check:SetPoint("RIGHT", -10, 0)
    if minimal then
        local n = check:CreateTexture(nil, "ARTWORK")
        n:SetAtlas("checkbox-minimal")
        n:SetAllPoints()
        check:SetNormalTexture(n)
        local c = check:CreateTexture(nil, "OVERLAY")
        c:SetAtlas("checkmark-minimal")
        c:SetAllPoints()
        check:SetCheckedTexture(c)
        local hl = check:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAtlas("checkbox-minimal")
        hl:SetAllPoints()
        hl:SetBlendMode("ADD")
        hl:SetAlpha(0.4)
    end
    local label = T.Text(row, "body", "text", "ARTWORK")
    label:SetPoint("LEFT", 8, 0)
    -- a long text (or a longer translation) wraps to a second line instead of running under the box
    label:SetWidth(LABEL_W)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(true)
    label:SetText(text)
    check:SetScript("OnClick", function(self) setValue(self:GetChecked() and true or false) end)
    check:HookScript("OnEnter", function() row.hl:Show() end)
    check:HookScript("OnLeave", function() row.hl:Hide() end)
    row:SetScript("OnClick", function() check:Click() end)
    function check.Refresh() check:SetChecked(getValue() and true or false) end
    return check
end

local function create()
    prefs = CreateFrame("Frame", "EmberwakeChainsPreferencesFrame", UIParent, "BackdropTemplate")
    prefs:SetSize(WIDTH, HEIGHT)
    prefs:SetPoint("CENTER")
    prefs:SetFrameStrata("DIALOG")
    prefs:SetClampedToScreen(true)
    -- the main window's look: dark stone, a soft light from the top, the bronze edge
    T.SigilBackground(prefs)
    local base = prefs:CreateTexture(nil, "BACKGROUND", nil, -3)
    base:SetAllPoints()
    base:SetColorTexture(0.03, 0.025, 0.02, 0.97)
    prefs:SetMovable(true)
    prefs:EnableMouse(true)
    prefs:RegisterForDrag("LeftButton")
    prefs:SetScript("OnDragStart", prefs.StartMoving)
    prefs:SetScript("OnDragStop", prefs.StopMovingOrSizing)
    tinsert(UISpecialFrames, "EmberwakeChainsPreferencesFrame")

    -- the title on a soft ember light, a fine line under it
    local band = T.SoftBand(prefs, "BACKGROUND", 2, 44, 0.45, 0.25, 0.06, 0.38, 90)
    band:SetPoint("TOPLEFT", 6, -6)
    band:SetPoint("TOPRIGHT", -6, -6)
    local title = T.Text(prefs, "title", "gold", "ARTWORK")
    T.Font(title, "logo", "gold")
    title:SetPoint("TOPLEFT", 22, -16)
    title:SetText(L["Preferences"])
    local sub = T.Text(prefs, "small", "muted", "ARTWORK")
    sub:SetPoint("LEFT", title, "RIGHT", 10, -2)
    sub:SetText("Emberwake: " .. L["Quest Chains"])
    local rule = T.Divider(prefs)
    rule:SetPoint("TOPLEFT", 12, -50)
    rule:SetPoint("RIGHT", prefs, "RIGHT", -12, 0)

    local close = T.CreateToolButton(prefs, "close", 24, CLOSE or L["Close"], { atlas = { "common-icon-redx" }, inset = 10 })
    close:SetPoint("TOPRIGHT", -14, -14)
    close:SetScript("OnClick", function() prefs:Hide() end)

    -- the column of sections on the left, on a darker strip with a bronze line on its right
    local side = prefs:CreateTexture(nil, "BACKGROUND", nil, 1)
    side:SetPoint("TOPLEFT", 6, -PANEL_TOP + 8)
    side:SetPoint("BOTTOMLEFT", 6, 6)
    side:SetWidth(SIDE_W - 6)
    T.Gradient(side, "HORIZONTAL", { 0, 0, 0, 0.35 }, { 0, 0, 0, 0.15 })
    local sideEdge = prefs:CreateTexture(nil, "BORDER")
    sideEdge:SetPoint("TOPLEFT", SIDE_W, -PANEL_TOP + 8)
    sideEdge:SetPoint("BOTTOMLEFT", SIDE_W, 6)
    sideEdge:SetWidth(1)
    sideEdge:SetColorTexture(T.BRONZE[1], T.BRONZE[2], T.BRONZE[3], 0.5)

    local SECTIONS = {
        { L["General"], "Interface\\Icons\\INV_Misc_Book_09" },
        { L["Interface & Opacity"], "Interface\\Icons\\INV_Misc_Spyglass_03" },
        { L["Tracker & Waypoints"], "Interface\\Icons\\INV_Misc_Map_01" },
        { L["Profile / Data"], "Interface\\Icons\\INV_Misc_Note_01" },
    }
    local pages, tabs = {}, {}
    local function showTab(index)
        for i, page in ipairs(pages) do
            local on = i == index
            page:SetShown(on)
            T.SetButtonStyle(tabs[i], on and "primary" or "ghost")
            tabs[i].icon:SetDesaturated(not on)
            tabs[i].icon:SetAlpha(on and 1 or 0.75)
        end
        prefs.tab = index
    end
    for i, spec in ipairs(SECTIONS) do
        local tab = T.CreateGhostButton(prefs, spec[1], SIDE_W - 22, 34)
        tab:SetPoint("TOPLEFT", 14, -PANEL_TOP - 4 - (i - 1) * 40)
        local fs = tab:GetFontString()
        tab.icon = tab:CreateTexture(nil, "ARTWORK")
        tab.icon:SetSize(20, 20)
        tab.icon:SetPoint("LEFT", 9, 0)
        tab.icon:SetTexture(spec[2])
        tab.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if tab.icon.SetMask then pcall(tab.icon.SetMask, tab.icon, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
        if fs then
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", tab.icon, "RIGHT", 8, 0)
            fs:SetPoint("RIGHT", -6, 0)
            fs:SetJustifyH("LEFT")
        end
        tab:SetScript("OnClick", function() showTab(i) end)
        tabs[i] = tab
        local page = CreateFrame("Frame", nil, prefs)
        page:SetPoint("TOPLEFT", 0, -PANEL_TOP)
        page:SetSize(WIDTH, PANEL_H)
        pages[i] = page
    end
    local general, interface, tracker, profile = pages[1], pages[2], pages[3], pages[4]
    prefs.pages, prefs.tabs, prefs.ShowTab = pages, tabs, showTab

    local widgets = {}
    local note = T.Text(prefs, "small", "muted", "ARTWORK")
    note:SetPoint("BOTTOM", prefs, "BOTTOMLEFT", X + CONTENT_W / 2, 50)
    local function refreshAll()
        for _, widget in ipairs(widgets) do widget.Refresh() end
        note:SetText(ns.IsPerCharacter() and L["Settings are saved for this character only."]
            or L["Settings are shared by all your characters."])
    end

    -- The widgets are made in this order (the tests count on it); each goes on its tab's page, at its own y.
    makeHeading(general, -8, L["General"])
    makeHeading(general, -142, L["Quest Log"])
    makeHeading(interface, -8, L["Main window"])
    makeHeading(tracker, -8, L["Tracker & Waypoints"])
    makeHeading(profile, -8, L["Profile / Data"])

    -- As in Embolsao: decides where everything below is kept (Modules/Settings, ns.SetPerCharacter).
    widgets[#widgets + 1] = makeCheck(profile, -34, L["Character specific preferences"],
        function() return ns.IsPerCharacter() end,
        function(value)
            ns.SetPerCharacter(value)
            refreshAll()
        end)

    widgets[#widgets + 1] = makeSlider(interface, -34,
        function() return ns.char.windowAlpha or 1 end,
        function(value) ns.char.windowAlpha = value end,
        function(value) return L["Opacity: %d%%"]:format(math.floor(value * 100 + 0.5)) end)

    widgets[#widgets + 1] = makeSlider(interface, -82,
        function() return ns.char.fadeAlpha or 0.5 end,
        function(value) ns.char.fadeAlpha = value end,
        function(value) return L["Opacity while moving: %d%%"]:format(math.floor(value * 100 + 0.5)) end)

    widgets[#widgets + 1] = makeSlider(interface, -130,
        function() return ns.char.fadeAlphaCombat or 1 end,
        function(value) ns.char.fadeAlphaCombat = value end,
        function(value) return L["Opacity in combat: %d%%"]:format(math.floor(value * 100 + 0.5)) end)

    widgets[#widgets + 1] = makeCheck(general, -34, L["Show the minimap button"],
        function() return ns.Minimap_IsShown() end,
        function(value) ns.Minimap_SetShown(value) end)

    widgets[#widgets + 1] = makeCheck(general, -34 - STEP, L["Show chat messages at startup"],
        function() return not ns.char.quiet end,
        function(value) ns.char.quiet = (not value) or nil end)

    widgets[#widgets + 1] = makeCheck(general, -168, L["Sync with Blizzard Quest Log"],
        function() return ns.char.openWithQuestLog end,
        function(value) ns.char.openWithQuestLog = value or nil end)

    widgets[#widgets + 1] = makeCheck(general, -168 - STEP, L["Always open on the Quest Log"],
        function() return ns.char.openOnQuestLog end,
        function(value) ns.char.openOnQuestLog = value or nil end)

    widgets[#widgets + 1] = makeCheck(interface, -186, L["Click-through in combat"],
        function() return ns.char.clickThroughCombat end,
        function(value) ns.char.clickThroughCombat = value or nil end)

    widgets[#widgets + 1] = makeCheck(interface, -186 - STEP, L["Click-through while moving"],
        function() return ns.char.clickThroughMoving end,
        function(value) ns.char.clickThroughMoving = value or nil end)

    widgets[#widgets + 1] = makeCheck(tracker, -34 - TRACKER_STEP, L["Autofocus tracked quests"],
        function() return ns.char.focusAuto end,
        function(value) ns.Focus_SetAuto(value) end)

    -- off unless ticked: the focus follows the player, switching quests by distance as they go
    widgets[#widgets + 1] = makeCheck(tracker, -34 - 2 * TRACKER_STEP, L["Live focus: switch to the nearest quest as you go"],
        function() return ns.char.focusLive end,
        function(value) ns.Focus_SetLive(value) end)

    -- on unless switched off: saved as false, since nil means "never chosen"
    widgets[#widgets + 1] = makeCheck(tracker, -34 - 3 * TRACKER_STEP, L["Follow Blizzard's quest tracker"],
        function() return ns.char.followBlizzardFocus ~= false end,
        function(value)
            ns.char.followBlizzardFocus = value
            if value then ns.Focus_FollowBlizzard() end
        end)

    widgets[#widgets + 1] = makeCheck(tracker, -34 - 4 * TRACKER_STEP, L["Focusing here also sets Blizzard's quest tracker"],
        function() return ns.char.setBlizzardFocus ~= false end,
        function(value) ns.char.setBlizzardFocus = value end)

    widgets[#widgets + 1] = makeCheck(general, -34 - 2 * STEP, L["Hide empty or completed categories"],
        function() return ns.char.hideDone end,
        function(value)
            ns.char.hideDone = value or nil
            ns.UI_Refresh()
        end)

    -- off unless ticked: the game's own tracker stays as it is by default
    widgets[#widgets + 1] = makeCheck(tracker, -34 - 5 * TRACKER_STEP, L["Hide Blizzard's objective tracker"],
        function() return ns.char.hideBlizzardTracker end,
        function(value)
            ns.char.hideBlizzardTracker = value or nil
            ns.Tracker_Apply()
        end)

    -- off unless ticked: Tab is the player's own key by default
    widgets[#widgets + 1] = makeCheck(tracker, -34 - 6 * TRACKER_STEP, L["Tab targets quest creatures and turn-in NPCs first"],
        function() return ns.char.tabTarget end,
        function(value)
            ns.char.tabTarget = value or nil
            ns.Focus_UpdateTargeting()
        end)

    -- on unless switched off: off, nothing pops up while questing (the focus window, waypoints, map markers)
    widgets[#widgets + 1] = makeCheck(tracker, -34, L["Quest helpers: waypoints and map markers"],
        function() return not ns.HelpersOff() end,
        function(value) ns.Focus_SetHelpers(value) end)

    -- Distance units: automatic by the server's region (meters outside the US, yards in it), or one forced. A drop-down at
    -- the foot of the General page; its text says the choice.
    do
        local UNITS = { { value = nil, name = L["Automatic"] }, { value = "m", name = L["Meters"] }, { value = "yd", name = L["Yards"] } }
        local unitButton = T.CreateGhostButton(general, nil, 260, 22)
        unitButton:SetPoint("TOPLEFT", X + 8, -246)
        local unitText = unitButton:GetFontString()
        if unitText then unitText:ClearAllPoints(); unitText:SetPoint("LEFT", 8, 0); unitText:SetPoint("RIGHT", -18, 0); unitText:SetJustifyH("LEFT") end
        T.SetGlyph(unitButton, "chevronDown", "RIGHT", -9, 0)
        local function label()
            local shown = L["Automatic"]
            for _, u in ipairs(UNITS) do
                if u.value == ns.char.distanceUnit then shown = u.name end
            end
            if not ns.char.distanceUnit then shown = shown .. " (" .. (ns.UseMetric() and L["Meters"] or L["Yards"]) .. ")" end
            return L["Distance units: %s"]:format(shown)
        end
        unitButton:SetScript("OnClick", function(self)
            local options = {}
            for i, u in ipairs(UNITS) do options[i] = { name = u.name } end
            ns.PopupMenu(self, options, function(_, i)
                ns.char.distanceUnit = UNITS[i].value
                self:SetText(label())
                ns.Focus_Refresh()
                ns.Search_Refresh()
            end, 260)
        end)
        widgets[#widgets + 1] = { Refresh = function() unitButton:SetText(label()) end }
        prefs.unitButton = unitButton
    end

    -- each view (the tree, the search, the quest log, the tracked quests, the ones to turn in) keeps its own filters; on,
    -- they are one for all of them. Off unless ticked.
    widgets[#widgets + 1] = makeCheck(profile, -34 - STEP, L["Same filters in every view"],
        function() return ns.char.sharedFilters end,
        function(value)
            ns.char.sharedFilters = value or nil
            ns.UI_FiltersChanged()
        end)

    -- off unless ticked: Questie's tracker opens the game's quest log, as Questie does on its own
    widgets[#widgets + 1] = makeCheck(tracker, -34 - 7 * TRACKER_STEP, L["Clicking a quest in Questie's tracker opens it here"],
        function() return ns.char.questieOpensHere end,
        function(value) ns.char.questieOpensHere = value or nil end)

    -- the maintenance buttons, at the foot under every section
    local footer = T.Divider(prefs)
    footer:SetPoint("BOTTOMLEFT", X, 70)
    footer:SetWidth(CONTENT_W)
    local buttons = {
        { L["Reset window position"], function() ns.UI_ResetWindow() end },
        { L["Reset zoom"], function() ns.UI_SetZoom(1) end },
        { L["Reset filters"], function()
            ns.char.filters = {} -- every view's
            ns.char.viewFilters = nil
            ns.UI_SyncFilters()
        end },
    }
    local buttonW = (CONTENT_W - (#buttons - 1) * 8) / #buttons
    for i, spec in ipairs(buttons) do
        local button = T.CreateGhostButton(prefs, spec[1], buttonW, 26)
        button:SetPoint("BOTTOMLEFT", X + (i - 1) * (buttonW + 8), 16)
        button:SetScript("OnClick", spec[2])
    end

    prefs:SetScript("OnShow", refreshAll)
    showTab(1)
    prefs:Hide() -- frames are born shown: hidden until the first Prefs_Toggle (which would close it otherwise)
end

function ns.Prefs_IsShown()
    return prefs ~= nil and prefs:IsShown()
end

function ns.Prefs_Toggle()
    if not prefs then create() end
    prefs:SetShown(not prefs:IsShown())
end
