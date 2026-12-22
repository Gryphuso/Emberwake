-- PlayTime: tracks where your play time goes (fighting, travelling, idle, dead, errands, quests ...)
-- and explains in a report what makes things take longer. /playtime opens the report, /idle prints idle time.
-- Data is kept per character in EmberwakePlayTimeDB. Tracking starts when the addon is installed:
-- time from before that can't be recovered.
local ADDON, EW = ...
local ns = {}
local VERSION = "1.1.1"
local DB_NAME = "EmberwakePlayTimeDB"
EmberwakePlayTime = ns   -- public: EmberwakePlayTime.Report(period), .ShowReport(period)

local IDLE_AFTER = 60          -- seconds without any input before the time counts as idle (setting)
local WANDER_AFTER = 180       -- seconds of moving around a small area without doing anything = idle (setting)
local WANDER_RADIUS = 50       -- yards: "a small area" is within this distance of where it started
local GAP_MIN = 120            -- idle breaks at least this long are listed
local KEEP_DONE, KEEP_DEATHS, KEEP_GAPS, KEEP_SESSIONS, KEEP_RUNS, KEEP_DAYS = 400, 150, 150, 40, 60, 90

---------------------------------------------------------------------------------------------------
-- safe game access (any value may be "secret" on this client; every call may fail)
local function pass(ok, ...) if ok then return ... end end
local function try(fn, ...) if type(fn) ~= "function" then return end return pass(pcall(fn, ...)) end
local function clean(v) if type(issecretvalue) == "function" and issecretvalue(v) then return nil end return v end
-- errors go into Emberwake's error log (/emberwake report)
local function guard(fn) return EW and EW.Protect and EW.Protect("play time", fn) or function(...) pcall(fn, ...) end end
local function num(v) v = clean(v) if type(v) == "number" then return v end end
local function yes(v) v = clean(v) return v and true or false end
local function str(v) v = clean(v) if type(v) == "string" and v ~= "" then return v end end
local function now() return num(try(GetTime)) or 0 end
local function wall() return num(try(time)) or 0 end
local function today() return str(try(date, "%Y-%m-%d")) or "?" end

---------------------------------------------------------------------------------------------------
-- activities, in the order the report lists them
local CATS = {
    { "combat", "Fighting" },
    { "recover", "Eating, drinking, waiting for health/mana" },
    { "walk", "Travelling on foot" },
    { "ride", "Travelling mounted" },
    { "flight", "Flight paths" },
    { "dead", "Dead and running back" },
    { "dungeon", "In dungeons, between fights" },
    { "npc", "Quest givers and NPC talk" },
    { "vendor", "Vendors" },
    { "bank", "Bank" },
    { "mail", "Mailbox" },
    { "ah", "Auction house" },
    { "trainer", "Trainers" },
    { "craft", "Crafting" },
    { "gather", "Gathering and fishing" },
    { "loot", "Looting" },
    { "map", "Looking at the map" },
    { "town", "In town (busy)" },
    { "other", "Other (standing, bags, menus)" },
    { "loading", "Loading screens" },
    { "idle", "Idle (doing nothing)" },
    { "afk", "AFK" },
}
ns.CATS = CATS

-- time that needs no keys or mouse (never turned into idle)
local NO_INPUT_NEEDED = { combat = true, flight = true, dead = true, gather = true, craft = true, loading = true }
local TRAVEL = { walk = true, ride = true, flight = true }

local WINDOW_EVENTS = {
    MERCHANT_SHOW = { "vendor", true }, MERCHANT_CLOSED = { "vendor" },
    BANKFRAME_OPENED = { "bank", true }, BANKFRAME_CLOSED = { "bank" },
    MAIL_SHOW = { "mail", true }, MAIL_CLOSED = { "mail" },
    AUCTION_HOUSE_SHOW = { "ah", true }, AUCTION_HOUSE_CLOSED = { "ah" },
    TRAINER_SHOW = { "trainer", true }, TRAINER_CLOSED = { "trainer" },
    TRADE_SKILL_SHOW = { "craft", true }, TRADE_SKILL_CLOSE = { "craft" },
    GOSSIP_SHOW = { "npc", true }, GOSSIP_CLOSED = { "npc" },
    QUEST_GREETING = { "npc", true }, QUEST_DETAIL = { "npc", true }, QUEST_PROGRESS = { "npc", true },
    QUEST_COMPLETE = { "npc", true }, QUEST_FINISHED = { "npc" },
    TAXIMAP_OPENED = { "npc", true }, TAXIMAP_CLOSED = { "npc" },
    LOOT_OPENED = { "loot", true }, LOOT_CLOSED = { "loot" },
}
local WINDOW_ORDER = { "loot", "vendor", "bank", "mail", "ah", "trainer", "craft", "npc" }

-- the same windows by the game's own numbers (Enum.PlayerInteractionType), for its general "window closed" event
local INTERACTION = { [3] = "npc", [4] = "npc", [5] = "vendor", [6] = "npc", [7] = "trainer", [8] = "bank", [17] = "mail", [21] = "ah" }
-- the game's frames for them, to see that one is gone
local WINDOW_FRAMES = { vendor = { "MerchantFrame" }, bank = { "BankFrame" }, mail = { "MailFrame" },
    ah = { "AuctionHouseFrame", "AuctionFrame" }, trainer = { "ClassTrainerFrame" },
    npc = { "GossipFrame", "QuestFrame", "TaxiFrame", "FlightMapFrame" } }
local WINDOW_REACH = 15        -- yards: further from where it opened, an NPC's or mailbox's window can't be open

local GATHER = { ["fishing"] = true, ["herb gathering"] = true, ["mining"] = true, ["skinning"] = true,
                 ["herbalism"] = true, ["disenchant"] = true, ["opening"] = true, ["pick lock"] = true }
local EAT = { ["drink"] = true, ["food"] = true, ["refreshment"] = true, ["food & drink"] = true }

---------------------------------------------------------------------------------------------------
-- state
local db, char, sess, day             -- saved tables
local S = {
    last = nil, lastInput = 0, cursorX = nil, cursorY = nil, facing = nil, posX = nil, posY = nil,
    pending = {}, pendingSecs = 0, idleRun = false, gap = nil,
    open = {}, openInfo = {}, eatUntil = 0, gatherUntil = 0, castUntil = 0, inCombat = false, fightStart = nil,
    zone = nil, lastXP = nil, lastMax = nil, lastMoney = nil, wasResting = nil, death = nil, run = nil,
    removed = {}, ticks = 0, lastAct = 0, wAnchor = nil, wStart = 0, wLedger = {}, wanderRun = false, wgap = nil,
}
ns.S = S

local function idleAfter() return (db and num(db.idleAfter)) or IDLE_AFTER end
local function wanderAfter() return (db and num(db.wanderAfter)) or WANDER_AFTER end

local function newBucket() return { secs = 0, cats = {}, xp = 0, xpq = 0, deaths = 0, q = 0, gin = 0, gout = 0, fights = 0, fsecs = 0, hearth = 0, towns = 0 } end

local function cap(list, n) while #list > n do table.remove(list, 1) end end

-- The key is "Name-Realm". This client often gives an empty realm name; then "Name-?" is used.
-- When the realm name shows up later, that character's data moves to the full key (see adoptRealm),
-- so the history does not start over.
local function realmName()
    return str(try(GetRealmName)) or str(try(GetNormalizedRealmName)) or str(select(2, try(UnitFullName, "player")))
end
local function charKey()
    local n = str(try(UnitName, "player")) or "?"
    return n .. "-" .. (realmName() or "?")
end
local function shownName(k) return (k:gsub("%-%?$", "")) end

local function playerLevel() return num(try(UnitLevel, "player")) or 0 end
local function zoneName() return str(try(GetRealZoneText)) or str(try(GetZoneText)) or "?" end

