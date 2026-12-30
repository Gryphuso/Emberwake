local _, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)
local C_QuestLog = ns.QuestLog or C_QuestLog -- never the game's table directly (QuestLogCompat.lua)

-- A quest's state for the character: title, done / in progress / available / locked, low or too high
-- level, whether it is meant for them (class, race, faction) and its long description.

-- Asks the client for a quest's data (title, tags), once per session: every answer fires an event that
-- redraws the window, which would ask again for the quests the client never has an answer for (an endless
-- redraw loop: clicks lost, menus closing themselves).
local requested = {}
local function requestLoad(id)
    if requested[id] then return end
    requested[id] = true
    C_QuestLog.RequestLoadQuestByID(id)
end

ns.RequestQuestLoad = requestLoad

-- Account-wide cache under ns.db (Settings.lua, EmberwakeChainsDB.<name>), keyed by the client's own locale (so a
-- locale change can't show stale text): for text only the client itself can translate, which can take a
-- while to arrive (the client answers RequestLoadQuestByID in its own time, well after the window that asked
-- has moved on) or may never come again (a quest's objective, once it is abandoned and no longer in the log).
local function localeCache(name)
    local db = ns.db
    if not db then return nil end
    db[name] = db[name] or {}
    local locale = GetLocale()
    db[name][locale] = db[name][locale] or {}
    return db[name][locale]
end

-- Entries and approximate size (sum of the id and text lengths, as they will roughly take in the saved
-- variables file) of each cache, for the current client's locale only: that is the only one being read or
-- grown this session. Used by "/completao cache".
local CACHE_NAMES = { "titleCache", "objectiveCache", "descriptionCache" }
function ns.CacheStats()
    local db = ns.db
    local locale = GetLocale()
    local stats, totalCount, totalBytes = {}, 0, 0
    for _, name in ipairs(CACHE_NAMES) do
        local cache = db and db[name] and db[name][locale]
        local count, bytes = 0, 0
        if cache then
            for id, text in pairs(cache) do
                count = count + 1
                bytes = bytes + #tostring(id) + #text
            end
        end
        stats[#stats + 1] = { name = name, count = count, bytes = bytes }
        totalCount = totalCount + count
        totalBytes = totalBytes + bytes
    end
    return stats, totalCount, totalBytes, locale
end

-- Title in the client's language. Chain steps that share a name are numbered in the data
-- ("Hidden Enemies (3/5)"): the number is kept with the game's title too, which lacks it. `getTitle` stands in for
-- the client's lookup (the search table's, which reads the log once for all its rows).
function ns.QuestTitle(id, fallback, getTitle)
    local title = (getTitle or C_QuestLog.GetTitleForQuestID)(id)
    local live = title and title ~= ""
    if not live then
        local cache = localeCache("titleCache")
        title = cache and cache[id]
    end
    if title and title ~= "" then
        if live then
            local cache = localeCache("titleCache")
            if cache then cache[id] = title end
        end
        local step = fallback and fallback:match(" %(%d+/%d+%)$")
        if step and not title:find(step, 1, true) then title = title .. step end
        return title
    end
    requestLoad(id)
    return fallback or ("Quest " .. id)
end

-- In the log with every objective done and not turned in yet. A quest with no objectives at all (deliver a
-- letter, speak to someone) is ready as soon as it is taken, though the client never marks it complete.
function ns.IsReadyToTurnIn(id)
    if not C_QuestLog.IsOnQuest(id) or C_QuestLog.IsQuestFlaggedCompleted(id) then return false end
    local objectives = C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(id)
    if objectives and #objectives == 0 then return true end
    if C_QuestLog.ReadyForTurnIn then return C_QuestLog.ReadyForTurnIn(id) and true or false end
    if C_QuestLog.IsComplete then return C_QuestLog.IsComplete(id) and true or false end
    return false
end

-- Elite/group quest (the client tags it "(Elite)"): usually one whose objectives involve elite
-- monsters, so it's meant to be done with a group. Asked live to the client, like the title; nil
-- (not cached yet) counts as no, and a load is requested so a later redraw can pick it up.
local ELITE_TAG_ID = 1
function ns.IsEliteQuest(id)
    if not C_QuestLog.GetQuestTagInfo then return false end
    local tagId = C_QuestLog.GetQuestTagInfo(id)
    if tagId == nil then
        requestLoad(id)
        return false
    end
    return tagId == ELITE_TAG_ID
end

-- Prefix for a quest's name, as Questie's tracker: "[11] ", "[13D] " (dungeon quest) or "[15+] " (elite; it
-- takes priority over dungeon), with an R after it for a repeatable quest ("[30R] "). Empty when the level isn't known.
function ns.QuestPrefix(q)
    local level = q.level or q.minLevel
    if not level then return "" end
    return ("[%d%s%s] "):format(level, ns.IsEliteQuest(q.id) and "+" or q.dungeon and "D" or "", q.repeatable and "R" or "")
end

-- Done, as the views count it: by the character, or, with "Consolidate alts" on, by any character of the account
-- (AccountProgress.lua), also for the quests another one requires. The level is still the character's own.
function ns.IsQuestDone(id)
    if C_QuestLog.IsQuestFlaggedCompleted(id) then return true end
    return ns.Consolidated ~= nil and ns.Consolidated() and ns.DoneByAlt(id) ~= nil
end

-- Ignored quests (the right-click menu's "Ignore"): ones the player has put aside for good, like a profession's
-- quests they will never do. They leave the progress counts (an entry's and the header's) and what counts as work
-- left, so the bars can be filled without them; a quest done anyway counts as done again. Still shown, faded
-- (TreeView.lua), unless the "Hide ignored" filter is on. Kept as the settings are (ns.char).
function ns.IsQuestIgnored(id)
    local ignored = ns.char and ns.char.ignoredQuests
    return ignored ~= nil and ignored[id] == true
end

function ns.SetQuestIgnored(id, on)
    ns.char.ignoredQuests = ns.char.ignoredQuests or {}
    ns.char.ignoredQuests[id] = on and true or nil
    if not next(ns.char.ignoredQuests) then ns.char.ignoredQuests = nil end
end

-- Ignored and not done: left out of the counts.
function ns.QuestSetAside(id)
    return ns.IsQuestIgnored(id) and not ns.IsQuestDone(id)
end

local function takenOrDone(id)
    return C_QuestLog.IsQuestFlaggedCompleted(id) or C_QuestLog.IsOnQuest(id)
end

local function titleOf(id)
    local def = ns.FindQuestDef(id)
    return ns.QuestTitle(id, def and def.name)
end

-- The quest that took this one away, or nil: a breadcrumb (lead-in) can't be taken once the quest it leads to is
-- taken (Westbrook Garrison Needs Help! once Riverpaw Gnoll Bounty is), nor can a quest once one of those it is
-- exclusive to is. For a quest that isn't done: it is lost for good.
function ns.QuestLostTo(q)
    if q.breadcrumbFor and takenOrDone(q.breadcrumbFor) then return q.breadcrumbFor end
    for _, other in ipairs(q.exclusiveTo or {}) do
        if takenOrDone(other) then return other end
    end
    return nil
end

-- (1.5.58) Whether one character could ever have both quests on offer: not when they are for different factions, races
-- or classes (Shadowshard Fragments has an Alliance and a Horde version; every class has its own Atiesh). For a quest
-- the played character can take, the other one must be theirs to take too.
local function sharesTakers(q, other)
    if other.hidden then return false end
    local a, b = ns.QuestFaction(q), ns.QuestFaction(other)
    if a and b and a ~= b then return false end
    if not ns.MasksMeet(q.races, other.races) then return false end
    if other.skyborne and not q.skyborne and (q.races or ns.PlayerIsOldRace()) then return false end
    if q.skyborne and not other.skyborne and other.races then return false end
    if not ns.MasksMeet(ns.QuestClassMask(q), ns.QuestClassMask(other)) then return false end
    return ns.QuestForPlayer(other) or not ns.QuestForPlayer(q)
end

local function lists(q, id)
    for _, other in ipairs(q.exclusiveTo or {}) do
        if other == id then return true end
    end
    return false
end

local function requirementsDone(q)
    for _, id in ipairs(q.requires or {}) do
        if not ns.IsQuestDone(id) then return false end
    end
    return true
end

-- What to know before taking it, so no quest is lost by doing another first: lines of text, empty when there is
-- nothing. Only for a quest that is still to take.
function ns.QuestWarnings(q)
    local out = {}
    if takenOrDone(q.id) or ns.QuestLostTo(q) then return out end
    if q.breadcrumbFor then
        out[#out + 1] = ns.L["Lead-in to %s: take it before that one, or it can't be taken any more."]:format(titleOf(q.breadcrumbFor))
    end
    for _, id in ipairs(ns.BreadcrumbsTo(q.id)) do
        local def = ns.FindQuestDef(id)
        if not takenOrDone(id) and not (def and not sharesTakers(q, def)) then
            out[#out + 1] = ns.L["Do %s first: taking this quest makes it unavailable."]:format(titleOf(id))
        end
    end
    -- `exclusiveTo` says which quests take this one away. Only when the other one names this quest too does taking this
    -- one cost the other (1.5.58); else this one is merely the one that can be lost. One already lost isn't news.
    local either, before = {}, {}
    for _, id in ipairs(q.exclusiveTo or {}) do
        local def = ns.FindQuestDef(id)
        if def and sharesTakers(q, def) and not ns.QuestLostTo(def) then
            if not lists(def, q.id) then
                -- further on in a chain the choice was made at its start: only said once this quest can be taken
                if requirementsDone(q) then before[#before + 1] = titleOf(id) end
            elseif not q.repeatable then -- a repeatable quest is never done for good, so it takes nothing away
                either[#either + 1] = titleOf(id)
            end
        end
    end
    if #either > 0 then
        out[#out + 1] = ns.L["Only one can be done: taking it makes %s unavailable."]:format(table.concat(either, " / "))
    end
    if #before > 0 then
        out[#out + 1] = ns.L["Take it before %s, or it can't be taken any more."]:format(table.concat(before, " / "))
    end
    return out
end

-- (1.5.59) Event quests (Lunar Festival, Hallow's End, ...) can only be taken while their event runs. ns.EVENTS has the
-- dates and ns.EVENT_OF the event of each quest (both in Data/Forever/Overrides.lua). All times are realm time, as one
-- number that can be compared: YYYYMMDDHH.
local function realmNow()
    local ok, stamp = pcall(function()
        local t = C_DateAndTime.GetCurrentCalendarTime()
        if issecretvalue and issecretvalue(t.year) then return nil end
        return ((t.year * 100 + t.month) * 100 + t.monthDay) * 100 + t.hour
    end)
    return ok and type(stamp) == "number" and stamp or nil
end

-- the Monday after the month's first Saturday, when the Darkmoon Faire opens
local MONTH_SHIFT = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
local function faireMonday(year, month)
    local y = month < 3 and year - 1 or year
    local weekday = (y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400) + MONTH_SHIFT[month] + 1) % 7 -- of the 1st; 0 = Sunday
    return 1 + (6 - weekday) % 7 + 2
end

-- When the event runs now, or else next: from, to; nil when no date is known.
local function eventRun(event, now)
    local from, to
    local function try(a, b)
        if now < b and (not from or a < from) then from, to = a, b end
    end
    local year, month = math.floor(now / 1000000), math.floor(now / 10000) % 100
    for _, run in ipairs(event.dates or {}) do try(run[1], run[2]) end
    if event.yearly then -- { MMDDHH, MMDDHH }; over New Year when it ends earlier in the year than it starts
        local a, b = event.yearly[1], event.yearly[2]
        for y = year - 1, year + 1 do try(y * 1000000 + a, (b < a and y + 1 or y) * 1000000 + b) end
    end
    if event.faire then
        for k = 0, 1 do
            local m, y = month + k, year
            if m > 12 then m, y = 1, year + 1 end
            local first = (y * 100 + m) * 10000 + faireMonday(y, m) * 100 + 4
            try(first, first + 700)
        end
    end
    return from, to
end

local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local function dayText(stamp)
    local month = math.floor(stamp / 10000) % 100
    local names = CALENDAR_FULLDATE_MONTH_NAMES -- the game's own, in its language
    return ("%d %s %d"):format(math.floor(stamp / 100) % 100, type(names) == "table" and names[month] or MONTHS[month], math.floor(stamp / 1000000))
end

-- The event an event quest waits for, and why in lines of text; nil while it runs, for any other quest, and when the
-- game doesn't say what day it is. Asked for thousands of quests in a row, so each event is worked out once a minute.
local closed, closedAt = {}, nil
function ns.ForgetEvents() closedAt = nil end
function ns.QuestEventClosed(q)
    local key = ns.EVENT_OF and ns.EVENT_OF[q.id]
    local event = key and ns.EVENTS[key]
    if not event then return nil end
    local time = GetTime()
    if not closedAt or time - closedAt > 60 then closed, closedAt = {}, time end
    local why = closed[key]
    if why == nil then
        why = false
        local now = realmNow()
        if now then
            local from, to = eventRun(event, now)
            if not from or now < from then
                why = { ns.L["Event quest: only during %s, which isn't running now."]:format(ns.L[event.name]) }
                why[2] = from and ns.L["Next time: %s to %s."]:format(dayText(from), dayText(to))
                    or ns.L["No next date for it is known yet."]
            end
        end
        closed[key] = why
    end
    if why then return event, why end
    return nil
end

-- Returns "done" | "active" | "available" | "locked" | "missed" | "event", and a list of reasons for the last three
-- (missed: it can't be taken any more, see QuestLostTo; event: its event isn't running, see QuestEventClosed).
function ns.QuestStatus(q)
    if C_QuestLog.IsQuestFlaggedCompleted(q.id) then
        return "done"
    end
    if C_QuestLog.IsOnQuest(q.id) then
        return "active"
    end
    if ns.IsQuestDone(q.id) then
        return "done" -- by another character, with "Consolidate alts" on
    end
    local lost = ns.QuestLostTo(q)
    if lost then
        return "missed", { ns.L["No longer available: you took %s"]:format(titleOf(lost)) }
    end

    local reasons = {}
    if q.minLevel and UnitLevel("player") < q.minLevel then
        reasons[#reasons + 1] = ns.L["Requires level %d (you are %d)"]:format(q.minLevel, UnitLevel("player"))
    end
    for _, reqId in ipairs(q.requires or {}) do
        if not ns.IsQuestDone(reqId) then
            local def = ns.FindQuestDef(reqId)
            reasons[#reasons + 1] = ns.L["Requires: "] .. ns.QuestTitle(reqId, def and def.name)
        end
    end
    if q.requiresAny and #q.requiresAny > 0 then
        local names, anyDone = {}, false
        for _, reqId in ipairs(q.requiresAny) do
            if ns.IsQuestDone(reqId) then anyDone = true break end
            local def = ns.FindQuestDef(reqId)
            names[#names + 1] = ns.QuestTitle(reqId, def and def.name)
        end
        if not anyDone then
            reasons[#reasons + 1] = ns.L["Requires one of: "] .. table.concat(names, " / ")
        end
    end
    local event, why = ns.QuestEventClosed(q)
    if event then
        local all = { unpack(why) }
        for _, r in ipairs(reasons) do all[#all + 1] = r end
        return "event", all
    end
    if #reasons > 0 then
        return "locked", reasons
    end
    return "available"
end

-- Something to do with it now: in the log, or not done and with nothing still in the way (its level, the quests
-- it requires). The light version of "available" in QuestStatus, for counting over thousands of quests.
function ns.IsQuestAvailable(q)
    if C_QuestLog.IsQuestFlaggedCompleted(q.id) then return false end
    if C_QuestLog.IsOnQuest(q.id) then return true end
    if ns.IsQuestDone(q.id) then return false end
    if q.minLevel and UnitLevel("player") < q.minLevel then return false end
    if ns.QuestLostTo(q) or ns.QuestEventClosed(q) then return false end
    for _, reqId in ipairs(q.requires or {}) do
        if not ns.IsQuestDone(reqId) then return false end
    end
    if q.requiresAny and #q.requiresAny > 0 then
        local anyDone = false
        for _, reqId in ipairs(q.requiresAny) do
            if ns.IsQuestDone(reqId) then anyDone = true break end
        end
        if not anyDone then return false end
    end
    return true
end

-- Color escape (|cffRRGGBB) the game gives a quest of this level for this character (grey, green,
-- yellow, orange, red); plain grey if the client doesn't answer.
function ns.QuestLevelColorRGB(level)
    if GetQuestDifficultyColor then
        local ok, c = pcall(GetQuestDifficultyColor, level)
        if ok and type(c) == "table" and c.r then
            return c.r, c.g, c.b
        end
    end
    return 0.73, 0.73, 0.73
end

function ns.QuestLevelColor(level)
    local r, g, b = ns.QuestLevelColorRGB(level)
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- "Low level": the quest's title would be grey for this character (trivial). The game itself is asked
-- for the difficulty color; if it doesn't answer, the client's green range is used.
function ns.IsLowLevel(q)
    local questLevel = q.level or q.minLevel
    if not questLevel then return false end
    if GetQuestDifficultyColor then
        local ok, c = pcall(GetQuestDifficultyColor, questLevel)
        if ok and type(c) == "table" then
            local trivial = QuestDifficultyColors and QuestDifficultyColors["trivial"]
            return c == trivial or (c.r == 0.5 and c.g == 0.5 and c.b == 0.5)
        end
    end
    local player = UnitLevel("player")
    local green = (GetQuestGreenRange and GetQuestGreenRange()) or (3 + math.floor(player / 10))
    return questLevel <= player - green
end

-- "Too high": the character can't take it yet, its minimum level is above theirs. Only the minimum counts,
-- not the quest's own level: a level 60 quest that can be taken from level 10 (like "Master Angler") is a
-- quest the character can take, so it isn't hidden. A quest with no minimum in the data can't be told to be
-- out of reach, and isn't either.
function ns.IsTooHigh(q)
    return (q.minLevel or 0) > UnitLevel("player")
end

-- Race and class masks: one bit per race/class (races: 1 human, 2 orc, 4 dwarf, 8 night elf, 16 undead,
-- 32 tauren, 64 gnome, 128 troll, 512 blood elf, 1024 draenei; classes: 1 warrior, 2 paladin, 4 hunter, 8 rogue, 16 priest, 64 shaman,
-- 128 mage, 256 warlock, 1024 druid). The client's race or class id is the bit number + 1.
local function hasBit(mask, id)
    return math.floor(mask / 2 ^ (id - 1)) % 2 == 1
end

-- Whether two masks have a race or class in common; no mask is everyone.
function ns.MasksMeet(a, b)
    if not a or not b then return true end
    for id = 1, 32 do
        if hasBit(a, id) and hasBit(b, id) then return true end
    end
    return false
end

-- The classes a quest is for, as a mask, or nil for all: its own, or those of the class entry it sits in.
local CLASS_MASK = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128,
    WARLOCK = 256, DRUID = 1024 }
function ns.QuestClassMask(q)
    local home = q.entryId and ns.entries and ns.entries[q.entryId]
    return q.classes or (home and home.classFile and CLASS_MASK[home.classFile]) or nil
end

-- race ids: human, dwarf, night elf, gnome, draenei
local ALLIANCE_RACE_BITS = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }

-- A quest's faction: the one set, or the one its races imply (all of one faction).
function ns.QuestFaction(q)
    if q.faction then return q.faction end
    if not q.races then return nil end
    local alliance, horde = false, false
    for id = 1, 11 do
        if hasBit(q.races, id) then
            if ALLIANCE_RACE_BITS[id] then alliance = true else horde = true end
        end
    end
    if alliance and not horde then return "Alliance" end
    if horde and not alliance then return "Horde" end
end

-- (1.5.39) The faction a quest is limited to when that is not the played character's ("Horde" for an Alliance character,
-- and the other way round), else nil: what the tree, its tooltip and the search list mark as "Horde only" / "Alliance only".
function ns.QuestOtherFaction(q)
    local f = q and ns.QuestFaction(q)
    local ok, mine = pcall(UnitFactionGroup, "player")
    if f and ok and mine and f ~= mine and (mine == "Alliance" or mine == "Horde") then return f end
end
ns.FACTION_ONLY = { Horde = "Horde only", Alliance = "Alliance only" }

-- (1.5.42) Whether a quest done in an instance is also picked up inside it: its giver stands in the instance (the
-- start's area is the instance's own), or the start has no place outside (an item or object found inside). The
-- tooltip then names the instance as the place where it starts, and the details say so too.
local NEW_INSTANCE_AREA = { hot = 16919, rol = 153, exw = 16732, dal = 16544, dc = 16550, kds = 16842, alc = 16620,
    bmh = 16554, sht = 16667 }
function ns.QuestStartsInside(q)
    if not (q and q.dungeon and q.start) then return false end
    local e = ns.entries and ns.entries[q.dungeon]
    local area = e and (e.nameArea or NEW_INSTANCE_AREA[q.dungeon])
    if q.start.area == nil then return true end
    return area ~= nil and q.start.area == area
end

-- (1.5.56) The dungeon or raid an AreaTable id belongs to, or nil.
local entryByArea
function ns.InstanceOfArea(area)
    if not area then return nil end
    if not entryByArea then
        -- Blackrock Depths has two ids, Dire Maul one per part; the last three entries have no nameArea
        entryByArea = { [1585] = "brd", [10022] = "dm", [10023] = "dm", [10024] = "dm", [10025] = "dm", [10026] = "dm",
            [10027] = "dm", [1477] = "st", [1583] = "lbrs", [3428] = "aq40" }
        for id, a in pairs(NEW_INSTANCE_AREA) do entryByArea[a] = id end
        for id, e in pairs(ns.entries or {}) do if e.nameArea then entryByArea[e.nameArea] = id end end
    end
    return ns.entries and ns.entries[entryByArea[area]] or nil
end

-- The dungeons and raids a quest's objectives are in, each once, in the order of its steps.
function ns.QuestInstances(q)
    local out, seen = {}, {}
    for _, s in ipairs(q and q.steps or {}) do
        local e = ns.InstanceOfArea(s.area)
        if e and not seen[e] then seen[e] = true out[#out + 1] = e end
    end
    return out
end

-- (1.5.66) One color per kind of information, the same in the tooltip and the details: people and quests white, places
-- blue. The words around them keep the color of their line (green: where it starts, yellow: its dungeon, red: missing).
ns.INFO_COLOR = { name = "|cffffffff", place = "|cff66ccff" }
function ns.Paint(kind, text) return ns.INFO_COLOR[kind] .. text .. "|r" end
-- The lines that name other quests (reasons and warnings), with those names in white. `base` is the color code of a line
-- that has no color of its own (the details); without it the words keep the color the line is drawn in (a tooltip line).
local NAMES_QUESTS = { "Requires: ", "Requires one of: ", "No longer available: you took %s",
    "Only one can be done: taking it makes %s unavailable.", "Take it before %s, or it can't be taken any more." }
function ns.PaintQuests(text, base)
    local open, close = base or "", base and "|r" or ""
    for _, key in ipairs(NAMES_QUESTS) do
        local line = ns.L[key]
        local at = line:find("%s", 1, true)
        local before, after = at and line:sub(1, at - 1) or line, at and line:sub(at + 2) or ""
        if #text > #before + #after and text:sub(1, #before) == before and text:sub(#text - #after + 1) == after then
            return open .. before .. close .. ns.Paint("name", text:sub(#before + 1, #text - #after))
                .. (after ~= "" and (open .. after .. close) or "")
        end
    end
    return open .. text .. close
end

-- (1.5.65) Where a quest is done, seen from its dungeon or raid. Returns a kind and the dungeon's entries, or nil:
--   inside: in the instance            part: some of it is        both: inside, or in front of the entrance
--   near: in front of the entrance     from: only starts inside   ending: only handed in inside
--   outside: a quest of the dungeon's list with nothing to do inside
--   world: the game calls it a dungeon or raid quest, but it is done in the open world (no entries)
-- ns.QUEST_PLACE (Data/Forever/Overrides.lua) has the ones that were looked up; the rest follows from the quest's data.
local INSTANCES = { dungeons = true, raids = true }
local function listedInstance(q)
    local e = ns.entries and ns.entries[q.entryId]
    if e and INSTANCES[e.category] then return e end
    for _, d in ipairs(ns.entryList or {}) do
        if INSTANCES[d.category] then
            for _, other in ipairs(d.quests or {}) do if other.id == q.id then return d end end
        end
    end
end

function ns.QuestPlace(q)
    if not q then return nil end
    local known = ns.QUEST_PLACE and ns.QUEST_PLACE[q.id]
    if known then
        if known[1] == "none" then return nil end
        if known[1] == "world" then return "world", {} end
        local e = ns.entries[known[2]]
        if e then return known[1], { e } end
    end
    if q.dungeon then return "inside", { ns.entries[q.dungeon] } end
    local inside = ns.QuestInstances(q)
    if #inside > 0 then
        for _, s in ipairs(q.steps) do
            if s.area and not ns.InstanceOfArea(s.area) then return "part", inside end
        end
        return "inside", inside
    end
    local e = listedInstance(q)
    if e then return "outside", { e } end
end

local PLACE_TEXT = {
    inside = "Done inside the instance: %s",
    part = "Partly done inside the instance: %s",
    both = "Done inside or just outside the instance: %s",
    near = "Done just outside the instance, before the entrance: %s",
    from = "Starts inside the instance, the rest is outside: %s",
    ending = "Handed in inside the instance: %s",
    outside = "Done outside the instance: %s",
    world = "Done in the open world, not in a dungeon or raid",
}
-- That as one line, and the kind; nil when nothing is known. With `base` ("" or a color code for the words) the
-- dungeon's name gets the color of a place.
function ns.QuestPlaceText(q, base)
    local kind, list = ns.QuestPlace(q)
    if not kind then return nil end
    local names = {}
    for _, e in ipairs(list) do names[#names + 1] = ns.EntryName(e) end
    local text = ns.L[PLACE_TEXT[kind]]
    local open, close = base or "", base and base ~= "" and "|r" or ""
    if kind ~= "world" then
        local where = #names > 0 and table.concat(names, ", ") or "?"
        text = text:format(base and (close .. ns.Paint("place", where) .. open) or where)
    end
    return open .. text .. close, kind
end

-- The game's own label in the quest log: "dungeon", "raid" or nil. Newer clients answer with a table.
local INSTANCE_TAG = { [81] = "dungeon", [62] = "raid", [88] = "raid", [89] = "raid" }
function ns.QuestInstanceTag(id)
    if not C_QuestLog.GetQuestTagInfo then return nil end
    local ok, tag = pcall(C_QuestLog.GetQuestTagInfo, id)
    if not ok then return nil end
    if type(tag) == "table" then tag = tag.tagID end
    if type(tag) ~= "number" or (issecretvalue and issecretvalue(tag)) then return nil end
    return INSTANCE_TAG[tag]
end

local function areaName(area)
    if not (area and C_Map and C_Map.GetAreaInfo) then return nil end
    local ok, name = pcall(C_Map.GetAreaInfo, area)
    if ok and type(name) == "string" and name ~= "" then return name end
end

-- (1.5.60) The place inside its zone where a quest starts (Nijel's Point), as an area id; nil when it has none.
-- ns.START_PLACES (Data/Forever/Generated/Spots.lua) has the spots per place, opened up per zone at its first use.
local placeAt = {}
local function startPlace(st)
    if not (st.area and st.x and st.y and ns.START_PLACES) then return nil end
    local spots = placeAt[st.area]
    if not spots then
        spots = {}
        for place, list in pairs(ns.START_PLACES[st.area] or {}) do
            for spot in list:gmatch("%S+") do spots[spot] = place end
        end
        placeAt[st.area] = spots
    end
    return spots[("%.1f:%.1f"):format(st.x, st.y)]
end

-- For the quests whose own data has no start: what the quest markers know from Questie, "giver, zone". An item that
-- drops in several zones is named without one.
local function startFromMarkers(id, paint)
    if type(EW.QuestLocation) ~= "function" then return nil end
    local ok, s, map = pcall(EW.QuestLocation, id)
    if ok and type(s) == "table" and s.name then
        if s.kind == "drop" and next(s.spawns, (next(s.spawns))) ~= nil then map = nil end
        local found, info = pcall(C_Map.GetMapInfo, map or 0)
        local zone = map and found and type(info) == "table" and info.name or nil
        return zone and (paint("name", s.name) .. ", " .. paint("place", zone)) or paint("name", s.name)
    end
    local item = EW.itemStart and EW.itemStart[id] -- an item without a known source (a gift voucher)
    if item and C_Item and C_Item.GetItemNameByID then
        local found, name = pcall(C_Item.GetItemNameByID, item)
        if found and type(name) == "string" and name ~= "" then return paint("name", name) end
    end
end

-- Where a quest starts, as one line: "giver, place, zone", as far as they are known; a quest that starts inside a
-- dungeon has the dungeon as its place. nil when the data knows nothing. colored: the giver and the places in their colors.
local function plain(_, text) return text end
function ns.QuestStartText(q, colored)
    local paint = colored and ns.Paint or plain
    local st = q and q.start
    if not st then return q and (q.giver and paint("name", q.giver) or startFromMarkers(q.id, paint)) or nil end
    local who = st.npc or st.object or q.giver
    local parts = { who and paint("name", who) }
    if ns.QuestStartsInside(q) then
        parts[#parts + 1] = paint("place", ns.EntryName(ns.entries[q.dungeon]))
    else
        local place, zone = areaName(startPlace(st)), areaName(st.area)
        if place and place ~= zone then parts[#parts + 1] = paint("place", place) end
        if zone then parts[#parts + 1] = paint("place", zone) end
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

-- The character being played, as the visibility rules see it: class, race and faction. The class and race are read
-- once; the faction every time (a Pandaren picks one, and a mercenary's changes).
local player
function ns.PlayerProfile()
    if not player then
        local _, classFile, classId = UnitClass("player")
        player = { classFile = classFile, classId = classId, raceId = select(3, UnitRace("player")), me = true }
    end
    player.faction = UnitFactionGroup("player")
    return player
end

-- Whether one character (a profile: PlayerProfile, or an alt's in AccountProgress.lua) sees the quest.
local function visibleFor(q, category, who, otherFaction)
    -- the quests of a class entry carry no mask: the entry says whose they are (the search looks at them without an entry)
    local home = q.entryId and ns.entries and ns.entries[q.entryId]
    if home and home.classFile and category ~= "classes" then
        if who.classFile and who.classFile ~= home.classFile then return false end
    end

    if q.classes and category ~= "classes" then
        if who.classId and not hasBit(q.classes, who.classId) then return false end
    end

    local mine = ns.PlayerProfile().faction -- "other faction" is the one opposite to the character being played
    local theirs = who.faction or mine -- an alt saved before its faction was (1.7.0): taken as the played one's
    local faction = ns.QuestFaction(q)
    local lookingAtRace = category == "races"
    if faction and faction ~= theirs and not (lookingAtRace or (otherFaction and faction ~= mine)) then return false end
    if q.races and not lookingAtRace then
        if who.raceId and not hasBit(q.races, who.raceId) then
            -- another race: only shown if it is of the opposite faction and that was asked for
            if not (otherFaction and faction and faction ~= mine) then return false end
        end
    end
    return true
end

-- Whether the played character is one of the eight classic races (ids 1 to 8), so not a Skyborne.
function ns.PlayerIsOldRace()
    local id = ns.PlayerProfile().raceId
    return type(id) == "number" and id >= 1 and id <= 8
end

-- Whether the played character itself can take the quest, by faction, race and class: no filters, no alts.
function ns.QuestForPlayer(q)
    return visibleFor(q, nil, ns.PlayerProfile(), false)
end

-- What the character sees. Quests of another class, race or faction are hidden, unless that class or
-- race is being looked at (its entry in the panel; `d` is the entry being looked at) or the "other
-- faction" filter is on, which allows the opposite faction's. With "Consolidate alts" on, what any character of
-- the account sees (ns.Characters, AccountProgress.lua).
function ns.QuestVisible(q, d)
    if q.hidden then return false end
    local category = d and d.category
    local otherFaction = ns.char and ns.char.filters and ns.char.filters.otherFaction
    if visibleFor(q, category, ns.PlayerProfile(), otherFaction) then return true end
    if not (ns.Consolidated and ns.Consolidated()) then return false end
    -- one another character has done can be done, whatever the data says of its faction, race or class
    if ns.DoneByAlt(q.id) then return true end
    for _, who in ipairs(ns.Characters()) do
        if not who.me and visibleFor(q, category, who, otherFaction) then return true end
    end
    return false
end

-- A quest's long description. The client doesn't give the text of any quest by its id, only of the
-- ones in your log: for those it is read live (in the client's language), for the rest the addon's
-- data text is used, if any. Nothing is saved in the saved variables.
-- The log's text is the selected quest's: it is selected, read, and the selection put back. It is kept
-- in memory only, once per quest and session, so the selection isn't touched on every window refresh.
local fromLog = {}
local objectiveFromLog = {}

-- The game's log redraws itself a moment after its selection changes and selects the quest again on its own
-- (the window would follow that echo and jump to another quest): our own selection changes are muted for a
-- while, not only while they are being made. See onQuestSelected in MainWindow.
local MUTE_SECONDS = 1
local mutedUntil = 0
function ns.MuteQuestSelect()
    mutedUntil = GetTime() + MUTE_SECONDS
end

function ns.QuestSelectMuted()
    return ns.quietSelect or GetTime() < mutedUntil
end

-- GetQuestLogQuestText's second return is the objective text (distinct from the description, and also
-- in the client's language): cached alongside it in objectiveFromLog.
local function readFromLog(id)
    if fromLog[id] ~= nil then return fromLog[id] end
    fromLog[id], objectiveFromLog[id] = false, false
    local getSel, setSel = C_QuestLog.GetSelectedQuest, C_QuestLog.SetSelectedQuest
    if not (getSel and setSel and GetQuestLogQuestText) then return false end
    local previous = getSel()
    ns.quietSelect = true -- our own selection changes aren't the player's (see MainWindow)
    ns.MuteQuestSelect()
    local ok, text, objective = pcall(function()
        setSel(id)
        if getSel() ~= id then return nil end
        local index = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id)
        return GetQuestLogQuestText(index)
    end)
    if previous ~= id then pcall(setSel, previous or 0) end
    ns.quietSelect = nil
    if ok and type(text) == "string" and strtrim(text) ~= "" then fromLog[id] = text end
    if ok and type(objective) == "string" and strtrim(objective) ~= "" then objectiveFromLog[id] = objective end
    return fromLog[id]
end

-- A quest's long description, with the client's own text cached (localeCache) once seen, same as the
-- objective: still shown, instead of falling back to q.desc / ns.DESC, once the quest is no longer in the log.
function ns.QuestDescription(q)
    local live = C_QuestLog.IsOnQuest(q.id) and readFromLog(q.id) or nil
    local cache = localeCache("descriptionCache")
    if live and cache then cache[q.id] = live end
    local text = live or (cache and cache[q.id]) or q.desc or (ns.DESC and ns.DESC[q.id])
    if not text then return nil end
    local name = (UnitName("player") or ""):gsub("%%", "%%%%")
    return (text:gsub("%$[Nn]", name))
end

-- A quest's objective, in the client's language when it is in the log (the data's own English text
-- otherwise). The client's text is cached once seen (localeCache), so it is still shown, instead of
-- falling back to English, once the quest is abandoned and no longer in the log.
function ns.QuestObjective(q)
    if C_QuestLog.IsOnQuest(q.id) then
        readFromLog(q.id)
        local live = objectiveFromLog[q.id]
        if live then
            local cache = localeCache("objectiveCache")
            if cache then cache[q.id] = live end
            return live
        end
    end
    local cache = localeCache("objectiveCache")
    local cached = cache and cache[q.id]
    if cached then return cached end
    return q.objective
end

-- The experience a quest gives. Data/<Flavor>/Generated/Rewards.lua only lists it when it isn't zero, so a quest with none (or
-- with no row at all) gives 0.
function ns.QuestXP(id)
    local r = ns.REWARDS and ns.REWARDS[id]
    return r and r.xp or 0
end

-- The ids of the items a reward row gives: the ones to choose from, then the fixed ones (an entry is an id or { id, count }).
function ns.RewardItemIds(r)
    local ids = {}
    for _, list in ipairs({ r.choice or {}, r.items or {} }) do
        for _, e in ipairs(list) do ids[#ids + 1] = type(e) == "table" and e[1] or e end
    end
    return ids
end

-- Copper as the client writes it, with its coin icons ("4|TInterface...|t 50|T...|t").
function ns.CoinString(copper)
    local f = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
    return f and f(copper) or (copper .. "c")
end
