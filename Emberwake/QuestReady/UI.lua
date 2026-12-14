-- QuestReady: windows: settings (/qready), hidden quests (/qready hidden), the world map button

local ADDON, ns = ...

local UI = {}
ns.UI = UI
local widgets = {}   -- every checkbox and slider, so all windows stay in step

function UI.RefreshAll()
    for _, w in ipairs(widgets) do
        if w.Refresh and w:IsVisible() then w:Refresh() end
    end
end

-- A setting changed: do what it takes to apply it
function ns.SettingChanged(key)
    if key == "hideFQP" then ns.ApplyFQP(true)
    elseif key == "trackerMode" then
        ns.TrackerApplyMode()
        if ns.db.trackerMode and ns.QuestieTrackerOn() then ns.AskQuestieTrackerOff() end
    elseif key == "trackerColors" then if ns.Tracker and ns.Tracker.Recolor then ns.Tracker.Recolor() end
    elseif key == "trackerLength" then
        if ns.Tracker and ns.Tracker.Sync then ns.Tracker.Sync() end
    elseif key == "trackerMaxRegions" then
        if ns.Tracker and ns.Tracker.Trim then
            ns.Tracker.Trim()
            if ns.Tracker.UpdateButton then ns.Tracker.UpdateButton() end
            if ns.Tracker.Sync then ns.Tracker.Sync() end
        end
    elseif key == "trackerHeaders" then
        if ns.Tracker and ns.Tracker.LayoutHeaders then ns.Tracker.LayoutHeaders() end
        if ns.Tracker and ns.Tracker.UpdateButton then ns.Tracker.UpdateButton() end
    elseif key == "hideCompletaoFocus" then ns.ApplyCompletaoFocus()
    elseif key == "hideCompletaoPin" then ns.ApplyCompletaoPin()
    elseif key == "glowTarget" then ns.ApplyGlowSetting()
    elseif key == "mapButton" then if ns.UpdateMapButton then ns.UpdateMapButton() end
    elseif key == "showAvailable" or key == "showHandin" or key == "showDrop" then ns.Reaggregate()
    elseif key == "iconSize" or key == "showMinimap" or key == "enabled" or key == "nativeIcons" or key == "typeColors" then
        if ns.ready then ns.RedrawAll() end
    elseif key == "trackerChain" or key == "trackerLowLevel" then if ns.Tracker and ns.Tracker.Recolor then ns.Tracker.Recolor() end
    elseif key == "npcTooltip" or key == "learn" or key == "trackerAutoTick" then -- nothing to redo
    else ns.ScheduleRefresh(0.1) end
    UI.RefreshAll()
end

