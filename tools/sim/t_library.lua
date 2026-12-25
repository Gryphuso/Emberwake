-- (1.5.55) The map library in Libs\ for real: the whole addon with only Questie beside it (Questie keeps its copy of
-- the library to itself, and there is no TomTom), so the markers must come from Emberwake's own copy.
dofile(SIM .. "/lib.lua")
local function section(t) print("== " .. t) end
local files = {}
for line in io.lines(ROOT .. "/Emberwake.toc") do
    line = line:gsub("\r", "")
    if line:match("%.lua$") then files[#files + 1] = (line:gsub("\\", "/")) end
end

-- what the library needs of the client: every zone a square of 1000 yards (the stand-in for Questie uses area IDs: 12 = Elwynn)
Enum = Enum or {}
Enum.UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6 }
WOW_PROJECT_ID, WOW_PROJECT_CAMELOT = 99, 99
WOW_PROJECT_CLASSIC, WOW_PROJECT_BURNING_CRUSADE_CLASSIC, WOW_PROJECT_WRATH_CLASSIC = 2, 5, 11
WOW_PROJECT_CATACLYSM_CLASSIC, WOW_PROJECT_MISTS_CLASSIC = 14, 19
function securecallfunction(fn, ...) return fn(...) end
function Mixin(t, ...) for _, m in ipairs({ ... }) do for k, v in pairs(m) do t[k] = v end end return t end
function CreateFromMixins(...) return Mixin({}, ...) end
function CreateVector2D(x, y) return { x = x, y = y, GetXY = function(s) return s.x, s.y end } end
MapCanvasDataProviderMixin = { GetMap = function(s) return s.owner end }
MapCanvasPinMixin = { UseFrameLevelType = function() end, SetScalingLimits = function() end,
    SetPosition = function(s, x, y) s.px, s.py = x, y end }

local ORIGIN = {}      -- [uiMapID] = { north, west } of the map's top left corner
local SIZE = 1000
local function origin(id) ORIGIN[id] = ORIGIN[id] or { id * 10, id * 20 } return ORIGIN[id] end