local function getDay()
    local k = today()
    if not day or char.dayKey ~= k then
        char.days[k] = char.days[k] or newBucket()
        day = char.days[k]; char.dayKey = k
        local keys = {}
        for dk in pairs(char.days) do keys[#keys + 1] = dk end
        table.sort(keys)
        for i = 1, #keys - KEEP_DAYS do char.days[keys[i]] = nil end
    end
    return day
end

-- add a number to a field of the total, today's and this session's bucket
local function bump(field, n)
    if not char then return end
    for _, b in ipairs({ char.total, getDay(), sess }) do b[field] = (b[field] or 0) + n end
end

local function zoneRec(z)
    z = z or S.zone or "?"
    local r = char.zones[z]
    if not r then r = { secs = 0, idle = 0, entries = 0, deaths = 0 }; char.zones[z] = r end
    return r
end

-- seconds of one activity: counted in every bucket, the zone and each quest in the log
local function add(cat, secs)
    if not char or secs == 0 then return end
    if S.wAnchor and not S.wanderRun and not S.rebooking and secs > 0 and cat ~= "idle" and cat ~= "afk" then
        S.wLedger[cat] = (S.wLedger[cat] or 0) + secs
    end
    for _, b in ipairs({ char.total, getDay(), sess }) do
        b.secs = b.secs + secs
        b.cats[cat] = (b.cats[cat] or 0) + secs
    end
    local z = zoneRec()
    z.secs = z.secs + secs
    if cat == "idle" or cat == "afk" then z.idle = z.idle + secs end
    if S.run then
        S.run.secs = (S.run.secs or 0) + secs
        if cat == "combat" then S.run.f = (S.run.f or 0) + secs end
        if cat == "idle" or cat == "afk" then S.run.i = (S.run.i or 0) + secs end
    end
    local key = (cat == "idle" or cat == "afk") and "i" or (cat == "dead") and "de" or (cat == "combat") and "f"
        or TRAVEL[cat] and "tr" or (cat == "recover") and "r" or nil
    if key then
        for _, q in pairs(char.active) do q[key] = (q[key] or 0) + secs end
    end
end
ns.add = add

---------------------------------------------------------------------------------------------------
-- idle: seconds without input wait in "pending"; after IDLE_AFTER seconds they all become idle
local function flushPending(asIdle)
    for cat, secs in pairs(S.pending) do add(asIdle and "idle" or cat, secs) end
    S.pending = {}; S.pendingSecs = 0
end

local function endIdle()
    if S.idleRun and S.gap then
        if S.gap.secs >= GAP_MIN then
            char.gaps[#char.gaps + 1] = S.gap
            cap(char.gaps, KEEP_GAPS)
        end
    end
    S.idleRun = false; S.gap = nil
end

local function count(cat, secs, input)
    if cat == "afk" then
        if not S.idleRun then flushPending(S.pendingSecs >= idleAfter()) end
        endIdle()
        add("afk", secs)
    elseif input or NO_INPUT_NEEDED[cat] then
        flushPending(false)
        endIdle()
        add(cat, secs)
    elseif S.idleRun then
        add("idle", secs)
        S.gap.secs = S.gap.secs + secs
    else
        S.pending[cat] = (S.pending[cat] or 0) + secs
        S.pendingSecs = S.pendingSecs + secs
        if S.pendingSecs >= idleAfter() then
            S.gap = { w = wall() - S.pendingSecs, secs = S.pendingSecs, z = S.zone, l = playerLevel() }
            flushPending(true)
            S.idleRun = true
        end
    end
end

---------------------------------------------------------------------------------------------------
-- what is the player doing this second?
local function moving()
    local sp = num(try(GetUnitSpeed, "player"))
    if sp and sp > 0 then return true end
    return yes(try(IsPlayerMoving))
end

local function lowHealthOrMana()
    local h, hm = num(try(UnitHealth, "player")), num(try(UnitHealthMax, "player"))
    if h and hm and hm > 0 and h / hm < 0.95 then return true end
    local m, mm = num(try(UnitPower, "player", 0)), num(try(UnitPowerMax, "player", 0))
    if m and mm and mm > 0 and m / mm < 0.95 then return true end
    return false
end

local function shown(frame) return type(frame) == "table" and yes(try(frame.IsShown, frame)) end

local function position()
    local y, x, _, inst = try(UnitPosition, "player")
    y, x = num(y), num(x)
    if x and y then return x, y, num(inst) or 0 end
end

local function setOpen(w, on)
    S.open[w] = on or nil
    if not on then S.openInfo[w] = nil return end
    if S.openInfo[w] then return end        -- (the next page of the same talk)
    local x, y, inst = position()
    S.openInfo[w] = { x = x, y = y, inst = inst }
end

-- (1.5.52) The game's "closed" event can be missed; the time after it then all counted as mailbox (vendor, ...).
-- So a window also counts as closed when the game's own frame for it was seen and is gone, or when you are away
-- from where it opened.
local function stillOpen(w)
    if not S.open[w] then return false end
    local info, frames = S.openInfo[w], WINDOW_FRAMES[w]
    if not (info and frames) then return true end
    local onShow = false
    for _, name in ipairs(frames) do if shown(_G[name]) then onShow = true end end
    if onShow then info.seen = true end
    local gone = info.seen and not onShow
    if not gone and info.x then
        local x, y, inst = position()
        if x and (inst ~= info.inst or math.sqrt((x - info.x) ^ 2 + (y - info.y) ^ 2) > WINDOW_REACH) then gone = true end
    end
    if gone then setOpen(w, nil) end
    return not gone
end

local function classify(t)
    if yes(try(UnitIsAFK, "player")) then return "afk" end
    if yes(try(UnitOnTaxi, "player")) then return "flight" end
    if yes(try(UnitIsDeadOrGhost, "player")) then return "dead" end
    if S.inCombat or yes(try(UnitAffectingCombat, "player")) then return "combat" end
    for _, k in ipairs(WINDOW_ORDER) do if stillOpen(k) then return k end end
    if S.gatherUntil > t then return "gather" end
    local mov = moving()
    local _, itype = try(IsInInstance)
    local inDungeon = (clean(itype) == "party" or clean(itype) == "raid")
    if not mov and (S.eatUntil > t or (not yes(try(IsResting)) and lowHealthOrMana())) then return "recover" end
    if mov then
        if inDungeon then return "dungeon" end
        if yes(try(IsMounted)) then return "ride" end
        return "walk"
    end
    if shown(_G.WorldMapFrame) then return "map" end
    if inDungeon then return "dungeon" end
    if yes(try(IsResting)) then return "town" end
    return "other"
end
ns.classify = classify

-- any sign of a person at the keys this second
local function sawInput(t)
    local input = false
    local x, y = try(GetCursorPosition)
    x, y = num(x), num(y)
    if x and y then
        if S.cursorX and (math.abs(x - S.cursorX) > 1 or math.abs(y - S.cursorY) > 1) then input = true end
        S.cursorX, S.cursorY = x, y
    end
    local f = num(try(GetPlayerFacing))
    if f then
        if S.facing and math.abs(f - S.facing) > 0.01 then input = true end
        S.facing = f
    end
    if moving() then input = true end
    if S.castUntil > t then input = true end
    if S.lastInput > (S.last or t) - 1.5 then input = true end
    return input
end

---------------------------------------------------------------------------------------------------
-- quests
local function questInfo(id)
    local title = str(try(C_QuestLog and C_QuestLog.GetTitleForQuestID, id))
    local lvl
    local idx = num(try(C_QuestLog and C_QuestLog.GetLogIndexForQuestID, id))
    if idx then
        local info = try(C_QuestLog.GetInfo, idx)
        if type(info) == "table" then
            lvl = num(clean(info.level))
            title = title or str(clean(info.title))
        end
    end
    return title or ("Quest " .. tostring(id)), lvl
end

local function questDone(id)
    local c = try(C_QuestLog and C_QuestLog.IsComplete, id)
    if c == nil then c = try(C_QuestLog and C_QuestLog.ReadyForTurnIn, id) end
    return yes(c)
end

local function newQuest(id, partial)
    if char.active[id] then return char.active[id] end
    local title, lvl = questInfo(id)
    local q = { id = id, t = title, ql = lvl, pl = playerLevel(), z = S.zone, a = char.clock, aw = wall(), part = partial or nil }
    char.active[id] = q
    return q
end

local function logQuestIDs()
    local ids = {}
    local n = num(try(C_QuestLog and C_QuestLog.GetNumQuestLogEntries)) or 0
    for i = 1, n do
        local info = try(C_QuestLog.GetInfo, i)
        if type(info) == "table" and not yes(info.isHeader) then
            local id = num(clean(info.questID))
            if id and id > 0 then ids[id] = true end
        end
    end
    return ids, n
end

local function scanLog()
    local ids, n = logQuestIDs()
    if n == 0 then return end
    for id in pairs(ids) do newQuest(id, true) end
    for id in pairs(char.active) do if not ids[id] then char.active[id] = nil end end
end

local function checkComplete()
    for id, q in pairs(char.active) do
        if not q.c and questDone(id) then q.c = char.clock end
    end
end

local function finishQuest(id, abandoned, xp, money)
    local q = char.active[id]
    if not q then return end
    char.active[id] = nil
    q.d = char.clock; q.dw = wall(); q.dl = playerLevel()
    if abandoned then q.ab = true else
        q.xp = num(xp); q.m = num(money)
        if not q.c then q.c = q.d end
        bump("q", 1)
    end
    char.done[#char.done + 1] = q
    cap(char.done, KEEP_DONE)
end
ns.finishQuest = finishQuest

---------------------------------------------------------------------------------------------------
-- deaths, dungeons, sessions
local function onDeath()
    if S.death then return end
    local tgt = str(try(UnitName, "target"))
    if tgt and not yes(try(UnitCanAttack, "player", "target")) then tgt = nil end
    local _, itype = try(IsInInstance)
    local inst = (clean(itype) == "party" or clean(itype) == "raid") and str(try(GetInstanceInfo)) or nil
    S.death = { w = wall(), c = char.clock, z = S.zone, l = playerLevel(), by = tgt, inst = inst }
    char.deaths[#char.deaths + 1] = S.death
    cap(char.deaths, KEEP_DEATHS)
    bump("deaths", 1)
    zoneRec().deaths = zoneRec().deaths + 1
    for _, q in pairs(char.active) do q.dn = (q.dn or 0) + 1 end
    if S.run then S.run.deaths = (S.run.deaths or 0) + 1 end
end

local function checkAlive()
    if S.death and not yes(try(UnitIsDeadOrGhost, "player")) then
        S.death.dur = char.clock - S.death.c
        S.death = nil
    end
end

local function checkDungeon()
    local _, itype = try(IsInInstance)
    itype = clean(itype)
    local inside = itype == "party" or itype == "raid"
    if inside and not S.run then
        local name = str(try(GetInstanceInfo)) or zoneName()
        S.run = { n = name, w = wall(), secs = 0, deaths = 0, f = 0, i = 0, l = playerLevel() }
        char.runs[#char.runs + 1] = S.run
        cap(char.runs, KEEP_RUNS)
    elseif not inside and S.run then
        S.run = nil
    end
end

local function onZone()
    local z = zoneName()
    if z ~= S.zone then
        S.zone = z
        zoneRec(z).entries = zoneRec(z).entries + 1
    end
    checkDungeon()
end

local function initDB()
    local g = _G[DB_NAME]
    if type(g) ~= "table" then g = {}; _G[DB_NAME] = g end
    db = g
    db.version = 1
    db.chars = db.chars or {}
    local k = charKey()
    -- realm name known now, data still under "Name-?": move it over
    local unknown = (str(try(UnitName, "player")) or "?") .. "-?"
    if k ~= unknown and type(db.chars[unknown]) == "table" and db.chars[k] == nil then
        db.chars[k] = db.chars[unknown]; db.chars[unknown] = nil
    end
    ns.key = k
    local c = db.chars[k]
    if type(c) ~= "table" then c = { since = wall() }; db.chars[k] = c end
    c.clock = c.clock or 0
    c.total = c.total or newBucket()
    c.days = c.days or {}
    c.sessions = c.sessions or {}
    c.zones = c.zones or {}
    c.active = c.active or {}
    c.done = c.done or {}
    c.deaths = c.deaths or {}
    c.gaps = c.gaps or {}
    c.runs = c.runs or {}
    c.levels = c.levels or {}
    char = c
    -- a /reload or a short break continues the session
    local last = c.sessions[#c.sessions]
    if last and last.last and wall() - last.last < 600 then sess = last
    else
        sess = newBucket(); sess.w = wall(); sess.l0 = playerLevel()
        c.sessions[#c.sessions + 1] = sess
        cap(c.sessions, KEEP_SESSIONS)
    end
    sess.last = wall()
    local lvl = playerLevel()
    if lvl > 0 and not c.levels[lvl] then c.levels[lvl] = { c = c.clock, w = wall(), seen = true } end
    -- a death or dungeon left open by a /reload
    local d = c.deaths[#c.deaths]
    if d and not d.dur and yes(try(UnitIsDeadOrGhost, "player")) then S.death = d end
    local r = c.runs[#c.runs]
    local _, itype = try(IsInInstance)
    if r and (clean(itype) == "party" or clean(itype) == "raid") and r.n == (str(try(GetInstanceInfo)) or zoneName()) and wall() - (r.w + (r.secs or 0)) < 900 then S.run = r end
    getDay()
end
ns.initDB = initDB

---------------------------------------------------------------------------------------------------
-- wandering: moving around a small area for a long time without doing anything is idle too.
-- "Doing something" = fighting, casting, looting, a window with an NPC, quest events, own chat, the map.
local NO_WANDER = { combat = true, flight = true, dead = true, gather = true, craft = true, loading = true, afk = true,
    loot = true, vendor = true, bank = true, mail = true, ah = true, trainer = true, npc = true, map = true }

local function endWander()
    if S.wanderRun and S.wgap and S.wgap.secs >= GAP_MIN then
        char.gaps[#char.gaps + 1] = S.wgap
        cap(char.gaps, KEEP_GAPS)
    end
    S.wanderRun = false; S.wgap = nil
end

local function resetWander(x, y, inst, t)
    endWander()
    if x then S.wAnchor = { x, y, inst }; S.wStart = t else S.wAnchor = nil end
    S.wLedger = {}
end
ns.resetWander = resetWander

-- true when this second is wandering idle
local function checkWander(t, cat)
    if NO_WANDER[cat] or S.lastAct > t - 1.5 then resetWander(nil); return false end
    local x, y, inst = position()
    if not x then resetWander(nil); return false end
    local a = S.wAnchor
    if not a or a[3] ~= inst or math.sqrt((x - a[1]) ^ 2 + (y - a[2]) ^ 2) > WANDER_RADIUS then
        resetWander(x, y, inst, t); return false
    end
    if S.wanderRun then return true end
    if t - S.wStart < wanderAfter() then return false end
    -- book the time since it started as idle
    S.rebooking = true
    local moved = 0
    for c, secs in pairs(S.wLedger) do add(c, -secs); add("idle", secs); moved = moved + secs end
    S.rebooking = false
    S.wLedger = {}
    if S.idleRun then endIdle() end
    local pend = S.pendingSecs
    flushPending(true)
    bump("wander", moved + pend)
    S.wanderRun = true
    S.wgap = { w = wall() - (moved + pend), secs = moved + pend, z = S.zone, l = playerLevel(), wander = true }
    return true
end

---------------------------------------------------------------------------------------------------
-- the one-second step
local function tick()
    if not char then return end
    local t = now()
    local dt = S.last and (t - S.last) or 1
    if dt <= 0 then return end
    local extra = 0
    if dt > 2.5 then
        if dt < 600 then extra = dt - 1 end   -- the game stood still: a loading screen (or a freeze)
        dt = 1
    end
    local input = sawInput(t)
    S.last = t
    char.clock = char.clock + dt + extra
    if extra > 0 then
        flushPending(false); endIdle()
        add("loading", extra)
    end
    local cat = classify(t)
    if cat == "recover" and S.eatUntil > t then input = true end   -- eating/drinking needs no keys
    if checkWander(t, cat) then
        flushPending(true)
        add("idle", dt)
        bump("wander", dt)
        S.wgap.secs = S.wgap.secs + dt
    else
        count(cat, dt, input)
    end
    if cat ~= "idle" then S.lastCat = cat end
    sess.last = wall()
    S.ticks = S.ticks + 1
    if S.ticks % 3 == 0 then checkComplete(); checkAlive() end
    local r = yes(try(IsResting))
    if r and S.wasResting == false then bump("towns", 1) end
    S.wasResting = r
end
ns.tick = tick

---------------------------------------------------------------------------------------------------
-- events
local f = CreateFrame("Frame")
ns.frame = f
local function reg(e) pcall(f.RegisterEvent, f, e) end
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_LOGOUT", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_MONEY", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED",
    "QUEST_LOG_UPDATE", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_SENT", "PLAYER_TARGET_CHANGED",
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_GUILD",
    "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL", "CHAT_MSG_RAID", "BAG_UPDATE_DELAYED",
    "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" }) do reg(e) end
for e in pairs(WINDOW_EVENTS) do reg(e) end

local function spellName(id)
    id = num(id)
    if not id then return end
    local n = str(try(C_Spell and C_Spell.GetSpellName, id))
    if not n then n = str(try(GetSpellInfo, id)) end
    return n and n:lower()
end

local function xpUpdate()
    local cur, max = num(try(UnitXP, "player")), num(try(UnitXPMax, "player"))
    if not cur or not max then return end
    if S.lastXP then
        local d
        if cur >= S.lastXP then d = cur - S.lastXP else d = (S.lastMax or 0) - S.lastXP + cur end
        if d > 0 then bump("xp", d) end
    end
    S.lastXP, S.lastMax = cur, max
end

local function moneyUpdate()
    local m = num(try(GetMoney))
    if not m then return end
    if S.lastMoney then
        local d = m - S.lastMoney
        if d > 0 then bump("gin", d) elseif d < 0 then bump("gout", -d) end
    end
    S.lastMoney = m
end

local MINE_CHAT = { CHAT_MSG_SAY = true, CHAT_MSG_YELL = true, CHAT_MSG_PARTY = true, CHAT_MSG_PARTY_LEADER = true,
    CHAT_MSG_GUILD = true, CHAT_MSG_CHANNEL = true, CHAT_MSG_RAID = true, CHAT_MSG_WHISPER_INFORM = true }
-- events that happen without the player doing anything
local NOT_INPUT = { QUEST_LOG_UPDATE = true, BAG_UPDATE_DELAYED = true, PLAYER_XP_UPDATE = true, PLAYER_MONEY = true,
    QUEST_REMOVED = true, PLAYER_LOGOUT = true, PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true,
    PLAYER_LEVEL_UP = true, PLAYER_DEAD = true, PLAYER_INTERACTION_MANAGER_FRAME_HIDE = true }

local function isInput(event, a1, guid)
    if NOT_INPUT[event] then return false end
    if event:find("^UNIT_SPELLCAST") then return a1 == "player" end
    if MINE_CHAT[event] then
        if event == "CHAT_MSG_WHISPER_INFORM" then return true end
        local me = str(try(UnitGUID, "player"))
        return me ~= nil and str(guid) == me
    end
    return true
end

f:SetScript("OnEvent", guard(function(_, event, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12)
    if event == "PLAYER_LOGIN" then
        initDB()
        S.zone = zoneName()
        if zoneRec().entries == 0 then zoneRec().entries = 1 end
        S.lastXP, S.lastMax = num(try(UnitXP, "player")), num(try(UnitXPMax, "player"))
        S.lastMoney = num(try(GetMoney))
        S.inCombat = yes(try(UnitAffectingCombat, "player"))
        S.lastInput = now()
        scanLog()
        checkDungeon()
        if C_Timer and C_Timer.NewTicker then ns.ticker = C_Timer.NewTicker(1, guard(tick)) end
        return
    end
    if not char then return end
    if isInput(event, a1, a12) then
        S.lastInput = now()
        if event ~= "PLAYER_TARGET_CHANGED" then S.lastAct = now() end   -- doing something (not just looking around)
    end
    if event == "PLAYER_LOGOUT" then
        flushPending(S.pendingSecs >= idleAfter()); endIdle(); endWander()
        sess.last = wall()
        guard(function() db.lastReport = ns.PlainReport() end)()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        onZone()
        if event == "PLAYER_ENTERING_WORLD" then S.open, S.openInfo = {}, {} end
    elseif event == "PLAYER_REGEN_DISABLED" then
        S.inCombat = true; S.fightStart = char.clock
        bump("fights", 1)
    elseif event == "PLAYER_REGEN_ENABLED" then
        S.inCombat = false
        if S.fightStart then bump("fsecs", char.clock - S.fightStart) end
        S.fightStart = nil
    elseif event == "PLAYER_DEAD" then
        onDeath()
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        checkAlive()
    elseif event == "PLAYER_XP_UPDATE" then
        xpUpdate()
    elseif event == "PLAYER_LEVEL_UP" then
        local l = num(a1)
        if l then char.levels[l] = { c = char.clock, w = wall() } end
    elseif event == "PLAYER_MONEY" then
        moneyUpdate()
    elseif event == "QUEST_ACCEPTED" then
        local id = num(a2) or num(a1)   -- (questID) on new clients, (logIndex, questID) on old ones
        if id and id > 0 then local q = newQuest(id, false); q.part = nil end
    elseif event == "QUEST_TURNED_IN" then
        local id = num(a1)
        if id then
            S.removed[id] = nil
            if num(a2) then bump("xpq", num(a2)) end
            finishQuest(id, false, a2, a3)
        end
    elseif event == "QUEST_REMOVED" then
        local id = num(a1)
        if id and char.active[id] then
            S.removed[id] = true
            -- turned in or abandoned? QUEST_TURNED_IN may come just after this
            local function later() if S.removed[id] then S.removed[id] = nil; finishQuest(id, true) end end
            if C_Timer and C_Timer.After then C_Timer.After(2, guard(later)) else later() end
        end
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        if a1 == "player" then
            local n = spellName(a3)
            S.castUntil = now() + 30
            if n and GATHER[n] then S.gatherUntil = now() + 30 end
        end
    elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if a1 == "player" then S.castUntil = 0; if S.gatherUntil > now() then S.gatherUntil = now() + 2 end end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if a1 == "player" then
            local n = spellName(a3)
            if n and EAT[n] then S.eatUntil = now() + 30 end
            if n == "hearthstone" then bump("hearth", 1) end
        end
    elseif WINDOW_EVENTS[event] then
        local w = WINDOW_EVENTS[event]
        setOpen(w[1], w[2])
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        local w = INTERACTION[num(a1) or -1]
        if w then setOpen(w, nil) end
    end
end))

---------------------------------------------------------------------------------------------------
-- report
local function fmt(s)
    s = math.floor((s or 0) + 0.5)
    if s >= 3600 then return string.format("%dh %02dm", math.floor(s / 3600), math.floor(s % 3600 / 60)) end
    if s >= 60 then return string.format("%dm %02ds", math.floor(s / 60), s % 60) end
    return s .. "s"
end
ns.fmt = fmt
local function pct(a, b) if not b or b <= 0 then return "0%" end return string.format("%d%%", math.floor(a * 100 / b + 0.5)) end
local function clock(w) return str(try(date, "%d %b %H:%M", w)) or "?" end
local function money(c)
    c = math.floor(c or 0)
    local g, s = math.floor(c / 10000), math.floor(c % 10000 / 100)
    if g > 0 then return string.format("%dg %ds", g, s) end
    return string.format("%ds %dc", s, c % 100)
end
local function median(list)
    if #list == 0 then return nil end
    table.sort(list)
    local m = math.floor((#list + 1) / 2)
    if #list % 2 == 0 then return (list[m] + list[m + 1]) / 2 end
    return list[m]
end

local GOLD, GREY, WHITE, RED, GREEN, BLUE = "|cffffd200", "|cff9d9d9d", "|cffffffff", "|cffff6060", "|cff60ff60", "|cff80c0ff"
local function col(c, s) return c .. s .. "|r" end

local PERIODS = { { "session", "This session" }, { "today", "Today" }, { "week", "Last 7 days" }, { "all", "All time" } }
ns.PERIODS = PERIODS

-- the bucket and start time of a period
local function period(p)
    if p == "session" then return sess, sess.w or 0 end
    local tt = try(date, "*t")
    local midnight = wall()
    if type(tt) == "table" then midnight = wall() - ((tt.hour or 0) * 3600 + (tt.min or 0) * 60 + (tt.sec or 0)) end
    if p == "today" then return getDay(), midnight end
    if p == "week" then
        local b = newBucket()
        for i = 0, 6 do
            local k = str(try(date, "%Y-%m-%d", midnight - i * 86400 + 43200))
            local d = k and char.days[k]
            if d then
                for fld, v in pairs(d) do if type(v) == "number" then b[fld] = (b[fld] or 0) + v end end
                for c, v in pairs(d.cats) do b.cats[c] = (b.cats[c] or 0) + v end
            end
        end
        return b, midnight - 6 * 86400
    end
    return char.total, 0
end

local function since(list, from, field)
    local out = {}
    for _, r in ipairs(list) do if (r[field or "w"] or 0) >= from then out[#out + 1] = r end end
    return out
end

local function cat(b, k) return b.cats[k] or 0 end

-- what made things slow, biggest first
local function insights(b, from)
    local total = b.secs
    local out = {}
    local function note(secs, text) if secs and secs > 0 then out[#out + 1] = { secs, text } end end

    local idle = cat(b, "idle")
    local gaps = since(char.gaps, from)
    if S.idleRun and S.gap and S.gap.secs >= GAP_MIN and (S.gap.w or 0) >= from then gaps[#gaps + 1] = S.gap end
    if S.wanderRun and S.wgap and S.wgap.secs >= GAP_MIN and (S.wgap.w or 0) >= from then gaps[#gaps + 1] = S.wgap end
    if idle > 0 then
        local longest
        for _, g in ipairs(gaps) do if not longest or g.secs > longest.secs then longest = g end end
        local t = string.format("Doing nothing: %s (%s of your time) with the game open but no movement, mouse or keys for over %ds at a time.",
            col(WHITE, fmt(idle)), pct(idle, total), idleAfter())
        if #gaps > 0 then
            t = t .. string.format(" %d breaks of %s or longer", #gaps, fmt(GAP_MIN))
            if longest then t = t .. string.format("; the longest was %s in %s (%s)%s", fmt(longest.secs), longest.z or "?", clock(longest.w), longest.wander and ", walking around" or "") end
            t = t .. "."
        end
        local wander = b.wander or 0
        if wander > 0 then
            t = t .. string.format(" %s of it was walking around a small area (within %d yards) for %s or longer without fighting, looting, casting or talking to anyone.",
                fmt(wander), WANDER_RADIUS, fmt(wanderAfter()))
        end
        note(idle, t)
    end
    note(cat(b, "afk"), string.format("AFK: %s (%s) marked away.", col(WHITE, fmt(cat(b, "afk"))), pct(cat(b, "afk"), total)))

    local rec = cat(b, "recover")
    if rec > 0 then
        local per = (b.fights or 0) > 0 and rec / b.fights or nil
        note(rec, string.format("Eating, drinking and waiting for health/mana: %s (%s)%s. Time standing still out of combat while not full.",
            col(WHITE, fmt(rec)), pct(rec, total), per and (", about " .. fmt(per) .. " after every fight") or ""))
    end

    local deaths = since(char.deaths, from)
    local dead = cat(b, "dead")
    if #deaths > 0 or dead > 0 then
        local byZone, worst = {}, nil
        for _, d in ipairs(deaths) do
            local z = d.inst or d.z or "?"
            byZone[z] = (byZone[z] or 0) + 1
            if not worst or byZone[z] > byZone[worst] then worst = z end
        end
        local t
        if #deaths == 0 then
            -- still dead (or running back) from a death before this period started, e.g. before a /reload
            t = string.format("Deaths: none in this time, but %s dead or running back to your body after an earlier death", col(WHITE, fmt(dead)))
        else
            t = string.format("Deaths: %d, costing %s dead or running back to your body", #deaths, col(WHITE, fmt(dead)))
            t = t .. string.format(" (about %s each)", fmt(dead / #deaths))
        end
        if worst and #deaths > 1 then t = t .. string.format("; most in %s (%d)", worst, byZone[worst]) end
        note(math.max(dead, 1), t .. ".")
    end

    -- quests: work time, hand-in delay, slow ones
    local quests, abandoned = {}, {}
    for _, q in ipairs(since(char.done, from, "dw")) do
        if q.ab then abandoned[#abandoned + 1] = q elseif not q.part then quests[#quests + 1] = q end
    end
    -- (1.5.52) A quest's wait isn't time lost: you play on, often with more finished quests in the log. So the waits
    -- are never added up (that gave more hours than were played), and these two notes come last.
    local waits = {}
    for _, q in ipairs(quests) do
        if q.c and q.d and q.d > q.c then waits[#waits + 1] = q.d - q.c end
    end
    if #waits > 0 then
        note(0.2, string.format("Handing in: a typical quest waited %s between finishing its objectives and handing it in (%d quest(s)). You played on in that time, so it isn't time lost.",
            col(WHITE, fmt(median(waits))), #waits))
    end
    if #abandoned > 0 then
        local held = {}
        for _, q in ipairs(abandoned) do held[#held + 1] = (q.d or 0) - (q.a or 0) end
        note(0.1, string.format("Abandoned quests: %d, typically dropped after %s in your log.", #abandoned, fmt(median(held))))
    end

    local foot, mount, fly = cat(b, "walk"), cat(b, "ride"), cat(b, "flight")
    if foot + mount + fly > 0 then
        note(foot + mount + fly, string.format("Travelling: %s (%s): on foot %s, mounted %s, flight paths %s%s.",
            col(WHITE, fmt(foot + mount + fly)), pct(foot + mount + fly, total), fmt(foot), fmt(mount), fmt(fly),
            (b.towns or 0) > 0 and string.format("; %d trips into a town or inn", b.towns) or ""))
    end
    note(cat(b, "map"), string.format("Looking at the map: %s (%s) standing still with the map open.", col(WHITE, fmt(cat(b, "map"))), pct(cat(b, "map"), total)))
    local errands = cat(b, "vendor") + cat(b, "bank") + cat(b, "mail") + cat(b, "ah") + cat(b, "trainer")
    note(errands, string.format("Errands: %s (%s) at vendors %s, bank %s, mail %s, auction house %s, trainers %s.",
        col(WHITE, fmt(errands)), pct(errands, total), fmt(cat(b, "vendor")), fmt(cat(b, "bank")), fmt(cat(b, "mail")), fmt(cat(b, "ah")), fmt(cat(b, "trainer"))))
    note(cat(b, "town"), string.format("In town but not at an NPC: %s (%s).", col(WHITE, fmt(cat(b, "town"))), pct(cat(b, "town"), total)))
    note(cat(b, "loading"), string.format("Loading screens: %s (%s)%s.", col(WHITE, fmt(cat(b, "loading"))), pct(cat(b, "loading"), total),
        (b.hearth or 0) > 0 and string.format(", %d hearthstone uses", b.hearth) or ""))
    note(cat(b, "other"), string.format("Standing around while active (bags, menus, chat): %s (%s).", col(WHITE, fmt(cat(b, "other"))), pct(cat(b, "other"), total)))
    table.sort(out, function(x, y) return x[1] > y[1] end)
    return out, quests, abandoned
end

local function slowQuests(quests)
    local times = {}
    for _, q in ipairs(quests) do times[#times + 1] = q.d - q.a end
    local med = median(times)
    local slow = {}
    if not med then return slow, nil end
    for _, q in ipairs(quests) do
        local t = q.d - q.a
        if t >= 2 * med and t >= 600 then slow[#slow + 1] = q end
    end
    table.sort(slow, function(x, y) return (x.d - x.a) > (y.d - y.a) end)
    return slow, med
end

-- quests worked on at the same time as q: both had at least half of their objective time
-- (accepting to objectives done) together. Their times and deaths overlap, so they are shared.
local function together(q, pool)
    local qa, qc = q.a, q.c or q.d
    if not (qa and qc) or qc <= qa then return 0 end
    local n = 0
    for _, o in ipairs(pool) do
        local oa, oc = o.a, o.c or o.d
        if o ~= q and not o.ab and oa and oc and oc > oa then
            local ov = math.min(qc, oc) - math.max(qa, oa)
            if ov > 0 and ov >= 0.5 * (qc - qa) and ov >= 0.5 * (oc - oa) then n = n + 1 end
        end
    end
    return n
end
ns.together = together

local function whySlow(q, pool)
    local bits = {}
    local t = q.d - q.a
    if (q.i or 0) >= 60 then bits[#bits + 1] = "idle " .. fmt(q.i) end
    if (q.dn or 0) > 0 then bits[#bits + 1] = string.format("%d death%s (%s dead)", q.dn, q.dn > 1 and "s" or "", fmt(q.de or 0)) end
    if (q.tr or 0) >= 60 then bits[#bits + 1] = "travelling " .. fmt(q.tr) end
    if (q.f or 0) >= 60 then bits[#bits + 1] = "fighting " .. fmt(q.f) end
    if (q.r or 0) >= 60 then bits[#bits + 1] = "eating/drinking " .. fmt(q.r) end
    if q.ql and q.pl and q.ql > q.pl + 1 then bits[#bits + 1] = string.format("quest was %d levels above you", q.ql - q.pl) end
    if q.c and q.d - q.c >= 300 then bits[#bits + 1] = "handed in " .. fmt(q.d - q.c) .. " after finishing" end
    local n = pool and together(q, pool) or 0
    local also = n > 0 and string.format(" Done at the same time as %d other quest%s, so this time is shared with them.", n, n > 1 and "s" or "") or ""
    if #bits == 0 then return also end
    return " Of the " .. fmt(t) .. ": " .. table.concat(bits, ", ") .. "." .. also
end

function ns.Report(p)
    p = p or "session"
    local L = {}
    local function line(s) L[#L + 1] = s or "" end
    local function head(s) line(""); line(col(GOLD, s)) end
    if not char then return { "Play time tracking starts when you log in." } end
    local b, from = period(p)
    local pname = "?"
    for _, x in ipairs(PERIODS) do if x[1] == p then pname = x[2] end end
    local total = b.secs or 0
    line(col(GOLD, string.format("%s: %s played", pname, fmt(total))) .. col(GREY, string.format("   (tracking since %s)", clock(char.since or 0))))
    local busy = total - cat(b, "idle") - cat(b, "afk")
    local xph = busy > 0 and (b.xp or 0) * 3600 / busy or 0
    line(string.format("Active %s (%s), idle and AFK %s.   XP: %d (%d an hour while active, %s from quests).",
        fmt(busy), pct(busy, total), fmt(total - busy), b.xp or 0, math.floor(xph + 0.5), pct(math.min(b.xpq or 0, b.xp or 0), b.xp or 0)))
    local allBusy = char.total.secs - cat(char.total, "idle") - cat(char.total, "afk")
    if p ~= "all" and allBusy > 600 and busy > 300 and busy < allBusy * 0.9 then
        local avg = (char.total.xp or 0) * 3600 / allBusy
        if avg > 0 then
            line(string.format("Your usual pace is %d XP an hour: this is %s%s|r.", math.floor(avg + 0.5),
                xph >= avg and GREEN or RED, pct(xph, avg) .. " of that"))
        end
    end
    line(string.format("Quests handed in: %d.   Fights: %d (average %s).   Deaths: %d.   Gold: +%s / -%s.",
        b.q or 0, b.fights or 0, fmt((b.fights or 0) > 0 and (b.fsecs or 0) / b.fights or 0), b.deaths or 0, money(b.gin), money(b.gout)))
    if S.pendingSecs > 0 then line(col(GREY, "(the last " .. fmt(S.pendingSecs) .. " without input are counted once you move again, or as idle)")) end

    head("Where your time goes")
    local rows = {}
    for _, c in ipairs(CATS) do if cat(b, c[1]) > 0 then rows[#rows + 1] = c end end
    table.sort(rows, function(x, y) return cat(b, x[1]) > cat(b, y[1]) end)
    for _, c in ipairs(rows) do
        local v = cat(b, c[1])
        local bar = string.rep("||", math.floor(v * 40 / math.max(total, 1) + 0.5))
        local cc = (c[1] == "idle" or c[1] == "afk") and RED or (c[1] == "dead") and RED or BLUE
        line(string.format("%s  %s  %s %s", col(WHITE, string.format("%-5s", pct(v, total))), string.format("%-9s", fmt(v)), c[2], col(cc, bar)))
    end
    if #rows == 0 then line(col(GREY, "Nothing recorded yet.")) end

    local found, quests, abandoned = insights(b, from)
    head("What slows you down (biggest first)")
    for i, x in ipairs(found) do line(string.format("%d. %s", i, x[2])) end
    if #found == 0 then line(col(GREY, "Not enough play recorded yet.")) end

    head("Quests")
    local slow, med = slowQuests(quests)
    if #quests == 0 then
        line(col(GREY, "No quests accepted and handed in during this time yet (quests already in your log when tracking started are left out of the times)."))
    else
        local work, back, n = 0, 0, 0
        local fastest, slowest
        for _, q in ipairs(quests) do
            local t = q.d - q.a
            if q.c then work = work + (q.c - q.a); back = back + (q.d - q.c); n = n + 1 end
            if not fastest or t < fastest.d - fastest.a then fastest = q end
            if not slowest or t > slowest.d - slowest.a then slowest = q end
        end
        line(string.format("%d quests from accepting to handing in: typical (middle) quest %s; objectives take %s on average, handing in %s.",
            #quests, fmt(med), fmt(n > 0 and work / n or 0), fmt(n > 0 and back / n or 0)))
        line(string.format("Fastest: %s (%s).   Slowest: %s (%s).", fastest.t, fmt(fastest.d - fastest.a), slowest.t, fmt(slowest.d - slowest.a)))
        if #slow > 0 then
            local pool = {}
            for _, q in ipairs(char.done) do if not q.ab then pool[#pool + 1] = q end end
            for _, q in pairs(char.active) do if q.c then pool[#pool + 1] = q end end
            line(col(WHITE, "Quests that took more than twice your typical quest:"))
            for i = 1, math.min(#slow, 10) do
                local q = slow[i]
                line(string.format("- %s%s: %s.%s", q.t, q.ql and (" (level " .. q.ql .. ")") or "", fmt(q.d - q.a), whySlow(q, pool)))
            end
        end
        if #abandoned > 0 then
            local names = {}
            for i = math.max(1, #abandoned - 4), #abandoned do names[#names + 1] = abandoned[i].t end
            line("Abandoned: " .. table.concat(names, ", ") .. ".")
        end
        line(col(WHITE, "Last quests handed in:"))
        for i = #quests, math.max(1, #quests - 7), -1 do
            local q = quests[i]
            line(string.format("- %s: %s%s", q.t, fmt(q.d - q.a), q.xp and q.xp > 0 and (", " .. q.xp .. " XP") or ""))
        end
    end
    local open = 0
    for _ in pairs(char.active) do open = open + 1 end
    if open > 0 then
        local oldest
        for _, q in pairs(char.active) do if not q.part and (not oldest or q.a < oldest.a) then oldest = q end end
        line(string.format("In your log now: %d quest(s)%s.", open, oldest and string.format("; oldest tracked: %s, accepted %s of play ago", oldest.t, fmt(char.clock - oldest.a)) or ""))
    end

    local deaths = since(char.deaths, from)
    if #deaths > 0 then
        head("Deaths")
        for i = #deaths, math.max(1, #deaths - 7), -1 do
            local d = deaths[i]
            line(string.format("- %s, level %d, %s%s%s", clock(d.w), d.l or 0, d.inst or d.z or "?",
                d.by and (", fighting " .. d.by) or "", d.dur and (", back up after " .. fmt(d.dur)) or ", still dead"))
        end
    end

    local runs = since(char.runs, from)
    if #runs > 0 then
        head("Dungeons")
        for i = #runs, math.max(1, #runs - 5), -1 do
            local r = runs[i]
            line(string.format("- %s (%s): %s, fighting %s, idle %s, %d deaths", r.n or "?", clock(r.w), fmt(r.secs), fmt(r.f), fmt(r.i), r.deaths or 0))
        end
    end

    -- time per level (online time between level-ups seen by the tracker)
    local lv = {}
    for l, r in pairs(char.levels) do if type(r) == "table" and char.levels[l + 1] and not r.seen then lv[#lv + 1] = l end end
    table.sort(lv)
    if #lv > 0 then
        head("Time per level")
        local parts = {}
        for i = math.max(1, #lv - 9), #lv do
            local l = lv[i]
            parts[#parts + 1] = string.format("%d>%d %s", l, l + 1, fmt(char.levels[l + 1].c - char.levels[l].c))
        end
        line(table.concat(parts, "   "))
    end

    if p ~= "session" then
        head("Zones")
        local zs = {}
        for z, r in pairs(char.zones) do if r.secs > 0 then zs[#zs + 1] = z end end
        table.sort(zs, function(x, y) return char.zones[x].secs > char.zones[y].secs end)
        for i = 1, math.min(#zs, 10) do
            local r = char.zones[zs[i]]
            line(string.format("- %s: %s, idle %s, %d deaths, entered %d times", zs[i], fmt(r.secs), pct(r.idle, r.secs), r.deaths or 0, r.entries or 0))
        end
        line(col(GREY, "(zones are counted over all time)"))

        head("Days")
        local keys = {}
        for k in pairs(char.days) do keys[#keys + 1] = k end
        table.sort(keys)
        for i = #keys, math.max(1, #keys - 6), -1 do
            local d = char.days[keys[i]]
            local act = d.secs - cat(d, "idle") - cat(d, "afk")
            line(string.format("- %s: %s played, idle %s, %d XP an hour, %d quests, %d deaths", keys[i], fmt(d.secs),
                pct(d.secs - act, d.secs), act > 0 and math.floor(d.xp * 3600 / act + 0.5) or 0, d.q or 0, d.deaths or 0))
        end
    end
    line("")
    line(col(GREY, "Idle = no movement, mouse or keys for " .. idleAfter() .. " s, or walking around within " .. WANDER_RADIUS .. " yards for " .. wanderAfter() .. " s without doing anything (taxi, fights, casting and loading never count). Change with /playtime idle <seconds> and /playtime wander <seconds>."))
    return L
end

function ns.PlainReport()
    local out = { "Emberwake PlayTime " .. VERSION .. " report, " .. (str(try(date, "%Y-%m-%d %H:%M")) or "?") .. ", " .. shownName(ns.key or charKey()) }
    for _, p in ipairs({ "session", "today", "all" }) do
        out[#out + 1] = ""
        for _, l in ipairs(ns.Report(p)) do
            out[#out + 1] = (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("||", "|"))
        end
    end
    return table.concat(out, "\n")
end

---------------------------------------------------------------------------------------------------
-- window
local function thousands(n) return (tostring(math.floor(n)):reverse():gsub("(%d%d%d)(%d)", "%1,%2"):gsub("(%d%d%d)(%d)", "%1,%2"):reverse()) end

-- What the window shows, as data: the same figures as ns.Report, cut into tiles, bars and tables.
--   { tiles = { { figure, words }, ... }, note = text or nil, sections = { { title =, kind =, ... }, ... } }
--   kind "bars":  rows = { { name, time, length (0-1, the biggest is 1), share as text, bad }, ... }
--   kind "facts": rows = { { what, text }, ... }
--   kind "table": columns = { { heading, x, width, align }, ... }, rows = { { text, ... }, ... }
--   kind "text":  text
function ns.Page(p)
    if not char then return { tiles = {}, sections = {}, note = "Play time tracking starts when you log in." } end
    local b, from = period(p)
    local total = b.secs or 0
    local away = cat(b, "idle") + cat(b, "afk")
    local busy = total - away
    local xph = busy > 0 and math.floor((b.xp or 0) * 3600 / busy + 0.5) or 0
    local page = { sections = {} }
    local function add(section) page.sections[#page.sections + 1] = section end
    local gold = (b.gin or 0) - (b.gout or 0)
    page.tiles = {
        { fmt(total), "Played" },
        { pct(busy, total), "Active" },
        { thousands(xph), "XP an hour" },
        { tostring(b.q or 0), "Quests done" },
        { tostring(b.deaths or 0), (b.deaths or 0) == 1 and "Death" or "Deaths" },
        { (gold < 0 and "-" or "+") .. money(math.abs(gold)), "Gold" },
    }
    local note = {}
    local allBusy = char.total.secs - cat(char.total, "idle") - cat(char.total, "afk")
    if p ~= "all" and allBusy > 600 and busy > 300 and busy < allBusy * 0.9 then
        local avg = (char.total.xp or 0) * 3600 / allBusy
        if avg > 0 then
            note[#note + 1] = string.format("%s of your usual pace (%d XP an hour).", col(xph >= avg and GREEN or RED, pct(xph, avg)), math.floor(avg + 0.5))
        end
    end
    note[#note + 1] = string.format("%d fights, %s on average.", b.fights or 0, fmt((b.fights or 0) > 0 and (b.fsecs or 0) / b.fights or 0))
    if S.pendingSecs > 0 then note[#note + 1] = "The last " .. fmt(S.pendingSecs) .. " without input are not counted yet." end
    page.note = table.concat(note, "  ")

    local rows = {}
    for _, c in ipairs(CATS) do
        local v = cat(b, c[1])
        if v > 0 then rows[#rows + 1] = { c[2], fmt(v), v, v * 200 < total and "<1%" or pct(v, total), c[1] == "idle" or c[1] == "afk" or c[1] == "dead", v = v } end
    end
    table.sort(rows, function(x, y) return x.v > y.v end)
    for i = #rows, 1, -1 do rows[i][3] = rows[i].v / rows[1].v end
    add({ title = "Where your time goes", kind = "bars", rows = rows, empty = "Nothing recorded yet." })

    local found, quests, abandoned = insights(b, from)
    rows = {}
    for i, x in ipairs(found) do
        local what, text = x[2]:match("^([^:]-):%s*(.+)$")
        rows[i] = { what or "", (text or x[2]):gsub("^%l", string.upper) }
    end
    add({ title = "What slows you down, biggest first", kind = "facts", rows = rows, empty = "Not enough play recorded yet." })

    local slow, med = slowQuests(quests)
    if #quests == 0 then
        add({ title = "Quests", kind = "text",
            text = "No quests accepted and handed in during this time yet. (Quests already in your log when tracking started are left out.)" })
    else
        local work, back, n = 0, 0, 0
        for _, q in ipairs(quests) do if q.c then work = work + (q.c - q.a); back = back + (q.d - q.c); n = n + 1 end end
        add({ title = "Quests", kind = "facts", rows = {
            { "Typical quest", string.format("%s from accepting to handing in (%d quests).", fmt(med), #quests) },
            { "On average", string.format("%s for the objectives, then %s until you handed in.", fmt(n > 0 and work / n or 0), fmt(n > 0 and back / n or 0)) },
        } })
        if #slow > 0 then
            local pool = {}
            for _, q in ipairs(char.done) do if not q.ab then pool[#pool + 1] = q end end
            for _, q in pairs(char.active) do if q.c then pool[#pool + 1] = q end end
            rows = {}
            for i = 1, math.min(#slow, 10) do
                local q = slow[i]
                local why = whySlow(q, pool):gsub("^%s*Of the [^:]*: ", ""):gsub("^%s+", ""):gsub("^%l", string.upper)
                rows[i] = { (q.ql and ("[" .. q.ql .. "] ") or "") .. (q.t or "?"), fmt(q.d - q.a), why }
            end
            add({ title = "Slowest quests (more than twice the typical one)", kind = "table", rows = rows,
                columns = { { "Quest", 0, 220 }, { "Time", 226, 66, "RIGHT" }, { "Where the time went", 308, 332 } } })
        end
        rows = {}
        for i = #quests, math.max(1, #quests - 7), -1 do
            local q = quests[i]
            rows[#rows + 1] = { (q.ql and ("[" .. q.ql .. "] ") or "") .. (q.t or "?"), fmt(q.d - q.a), q.xp and q.xp > 0 and thousands(q.xp) or "-" }
        end
        add({ title = "Last quests handed in", kind = "table", rows = rows,
            columns = { { "Quest", 0, 340 }, { "Time", 346, 90, "RIGHT" }, { "XP", 446, 80, "RIGHT" } } })
    end
    if #abandoned > 0 then
        local names = {}
        for i = math.max(1, #abandoned - 4), #abandoned do names[#names + 1] = abandoned[i].t end
        add({ title = "Abandoned", kind = "text", text = table.concat(names, ", ") })
    end

    local list = since(char.deaths, from)
    if #list > 0 then
        rows = {}
        for i = #list, math.max(1, #list - 7), -1 do
            local d = list[i]
            rows[#rows + 1] = { clock(d.w), d.inst or d.z or "?", tostring(d.l or "?"), d.by or "-", d.dur and fmt(d.dur) or "still dead" }
        end
        add({ title = "Deaths", kind = "table", rows = rows,
            columns = { { "When", 0, 100 }, { "Where", 106, 180 }, { "Level", 290, 46, "RIGHT" }, { "Fighting", 352, 180 }, { "Back up after", 540, 100, "RIGHT" } } })
    end
    list = since(char.runs, from)
    if #list > 0 then
        rows = {}
        for i = #list, math.max(1, #list - 5), -1 do
            local r = list[i]
            rows[#rows + 1] = { r.n or "?", clock(r.w), fmt(r.secs), fmt(r.f), fmt(r.i), tostring(r.deaths or 0) }
        end
        add({ title = "Dungeons", kind = "table", rows = rows,
            columns = { { "Dungeon", 0, 200 }, { "When", 206, 100 }, { "Time", 310, 76, "RIGHT" }, { "Fighting", 392, 80, "RIGHT" }, { "Idle", 478, 76, "RIGHT" }, { "Deaths", 560, 80, "RIGHT" } } })
    end

    local lv, longest = {}, 1
    for l, r in pairs(char.levels) do
        if type(r) == "table" and char.levels[l + 1] and not r.seen then lv[#lv + 1] = l end
    end
    table.sort(lv)
    rows = {}
    for i = math.max(1, #lv - 9), #lv do longest = math.max(longest, char.levels[lv[i] + 1].c - char.levels[lv[i]].c) end
    for i = math.max(1, #lv - 9), #lv do
        local secs = char.levels[lv[i] + 1].c - char.levels[lv[i]].c
        rows[#rows + 1] = { ("Level %d to %d"):format(lv[i], lv[i] + 1), fmt(secs), secs / longest, "" }
    end
    if #rows > 0 then add({ title = "Time per level", kind = "bars", rows = rows }) end

    if p ~= "session" then
        local zs = {}
        for z, r in pairs(char.zones) do if r.secs > 0 then zs[#zs + 1] = z end end
        table.sort(zs, function(x, y) return char.zones[x].secs > char.zones[y].secs end)
        rows = {}
        for i = 1, math.min(#zs, 10) do
            local r = char.zones[zs[i]]
            rows[i] = { zs[i], fmt(r.secs), pct(r.idle, r.secs), tostring(r.deaths or 0), tostring(r.entries or 0) }
        end
        if #rows > 0 then
            add({ title = "Zones, over all time", kind = "table", rows = rows,
                columns = { { "Zone", 0, 240 }, { "Time", 246, 90, "RIGHT" }, { "Idle", 346, 80, "RIGHT" }, { "Deaths", 436, 90, "RIGHT" }, { "Visits", 536, 104, "RIGHT" } } })
        end
        local keys = {}
        for k in pairs(char.days) do keys[#keys + 1] = k end
        table.sort(keys)
        rows = {}
        for i = #keys, math.max(1, #keys - 6), -1 do
            local d = char.days[keys[i]]
            local act = d.secs - cat(d, "idle") - cat(d, "afk")
            rows[#rows + 1] = { keys[i], fmt(d.secs), pct(d.secs - act, d.secs), thousands(act > 0 and d.xp * 3600 / act + 0.5 or 0),
                tostring(d.q or 0), tostring(d.deaths or 0) }
        end
        add({ title = "Days", kind = "table", rows = rows,
            columns = { { "Day", 0, 120 }, { "Played", 126, 100, "RIGHT" }, { "Idle", 236, 80, "RIGHT" }, { "XP an hour", 326, 100, "RIGHT" }, { "Quests", 436, 90, "RIGHT" }, { "Deaths", 536, 104, "RIGHT" } } })
    end
    add({ title = "What counts as idle", kind = "text", text = string.format("No movement, mouse or keys for %s, or walking around within %d yards for %s "
        .. "without doing anything. Taxi, fights, casting and loading never count. You can change this in Emberwake's settings, on the Play time page. Tracking since %s.",
        fmt(idleAfter()), WANDER_RADIUS, fmt(wanderAfter()), clock(char.since or 0)) })
    return page
end

local showReport
do
    local W, H, INNER = 730, 620, 646
    local win
    local pool = {}                    -- texts and bars, made once and used again at every update
    local used = {}
    local function piece(kind)
        used[kind] = (used[kind] or 0) + 1
        local list = pool[kind] or {}
        pool[kind] = list
        local o = list[used[kind]]
        if not o then
            if kind == "text" then
                o = win.child:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
                o:SetJustifyV("TOP")
            else
                o = win.child:CreateTexture(nil, kind == "fill" and "ARTWORK" or "BACKGROUND")
            end
            list[used[kind]] = o
        end
        o:ClearAllPoints()
        o:Show()
        return o
    end
    -- a text at x, y (down from the top), `w` wide; returns how high it came out
    local function put(s, x, y, w, color, align, wrap, size)
        local fs = piece("text")
        fs:SetFontObject(size == "big" and "GameFontNormalLarge" or size == "small" and "GameFontHighlightSmall" or "GameFontHighlight")
        fs:SetJustifyH(align or "LEFT")
        fs:SetWordWrap(wrap and true or false)
        fs:SetPoint("TOPLEFT", x, -y)
        fs:SetWidth(w)
        fs:SetTextColor(color[1], color[2], color[3])
        fs:SetText(s)
        return num(try(fs.GetStringHeight, fs)) or 12
    end
    local function box(kind, x, y, w, h, r, g, b, a)
        local t = piece(kind)
        t:SetPoint("TOPLEFT", x, -y)
        t:SetSize(math.max(w, 1), h)
        t:SetColorTexture(r, g, b, a or 1)
        return t
    end
    local YELLOW, LIGHT, DIM = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.62, 0.62, 0.62 }
    local ROW = 21

    local DRAW = {}
    function DRAW.bars(s, y)
        for _, r in ipairs(s.rows) do
            put(r[1], 0, y + 4, 246, LIGHT)
            box("track", 252, y + 5, 250, 10, 0, 0, 0, 0.55)
            if r[5] then box("fill", 252, y + 5, 250 * r[3], 10, 0.72, 0.20, 0.12) else box("fill", 252, y + 5, 250 * r[3], 10, 0.80, 0.56, 0.18) end
            put(r[2], 508, y + 4, 84, LIGHT, "RIGHT")
            put(r[4], 596, y + 4, 44, DIM, "RIGHT")
            y = y + ROW
        end
        return y
    end
    function DRAW.facts(s, y)
        for _, r in ipairs(s.rows) do
            local h = math.max(put(r[1], 0, y + 3, 176, YELLOW, nil, true), put(r[2], 190, y + 3, 450, LIGHT, nil, true))
            y = y + h + 9
        end
        return y
    end
    function DRAW.table(s, y)
        for _, c in ipairs(s.columns) do put(c[1], c[2], y + 3, c[3], DIM, c[4], false, "small") end
        y = y + 18
        for i, r in ipairs(s.rows) do
            local h = 12
            local band = i % 2 == 1 and piece("band")
            for k, c in ipairs(s.columns) do
                h = math.max(h, put(r[k] or "", c[2], y + 4, c[3], LIGHT, c[4], k == #s.columns and not c[4]))
            end
            if band then
                band:SetPoint("TOPLEFT", -6, -y)
                band:SetSize(INNER, h + 9)
                band:SetColorTexture(1, 0.80, 0.35, 0.045)
            end
            y = y + h + 9
        end
        return y
    end
    function DRAW.text(s, y) return y + put(s.text, 0, y + 3, 640, s.dim and DIM or LIGHT, nil, true) + 8 end

    local function build()
        local O = EW and EW.Options
        local T = EW and EW.Chains and EW.Chains.Theme
        if O and O.Window then
            win = O.Window("EmberwakePlayTimeFrame", "Emberwake: Play Time", W, H, "Interface\\Icons\\INV_Misc_PocketWatch_01")
        else
            win = CreateFrame("Frame", "EmberwakePlayTimeFrame", UIParent)
            win:SetSize(W, H)
            win:SetPoint("CENTER")
        end
        local body = type(win.body) == "table" and win.body or win
        win.tabs, win.tiles = {}, {}
        local x = 74
        for _, pp in ipairs(PERIODS) do
            local b
            if T then
                b = T.CreateGhostButton(body, pp[2], 124, 24)
            else
                b = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
                b:SetSize(124, 24)
                b:SetText(pp[2])
            end
            b:SetPoint("TOPLEFT", x, -31)
            x = x + 130
            b:SetScript("OnClick", function() showReport(pp[1]) end)
            win.tabs[pp[1]] = b
        end
        -- the main figures, each on its own plate
        for i = 1, 6 do
            local tile = CreateFrame("Frame", nil, body, "BackdropTemplate")
            tile:SetSize(108, 48)
            tile:SetPoint("TOPLEFT", 20 + (i - 1) * 114, -68)
            if T then T.EmberBox(tile) end
            tile.figure = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
            tile.figure:SetPoint("TOP", 0, -8)
            tile.words = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            tile.words:SetPoint("BOTTOM", 0, 8)
            win.tiles[i] = tile
        end
        win.note = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        win.note:SetPoint("TOPLEFT", 22, -124)
        win.note:SetWidth(W - 60)
        win.note:SetJustifyH("LEFT")
        win.note:SetTextColor(0.68, 0.68, 0.68)
        local sf = CreateFrame("ScrollFrame", nil, body, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 22, -146)
        sf:SetPoint("BOTTOMRIGHT", -34, 14)
        local child = CreateFrame("Frame", nil, sf)
        child:SetSize(INNER, 10)
        sf:SetScrollChild(child)
        win.sf, win.child = sf, child
        if T and EW.Chains.AutoScrollBar then win.updateBar = EW.Chains.AutoScrollBar(sf, function() end) end
        local acc = 0
        win:SetScript("OnUpdate", function(self, el)
            acc = acc + (num(el) or 0)
            if acc >= 5 then acc = 0; pcall(showReport, self.period) end
        end)
    end

    local function draw(page)
        for k in pairs(used) do used[k] = 0 end
        for i, tile in ipairs(win.tiles) do
            local t = page.tiles[i]
            tile.figure:SetText(t and t[1] or "-")
            tile.words:SetText(t and t[2] or "")
        end
        win.note:SetText(page.note or "")
        local y = 0
        for i, s in ipairs(page.sections) do
            if i > 1 then y = y + 14 end
            put(s.title, 0, y, 640, YELLOW, nil, false, "big")
            box("rule", 0, y + 21, 640, 1, 0.66, 0.53, 0.32, 0.6)
            y = y + 27
            if s.rows and #s.rows == 0 then y = DRAW.text({ text = s.empty or "", dim = true }, y) else y = DRAW[s.kind](s, y) end
        end
        for kind, list in pairs(pool) do for i = (used[kind] or 0) + 1, #list do list[i]:Hide() end end
        win.child:SetHeight(y + 10)
        if win.updateBar then win.updateBar() end
    end

    function showReport(p)
        if not win then build() end
        local before = win.period
        win.period = p or win.period or "session"
        local T = EW and EW.Chains and EW.Chains.Theme
        for k, b in pairs(win.tabs) do
            if T then T.SetButtonStyle(b, k == win.period and "primary" or "ghost")
            elseif k == win.period then pcall(b.LockHighlight, b) else pcall(b.UnlockHighlight, b) end
        end
        draw(ns.Page(win.period))
        if before ~= win.period then pcall(win.sf.SetVerticalScroll, win.sf, 0) end
        win:Show()
    end
end
ns.ShowReport = showReport

---------------------------------------------------------------------------------------------------
-- slash commands
local function say(s) print("|cffff9933Emberwake|r: " .. s) end

local function idleLine()
    if not char then return end
    local d, t = getDay(), char.total
    say(string.format("Idle today %s of %s played (%s), AFK %s. This session idle %s of %s. Since tracking started (%s): idle %s of %s (%s).",
        fmt(cat(d, "idle")), fmt(d.secs), pct(cat(d, "idle"), d.secs), fmt(cat(d, "afk")),
        fmt(cat(sess, "idle")), fmt(sess.secs), clock(char.since or 0), fmt(cat(t, "idle")), fmt(t.secs), pct(cat(t, "idle"), t.secs)))
end
ns.idleLine = idleLine

-- the Play time page of Emberwake's settings
if EW and EW.Options then
    local O = EW.Options
    local function mins(v) if v < 60 then return v .. " s" end return (v % 60 == 0) and ((v / 60) .. " min") or ("%.1f min"):format(v / 60) end
    O.Add("playtime", "Play time", { kind = "note", id = "pt.about",
        text = "Emberwake keeps track of where your play time goes (fighting, travel, idle, deaths, errands, quests) and explains in a report what makes things take longer." })
    O.Add("playtime", "Play time", { kind = "buttons", id = "pt.buttons", buttons = {
        { "Open the report", function() showReport() end, "Opens the play time report (/playtime)." },
        { "Idle time in chat", function() idleLine() end, "Prints your idle time in the chat (/idle)." },
        { "Save for sharing", function() if db then db.lastReport = ns.PlainReport() say("report saved; it is written to WTF\\...\\SavedVariables\\Emberwake.lua at the next /reload or logout.") end end,
            "Writes the report as plain text into Emberwake's saved file at the next /reload or logout." },
    } })
    O.Add("playtime", "What counts as idle", { kind = "slider", id = "pt.idleAfter", label = "Standing still counts as idle after",
        tip = "Time without any key press or mouse click before it counts as idle.",
        min = 20, max = 900, step = 10, fmt = mins,
        get = function() return idleAfter() end, set = function(v) if db then db.idleAfter = v end end })
    O.Add("playtime", "What counts as idle", { kind = "slider", id = "pt.wanderAfter", label = "Walking around a small area counts as idle after",
        tip = "Moving around within about 50 yards without fighting, looting, questing or anything else counts as idle after this long.",
        min = 60, max = 1800, step = 30, fmt = mins,
        get = function() return wanderAfter() end, set = function(v) if db then db.wanderAfter = v end end })
    local armed = 0
    O.Add("playtime", "Reset", { kind = "buttons", id = "pt.reset", buttons = {
        { "Wipe this character's play time", function(b)
            local now = GetTime and GetTime() or 0
            if now - armed > 5 then
                armed = now
                say("click the button again within 5 seconds to wipe all play time data of this character.")
                return
            end
            armed = 0
            SlashCmdList.EMBERWAKEPLAYTIME("reset confirm")
        end, "Click twice. Wipes everything PlayTime recorded for this character." },
    } })
end

SLASH_EMBERWAKEPLAYTIME1 = "/playtime"
SlashCmdList.EMBERWAKEPLAYTIME = function(msg)
    msg = (type(msg) == "string" and msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    if cmd == "idle" and tonumber(arg) then
        local v = math.floor(tonumber(arg))
        if v < 20 or v > 900 then say("idle time must be 20 to 900 seconds.") return end
        db.idleAfter = v
        say("time without input counts as idle after " .. v .. " seconds.")
    elseif cmd == "idle" then
        idleLine()
    elseif cmd == "wander" and tonumber(arg) then
        local v = math.floor(tonumber(arg))
        if v < 60 or v > 1800 then say("wander time must be 60 to 1800 seconds.") return end
        db.wanderAfter = v
        say("walking around a small area without doing anything counts as idle after " .. v .. " seconds.")
    elseif cmd == "chat" then
        for _, l in ipairs(ns.Report("session")) do if l ~= "" then print(l) end end
    elseif cmd == "save" or cmd == "report" then
        db.lastReport = ns.PlainReport()
        say("report saved; it is written to WTF\\...\\SavedVariables\\Emberwake.lua at the next /reload or logout.")
    elseif cmd == "reset" then
        if arg == "confirm" then
            db.chars[ns.key or charKey()] = nil
            sess, day, char = nil, nil, nil
            S.pending, S.pendingSecs, S.idleRun, S.gap, S.death, S.run = {}, 0, false, nil, nil, nil
            S.wAnchor, S.wLedger, S.wanderRun, S.wgap = nil, {}, false, nil
            initDB(); scanLog()
            say("all play time data of this character was wiped.")
        else
            say("type /playtime reset confirm to wipe all play time data of this character.")
        end
    elseif cmd == "help" then
        say("/playtime opens the report. /idle: idle time in chat. /playtime chat: report in chat. /playtime idle <seconds>: when standing still counts as idle (now " .. idleAfter() .. "). /playtime wander <seconds>: when walking around a small area counts as idle (now " .. wanderAfter() .. "). /playtime report: save for sharing. /playtime reset confirm.")
    else
        showReport(cmd ~= "" and cmd or nil)
    end
end
SLASH_EMBERWAKEIDLE1 = "/idle"
SlashCmdList.EMBERWAKEIDLE = function() idleLine() end
