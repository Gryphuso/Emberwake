-- QuestReady: its settings rows (in Emberwake's settings window), the hidden-quests window, the world map button and menu, /emberwake

local ADDON, ns = ...

local UI = {}
ns.UI = UI
local widgets = {}   -- every checkbox and slider, so all windows stay in step

function UI.RefreshAll()
    for _, w in ipairs(widgets) do
        if w.Refresh and w:IsVisible() then w:Refresh() end
    end
    if ns.Options then ns.Options.Refresh() end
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
    local T = ns.Chains and ns.Chains.Theme
    if T and T.StyleCheck then T.StyleCheck(cb, small and 14 or 18) else cb:SetSize(small and 19 or 24, small and 19 or 24) end
    local txt = cb:CreateFontString(nil, "OVERLAY", small and "GameFontHighlightSmall" or "GameFontHighlight")
    txt:SetPoint("LEFT", cb, "RIGHT", T and (small and 6 or 8) or 2, 0)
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

function UI.Button(parent, text, width, onClick)
    local T = ns.Chains and ns.Chains.Theme
    local b = T and T.CreateGhostButton and T.CreateGhostButton(parent, text, width, 24)
    if not b then
        b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetSize(width, 22)
        b:SetText(text)
    end
    b:SetScript("OnClick", ns.Protect("button:" .. text, onClick))
    return b
end

local function scrollArea(parent, left, top, right, bottom)
    local sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", left, top)
    sf:SetPoint("BOTTOMRIGHT", right, bottom)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(10, 10)
    sf:SetScrollChild(content)
    local C = ns.Chains
    return sf, content, C and C.Theme and C.AutoScrollBar and C.AutoScrollBar(sf, function() end) or nil
end

---------------------------------------------------------------------------
-- Settings: QuestReady's rows in Emberwake's settings window (Settings\Options.lua)
---------------------------------------------------------------------------
-- The marker types, as they appear in the settings, the map's Show menu and QuestReady's own map menu
local MENU_ROWS = {
    { "available", "Available", "showAvailable", false, "Quests you can accept now.", "You can accept it now" },
    { "handin", "Hand-ins ready", "showHandin", false, "Hand-in quests (cloth, books, ...) whose items you carry.", "You carry what it asks for" },
    { "drop", "From items", "showDrop", false, "Quests that start from an item that drops here. One icon per quest, in the middle of the places where the item drops; small dots mark the other places.", "Starts from an item that drops here" },
    { "locked", "Locked", "showLocked", false, "Quests that need a level, reputation or profession skill. Hover the marker to see which.", "Needs a level, reputation or skill first" },
    { "locked", "Behind a quest", "showQuestLocked", false, "Quests that need another quest done first.", "Needs another quest first" },
    { "handinMissing", "Hand-ins to collect", "showHandinMissing", false, "Hand-ins you don't carry the items for.", "You don't carry the items yet" },
    { nil, "Low-level too", "hideTrivial", true, "Also shows grey quests that have nothing special left to offer, and item-drop quests at any level. Still shown when grey without this: class, profession, active holiday, reputation, repeatable, hand-in and special quests, quests whose reward is a bag or an upgrade for you, and quests that unlock a quest still worth doing.", "Grey quests with nothing special to offer" },
    { nil, "Hidden, faded", "showHidden", false, "Draws quests you hid with Shift-click faded on the map. Shift-click one to bring it back.", "Quests you hid, drawn faded" },
}

local function openStatus()
    if not ns.ready then return "Waiting for Questie's database..." end
    local a, l = 0, 0
    for _, r in pairs(ns.ctx and ns.ctx.cache or {}) do
        if r and not r.hidden then
            if r.state == "locked" or r.state == "handinMissing" then l = l + 1 else a = a + 1 end
        end
    end
    return ("%d quests open to you now, %d not yet."):format(a, l)
end

local function addSettings()
    local O = ns.Options
    if not O then return end
    local function setting(key, invert)
        return function()
            local on = ns.db and ns.db[key] and true or false
            if invert then on = not on end
            return on
        end, function(on)
            if invert then on = not on end
            ns.db[key] = on
            ns.SettingChanged(key)
        end
    end
    local function check(page, section, key, label, tip, more)
        local get, set = setting(key, more and more.invert)
        local def = { kind = "check", id = key, label = label, tip = tip, get = get, set = set }
        for k, v in pairs(more or {}) do def[k] = v end
        return O.Add(page, section, def)
    end
    local function slider(page, section, key, label, minV, maxV, step, fmt, tip, more)
        local def = { kind = "slider", id = key, label = label, tip = tip, min = minV, max = maxV, step = step, fmt = fmt,
            get = function() return ns.db and ns.db[key] end,
            set = function(v) ns.db[key] = v; ns.SettingChanged(key) end }
        for k, v in pairs(more or {}) do def[k] = v end
        return O.Add(page, section, def)
    end
    local function trackerOn() return ns.db and ns.db.trackerMode end

    -- General
    O.Add("general", "Other addons", { kind = "buttons", id = "otherAddons", buttons = {
        { "Set up Questie for Emberwake", function() ns.SetupQuestie(false) end,
            "Changes Questie's settings, now, to what works best next to Emberwake:\n- Questie's available-quest icons off (Emberwake shows those)\n- with Emberwake's quest list on: Questie's own tracker off (asks first, reloads the interface)\n\nNothing is enforced afterwards. Change Questie's settings as you like, and press this again if they get in Emberwake's way." },
        { "Restore other addons", function() ns.RestoreOtherAddons(); UI.RefreshAll() end,
            "Gives Questie, Forever Quest Pins, Completao and TomTom their own markers back, and switches Emberwake's quest list off. Use this before removing Emberwake. Asks for a second click.", nil,
            "this gives the other addons their markers back and switches Emberwake's quest list off." },
    } })
    check("general", "Other addons", "hideFQP", "Hide Forever Quest Pins markers", "Those pins show many quests you can't take yet.",
        { shown = function() return ns.IsLoaded("ForeverQuestPins") end })
    O.Add("general", "Troubleshooting", { kind = "buttons", id = "troubleshooting", buttons = {
        { "Refresh markers", function() ns.Refresh() end, "Works out every quest marker again." },
        { "Report", function() ns.DebugCommand() end, "Prints Emberwake's status and any errors it logged, and saves them for a bug report (written to Emberwake.lua in your SavedVariables at the next /reload)." },
    } })
    O.Add("general", "Troubleshooting", { kind = "note", id = "questStatus", text = openStatus, color = { 0.6, 0.6, 0.6 } })

    -- Map & markers
    check("map", "Quest markers", "enabled", "Show Emberwake quest markers", "Quest markers on the world map (and the minimap, see below).")
    O.Add("map", "Quest markers", { kind = "note", text = "Click a marker for a waypoint. Shift-click hides it.", color = { 0.6, 0.6, 0.6 } })

    local section = "Which quests are marked"
    O.Add("map", section, { kind = "note", text = "The same switches are in the round Show button at the top right of the world map.", color = { 0.6, 0.6, 0.6 } })
    for _, def in ipairs(MENU_ROWS) do
        local icon = def[1]
        -- (the marker itself in front, what it means under the name: the page is the map's legend too)
        check("map", section, def[3], def[2], def[5], { invert = def[4], desc = def[6],
            icon = icon and function() return ns.IconTag(icon, 18) end or false })
    end
    check("map", section, "showRepeatable", "Repeatable quests", "Repeatable quests get a marker too.",
        { icon = false, desc = "Quests you can do more than once" })
    slider("map", section, "lockedLevelRange", "Locked quests: levels above you", 0, 10, 1, function(v) return "+" .. v end,
        "Quests you can't take yet because of their level are shown up to this many levels above yours.",
        { enabled = function() return ns.db and ns.db.showLocked end })
    slider("map", section, "dropLevelBelow", "Item-drop quests: levels below you", 0, 10, 1, function(v) return "-" .. v end,
        "Quests that start from a dropped item are shown while they are at most this many levels below yours (lower ones give too little experience). With 'Low-level too' ticked they show at any level.",
        { enabled = function() return ns.db and ns.db.showDrop end })
    O.Add("map", section, { kind = "buttons", id = "hiddenQuests", buttons = {
        { "Hidden quests...", function() ns.ToggleHiddenPanel(true) end, "Quests you hid with Shift-click, and quests their quest giver didn't offer. Bring them back one by one or all at once." },
    } })

    slider("map", "Look", "iconSize", "Icon size", 12, 36, 1, function(v) return tostring(v) end)
    check("map", "Look", "nativeIcons", "Use the game's own quest icons",
        "The ! and ? of the game itself, where this client has them. Off: Emberwake's own drawings.")
    check("map", "Look", "typeColors", "Colour markers by quest type",
        "The ! or ? is tinted for special quests: your class colour for class quests, copper for profession quests, red-orange for dungeon and raid quests, blue for repeatable quests. Ordinary quests stay yellow, and so does a marker with different kinds on it. The tooltip names the kind.")
    check("map", "Look", "glowTarget", "Mark the selected spot",
        "The icon your waypoint arrow points to is drawn larger with a blue glow, on the map and the minimap; a spot without an icon gets a pin. TomTom's own dots on the map and minimap are switched off for this; its arrow stays.")

    check("map", "World map", "mapButton", "Own Emberwake button on the world map",
        "Emberwake's marker types are in the map's own Show menu (the round button at the top right of the map). This adds a separate Emberwake button next to it as well.")
    check("map", "Minimap", "showMinimap", "Quest markers on the minimap too")
    check("map", "Quest givers", "npcTooltip", "Quest info when you mouse over a quest giver")
    check("map", "Quest givers", "learn", "Correct markers from what quest givers offer",
        "A quest giver that doesn't offer a marked quest: the marker is hidden until you level up or finish a related quest. One that offers an unmarked quest: it is shown from then on. Hand-in amounts are remembered.")

    -- Quest list
    section = "Emberwake's quest list"
    check("tracker", section, "trackerMode", "Quest list by region, lowest level first",
        "Emberwake's own quest list, in the place of the game's quest tracker (which is hidden while this is on). It shows the quests of the region you are in, lowest level first, and follows you from region to region. The quest you have selected is always on top, under its region's name. Click a quest's round icon to select it (on the map too, with the arrow; click again to unselect), its title to open it; shift-click stops tracking it, right-click gives a menu. The button at the top of the list lists your regions: tick more to have their quests listed underneath, each under its own name; untick to take them away. A quest the game files under a category (Cooking, Mage, ...) is also listed with the region it plays in, and can still be ticked by category. Untracking a quest by hand is remembered.\n\nQuestie's own tracker must be off for this (Emberwake asks). Switching this option off puts back what you were tracking.")
    local sub = { indent = true, enabled = trackerOn }
    check("tracker", section, "trackerColors", "Clearer text colours in the list",
        "Quest titles: red and orange above your level, yellow fine for you, pale blue too low to give experience, green when ready to hand in. Objectives are white when untouched, light blue when started and pale green when done.", sub)
    check("tracker", section, "trackerHeaders", "Region names above the quests",
        "Each region gets its name with a gold line above its quests (arrows to move it, a cross to take it away), and the button in the list's bar is called Regions and categories. Off: no names, and the button shows the first region.", sub)
    check("tracker", section, "trackerChain", "Show the step in a quest chain",
        "Behind a quest that is part of a chain: (2/5) = the second of five quests. Worked out from Questie's data, along the longest way through the chain; quests for other races or classes don't count.", sub)
    check("tracker", section, "trackerLowLevel", "Show 'low level' behind quests",
        "Behind a quest that is too low to give experience and has nothing else going for it (no profession, class or repeatable quest, no reward still useful to you, unlocks nothing worth doing), so you can see which ones are safe to drop. Off: the title stays as it is; the pale blue colour still shows it is low.", sub)
    check("tracker", section, "trackerAutoTick", "Switch a region on when something happens in it",
        "A region or category that isn't listed is switched on by itself when you accept a quest of it (also one that sends you there) or when an objective of one of its quests moves. It comes at the bottom of the list.", sub)
    slider("tracker", section, "trackerLength", "Quest list length (then it scrolls)", 20, 120, 5, function(v) return v .. "%" end,
        "How long the quest list may get before it scrolls. 100% = the standard, which leaves a strip at the bottom of the screen free. 120% = down to the bottom edge of the screen, 50% = half the standard. What doesn't fit: scroll the list with the mouse wheel (a note at the bottom says how many more). Active quests always stay in view. Put the regions you care about higher with the arrows.", sub)
    slider("tracker", section, "trackerMaxRegions", "Extra regions at most (besides your own)", 1, 8, 1, function(v) return tostring(v) end,
        "How many regions and categories can be ticked at once, not counting the region you are in (that one is always on top). Tick one more and the one ticked longest ago is switched off.", sub)

    -- Quest chains: the focus window is the chains' (or Completao's)
    check("chains", "Focus and waypoints", "hideCompletaoFocus", "Hide the Focused Quest window",
        "The small window with the focused quest's next step. The quest stays focused and its waypoint stays; only the window is hidden.",
        { shown = function() return ns.IsLoaded("Completao") or (ns.ChainsActive and ns.ChainsActive()) end })
end
addSettings()

-- /emberwake and the addon list's button: the settings window (the page it was last on)
function QuestReady_Toggle()
    if ns.Options then ns.Options.Toggle() end
end

---------------------------------------------------------------------------
-- Hidden quests
---------------------------------------------------------------------------
local panel
local ROW_H, ROW_W = 38, 456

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
            if y < 0 then y = y - 8 end
            h:SetPoint("TOPLEFT", c, "TOPLEFT", 8, y - 4)
            h:SetText(e.kind == "user" and "Hidden by you" or "Not offered by the quest giver (comes back by itself)")
            h:Show()
            y = y - 24
        end
        used = used + 1
        local row = panel.rows[used]
        if not row then
            row = CreateFrame("Frame", nil, c)
            row:SetSize(ROW_W, ROW_H - 2)
            row.band = row:CreateTexture(nil, "BACKGROUND")
            row.band:SetAllPoints()
            row.band:SetColorTexture(1, 0.80, 0.35, 0.045)
            row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.title:SetPoint("TOPLEFT", 8, -5)
            row.title:SetWidth(ROW_W - 110)
            row.title:SetJustifyH("LEFT")
            row.title:SetWordWrap(false)
            row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -2)
            row.sub:SetWidth(ROW_W - 110)
            row.sub:SetJustifyH("LEFT")
            row.sub:SetWordWrap(false)
            row.btn = UI.Button(row, "Show", 76, function(self)
                ns.UnhideQuest(self:GetParent().questId)
                ns.ScheduleRefresh(0)
                fillPanel()
            end)
            row.btn:SetPoint("RIGHT", -8, 0)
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
    if panel.updateBar then panel.updateBar() end
    panel.empty:SetShown(#list == 0)
    panel.showAll:SetText(("Show all (%d)"):format(#list))
    panel.showAll:SetEnabled(#list > 0)
    if ns.UpdateMapMenu then ns.UpdateMapMenu() end
end
ns.RefreshHiddenPanel = fillPanel

local function buildPanel()
    panel = ns.Options.Window("QuestReadyHiddenFrame", "Emberwake: Hidden Quests", 520, 500, "Interface\\Icons\\INV_Misc_Note_01")
    local body = panel.body
    local intro = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", 74, -32)
    intro:SetWidth(420)
    intro:SetJustifyH("LEFT")
    intro:SetTextColor(0.75, 0.75, 0.75)
    intro:SetText("Quests you hid with Shift-click on their marker, and quests their quest giver didn't offer. \"Show\" puts one back on the map.")
    local faded = UI.Check(body, "Show them on the map, faded", "Shift-click a faded marker to bring that quest back.", "showHidden")
    faded:SetPoint("TOPLEFT", 22, -74)
    local sf, c, updateBar = scrollArea(body, 14, -102, -34, 50)
    c:SetWidth(ROW_W)
    panel.content, panel.updateBar = c, updateBar
    panel.empty = body:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    panel.empty:SetPoint("CENTER", sf, "CENTER", 0, 0)
    panel.empty:SetText("Nothing is hidden.")
    panel.showAll = UI.Button(body, "Show all", 130, function()
        ns.UnhideAll()
        ns.ScheduleRefresh(0)
        fillPanel()
    end)
    panel.showAll:SetPoint("BOTTOMRIGHT", -20, 16)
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

local function openSettings()
    if ns.Options then ns.Options.Open("map") end
end

local function buildMenu()
    menu = CreateFrame("Frame", "QuestReadyMapMenu", WorldMapFrame, "BackdropTemplate")
    menu:SetFrameStrata("TOOLTIP")
    local T = ns.Chains and ns.Chains.Theme
    if T and T.EmberBox then
        T.EmberBox(menu)
        menu:SetBackdropColor(0.05, 0.04, 0.03, 0.99)
    else
        menu:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        menu:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
    end
    menu:EnableMouse(true)
    menu:Hide()
    local title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("Quests to pick up")
    local y = -30
    menu.rows = {}
    for i, def in ipairs(MENU_ROWS) do
        local icon, label, key, invert, tip = def[1], def[2], def[3], def[4], def[5]
        local cb = UI.Check(menu, (icon and (ns.IconTag(icon, 13) .. " ") or "") .. label, tip, key, invert, true)
        cb:SetPoint("TOPLEFT", 12, y - 2)
        cb.iconState, cb.plain = icon, label
        y = y - 21
        menu.rows[i] = cb
    end
    y = y - 4
    menu.hiddenBtn = UI.Button(menu, "Hidden", 88, function() menu:Hide(); ns.ToggleHiddenPanel(true) end)
    menu.hiddenBtn:SetPoint("TOPLEFT", 10, y)
    local set = UI.Button(menu, "Settings", 88, function() menu:Hide(); openSettings() end)
    set:SetPoint("LEFT", menu.hiddenBtn, "RIGHT", 4, 0)
    y = y - 34
    menu:SetSize(200, -y)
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
            if ns.Options then ns.Options.Toggle("map") end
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
