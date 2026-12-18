-- Minimal WoW client mock for the PlayTime module.
M = { t = 1765620000, clock = 1000, timers = {}, tickers = {}, prints = {}, events = {},
      p = { afk = false, taxi = false, dead = false, combat = false, speed = 0, mounted = false, resting = false,
            hp = 100, hpMax = 100, mana = 100, manaMax = 100, level = 20, xp = 0, xpMax = 1000, money = 0,
            facing = 1, instance = "none", zone = "Elwynn Forest" },
      cursor = { 100, 100 }, quests = {}, spells = {}, secret = false, mapShown = false, noPos = true }
SECRET = setmetatable({}, { __index = function() error("secret value used") end })
function issecretvalue(v) return v == SECRET end
local function sv(v) if M.secret then return SECRET end return v end
function time() return M.t end
function GetTime() return M.clock end
function date(fmt, t)
  t = t or M.t
  if fmt == "*t" then return { hour = 12, min = 0, sec = 0 } end
  if fmt == "%Y-%m-%d" then return t >= 1765620000 + 43200 and "2025-12-14" or "2025-12-13" end
  return os.date("!" .. fmt, t)
end
function print(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring(select(i, ...)) end M.prints[#M.prints+1] = table.concat(t, " ") end
C_Timer = {
  After = function(s, fn) M.timers[#M.timers+1] = { at = M.clock + s, fn = fn } end,
  NewTicker = function(s, fn) M.tickers[#M.tickers+1] = fn return {} end,
}
-- advance n seconds, one tick a second
function M.run(n, each)
  for _ = 1, n do
    M.clock = M.clock + 1; M.t = M.t + 1
    if each then each() end
    for i = #M.timers, 1, -1 do local tm = M.timers[i] if tm.at <= M.clock then table.remove(M.timers, i) tm.fn() end end
    for _, fn in ipairs(M.tickers) do fn() end
  end
end
function M.wiggle() M.cursor[1] = M.cursor[1] + 5 end
local P = M.p
function UnitName(u) if u == "player" then return "Gryph" end return M.targetName end
function GetRealmName() return "Realm" end
function UnitGUID(u) if u == "player" then return "Player-1" end end
function UnitLevel() return P.level end
function UnitIsAFK() return sv(P.afk) end
function UnitOnTaxi() return P.taxi end
function UnitIsDeadOrGhost() return P.dead end
function UnitAffectingCombat() return P.combat end
function UnitCanAttack() return true end
function GetUnitSpeed() return sv(P.speed) end
function IsPlayerMoving() return P.speed > 0 end
function IsMounted() return P.mounted end
function IsResting() return P.resting end
function UnitHealth() return sv(P.hp) end
function UnitHealthMax() return P.hpMax end
function UnitPower() return sv(P.mana) end
function UnitPowerMax() return P.manaMax end
function UnitXP() return P.xp end
function UnitXPMax() return P.xpMax end
function GetMoney() return P.money end
function GetPlayerFacing() return P.facing end
function UnitPosition() if M.noPos then return nil end return sv(P.y or 0), P.x or 0, 0, P.inst or 0 end
function GetCursorPosition() return M.cursor[1], M.cursor[2] end
function IsInInstance() return P.instance ~= "none", P.instance end
function GetInstanceInfo() return M.instanceName or P.zone end
function GetRealZoneText() return P.zone end
C_Spell = { GetSpellName = function(id) return M.spells[id] end }
C_QuestLog = {
  GetNumQuestLogEntries = function() return #M.quests end,
  GetInfo = function(i) local q = M.quests[i] return { questID = q.id, title = q.title, level = q.level, isHeader = false } end,
  GetTitleForQuestID = function(id) for _, q in ipairs(M.quests) do if q.id == id then return q.title end end end,
  GetLogIndexForQuestID = function(id) for i, q in ipairs(M.quests) do if q.id == id then return i end end end,
  IsComplete = function(id) for _, q in ipairs(M.quests) do if q.id == id then return q.done end end return false end,
}
SlashCmdList = {}
UISpecialFrames = {}
-- frames: any unknown method is a no-op; events and scripts are kept
local FrameMT = {}
FrameMT.__index = function(self, k)
  if k == "RegisterEvent" then return function(s, e) M.events[e] = true; M.frame = M.frame or s end end
  if k == "SetScript" then return function(s, n, fn) rawset(s, "_" .. n, fn) end end
  if k == "GetScript" then return function(s, n) return rawget(s, "_" .. n) end end
  if k == "CreateFontString" or k == "CreateTexture" then return function() return setmetatable({ kind = k }, FrameMT) end end
  if k == "SetText" then return function(s, t) rawset(s, "text", t) end end
  if k == "Show" then return function(s) rawset(s, "shown", true) end end
  if k == "IsShown" then return function(s) return rawget(s, "shown") or false end end
  return function() end
end
function CreateFrame(kind, name) local f = setmetatable({ kind = kind, name = name }, FrameMT) if name then _G[name] = f end return f end
UIParent = CreateFrame("Frame")
WorldMapFrame = setmetatable({}, { __index = function(_, k) if k == "IsShown" then return function() return M.mapShown end end end })
function M.fire(e, ...) local f = M.frame f._OnEvent(f, e, ...) end
FAILS, OKS = 0, 0
function check(c, msg) if c then OKS = OKS + 1 print_ok("ok   " .. msg) else FAILS = FAILS + 1 print_ok("FAIL " .. msg) end end
print_ok = _G.io and function(s) io.write(s, "\n") end
