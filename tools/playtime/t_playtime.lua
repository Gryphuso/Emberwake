-- PlayTime tests.  python3 -I run.py
local function load(EW)
  M.frame = nil; M.tickers = {}
  assert(loadstring(ADDON_SRC, "PlayTime.lua"))("Emberwake", EW or {})
  return EmberwakePlayTime
end
local P = M.p
M.quests = { { id = 90, title = "Old Quest", level = 18 } }
local ns = load()
M.fire("PLAYER_LOGIN")
local db = EmberwakePlayTimeDB
local c = db.chars["Gryph-Realm"]
check(c and c.total and #c.sessions == 1 and #M.tickers == 1, "login: data per character, a session, a 1 s ticker")
check(c.active[90] and c.active[90].part, "quest already in the log is marked as not timed from the start")
local function cat(k, b) b = b or c.total return b.cats[k] or 0 end
M.run(1)  -- first tick sets the reference values

P.speed = 7
M.run(30)
P.mounted = true
M.run(20)
P.speed, P.mounted = 0, false
check(cat("walk") == 30 and cat("ride") == 20, "travel on foot and mounted counted (" .. cat("walk") .. ", " .. cat("ride") .. ")")

-- doing nothing for 200 s
local other0 = cat("other")
M.run(200)
check(cat("idle") == 200 and cat("other") == other0, "200 s without input are idle, also the first 60 (" .. cat("idle") .. ")")
check(#c.gaps == 0, "the idle break is listed once it ends")
M.wiggle(); M.run(1, M.wiggle)
check(#c.gaps == 1 and c.gaps[1].secs == 200 and c.gaps[1].z == "Elwynn Forest", "idle break of 200 s in Elwynn listed")
check(c.zones["Elwynn Forest"].idle == 200, "zone keeps its idle time")

-- short pause is not idle
local idle0 = cat("idle"); other0 = cat("other")
M.run(40)
P.speed = 7; M.run(1); P.speed = 0
check(cat("idle") == idle0 and cat("other") == other0 + 40 + 1 - 1, "a 40 s pause counts as standing, not idle")
-- standing still but moving the mouse
other0 = cat("other")
M.run(100, M.wiggle)
check(cat("other") == other0 + 100 and cat("idle") == idle0, "standing still while moving the mouse is not idle")
-- turning the character counts as input
other0 = cat("other")
M.run(90, function() P.facing = P.facing + 0.1 end)
check(cat("idle") == idle0, "turning around is not idle")

-- combat without input, flight path
P.combat = true; M.fire("PLAYER_REGEN_DISABLED")
M.run(30)
P.combat = false; M.fire("PLAYER_REGEN_ENABLED")
check(cat("combat") == 30 and c.total.fights == 1 and c.total.fsecs == 30, "fight of 30 s counted")
P.taxi = true; M.run(300); P.taxi = false
check(cat("flight") == 300 and cat("idle") == idle0, "a 5 minute flight is never idle")

-- death and corpse run
P.dead = true; M.fire("PLAYER_DEAD"); M.targetName = "Defias Pillager"
M.run(60, M.wiggle)
P.dead = false; M.fire("PLAYER_ALIVE"); M.run(3, M.wiggle)
local d = c.deaths[#c.deaths]
check(c.total.deaths == 1 and cat("dead") == 60 and d.dur and d.dur >= 60 and d.dur <= 63 and d.z == "Elwynn Forest", "death: 60 s dead, recorded with zone and time to get back up")
M.targetName = nil

-- quest: accept, objectives, hand in
M.quests[#M.quests + 1] = { id = 500, title = "Wolves", level = 22 }
M.fire("QUEST_ACCEPTED", 500)
P.speed = 7; M.run(100); P.speed = 0
M.quests[#M.quests].done = true
M.run(3, M.wiggle)
P.speed = 7; M.run(50); P.speed = 0
table.remove(M.quests)
M.fire("QUEST_TURNED_IN", 500, 1200, 50)
M.fire("QUEST_REMOVED", 500); M.run(3, M.wiggle)
local q = c.done[#c.done]
check(q and q.id == 500 and not q.ab and q.c - q.a >= 100 and q.c - q.a <= 103 and q.d - q.a >= 150 and q.d - q.a <= 156, "quest timed: objectives ~100 s, handed in ~150 s after accepting")
check(q.tr >= 150 and q.ql == 22 and q.pl == 20 and c.total.xpq == 1200 and c.total.q == 1, "quest keeps travel time, levels, quest XP")
check(#c.done == 1, "turned in is not taken for abandoned")
-- abandoned
M.quests[#M.quests + 1] = { id = 501, title = "Dull Quest", level = 20 }
M.fire("QUEST_ACCEPTED", 501); M.run(10, M.wiggle)
table.remove(M.quests); M.fire("QUEST_REMOVED", 501); M.run(3, M.wiggle)
check(c.done[#c.done].id == 501 and c.done[#c.done].ab, "abandoned quest recorded as abandoned")
-- removed event first, turned-in a moment later
M.quests[#M.quests + 1] = { id = 502, title = "Order", level = 20 }
M.fire("QUEST_ACCEPTED", 502); M.run(10, M.wiggle)
table.remove(M.quests); M.fire("QUEST_REMOVED", 502); M.run(1); M.fire("QUEST_TURNED_IN", 502, 300, 0); M.run(3, M.wiggle)
check(c.done[#c.done].id == 502 and not c.done[#c.done].ab, "turn-in coming after the remove still counts as handed in")

-- XP over a level-up
P.xp = 900; M.fire("PLAYER_XP_UPDATE")
local xp0 = c.total.xp
P.level = 21; P.xp = 100; P.xpMax = 1200; M.fire("PLAYER_LEVEL_UP", 21); M.fire("PLAYER_XP_UPDATE")
check(c.total.xp - xp0 == 200 and c.levels[21], "XP over a level-up counted (" .. (c.total.xp - xp0) .. ")")
-- money
P.money = 500; M.fire("PLAYER_MONEY"); P.money = 300; M.fire("PLAYER_MONEY")
check(c.total.gin == 500 and c.total.gout == 200, "gold in and out")

-- loading screen: the game stands still 20 s
M.clock = M.clock + 20; M.t = M.t + 20
M.run(1, M.wiggle)
check(cat("loading") == 20, "loading screen time counted (" .. cat("loading") .. ")")

-- vendor window
M.fire("MERCHANT_SHOW"); M.run(15, M.wiggle); M.fire("MERCHANT_CLOSED")
check(cat("vendor") == 15, "vendor time")
-- map open
M.mapShown = true; M.run(12, M.wiggle); M.mapShown = false
check(cat("map") == 12, "time looking at the map")
-- drinking without touching anything for 50 s
idle0 = cat("idle")
M.spells[430] = "Drink"; P.mana = 20
M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 430)
M.run(28)
check(cat("recover") == 28 and cat("idle") == idle0, "drinking without input is recovering, not idle")
-- waiting for mana, moving the mouse
M.run(20, M.wiggle)
check(cat("recover") == 48, "standing out of combat with low mana is recovering")
P.mana = 100
-- AFK
P.afk = true; M.run(30); P.afk = false; M.run(1, M.wiggle)
check(cat("afk") == 30, "AFK counted on its own")
-- gathering
M.spells[2575] = "Mining"
M.fire("UNIT_SPELLCAST_START", "player", "g", 2575); M.run(4); M.fire("UNIT_SPELLCAST_STOP", "player", "g", 2575); M.run(1, M.wiggle)
check(cat("gather") >= 4, "gathering counted")
-- other people's chat is not input
M.run(30); M.fire("CHAT_MSG_SAY", "hi", "Bob", nil, nil, nil, nil, nil, nil, nil, nil, nil, "Player-2"); M.run(40)
check(cat("idle") > idle0, "someone else talking doesn't keep you from being idle")
M.run(1, M.wiggle)

-- dungeon
P.instance = "party"; M.instanceName = "The Deadmines"; M.fire("PLAYER_ENTERING_WORLD")
P.combat = true; M.fire("PLAYER_REGEN_DISABLED"); M.run(20); P.combat = false; M.fire("PLAYER_REGEN_ENABLED")
M.run(10, M.wiggle)
P.instance = "none"; M.fire("PLAYER_ENTERING_WORLD")
local r = c.runs[#c.runs]
check(r and r.n == "The Deadmines" and r.f == 20 and r.secs == 30 and cat("dungeon") >= 10, "dungeon run timed with its fighting")

-- secret values don't break anything
M.secret = true
local ok = pcall(M.run, 5, M.wiggle)
M.secret = false
check(ok and #M.prints == 0, "secret values: no errors")

-- walking around a small area without doing anything (Sven: that is idle too)
M.noPos = false; P.x, P.y = 1000, 1000
local i0, w0 = cat("idle"), cat("walk")
P.speed = 7
local step = 0
local function circle() step = step + 1; P.x = 1000 + 20 * math.cos(step / 5); P.y = 1000 + 20 * math.sin(step / 5); P.facing = step / 5 end
M.run(170, circle)
check(cat("idle") == i0 and cat("walk") == w0 + 170, "walking around for under 3 minutes is still walking")
M.run(30, circle)
check(cat("idle") - i0 >= 199 and cat("idle") - i0 <= 201 and cat("walk") - w0 <= 1, "after 3 minutes in a small area the whole 200 s become idle (" .. (cat("idle") - i0) .. ")")
check(c.total.wander and c.total.wander >= 179, "wandering time kept apart")
M.run(60, circle)
check(cat("idle") - i0 >= 239, "keeps counting idle while wandering on")
M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c", 133); M.run(1, circle)
local g = c.gaps[#c.gaps]
check(g and g.wander and g.secs >= 239, "casting something ends it; listed as a walking-around break")
i0, w0 = cat("idle"), cat("walk")
-- walking far away is travel, not idle
M.run(300, function() P.x = P.x + 7; P.facing = P.facing + 0.01 end)
check(cat("idle") == i0 and cat("walk") == w0 + 300, "walking 5 minutes across the zone is travel, not idle")
-- small area but fighting now and then
i0 = cat("idle")
for _ = 1, 4 do
  M.run(100, circle)
  P.combat = true; M.fire("PLAYER_REGEN_DISABLED"); M.run(10); P.combat = false; M.fire("PLAYER_REGEN_ENABLED")
end
check(cat("idle") == i0, "grinding in a small area (fights every 2 minutes) is not idle")
-- no position on this client: nothing breaks, no wander idle
M.noPos = true; i0 = cat("idle"); M.run(240, circle); M.noPos = false
check(cat("idle") == i0, "without a position (dungeons), wandering isn't judged")
P.speed = 0; M.run(1, M.wiggle)
SlashCmdList.EMBERWAKEPLAYTIME("wander 300")
check(db.wanderAfter == 300, "wander time can be changed")
SlashCmdList.EMBERWAKEPLAYTIME("wander 10")
check(db.wanderAfter == 300, "silly wander values refused")
db.wanderAfter = nil

-- slow quests: several quick ones and one slow one with a death
for i = 1, 4 do
  M.quests[#M.quests + 1] = { id = 600 + i, title = "Quick " .. i, level = 21 }
  M.fire("QUEST_ACCEPTED", 600 + i); M.run(120, M.wiggle); table.remove(M.quests); M.fire("QUEST_TURNED_IN", 600 + i, 100, 0)
end
M.quests[#M.quests + 1] = { id = 700, title = "The Long One", level = 25 }
M.fire("QUEST_ACCEPTED", 700)
M.run(400)
P.dead = true; M.fire("PLAYER_DEAD"); M.run(90, M.wiggle); P.dead = false; M.run(2, M.wiggle)
P.speed = 7; M.run(300); P.speed = 0
table.remove(M.quests); M.fire("QUEST_TURNED_IN", 700, 900, 0); M.run(2, M.wiggle)

local rep = table.concat(ns.Report("all"), "\n")
if os.getenv and os.getenv("SHOW") then io.write(ns.PlainReport(), "\n") end
check(rep:find("Where your time goes", 1, true) and rep:find("What slows you down", 1, true) and rep:find("Quests", 1, true), "report has its sections")
check(rep:find("walking around a small area", 1, true) and rep:find("Doing nothing:", 1, true) and rep:find("Deaths: 2", 1, true) and rep:find("Handing in: a typical quest waited", 1, true), "report explains idle time, deaths and handing in")
check(rep:find("The Long One (level 25)", 1, true) and rep:find("1 death", 1, true) and rep:find("idle", 1, true) and rep:find("4 levels above you", 1, true), "slow quest listed with why: idle, death, level")
check(not rep:find("Old Quest", 1, true), "quests from before tracking aren't timed")
for _, p in ipairs({ "session", "today", "week", "all" }) do
  local okp, lines = pcall(ns.Report, p)
  check(okp and #lines > 5, "report for " .. p .. " builds")
end
local plain = ns.PlainReport()
check(not plain:find("|c", 1, true) and not plain:find("|r", 1, true) and plain:find("Gryph-Realm", 1, true), "saved report is plain text")
-- idle ranks first when it is the biggest
local found = rep:match("What slows you down[^\n]*\n1%. ([^\n]*)")
check(found and found:find("Travelling", 1, true) and rep:find("Travelling:", 1, true) < rep:find("Doing nothing:", 1, true), "biggest time sink first (here travel 13 min before idle 8 min)")

-- (1.5.53) the same figures, as the window shows them
for _, p in ipairs({ "session", "today", "week", "all" }) do
  local okp, page = pcall(ns.Page, p)
  check(okp and #page.tiles == 6 and #page.sections >= 3, "page " .. p .. ": six figures and its sections (" .. tostring(okp or page) .. ")")
  if okp then for _, s in ipairs(page.sections) do
    check(s.title and (s.kind == "text" and s.text or type(s.rows) == "table"), p .. ": section " .. tostring(s.title))
    if s.kind == "table" then for _, r in ipairs(s.rows) do check(#r <= #s.columns, s.title .. ": a row fits its columns") end end
  end end
end

-- slash commands and window
SlashCmdList.EMBERWAKEPLAYTIME("")
local win = _G.EmberwakePlayTimeFrame
check(win and win.shown and SLASH_EMBERWAKEPLAYTIME1 == "/playtime", "/playtime opens the report window")
SlashCmdList.EMBERWAKEPLAYTIME("today")
check(win.period == "today", "period buttons switch the report")
M.prints = {}
SlashCmdList.EMBERWAKEIDLE("")
check(SLASH_EMBERWAKEIDLE1 == "/idle" and M.prints[1] and M.prints[1]:find("Idle today", 1, true), "/idle prints idle time")
SlashCmdList.EMBERWAKEPLAYTIME("idle 90")
check(db.idleAfter == 90, "idle threshold can be changed")
idle0 = cat("idle"); M.run(80); M.run(1, M.wiggle)
check(cat("idle") == idle0, "with 90 s, an 80 s pause is not idle")
SlashCmdList.EMBERWAKEPLAYTIME("idle 5")
check(db.idleAfter == 90, "silly idle values refused")
SlashCmdList.EMBERWAKEPLAYTIME("report")
check(type(db.lastReport) == "string" and #db.lastReport > 200, "/playtime report saves the report")
M.fire("PLAYER_LOGOUT")
check(type(db.lastReport) == "string", "report saved at logout")

-- /reload: same session continues
local nsess = #c.sessions
M.run(5, M.wiggle)
ns = load(); M.fire("PLAYER_LOGIN")
check(#EmberwakePlayTimeDB.chars["Gryph-Realm"].sessions == nsess, "a /reload continues the session")
-- next day
c = EmberwakePlayTimeDB.chars["Gryph-Realm"]
M.t = 1765620000 + 50000; M.run(3, M.wiggle)
check(c.days["2025-12-14"] and c.days["2025-12-14"].secs >= 1 and c.days["2025-12-13"].secs > 100, "new day gets its own totals")
SlashCmdList.EMBERWAKEPLAYTIME("reset confirm")
check(EmberwakePlayTimeDB.chars["Gryph-Realm"].total.secs == 0, "reset confirm wipes this character")
check(#M.prints >= 1, "chat lines")

-- 1.1.1: dead from before this session: no "Deaths: 0, costing ..."
do
  local cc = EmberwakePlayTimeDB.chars["Gryph-Realm"]
  local se = cc.sessions[#cc.sessions]
  se.cats.dead = (se.cats.dead or 0) + 300; se.secs = (se.secs or 0) + 300
  local txt = table.concat(ns.Report("session"), "\n")
  check(txt:find("none in this time, but", 1, true) and not txt:find("Deaths: 0, costing", 1, true),
    "dead time from an earlier death is not reported as 'Deaths: 0, costing'")
end

-- 1.1.1: quests done at the same time are marked as sharing their time
do
  local a = { a = 0, c = 1000, d = 1200 }
  local b = { a = 100, c = 1000, d = 3000 }
  local d = { a = 50, c = 900, d = 950 }
  local far = { a = 5000, c = 6000, d = 6100 }
  local long = { a = 0, c = 20000, d = 20100 }   -- in the log all the time: not "together"
  local gone = { a = 0, c = 1000, d = 1000, ab = true }
  local pool = { a, b, d, far, long, gone }
  check(ns.together(a, pool) == 2 and ns.together(far, pool) == 0, "quests worked on together are counted, others not (" .. ns.together(a, pool) .. ")")
end

-- 1.1.1: empty realm name, then known later: data moves, does not start over
do
  local realGet = GetRealmName
  GetRealmName = function() return "" end
  EmberwakePlayTimeDB.chars["Gryph-?"] = nil
  ns = load(); M.fire("PLAYER_LOGIN")
  local q = EmberwakePlayTimeDB.chars["Gryph-?"]
  check(type(q) == "table", "empty realm name: kept under Gryph-?")
  local rep = ns.PlainReport()
  check(rep:find(", Gryph\n", 1, true) ~= nil, "report header shows Gryph, not Gryph-?")
  q.marker = true
  GetRealmName = function() return "Thanedd" end
  ns = load(); M.fire("PLAYER_LOGIN")
  local moved = EmberwakePlayTimeDB.chars["Gryph-Thanedd"]
  check(moved and moved.marker and EmberwakePlayTimeDB.chars["Gryph-?"] == nil, "realm name known later: the same data moves to Gryph-Thanedd")
  GetRealmName = realGet
end
-- 1.5.52: a missed "closed" event no longer counts the time after it as mailbox
do
  EmberwakePlayTimeDB = nil
  M.quests = {}; P.speed = 0; P.zone = "Elwynn Forest"
  ns = load(); M.fire("PLAYER_LOGIN")
  local total = function(k) return EmberwakePlayTimeDB.chars["Gryph-Realm"].total.cats[k] or 0 end
  M.noPos = false; P.x, P.y = 100, 100
  M.fire("MAIL_SHOW"); M.run(20, M.wiggle)
  check(total("mail") == 20, "at the mailbox: counted as mailbox (" .. total("mail") .. ")")
  P.x = 110; M.run(5, M.wiggle)
  check(total("mail") == 25, "a few steps beside it: still the mailbox")
  P.x, P.speed = 160, 7; M.run(30, M.wiggle)
  check(total("mail") == 25 and total("walk") >= 29, "walked away without a closed event: walking (" .. total("mail") .. ", " .. total("walk") .. ")")
  P.x, P.speed = 100, 0; M.run(5, M.wiggle)
  check(total("mail") == 25, "back at the mailbox without opening it: not mailbox")
  -- the game's own frame was there and is gone (no position known)
  M.noPos = true
  local up = true
  MailFrame = { IsShown = function() return up end }
  M.fire("MAIL_SHOW"); M.run(10, M.wiggle); up = false; M.run(10, M.wiggle)
  check(total("mail") == 35, "the mail frame is gone: not mailbox any more (" .. total("mail") .. ")")
  -- another addon's mail window (the game's frame never shows): the open window still counts
  M.fire("MAIL_SHOW"); M.run(10, M.wiggle)
  check(total("mail") == 45, "another addon's mail window counts (" .. total("mail") .. ")")
  M.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 17); M.run(10, M.wiggle)
  check(total("mail") == 45, "the game's general closed event ends it too")
  MailFrame = nil
end

-- 1.5.52: waits of quests in the log at the same time are not added up to more than was played
do
  for i = 1, 6 do M.quests[i] = { id = 900 + i, title = "Side " .. i, level = 20 }; M.fire("QUEST_ACCEPTED", 900 + i) end
  M.run(10, M.wiggle)
  for i = 1, 6 do M.quests[i].done = true end
  M.run(600, M.wiggle)
  for i = 1, 6 do M.fire("QUEST_TURNED_IN", 900 + i, 100, 0) end
  M.quests = {}
  local r = table.concat(ns.Report("all"), "\n")
  check(r:find("a typical quest waited |cffffffff10m", 1, true) or r:find("a typical quest waited .-10m"), "handing in: how long a typical quest waited")
  check(not r:find("1h 00m", 1, true) and r:find("isn't time lost", 1, true), "six waits of 10 minutes are not an hour lost")
  local lastNote = r:match("What slows you down.-\n(.-)\n\n") or ""
  check(lastNote:match("([^\n]*)$"):find("Handing in", 1, true), "and it is the last note, not the first")
end

-- 1.5.52: errors in the play time part are logged
do
  local logged = {}
  local EWmock = { Protect = function(where, fn) return function(...) local a, b = pcall(fn, ...) if not a then logged[#logged + 1] = where .. ": " .. tostring(b) end end end }
  local n = load(EWmock); M.fire("PLAYER_LOGIN")
  n.S.open = nil
  M.run(1)
  check(#logged > 0 and logged[1]:find("play time: ", 1, true), "an error in the clock is logged: " .. tostring(logged[1]))
end
io.write(string.format("\n%d ok, %d failed\n", OKS, FAILS))
