-- A small stand-in for the WoW client and Questie, enough to run QuestReady for real against
-- the full quest database. Lua 5.1.

NOW = 1000
FRAMES = {}
TIMERS = {}
ERRORS_THROWN = {}

local unpack = unpack or table.unpack
-- WoW's xpcall passes extra arguments on to the function
local rawxpcall = xpcall
function xpcall(f, h, ...)
    local n, a = select("#", ...), { ... }
    return rawxpcall(function() return f(unpack(a, 1, n)) end, h)
end

---------------------------------------------------------------------------
-- Frames and regions
---------------------------------------------------------------------------
local Obj = {}
Obj.__index = function(t, k)
    local v = Obj[k]
    if v ~= nil then return v end
    -- any other widget method (they start with a capital): accepted, does nothing
    if type(k) == "string" and k:match("^%u") then
        UNKNOWN_METHODS = UNKNOWN_METHODS or {}
        UNKNOWN_METHODS[k] = true
        return function() end
    end
    return nil
end

local function new(kind, name, parent)
    local o = setmetatable({ _kind = kind or "Frame", _shown = true, _scripts = {}, _events = {}, _regions = {},
        _children = {}, _w = 0, _h = 0, _alpha = 1, _parent = parent, _lines = {} }, Obj)
    if name then _G[name] = o end
    return o
end

function Obj:SetScript(n, f) self._scripts[n] = f end
function Obj:GetScript(n) return self._scripts[n] end
function Obj:HasScript() return true end
function Obj:HookScript(n, f)
    local old = self._scripts[n]
    self._scripts[n] = old and function(...) old(...) f(...) end or f
end
function Obj:RegisterEvent(e) self._events[e] = true end
function Obj:UnregisterAllEvents() self._events = {} end
function Obj:Show() local was = self._shown; self._shown = true; if not was and self._scripts.OnShow then self._scripts.OnShow(self) end end
function Obj:Hide() local was = self._shown; self._shown = false; if was and self._scripts.OnHide then self._scripts.OnHide(self) end end
function Obj:SetShown(v) if v then self:Show() else self:Hide() end end
function Obj:IsShown() return self._shown end
function Obj:IsVisible()
    local o = self
    while o do if not o._shown then return false end o = o._parent end
    return true
end
function Obj:SetSize(w, h) self._w, self._h = w, h end
function Obj:SetWidth(w) self._w = w end
function Obj:SetHeight(h) self._h = h end
function Obj:GetSize() return self._w, self._h end
function Obj:GetWidth() return self._w end
function Obj:GetHeight() return self._h end
function Obj:GetBottom() return self._bottom end
function Obj:GetLeft() return self._left end
function Obj:GetRight() return self._right end
function Obj:GetCenter() return 100, 100 end
function Obj:SetPoint(point, rel, relPoint, x, y)
    self._points = self._points or {}
    if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint end
    for _, p in ipairs(self._points) do
        if p[1] == point then p[2], p[3], p[4], p[5] = rel, relPoint, x, y; return end
    end
    table.insert(self._points, { point, rel, relPoint, x, y })
