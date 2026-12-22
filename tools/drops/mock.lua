-- Minimal WoW client mock for ForeverDrops tests.
M = { t = 1765000000, clock = 100, timers = {}, prints = {}, units = {}, loot = {}, quests = {},
      group = false, canLoot = {}, spells = {}, secretGUID = false, events = {} }

function issecretvalue(v) return type(v) == "table" and v.__secret == true end
function time() return M.t end
function GetTime() return M.clock end
function print(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring(select(i, ...)) end M.prints[#M.prints+1] = table.concat(t, " ") end
function strsplit(sep, s)
  local out = {}
  local i = 1
  while true do
    local a, b = s:find(sep, i, true)
    if not a then out[#out+1] = s:sub(i) break end
    out[#out+1] = s:sub(i, a - 1); i = b + 1
  end
  return unpack(out)
end
function hooksecurefunc(obj, name, fn)
  local orig = obj[name]
  obj[name] = function(...) local r = { orig(...) } fn(...) return unpack(r) end
end
C_Timer = { After = function(sec, fn) M.timers[#M.timers+1] = { at = M.clock + sec, fn = fn } end }
function M.advance(sec)
  M.clock = M.clock + sec; M.t = M.t + sec
  local again = true
  while again do
    again = false
    for i, tm in ipairs(M.timers) do
      if tm.at <= M.clock then table.remove(M.timers, i); tm.fn(); again = true; break end
    end
  end
end

-- units: M.units[token] = { guid=, name=, dead=, tapDenied=, threat=, player= , target= }
local function U(t) return M.units[t] end
function UnitExists(t) return U(t) ~= nil or t == "player" end
function UnitIsPlayer(t) return t == "player" or (U(t) and U(t).player) or false end
function UnitGUID(t)
  if M.secretGUID then return { __secret = true } end
  return U(t) and U(t).guid
end
function UnitName(t) if t == "player" then return "Gryph" end return U(t) and U(t).name end
function UnitIsDead(t) return U(t) and U(t).dead or false end
function UnitIsTapDenied(t) return U(t) and U(t).tapDenied or false end
function UnitThreatSituation(who, t) if who == "player" and U(t) and U(t).threat then return 1 end return nil end
function UnitIsUnit(a, b) return false end
function GetRealmName() return "TestRealm" end
function IsInGroup() return M.group end
function IsInInstance() return false end
function CanLootUnit(guid) local v = M.canLoot[guid] if v == nil then return false, false end return v[1], v[2] end
function IsFishingLoot() return false end
C_Spell = { GetSpellName = function(id) return M.spells[id] end }

-- loot: M.loot = { { id=, name=, qty=, quest=, sources = { guid, qty, ... }, money= } }
function GetNumLootItems() return #M.loot end
function GetLootSlotType(i) return M.loot[i].money and 2 or 1 end
function GetLootSlotInfo(i) local l = M.loot[i] return "icon", l.name, l.qty or 1, nil, 1, false, l.quest or false, l.questID end
function GetLootSlotLink(i) local l = M.loot[i] if l.money then return nil end return "|cffffffff|Hitem:" .. l.id .. "::::|h[" .. l.name .. "]|h|r" end
function GetLootSourceInfo(i) return unpack(M.loot[i].sources) end

C_QuestLog = {
  GetNumQuestLogEntries = function() return #M.quests end,
  GetInfo = function(i) return { questID = M.quests[i].id, isHeader = false } end,
  GetQuestObjectives = function(id)
    for _, q in ipairs(M.quests) do if q.id == id then return q.objectives end end
  end,
}

SlashCmdList = {}

-- frames
local function newFrame(name)
  local f = { scripts = {}, name = name }
  function f:RegisterEvent(e) M.events[e] = self end
  function f:SetScript(k, fn) self.scripts[k] = fn end
  function f:GetName() return self.name end
  return f
end
function CreateFrame(_, name) local f = newFrame(name) M.frame = f return f end
function M.fire(event, ...) local f = M.frame f.scripts.OnEvent(f, event, ...) end
function M.update(el) M.frame.scripts.OnUpdate(M.frame, el or 0.5) end

-- tooltip
local function fontString()
  local fs = { text = nil }
  function fs:GetText() return self.text end
  function fs:SetText(t) self.text = t end
  return fs
end
GameTooltip = newFrame("GameTooltip")
GameTooltip.lines = 0
GameTooltip.shows = 0
for i = 1, 30 do _G["GameTooltipTextLeft" .. i] = fontString() end
function GameTooltip:GetUnit() return self.unitName, self.unit end
function GameTooltip:NumLines() return self.lines end
function GameTooltip:Show() self.shows = self.shows + 1 end
function M.tooltip(unit, lines)
  GameTooltip.unit = unit
  GameTooltip.unitName = "x"
  GameTooltip.lines = #lines
  for i, t in ipairs(lines) do _G["GameTooltipTextLeft" .. i].text = t end
  GameTooltip:Show()
end

-- WoW-style SavedVariables writer (as the game writes them)
local function ser(v, ind, out)
  if type(v) == "table" then
    out[#out+1] = "{\n"
    local keys = {}
    for k in pairs(v) do keys[#keys+1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do
      out[#out+1] = ind .. "\t[" .. (type(k) == "string" and string.format("%q", k) or tostring(k)) .. "] = "
      ser(v[k], ind .. "\t", out)
      out[#out+1] = ",\n"
    end
    out[#out+1] = ind .. "}"
  elseif type(v) == "string" then out[#out+1] = string.format("%q", v)
  else out[#out+1] = tostring(v) end
end
function M.serialize(name, v)
  local out = { "\n" .. name .. " = " }
  ser(v, "", out)
  return table.concat(out) .. "\n"
end

M.origShow = GameTooltip.Show
function M.load(dir)
  GameTooltip.Show = M.origShow
  M.timers = {}
  for _, f in ipairs({ "Shared.lua", "Core.lua" }) do
    local chunk = assert(loadfile(dir .. "/" .. f))
    chunk("ForeverDrops", M.EW or {})
  end
  M.fire("ADDON_LOADED", "ForeverDrops")
  return ForeverDrops
end
