-- Emberwake's quest chains (Chains\, based on Completao!!): loads the built files in the mock client and checks that
-- they work without Completao, look native (no Completao art, no Completao name), wait while Completao runs, and that
-- the switch copies Completao's settings once.
FAILS = 0
local function check(cond, msg) if not cond then FAILS = FAILS + 1; print("  FAIL: " .. msg) end return cond end
local unpack = unpack or table.unpack

------------------------------------------------------------------- more of the client than QuestReady's mock needs
local Obj = getmetatable(UIParent)
function Obj:CreateLine() local l = CreateFrame("Line", nil, self) return l end
function Obj:SetFontString(fs) self._fs = fs end
function Obj:GetFontString() return self._fs end
function Obj:IsEnabled() return self._enabled ~= false end
function Obj:SetEnabled(v) self._enabled = v and true or false end
function Obj:Enable() self._enabled = true end
function Obj:Disable() self._enabled = false end
function Obj:GetNormalTexture() self._nt = self._nt or self:CreateTexture() return self._nt end
function Obj:GetHighlightTexture() self._ht = self._ht or self:CreateTexture() return self._ht end
function Obj:GetPushedTexture() self._pt = self._pt or self:CreateTexture() return self._pt end
function Obj:GetThumbTexture() self._th = self._th or self:CreateTexture() return self._th end
function Obj:GetScrollChild() return self._child end
function Obj:SetScrollChild(c) self._child = c end
function Obj:GetVerticalScrollRange() return 0 end
function Obj:GetHorizontalScrollRange() return 0 end
function Obj:GetVerticalScroll() return 0 end
function Obj:GetHorizontalScroll() return 0 end
function Obj:GetScale() return 1 end
function Obj:GetEffectiveScale() return 1 end
function Obj:GetNumLines() return 1 end
function Obj:GetUnboundedStringWidth() return 60 end
function Obj:GetFont() return "Fonts\\FRIZQT__.TTF", 11, "" end
function Obj:IsMouseOver() return false end
function Obj:GetCursorPosition() return 0, 0 end
function Obj:GetLeft() return 10 end
function Obj:GetRight() return 900 end
function Obj:GetTop() return 700 end
function Obj:GetBottom() return 10 end
function Obj:GetRect() return 10, 10, 900, 700 end
function Obj:IsPlaying() return false end
function Obj:GetFrameLevel() return self._level or 1 end
function Obj:SetFrameLevel(l) self._level = l end
function Obj:GetNumChildren() return #self._children end
function Obj:GetID() return 1 end
function Obj:SetTexture(t) self._tex = t; self._atlas = nil; TEXTURES_SET[#TEXTURES_SET + 1] = t end
function Obj:SetNormalTexture(t) TEXTURES_SET[#TEXTURES_SET + 1] = t end
function Obj:SetHighlightTexture(t) TEXTURES_SET[#TEXTURES_SET + 1] = t end
function Obj:SetPushedTexture(t) TEXTURES_SET[#TEXTURES_SET + 1] = t end
function Obj:SetBackdrop(b)
    if type(b) == "table" then
        TEXTURES_SET[#TEXTURES_SET + 1] = b.bgFile
        TEXTURES_SET[#TEXTURES_SET + 1] = b.edgeFile
    end
end
function Obj:SetText(t) self._text = t; if type(t) == "string" then TEXTS_SET[#TEXTS_SET + 1] = t end end
TEXTURES_SET, TEXTS_SET = {}, {}

-- the game's templates this part asks for (or none, with TEMPLATES_FAIL)
local plainCreate = CreateFrame
function CreateFrame(kind, name, parent, template)
    -- only the templates this part added to Completao's own (the rest Completao and Emberwake used before)
    local NEW = { PortraitFrameTemplate = true, UIPanelButtonTemplate = true, SearchBoxTemplate = true,
        InsetFrameTemplate = true, DialogBorderTemplate = true }
    if TEMPLATES_FAIL and template and NEW[template] then
        error("Couldn't find inherited node: " .. template)
    end
    local f = plainCreate(kind, name, parent)
    f._template = template
    if template == "PortraitFrameTemplate" then
        f.CloseButton = plainCreate("Button", nil, f)
        f.TitleContainer = plainCreate("Frame", nil, f)
        f.TitleContainer.TitleText = f:CreateFontString()
        f.PortraitContainer = plainCreate("Frame", nil, f)
        f.PortraitContainer.portrait = f:CreateTexture()
        function f:SetTitle(t) self.TitleContainer.TitleText:SetText(t) end
        function f:SetPortraitToAsset(t) self.PortraitContainer.portrait:SetTexture(t) end
    elseif template == "UIPanelButtonTemplate" then
        f:SetFontString(f:CreateFontString())
    elseif template == "UICheckButtonTemplate" then
        f.Text = f:CreateFontString()
    elseif template == "UIPanelScrollFrameTemplate" then
        f.ScrollBar = plainCreate("Slider", nil, f)
    elseif template == "SearchBoxTemplate" then
        f.Instructions = f:CreateFontString()
        f.clearButton = plainCreate("Button", nil, f)
    end
    return f
end

C_QuestLog.IsQuestFlaggedCompleted = function(id) return COMPLETED_Q[id] or false end
C_QuestLog.GetAllCompletedQuestIDs = function() local t = {} for id in pairs(COMPLETED_Q) do t[#t + 1] = id end return t end
C_QuestLog.GetQuestTagInfo = function() return nil end
C_QuestLog.GetTitleForQuestID = function() return nil end
C_QuestLog.RequestLoadQuestByID = function() end
C_QuestLog.GetQuestObjectives = function() return {} end
C_QuestLog.ReadyForTurnIn = function() return false end
C_QuestLog.GetSelectedQuest = function() return 0 end
C_QuestLog.IsQuestFlaggedCompletedOnAccount = function() return false end
COMPLETED_Q = {}
function GetQuestsCompleted() local t = {} for id in pairs(COMPLETED_Q) do t[id] = true end return t end
function C_Map.GetAreaInfo(a) return "Area " .. tostring(a) end
function C_Map.GetMapInfo(m) return { mapID = m, name = "Map " .. tostring(m), mapType = 3, parentMapID = 947 } end
function C_Map.GetWorldPosFromMapPos() return 0, { x = 0, y = 0, GetXY = function() return 0, 0 end } end
function C_Map.GetUserWaypoint() return nil end
function C_Map.SetUserWaypoint() end
function C_Map.CanSetUserWaypointOnMap() return true end
C_Map.GetBestMapForUnit = function() return 1429 end
function UnitPosition() return 0, 0, 0, 0 end
function UnitExists() return false end
function UnitIsDeadOrGhost() return false end
function UnitSex() return 2 end
function UnitXP() return 100 end
function UnitXPMax() return 1000 end
function GetMoney() return 0 end
function GetCursorPosition() return 0, 0 end
function GetUnitSpeed() return 0 end
function GetScreenWidth() return 1920 end
function GetScreenHeight() return 1080 end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function IsMouseButtonDown() return false end
function BreakUpLargeNumbers(n) return tostring(n) end
function GetCoinTextureString(n) return tostring(n) .. "c" end
function GetProfessions() return nil end
function GetNumSkillLines() return 0 end
function GetSkillLineInfo() return nil end
function GetNumFactions() return 0 end
function GetFactionInfoByID() return nil end
function GetItemQualityColor() return 1, 1, 1, "ffffffff" end
function GetQuestGreenRange() return 8 end
function GetQuestDifficultyColor(l) return { r = 1, g = 0.82, b = 0 } end
function GameTooltip_Hide() end
function GetBindingKey() return nil end
function IsInGroup() return false end
function IsInRaid() return false end
function GetNumGroupMembers() return 0 end
function PlaySound() end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
function Mixin(t, ...) for _, m in ipairs({ ... }) do for k, v in pairs(m) do t[k] = v end end return t end
function tinsert(t, v) table.insert(t, v) end
function tremove(t, i) return table.remove(t, i) end
function format(...) return string.format(...) end
function strlower(s) return s:lower() end
function strfind(...) return string.find(...) end
function strsub(...) return string.sub(...) end
function strupper(s) return s:upper() end
function gsub(...) return string.gsub(...) end
function max(...) return math.max(...) end
function min(...) return math.min(...) end
function floor(x) return math.floor(x) end
function abs(x) return math.abs(x) end
LOCALIZED_CLASS_NAMES_MALE = { MAGE = "Mage", WARRIOR = "Warrior" }
CLOSE = "Close"
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
UIDROPDOWNMENU_INIT_MENU = nil
ADDON_LIST = {}
C_AddOns.DisableAddOn = function(n) ADDON_LIST[n] = "off" end
C_AddOns.EnableAddOn = function(n) ADDON_LIST[n] = "on" end
C_AddOns.GetAddOnMetadata = function(a, k) if k == "Version" then return "1.4.8" end end
C_UI = { Reload = function() RELOADED = true end }
GameFontHighlightSmall, GameFontNormal = {}, {}
Enum.UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6 }

------------------------------------------------------------------- loading
local tocFiles = {}
for line in io.lines(EMBERWAKE_DIR .. "/Emberwake.toc") do
    if line:match("^Chains\\") or line:match("^Settings\\") then tocFiles[#tocFiles + 1] = line:gsub("\\", "/") end
end

local function load(completaoOn)
    LOADED = { Completao = completaoOn, TomTom = false }
    EmberwakeChainsAPI, CompletaoAPI = nil, nil
    SlashCmdList.EMBERWAKECHAINS = nil
    local EW = {}
    for _, f in ipairs(tocFiles) do
        local chunk = assert(loadfile(EMBERWAKE_DIR .. "/" .. f))
        local ok, err = pcall(chunk, "Emberwake", EW)
        check(ok, "loading " .. f .. ": " .. tostring(err))
    end
    return EW
end

local function step(label, fn)
    local ok, err = pcall(fn)
    check(ok, label .. ": " .. tostring(err))
    return ok
end

------------------------------------------------------------------- 1. without Completao
print("== the quest chains run on their own when Completao is off")
check(#tocFiles > 40, "the toc lists the chain files (" .. #tocFiles .. ")")
local EW = load(false)
local ns = EW.Chains
check(ns and not ns.waiting, "not waiting")
check(type(EmberwakeChainsAPI) == "table", "EmberwakeChainsAPI is there")
check(CompletaoAPI == EmberwakeChainsAPI, "addons written for Completao's API (QuestReady's chain click) get ours")
step("ADDON_LOADED", function() FIRE("ADDON_LOADED", "Emberwake") end)
check(type(EmberwakeChainsDB) == "table" and type(EmberwakeChainsCharDB) == "table", "its own saved data")
step("PLAYER_ENTERING_WORLD", function() FIRE("PLAYER_ENTERING_WORLD") ADVANCE(3) end)

local entries, quests, firstQuest, firstEntry = 0, 0, nil, nil
for _, d in ipairs(ns.entryList or {}) do
    entries = entries + 1
    quests = quests + #d.quests
    if not firstQuest and d.category == "zones" and #d.quests > 3 then firstEntry, firstQuest = d, d.quests[2] end
end
print(("   %d entries, %d quests"):format(entries, quests))
check(entries > 100, "all of Completao's entries are there")
check(quests > 5000, "all of Completao's quests are there")
check(firstQuest ~= nil, "a zone with quests")
check(EmberwakeChainsAPI.HasQuest(firstQuest.id), "HasQuest knows a quest of the data")
check(not EmberwakeChainsAPI.HasQuest(-5), "HasQuest: not an unknown id")

print("== the window and its views")
step("open with /chains", function() SlashCmdList.EMBERWAKECHAINS("") ADVANCE(1) end)
local frame = _G.EmberwakeChainsFrame
check(frame and frame:IsShown(), "the window opens")
check(frame and frame._template == "PortraitFrameTemplate", "it is the game's own window template")
check(frame and frame.TitleContainer and (frame.TitleContainer.TitleText:GetText() or ""):find("^Emberwake: Quest Chains"), "titled Emberwake: Quest Chains")
step("ShowQuest", function()
    check(EmberwakeChainsAPI.ShowQuest(firstQuest.id) ~= false, "ShowQuest opens the quest")
    ADVANCE(1)
end)
check(ns.Detail_Current and ns.Detail_Current() and ns.Detail_Current().id == firstQuest.id, "its details are open")
for _, view in ipairs({ "search", "log", "tracked", "saved", "turnin" }) do
    step("view " .. view, function() ns.UI_SetSearchMode(true, view) ADVANCE(1) end)
end
step("back to the tree", function() ns.UI_SetSearchMode(false) ns.UI_OpenQuest(firstEntry.id, firstQuest.id) ADVANCE(1) end)
step("every entry draws", function()
    for _, d in ipairs(ns.entryList) do if d.quests[1] then ns.UI_OpenQuest(d.id, d.quests[1].id) end end
    ADVANCE(1)
end)
step("zoom", function() if ns.UI_SetZoom then ns.UI_SetZoom(0.6) ns.UI_SetZoom(1) end end)
step("preferences: the Quest chains page of Emberwake's settings", function()
    ns.Prefs_Toggle()
    local O = EW.Options
    check(O.IsShown() and O.Current() == "chains" and ns.Prefs_IsShown(), "the gear opens Emberwake's settings on the Quest chains page")
    check(_G.EmberwakeChainsPreferencesFrame == nil, "no window of its own any more")
    local alpha = O.Find("chains.windowAlpha")
    alpha.control:SetValue(0.6)
    check(math.abs((ns.char.windowAlpha or 0) - 0.6) < 1e-9, "the opacity slider sets the window's opacity")
    local live = O.Find("chains.focusLive")
    check(live ~= nil and O.Find("chains.distanceUnit") ~= nil and O.Find("chains.perCharacter") ~= nil, "focus, distance units and per-character rows are there")
    local unit = O.Find("chains.distanceUnit")
    -- (1.5.53) a choice opens a list to pick from, with a check at the one in use
    local function pick(want)
        unit.control:Click()
        local menu, checked = ns.PopupMenu_Frame(), 0
        check(menu and menu:IsShown(), "distance units: a click opens the list")
        local hit
        for _, b in ipairs(menu.buttons) do
            if b:IsShown() then
                if b.check:IsShown() then checked = checked + 1 end
                if b.text:GetText():lower():find(want) then hit = b end
            end
        end
        check(checked == 1, "one is checked")
        if check(hit, "it lists " .. want) then hit:Click() end
        check(not menu:IsShown(), "picking closes it")
    end
    pick("meter"); check(ns.char.distanceUnit == "m", "distance units: meters picked")
    pick("auto"); check(ns.char.distanceUnit == nil, "and automatic again")
    -- the pop-up menu: a title, a line between groups, greyed entries
    do
        local anchor, got = CreateFrame("Button", nil, UIParent), nil
        ns.PopupMenu(anchor, { { name = "One" }, { name = "Two", disabled = true }, { name = "Three", line = true } },
            function(o) got = o.name end, 150, nil, "The quest")
        local m = ns.PopupMenu_Frame()
        check(m.title:IsShown() and m.title:GetText() == "The quest", "the menu says what it is about")
        check(m.buttons[3].line:IsShown() and not m.buttons[1].line:IsShown(), "a line above the last group only")
        check(not m.buttons[2]:IsEnabled() and not m.buttons[1].check:IsShown(), "greyed entry, no checks")
        m.buttons[3]:Click(); check(got == "Three" and not m:IsShown(), "a pick is passed on")
        ns.PopupMenu(anchor, { { name = "One" } }, function() end)
        check(not m.title:IsShown(), "no title left over from the menu before"); ns.PopupMenu_Hide()
    end
    check(not O.Find("chains.switch"):IsShown(), "no switch button while Emberwake's chains run")
    for _, p in ipairs(O.PAGES) do O.Open(p.id) end
    O.Open("tracker")
    check(O.Find("chains.hideBlizzardTracker") ~= nil, "the game's tracker switch is on the Quest list page")
    ns.Prefs_Toggle(); ns.Prefs_Toggle()
    check(not O.IsShown(), "and closes again")
end)
step("pin a chain", function() ns.Pin_Toggle(firstEntry.id, firstQuest.id) ADVANCE(1) ns.Pin_Refresh() end)
step("focus window", function() ns.Focus_Refresh() ADVANCE(1) end)
step("minimap button", function() ns.Minimap_Init() end)
step("waypoint + small still map pin", function()
    WorldMapFrame._shown = true
    WorldMapFrame._mapID = 1429
    WorldMapFrame.GetMapID = function() return 1429 end
    ns.SetWaypoint({ zone = 1429, x = 40, y = 60 }, "Test spot")
end)
step("close", function() frame:Hide() end)

print("== (1.4.9) the new look: status icons, legend, zoom under the tree, slim scroll bars")
local T = ns.Theme
-- every state of a quest has its look and its icon in the tree, and the legend shows them all
for _, k in ipairs({ "available", "active", "ready", "done", "locked", "missed", "event" }) do
    check(ns.TREE_LOOKS[k] and ns.TREE_LOOKS[k].title and ns.TREE_LOOKS[k].strip, "look for " .. k)
    check((ns.TreeIconText(k, 14) or ""):find("|[TA]"), "icon for " .. k)
end
step("open again on a tree", function() frame:Show() ns.UI_SetSearchMode(false) ns.UI_OpenQuest(firstEntry.id, firstQuest.id) ADVANCE(1) end)
local legend = frame.treeLegend and frame.treeLegend:GetText() or ""
check(legend:find("Available") and legend:find("In progress") and legend:find("Completed") and legend:find("Locked"), "the legend under the tree")
check(frame.treeHelp ~= nil, "the help icon with the mouse controls")
local _, rel, relPoint = frame.zoomBar:GetPoint(1)
check(rel == frame.treeScroll and relPoint == "BOTTOMRIGHT", "the zoom controls sit under the tree, not over it")
check((frame.headerStats:GetText() or ""):find("done"), "the header says how much is done")
local d = ns.Detail_Frame()
check(d and d.btnFocus and d.btnFocus.icon == nil and d.btnMap.icon == nil, "the quest's buttons are the game's plain red buttons")
check(frame.treeScroll.ScrollBar and frame.treeScroll.ScrollBar.ewSkinned, "the tree's scroll bar is the slim one")
check(frame.listScroll.ScrollBar and frame.listScroll.ScrollBar.ewSkinned, "the side panel's scroll bar is the slim one")
step("chain view header", function() ns.UI_EnterChain(firstQuest) ns.UI_Refresh() end)
step("close again", function() frame:Hide() end)

print("== (1.4.10) new layout: views as tabs under the window, the quest's page in the left column")
step("open (1.4.10)", function() frame:Show() ns.UI_SetSearchMode(false) ns.UI_SelectEntry(firstEntry.id) ADVANCE(1) end)
check(frame.tabs and #frame.tabs == 6, "six tabs under the window")
check(frame.tabs and frame.tabs[1].kind == "chains" and frame.tabs[2].kind == "log", "the chains first, then the quest log")
check(ns.UI_LeftColumn() == "side", "the zones in the left column")
step("Quest Log tab", function() frame.tabs[2]:GetScript("OnClick")(frame.tabs[2]) ADVANCE(1) end)
check(ns.UI_IsSearchMode() and ns.Search_Mode() == "log", "the tab opens the quest log")
check(ns.UI_LeftColumn() == "none" and not frame.listScroll:IsShown(), "the table has the whole width (no zones beside it)")
check((frame.tabs[2]:GetText() or ""):find("^Quest Log"), "the tab is named")
-- (1.5.53) the tables: a column header is only its name (the sort arrow is drawn), an empty table has no "0 quests"
do
    local head, panel = frame.searchPanel.head, frame.searchPanel
    check(head ~= nil, "the table has its header")
    for _, t in ipairs(TEXTS_SET) do check(not t:find("^%a+ [%^v]$"), "no text arrow behind a column's name: " .. t) end
    step("saved, nothing in it", function() ns.UI_SetSearchMode(true, "saved") ADVANCE(1) end)
    check(panel.empty:IsShown() and panel.count:GetText() == "", "an empty table says so once")
end
-- (1.5.54) the header's small buttons: whole pixels, and as many free on one side of the picture as on the other
do
    local T, b, was = ns.Theme, frame.minimizeButton, Obj.GetEffectiveScale
    local function whole(v) return math.abs(v - math.floor(v + 0.5)) < 1e-6 end
    for _, scale in ipairs({ 0.4, 0.5333, 0.555, 0.64, 0.71, 0.9, 1 }) do
        function Obj:GetEffectiveScale() return scale end
        local k = 1440 / 768 * scale
        T.FitTool(b, 24)
        local n = b:GetWidth() * k
        check(whole(n) and math.abs(n - 24 * k) <= 0.5, "the button is whole pixels wide at " .. scale)
        for _, kind in ipairs({ "minimize", "restore" }) do
            for _, r in ipairs(b.fitBars[kind]) do
                for i = 1, 2 do
                    local from = n / 2 + r[i] * k - r[i + 2] * k / 2
                    check(whole(from) and whole(r[i + 2] * k), kind .. " on whole pixels at " .. scale)
                end
            end
        end
        local line = b.fitBars.minimize[1]
        check(line[1] == 0 and line[2] == 0, "the minimize line is in the middle")
        local icon = b:CreateTexture()
        T.FitTool(b, 24, icon, 16.5)
        local w = icon:GetWidth() * k
        check(whole(w) and whole((n - w) / 2), "a picture has the same room on both sides at " .. scale)
    end
    Obj.GetEffectiveScale = was
    T.FitTool(b, 24)
end
step("Quest Chains tab", function() frame.tabs[1]:GetScript("OnClick")(frame.tabs[1]) ADVANCE(1) end)
check(not ns.UI_IsSearchMode() and frame.listScroll:IsShown(), "back to the zones and the tree")
step("pick a quest", function() ns.UI_OpenQuest(firstEntry.id, firstQuest.id) ADVANCE(1) end)
check(ns.UI_LeftColumn() == "details", "its page takes the left column")
check(not frame.listScroll:IsShown(), "the zones make way for it")
local dp = ns.Detail_Frame()
local point = dp:GetPoint(1)
check(point == "TOPLEFT", "the page is on the left")
check((ns.DETAIL_INSET or 0) == 0, "the tree keeps the whole width right of it")
-- (1.5.53) the line under the quest's name fits on one line: no wide bars between its parts
for _, t in ipairs(TEXTS_SET) do check(not t:find("   |   ", 1, true), "no wide separators: " .. t) end
step("close the page", function() ns.Detail_Hide() ns.UI_Refresh() end)
check(ns.UI_LeftColumn() == "side" and frame.listScroll:IsShown(), "closing it brings the zones back")
step("close (1.4.10)", function() frame:Hide() end)

print("== (1.4.12) one button style, the toolbar in the header bar, the zone's map behind the tree")
step("open (1.4.12)", function() frame:Show() ns.UI_SetSearchMode(false) ns.UI_SelectEntry(firstEntry.id) ADVANCE(1) end)
local T = ns.Theme
local gb = T.CreateGoldButton(frame, "x", 80, 24)
check(gb.themeStyle == "primary" and gb.fill ~= nil, "the main action is our ember plate, not the game's red button")
check(T.CreateGhostButton(frame, "y", 80, 24).themeStyle == "ghost", "the other buttons are the same plate")
check((ns.TREE_TOP or 999) <= (ns.CONTENT_TOP or 0) + 70, "the tree starts right under the banner (" .. tostring(ns.TREE_TOP) .. ")")
local _, _, _, _, sy = frame.filtersButton:GetPoint(1)
check(sy and -sy < (ns.CONTENT_TOP or 0), "the filters sit in the header bar (" .. tostring(sy) .. ")")
step("enter a chain (1.4.12)", function() ns.UI_OpenQuest(firstEntry.id, firstQuest.id) ADVANCE(1) end)
local bp, brel = frame.chainBack:GetPoint(1)
check(bp == "RIGHT" and brel == frame.pinButton, "Back sits beside Pin on the banner")
local oldLayers, oldTex = C_Map.GetMapArtLayers, C_Map.GetMapArtLayerTextures
C_Map.GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end
C_Map.GetMapArtLayerTextures = function() local t = {} for i = 1, 12 do t[i] = 1000 + i end return t end
step("a map behind the tree", function() frame.treeMap:SetMap(1440) end)
check(frame.treeMap.frame:IsShown(), "the map shows")
C_Map.GetMapArtLayers = function() error("no such map") end
step("a map the client lacks", function() frame.treeMap:SetMap(9999) end)
check(not frame.treeMap.frame:IsShown(), "no map, no error")
C_Map.GetMapArtLayers, C_Map.GetMapArtLayerTextures = oldLayers, oldTex
step("EntryMap", function() ns.EntryMap(firstEntry) end)
step("Quest Log tab (1.4.12)", function() frame.tabs[2]:GetScript("OnClick")(frame.tabs[2]) ADVANCE(1) end)
check(not frame.pinButton:IsShown() and not frame.chainBack:IsShown(), "no Pin or Back left behind the table's Group by")
local _, holder = frame.searchPanel.box:GetPoint(1)
check(holder == frame.searchPanel:GetParent(), "the table's search box sits in the header bar too")
step("Quest Chains tab (1.4.12)", function() frame.tabs[1]:GetScript("OnClick")(frame.tabs[1]) ADVANCE(1) end)
step("close (1.4.12)", function() ns.Detail_Hide() frame:Hide() end)

print("== (1.4.12) game-art controls, soft banner, zoom shown 0-100 %")
do
    local T = ns.Theme
    local oldID = _G.GetFileIDFromPath
    _G.GetFileIDFromPath = function() return 1 end
    local ok1, ab = pcall(T.CreateArrowButton, frame, "prev", 26, "x")
    check(ok1 and ab ~= nil, "the side panel's arrow uses the game's page-arrow art when it is there (" .. tostring(ab) .. ")")
    local ok2, tb = pcall(T.CreateToolButton, frame, "center", 24, "x", "Interface\\X")
    check(ok2 and tb ~= nil and tb.icon ~= nil, "a tool button shows the game's picture when the file is there")
    _G.GetFileIDFromPath = nil
    local ok3, tb2 = pcall(T.CreateToolButton, frame, "plusBold", 24, "x", "Interface\\X")
    check(ok3 and tb2 ~= nil and tb2.icon == nil and tb2.shape == "plusBold", "else it draws its crisp shape")
    local okS = pcall(T.SetIcon, tb2, "restore") and pcall(T.SetIcon, tb2, "center")
    check(okS and tb2.glyph == "center" and tb2.shape == nil, "a kind with no shape falls back to the glyph")
    local oldHas = T.HasAtlas
    T.HasAtlas = function() return true end
    local okSl = pcall(function()
        local sl = CreateFrame("Slider", nil, frame)
        T.StyleSlider(sl)
    end)
    check(okSl, "the game's options slider art is used with no error where the client has it")
    local okA, tb3 = pcall(T.CreateToolButton, frame, "plusBold", 24, "x", { atlas = { "common-icon-zoomin" } })
    check(okA and tb3.icon ~= nil, "the zoom buttons use the game's zoom icons where the client has them")
    local okR = pcall(function()
        local rb = CreateFrame("Button", nil, frame)
        ns.UI_RoundIcon(rb, "Interface\\Icons\\INV_Misc_Note_02", true, 19, 16)
        ns.UI_RoundIcon(rb, "Interface\\Icons\\INV_Misc_Note_02", false)
        ns.UI_RoundIcon(rb, nil)
    end)
    check(okR, "section icons in the action buttons' frame draw with no error")
    T.HasAtlas = oldHas
    _G.GetFileIDFromPath = oldID
    local band = frame.headerBand
    check(band.ewStrips and #band.ewStrips >= 8, "the banner's light is soft strips, no hard rectangle")
    band:Hide()
    local allHidden = true
    for _, t in ipairs(band.ewStrips) do if t:IsShown() then allHidden = false end end
    check(allHidden, "hiding the banner hides all its strips")
    band:Show()
    local sb = T.CreateSearchBox(frame, 200, "s")
    check(math.floor(sb:GetHeight() + 0.5) == 24, "the search box is as high as the buttons beside it")
    local oldHas2 = T.HasAtlas
    T.HasAtlas = function() return true end
    local okF, fb = pcall(ns.FilterMenu, frame, { options = { { key = "a", label = "A" } }, get = function() return false end, set = function() end })
    T.HasAtlas = oldHas2
    check(okF and fb.dropLine ~= nil and fb.shape == "chevronDown" and not (fb.arrowTex and fb.arrowTex:IsShown()),
        "the Filters button: the crisp gold chevron in its own compartment, not the orange drop-down arrow")
end
print("== (1.5.5) the wheel zoom glides there")
do
    local ts = frame.treeScroll
    local z0 = ns.char.zoom or 1
    if z0 > 1.3 then ts:GetScript("OnMouseWheel")(ts, -1) ADVANCE(1) z0 = ns.char.zoom end
    ts:GetScript("OnMouseWheel")(ts, 1)
    ts:GetScript("OnMouseWheel")(ts, 1)
    ADVANCE(1)
    check(math.abs(ns.char.zoom - math.min(1.6, z0 * 1.15 * 1.15)) < 1e-3,
        "two wheel turns in a row add up (" .. tostring(z0) .. " -> " .. tostring(ns.char.zoom) .. ")")
end
print("== (1.5.32) the box above the tree searches every quest, in a list under it")
do
    frame:Show() ns.UI_SetSearchMode(false) ns.UI_SelectEntry(firstEntry.id) ADVANCE(1)
    local box
    local function scan(f) for _, c in ipairs({ f:GetChildren() }) do if rawget(c, "quickList") then box = c end scan(c) end end
    scan(frame)
    check(box ~= nil, "the box has its list")
    if box then
        -- a quest of another entry than the one on show
        local other
        for _, d in ipairs(ns.entryList) do
            if d.id ~= firstEntry.id then
                for _, q in ipairs(d.quests or {}) do if q.name and #q.name > 6 then other = { d = d, q = q } break end end
            end
            if other then break end
        end
        if other then
            box:SetFocus()
            box:SetText(other.q.name)
            box:GetScript("OnTextChanged")(box, true)
            check(box.quickList:IsShown(), "typing shows the list")
            local hit
            for _, c in ipairs({ box.quickList:GetChildren() }) do
                if c:IsShown() and rawget(c, "title") and c.title:GetText():find(other.q.name, 1, true) then hit = c end
            end
            check(hit ~= nil, "it lists a quest of another zone (" .. other.q.name .. ")")
            if hit then
                hit:GetScript("OnClick")(hit)
                ADVANCE(1)
                check(ns.char.selected == other.d.id, "a click opens that quest's tree (" .. tostring(ns.char.selected) .. " vs " .. tostring(other.d.id) .. ", " .. tostring(hit.title:GetText()) .. ")")
                local cur = ns.Detail_Current()
                check(cur and cur.id and true or false, "with a quest picked")
            end
        end
    end
end
print("== (1.5.39) quests of the other faction: hidden, and marked when shown")
do
    local q = ns.FindQuestDef(95663) -- "Dragonmaw Rumors": Horde, left without its faction by the generator
    if q then
        check(q.faction == "Horde", "the data fix gives it its faction (" .. tostring(q.faction) .. ")")
        check(ns.QuestOtherFaction(q) == "Horde", "an Alliance character sees it as the other faction's")
        check(not ns.QuestVisible(q, nil), "hidden while \"Show other faction\" is off")
        ns.char.filters.otherFaction = true
        check(ns.QuestVisible(q, nil), "shown with \"Show other faction\" on")
        ns.char.filters.otherFaction = false
    end
    local mine = ns.FindQuestDef(95737) -- "Seeking Caitlin": Alliance
    check(mine and mine.faction == "Alliance" and ns.QuestOtherFaction(mine) == nil, "the character's own faction is not marked")
end
print("== (1.5.40) the new dungeons list their quests")
for _, id in ipairs({ "kds", "dc", "alc", "bmh", "sht" }) do
    local d = ns.entries[id]
    check(d and #d.quests > 0, id .. " has quests (" .. tostring(d and #d.quests) .. ")")
    local q = d and d.quests[1]
    check(q and q.dungeon == id and q.entryId == id, id .. ": its quests are done inside it")
end
print("== (1.5.41) every dungeon and raid lists quests; the quests the data lacked are there")
do
    local empty = {}
    for _, d in ipairs(ns.entryList) do
        if (d.category == "dungeons" or d.category == "raids") and #d.quests == 0 then empty[#empty + 1] = d.id end
    end
    print("  dungeons/raids without quests: " .. (#empty > 0 and table.concat(empty, " ") or "none"))
    for _, id in ipairs(empty) do check(id == "dt" or id == "naxx", id .. " has no quests") end
    local q = ns.FindQuestDef(95454) -- "The Honor of the Kor'kron" (Alcaz Prison), missing from the generated data
    check(q and q.dungeon == "alc" and q.faction == "Horde", "a quest added from Questie's database is in its dungeon")
    local copy = false
    for _, c in ipairs(ns.entries.z16591 and ns.entries.z16591.quests or {}) do if c.id == 95312 then copy = true end end
    check(copy, "a quest Questie files under the Riverglades is listed there too")
end
print("== (1.5.42) dungeon quests say where they are picked up")
do
    local outside = ns.FindQuestDef(1486) -- "Deviate Hides": from Nalpak, outside Wailing Caverns
    check(outside and not ns.QuestStartsInside(outside) and (ns.QuestStartText(outside) or ""):find("Nalpak", 1, true), "picked up outside: the giver is named")
    local inside = ns.FindQuestDef(6981) -- "The Glowing Shard": an item found inside Wailing Caverns
    check(inside and ns.QuestStartsInside(inside), "a quest found inside the instance starts inside")
end
print("== (1.5.60) every quest's tooltip says who starts it and where")
do
    local NAMES = { [405] = "Desolace", [608] = "Nijel's Point" }
    local areaInfo = C_Map.GetAreaInfo
    C_Map.GetAreaInfo = function(a) return NAMES[a] or areaInfo(a) end
    local function start(npc, area, x, y) return { id = 1, giver = npc, start = { npc = npc, area = area, x = x, y = y } } end
    check(ns.QuestStartText(start("A", 405, 66.2, 9.6)) == "A, Nijel's Point, Desolace", "the place inside the zone: " .. tostring(ns.QuestStartText(start("A", 405, 66.2, 9.6))))
    check(ns.QuestStartText(start("A", 405, 1.1, 1.1)) == "A, Desolace", "no known place: the zone")
    check(ns.QuestStartText(start("A")) == "A" and ns.QuestStartText({ id = 1, giver = "A" }) == "A" and ns.QuestStartText({ id = 1 }) == nil, "without a place: the giver alone, or nothing")
    C_Map.GetAreaInfo = function(a) if a == 405 then return "Desolace" end end
    check(ns.QuestStartText(start("A", 405, 66.2, 9.6)) == "A, Desolace", "a place this client has no name for is left out")
    C_Map.GetAreaInfo = function(a) return NAMES[a] or areaInfo(a) end

    -- a quest without a start of its own: from the quest markers
    local loc, items, item = EW.QuestLocation, EW.itemStart, C_Item
    EW.QuestLocation = function(id)
        if id == 2 then return { name = "B", kind = "npc", spawns = { [7] = {} } }, 7, 1, 1 end
        if id == 3 then return { name = "Torn Note", kind = "drop", spawns = { [7] = {}, [8] = {} } }, 7, 1, 1 end
    end
    EW.itemStart = { [4] = 14646 }
    C_Item = { GetItemNameByID = function(i) return "Item " .. i end }
    check(ns.QuestStartText({ id = 2 }) == "B, Map 7", "the markers' giver and zone")
    check(ns.QuestStartText({ id = 3 }) == "Torn Note", "an item that drops in several zones: its name")
    check(ns.QuestStartText({ id = 4 }) == "Item 14646", "an item without a source: its name")
    EW.QuestLocation, EW.itemStart, C_Item = loc, items, item

    -- the tooltip itself, on the real cards
    local add, lines = GameTooltip.AddLine, nil
    GameTooltip.AddLine = function(self, text, r, g, b, wrap) lines[#lines + 1] = { text, r, g, b } return add(self, text, r, g, b, wrap) end
    local function card(id)
        for _, f in ipairs(FRAMES) do if f.quest and f.quest.id == id and f:GetScript("OnEnter") then return f end end
    end
    local tipLines
    local function tip(id, status)
        ns.UI_OpenQuest(ns.FindQuestDef(id).entryId, id) ADVANCE(1)
        local b = card(id)
        if not check(b, id .. " has a card") then return {} end
        local was = b.status
        lines, b.status = {}, status
        b:GetScript("OnEnter")(b)
        b.status = was
        local starts, done
        tipLines = lines
        for _, l in ipairs(lines) do l.raw = l[1] l[1] = l[1]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
        for _, l in ipairs(lines) do
            if l[1]:find("^Starts at: ") then starts = l end
            if l[1]:find("^Done inside ") then done = l end
            check(not l[1]:find("^Pick up") and not l[1]:find("^Starts inside"), "no old wording: " .. l[1])
        end
        return starts, done
    end
    local s, d = tip(1486, "available") -- "Deviate Hides", from outside Wailing Caverns
    check(s and s[1]:find("Nalpak, ", 1, true) and s[2] < s[3] and s[4] < s[3], "a dungeon quest: green, with its giver and place: " .. tostring(s and s[1]))
    check(d and d[2] == 1 and d[3] == 0.82, "and where it is done in yellow")
    -- (1.5.66) each kind of information in its own color
    check(s and s.raw:find("^Starts at: |cffffffffNalpak|r, |cff66ccff"), "the giver white, the places blue: " .. tostring(s and s.raw))
    check(d and d.raw:find("^Done inside .*instance: |cff66ccff[^|]+|r$"), "the dungeon blue: " .. tostring(d and d.raw))
    local level
    for _, l in ipairs(tipLines) do if l[1]:find("^Level ") then level = l end end
    check(level and level[1]:find("^Level %d+ %(min %d+%)$") and select(2, level.raw:gsub("|c%x%x%x%x%x%x%x%x%d+|r", "")) == 2, "the level and the lowest level colored: " .. tostring(level and level.raw))
    check(ns.PaintQuests("Requires: A") == "Requires: |cffffffffA|r" and ns.PaintQuests("Requires level 5") == "Requires level 5", "a requirement: its quest white")
    check(ns.PaintQuests("Requires: A", "|cffff0000") == "|cffff0000Requires: |r|cffffffffA|r", "the same in the details")
    check(ns.PaintQuests("Take it before A: B, or it can't be taken any more.") == "Take it before |cffffffffA: B|r, or it can't be taken any more.", "a warning: its quest white")
    s = tip(1486, "done")
    check(s and s[2] == s[3] and s[3] == s[4] and not s.raw:find("|c", 1, true), "gray once it is done, all of it")
    s, d = tip(8713, "available") -- "Starsong the Elder", inside the Sunken Temple
    check(s and s[1] == "Starts at: Elder Starsong, " .. ns.EntryName(ns.entries.st) and d, "a quest that starts inside names the dungeon: " .. tostring(s and s[1]))
    GameTooltip.AddLine = add
    C_Map.GetAreaInfo = areaInfo

    -- the generated places fit the quests
    local all, placed, silent = 0, 0, {}
    for _, e in ipairs(ns.entryList) do
        for _, q in ipairs(e.quests) do
            all = all + 1
            local text = ns.QuestStartText(q)
            if not text then silent[#silent + 1] = q.id elseif select(2, text:gsub("Area %d+", "")) == 2 then placed = placed + 1 end
        end
    end
    print(("  %d quests: %d with a place inside the zone, %d without any start in the data"):format(all, placed, #silent))
    check(placed > 2500, "most quests outside the cities name a place")
end
print("== (1.5.58) \"only one can be done\" shows only for quests this character could really lose")
do
    local me, faction = ns.PlayerProfile(), PLAYER.faction
    local wasClass, wasFile, wasRace = me.classId, me.classFile, me.raceId
    local function as(side, race, class, file) PLAYER.faction, me.raceId, me.classId, me.classFile = side, race, class, file end
    local function said(id) return table.concat(ns.QuestWarnings(ns.FindQuestDef(id)), "\n") end
    local ONLY, BEFORE = "Only one can be done", "Take it before"
    as("Alliance", 1, 2, "PALADIN")
    for _, id in ipairs({ 7070, 7041, 7065, 7068, 7029, 7064 }) do check(said(id) == "", id .. " (Maraudon): the other one is the other faction's: " .. said(id)) end
    local filters = ns.char.filters
    ns.char.filters = setmetatable({ otherFaction = true }, { __index = filters })
    check(said(7070) == "", "nor with the other faction's quests shown")
    ns.char.filters = filters
    check(said(97170) == "", "another race's Learning to Ride: " .. said(97170))
    check(said(9257) == "", "another class's Atiesh: " .. said(9257))
    check(said(1120):find(ONLY, 1, true) and said(1120):find("Goblins", 1, true), "a real choice still warns")
    check(said(93226):find(ONLY, 1, true) and said(93226):find("Gelkis", 1, true) and not said(93226):find("Magram", 1, true), "a real choice names only the own faction's: " .. said(93226))
    as("Alliance", 4, 11, "DRUID")
    check(said(98394) == "", "the Skyborne's own quest is no choice for a night elf: " .. said(98394))
    check(said(95511) == "", "nor are other races' mounts: " .. said(95511))
    as("Alliance", 1, 2, "PALADIN")
    COMPLETED_Q[218] = true
    check(not said(282):find(ONLY, 1, true) and said(282):find(BEFORE .. " Frostmane Hold", 1, true), "one that costs nothing but can be lost says so: " .. said(282))
    COMPLETED_Q[218] = nil
    check(said(8748) == "", "further on in a chain the choice was made: " .. said(8748))
    check(not said(2953):find(ONLY, 1, true), "a repeatable quest takes nothing away")
    COMPLETED_Q[8752] = true
    check(said(8757) == "" and ns.QuestLostTo(ns.FindQuestDef(8757)) == 8752, "a lost quest has no warnings")
    COMPLETED_Q[8752] = nil
    -- every quest, for a character of each side: whatever the line names is this character's, and taking the quest does cost it
    local shown, wrong = 0, {}
    local title, names = ns.QuestTitle, nil
    ns.QuestTitle = function(id, ...) if names then names[#names + 1] = id end return title(id, ...) end
    for _, who in ipairs({ { "Alliance", 1, 2, "PALADIN" }, { "Alliance", 4, 11, "DRUID" }, { "Horde", 2, 7, "SHAMAN" }, { "Horde", 5, 9, "WARLOCK" } }) do
        as(unpack(who))
        for _, d in ipairs(ns.entryList) do for _, q in ipairs(d.quests) do
            if q.exclusiveTo and ns.QuestForPlayer(q) and not q.breadcrumbFor and #ns.BreadcrumbsTo(q.id) == 0 then
                names = {}
                local text = table.concat(ns.QuestWarnings(q), "\n")
                local listed = names
                names = nil
                if text:find(ONLY, 1, true) then shown = shown + 1 end
                for _, id in ipairs(listed) do
                    local other, back = ns.FindQuestDef(id), false
                    for _, x in ipairs(other.exclusiveTo or {}) do back = back or x == q.id end
                    if not ns.QuestForPlayer(other) or not (back or text:find(BEFORE, 1, true)) then wrong[#wrong + 1] = q.id .. ">" .. id end
                end
            end
        end end
    end
    ns.QuestTitle = title
    check(shown > 50 and #wrong == 0, shown .. " shown, wrong: " .. table.concat(wrong, " "))
    PLAYER.faction, me.classId, me.classFile, me.raceId = faction, wasClass, wasFile, wasRace
end
print("== (1.5.59) event quests are grey while their event isn't running")
do
    local wasTime, level = C_DateAndTime, PLAYER.level
    local at
    local function day(y, m, d, h) at = { year = y, month = m, monthDay = d, hour = h or 12, minute = 0 } ns.ForgetEvents() end
    C_DateAndTime = { GetCurrentCalendarTime = function() return at end }
    PLAYER.level = 60
    local function st(id) local s, why = ns.QuestStatus(ns.FindQuestDef(id)) return s, table.concat(why or {}, "\n") end
    day(2026, 12, 30)
    for _, id in ipairs({ 8713, 8635, 8619, 8676, 98977 }) do
        local s, why = st(id)
        check(s == "event" and why:find("Lunar Festival", 1, true) and why:find("2 February 2027 to 16 February 2027", 1, true), id .. ": " .. s .. " " .. why)
        check(not ns.IsQuestAvailable(ns.FindQuestDef(id)), id .. " doesn't count as work")
    end
    check(st(6964) ~= "event" and st(8827) ~= "event", "Winter Veil runs on 30 December, its presents too")
    check(st(8860) == "event", "New Year hasn't started")
    check(st(1657) == "event" and st(8903) == "event" and st(9322) == "event" and st(8149) == "event" and st(7881) == "event", "the other events are off")
    check(select(2, st(171)):find("No next date", 1, true), "Children's Week has no date: " .. select(2, st(171)))
    check(select(2, st(7881)):find("4 January 2027 to 11 January 2027", 1, true), "the next Darkmoon Faire, over New Year: " .. select(2, st(7881)))
    check(st(7907) ~= "event" and st(7937) ~= "event", "decks and fortunes start from an item at any time")
    check(st(8492) ~= "event", "the war effort is left alone")
    day(2026, 12, 31) check(st(8860) ~= "event", "New Year on the 31st")
    day(2027, 1, 1) check(st(8860) ~= "event" and st(6964) ~= "event", "both still on 1 January")
    day(2027, 1, 2, 6) check(st(6964) == "event" and select(2, st(6964)):find("15 December 2027", 1, true), "Winter Veil over: " .. select(2, st(6964)))
    -- every Darkmoon Faire in the client's calendar data
    for m, d in pairs({ 4, 8, 8, 5, 3, 7 }) do
        day(2027, m, d, 3) check(st(7881) == "event", "faire not yet open, month " .. m)
        day(2027, m, d, 4) check(st(7881) ~= "event", "faire opens, month " .. m)
        day(2027, m, d + 7, 3) check(st(7881) ~= "event", "faire's last hour, month " .. m)
        day(2027, m, d + 7, 4) check(st(7881) == "event", "faire closes, month " .. m)
    end
    day(2027, 2, 2, 9) check(st(8713) == "event", "an hour before the Lunar Festival")
    day(2027, 2, 2, 10) check(st(8713) == "available", "the Lunar Festival starts: " .. st(8713))
    day(2027, 2, 16, 10) check(st(8713) == "event" and select(2, st(8713)):find("No next date", 1, true), "and ends")
    day(2026, 12, 30)
    COMPLETED_Q[8713] = true check(st(8713) == "done", "a done one stays done") COMPLETED_Q[8713] = nil
    local n = 0
    for id, key in pairs(ns.EVENT_OF) do n = n + 1 if not ns.EVENTS[key] or not ns.FindQuestDef(id) then check(false, "unknown quest or event: " .. id) end end
    check(n > 150, n .. " event quests")
    step("the grey card and its details", function() ns.UI_OpenQuest("st", 8713) ADVANCE(1) end)
    local card
    for _, b in ipairs(FRAMES) do if b.quest and b.quest.id == 8713 and b.status == "event" and b.sub then card = b end end
    check(card and (card.sub:GetText() or ""):find("Lunar Festival: not now", 1, true), "the card says so")
    at = nil ns.ForgetEvents() check(st(8713) == "available", "no date from the game: no claim")
    C_DateAndTime, PLAYER.level = wasTime, level
    ns.ForgetEvents()
end
print("== (1.5.65) inside, partly inside or outside its dungeon: the tooltip and the details say so")
do
    local function place(id) return (ns.QuestPlace(ns.FindQuestDef(id))) end
    local function text(id) return (ns.QuestPlaceText(ns.FindQuestDef(id))) end
    local mara = ns.EntryName(ns.entries.mara)
    for _, id in ipairs({ 7068, 7070 }) do
        check(text(id) == "Done just outside the instance, before the entrance: " .. mara, "Shadowshard Fragments: " .. tostring(text(id)))
    end
    for id, want in pairs({ [7028] = "inside", [214] = "both", [5063] = "part", [1951] = "inside", [8948] = "ending", [4004] = "from",
        [92914] = "outside", [94973] = "outside", [94968] = "inside", [8232] = "inside", [8257] = "inside", [84197] = "inside",
        [84204] = "inside", [8907] = "part", [1653] = "world", [4121] = "outside" }) do
        check(place(id) == want, id .. " is " .. tostring(place(id)) .. ", not " .. want)
    end
    check(place(1192) == nil, "a common ore: nothing is said")
    check(ns.QuestPlace({ id = 1, steps = { { name = "x", area = 405 } } }) == nil, "a quest without a dungeon: nothing")
    -- every looked-up quest exists, with a dungeon that exists, and every quest in a dungeon's list says something
    for id, p in pairs(ns.QUEST_PLACE) do
        check(ns.FindQuestDef(id), "unknown quest " .. id)
        check(p[2] == "" or ns.entries[p[2]], "unknown dungeon " .. tostring(p[2]))
    end
    for _, d in ipairs(ns.entryList) do
        if d.category == "dungeons" or d.category == "raids" then
            for _, q in ipairs(d.quests or {}) do if not ns.QuestPlaceText(q) then check(false, d.id .. " " .. q.id .. " says nothing") end end
        end
    end
    step("the card's tooltip and the details", function() TEXTS_SET = {} ns.UI_OpenQuest("mara", 7070) ADVANCE(1) end)
    check(table.concat(TEXTS_SET, "\n"):find("|cffffd133Done just outside the instance, before the entrance: |r|cff66ccff" .. mara .. "|r", 1, true), "the details' Instance section")
    local card
    for _, b in ipairs(FRAMES) do if b.quest and b.quest.id == 7070 and b.sub and b._scripts and b._scripts.OnEnter then card = b end end
    if check(card, "its card") then
        local lines, add = {}, GameTooltip.AddLine
        GameTooltip.AddLine = function(self, t, ...) lines[#lines + 1] = tostring(t) return add(self, t, ...) end
        card._scripts.OnEnter(card)
        GameTooltip.AddLine = add
        check(table.concat(lines, "\n"):find("Done just outside the instance", 1, true), "the tooltip: " .. table.concat(lines, " / "))
    end
end
print("== (1.5.56) objectives inside a dungeon say so, also in a class quest that goes to several")
do
    local q = ns.FindQuestDef(81790) -- "Materials of Significance" (paladin)
    local names = {}
    for _, e in ipairs(ns.QuestInstances(q)) do names[#names + 1] = e.id end
    check(table.concat(names, " ") == "mara brd", "Maraudon and Blackrock Depths (" .. table.concat(names, " ") .. ")")
    local was = { C_QuestLog.IsOnQuest, C_QuestLog.GetQuestObjectives, C_QuestLog.GetQuestTagInfo, C_QuestLog.GetQuestsOnMap }
    C_QuestLog.IsOnQuest = function() return true end
    C_QuestLog.GetQuestTagInfo = function() return { tagID = 81, tagName = "Dungeon" } end
    C_QuestLog.GetQuestsOnMap = function() return { { questID = 81790, x = 0.5, y = 0.5 }, { questID = 95454, x = 0.5, y = 0.5 } } end
    C_QuestLog.GetQuestObjectives = function() return {
        { text = "0/3 Infernal Core", type = "item", numFulfilled = 0, numRequired = 3 },
        { text = "0/1 Grave dust of one betrayed...", type = "item", numFulfilled = 0, numRequired = 1 },
        { text = "0/1 An elixir of fire...", type = "item", numFulfilled = 0, numRequired = 1 },
        { text = "0/1 A symbol of faith...", type = "item", numFulfilled = 0, numRequired = 1 } } end
    local steps = ns.QuestSteps(q)
    check(#steps == 6, "no objective twice (" .. #steps .. ")")
    check(steps[3].label:find("Grave dust", 1, true) and steps[3].area == 2100 and not steps[3].loc, "the grave dust: Maraudon, not the game's one point")
    check(steps[4].label:find("elixir", 1, true) and steps[4].area == 1584 and not steps[4].loc, "the elixir: Blackrock Depths")
    check(steps[5].label:lower():find("symbol", 1, true) and steps[5].loc and steps[5].loc.area == 267, "the symbol: Hillsbrad")
    local loc, entrance = ns.StepTarget(q, steps[4])
    check(entrance and loc == ns.entries.brd.entrance, "the elixir's waypoint is Blackrock Depths' entrance")
    loc, entrance = ns.StepTarget(q, steps[3])
    check(entrance and loc == ns.entries.mara.entrance, "the grave dust's is Maraudon's")
    step("open its details", function() TEXTS_SET = {} ns.UI_OpenQuest("c_PALADIN", 81790) ADVANCE(1) end)
    local shown = table.concat(TEXTS_SET, "\n")
    check(shown:find("Area 2100", 1, true) and shown:find("Area 1584", 1, true), "the details name both dungeons at the objectives")
    check(shown:find("Partly done inside the instance: ", 1, true), "and in the Instance section")
    -- a dungeon quest with several unknown places: the game's one point is not shown as everyone's zone
    local unknown = { id = 95454, name = "x", start = q.start, finish = q.finish }
    local list = ns.QuestSteps(unknown)
    check(list[2].guess and list[3].guess and list[2].loc, "unknown places in a dungeon quest are a guess")
    C_QuestLog.GetQuestTagInfo = function() return nil end
    check(not ns.QuestSteps(unknown)[2].guess, "a quest without the dungeon label is as before")
    C_QuestLog.IsOnQuest, C_QuestLog.GetQuestObjectives, C_QuestLog.GetQuestTagInfo, C_QuestLog.GetQuestsOnMap = unpack(was, 1, 4)
    for _, id in ipairs({ 78132, 78676, 80411, 95697, 98815, 96393, 96403 }) do
        check(#ns.QuestInstances(ns.FindQuestDef(id)) == 1, id .. " names its dungeon")
    end
end
print("== (1.5.48) the new raids list their own quests: Hyjal Summit's druid quests, Barrow Deeps' Owl Statuette")
do
    local function inEntry(entryId, questId)
        for _, q in ipairs(ns.entries[entryId] and ns.entries[entryId].quests or {}) do if q.id == questId then return q end end
    end
    local wild = inEntry("hs", 99602)
    check(inEntry("hs", 99600) and wild, "Hyjal Summit lists \"The Darkness Below\" and \"The Wild King Must Die\"")
    check(wild and wild.classes == 1024 and wild.requires and wild.requires[1] == 99600, "a druid quest, after \"The Darkness Below\"")
    check(inEntry("c_DRUID", 99602) ~= nil, "the druid's class page lists it too")
    local me = ns.PlayerProfile() -- the mock's UnitClass gives no class id: a mage (8), then a druid (11)
    local oldId = me.classId
    me.classId = 8
    check(wild and not ns.QuestVisible(wild, nil), "not shown to a mage")
    me.classId = 11
    check(wild and ns.QuestVisible(wild, nil), "shown to a druid")
    me.classId = oldId
    local owl = inEntry("bd", 97267)
    check(owl and owl.finish and owl.finish.npc == "Thera Duskwhisper", "Barrow Deeps lists the Unsullied Owl Statuette, handed in to Thera Duskwhisper")
    check(owl and ns.QuestStartsInside(owl), "its statuette is found inside the raid")
end
print("== (1.5.44) quests of the town of Dalaran are not listed as Dalaran dungeon quests")
do
    local inDal = false
    for _, q in ipairs(ns.entries.dal and ns.entries.dal.quests or {}) do if q.id == 96609 then inDal = true end end
    check(not inDal, "\"A Taste of Home\" (given in the town, done in Azshara) is not in the dungeon")
end
print("== (1.5) several sections open at once")
do
    local function headers()
        local list = {}
        for _, c in ipairs({ frame.listChild:GetChildren() }) do
            if c.cat and not c.entry and c:IsShown() then list[#list + 1] = c end
        end
        return list
    end
    local hs = headers()
    check(#hs >= 3, "the side panel shows the sections (" .. #hs .. ")")
    local a, b = hs[2] and hs[2].cat.id, hs[3] and hs[3].cat.id
    local function header(id) for _, h in ipairs(headers()) do if h.cat.id == id then return h end end end
    local function click(id) local h = header(id) h:GetScript("OnClick")(h) ADVANCE(1) end
    if a and b then
        if not header(a).open then click(a) end
        if not header(b).open then click(b) end
        check(header(a).open and header(b).open, "two sections stay open together")
        check(ns.char.categories and ns.char.categories[a] and ns.char.categories[b], "both are remembered")
        click(a)
        check(not header(a).open and header(b).open, "closing one leaves the other open")
    end
end
print("== (1.4.12) the collapsed strip: round icons in a ring; the collapse button in the zone filter's row")
do
    local ok = pcall(ns.UI_SetSideCollapsed, true)
    check(ok, "the side panel collapses with no error")
    local okR = pcall(ns.UI_Refresh)
    check(okR, "the collapsed strip draws with no error")
    ok = pcall(ns.UI_SetSideCollapsed, false)
    check(ok, "and expands again")
    pcall(ns.UI_Refresh)
    local _, rel = frame.collapseButton:GetPoint(1)
    check(rel == frame.zoneFilter, "the collapse button sits beside the zone filter (" .. tostring(rel) .. ")")
end
print("== (1.4.12) the map zooms in on the waypoint's spot")
do
    local oldOpen, oldWM, oldTimer = _G.OpenWorldMap, _G.WorldMapFrame, _G.C_Timer
    local opened, zoomed
    _G.OpenWorldMap = function(m) opened = m end
    _G.WorldMapFrame = { GetMapID = function() return opened end,
        ScrollContainer = { GetScaleForMaxZoom = function() return 2 end,
            InstantPanAndZoom = function(_, s, x, y) zoomed = { s, x, y } end } }
    _G.C_Timer = { After = function(_, f) f() end }
    local ok = pcall(ns.OpenMapAt, 1453, 0.5, 0.25)
    check(ok and opened == 1453, "the map opens on the waypoint's map")
    check(zoomed and zoomed[1] == 2 and zoomed[2] == 0.5 and zoomed[3] == 0.25, "and zooms in on the spot")
    _G.WorldMapFrame = { GetMapID = function() return opened end }
    check(pcall(ns.OpenMapAt, 1453, 0.5, 0.25), "a map with no scroll container just opens")
    _G.OpenWorldMap, _G.WorldMapFrame, _G.C_Timer = oldOpen, oldWM, oldTimer
end
print("== (1.4.12) many quests leading to many: one bar, not a bundle of lines")
do
    local base = {}
    for _, q in ipairs(firstEntry.quests) do
        base[#base + 1] = q
        if #base >= 8 then break end
    end
    if #base < 8 then
        for _, d in pairs(ns.entries) do
            if #d.quests >= 8 then base = {} for k = 1, 8 do base[k] = d.quests[k] end break end
        end
    end
    if #base >= 8 then
        local qs = {}
        for i = 1, 8 do
            local c = {}
            for k, v in pairs(base[i]) do c[k] = v end
            c.requires, c.requiresAny = nil, nil
            qs[i] = c
        end
        for i = 5, 8 do qs[i].requiresAny = { qs[1].id, qs[2].id, qs[3].id, qs[4].id } end
        local view = ns.NewTreeView(frame)
        local ok, err = pcall(view.Render, view, qs)
        check(ok, "the tree draws a many-to-many link (" .. tostring(err) .. ")")
        local ys = {}
        for _, t in ipairs(view.rails) do
            if t:IsShown() and t.isCore then
                local w, h = t:GetWidth(), t:GetHeight()
                if w > h then
                    local _, _, _, _, y = t:GetPoint(1)
                    ys[math.floor((y or 0) + 0.5)] = true
                end
            end
        end
        local n = 0
        for _ in pairs(ys) do n = n + 1 end
        check(n == 1, "four quests leading to four others share one bar (" .. n .. " heights)")
    else
        print("   (skipped: fewer than 8 quests in the test data)")
    end
end
print("== (1.4.12) the waypoint marker only for a quest focused in the quest chains")
do
    local QL = C_QuestLog
    local oldOn = QL.IsOnQuest
    QL.IsOnQuest = function() return true end
    step("focus by hand", function() ns.Focus_Set(firstQuest.id) end)
    check(ns.char.focusMarker == firstQuest.id, "focused in the chains: its marker")
    step("picked in the game's tracker", function() ns.Focus_Set(firstQuest.id + 1, nil, true) end)
    check(ns.char.focusMarker == nil, "picked in the game's log or tracker: no marker")
    step("autofocus", function() ns.Focus_Set(firstQuest.id + 2, true) end)
    check(ns.char.focusMarker == nil, "autofocus: no marker")
    step("clear", function() ns.Focus_Clear() end)
    QL.IsOnQuest = oldOn
end

print("== the game's own look: no Completao art, no Completao name on screen")
local own = {}
for _, t in ipairs(TEXTURES_SET) do
    if type(t) == "string" and t:find("AddOns") then own[#own + 1] = t end
end
check(#own == 0, "no addon-made art (" .. table.concat(own, ", ") .. ")")
local named = {}
for _, t in ipairs(TEXTS_SET) do if t:find("Completao") then named[#named + 1] = t end end
check(#named == 0, "the name Completao isn't shown (" .. table.concat(named, " | ") .. ")")

print("== without the game's templates it still works (plain frames)")
TEMPLATES_FAIL = true
for k in pairs(_G) do if type(k) == "string" and k:find("^EmberwakeChains") and k ~= "EmberwakeChainsDB" and k ~= "EmberwakeChainsCharDB" then _G[k] = nil end end
local EW2 = load(false)
step("ADDON_LOADED (2)", function() FIRE("ADDON_LOADED", "Emberwake") FIRE("PLAYER_ENTERING_WORLD") ADVANCE(3) end)
step("open (2)", function() EW2.Chains.UI_Toggle() ADVANCE(1) end)
check(_G.EmberwakeChainsFrame and _G.EmberwakeChainsFrame:IsShown(), "the plain window opens")
step("ShowQuest (2)", function() EmberwakeChainsAPI.ShowQuest(firstQuest.id) ADVANCE(1) end)
TEMPLATES_FAIL = false

------------------------------------------------------------------- 2. with Completao on
print("== with Completao on, the chains wait and offer the switch once")
RESET()
EmberwakeChainsDB, EmberwakeChainsCharDB, EmberwakeChainsAsked = nil, nil, nil
CompletaoDB = { shared = { zoom = 0.8 }, chars = { ["Tester-Realm"] = { done = { [5] = true } } } }
CompletaoCharDB = { perCharacter = true, pinned = { { entryId = "z1", questId = 7 } }, minimap = { angle = 100 } }
RELOADED, ADDON_LIST, POPUP_SHOWN = nil, {}, nil
local EW3 = load(true)
check(EW3.Chains.waiting, "waiting while Completao runs")
check(EmberwakeChainsAPI == nil, "no API of ours (Completao's own stays)")
check(EW3.Chains.entryList == nil, "the data isn't loaded twice")
FIRE("PLAYER_ENTERING_WORLD")
ADVANCE(5)
check(POPUP_SHOWN and POPUP_SHOWN.name == "EMBERWAKE_CHAINS_SWITCH", "the switch is offered in a dialog")
local dlg = StaticPopupDialogs.EMBERWAKE_CHAINS_SWITCH
check(dlg and dlg.button1 == "Switch", "a Switch button")
step("Not now", function() dlg.OnCancel(nil, nil, "clicked") end)
check(EmberwakeChainsAsked == true, "Not now: not asked again")
POPUP_SHOWN = nil
load(true)
FIRE("PLAYER_ENTERING_WORLD")
ADVANCE(5)
check(POPUP_SHOWN == nil, "not asked again after Not now")
step("/chains switch", function() SlashCmdList.EMBERWAKECHAINS("switch") end)
check(type(EmberwakeChainsDB) == "table" and EmberwakeChainsDB.shared and EmberwakeChainsDB.shared.zoom == 0.8, "Completao's account settings copied")
check(EmberwakeChainsDB.chars and EmberwakeChainsDB.chars["Tester-Realm"], "the progress of other characters copied")
check(EmberwakeChainsDB ~= CompletaoDB and EmberwakeChainsDB.shared ~= CompletaoDB.shared, "a copy, not the same table")
check(type(EmberwakeChainsCharDB) == "table" and EmberwakeChainsCharDB.pinned and EmberwakeChainsCharDB.pinned[1].questId == 7, "pinned chains copied")
check(ADDON_LIST.Completao == "off", "Completao turned off")
check(RELOADED, "reloaded")
EmberwakeChainsDB.shared.zoom = 1.3
step("/chains switch again", function() SlashCmdList.EMBERWAKECHAINS("switch") end)
check(EmberwakeChainsDB.shared.zoom == 1.3, "a second switch doesn't overwrite what changed since")

print("== after the switch the copied settings are used; /chains completao goes back")
RESET()
local EW4 = load(false)
step("start (4)", function() FIRE("ADDON_LOADED", "Emberwake") FIRE("PLAYER_ENTERING_WORLD") ADVANCE(3) end)
check(EW4.Chains.char and EW4.Chains.char.minimap and EW4.Chains.char.minimap.angle == 100, "the copied per-character settings are read")
ADDON_LIST, RELOADED = {}, nil
step("/chains completao", function() SlashCmdList.EMBERWAKECHAINS("completao") end)
check(ADDON_LIST.Completao == "on" and RELOADED, "Completao back on, reloaded")

------------------------------------------------------------------- key bindings never call a missing function
print("== key bindings")
check(type(EmberwakeChains_Toggle) == "function" and type(EmberwakeChains_TogglePreferences) == "function", "binding functions exist")
local bind = io.open(EMBERWAKE_DIR .. "/Bindings.xml"):read("*a")
check(bind:find("EmberwakeChains_Toggle%(%)") and bind:find("EmberwakeChainsTargetButton"), "Bindings.xml calls them")
load(true)
step("toggle key while Completao runs", function() EmberwakeChains_Toggle() end)

local unknown = {}
for k in pairs(UNKNOWN_METHODS or {}) do unknown[#unknown + 1] = k end
table.sort(unknown)
print("WIDGET METHODS CALLED (mock no-ops): " .. table.concat(unknown, " "))
print("FAILS", FAILS)