end
function Obj:ClearAllPoints() self._points = {} end
function Obj:GetNumPoints() return self._points and #self._points or 0 end
function Obj:GetPoint(i) local p = self._points and self._points[i]; if p then return p[1], p[2], p[3], p[4], p[5] end end
function Obj:GetEffectiveScale() return 0.71 end
function Obj:GetFrameLevel() return 1 end
function Obj:GetFrameStrata() return "MEDIUM" end
function Obj:SetAlpha(a) self._alpha = a end
function Obj:EnableMouse(on) self._mouse = on and true or false end
function Obj:IsMouseEnabled() return self._mouse ~= false end
function Obj:GetAlpha() return self._alpha end
function Obj:SetParent(p) self._parent = p end
function Obj:GetParent() return self._parent end
function Obj:GetObjectType() return self._kind end
function Obj:CreateTexture() local r = new("Texture", nil, self); self._regions[#self._regions + 1] = r; return r end
function Obj:CreateFontString() local r = new("FontString", nil, self); self._regions[#self._regions + 1] = r; return r end
function Obj:GetRegions() return unpack(self._regions) end
function Obj:CreateMaskTexture() return new('MaskTexture', nil, self) end
function Obj:AddMaskTexture(m) self._mask = m end
function Obj:GetChildren() return unpack(self._children) end
function Obj:CreateAnimationGroup() return new("AnimationGroup") end
function Obj:CreateAnimation() return new("Animation") end
function Obj:GetAnimationGroups() end
function Obj:SetTexture(t) self._tex = t; self._atlas = nil end
function Obj:GetTexture() return self._tex end
function Obj:SetAtlas(a) self._atlas = a; self._tex = "atlasfile" end
function Obj:GetAtlas() return self._atlas end
-- (as in the game: a crop stays on the texture when it gets another picture, an atlas too)
function Obj:SetTexCoord(l, r, t, b, l2, t2, r2, b2)
    if l2 then self._coord = { l, r, t, b, l2, t2, r2, b2 } else self._coord = { l, t, l, b, r, t, r, b } end
end
function Obj:GetTexCoord()
    local c = self._coord
    if c then return unpack(c) end
    return 0, 0, 0, 1, 1, 0, 1, 1
end
function Obj:GetVertexColor() return 1, 1, 1, 1 end
function Obj:IsDesaturated() return self._desat or false end
function Obj:SetDesaturated(v) self._desat = v end
function Obj:SetText(t) self._text = t end
function Obj:GetText() return self._text end
function Obj:GetStringWidth() return 60 end
function Obj:GetStringHeight() return (STRING_HEIGHT and STRING_HEIGHT(self)) or 36 end
function Obj:SetAttribute(k, v) self._attr = self._attr or {}; self._attr[k] = v end
function Obj:GetAttribute(k) return self._attr and self._attr[k] end
function Obj:SetChecked(v) self._checked = v end
function Obj:GetChecked() return self._checked end
function Obj:SetMinMaxValues(a, b) self._min, self._max = a, b end
function Obj:SetValue(v)
    self._value = v
    if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, v) end
end
function Obj:GetValue() return self._value or 0 end
function Obj:GetMapID() return self._mapID end
function Obj:NumLines() return 0 end
function Obj:GetTextColor() local c = self._color; if c then return c[1], c[2], c[3] end return 1, 1, 1 end
function Obj:SetTextColor(r, g, b) self._color = { r, g, b } end
-- tooltip
function Obj:SetOwner() self._lines = {} end
function Obj:ClearLines() self._lines = {} end
function Obj:AddLine(t) assert(type(t) == "string", "AddLine needs a string, got " .. type(t)); self._lines[#self._lines + 1] = t end
function Obj:GetUnit() return "Name", "mouseover" end
function Obj:Click(button) if self._scripts.OnClick then self._scripts.OnClick(self, button or "LeftButton") end end
function Obj:Cancel() self._cancelled = true end
function Obj:Raise() end
function Obj:SetEnabled() end

function CreateFrame(kind, name, parent)
    local f = new(kind, name, parent)
    if parent and parent._children then parent._children[#parent._children + 1] = f end
    FRAMES[#FRAMES + 1] = f
    return f
end

function RESET()
    FRAMES, TIMERS, ERRORS_THROWN = {}, {}, {}
    UIParent = CreateFrame("Frame", "UIParent")
    WorldFrame = CreateFrame("Frame")
    Minimap = CreateFrame("Frame")
    GameTooltip = CreateFrame("GameTooltip", "GameTooltip")
    WorldMapFrame = CreateFrame("Frame", "WorldMapFrame")
    WorldMapFrame._shown = false
    WorldMapFrame.ScrollContainer = CreateFrame("Frame", nil, WorldMapFrame)
    WorldMapFrame.ScrollContainer.Child = CreateFrame("Frame", nil, WorldMapFrame.ScrollContainer)
    function WorldMapFrame:GetCanvas() return self.ScrollContainer.Child end
    function WorldMapFrame.OnMapChanged() end
    function WorldMapFrame:AddCanvasClickHandler(fn, priority) CANVAS_CLICK, CANVAS_CLICK_PRIORITY = fn, priority end
    UISpecialFrames = {}
    SlashCmdList = {}
    CVARS = { ResampleAlwaysSharpen = "0", ResampleSharpness = "0.2", renderScale = "1", useMaxFPS = "0", maxFPS = "100" }
    CVAR_WRITES = 0
    SharpNoFlickerDB = nil
    QuestReadyDB = nil
    if COMPLETE then
        for k in pairs(COMPLETE) do COMPLETE[k] = nil end
        for k in pairs(ACTIVE) do ACTIVE[k] = nil end
        for k in pairs(QHIDDEN) do QHIDDEN[k] = nil end
    end
    if PINS then
        PINS.worldmapPins, PINS.minimapPins, PINS.worldmapPinRegistry, PINS.minimapPinRegistry = {}, {}, {}, {}
    end
    if Questie then Questie.db.profile.enableAvailable, Questie.db.profile.enableAvailableItems = true, true end
    GOSSIP_AVAILABLE, GOSSIP_ACTIVE, DETAIL_QUEST, PROGRESS_ITEMS, NPC_GUID = nil, nil, nil, nil, nil
    QUESTLOG, WATCHES, ZONE = {}, {}, "Elwynn Forest"
    GAME_SORTS, GAME_ADDS_TOP, QCOMPLETE, QOBJECTIVES = false, false, nil, nil
    POPUP_SHOWN, RELOADED, MENU, MENU_MODS = nil, nil, nil, nil
    QuestObjectiveTracker, ObjectiveTrackerFrame = nil, nil
    if Questie then Questie.db.profile.trackerEnabled = nil; Questie.db.char.TrackedQuests = nil end
    if MAKE_TRACKER then MAKE_TRACKER() end
end
RESET()

function hooksecurefunc(t, name, hook)
    if type(t) ~= "table" then return end
    local old = t[name]
    t[name] = function(...) local r = { old(...) } hook(...) return unpack(r) end
end

function FIRE(event, ...)
    for i = 1, #FRAMES do
        local f = FRAMES[i]
        if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
    end
end

C_Timer = {}
function C_Timer.After(d, fn) TIMERS[#TIMERS + 1] = { at = NOW + d, fn = fn } end
function C_Timer.NewTicker(d, fn)
    local t = { at = NOW + d, fn = fn, every = d }
    function t:Cancel() self.dead = true end
    TIMERS[#TIMERS + 1] = t
    return t
end

-- Lets `seconds` of game time pass, in frames
function ADVANCE(seconds, step)
    step = step or 0.05
    local stop = NOW + seconds
    while NOW < stop do
        NOW = NOW + step
        local due = {}
        for i = #TIMERS, 1, -1 do
            local t = TIMERS[i]
            if t.dead then table.remove(TIMERS, i)
            elseif t.at <= NOW then
                due[#due + 1] = t
                if t.every then t.at = NOW + t.every else table.remove(TIMERS, i) end
            end
        end
        for _, t in ipairs(due) do t.fn() end
        for i = 1, #FRAMES do
            local f = FRAMES[i]
            if f._shown and f._scripts.OnUpdate then f._scripts.OnUpdate(f, step) end
        end
    end
end

---------------------------------------------------------------------------
-- Client API
---------------------------------------------------------------------------
PLAYER = { level = 10, race = "Human", class = "MAGE", faction = "Alliance", map = 12, x = 0.42, y = 0.66,
           profs = {}, items = {}, shift = false, combat = false }
RACE_FLAG = { Human = 1, Orc = 2, Dwarf = 4, NightElf = 8, Scourge = 16, Tauren = 32, Gnome = 64, Troll = 128 }
CLASS_FLAG = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }

function GetTime() return NOW end
function debugprofilestop() return os.clock() * 1000 end
function debugstack() return "stack" end
function geterrorhandler() return function(e) ERRORS_THROWN[#ERRORS_THROWN + 1] = tostring(e) end end
function date() return "2026-11-14 05:00:00" end
function GetBuildInfo() return "1.60.1", "70938", "Nov 1 2026", 16001 end
function GetLocale() return "enUS" end
function UnitLevel() return PLAYER.level end
function UnitName(u) if u == "npc" or u == "questnpc" then return NPC_NAME or "Some NPC" end return "Tester" end
function GetRealmName() return "Realm" end
function UnitFactionGroup() return PLAYER.faction end
function UnitClass() return PLAYER.class, PLAYER.class end
function UnitRace() return PLAYER.race, PLAYER.race end
function UnitGUID(u)
    if u == "npc" or u == "questnpc" or u == "mouseover" then return NPC_GUID end
end
function GetItemCount(i) return PLAYER.items[i] or 0 end
function IsShiftKeyDown() return PLAYER.shift end
function InCombatLockdown() return PLAYER.combat end
function IsInInstance() return false end
function GetPhysicalScreenSize() return 3440, 1440 end
function GetInventoryItemLink() return nil end
function GetItemInfoInstant(id)
    local it = ITEMINFO and ITEMINFO[id]
    if not it then return nil end
    return id, nil, nil, it.loc, nil, it.class, it.sub
end
function GetItemInfo(id) local it = ITEMINFO and ITEMINFO[id]; if it then return it.name, nil, nil, it.ilvl end end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strsplit(sep, s)
    local out = {}
    for part in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = part end
    return unpack(out)
end
tinsert = table.insert
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
C_Map = {}
function C_Map.GetBestMapForUnit() return PLAYER.map end
function C_Map.GetMapInfo(m)
    if MAPS and MAPS[m] then local i = MAPS[m]; return { mapID = m, name = i[1], mapType = i[2], parentMapID = i[3] } end
    return { name = "Map " .. tostring(m), mapType = 3, parentMapID = 0 }
end
function C_Map.GetMapChildrenInfo(root)
    local out = {}
    for id, i in pairs(MAPS or {}) do if id ~= root then out[#out + 1] = { mapID = id, name = i[1], mapType = i[2], parentMapID = i[3] } end end
    return out
end
function C_Map.GetPlayerMapPosition() return { GetXY = function() return PLAYER.x, PLAYER.y end } end
C_QuestLog = {}
function C_QuestLog.GetTitleForQuestID() return nil end
function C_QuestLog.IsOnQuest(q) return ACTIVE[q] ~= nil end
C_Texture = {}
function C_Texture.GetAtlasInfo(n) if ATLASES and ATLASES[n] then return { file = "x" } end end
C_AddOns = {}
function C_AddOns.IsAddOnLoaded(n) return LOADED and LOADED[n] or false end
function C_AddOns.GetAddOnMetadata() return "x.y" end
C_GossipInfo = {}
function C_GossipInfo.GetAvailableQuests() return GOSSIP_AVAILABLE or {} end
function C_GossipInfo.GetActiveQuests() return GOSSIP_ACTIVE or {} end
function GetQuestID() return DETAIL_QUEST or 0 end
function GetNumAvailableQuests() return 0 end
function GetNumActiveQuests() return 0 end
function GetNumQuestItems() return PROGRESS_ITEMS and #PROGRESS_ITEMS or 0 end
function GetQuestItemInfo(_, i) local it = PROGRESS_ITEMS[i]; return "n", "t", it[2], 1, true, it[1] end

---------------------------------------------------------------------------
-- Map libraries
---------------------------------------------------------------------------
local pins = { worldmapPins = {}, minimapPins = {}, worldmapPinRegistry = {}, minimapPinRegistry = {} }
local hbd = {}
function hbd:GetWorldCoordinatesFromZone(x, y, m) return x * 1000, y * 1000, m end
function hbd:GetPlayerZonePosition() return PLAYER.x, PLAYER.y, PLAYER.map end
function hbd:GetZoneDistance(m1, x1, y1, m2, x2, y2)
    if m1 ~= m2 then return nil end
    return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) * 1000
end
local function add(reg, byRef, ref, icon, m, x, y, flag)
    assert(type(x) == "number" and type(y) == "number" and type(m) == "number", "pin coordinates")
    byRef[ref] = byRef[ref] or {}
    for _, other in pairs(byRef) do other[icon] = nil end    -- (an icon added again leaves its old place)
    byRef[ref][icon] = true
    reg[icon] = { x = x * 1000, y = y * 1000, instanceID = m, uiMapID = m, mapX = x, mapY = y, flag = flag }
end
local function removeAll(reg, byRef, ref)
    for icon in pairs(byRef[ref] or {}) do reg[icon] = nil end
    byRef[ref] = {}
end
function pins:AddWorldMapIconMap(ref, icon, m, x, y, flag) add(self.worldmapPins, self.worldmapPinRegistry, ref, icon, m, x, y, flag) end
function pins:AddMinimapIconMap(ref, icon, m, x, y) add(self.minimapPins, self.minimapPinRegistry, ref, icon, m, x, y) end
function pins:RemoveAllWorldMapIcons(ref) removeAll(self.worldmapPins, self.worldmapPinRegistry, ref) end
function pins:RemoveAllMinimapIcons(ref) removeAll(self.minimapPins, self.minimapPinRegistry, ref) end
PINS = pins
HBD_PINS_WORLDMAP_SHOW_CURRENT = -1
-- (the addon's own copies in Libs\ see a newer version here and stand aside; t_library.lua runs them for real)
LibStub = setmetatable({ minor = 99, NewLibrary = function() end }, { __call = function(_, name)
    if name == "HereBeDragons-Pins-2.0" then return pins, 17 end
    if name == "HereBeDragons-2.0" then return hbd, 35 end
end })

---------------------------------------------------------------------------
-- Questie, on the real data (data.lua: QUESTS, NPCS, OBJECTS, ITEMS)
---------------------------------------------------------------------------
COMPLETE, ACTIVE, QHIDDEN = {}, {}, {}
local QF = { "name", "startedBy", "finishedBy", "requiredLevel", "questLevel", "requiredRaces", "requiredClasses",
    "objectivesText", "triggerEnd", "objectives", "sourceItemId", "preQuestGroup", "preQuestSingle", "childQuests",
    "inGroupWith", "exclusiveTo", "zoneOrSort", "requiredSkill", "requiredMinRep", "requiredMaxRep",
    "requiredSourceItems", "nextQuestInChain", "questFlags", "specialFlags", "parentQuest", "reputationReward",
    "breadcrumbForQuestId", "breadcrumbs", "extraObjectives", "requiredSpell", "requiredSpecialization",
    "requiredMaxLevel", "availableUntilCompleted", "availableStartingWith", "requiredRanks", "disabledByQuest" }
local function index(names) local t = {} for i, n in pairs(names) do t[n] = i end return t end
local QI = index(QF)
local NI = { name = 1, spawns = 7, waypoints = 8, friendlyToFaction = 13 }
local OI = { name = 1, spawns = 4 }
local II = { name = 1, npcDrops = 2, objectDrops = 3, vendors = 14 }

local QuestieDB = { QuestPointers = {} }
function QuestieDB.QueryQuestSingle(id, key) local q = QUESTS[id]; return q and q[assert(QI[key], key)] end
function QuestieDB.QueryNPCSingle(id, key) local q = NPCS[id]; return q and q[assert(NI[key], key)] end
function QuestieDB.QueryObjectSingle(id, key) local q = OBJECTS[id]; return q and q[assert(OI[key], key)] end
function QuestieDB.QueryItemSingle(id, key) local q = ITEMS[id]; return q and q[assert(II[key], key)] end
function QuestieDB.IsDoable() return true end
function QuestieDB.IsRepeatable(id) local f = QUESTS[id] and QUESTS[id][24] or 0; return f % 2 == 1 end
function QuestieDB.IsActiveEventQuest() return false end

local mods = {
    QuestieDB = QuestieDB,
    QuestiePlayer = {
        HasRequiredRace = function(r) local f = RACE_FLAG[PLAYER.race]; return (not r) or r == 0 or (r % (2 * f) >= f) end,
        HasRequiredClass = function(r) local f = CLASS_FLAG[PLAYER.class]; return (not r) or r == 0 or (r % (2 * f) >= f) end,
    },
    QuestieLib = { GetEffectiveQuestLevel = function(id, level)
        local q = QUESTS[id]
        local ql, rl = q[5], q[4] or 0
        if ql == -1 then
            if rl > level then ql = rl else ql = level; rl = level end
        end
        return ql, rl, q[32] or 0
    end },
    QuestieReputation = { HasFactionAndReputationLevel = function(_, minRep, maxRep)
        local above = (not minRep) or (REP_OK ~= false)
        return above, true, true, true
    end },
    QuestieProfessions = {
        HasProfessionAndSkillLevel = function(_, s) local v = PLAYER.profs[s[1]]; return v ~= nil, v ~= nil and v >= s[2] end,
        GetProfessionName = function(_, id) return "Profession" .. id end,
    },
    QuestieCorrections = { hiddenQuests = {} },
    ZoneDB = {
        GetUiMapIdByAreaId = function(_, a) return a end,
        GetDungeonLocation = function() return nil end,
    },
    ActiveQuests = { GetAll = function() return ACTIVE end },
    QuestieCompat = {
        GetQuestGreenRange = function() local l = PLAYER.level; return l <= 5 and 4 or l <= 39 and (5 + math.floor(l / 10)) or 8 + math.floor((l - 40) / 5) end,
        GetAvailableQuests = function() return C_GossipInfo.GetAvailableQuests() end,
        GetActiveQuests = function() return C_GossipInfo.GetActiveQuests() end,
    },
    QuestieQuest = { ToggleAvailableQuests = function(v) QUESTIE_TOGGLED = v end },
    QuestieQuestBlacklist = { AQWarEffortQuests = { [8795] = true }, InvasionQuests = {} },
    ContentPhases = { IsInvasionActive = {} },
    Expansions = { Current = 1 },
}
QuestieLoader = {
    ImportModule = function(_, n) mods[n] = mods[n] or {}; return mods[n] end,
    CreateModule = function(_, n) mods[n] = mods[n] or {}; return mods[n] end,
}
Questie = {
    db = { char = { complete = COMPLETE, hidden = QHIDDEN }, profile = { enableAvailable = true, enableAvailableItems = true } },
    API = { RegisterOnReady = function(fn) fn() end },
}
LibQuestieDB = { Quest = { GetRaw = function(id, key) local q = QUESTS[id]; return q and q[QI[key]] end } }

function LOAD_DATA(path)
    dofile(path)
    for id in pairs(QUESTS) do QuestieDB.QuestPointers[id] = true end
end

function LOAD_ADDON(dir, files)
    NS = {}
    for _, f in ipairs(files) do
        local chunk = assert(loadfile(dir .. "/" .. f))
        chunk("QuestReady", NS)
    end
    return NS
end

-- Questie's real quest blacklist (event quests, quests not in the game, ...)
function LOAD_BLACKLIST(dir)
    Questie.IsForever = true
    setmetatable(mods.ContentPhases, { __index = function(_, k) if type(k) == "string" and k:find("^Blacklist") then return function(q) return q end end if type(k) == "string" and k:find("^Is") then return function() return false end end return {} end })
    Questie.Debug = Questie.Debug or function() end
    dofile(dir .. "/Modules/Expansions.lua")
    dofile(dir .. "/Database/Corrections/QuestieQuestBlacklist.lua")
    local list = mods.QuestieQuestBlacklist:Load()
    local n = 0
    for id, v in pairs(list) do
        if v then mods.QuestieCorrections.hiddenQuests[id] = v; n = n + 1 end
    end
    return n
end

TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) TOOLTIP_UNIT_HOOK = fn end }
Enum = { TooltipDataType = { Unit = 2 } }

---------------------------------------------------------------------------
-- Quest log, quest watches, the game's tracker, menus and popups
---------------------------------------------------------------------------
QUESTLOG, WATCHES, ZONE = {}, {}, "Elwynn Forest"
GAME_SORTS, GAME_ADDS_TOP = false, false     -- how this pretend game orders its watch list
local function watchIndex(id) for i, v in ipairs(WATCHES) do if v == id then return i end end end
function C_QuestLog.GetNumQuestLogEntries() return #QUESTLOG end
function C_QuestLog.GetInfo(i)
    local e = QUESTLOG[i]
    if not e then return nil end
    if e.header then return { isHeader = true, title = e.header } end
    return { isHeader = false, questID = e.id, level = e.level, difficultyLevel = e.level, title = e.title }
end
function C_QuestLog.GetNumQuestWatches() return #WATCHES end
function C_QuestLog.GetQuestIDForQuestWatchIndex(i) return WATCHES[i] end
function C_QuestLog.AddQuestWatch(id)
    if watchIndex(id) then return end
    if GAME_ADDS_TOP then table.insert(WATCHES, 1, id) else table.insert(WATCHES, id) end
    if GAME_SORTS then table.sort(WATCHES, function(a, b) return a > b end) end
    FIRE("QUEST_WATCH_LIST_CHANGED", id, true)
end
function C_QuestLog.RemoveQuestWatch(id)
    local i = watchIndex(id)
    if not i then return end
    table.remove(WATCHES, i)
    FIRE("QUEST_WATCH_LIST_CHANGED", id, false)
end
function C_QuestLog.IsComplete(id) return QCOMPLETE and QCOMPLETE[id] or false end
function C_QuestLog.GetQuestObjectives(id) return QOBJECTIVES and QOBJECTIVES[id] or {} end
function C_QuestLog.GetQuestDifficultyLevel(id)
    for _, e in ipairs(QUESTLOG) do if e.id == id then return e.level end end
end
function GetRealZoneText() return ZONE end
function GetQuestDifficultyColor(level) return { r = 0.5, g = level / 100, b = 0.1 } end
RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
StaticPopupDialogs = {}
function StaticPopup_Show(name, _, _, data)
    POPUP_SHOWN = { name = name, data = data }
    return true
end
function ReloadUI() RELOADED = true end
MenuUtil = {}
function MenuUtil.CreateContextMenu(owner, gen)
    MENU = { items = {} }
    local root = {}
    function root:CreateTitle(t) table.insert(MENU.items, { title = t }) end
    function root:CreateDivider() table.insert(MENU.items, { divider = true }) end
    -- a button is also a submenu: its checkboxes are listed in MENU.items with sub = the button's text
    function root:CreateButton(t, fn)
        table.insert(MENU.items, { text = t, click = fn })
        local sub = {}
        function sub:CreateCheckbox(st, isSel, setSel, data)
            table.insert(MENU.items, { text = st, data = data, sub = t, selected = isSel(data), click = function() setSel(data) end })
        end
        return sub
    end
    function root:CreateCheckbox(t, isSel, setSel, data)
        table.insert(MENU.items, { text = t, data = data, selected = isSel(data), click = function() setSel(data) end })
    end
    function root:CreateRadio(t, isSel, setSel, data)
        table.insert(MENU.items, { text = t, data = data, selected = isSel(data), click = function() setSel(data) end })
    end
    gen(owner, root)
end
Menu = { ModifyMenu = function(tag, fn) MENU_MODS = MENU_MODS or {}; MENU_MODS[tag] = fn end }

function MAKE_TRACKER()
    local t = CreateFrame("Frame", "QuestObjectiveTracker")
    t.Header = CreateFrame("Frame", nil, t)
    t.Header.MinimizeButton = CreateFrame("Button", nil, t.Header)
    t.ContentsFrame = CreateFrame("Frame", nil, t)
    function t.OnBlockHeaderEnter() end
    function t.OnBlockHeaderLeave() end
    function t.Update() end
    function t:GetContextMenuParent() return self end
    ObjectiveTrackerFrame = CreateFrame("Frame", "ObjectiveTrackerFrame")
    -- rebuilds its blocks from the watch list, the way the game would
    function t:Rebuild()
        t.ContentsFrame._children = {}
        local prev
        for _, id in ipairs(WATCHES) do
            local b = CreateFrame("Frame", nil, t.ContentsFrame)
            b.id = id
            b._h = (BLOCK_HEIGHT and BLOCK_HEIGHT[id]) or 0
            if prev then b:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -8) else b:SetPoint("TOPLEFT", t.ContentsFrame, "TOPLEFT", 0, 0) end
            prev = b
            b.HeaderText = b:CreateFontString()
            b.HeaderText.SetTextColor = function(self, r, g, bl) self._color = { r, g, bl } end
            b.HeaderText._text = '|cffff8040[' .. id .. '] Title|r'
            b.HeaderText._w = TEXT_WIDTH or 0
            if COLUMN then
                b._right = COLUMN.blockRight
                local btn = CreateFrame("Button", nil, b)
                btn._left, btn._right = COLUMN.left, COLUMN.right
                b.HeaderText._left = COLUMN.textLeft
            end
            b.usedLines = {}
            for i, o in ipairs(C_QuestLog.GetQuestObjectives(id)) do
                local line = { Text = b:CreateFontString() }
                line.Text.SetTextColor = function(self, r, g, bl) self._color = { r, g, bl } end
                b.usedLines[i] = line
            end
        end
        t.Update()
    end
    return t
end

C_SuperTrack = { GetSuperTrackedQuestID = function() return SUPERTRACKED or 0 end,
    SetSuperTrackedQuestID = function(id) SUPERTRACKED = (id ~= 0) and id or nil; FIRE("SUPER_TRACKING_CHANGED") end }
function C_QuestLog.GetLogIndexForQuestID(id) for i, e in ipairs(QUESTLOG) do if e.id == id then return i end end end

C_CVar = {
    GetCVar = function(n) return CVARS[n] end,
    SetCVar = function(n, v) assert(type(v) == "string", "cvar value must be text"); CVARS[n] = v; CVAR_WRITES = CVAR_WRITES + 1 end,
    GetCVarDefault = function(n) return ({ ResampleAlwaysSharpen = "0", ResampleSharpness = "0.2", renderScale = "1", useMaxFPS = "0", maxFPS = "100" })[n] end,
}