local function tooltipFor(frame, title, text)
    if not text then return end
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 1, 1)
        GameTooltip:AddLine(text, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- invert: the box is ticked when the setting is off
function UI.Check(parent, label, tip, key, invert, small)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(small and 19 or 24, small and 19 or 24)
    local txt = cb:CreateFontString(nil, "OVERLAY", small and "GameFontHighlightSmall" or "GameFontHighlight")
    txt:SetPoint("LEFT", cb, "RIGHT", small and 1 or 2, 0)
    txt:SetText(label)
    txt:SetJustifyH("LEFT")
    cb.label = txt
    cb:SetHitRectInsets(0, -math.min(260, txt:GetStringWidth() + 4), 0, 0)
    cb:SetScript("OnClick", ns.Protect("setting:" .. key, function(self)
        local on = self:GetChecked() and true or false
        if invert then on = not on end
        ns.db[key] = on
        ns.SettingChanged(key)
    end))
    tooltipFor(cb, label, tip)
    cb.Refresh = function(self)
        local on = ns.db[key] and true or false
        if invert then on = not on end
        self:SetChecked(on)
    end
    widgets[#widgets + 1] = cb
    return cb
end

function UI.Slider(parent, label, key, minV, maxV, step, fmt, width, tip)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width or 320, 38)
    local value = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    value:SetPoint("TOPRIGHT", -2, 0)
    value:SetWidth(40)
    value:SetJustifyH("RIGHT")
    local title = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOPLEFT", 4, 0)
    title:SetPoint("RIGHT", value, "LEFT", -6, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    title:SetText(label)

    local s = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetPoint("TOPLEFT", 4, -17)
    s:SetPoint("TOPRIGHT", -2, -17)
    s:SetHeight(17)
    s:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * step) end)

    local updating = false
    s:SetScript("OnValueChanged", ns.Protect("setting:" .. key, function(_, v)
        v = math.floor(v / step + 0.5) * step
        value:SetText(fmt(v))
        if updating or ns.db[key] == v then return end
        ns.db[key] = v
        ns.SettingChanged(key)
    end))
    tooltipFor(s, label, tip)
    holder.Refresh = function()
        updating = true
        s:SetValue(ns.db[key] or minV)
        updating = false
        value:SetText(fmt(ns.db[key] or minV))
    end
    widgets[#widgets + 1] = holder
    return holder
end

function UI.Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", ns.Protect("button:" .. text, onClick))
    return b
end

local function window(name, title, w, h)
    local f = CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(w, h)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    f:Hide()
    tinsert(UISpecialFrames, name)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("TOP", 0, -5)
    t:SetText(title)
    return f
end

UI.Window = window

local function scrollArea(parent, left, top, right, bottom)
    local sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", left, top)
    sf:SetPoint("BOTTOMRIGHT", right, bottom)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(10, 10)
    sf:SetScrollChild(content)
    return sf, content
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local settings

local LEGEND = {
    { "available", "You can accept this quest now" },
    { "handin", "Hand-in: you carry what it asks for" },
    { "drop", "The quest starts from an item found here" },
    { "locked", "Not yet: hover the marker to see why" },
}

local function buildSettings()
    settings = window("QuestReadyFrame", "Emberwake " .. (type(Emberwake_VERSION) == "string" and Emberwake_VERSION or ns.VERSION), 400, 560)
    local sf, c = scrollArea(settings, 12, -30, -32, 44)
    c:SetWidth(346)
    local y = -4
    local function place(w, indent, gap)
        w:SetPoint("TOPLEFT", c, "TOPLEFT", indent or 0, y)
        y = y - (w:GetHeight() + (gap or 0))
    end
    local function header(text)
        y = y - 8
        local h = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        h:SetPoint("TOPLEFT", c, "TOPLEFT", 2, y)
        h:SetText(text)
        y = y - 18
    end
    local function note(text)
        local n = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        n:SetPoint("TOPLEFT", c, "TOPLEFT", 4, y)
        n:SetWidth(338)
        n:SetJustifyH("LEFT")
        n:SetText(text)
        y = y - (n:GetStringHeight() + 6)
        return n
    end

    settings.legend = {}
    for i, def in ipairs(LEGEND) do
        local line = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        line:SetPoint("TOPLEFT", c, "TOPLEFT", 6, y)
        line.state, line.plain = def[1], def[2]
        line:SetText(ns.IconTag(def[1], 16) .. "   " .. def[2])
        settings.legend[i] = line
        y = y - 20
    end
    y = y - 2
    local hint = note("|cff999999Click a marker for a waypoint. Shift-click hides it.|r")

    header("Markers")
    place(UI.Check(c, "Show Emberwake quest markers", nil, "enabled"))
    place(UI.Check(c, "Also on the minimap", nil, "showMinimap"))
    note("|cff999999Which kinds of markers are shown: the round Show button at the top right of the map.|r")
    place(UI.Check(c, "Repeatable quests", nil, "showRepeatable"))
    place(UI.Check(c, "Hide low-level (grey) quests",
        "Plain low-level quests only. Still shown when grey: class, profession, active holiday, reputation, repeatable, hand-in and special quests, quests whose reward is a bag or an upgrade for you, and quests that unlock a quest still worth doing.",
        "hideTrivial"))
    y = y - 4
    place(UI.Slider(c, "Locked quests: levels above you", "lockedLevelRange", 0, 10, 1,
        function(v) return "+" .. v end, 338,
        "Quests you can't take yet because of their level are shown up to this many levels above yours."), 0, 6)
    place(UI.Slider(c, "Item-drop quests: levels below you", "dropLevelBelow", 0, 10, 1,
        function(v) return "-" .. v end, 338,
        "Quests that start from a dropped item are shown while they are at most this many levels below yours (lower ones give too little experience). With 'Low-level too' ticked on the map's Show menu they show at any level."), 0, 6)

    header("Look")
    place(UI.Slider(c, "Icon size", "iconSize", 12, 36, 1, function(v) return tostring(v) end, 338), 0, 6)
    place(UI.Check(c, "Use the game's own quest icons",
        "The ! and ? of the game itself, where this client has them. Off: Emberwake's own drawings.", "nativeIcons"))
    place(UI.Check(c, "Colour markers by quest type",
        "The ! or ? is tinted for special quests: your class colour for class quests, copper for profession quests, red-orange for dungeon and raid quests, blue for repeatable quests. Ordinary quests stay yellow, and so does a marker with different kinds on it. The tooltip names the kind.",
        "typeColors"))
    place(UI.Check(c, "Mark the selected spot",
        "The icon your waypoint arrow points to is drawn larger with a blue glow, on the map and the minimap; a spot without an icon gets a pin. TomTom's own dots on the map and minimap are switched off for this; its arrow stays.",
        "glowTarget"))
    place(UI.Check(c, "Quest info when you mouse over a quest giver", nil, "npcTooltip"))
    place(UI.Check(c, "Own Emberwake button on the world map",
        "Emberwake's marker types are in the map's own Show menu (the round button at the top right of the map). This adds a separate Emberwake button next to it as well.",
        "mapButton"))

    header("Quest tracker")
    place(UI.Check(c, "Quest list by region, lowest level first",
        "Emberwake's own quest list, in the place of the game's quest tracker (which is hidden while this is on). It shows the quests of the region you are in, lowest level first, and follows you from region to region. The quest you have selected is always on top, under its region's name. Click a quest's round icon to select it (on the map too, with the arrow; click again to unselect), its title to open it; shift-click stops tracking it, right-click gives a menu. The button at the top of the list lists your regions: tick more to have their quests listed underneath, each under its own name; untick to take them away. A quest the game files under a category (Cooking, Mage, ...) is also listed with the region it plays in, and can still be ticked by category. The quest you have selected is always listed, also from a region that isn't ticked. Untracking a quest by hand is remembered.\n\nQuestie's own tracker must be off for this (Emberwake asks). Switching this option off puts back what you were tracking.",
        "trackerMode"))
    place(UI.Check(c, "Clearer text colours in the list",
        "Quest titles: red and orange above your level, yellow fine for you, pale blue too low to give experience, green when ready to hand in. Objectives are white when untouched, light blue when started and pale green when done.",
        "trackerColors"), 16)
    place(UI.Check(c, "Region names above the quests",
        "Each region gets its name with a gold line above its quests (arrows to move it, a cross to take it away), and the button in the list's bar is called Regions and categories. Off: no names, and the button shows the first region.",
        "trackerHeaders"), 16)
    place(UI.Check(c, "Show the step in a quest chain",
        "Behind a quest that is part of a chain: (2/5) = the second of five quests. Worked out from Questie's data, along the longest way through the chain; quests for other races or classes don't count.",
        "trackerChain"), 16)
    place(UI.Check(c, "Show 'low level' behind quests",
        "Behind a quest that is too low to give experience and has nothing else going for it (no profession, class or repeatable quest, no reward still useful to you, unlocks nothing worth doing), so you can see which ones are safe to drop. Off: the title stays as it is; the pale blue colour still shows it is low.",
        "trackerLowLevel"), 16)
    place(UI.Check(c, "Switch a region on when something happens in it",
        "A region or category that isn't listed is switched on by itself when you accept a quest of it (also one that sends you there) or when an objective of one of its quests moves. It comes at the bottom of the list.",
        "trackerAutoTick"), 16)
    place(UI.Slider(c, "Quest list length (then it scrolls)", "trackerLength", 20, 120, 5, function(v) return v .. "%" end, 322,
        "How long the quest list may get before it scrolls. 100% = the standard, which leaves a strip at the bottom of the screen free. 120% = down to the bottom edge of the screen, 50% = half the standard. What doesn't fit: scroll the list with the mouse wheel (a note at the bottom says how many more). Active quests always stay in view. Put the regions you care about higher with the arrows."), 16, 4)
    place(UI.Slider(c, "Extra regions at most (besides your own)", "trackerMaxRegions", 1, 8, 1, function(v) return tostring(v) end, 322,
        "How many regions and categories can be ticked at once, not counting the region you are in (that one is always on top). Tick one more and the one ticked longest ago is switched off."), 16, 4)

    header("Learning")
    place(UI.Check(c, "Correct markers from what quest givers offer",
        "A quest giver that doesn't offer a marked quest: the marker is hidden until you level up or finish a related quest. One that offers an unmarked quest: it is shown from then on. Hand-in amounts are remembered.",
        "learn"))

    header("Other addons")
    local questie = UI.Button(c, "Set up Questie for Emberwake", 220, function() ns.SetupQuestie(false) end)
    tooltipFor(questie, "Set up Questie for Emberwake",
        "Changes Questie's settings, now, to what works best next to Emberwake:\n- Questie's available-quest icons off (Emberwake shows those)\n- with the tracker option above on: Questie's own tracker off (asks first, reloads the interface)\n\nNothing is enforced afterwards. Change Questie's settings as you like, and press this again if they get in Emberwake's way.")
    place(questie, 4, 6)
    if ns.IsLoaded("ForeverQuestPins") then
        place(UI.Check(c, "Hide Forever Quest Pins markers", "Those pins show many quests you can't take yet.", "hideFQP"))
    end
    if ns.IsLoaded("Completao") then
        place(UI.Check(c, "Hide Completao's pin on the world map",
            "The bouncing pin Completao puts on the map. Its waypoint arrow stays.", "hideCompletaoPin"))
        place(UI.Check(c, "Hide Completao's Focused Quest window",
            "The small window with the focused quest's next step. Completao keeps focusing quests and setting the waypoint; only the window is hidden.",
            "hideCompletaoFocus"))
    end
    y = y - 4
    local restore = UI.Button(c, "Restore other addons", 170, function()
        ns.RestoreOtherAddons()
        UI.RefreshAll()
    end)
    tooltipFor(restore, "Restore other addons",
        "Gives Questie, Forever Quest Pins, Completao and TomTom their own markers back, and switches Emberwake's tracker option off. Use this before removing Emberwake.")
    place(restore, 4, 8)
    c:SetHeight(-y + 8)

    settings.status = settings:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    settings.status:SetPoint("BOTTOMLEFT", 14, 30)

    local hiddenBtn = UI.Button(settings, "Hidden quests", 120, function() ns.ToggleHiddenPanel(true) end)
    hiddenBtn:SetPoint("BOTTOMLEFT", 12, 6)
    settings.hiddenBtn = hiddenBtn
    local refresh = UI.Button(settings, "Refresh", 80, function() ns.Refresh() end)
    refresh:SetPoint("LEFT", hiddenBtn, "RIGHT", 6, 0)
    local debug = UI.Button(settings, "Report", 80, function() ns.DebugCommand() end)
    debug:SetPoint("LEFT", refresh, "RIGHT", 6, 0)
    tooltipFor(debug, "Report", "Prints Emberwake's status and any errors it logged, and saves them for a bug report.")

    settings:SetScript("OnShow", ns.Protect("settingsShow", function(self)
        for _, line in ipairs(self.legend) do line:SetText(ns.IconTag(line.state, 16) .. "   " .. line.plain) end
        UI.RefreshAll()
        self.hiddenBtn:SetText(("Hidden quests (%d)"):format(ns.char and ns.HiddenCount() or 0))
        if not ns.ready then
            self.status:SetText("Waiting for Questie's database...")
        else
            local a, l = 0, 0
            for _, r in pairs(ns.ctx and ns.ctx.cache or {}) do
                if r and not r.hidden then
                    if r.state == "locked" or r.state == "handinMissing" then l = l + 1 else a = a + 1 end
                end
            end
            self.status:SetText(("%d quests open to you now, %d not yet"):format(a, l))
        end
    end))
end

function QuestReady_Toggle()
    if not settings then buildSettings() end
    settings:SetShown(not settings:IsShown())
end

---------------------------------------------------------------------------
-- Hidden quests
---------------------------------------------------------------------------
local panel
local ROW_H = 34

local function fillPanel()
    if not (panel and panel:IsShown()) then return end
    local list = ns.HiddenList()
    panel.rows = panel.rows or {}
    local c = panel.content
    local y = 0
    local lastKind
    local used = 0
    panel.headers = panel.headers or {}
    for _, h in pairs(panel.headers) do h:Hide() end
    for _, e in ipairs(list) do
        if e.kind ~= lastKind then
            lastKind = e.kind
            local h = panel.headers[e.kind]
            if not h then
                h = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                panel.headers[e.kind] = h
            end
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", c, "TOPLEFT", 2, y - 4)
            h:SetText(e.kind == "user" and "Hidden by you" or "Not offered by the quest giver (comes back by itself)")
            h:Show()
            y = y - 22
        end
        used = used + 1
        local row = panel.rows[used]
        if not row then
            row = CreateFrame("Frame", nil, c)
            row:SetSize(380, ROW_H)
            row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.title:SetPoint("TOPLEFT", 4, -2)
            row.title:SetWidth(296)
            row.title:SetJustifyH("LEFT")
            row.title:SetWordWrap(false)
            row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -2)
            row.sub:SetWidth(296)
            row.sub:SetJustifyH("LEFT")
            row.sub:SetWordWrap(false)
            row.btn = UI.Button(row, "Show", 64, function(self)
                ns.UnhideQuest(self:GetParent().questId)
                ns.ScheduleRefresh(0)
                fillPanel()
            end)
            row.btn:SetPoint("RIGHT", -4, 0)
            panel.rows[used] = row
        end
        row.questId = e.id
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", c, "TOPLEFT", 0, y)
        row.title:SetText((e.level > 0 and ("[" .. e.level .. "] ") or "") .. e.name)
        row.sub:SetText(e.npc .. ", " .. e.zone)
        row:Show()
        y = y - ROW_H
    end
    for i = used + 1, #panel.rows do panel.rows[i]:Hide() end
    c:SetHeight(math.max(10, -y))
    panel.empty:SetShown(#list == 0)
    panel.showAll:SetText(("Show all (%d)"):format(#list))
    panel.showAll:SetEnabled(#list > 0)
    if settings and settings:IsShown() then
        settings.hiddenBtn:SetText(("Hidden quests (%d)"):format(#list))
    end
    if ns.UpdateMapMenu then ns.UpdateMapMenu() end
end
ns.RefreshHiddenPanel = fillPanel

local function buildPanel()
    panel = window("QuestReadyHiddenFrame", "Emberwake: hidden quests", 440, 440)
    local intro = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", 16, -32)
    intro:SetWidth(408)
    intro:SetJustifyH("LEFT")
    intro:SetText("Quests you hid with Shift-click on their marker, and quests their quest giver didn't offer. \"Show\" brings one back. Marker types you switch off in the menu are not listed here: switch them on again in that menu.")
    local faded = UI.Check(panel, "Show hidden quests on the map, faded (Shift-click one to bring it back)", nil, "showHidden")
    faded:SetPoint("TOPLEFT", 12, -62)
    local sf, c = scrollArea(panel, 12, -90, -32, 40)
    c:SetWidth(384)
    panel.content = c
    panel.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    panel.empty:SetPoint("CENTER", sf, "CENTER", 0, 0)
    panel.empty:SetText("Nothing is hidden.")
    panel.showAll = UI.Button(panel, "Show all", 130, function()
        ns.UnhideAll()
        ns.ScheduleRefresh(0)
        fillPanel()
    end)
    panel.showAll:SetPoint("BOTTOMLEFT", 12, 8)
    local close = UI.Button(panel, "Close", 90, function() panel:Hide() end)
    close:SetPoint("BOTTOMRIGHT", -12, 8)
    panel:SetScript("OnShow", ns.Protect("hiddenShow", function()
        UI.RefreshAll()
        fillPanel()
    end))
end

function ns.ToggleHiddenPanel(show)
    if not ns.char then return end
    if not panel then buildPanel() end
    if show == nil then show = not panel:IsShown() end
    panel:SetShown(show)
    if show then panel:Raise() end
end

function ns.OnRefreshed()
    fillPanel()
    if ns.UpdateMapMenu then ns.UpdateMapMenu() end
end

---------------------------------------------------------------------------
-- World map button and its menu
---------------------------------------------------------------------------
local mapButton, menu

-- The marker types, as they appear in the map's Show menu and in QuestReady's own menu
local MENU_ROWS = {
    { "available", "Available", "showAvailable" },
    { "handin", "Hand-ins ready", "showHandin" },
    { "drop", "From items", "showDrop" },
    { "locked", "Locked", "showLocked", false, "Quests that need a level, reputation or profession skill." },
    { "locked", "Behind a quest", "showQuestLocked", false, "Quests that need another quest done first." },
    { "handinMissing", "Hand-ins to collect", "showHandinMissing", false, "Hand-ins you don't carry the items for." },
    { nil, "Low-level too", "hideTrivial", true, "Also shows grey quests that have nothing special left to offer, and item-drop quests at any level." },
    { nil, "Hidden, faded", "showHidden", false, "Draws quests you hid with Shift-click faded on the map. Shift-click one to bring it back." },
}

local function openSettings()
    if not (settings and settings:IsShown()) then QuestReady_Toggle() end
    if settings then settings:Raise() end
end

local function buildMenu()
    menu = CreateFrame("Frame", "QuestReadyMapMenu", WorldMapFrame, "BackdropTemplate")
    menu:SetFrameStrata("TOOLTIP")
    menu:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    menu:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
    menu:EnableMouse(true)
    menu:Hide()
    local y = -6
    menu.rows = {}
    for i, def in ipairs(MENU_ROWS) do
        local icon, label, key, invert, tip = def[1], def[2], def[3], def[4], def[5]
        local cb = UI.Check(menu, (icon and (ns.IconTag(icon, 13) .. " ") or "") .. label, tip, key, invert, true)
        cb:SetPoint("TOPLEFT", 6, y)
        cb.iconState, cb.plain = icon, label
        y = y - 18
        menu.rows[i] = cb
    end
    y = y - 4
    menu.hiddenBtn = UI.Button(menu, "Hidden", 78, function() menu:Hide(); ns.ToggleHiddenPanel(true) end)
    menu.hiddenBtn:SetHeight(19)
    menu.hiddenBtn:SetPoint("TOPLEFT", 8, y)
    local set = UI.Button(menu, "Settings", 70, function() menu:Hide(); openSettings() end)
    set:SetHeight(19)
    set:SetPoint("LEFT", menu.hiddenBtn, "RIGHT", 4, 0)
    y = y - 26
    menu:SetSize(168, -y)
    menu:SetScript("OnShow", ns.Protect("menuShow", function()
        for _, cb in ipairs(menu.rows) do
            if cb.iconState then cb.label:SetText(ns.IconTag(cb.iconState, 13) .. " " .. cb.plain) end
        end
        UI.RefreshAll()
        ns.UpdateMapMenu()
    end))
end

function ns.UpdateMapMenu()
    if menu and menu:IsShown() and ns.char then
        menu.hiddenBtn:SetText(("Hidden (%d)"):format(ns.HiddenCount()))
    end
end

function ns.UpdateMapButton()
    if mapButton then mapButton:SetShown(ns.db.mapButton and true or false) end
    if menu and not (ns.db.mapButton) then menu:Hide() end
end

-- QuestReady's section in the map's own "Show" menu (the round button at the top right of the
-- map), so the game's filters and QuestReady's sit in one menu. Once that is seen to work,
-- QuestReady's separate button is not needed and is switched off.
local function hookShowMenu()
    if not (Menu and type(Menu.ModifyMenu) == "function") then return end
    Menu.ModifyMenu("MENU_WORLD_MAP_TRACKING", ns.Protect("showMenu", function(_, root)
        if not (ns.db and ns.char) then return end
        if not ns.db.showMenuSeen then
            ns.db.showMenuSeen = true
            if ns.db.mapButton then
                ns.db.mapButton = false
                ns.UpdateMapButton()
                ns.Print("its marker types are in this menu now, under the game's own. The separate Emberwake button on the map is switched off (it can be switched back on in /emberwake).")
            end
        end
        root:CreateDivider()
        root:CreateTitle("Emberwake: quests to pick up")
        for _, def in ipairs(MENU_ROWS) do
            local icon, label, key, invert = def[1], def[2], def[3], def[4]
            root:CreateCheckbox((icon and (ns.IconTag(icon, 14) .. " ") or "") .. label,
                function()
                    local on = ns.db[key] and true or false
                    if invert then on = not on end
                    return on
                end,
                ns.Protect("showMenu:" .. key, function()
                    ns.db[key] = not ns.db[key]
                    ns.SettingChanged(key)
                end))
        end
        root:CreateButton(("Hidden with Shift-click (%d)..."):format(ns.HiddenCount()), function() ns.ToggleHiddenPanel(true) end)
        root:CreateButton("Emberwake settings...", openSettings)
    end))
end

-- Top right of the map, left of the game's own Show button
local function placeMapButton()
    if not mapButton then return end
    local canvas = WorldMapFrame.ScrollContainer or WorldMapFrame
    local neighbour = WorldMapFrame.WorldMapTrackingOptionsButton
    if not (type(neighbour) == "table" and neighbour.IsShown and neighbour:IsShown()) then
        neighbour = nil
        local left
        local top, right = canvas:GetTop(), canvas:GetRight()
        if top and right then
            for _, f in ipairs(WorldMapFrame.overlayFrames or {}) do
                if f ~= mapButton and f.IsShown and f:IsShown() and f.GetLeft then
                    local fl, ft, fr = f:GetLeft(), f:GetTop(), f:GetRight()
                    if fl and ft and fr and math.abs(top - ft) < 45 and fl > right - (canvas:GetWidth() or 0) / 3
                        and (fr - fl) < 60 and (not left or fl < left) then
                        neighbour, left = f, fl
                    end
                end
            end
        end
    end
    mapButton:ClearAllPoints()
    if neighbour then
        mapButton:SetPoint("RIGHT", neighbour, "LEFT", -6, 0)
    else
        mapButton:SetPoint("TOPRIGHT", canvas, "TOPRIGHT", -44, -8)
    end
end

-- A round button with a gold ring, like the game's own map and minimap buttons
local function buildMapButton()
    mapButton = CreateFrame("Button", "QuestReadyMapButton", WorldMapFrame)
    mapButton:SetSize(26, 26)
    mapButton:SetFrameStrata("HIGH")
    mapButton:SetFrameLevel((WorldMapFrame:GetFrameLevel() or 1) + 50)
    local bg = mapButton:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(22, 22)
    bg:SetPoint("CENTER")
    bg:SetVertexColor(0, 0, 0, 0.85)
    local icon = ns.NewMarkerFrame(mapButton)
    icon:SetPoint("CENTER")
    mapButton.icon = icon
    local ring = mapButton:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(44, 44)
    ring:SetPoint("TOPLEFT", 0, 0)
    local hl = mapButton:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    hl:SetBlendMode("ADD")
    hl:SetAllPoints()
    mapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mapButton:SetScript("OnClick", ns.Protect("mapButton", function(self, button)
        if button == "RightButton" then
            QuestReady_Toggle()
            return
        end
        if not menu then buildMenu() end
        menu:ClearAllPoints()
        menu:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 0, -2)   -- unfolds to the left, under the button
        menu:SetShown(not menu:IsShown())
    end))
    mapButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Emberwake", 1, 0.82, 0)
        GameTooltip:AddLine("Click: marker types and hidden quests", 1, 1, 1)
        GameTooltip:AddLine("Right-click: settings", 1, 1, 1)
        GameTooltip:Show()
    end)
    mapButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mapButton:SetScript("OnShow", ns.Protect("mapButtonShow", function(self)
        ns.ApplyLook(self.icon, "available", 15)
    end))
    WorldMapFrame:HookScript("OnShow", ns.Protect("mapButtonPlace", function()
        placeMapButton()
        ns.After(0.2, "mapButtonPlace", placeMapButton)   -- once the other buttons have taken their place
    end))
    WorldMapFrame:HookScript("OnHide", function() if menu then menu:Hide() end end)
    ns.ApplyLook(icon, "available", 15)
    placeMapButton()
    ns.UpdateMapButton()
end

function ns.OnWorldMapReady()
    buildMapButton()
    hookShowMenu()
    if ns.HookMapClick then ns.HookMapClick() end
    if ns.HookCompletaoPin then ns.HookCompletaoPin() end
end

function ns.OnLogin()
    if ns.HookNPCTooltip then ns.HookNPCTooltip() end
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
SLASH_QUESTREADY1 = "/qready"
SLASH_QUESTREADY2 = "/questready"
SLASH_QUESTREADY3 = "/emberwake"
SlashCmdList.QUESTREADY = ns.Protect("slash", function(msg)
    msg = strtrim((msg or ""):lower())
    if msg == "refresh" then
        ns.Refresh()
    elseif msg == "hidden" then
        ns.ToggleHiddenPanel()
    elseif msg == "debug" or msg == "report" then
        ns.DebugCommand()
    elseif msg == "questie" then
        ns.SetupQuestie(false)
    elseif msg == "restore" then
        ns.RestoreOtherAddons()
        UI.RefreshAll()
    elseif msg == "showall" then
        ns.UnhideAll()
        ns.ScheduleRefresh(0)
        ns.Print("every hidden quest is shown again.")
    elseif msg:match("^why") then
        local id = tonumber(msg:match("(%d+)"))
        if not (id and ns.ready) then ns.Print("/emberwake why <questID>") return end
        local reason = ns.WhyHidden(id)
        if reason then
            ns.Print(("%d %s: no marker because %s"):format(id, ns.QuestName(id), reason))
        else
            local r = ns.Evaluate(ns.NewContext(), id, false)
            ns.Print(("%d %s: shown as %s"):format(id, ns.QuestName(id), r and r.state or "?"))
        end
    elseif msg == "help" or msg == "?" then
        ns.Print("/emberwake = settings, /emberwake hidden = hidden quests, /emberwake why <questID>, /emberwake refresh, /emberwake report, /emberwake questie, /emberwake restore")
    else
        QuestReady_Toggle()
    end
end)
