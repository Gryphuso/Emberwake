-- QuestReady: Core
-- Reads Questie's quest database and works out, per quest, what this character can do with it:
--   available      you can accept it right now
--   handin         a hand-in (donation, book, ...) and you carry what it asks for
--   drop           it starts from an item that drops (or is sold) here
--   locked         you need a level, reputation, profession skill or another quest first
--   handinMissing  a hand-in you don't carry the items for
--   (nothing)      this character can't or needn't do it

local ADDON, ns = ...

ns.DEFAULTS = {
    enabled           = true,
    showAvailable     = true,   -- yellow !
    showHandin        = true,   -- yellow ?
    showDrop          = true,   -- ! with a loot bag
    showLocked        = true,   -- grey ! with a lock (level, reputation, skill)
    showQuestLocked   = false,  -- also quests that need another quest done first
    showHandinMissing = true,   -- hand-ins you don't carry the items for (grey lock)
    showHidden        = false,  -- draw hidden quests faded, so they can be found and restored
    dropLevelBelow    = 3,      -- item-drop quests: hide when more than this many levels below you
    lockedLevelRange  = 3,      -- locked quests: show up to this many levels above you
    hideTrivial       = true,   -- hide grey (low-level) quests that have nothing left to offer
    showRepeatable    = true,
    showMinimap       = true,
    iconSize          = 20,
    nativeIcons       = true,   -- use the game's own quest icons when the client has them
    glowTarget        = true,   -- selected spot: blue glow + bigger icon instead of TomTom's green dot
    npcTooltip        = true,   -- quest info when you mouse over a quest giver in the world
    mapButton         = true,   -- own button on the world map (switched off once the game's Show menu carries the options)
    learn             = true,   -- correct markers from what quest givers actually offer
    typeColors        = true,   -- tint markers by quest type (class, profession, dungeon, repeatable)
    trackerMode       = false,  -- the game's quest tracker, one region at a time, sorted by level
    trackerColors     = true,   -- clearer text colours in the game's quest tracker
    trackerHeaders    = true,   -- region names between the quests when several regions are listed
    trackerMaxRegions = 4,      -- ticked regions in the tracker at most, besides the one you are in
    trackerAutoTick   = true,   -- switch a region on when a quest of it is accepted or makes progress
    trackerChain      = true,   -- (step/steps) behind a quest that is part of a chain
    trackerLowLevel   = true,   -- "low level" behind a quest too low to be worth doing
    trackerLength     = 100,    -- how far down the list goes: 100 = standard (4/5 of the way to the bottom of the screen), 120 = to the bottom edge
    hideFQP           = true,   -- turn off Forever Quest Pins' markers
    hideCompletaoPin  = true,   -- Completao's world map pin small and still (always on since 2.88/2.89)
    hideCompletaoFocus = true,  -- hide Completao's "Focused Quest" window (it keeps setting waypoints)
}

-- which marker wins when one quest giver has quests in several states
ns.RANK = { available = 5, handin = 4, drop = 3, locked = 2, handinMissing = 1 }
local TYPE_SETTING = { available = "showAvailable", handin = "showHandin", drop = "showDrop" }

ns.starters      = {}   -- "m<npcId>" / "o<objectId>" / "d<itemId>" / "L<questId>" -> starter (or false)
ns.questStarters = {}   -- questId -> { starter, ... }
ns.itemStart     = {}   -- questId -> itemId (quest starts from an item)
ns.dropOnly      = {}   -- questId -> true when the quest only starts from an item
ns.dropSources   = {}   -- itemId -> { names = {...}, sold = bool }
ns.mapIndex      = {}   -- uiMapId -> { starter, ... }
ns.allQuests     = {}   -- every quest that has a starter we can show
ns.inIndex       = {}   -- questId -> true
ns.ready         = false

---------------------------------------------------------------------------
-- Questie access
---------------------------------------------------------------------------
local QDB, QPlayer, QLib, QRep, QProf, QCorr, QZone, QActive, QCompat

function ns.ImportQuestie()
    if not (QuestieLoader and Questie) then return false end
    local ok = pcall(function()
        local L = QuestieLoader
        QDB     = L:ImportModule("QuestieDB")
        QPlayer = L:ImportModule("QuestiePlayer")
        QLib    = L:ImportModule("QuestieLib")
        QRep    = L:ImportModule("QuestieReputation")
        QProf   = L:ImportModule("QuestieProfessions")
        QCorr   = L:ImportModule("QuestieCorrections")
        QZone   = L:ImportModule("ZoneDB")
        QActive = L:ImportModule("ActiveQuests")
        QCompat = L:ImportModule("QuestieCompat")
        ns.QQuest = L:ImportModule("QuestieQuest")
        ns.QBlacklist = L:ImportModule("QuestieQuestBlacklist")
    end)
    ns.QProf, ns.QCompat = QProf, QCompat
    return ok and QDB ~= nil and QDB.QueryQuestSingle ~= nil and QPlayer ~= nil and QLib ~= nil
end

local function safe(f, ...)
    if not f then return nil end
    local ok, a, b, c = pcall(f, ...)
    if ok then return a, b, c end
end
ns.safe = safe

-- (1.5.45) Fixes over Questie's quest data, field by field, for what it has wrong on WoW Forever; only ones seen in
-- game. (1.5.50: the requirement 1.5.45 gave "Aeonas's Secret Refuge" was wrong: Sven's friend took it without
-- "Aeonas the Vindicated"; the marker had gone because he accepted the quest. Removed.)
ns.QUEST_FIX = {
    -- (1.5.46) "The Broken Hammer" (paladin, start of the Aeonas chain) starts at the Broken Warhammer in Desolace; the
    -- Torn Letter the Burning Blade there drop leads to it, but Questie only links the two, so no drop icon showed
    -- (Sven's friend's paladin, 21 Dec 2026). The letter's droppers are marked for the quest too.
    [79939] = { startedBy = { [2] = { 423703 }, [3] = { 216956 } } },
}
local function Q(id, key)
    local fix = ns.QUEST_FIX[id]
    if fix and fix[key] ~= nil then return fix[key] end
    return safe(QDB.QueryQuestSingle, id, key)
end
local function N(id, key) return safe(QDB.QueryNPCSingle, id, key) end
local function O(id, key) return safe(QDB.QueryObjectSingle, id, key) end
local function I(id, key) return safe(QDB.QueryItemSingle, id, key) end
ns.Q, ns.I, ns.N = Q, I, N

function ns.QuestName(id)
    local name
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        name = safe(C_QuestLog.GetTitleForQuestID, id)
    end
    if not name or name == "" then name = Q(id, "name") end
    return name or ("Quest " .. id)
end

function ns.QuestLevelText(id)
    local l = Q(id, "questLevel")
    if not l or l <= 0 then return "" end
    return "[" .. l .. "] "
end

function ns.ItemName(item)
    return I(item, "name") or (C_Item and C_Item.GetItemNameByID and safe(C_Item.GetItemNameByID, item)) or ("item " .. item)
end

function ns.MapName(uiMap)
    local info = uiMap and C_Map.GetMapInfo(uiMap)
    return info and info.name or "?"
end

-- The region a place belongs to. The game also gives names to parts of a region: a starting
-- valley (Northshire), a building (Lakeshire Inn), a tower (Sentinel Tower). Those are folded into
-- the region they lie in, so they don't show up as regions of their own. Capital cities stay
-- themselves, also where the game files them under a region (Darnassus under Teldrassil).
local CITIES = {
    ["Stormwind City"] = true, ["Ironforge"] = true, ["Darnassus"] = true, ["The Exodar"] = true,
    ["Orgrimmar"] = true, ["Thunder Bluff"] = true, ["Undercity"] = true, ["Silvermoon City"] = true,
}
local ZONE, MICRO, ORPHAN = 3, 5, 6
local partOf = {}            -- name of a part -> name of the region it lies in
local isRegion = {}          -- names known to be regions (or cities) themselves
local isMap = {}             -- every name the game's map tree uses
local isPlace = {}           -- dungeons, raids and battlegrounds: places of their own that are no region
local learnedAll = false

local function info(m)
    if type(m) ~= "number" or m <= 0 or not (C_Map and C_Map.GetMapInfo) then return nil end
    local ok, i = pcall(C_Map.GetMapInfo, m)
    if ok and type(i) == "table" then
        if type(i.name) == "string" then isMap[i.name] = true end
        return i
    end
end

-- The map a place's quests are filed under: up from parts to the region, never past a region
function ns.RegionMap(m)
    local here = info(m)
    for _ = 1, 8 do
        if not here then return m end
        if CITIES[here.name] then isRegion[here.name] = true return m end
        local t = here.mapType
        if t ~= ZONE and t ~= MICRO and t ~= ORPHAN then return m end    -- dungeon, continent, ...
        local up = info(here.parentMapID)
        if not up or up.mapType ~= ZONE then                             -- already the region
            if t == ZONE and here.name then isRegion[here.name] = true end
            return m
        end
        if here.name and up.name and here.name ~= up.name then partOf[here.name] = up.name end
        m, here = here.parentMapID, up
    end
    return m
end

-- Learns every part of every region once, so names that only come as text (the quest log's
-- headings, the zone text) can be folded too.
local nextTry = 0
local learnOK = false        -- the game's map tree could be read
local function learnAll()
    if learnedAll or GetTime() < nextTry then return end
    learnedAll = true
    nextTry = GetTime() + 30         -- if nothing could be learned now, try again later
    if not (C_Map and C_Map.GetMapChildrenInfo and C_Map.GetBestMapForUnit) then return end
    local m = C_Map.GetBestMapForUnit("player")
    local root
    for _ = 1, 10 do
        local i = info(m)
        if not i then break end
        root = m
        if not i.parentMapID or i.parentMapID == 0 then break end
        m = i.parentMapID
    end
    if not root then learnedAll = false return end
    local ok, all = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
    if not ok or type(all) ~= "table" then learnedAll = false return end
    for _, child in ipairs(all) do
        if type(child) == "table" and child.mapID then ns.RegionMap(child.mapID) end
    end
    if not next(partOf) then learnedAll = false end
    -- the whole map tree was read: what is a region and what isn't is known now
    learnOK = #all > 0 and next(isRegion) ~= nil
end

-- Remembers that a heading the game uses (Northshire Valley) is part of a region
function ns.LearnPart(part, region)
    learnAll()
    -- only with the full map tree known: a region of its own is never folded away, and only
    -- into something that really is a region
    -- A name the map tree itself knows is folded by the map tree, not by one quest's data.
    if not learnOK or isMap[part] or partOf[part] then return end
    -- a heading named after its region ("Excavation Site: Wetlands") goes there
    local named = type(part) == "string" and part:match("^.-:%s*(.+)$")
    if named and isRegion[named] then partOf[part] = named return end
    if not isRegion[region] then return end
    if type(part) == "string" and type(region) == "string" and part ~= region and part ~= "" and region ~= ""
        and not CITIES[part] and not partOf[region] then
        partOf[part] = region
    end
end

-- The region a quest is set in, from the quest data (nil when that is a dungeon, a category or
-- not known)
local questZoneCache = {}
function ns.QuestZoneRegion(questId)
    local hit = questZoneCache[questId]
    if hit ~= nil then return hit or nil end
    local res = false
    local area = Q(questId, "zoneOrSort")
    if type(area) == "number" and area > 0 then
        local m = safe(QZone.GetUiMapIdByAreaId, QZone, area)
        local i = info(m)
        if i and i.mapType == ZONE then res = ns.RegionNameOfMap(m) or false end
    end
    questZoneCache[questId] = res
    return res or nil
end

function ns.RegionOf(name)
    if type(name) ~= "string" or name == "" then return name end
    if not partOf[name] then learnAll() end
    if not partOf[name] then
        -- "Excavation Site: Wetlands": a place the game names after the region it lies in
        local region = name:match("^.-:%s*(.+)$")
        if learnOK and region and region ~= name and isRegion[region] and not isRegion[name] then partOf[name] = region end
    end
    local seen = 0
    while partOf[name] and seen < 8 do name, seen = partOf[name], seen + 1 end
    return name
end

function ns.RegionNameOfMap(m)
    local i = info(ns.RegionMap(m))
    return i and i.name
end

-- Is this name a region, a city or a dungeon? false = something smaller (a town hall, an inn, a cave), nil = can't
-- be told (the game's map tree couldn't be read).
function ns.IsRealRegion(name)
    if type(name) ~= "string" or name == "" then return false end
    learnAll()
    if CITIES[name] or isRegion[name] or isPlace[name] then return true end
    for _, d in ipairs(ns.Chains and ns.Chains.entryList or {}) do
        if d.name == name and (d.category == "dungeons" or d.category == "raids" or d.category == "battlegrounds") then return true end
    end
    if not learnOK then return nil end
    return false
end

-- The zone text where you stand is a building or cave the map tree doesn't know by that name (Lakeshire Town Hall):
-- the region it stands in, going by the map you are on. In a dungeon the text is the dungeon's own name.
function ns.RegionAround(name, m)
    if ns.IsRealRegion(name) ~= false then return name end
    local inside, kind = safe(IsInInstance)
    if inside and kind ~= "none" then
        isPlace[name] = true
        return name
    end
    local region = m and ns.RegionNameOfMap(m)
    if region and region ~= name and (isRegion[region] or CITIES[region]) then return region end
    return name
end

-- The level range in which the game still colours a quest green (below it: grey / trivial).
local function greenRange()
    local r = QCompat and safe(QCompat.GetQuestGreenRange)
    if not r and C_QuestLog and C_QuestLog.GetTrivialRange then r = safe(C_QuestLog.GetTrivialRange) end
    if not r and GetQuestGreenRange then r = safe(GetQuestGreenRange, "player") end
    return r or 8
end

ns.GreenRange = greenRange

---------------------------------------------------------------------------
-- Background jobs: the work is spread over frames, a few milliseconds each
---------------------------------------------------------------------------
local jobs = {}
local frameStart = 0
local clock = debugprofilestop or function() return 0 end
local BUDGET_MS = 4

function ns.OverBudget()
    return clock() - frameStart > BUDGET_MS
end

local runner = CreateFrame("Frame")
runner:Hide()
runner:SetScript("OnUpdate", function(self)
    local job = jobs[1]
    if not job then self:Hide() return end
    frameStart = clock()
    job.frames = (job.frames or 0) + 1
    local ok, err = coroutine.resume(job.co)
    job.ms = (job.ms or 0) + (clock() - frameStart)
    if not ok then
        table.remove(jobs, 1)
        ns.LogError("job:" .. (job.name or "?"), err, debugstack and debugstack(job.co) or nil)
        if job.failed then job.failed() end
    elseif coroutine.status(job.co) == "dead" then
        table.remove(jobs, 1)
        if job.done then ns.Protect("jobdone:" .. (job.name or "?"), job.done)(job) end
    end
end)

function ns.RunJob(name, fn, done, failed)
    jobs[#jobs + 1] = { name = name, co = coroutine.create(fn), done = done, failed = failed }
    runner:Show()
end

---------------------------------------------------------------------------
-- Index: who starts which quest, and where
---------------------------------------------------------------------------
local playerFaction

local function uiMapFor(areaId)
    return safe(QZone.GetUiMapIdByAreaId, QZone, areaId)
end

-- Adds a spot unless one is already within `gap` (map %): keeps a camp from turning into a cloud.
-- `most`: how many spots a map gets at most (6 unless told otherwise).
local function addSpot(byMap, uiMap, x, y, gap, most)
    if not (uiMap and x and y) or x < 0 or y < 0 then return false end
    local t = byMap[uiMap]
    if not t then t = {}; byMap[uiMap] = t end
    if #t >= (most or 6) then return true end
    for i = 1, #t do
        if math.abs(t[i][1] - x) < gap and math.abs(t[i][2] - y) < gap then return true end
    end
    t[#t + 1] = { x, y }
    return true
end

-- spawns: { [areaId] = { {x, y}, ... } }; -1 means "inside a dungeon": use its entrance
local function addSpawns(byMap, spawns, gap, most)
    local any = false
    for areaId, list in pairs(spawns or {}) do
        if type(list) == "table" then
            for _, c in ipairs(list) do
                if type(c) == "table" then
                    if c[1] == -1 or c[2] == -1 then
                        for _, v in ipairs(safe(QZone.GetDungeonLocation, QZone, areaId) or {}) do
                            if addSpot(byMap, uiMapFor(v[1]), v[2], v[3], gap, most) then any = true end
                        end
                    elseif addSpot(byMap, uiMapFor(areaId), c[1], c[2], gap, most) then
                        any = true
                    end
                end
            end
        end
    end
    return any
end

-- A patrolling NPC without a fixed spot: the first point of each of its routes
local function addWaypoints(byMap, waypoints, gap, most)
    local any = false
    for areaId, paths in pairs(waypoints or {}) do
        local first = type(paths) == "table" and paths[1]
        local p = type(first) == "table" and first[1]
        if type(p) == "table" and p[1] and p[2] then
            if addSpot(byMap, uiMapFor(areaId), p[1], p[2], gap, most) then any = true end
        end
    end
    return any
end

-- The region a "category" quest plays in. The game files some quests under a category instead
-- of a region (Cooking, Mage, Camping, ...); this gives the region where such a quest is handed
-- in (or, failing that, started), so it can also be listed with the other quests of that region.
-- nil for a quest the game already files under a region, and when the place isn't known.
local placeCache = {}
function ns.QuestRegion(questId)
    local hit = placeCache[questId]
    if hit ~= nil then return hit or nil end
    local res = false
    local sort = Q(questId, "zoneOrSort")
    if type(sort) == "number" and sort < 0 then
        local function regionOf(field)
            local who = Q(questId, field)
            if type(who) ~= "table" then return end
            local byMap = {}
            for _, npcId in ipairs(who[1] or {}) do
                if not addSpawns(byMap, N(npcId, "spawns"), 2.5) then addWaypoints(byMap, N(npcId, "waypoints"), 2.5) end
            end
            for _, objId in ipairs(who[2] or {}) do addSpawns(byMap, O(objId, "spawns"), 2.5) end
            local best, most
            for m, spots in pairs(byMap) do
                if not most or #spots > most or (#spots == most and m < best) then best, most = m, #spots end
            end
            if best then
                local name = ns.RegionNameOfMap(best) or ns.MapName(best)
                if name and name ~= "?" and name ~= "" then return name end
            end
        end
        res = regionOf("finishedBy") or regionOf("startedBy") or false
    end
    placeCache[questId] = res
    return res or nil
end

local function register(s)
    ns.starters[s.key] = s
    for uiMap in pairs(s.spawns) do
        local l = ns.mapIndex[uiMap]
        if not l then l = {}; ns.mapIndex[uiMap] = l end
        l[#l + 1] = s
    end
    return s
end

local function getStarter(kind, id)
    local key = kind .. id
    local s = ns.starters[key]
    if s ~= nil then return s end

    local name, spawns
    local byMap = {}
    if kind == "m" then
        name, spawns = N(id, "name"), N(id, "spawns")
        local friendly = N(id, "friendlyToFaction")
        if (friendly == "H" and playerFaction == "Alliance") or (friendly == "A" and playerFaction == "Horde") then
            ns.starters[key] = false
            return false
        end
        addSpawns(byMap, spawns, 2.5)
        if not next(byMap) then addWaypoints(byMap, N(id, "waypoints"), 2.5) end
    else
        name, spawns = O(id, "name"), O(id, "spawns")
        addSpawns(byMap, spawns, 2.5)
    end
    return register({ key = key, kind = kind, id = id, name = name or "?", spawns = byMap, quests = {} })
end

-- Quests that start from a dropped (or sold) item: one "drop starter" per item, on the spawns of
-- whatever drops or sells it. Every spot is kept (only ones that would sit on top of each other are
-- not): the map shows one icon on the most central spot and small dots on the others (Pins.lua).
local DROP_GAP = 1.2
local function getDropStarter(itemId)
    local key = "d" .. itemId
    local s = ns.starters[key]
    if s ~= nil then return s end
    local byMap, names, seen = {}, {}, {}
    local function addFrom(spawns, waypoints, name)
        local any = addSpawns(byMap, spawns, DROP_GAP, math.huge)
        if not any and waypoints then any = addWaypoints(byMap, waypoints, DROP_GAP, math.huge) end
        if any and name and not seen[name] then seen[name] = true; names[#names + 1] = name end
    end
    local drops = I(itemId, "npcDrops") or {}
    if #drops > 40 then
        ns.starters[key] = false   -- a world drop: no useful place to mark
        return false
    end
    for _, npc in ipairs(drops) do addFrom(N(npc, "spawns"), N(npc, "waypoints"), N(npc, "name")) end
    for _, obj in ipairs(I(itemId, "objectDrops") or {}) do addFrom(O(obj, "spawns"), nil, O(obj, "name")) end
    local sold = false
    if #names == 0 then
        for _, v in ipairs(I(itemId, "vendors") or {}) do
            addFrom(N(v, "spawns"), N(v, "waypoints"), N(v, "name"))
            sold = true
        end
    end
    if not next(byMap) then ns.starters[key] = false return false end
    ns.dropSources[itemId] = { names = names, sold = sold }
    return register({ key = key, kind = "drop", id = itemId, name = I(itemId, "name") or ("item " .. itemId),
                      spawns = byMap, quests = {} })
end

local function link(s, questId)
    for _, q in ipairs(s.quests) do if q == questId then return end end
    s.quests[#s.quests + 1] = questId
    local l = ns.questStarters[questId]
    if not l then l = {}; ns.questStarters[questId] = l end
    l[#l + 1] = s
    if not ns.inIndex[questId] then
        ns.inIndex[questId] = true
        ns.allQuests[#ns.allQuests + 1] = questId
    end
end

-- A quest giver the database doesn't know, seen offering the quest (Learn.lua). rec = { key, m, x, y, name }
function ns.AddLearnedStart(questId, rec)
    if type(rec) ~= "table" or not (rec.m and rec.x and rec.y) then return end
    local key = rec.key or ("L" .. questId)
    local s = ns.starters[key]
    if not s then
        s = register({ key = key, kind = "learned", id = questId, name = rec.name or "?",
                       spawns = { [rec.m] = { { rec.x, rec.y } } }, quests = {} })
    elseif not s.spawns[rec.m] then
        s.spawns[rec.m] = { { rec.x, rec.y } }
        local l = ns.mapIndex[rec.m]
        if not l then l = {}; ns.mapIndex[rec.m] = l end
        l[#l + 1] = s
    end
    link(s, questId)
end

-- A quest giver found standing somewhere the database doesn't list (the same NPC can stand in
-- several places, and the data doesn't always have them all): that spot is added and kept.
function ns.AddLearnedSpot(key, m, x, y, save)
    local s = key and ns.starters[key]
    if not (s and m and x and y) then return false end
    local spots = s.spawns[m]
    for _, p in ipairs(spots or {}) do
        if math.abs(p[1] - x) < 3 and math.abs(p[2] - y) < 3 then return false end   -- already marked there
    end
    if not spots then
        spots = {}
        s.spawns[m] = spots
        local l = ns.mapIndex[m]
        if not l then l = {}; ns.mapIndex[m] = l end
        l[#l + 1] = s
    end
    spots[#spots + 1] = { x, y }
    if save then
        ns.db.learnedSpots = type(ns.db.learnedSpots) == "table" and ns.db.learnedSpots or {}
        local list = ns.db.learnedSpots[key] or {}
        list[#list + 1] = { m = m, x = x, y = y }
        ns.db.learnedSpots[key] = list
    end
    return true
end

-- Where a quest stands in its chain, from Questie's data: step = how many quests lead up to it
-- (along the longest way) + 1, total = step + how many can still follow it (longest way).
-- Quests for the other faction or race don't count. nil for a quest that isn't part of a chain.
local chainBack, chainOn = {}, {}

-- Quests whose race / class in the data is wrong on WoW Forever: everyone can take them.
-- Only quests confirmed in game. Silvia's Sword is listed as a Horde shaman quest, but an Alliance
-- mage picks it up (Sven, 18 Nov 2026). Grant's Shield (79362) has the same data but is unconfirmed.
ns.ANY_RACE = { [79363] = true }
local function classFits(id)
    if ns.ANY_RACE[id] then return true end
    return safe(QPlayer.HasRequiredClass, Q(id, "requiredClasses")) ~= false
end
local function raceFits(id)
    if ns.ANY_RACE[id] then return true end
    return safe(QPlayer.HasRequiredRace, Q(id, "requiredRaces")) ~= false
end
ns.RaceFits = raceFits

local function fitsMe(id)
    return raceFits(id)
        and classFits(id)
end
local function longest(id, edges, memo, depth, seen)
    local hit = memo[id]
    if hit then return hit end
    if depth > 40 or seen[id] then return 0 end
    seen[id] = true
    local best = 0
    for _, other in ipairs(edges[id] or {}) do
        if fitsMe(other) then
            local n = 1 + longest(other, edges, memo, depth + 1, seen)
            if n > best then best = n end
        end
    end
    seen[id] = nil
    memo[id] = best
    return best
end
function ns.ChainStage(id)
    -- not while the index is still being built: the chains are incomplete then, and a quest looked
    -- at too early would be remembered as "no chain" for the whole session
    if not (ns.ready and ns.unlocks and ns.needsFirst) then return nil end
    local before = longest(id, ns.needsFirst, chainBack, 0, {})
    local after = longest(id, ns.unlocks, chainOn, 0, {})
    if before + after == 0 then return nil end
    return before + 1, before + 1 + after
end

function ns.BuildIndex(done)
    playerFaction = UnitFactionGroup("player")
    ns.RunJob("index", function()
        local n = 0
        for k in pairs(chainBack) do chainBack[k] = nil end
        for k in pairs(chainOn) do chainOn[k] = nil end
        ns.unlocks = {}     -- questId -> the quests that need it done first
        ns.needsFirst = {}  -- questId -> the quests it needs done first
        local function needs(later, earlier)
            if type(earlier) ~= "number" or earlier <= 0 or earlier == later then return end
            local list = ns.unlocks[earlier]
            if not list then list = {}; ns.unlocks[earlier] = list end
            list[#list + 1] = later
            local back = ns.needsFirst[later]
            if not back then back = {}; ns.needsFirst[later] = back end
            back[#back + 1] = earlier
        end
        for questId in pairs(QDB.QuestPointers or {}) do
            for _, field in ipairs({ "preQuestSingle", "preQuestGroup" }) do
                local pre = Q(questId, field)
                if type(pre) == "table" then for _, p in pairs(pre) do needs(questId, p) end end
            end
            local follow = Q(questId, "nextQuestInChain")
            if type(follow) == "number" and follow > 0 then needs(follow, questId) end
            local sb = Q(questId, "startedBy")
            if type(sb) == "table" then
                local found = false
                for _, npcId in ipairs(sb[1] or {}) do
                    local s = getStarter("m", npcId)
                    if s and next(s.spawns) then link(s, questId); found = true end
                end
                for _, objId in ipairs(sb[2] or {}) do
                    local s = getStarter("o", objId)
                    if s and next(s.spawns) then link(s, questId); found = true end
                end
                if type(sb[3]) == "table" and sb[3][1] then
                    ns.itemStart[questId] = sb[3][1]
                    -- the item's drop spots are marked too, also when a quest giver starts it as
                    -- well (Forever's data lists such givers, sometimes in another zone entirely)
                    for _, itemId in ipairs(sb[3]) do
                        local s = getDropStarter(itemId)
                        if s then
                            link(s, questId)
                            if not found then ns.dropOnly[questId] = true end
                        end
                    end
                end
            end
            n = n + 1
            if n % 25 == 0 and ns.OverBudget() then coroutine.yield() end
        end
        for questId, rec in pairs(ns.db.learnedStarts or {}) do
            if not ns.questStarters[questId] then ns.AddLearnedStart(questId, rec) end
        end
        for key, list in pairs(ns.db.learnedSpots or {}) do
            for _, p in ipairs(list) do ns.AddLearnedSpot(key, p.m, p.x, p.y, false) end
        end
    end, done)
end

---------------------------------------------------------------------------
-- Hand-in quests
---------------------------------------------------------------------------
-- Library books, cloth donations, commendations...: start and end at the same NPC, only ask for
-- items and have no objective text in the base data. The NPC only offers them while you carry
-- the items.
local handinCache = {}
local function handinInfo(id)
    local hit = handinCache[id]
    if hit ~= nil then return hit or nil end
    local res = false
    local sb, fb = Q(id, "startedBy"), Q(id, "finishedBy")
    -- Questie's corrections add text to some of them later, so read the data from before those.
    local rawGet = LibQuestieDB and LibQuestieDB.Quest and LibQuestieDB.Quest.GetRaw
    local hasText
    if rawGet then
        local rawText = safe(rawGet, id, "objectivesText")
        hasText = type(rawText) == "table" and next(rawText) ~= nil
    else
        local text = Q(id, "objectivesText")
        hasText = type(text) == "table" and next(text) ~= nil
    end
    if type(sb) == "table" and type(fb) == "table" and sb[1] and fb[1] and not hasText then
        local same = false
        for _, a in ipairs(sb[1]) do
            for _, b in ipairs(fb[1]) do if a == b then same = true end end
        end
        if same then
            local obj = Q(id, "objectives")
            local items, other = {}, false
            if type(obj) == "table" then
                for _, it in ipairs(obj[3] or {}) do
                    if type(it) == "table" and it[1] then items[#items + 1] = it[1] end
                end
                for _, k in ipairs({ 1, 2, 4, 5, 6 }) do
                    if type(obj[k]) == "table" and next(obj[k]) then other = true end
                end
            end
            if not other then res = { items = items, npcs = sb[1] } end
        end
    end
    handinCache[id] = res
    return res or nil
end
ns.HandinInfo = handinInfo

-- How many of an item a hand-in wants: learned from the quest giver's own window (Learn.lua),
-- else the well-known cloth donations, else 1.
function ns.Amount(questId, item)
    local learned = ns.db and ns.db.amounts and ns.db.amounts[questId]
    if learned and learned[item] then return learned[item], true end
    local name = Q(questId, "name")
    if type(name) == "string" then
        if name:find("^A Donation of ") then return 60, false end
        if name == "Additional Runecloth" then return 20, false end
    end
    return 1, false
end

local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount
function ns.ItemCount(item)
    return safe(GetCount, item) or 0
end

local function carried(c, item)
    local n = c.carry[item]
    if n == nil then
        n = ns.ItemCount(item)
        c.carry[item] = n
    end
    return n
end

-- Items of the other hand-ins of the same quest giver (for hand-ins without item data, such as
-- "Friend of the Library", which takes any book).
local function siblingItems(id, h)
    local out, seen = {}, {}
    for _, npc in ipairs(h.npcs) do
        local s = ns.starters["m" .. npc]
        for _, qid in ipairs(s and s.quests or {}) do
            local o = qid ~= id and handinInfo(qid)
            for _, item in ipairs(o and o.items or {}) do
                if not seen[item] then seen[item] = true; out[#out + 1] = item end
            end
        end
    end
    return out
end

-- What a hand-in asks for. Returns items, anyOf.
function ns.HandinItems(id)
    local h = handinInfo(id)
    if not h then return {}, false end
    if #h.items > 0 then return h.items, false end
    return siblingItems(id, h), true
end

-- true: you carry enough; false: you don't; nil: nothing known to bring (an ordinary quest)
local function handinReady(c, id, h)
    if #h.items > 0 then
        for _, item in ipairs(h.items) do
            if carried(c, item) < ns.Amount(id, item) then return false end
        end
        return true
    end
    local items = siblingItems(id, h)
    if #items == 0 then return nil end
    for _, item in ipairs(items) do
        if carried(c, item) > 0 then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Is this quest doable?
---------------------------------------------------------------------------
local NONE = false

function ns.EventOnlyQuests()
    local out = {}
    local bl = ns.QBlacklist
    if not bl then return out end
    local profile = Questie.db and Questie.db.profile or {}
    if not profile.showAQWarEffortQuests then
        for id in pairs(bl.AQWarEffortQuests or {}) do out[id] = true end
    end
    local invasionOn = false
    local phases = QuestieLoader and safe(QuestieLoader.ImportModule, QuestieLoader, "ContentPhases")
    local exp = QuestieLoader and safe(QuestieLoader.ImportModule, QuestieLoader, "Expansions")
    if phases and phases.IsInvasionActive and exp then invasionOn = phases.IsInvasionActive[exp.Current] end
    if not invasionOn then
        for id in pairs(bl.InvasionQuests or {}) do out[id] = true end
    end
    return out
end

function ns.NewContext()
    local qchar = Questie.db and Questie.db.char or {}
    local db, ch = ns.db, ns.char or {}
    return {
        level      = UnitLevel("player"),
        complete   = qchar.complete or {},
        hidden     = qchar.hidden or {},            -- hidden in Questie
        userHidden = ch.hidden or {},               -- hidden in QuestReady (Shift-click)
        notOffered = ch.notOffered or {},           -- the quest giver didn't offer it (Learn.lua)
        offered    = ch.offered or {},              -- the quest giver did offer it
        active     = safe(QActive.GetAll) or {},
        corrHidden = (QCorr and QCorr.hiddenQuests) or {},
        greenRange = greenRange(),
        eventOnly  = ns.EventOnlyQuests(),
        showLocked = db.showLocked,
        showQuestLocked = db.showQuestLocked,
        showHandinMissing = db.showHandinMissing,
        showHidden = db.showHidden,
        -- (with "Low-level too" ticked, hideTrivial off, item-drop quests show at any level too)
        dropBelow  = (db.hideTrivial == false) and 1000 or (db.dropLevelBelow or 3),
        range      = db.lockedLevelRange or 3,
        hideTrivial = db.hideTrivial,
        showRepeatable = db.showRepeatable,
        carry      = {},   -- itemId -> count, for the items this pass looked at
        carryingStart = {}, -- questId -> itemId: you carry the item that starts it
        keptGrey   = {},   -- questId -> why a low-level quest is still shown
        cache      = {},   -- quests as shown on the map
        pcache     = {},   -- quests looked at as a requirement of another one
    }
end

-- Quests that are worth doing even when they are grey (low-level) for you: their reward isn't
-- mostly XP. Quest sort = zoneOrSort < 0 in Questie's data.
local CLASS_SORTS = { [-61] = true, [-81] = true, [-82] = true, [-141] = true, [-161] = true,
                      [-162] = true, [-261] = true, [-262] = true, [-263] = true }
local PROFESSION_SORTS = { [-24] = true, [-101] = true, [-121] = true, [-181] = true, [-182] = true,
                           [-201] = true, [-264] = true, [-304] = true, [-324] = true,
                           [-666] = true } -- -666: Forever's profession intros ("Camping 101: ...")
local SPECIAL_SORTS = { [-284] = true }    -- special quests (pets and such)

function ns.WhyRelevantWhenGrey(id, skill)
    if skill then return "profession" end
    local sort = Q(id, "zoneOrSort")
    if PROFESSION_SORTS[sort] then return "profession" end
    local classes = not ns.ANY_RACE[id] and Q(id, "requiredClasses")
    if CLASS_SORTS[sort] or (classes and classes ~= 0) then return "class" end
    if SPECIAL_SORTS[sort] then return "special" end
    if safe(QDB.IsActiveEventQuest, id) then return "event" end
    if Q(id, "requiredMinRep") then return "reputation" end
    if safe(QDB.IsRepeatable, id) then return "repeatable" end
    if handinInfo(id) then return "hand-in" end
end

-- The kind of quest, for the marker's colour and the tooltip. nil for an ordinary quest.
local typeCache = {}
function ns.QuestType(id)
    local hit = typeCache[id]
    if hit ~= nil then return hit or nil end
    local res = false
    local sort, classes = Q(id, "zoneOrSort"), not ns.ANY_RACE[id] and Q(id, "requiredClasses")
    if CLASS_SORTS[sort] or (classes and classes ~= 0) then res = "class"
    elseif type(Q(id, "requiredSkill")) == "table" or PROFESSION_SORTS[sort] then res = "profession"
    elseif safe(QDB.IsDungeonQuest, id) or safe(QDB.IsRaidQuest, id) then res = "dungeon"
    elseif safe(QDB.IsRepeatable, id) then res = "repeatable" end
    typeCache[id] = res
    return res or nil
end

local function isTrivial(c, qLevel)
    return qLevel > 0 and qLevel < c.level - c.greenRange
end
ns.IsTrivial = isTrivial

local evaluate

-- Does this quest open the way to something still worth doing? True when a quest that needs it
-- (directly, or further down the chain) is one you can get and is not low-level for you, or is
-- one of the kinds that matter at any level. Such a quest is not "just low-level".
local function leadsOn(c, id, depth)
    depth = depth or 0
    c.leads = c.leads or {}
    local hit = c.leads[id]
    if hit ~= nil then return hit end
    c.leads[id] = false           -- guards against loops in the data
    local found = false
    if depth <= 8 then
        for _, later in ipairs(ns.unlocks and ns.unlocks[id] or {}) do
            if not c.complete[later] and not c.active[later] then
                local r = evaluate(c, later, true, 0)
                if r and r.state ~= "done" then
                    local level = r.qLevel or 0
                    if level <= 0 or level >= c.level - c.greenRange
                        or ns.WhyRelevantWhenGrey(later) or (ns.HandyReward and ns.HandyReward(later))
                        or leadsOn(c, later, depth + 1) then
                        found = true
                        break
                    end
                end
            end
        end
    end
    c.leads[id] = found
    return found
end
function ns.LeadsOn(id)
    local c = ns.ctx or (ns.ready and ns.NewContext())
    if not c then return false end
    local ok, res = pcall(leadsOn, c, id)
    return ok and res or false
end

local function obtainable(c, p, depth)
    return evaluate(c, p, true, depth + 1) ~= nil
end

-- Result: { state, reasons?, qLevel, reqLevel } or nil. `prereq`: looked at as a requirement of
-- another quest (then "done" and "active" are results too, and display filters don't apply).
local function raw(c, id, prereq, depth)
    local complete, active = c.complete, c.active
    if complete[id] then return prereq and { state = "done" } or nil end
    if active[id] then return prereq and { state = "active" } or nil end
    if c.corrHidden[id] then return nil end
    if not prereq and c.hidden[id] then return nil end
    if not prereq and c.eventOnly[id] then return nil end

    if not raceFits(id) then return nil end
    if not classFits(id) then return nil end
    if not prereq and not c.showRepeatable and safe(QDB.IsRepeatable, id) then return nil end

    local function doneOrActive(q) return complete[q] or active[q] end
    local ex = Q(id, "exclusiveTo")
    if type(ex) == "table" then for _, v in pairs(ex) do if doneOrActive(v) then return nil end end end
    local nxt = Q(id, "nextQuestInChain")
    if nxt and nxt ~= 0 and doneOrActive(nxt) then return nil end
    local bc = Q(id, "breadcrumbForQuestId")
    if bc and bc ~= 0 and doneOrActive(bc) then return nil end
    local auc = Q(id, "availableUntilCompleted")
    if auc and auc ~= 0 and complete[auc] then return nil end
    local parent = Q(id, "parentQuest")
    if parent and parent ~= 0 and not active[parent] then return nil end
    local maxLevel = Q(id, "requiredMaxLevel")
    if maxLevel and maxLevel ~= 0 and c.level > maxLevel then return nil end
    local maxRep = Q(id, "requiredMaxRep")
    if maxRep then
        local _, _, below = safe(QRep.HasFactionAndReputationLevel, QRep, nil, maxRep)
        if below == false then return nil end
    end

    local reasons = {}

    local skill = Q(id, "requiredSkill")
    if type(skill) == "table" then
        local has, enough = safe(QProf.HasProfessionAndSkillLevel, QProf, skill)
        if not has then return nil end            -- you don't have that profession at all
        if not enough then reasons[#reasons + 1] = { kind = "skill", skill = skill[1], value = skill[2] } end
    else
        skill = nil
    end

    local qLevel, reqLevel = safe(QLib.GetEffectiveQuestLevel, id, c.level)
    qLevel = qLevel or 0
    reqLevel = (reqLevel and reqLevel > 0) and reqLevel or qLevel

    if not prereq then
        -- grey (low-level) quests are hidden, except the kinds that matter at any level and those
        -- with a reward that is still useful to you (a bag or an upgrade)
        if c.hideTrivial and isTrivial(c, qLevel) then
            local kept = ns.WhyRelevantWhenGrey(id, skill)
            if not kept and ns.HandyReward then kept = ns.HandyReward(id) end
            if not kept and leadsOn(c, id) then kept = "chain" end
            if not kept then return nil end
            c.keptGrey[id] = kept
        end
        -- item-drop quests: only while they still give decent XP for your level
        if ns.dropOnly[id] and qLevel > 0 and qLevel < c.level - c.dropBelow then
            local why = ns.WhyRelevantWhenGrey(id, skill)
            if why ~= "class" and why ~= "profession" then return nil end
        end
    end
    if reqLevel > c.level then reasons[#reasons + 1] = { kind = "level", level = reqLevel } end

    -- requirement quests
    local single = Q(id, "preQuestSingle")
    if type(single) == "table" and next(single) then
        local fulfilled = false
        for _, p in ipairs(single) do if complete[p] then fulfilled = true break end end
        if not fulfilled then
            local options = {}
            for _, p in ipairs(single) do if obtainable(c, p, depth) then options[#options + 1] = p end end
            if #options == 0 then return nil end
            reasons[#reasons + 1] = { kind = "anyOf", quests = options }
        end
    else
        local group = Q(id, "preQuestGroup")
        if type(group) == "table" and next(group) then
            local missing = {}
            for _, p in ipairs(group) do
                if p < 0 then
                    if not complete[-p] then missing[#missing + 1] = -p end
                elseif not complete[p] then
                    local alt = false
                    local pex = Q(p, "exclusiveTo")
                    if type(pex) == "table" then
                        for _, e in ipairs(pex) do if complete[e] then alt = true break end end
                    end
                    if not alt then missing[#missing + 1] = p end
                end
            end
            if #missing > 0 then
                for _, p in ipairs(missing) do if not obtainable(c, p, depth) then return nil end end
                reasons[#reasons + 1] = { kind = "allOf", quests = missing }
            end
        end
    end
    local asw = Q(id, "availableStartingWith")
    if asw and asw ~= 0 and not doneOrActive(asw) then
        if not obtainable(c, asw, depth) then return nil end
        reasons[#reasons + 1] = { kind = "startWith", quests = { asw } }
    end

    local minRep = Q(id, "requiredMinRep")
    if type(minRep) == "table" then
        local above = safe(QRep.HasFactionAndReputationLevel, QRep, minRep, nil)
        if above == false then reasons[#reasons + 1] = { kind = "rep", faction = minRep[1], value = minRep[2] } end
    end

    if #reasons == 0 then
        -- Questie's own check catches the rest (events, dailies, spells, ...)
        local ok, doable = pcall(QDB.IsDoable, id)
        if ns.ANY_RACE[id] then doable = true end   -- Questie would turn it down for its race
        if ok and doable == false and not (prereq and c.hidden[id]) then return nil end
        if not prereq and ns.dropOnly[id] then
            local item = ns.itemStart[id]
            if item and carried(c, item) > 0 then
                c.carryingStart[id] = item   -- no marker: it's in your bags (chat reminder instead)
                return nil
            end
            return { state = "drop", item = item, qLevel = qLevel, reqLevel = reqLevel }
        end
        if not prereq then
            local h = handinInfo(id)
            local ready = h and handinReady(c, id, h)
            if ready == true then
                return { state = "handin", qLevel = qLevel, reqLevel = reqLevel }
            elseif ready == false then
                if not c.showHandinMissing then return nil end
                return { state = "handinMissing", qLevel = qLevel, reqLevel = reqLevel }
            end
        end
        return { state = "available", qLevel = qLevel, reqLevel = reqLevel }
    end

    if not prereq then
        if not c.showLocked then return nil end
        if reqLevel > c.level + c.range then return nil end
        if not c.showQuestLocked then
            for _, reason in ipairs(reasons) do
                if reason.quests then return nil end   -- unlocked by another quest: not shown
            end
        end
    end
    return { state = "locked", reasons = reasons, qLevel = qLevel, reqLevel = reqLevel }
end

evaluate = function(c, id, prereq, depth)
    depth = depth or 0
    local cache = prereq and c.pcache or c.cache
    local hit = cache[id]
    if hit ~= nil then return hit or nil end
    if depth > 12 then return { state = "locked", reasons = {} } end

    local flag
    if not prereq then
        if c.userHidden[id] then flag = "user" elseif c.notOffered[id] then flag = "npc" end
        if flag and not c.showHidden then cache[id] = NONE return nil end
    end

    cache[id] = NONE -- guards against loops in the data
    local r
    if not prereq and c.offered[id] and not c.complete[id] and not c.active[id] and not ns.dropOnly[id] then
        -- the quest giver was seen offering it: that beats what the database thinks
        local qLevel, reqLevel = safe(QLib.GetEffectiveQuestLevel, id, c.level)
        r = { state = "available", learned = true, qLevel = qLevel or 0, reqLevel = reqLevel or 0 }
    else
        r = raw(c, id, prereq, depth)
    end
    if r and flag then r.hidden = flag end
    cache[id] = r or NONE
    return r
end
ns.Evaluate = evaluate

-- Is this result's marker type switched on (the map button's filters)?
function ns.TypeShown(r)
    local key = TYPE_SETTING[r.state]
    return key == nil or ns.db[key] ~= false
end

-- Plain-language reason a quest has no marker (for /qready why)
function ns.WhyHidden(id)
    local c = ns.NewContext()
    c.showHidden = false
    if not ns.db.enabled then return "Emberwake's markers are switched off" end
    if c.complete[id] then return "you already completed it" end
    if c.active[id] then return "it is in your quest log" end
    if c.userHidden[id] then return "you hid it (Shift-click). Restore it from the map button > Hidden quests" end
    if c.notOffered[id] then return "its quest giver didn't offer it when you last talked. Restore it from the map button > Hidden quests" end
    if not ns.questStarters[id] then
        return ns.itemStart[id] and "it starts from an item and Questie doesn't know where it drops"
            or "Questie has no map location for whoever starts it"
    end
    local shown = evaluate(c, id, false)
    if shown then
        if not ns.TypeShown(shown) then return "that marker type is switched off (map button)" end
        return nil
    end
    local skill = Q(id, "requiredSkill")
    local qLevel = safe(QLib.GetEffectiveQuestLevel, id, c.level) or 0
    local startItem = ns.dropOnly[id] and ns.itemStart[id]
    if startItem and ns.ItemCount(startItem) > 0 then
        return "you already carry the item that starts it: right-click it in your bags"
    end
    if ns.dropOnly[id] then
        local why = ns.WhyRelevantWhenGrey(id, skill)
        if qLevel > 0 and qLevel < c.level - c.dropBelow and why ~= "class" and why ~= "profession" then
            return ("it starts from a dropped item and is more than %d levels below you (too little XP)"):format(c.dropBelow)
        end
    end
    if c.corrHidden[id] then return "Questie marks it as unavailable on this server" end
    if c.hidden[id] then return "you hid it in Questie" end
    if c.eventOnly[id] then return "it belongs to the AQ war effort or Scourge invasion, which isn't running" end
    if not raceFits(id) then return "it is for another race" end
    if not classFits(id) then return "it is for another class" end
    if type(skill) == "table" then
        local has = safe(QProf.HasProfessionAndSkillLevel, QProf, skill)
        if not has then return "it needs a profession you don't have" end
    end
    if c.hideTrivial and isTrivial(c, qLevel) and not ns.WhyRelevantWhenGrey(id, skill)
        and not (ns.HandyReward and ns.HandyReward(id)) and not leadsOn(c, id) then
        return "it is low-level (grey), 'Hide low-level quests' is on, its rewards aren't a bag or an upgrade for you and it doesn't unlock anything worth doing"
    end
    local r = evaluate(c, id, true)
    if not r then return "it can no longer be done (an alternative or follow-up quest is done, or a requirement can't be met)" end
    if r.state == "locked" then
        for _, reason in ipairs(r.reasons) do
            if reason.quests and not c.showQuestLocked then return "it needs another quest done first" end
        end
        if not c.showLocked then return "it is locked and locked markers are off" end
        return "it is locked and more than " .. c.range .. " levels above you"
    end
    if handinInfo(id) then return "it is a hand-in and you don't carry the items ('Show hand-ins you lack the items for' is off)" end
    return "Questie says it isn't offered right now (event, daily, or a requirement it knows about)"
end

-- The first thing to do on the way to a locked quest: a quest you can accept now, or one in your log.
function ns.NextStep(c, r, depth)
    depth = depth or 0
    if not r or r.state ~= "locked" or depth > 12 then return nil end
    for _, reason in ipairs(r.reasons) do
        for _, p in ipairs(reason.quests or {}) do
            local pr = evaluate(c, p, true)
            if pr then
                if pr.state == "available" or pr.state == "active" then return p, pr.state end
                local q, st = ns.NextStep(c, pr, depth + 1)
                if q then return q, st end
            end
        end
    end
end

-- Where a quest starts: starter, uiMap, x, y: the spot nearest to you.
function ns.QuestLocation(qid)
    local list = ns.questStarters[qid]
    if not list then return nil end
    local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
    local px, py, pm
    if HBD and HBD.GetPlayerZonePosition then px, py, pm = safe(HBD.GetPlayerZonePosition, HBD) end
    local best, bestD
    for _, s in ipairs(list) do
        for m, spots in pairs(s.spawns) do
            for _, p in ipairs(spots) do
                local d
                if px and pm and HBD.GetZoneDistance then
                    d = safe(HBD.GetZoneDistance, HBD, pm, px, py, m, p[1] / 100, p[2] / 100)
                end
                d = d or (m == pm and 1e8 or 1e9)   -- unknown distance: this zone before others
                if not bestD or d < bestD then best, bestD = { s, m, p[1], p[2] }, d end
            end
        end
    end
    if best then return best[1], best[2], best[3], best[4] end
    return list[1]
end

---------------------------------------------------------------------------
-- Refresh: classify every quest, then redraw
---------------------------------------------------------------------------
local function copyOf(c, r, key, changes)
    c.atStarter = c.atStarter or {}
    local d = c.atStarter[key]
    if not d then
        d = {}
        for k, v in pairs(r) do d[k] = v end
        for k, v in pairs(changes) do d[k] = v end
        c.atStarter[key] = d
    end
    return d
end

-- How a quest looks at one of its starters (a quest can start at several quest givers, objects
-- and items, each with its own markers).
-- * At a quest giver or object: as evaluated (a "not offered" note hides it at all of them).
-- * At the drop spots of an item that starts it, a quest a quest giver also offers shows as an
--   item quest (a lock while it isn't available yet): not while you carry the item, and not
--   when it is too far below you for an item quest.
function ns.ResultAt(s, qid, c)
    local r = c.cache[qid]
    if not r then return r end
    if s.kind ~= "drop" then return r end
    if ns.dropOnly[qid] then return r end
    if r.state ~= "available" and r.state ~= "locked" then return nil end
    local item = s.id
    if carried(c, item) > 0 then
        if r.state == "available" then c.carryingStart[qid] = item end   -- chat reminder instead
        return nil
    end
    local qLevel = r.qLevel or 0
    if qLevel > 0 and qLevel < c.level - c.dropBelow then
        local why = ns.WhyRelevantWhenGrey(qid, Q(qid, "requiredSkill"))
        if why ~= "class" and why ~= "profession" then return nil end
    end
    if r.state == "locked" then return r end
    return copyOf(c, r, qid .. ":" .. s.key, { state = "drop", item = item })
end

local function aggregate(c)
    for _, s in pairs(ns.starters) do
        if s then
            local best, bestRank, hiddenBest, hiddenRank = nil, 0, nil, 0
            for _, qid in ipairs(s.quests) do
                local r = ns.ResultAt(s, qid, c)
                if r and ns.TypeShown(r) then
                    local rank = ns.RANK[r.state] or 0
                    if r.hidden then
                        if rank > hiddenRank then hiddenBest, hiddenRank = r.state, rank end
                    elseif rank > bestRank then
                        best, bestRank = r.state, rank
                    end
                end
            end
            s.state = best or hiddenBest
            s.faded = (best == nil and hiddenBest ~= nil) or nil
            -- one quest type among the quests that give the marker its state: the marker's colour
            local qtype, mixed
            if s.state then
                for _, qid in ipairs(s.quests) do
                    local r = ns.ResultAt(s, qid, c)
                    if r and r.state == s.state and ns.TypeShown(r) and (r.hidden ~= nil) == (s.faded == true) then
                        local t = ns.QuestType(qid) or "normal"
                        if qtype and qtype ~= t then mixed = true end
                        qtype = t
                    end
                end
            end
            s.qtype = (not mixed and qtype ~= "normal") and qtype or nil
        end
    end
end
ns.Aggregate = aggregate

function ns.Refresh()
    if not ns.ready then return end
    -- a refresh still running: run again when it's done. One that has been "running" for half a
    -- minute got lost (an error): never let that stop every later update.
    if ns.refreshing and GetTime() - (ns.refreshStarted or 0) < 30 then ns.dirty = true return end
    ns.refreshing = true
    ns.refreshStarted = GetTime()
    local c = ns.NewContext()
    -- forget "offered" notes for quests you have since taken or done
    for qid in pairs(c.offered) do
        if c.complete[qid] or c.active[qid] then c.offered[qid] = nil end
    end
    ns.RunJob("refresh", function()
        local n = 0
        for _, id in ipairs(ns.allQuests) do
            evaluate(c, id, false, 0)
            n = n + 1
            if n % 20 == 0 and ns.OverBudget() then coroutine.yield() end
        end
    end, function(job)
        ns.refreshing = false   -- first: an error further down must not block later refreshes
        ns.lastRefreshAt = GetTime()
        aggregate(c)
        ns.ctx = c
        ns.refreshCount = (ns.refreshCount or 0) + 1
        ns.lastRefreshMs, ns.lastRefreshFrames = job and job.ms, job and job.frames
        -- one reminder per quest per session when you pick up an item that starts a quest
        ns.reminded = ns.reminded or {}
        for qid, item in pairs(c.carryingStart) do
            if not ns.reminded[qid] then
                ns.reminded[qid] = true
                ns.Print(("You have |cffffffff%s|r: right-click it in your bags to start |cffffd100%s|r.")
                    :format(ns.ItemName(item), ns.QuestName(qid)))
            end
        end
        if ns.RedrawAll then ns.RedrawAll() end
        if ns.OnRefreshed then ns.OnRefreshed() end
        if ns.dirty then ns.dirty = false; ns.Refresh() end
    end, function()
        ns.refreshing = false
    end)
end

-- Re-reads only the display filters (no re-evaluation): for the map button's type switches.
function ns.Reaggregate()
    if not (ns.ready and ns.ctx) then return end
    aggregate(ns.ctx)
    if ns.RedrawAll then ns.RedrawAll() end
end

-- Refresh requests are collected: the earliest one wins, and none run during combat.
local wantAt
-- For /qready report: is a map update waiting, and is it held back by combat?
function ns.RefreshState()
    local now = GetTime()
    return {
        lastAt = ns.lastRefreshAt and (now - ns.lastRefreshAt) or nil,
        busyFor = ns.refreshing and (now - (ns.refreshStarted or now)) or nil,
        waitingFor = wantAt and (now - wantAt) or nil,
        combat = (InCombatLockdown and InCombatLockdown()) and true or false,
        ready = ns.ready and true or false,
    }
end
function ns.ScheduleRefresh(delay)
    local at = GetTime() + (delay or 1)
    if not wantAt or at < wantAt then wantAt = at end
end

local function inCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

-- Did the bags change in a way that matters? Only the items the last pass looked at count.
local function bagsMatter()
    local c = ns.ctx
    if not c then return true end
    for item, n in pairs(c.carry) do
        if ns.ItemCount(item) ~= n then return true end
    end
    return false
end
ns.BagsMatter = bagsMatter

---------------------------------------------------------------------------
-- Startup and events
---------------------------------------------------------------------------
-- Which saved set (regions, pinned and hidden quests, ...) belongs to this character. The sets are filed under
-- "Name-Realm", but this client's realm name can't be relied on: it is often empty, and it has changed. So a set
-- also remembers whose it is (the character's id, class, race and level), and is found again under another key.
local function whoAmI()
    local function plain(fn, ...)
        local v = { safe(fn, ...) }
        for i = 1, 3 do if issecretvalue and v[i] ~= nil and issecretvalue(v[i]) then v[i] = nil end end
        return v[1], v[2], v[3]
    end
    local me = { name = plain(UnitName, "player") or "?", guid = plain(UnitGUID, "player"), level = plain(UnitLevel, "player") }
    me.realm = plain(GetRealmName)
    if type(me.realm) ~= "string" then me.realm = "" end
    if type(me.guid) ~= "string" then me.guid = nil end
    if type(me.level) ~= "number" or me.level < 1 then me.level = nil end
    me.class = select(2, plain(UnitClass, "player"))
    me.race = select(2, plain(UnitRace, "player"))
    return me
end

-- can this set be yours? (sets from before 1.5.52 don't say whose they are: their key decides)
local function mayBeMine(ch, me)
    if type(ch) ~= "table" then return false end
    local who = type(ch.who) == "table" and ch.who or {}
    if who.guid and who.guid == me.guid then return true end
    if who.class and me.class and who.class ~= me.class then return false end
    if who.race and me.race and who.race ~= me.race then return false end
    if who.level and me.level and who.level > me.level then return false end
    return true
end

local function findSet(chars, me)
    local prefix = me.name .. "-"
    local exact = prefix .. me.realm
    for key, ch in pairs(chars) do      -- 1. the character's own id
        if type(ch) == "table" and type(ch.who) == "table" and ch.who.guid and ch.who.guid == me.guid then return ch, key end
    end
    if mayBeMine(chars[exact], me) then return chars[exact], exact end      -- 2. the same name and realm
    -- 3. the same name while one of the two realm names is empty: the set without a realm first, then the last used
    local best, bestKey, bestAt
    for key, ch in pairs(chars) do
        if type(key) == "string" and key:sub(1, #prefix) == prefix and mayBeMine(ch, me) then
            local noRealm = key == prefix or key == prefix .. "?"
            local other = not noRealm and me.realm ~= ""        -- (two realm names, both known: another character)
            local at = noRealm and math.huge or (type(ch.who) == "table" and tonumber(ch.who.at) or 0)
            if not other and (not best or at > bestAt or (at == bestAt and key < bestKey)) then best, bestKey, bestAt = ch, key, at end
        end
    end
    if best then return best, bestKey end
    -- 4. a new character (never over another one's set)
    if chars[exact] ~= nil then
        local n = 2
        while chars[exact .. "#" .. n] ~= nil do n = n + 1 end
        exact = exact .. "#" .. n
    end
    return nil, exact
end
ns.FindCharacterSet = findSet

local function setupDB()
    QuestReadyDB = type(QuestReadyDB) == "table" and QuestReadyDB or {}
    local db = QuestReadyDB
    local savedLength = db.trackerLength         -- (before the defaults are filled in)
    for k, v in pairs(ns.DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    db.errors = type(db.errors) == "table" and db.errors or {}
    db.amounts = type(db.amounts) == "table" and db.amounts or {}
    db.learnedStarts = type(db.learnedStarts) == "table" and db.learnedStarts or {}
    db.chars = type(db.chars) == "table" and db.chars or {}
    db.restore = type(db.restore) == "table" and db.restore or {}
    -- settings from version 1: it switched the other addons' markers off without noting what they
    -- were before, so assume they were on (that is what "restore" puts back)
    if db.v2 and not db.v3 then
        if db.hideQuestie then db.restore.questieAvailable, db.restore.questieItems = true, true end
        if db.hideFQP then db.restore.fqp = true end
        if db.glowTarget then db.restore.tomtomDot = true end
    end
    if db.hideQuestie ~= nil then
        -- up to 2.1 Questie's start icons were switched off at every login; now once, or with the button
        if db.hideQuestie then db.questieSetupDone = true end
        db.hideQuestie = nil
    end
    db.sharpen = nil     -- 2.6 only: those settings live in the ExtraGraphicSettings addon now
    if not db.lengthV2 then
        -- 2.26 counted the length as a share of the whole way down; since 2.27, 100 is the standard
        -- (what was 80) and what was 80-100 is 100-120
        if savedLength then
            local old = tonumber(savedLength) or 80
            local new = old >= 80 and (100 + (old - 80)) or (old / 0.8)
            db.trackerLength = math.max(20, math.min(120, math.floor(new / 5 + 0.5) * 5))
        end
        db.lengthV2 = true
    end
    db.v2, db.v3 = true, true
    ns.db = db
    ns.FlushErrors()
end

local function setupChar()
    local db = ns.db
    local me = whoAmI()
    local ch, key = findSet(db.chars, me)
    if not ch then ch = {}; db.chars[key] = ch end
    local was = type(ch.who) == "table" and ch.who or {}
    ch.who = { guid = me.guid or was.guid, class = me.class or was.class, race = me.race or was.race,
        level = me.level or was.level, at = safe(time) or was.at }
    ns.charKey = key
    ch.hidden = type(ch.hidden) == "table" and ch.hidden or {}
    ch.notOffered = type(ch.notOffered) == "table" and ch.notOffered or {}
    ch.offered = type(ch.offered) == "table" and ch.offered or {}
    ch.tracker = type(ch.tracker) == "table" and ch.tracker or {}
    ns.char = ch
end

local SLOW = { UPDATE_FACTION = 15, SKILL_LINES_CHANGED = 10, PLAYER_EQUIPMENT_CHANGED = 5 }

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", ns.Protect("event", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then setupDB() end
    elseif event == "PLAYER_LOGIN" then
        if not ns.db then setupDB() end
        setupChar()
        if ns.HookMaps then ns.HookMaps() end
        if ns.OnLogin then ns.OnLogin() end
        if not (Questie and Questie.API and Questie.API.RegisterOnReady) then
            ns.Print("Questie is not loaded. Emberwake reads Questie's quest database and can't work without it.")
            return
        end
        Questie.API.RegisterOnReady(ns.Protect("questieReady", function()
            if not ns.ImportQuestie() then
                ns.Print("could not read Questie's database (a different Questie version?). No markers are shown.")
                return
            end
            ns.BuildIndex(function()
                ns.ready = true
                ns.Refresh()
                if ns.ApplyIntegrationsOnLogin then ns.ApplyIntegrationsOnLogin() end
            end)
        end))
        for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_LEVEL_UP",
                             "SKILL_LINES_CHANGED", "UPDATE_FACTION", "ZONE_CHANGED_NEW_AREA",
                             "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED" }) do
            pcall(self.RegisterEvent, self, e)
        end
        C_Timer.NewTicker(0.1, ns.Protect("ticker", function()   -- (2.80: was 0.5, felt slow)
            if wantAt and ns.ready and GetTime() >= wantAt and not inCombat() then
                wantAt = nil
                ns.Refresh()
            end
        end))
    elseif not ns.ready then
        return
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        if ns.RedrawMinimap then ns.RedrawMinimap() end
    elseif event == "BAG_UPDATE_DELAYED" then
        if bagsMatter() then ns.ScheduleRefresh(0.5) end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if ns.ResetHandy then ns.ResetHandy() end
        if ns.db.hideTrivial then ns.ScheduleRefresh(SLOW[event]) end
    elseif SLOW[event] then
        ns.ScheduleRefresh(SLOW[event])
    elseif event == "PLAYER_LEVEL_UP" then
        if ns.ResetHandy then ns.ResetHandy() end
        if ns.OnLevelUp then ns.OnLevelUp(arg1) end
        ns.ScheduleRefresh(1)
    elseif event == "QUEST_TURNED_IN" then
        if ns.OnQuestTurnedIn then ns.OnQuestTurnedIn(arg1) end
        ns.ScheduleRefresh(0.8)  -- give Questie a moment to note the change
    else
        ns.ScheduleRefresh(0.3)
    end
end))