local function client()
    RESET()
    for k, v in pairs({ level = 10, race = "Human", class = "MAGE", faction = "Alliance", map = 12, x = 0.42, y = 0.66,
        profs = {}, items = {}, shift = false, combat = false }) do PLAYER[k] = v end
    LOADED = { Questie = true }
    ATLASES = { QuestNormal = true, QuestTurnin = true }
    REP_OK = true
    TomTom, LibStub = nil, nil
    HBD_PINS_WORLDMAP_SHOW_CURRENT = nil
    C_Map.GetWorldPosFromMapPos = function(id, v)
        local o, x, y = origin(id), v:GetXY()
        return 0, CreateVector2D(o[1] - y * SIZE, o[2] - x * SIZE)
    end
    function IsLoggedIn() return false end
    C_QuestLog.IsQuestFlaggedCompleted = C_QuestLog.IsQuestFlaggedCompleted or function() return false end
    C_Map.GetMapWorldSize = function() return SIZE, SIZE end
    C_Map.GetMapGroupID = function() end
    C_Map.GetMapRectOnMap = function() end
    function UnitPosition()
        local o = origin(PLAYER.map)
        return o[1] - PLAYER.y * SIZE, o[2] - PLAYER.x * SIZE, 0, 0
    end
    local oldCVar = GetCVar
    function GetCVar(n) if n == "rotateMinimap" or n == "minimapZoom" or n == "minimapInsideZoom" then return "0" end return oldCVar and oldCVar(n) end
    C_Minimap = C_Minimap or {}
    C_Minimap.GetViewRadius = function() return 200 end
    Minimap:SetSize(140, 140)
    function Minimap:GetZoom() return 0 end
    function Minimap:GetScale() return 1 end
    -- the world map's pins, as Blizzard's map canvas keeps them
    local pool = { live = {} }
    function CreateUnsecuredRegionPoolInstance() return pool end
    WorldMapFrame.pinPools = {}
    function WorldMapFrame:AddDataProvider(p) p.owner = self end
    function WorldMapFrame:AcquirePin(_, ...)
        local pin = pool.createFunc()
        pin:OnLoad()
        pool.live[pin] = true
        pin:OnAcquired(...)
        return pin
    end
    function WorldMapFrame:RemovePin(pin) pool.live[pin] = nil; pool.resetFunc(pool, pin) end
    function WorldMapFrame:EnumeratePinsByTemplate()
        local list, i = {}, 0
        for pin in pairs(pool.live) do list[#list + 1] = pin end
        return function() i = i + 1 return list[i] end
    end
    function WorldMapFrame:RemoveAllPinsByTemplate() for pin in self:EnumeratePinsByTemplate() do self:RemovePin(pin) end end
    WorldMapFrame._mapID = 12
    return pool
end

local function load(EW)
    local failed = {}
    for _, f in ipairs(files) do
        local ok, err = pcall(assert(loadfile(ROOT .. "/" .. f)), "Emberwake", EW)
        if not ok then failed[#failed + 1] = f .. ": " .. tostring(err) end
    end
    check(#failed == 0, "load errors: " .. table.concat(failed, " | "))
    FIRE("ADDON_LOADED", "Emberwake")
    FIRE("PLAYER_LOGIN")
    FIRE("PLAYER_ENTERING_WORLD", true, false)
    ADVANCE(8)
end

section("no TomTom, no other addon with the library: Emberwake's own copy")
local pool = client()
local EW = {}
load(EW)
check(EW.PinsLibInfo() == "HereBeDragons-Pins-2.0 r17", "the report names the library: " .. tostring(EW.PinsLibInfo()))
check(EW.Pins and EW.Pins ~= PINS and EW.Pins == LibStub("HereBeDragons-Pins-2.0", true), "the real library, not the stand-in")
check(EW.ready, "the quest part got ready")

section("the markers are on the world map, at the quest givers' places")
WorldMapFrame:Show()
EW.RedrawAll()
ADVANCE(2)
local n, off = 0, 0
for pin in pairs(pool.live) do
    local d = EW.Pins.worldmapPins[pin.icon]
    if d and d.uiMapID == 12 then
        n = n + 1
        local o = origin(12)
        -- the library's world position turned back into the map's own
        local x, y = (o[2] - d.x) / SIZE, (o[1] - d.y) / SIZE
        if math.abs(x - pin.px) > 0.001 or math.abs(y - pin.py) > 0.001 or x < 0 or x > 1 or y < 0 or y > 1 then off = off + 1 end
    end
end
print("markers on the Elwynn map", n)
check(n > 5, "markers on the world map: " .. n)
check(off == 0, "markers in the wrong place: " .. off)

section("and on the minimap")
local mini, shown = 0, 0
for icon in pairs(EW.Pins.minimapPinRegistry[EW.REF_MINI] or {}) do
    mini = mini + 1
    if icon:IsShown() then shown = shown + 1 end
end
print("minimap markers", mini, "in range", shown)
check(mini > 0, "markers given to the minimap")
check(shown > 0 and shown < mini, "only the ones in range are shown")
for _, e in ipairs(QuestReadyDB.errors or {}) do check(false, "error log: " .. tostring(e.where) .. " " .. tostring(e.msg)) end
for _, e in ipairs(ERRORS_THROWN) do check(false, "thrown: " .. e) end

section("another addon already brought a newer one: that one is kept")
client()
local newer = { worldmapPins = {}, minimapPins = {} }
dofile(ROOT .. "/Libs/LibStub/LibStub.lua")
LibStub.libs["HereBeDragons-Pins-2.0"], LibStub.minors["HereBeDragons-Pins-2.0"] = newer, 18
LibStub.libs["HereBeDragons-2.0"], LibStub.minors["HereBeDragons-2.0"] = {}, 36
for _, f in ipairs(files) do
    if f:match("^Libs/") then
        local ok, err = pcall(assert(loadfile(ROOT .. "/" .. f)), "Emberwake", {})
        check(ok, f .. ": " .. tostring(err))
    end
end
local lib, minor = LibStub("HereBeDragons-Pins-2.0", true)
check(lib == newer and minor == 18, "the newer library stays")
print("FAILS", FAILS)
