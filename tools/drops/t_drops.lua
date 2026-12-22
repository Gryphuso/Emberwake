-- Tests for ForeverDrops.  python3 -I run.py t_drops.lua
local pass, fail = 0, 0
local function ok(cond, msg)
  if cond then pass = pass + 1 else fail = fail + 1; print_real("FAIL: " .. msg) end
end
print_real = _G.print_real or function(...) io.write(table.concat({...}, " "), "\n") end
local function eq(a, b, msg) ok(a == b, msg .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")") end

local RAIDER, INGOT = 1024, 6990   -- npc id, item id (test values)
local function guid(npc, spawn) return "Creature-0-5250-0-12-" .. npc .. "-" .. spawn end
local QUEST = { id = 1, objectives = { { type = "item", text = "Lightforge Ingot: 2/5", finished = false } } }

local function fresh()
  ForeverDropsDB = nil
  M.units, M.loot, M.quests, M.canLoot, M.group = {}, {}, { QUEST }, {}, false
  return M.load(ADDON_DIR)
end

-- one fight: target appears, is fought, dies; optionally looted
local function kill(spawn, opts)
  opts = opts or {}
  local g = guid(opts.npc or RAIDER, spawn)
  M.units.target = { guid = g, name = "Bluegill Raider", dead = false, threat = not opts.noThreat,
                     tapDenied = opts.tapDenied }
  M.fire("PLAYER_TARGET_CHANGED")
  M.units.target.dead = true
  M.fire("UNIT_HEALTH", "target")
  if opts.loot then
    M.canLoot[g] = { true, true }
    M.loot = opts.loot(g)
    M.fire("LOOT_READY")
    M.loot = {}
    M.canLoot[g] = { false, false }
  elseif opts.empty then
    M.canLoot[g] = { false, false }
  else
    M.canLoot[g] = { true, true }   -- left unlooted
  end
  M.advance(5)
  return g
end
local function ingot(g, n) return { { id = INGOT, name = "Lightforge Ingot", qty = n or 1, quest = true, questID = 1, sources = { g, n or 1 } } } end
local function junk(g) return { { id = 4000, name = "Slimy Scale", qty = 1, sources = { g, 1 } } } end

------------------------------------------------------------------ install ID
local ns = fresh()
local id = ForeverDropsDB.id
ok(type(id) == "string" and id:match("^FD%-[A-Z2-9]+$") and #id == 11, "install ID made: " .. tostring(id))
ns = M.load(ADDON_DIR)
eq(ForeverDropsDB.id, id, "install ID kept after reload")

------------------------------------------------------------------ objective text
eq(ns.cleanObjective("Lightforge Ingot: 2/5"), "Lightforge Ingot", "objective 'name: x/y'")
eq(ns.cleanObjective("2/5 Lightforge Ingot"), "Lightforge Ingot", "objective 'x/y name'")
eq(ns.cleanObjective("|cffffffffLightforge Ingot: 5/5 (Complete)|r"), "Lightforge Ingot", "objective coloured/complete")

------------------------------------------------------------------ counting
ns = fresh()
kill("A1", { loot = function(g) return ingot(g) end })
local n, d = ns.Stats(RAIDER, "Lightforge Ingot")
eq(n, 1, "looted kill counted"); eq(d, 1, "ingot drop counted")

kill("A2", { empty = true })
n, d = ns.Stats(RAIDER, "Lightforge Ingot")
eq(n, 2, "empty corpse counts as a kill without the item"); eq(d, 1, "no drop from empty corpse")

kill("A3", { loot = function(g) return junk(g) end })
n, d = ns.Stats(RAIDER, "Lightforge Ingot")
eq(n, 3, "kill with other loot counts"); eq(d, 1, "still one ingot")

kill("A4", {})   -- corpse has loot but you never opened it: unknown, not counted
n = ns.Stats(RAIDER, "Lightforge Ingot")
eq(n, 3, "unlooted corpse with loot is not counted (loot unknown)")

kill("A5", { tapDenied = true, loot = nil, empty = true })
eq((ns.Stats(RAIDER, "Lightforge Ingot")), 3, "mob tagged by someone else is not counted")

kill("A6", { noThreat = true, empty = true })
eq((ns.Stats(RAIDER, "Lightforge Ingot")), 3, "mob that never fought you is not counted")

-- loot window opened twice on the same corpse (e.g. reopened): counted once
local g7 = kill("A7", { loot = function(g) return ingot(g) end })
M.loot = ingot(g7); M.fire("LOOT_READY"); M.loot = {}
n, d = ns.Stats(RAIDER, "Lightforge Ingot")
eq(n, 4, "reopening a corpse does not add a kill"); eq(d, 2, "reopening does not add a drop")

-- pick pocket: loot from a living target is ignored
local gp = guid(RAIDER, "P1")
M.units.target = { guid = gp, name = "Bluegill Raider", dead = false, threat = true }
M.loot = ingot(gp); M.fire("LOOT_READY"); M.loot = {}
eq((ns.Stats(RAIDER, "Lightforge Ingot")), 4, "pick pocket loot ignored")

-- skinning: loot right after a gathering cast is ignored
M.spells[8613] = "Skinning"
M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 8613)
M.loot = ingot(guid(RAIDER, "S1")); M.fire("LOOT_READY"); M.loot = {}
eq((ns.Stats(RAIDER, "Lightforge Ingot")), 4, "skinning loot ignored")
M.advance(5)

-- area loot: one window, two corpses
M.loot = { { id = INGOT, name = "Lightforge Ingot", qty = 1, quest = true, sources = { guid(RAIDER, "B1"), 1 } },
           { id = 4000, name = "Slimy Scale", qty = 2, sources = { guid(RAIDER, "B1"), 1, guid(RAIDER, "B2"), 1 } } }
M.fire("LOOT_READY"); M.loot = {}
n, d = ns.Stats(RAIDER, "Lightforge Ingot")
eq(n, 6, "area loot: both corpses counted"); eq(d, 3, "area loot: ingot from one")

-- not on the quest: the quest item doesn't drop, those kills don't count for its rate
M.quests = {}
M.fire("QUEST_LOG_UPDATE")
kill("C1", { loot = function(g) return junk(g) end })
eq((ns.Stats(RAIDER, "Lightforge Ingot")), 6, "kills while not needing the item don't count for it")
M.quests = { QUEST }; M.fire("QUEST_LOG_UPDATE")

-- secret values never break anything
M.secretGUID = true
local okSecret = pcall(kill, "Z1", { empty = true })
M.secretGUID = false
ok(okSecret, "secret GUIDs: no error")
eq((ns.Stats(RAIDER, "Lightforge Ingot")), 6, "secret GUIDs: nothing recorded")

------------------------------------------------------------------ save / reload
M.fire("PLAYER_LOGOUT")
local saved = M.serialize("ForeverDropsDB", ForeverDropsDB)
ok(saved:find("Lightforge Ingot", 1, true) ~= nil, "save file holds need names")
ns = M.load(ADDON_DIR)
n, d = ns.Stats(RAIDER, "Lightforge Ingot")
eq(n, 6, "counts survive reload"); eq(d, 3, "drops survive reload")
-- after a reload, a recent corpse can still be looted without double counting
M.canLoot[guid(RAIDER, "A4")] = { true, true }
M.loot = ingot(guid(RAIDER, "A4")); M.fire("LOOT_READY"); M.loot = {}
n, d = ns.Stats(RAIDER, "Lightforge Ingot")
eq(n, 7, "corpse looted after reload counts once"); eq(d, 4, "its drop counts")
M.fire("PLAYER_LOGOUT")
local _, cnt = ForeverDropsDB.k[RAIDER]:gsub("A4,", "")
eq(cnt, 1, "corpse looted after reload stored once")

------------------------------------------------------------------ tooltip
ns = M.load(ADDON_DIR)
M.units.mouseover = { guid = guid(RAIDER, "T1"), name = "Bluegill Raider", dead = false }
local questie = "   |cFFeeeeee2/5 Lightforge Ingot  |cFF999999[80%]|r"
M.tooltip("mouseover", { "Bluegill Raider", "Level 18", "|cFFffcc00Lightforge Ingots|r", questie })
local line = GameTooltipTextLeft4.text
ok(line:sub(1, #questie) == questie, "Questie's text and [80%] left untouched")
ok(line:find("[57% of 7]", 1, true) ~= nil, "our rate right after Questie's: " .. line)
local before = line
GameTooltip:Show()
eq(GameTooltipTextLeft4.text, before, "showing again does not add it twice")
M.tooltip("mouseover", { "Bluegill Raider", "|cFFffcc00Other quest|r", "   |cFFeeeeee0/8 Murloc Fin  |cFF999999[35%]|r" })
ok(GameTooltipTextLeft3.text:find("[no kills yet]", 1, true) ~= nil or GameTooltipTextLeft3.text:find("%[35%%%]|r$") ~= nil,
   "item we know nothing about: Questie line kept")
M.tooltip("mouseover", { "Bluegill Raider", "Level 18" })
eq(GameTooltipTextLeft2.text, "Level 18", "lines without Questie's % untouched")
-- Questie has no rate for the item (WoW Forever's own mobs): ours goes at the end of the objective line
local plainQ = "   |cFFeeeeee2/5 Lightforge Ingot|r"
M.tooltip("mouseover", { "Bluegill Raider", "Level 18", "|cFFffcc00[18] Lightforge Ingots|r", plainQ })
line = GameTooltipTextLeft4.text
ok(line:sub(1, #plainQ) == plainQ, "objective line without Questie's % kept as it was")
ok(line:find("[57% of 7]", 1, true) ~= nil, "our rate on a line without Questie's %: " .. line)
eq(GameTooltipTextLeft3.text, "|cFFffcc00[18] Lightforge Ingots|r", "quest title line untouched")
before = line
GameTooltip:Show()
eq(GameTooltipTextLeft4.text, before, "no rate: showing again does not add it twice")
-- a quest picked up just now: its item shows [no kills yet] straight away
M.quests = { QUEST, { id = 2, objectives = { { type = "item", text = "Intact Tallstrider Beak: 0/1", finished = false } } } }
M.fire("QUEST_LOG_UPDATE")
M.tooltip("mouseover", { "Roving Tallstrider", "Level 38", "|cFFffcc00[39] Song of the Strider|r",
  "   |cFFeeeeee0/1 Intact Tallstrider Beak|r" })
ok(GameTooltipTextLeft4.text:find("Beak|r  " .. "|cFF4FC3F7[no kills yet]|r", 1, true) ~= nil,
   "new quest's item gets our rate at once: " .. GameTooltipTextLeft4.text)
M.tooltip("mouseover", { "Bluegill Raider", "   |cFFeeeeee0/8 Bluegill Raider slain|r" })
eq(GameTooltipTextLeft2.text, "   |cFFeeeeee0/8 Bluegill Raider slain|r", "kill objectives untouched")
M.quests = { QUEST }
M.fire("QUEST_LOG_UPDATE")
SlashCmdList.FOREVERDROPS("tooltip")
M.tooltip("mouseover", { "Bluegill Raider", questie })
eq(GameTooltipTextLeft2.text, questie, "/fdrops tooltip turns it off")
SlashCmdList.FOREVERDROPS("tooltip")

------------------------------------------------------------------ size
ns = fresh()
for i = 1, 20000 do
  local g = guid(RAIDER + (i % 300), string.format("%010X", 0x5000000000 + i))
  M.canLoot[g] = nil
  ns.onKill(g, RAIDER + (i % 300), (select(2, ns.parseGUID(g))))
  M.loot = (i % 3 == 0) and ingot(g) or junk(g); M.fire("LOOT_READY"); M.loot = {}
end
M.advance(5)
local _, est = ns.Counts()
M.fire("PLAYER_LOGOUT")
local big = M.serialize("ForeverDropsDB", ForeverDropsDB)
ok(#big < 2.5 * 1024 * 1024, string.format("20000 kills save file is small: %.0f KB", #big / 1024))
ok(est > #big * 0.6 and est < #big * 1.6, string.format("size estimate close (%d vs %d)", est, #big))

------------------------------------------------------------------ merge: two friends grouped, bundled back
local tmp = os.getenv("TMPDIR") or "/tmp"
local dir = tmp .. "/fdtest"
-- Sven: solo kills + group kills with Bob
ns = fresh()
local svenID = ForeverDropsDB.id
kill("S1", { loot = function(g) return ingot(g) end })
kill("S2", { empty = true })
M.group = true
kill("G1", { loot = function(g) return ingot(g) end })
kill("G2", { empty = true })
M.fire("PLAYER_LOGOUT")
py_write(dir .. "/in/sven.lua", M.serialize("ForeverDropsDB", ForeverDropsDB))
local svenDB = ForeverDropsDB
-- Bob: same group kills (saw the same corpses) + one of his own
ns = fresh()
local bobID = ForeverDropsDB.id
ok(bobID ~= svenID, "each install has its own ID")
M.group = true
kill("G1", { empty = true })   -- Sven took the loot
kill("G2", { empty = true })
M.group = false
kill("B1", { loot = function(g) return ingot(g) end })
M.fire("PLAYER_LOGOUT")
py_write(dir .. "/in/bob.lua", M.serialize("ForeverDropsDB", ForeverDropsDB))
local res = py_merge(dir .. "/out", dir .. "/in/sven.lua", dir .. "/in/bob.lua", dir .. "/in/bob.lua")
local rc, out = res:match("^(%d+)|(.*)$")
eq(rc, "0", "merge tool runs: " .. tostring(out))
local shared = py_read(dir .. "/out/Shared.lua")
ok(shared:find("{5, 3}", 1, true) ~= nil, "merged: 5 unique kills, 3 ingots (group kills once, file twice once)")
py_write(dir .. "/addon/Shared.lua", shared)
local core = py_read(ADDON_DIR .. "/Core.lua")
py_write(dir .. "/addon/Core.lua", core)
-- Sven gets the update: bundle + his own file; his old kills are not added twice
ForeverDropsDB = svenDB
ns = M.load(dir .. "/addon")
n, d = ns.Stats(RAIDER, "Lightforge Ingot")
eq(n, 5, "after update: bundle only, own old kills not added again"); eq(d, 3, "after update: drops")
M.group = true
M.advance(60)
kill("G3", { loot = function(g) return ingot(g) end })
n, d = ns.Stats(RAIDER, "Lightforge Ingot")
eq(n, 6, "new kill after the update adds on"); eq(d, 4, "new drop adds on")
-- Bob (not in Sven's bundle cutoff for G1) : a group kill already in the bundle is not added again
ForeverDropsDB = nil
ns = M.load(dir .. "/addon")
M.group = true
kill("G1", { empty = true })
eq((ns.Stats(RAIDER, "Lightforge Ingot")), 5, "new install: a group kill already in the bundle is skipped")

------------------------------------------------------------------ (1.5.52) old kills are added up
do
  ns = fresh()
  local T0 = M.t
  kill("O1", { loot = function(g) return ingot(g) end })
  kill("O2", { empty = true })
  M.group = true
  kill("O3", { loot = function(g) return junk(g) end })
  M.group = false
  M.units.target = { guid = guid(777, "X1"), name = "Only Seen", dead = false }
  M.fire("PLAYER_TARGET_CHANGED")
  M.quests = { QUEST, { id = 2, objectives = { { type = "item", text = "Old Beak: 0/1", finished = false } } } }
  M.fire("QUEST_LOG_UPDATE")
  kill("O4", { empty = true })
  M.quests = { QUEST }; M.fire("QUEST_LOG_UPDATE")
  M.fire("PLAYER_LOGOUT")
  eq(ForeverDropsDB.n[777], nil, "a mob you only saw is not written down")
  eq(#ForeverDropsDB.needs, 2, "two lists of wanted items")
  -- 10 days on: a new kill; 5 days later the first ones are older than two weeks
  M.t = M.t + 10 * 86400
  ns = M.load(ADDON_DIR)
  ok(next(ForeverDropsDB.c) == nil, "10 days old: still kept one by one")
  kill("N1", { loot = function(g) return ingot(g) end })
  M.fire("PLAYER_LOGOUT")
  ForeverDropsDB.n[778] = "Seen before 1.5.52"
  M.t = M.t + 5 * 86400
  ns = M.load(ADDON_DIR)
  n, d = ns.Stats(RAIDER, "Lightforge Ingot")
  eq(n, 5, "added up: every kill still counts"); eq(d, 2, "added up: every drop still counts")
  n, d = ns.Stats(RAIDER, "Old Beak")
  eq(n, 1, "added up: a wanted item that never dropped keeps its kills"); eq(d, 0, "and its 0 drops")
  local str = ForeverDropsDB.k[RAIDER]
  ok(str:find("N1,", 1, true) and not str:find("O1,", 1, true), "only the recent kill is kept one by one: " .. str)
  eq(#ForeverDropsDB.needs, 1, "wanted lists nobody refers to are gone")
  ok(ForeverDropsDB.n[778] == nil and ForeverDropsDB.n[RAIDER] == "Bluegill Raider", "names of never killed mobs are cleared, killed ones stay")
  eq((ns.Counts()), 5, "status still counts all kills")
  -- once more, with more old ones on top of the first
  M.fire("PLAYER_LOGOUT")
  M.t = M.t + 15 * 86400
  ns = M.load(ADDON_DIR)
  n, d = ns.Stats(RAIDER, "Lightforge Ingot")
  eq(n, 5, "added up twice: kills"); eq(d, 2, "added up twice: drops")
  eq(ForeverDropsDB.k[RAIDER], nil, "nothing left one by one")
  eq(#ForeverDropsDB.needs, 0, "no wanted lists left")
  kill("N2", { loot = function(g) return ingot(g) end })
  M.fire("PLAYER_LOGOUT")
  -- the merge tool reads them
  local file = M.serialize("ForeverDropsDB", ForeverDropsDB)
  py_write(dir .. "/in2/sven.lua", file)
  local rc2, out2 = py_merge(dir .. "/out2", dir .. "/in2/sven.lua"):match("^(%d+)|(.*)$")
  eq(rc2, "0", "merge tool reads added-up kills: " .. tostring(out2))
  local sh = py_read(dir .. "/out2/Shared.lua")
  ok(sh:find('["Lightforge Ingot"] = {6, 3}', 1, true) ~= nil and sh:find('["Old Beak"] = {1, 0}', 1, true) ~= nil, "merged: 6 kills, 3 ingots")
  -- bundled back: his own are not counted twice, and the added-up ones go
  py_write(dir .. "/addon2/Shared.lua", sh)
  py_write(dir .. "/addon2/Core.lua", core)
  ns = M.load(dir .. "/addon2")
  n, d = ns.Stats(RAIDER, "Lightforge Ingot")
  eq(n, 6, "after the bundle: counted once"); eq(d, 3, "after the bundle: drops once")
  ok(next(ForeverDropsDB.c) == nil and ForeverDropsDB.ct == nil, "the added-up kills are in the bundle: cleared")
  ForeverDropsShared = nil
end

------------------------------------------------------------------ (1.5.52) errors are logged
do
  local logged = {}
  M.EW = { Protect = function(where, fn) return function(...)
    local r = { pcall(fn, ...) }
    if not r[1] then logged[#logged + 1] = where .. ": " .. tostring(r[2]) return end
    return unpack(r, 2)
  end end }
  ns = fresh()
  local real = GetNumLootItems
  GetNumLootItems = function() return 1 end
  M.loot = { { id = 1, name = "x", sources = { guid(RAIDER, "E1"), 1 } } }
  local realStr = strsplit
  strsplit = function() error("boom") end
  M.fire("LOOT_READY")
  strsplit, GetNumLootItems, M.loot = realStr, real, {}
  ok(#logged >= 1 and logged[1]:find("drop rates: ", 1, true) and logged[1]:find("boom", 1, true), "an error in the drop rates is logged: " .. tostring(logged[1]))
  M.EW = nil
end

print_real(string.format("t_drops: %d passed, %d failed", pass, fail))
if fail > 0 then error("tests failed") end
