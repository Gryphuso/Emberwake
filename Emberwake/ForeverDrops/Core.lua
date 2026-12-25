-- ForeverDrops: records kills and loot on WoW Forever, so real drop rates can be measured.
-- Each install gets its own ID; the save file (SavedVariables\Emberwake.lua) is compact and
-- can be sent back, merged by tools/merge.py, and bundled into Shared.lua of the next version.
local ADDON, EW = ...
if EW and EW.OldAddonLoaded and EW.OldAddonLoaded("ForeverDrops") then return end
local ns = {}
ns.VERSION = "1.1.0"
ns.FORMAT = 1

local RECENT = 900          -- records younger than this (s) stay editable after a /reload
local KEEP = 14 * 86400     -- single kills are kept this long (s); older ones are added up per mob ("condensed")
local COLOR = "|cFF4FC3F7"  -- our percentage colour (light blue; Questie's is grey)
local GATHER = { ["Skinning"] = true, ["Herb Gathering"] = true, ["Mining"] = true,
                 ["Pick Pocket"] = true, ["Disenchant"] = true, ["Fishing"] = true }

local DB                    -- ForeverDropsDB
local sess = {}             -- [tail] = rec   (editable records)
local agg = {}              -- [npc] = { k = checked kills, q = { [name] = {n, d} } }
local needIndex = {}        -- [needString] = index into DB.needs
local seenNames = {}        -- [npc] = name of every mob seen this session (saved once it was killed)
local cutoff = 0            -- own records up to this time are already in Shared.lua
local sharedGroup = {}      -- [tail] = true: group kills already in Shared.lua
local cand = {}             -- [guid] = { npc, tail, threat, seen, done }
local plates = {}           -- [token] = true
local lastGather = -100
local needsDirty, needCache = true, nil
local liveNeeds = nil         -- item names your quests need now (for the tooltip)

---------------------------------------------------------------------------
-- Safe helpers
---------------------------------------------------------------------------
local function secret(v)
  return issecretvalue and issecretvalue(v) or false
end

-- Call fn safely; return its results only when none is secret.
local function safe(fn, ...)
  if type(fn) ~= "function" then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  for i = 2, table.maxn(r) do if secret(r[i]) then return nil end end
  return unpack(r, 2, table.maxn(r))
end
ns.safe = safe

-- errors go into Emberwake's error log (/emberwake report)
local function guard(fn) return EW and EW.Protect and EW.Protect("drop rates", fn) or function(...) return pcall(fn, ...) end end

local function now() return (safe(time)) or 0 end
local function clock() return (safe(GetTime)) or 0 end

local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local function to36(n)
  n = math.floor(n or 0)
  if n <= 0 then return "0" end
  local s = ""
  while n > 0 do
    local d = n % 36
    s = B36:sub(d + 1, d + 1) .. s
    n = (n - d) / 36
  end
  return s
end
ns.to36 = to36

-- "Creature-0-server-instance-zoneUID-npcID-spawnUID" -> npcID, "server-instance-zone-spawn"
local function parseGUID(guid)
  if type(guid) ~= "string" or secret(guid) then return nil end
  local kind, _, s, i, z, npc, spawn = strsplit("-", guid)
  if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
  npc = tonumber(npc)
  if not npc or not spawn then return nil end
  return npc, s .. "-" .. i .. "-" .. z .. "-" .. spawn
end
ns.parseGUID = parseGUID

local function inGroup() return (safe(IsInGroup)) and true or false end

---------------------------------------------------------------------------
-- Quest item objectives you still need (names), from the quest log
---------------------------------------------------------------------------
local function cleanObjective(text)
  if type(text) ~= "string" or secret(text) then return nil end
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  text = text:gsub("%(Complete%)", ""):gsub("%d+%s*/%s*%d+", ""):gsub(":", "")
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return nil end
  return text
end
ns.cleanObjective = cleanObjective

local function scanNeeds()
  local set = {}
  local CQ = C_QuestLog
  local n = CQ and safe(CQ.GetNumQuestLogEntries)
  if type(n) == "number" then
    for i = 1, n do
      local info = safe(CQ.GetInfo, i)
      if type(info) == "table" and not info.isHeader and type(info.questID) == "number" then
        local objs = safe(CQ.GetQuestObjectives, info.questID)
        if type(objs) == "table" then
          for _, o in ipairs(objs) do
            if type(o) == "table" and o.type == "item" and not o.finished then
              local name = cleanObjective(o.text)
              if name then set[name] = true end
            end
          end
        end
      end
    end
  end
  local list = {}
  for name in pairs(set) do list[#list + 1] = name end
  table.sort(list)
  return list
end

local function currentNeedIndex()
  if needsDirty or not needCache then
    local list = scanNeeds()
    if #list == 0 then
      needCache = 0
    else
      local key = table.concat(list, "|")
      local idx = needIndex[key]
      if not idx then
        DB.needs[#DB.needs + 1] = key
        idx = #DB.needs
        needIndex[key] = idx
      end
      needCache = idx
    end
    needsDirty = false
  end
  return needCache
end

---------------------------------------------------------------------------
-- Records:  "tail,time36,flags,items,need"   items = "id" or "id*count" joined by "+"
-- flags: K killed by you/your group (seen), L you opened its loot, E checked: nothing to loot
--        for you, O loot there but only someone else could take it, G you were in a group
---------------------------------------------------------------------------
local function encode(r)
  local items = {}
  for id, c in pairs(r.items) do items[#items + 1] = c > 1 and (id .. "*" .. c) or tostring(id) end
  table.sort(items)
  local flags = ""
  for _, f in ipairs({ "K", "L", "E", "O", "G" }) do if r.f[f] then flags = flags .. f end end
  return r.tail .. "," .. to36(r.t) .. "," .. flags .. "," .. table.concat(items, "+") .. "," ..
      (r.need > 0 and r.need or "")
end
ns.encode = encode

local function decode(npc, s)
  local tail, t, flags, items, need = strsplit(",", s)
  if not tail or not t then return nil end
  local r = { npc = npc, tail = tail, t = tonumber(t, 36) or 0, f = {}, items = {}, need = tonumber(need) or 0 }
  for f in (flags or ""):gmatch("%a") do r.f[f] = true end
  for part in (items or ""):gmatch("[^+]+") do
    local id, c = part:match("^(%d+)%*?(%d*)$")
    if id then r.items[tonumber(id)] = tonumber(c) or 1 end
  end
  return r
end
ns.decode = decode

-- The quest items a kill tells something about: [item name] = did it drop
local function wantedOf(r)
  local names = {}
  if r.need > 0 and DB.needs[r.need] then
    for name in DB.needs[r.need]:gmatch("[^|]+") do names[name] = false end
  end
  for id in pairs(r.items) do
    local name = DB.i[id]
    if name and DB.q[id] then names[name] = true end
  end
  return names
end

local function addCount(q, name, n, d)
  local e = q[name]
  if not e then e = { 0, 0 }; q[name] = e end
  e[1], e[2] = e[1] + n, e[2] + d
end

-- What a record adds to the drop-rate counts (only kills whose loot is known count).
local function apply(r, sign)
  if not (r.f.L or r.f.E) then return end
  if r.t <= cutoff then return end
  if r.f.G and sharedGroup[r.tail] then return end
  local a = agg[r.npc]
  if not a then a = { k = 0, q = {} }; agg[r.npc] = a end
  a.k = a.k + sign
  for name, dropped in pairs(wantedOf(r)) do addCount(a.q, name, sign, dropped and sign or 0) end
end

---------------------------------------------------------------------------
-- Condensed kills (1.5.52): what the kills older than KEEP add up to, so the file stops growing with every kill.
--   DB.c[npc] = "kills,checked|items|wanted"   items  = "id*count+..."          (corpses it was on)
--                                              wanted = "n/d:a.b.c+n:d.e+..."   (n checked kills while the items
--                                                       numbered a, b, c in DB.cn were wanted, d with a drop)
--   DB.ct = time of the newest kill in it. No rate changes by it; only when and by whom each kill was is gone.
---------------------------------------------------------------------------
local function readCondensed(s)
  local head, items, wanted = strsplit("|", s)
  local kills, checked = strsplit(",", head or "")
  local c = { kills = tonumber(kills) or 0, k = tonumber(checked) or 0, i = {}, q = {} }
  for id, n in (items or ""):gmatch("(%d+)%*(%d+)") do c.i[tonumber(id)] = tonumber(n) end
  for group in (wanted or ""):gmatch("[^+]+") do
    local n, d, list = group:match("^(%d+)/?(%d*):(.+)$")
    for idx in (list or ""):gmatch("[^.]+") do
      local name = DB.cn[tonumber(idx, 36) or 0]
      if name then c.q[name] = { tonumber(n), tonumber(d) or 0 } end
    end
  end
  return c
end
ns.readCondensed = readCondensed

local function writeCondensed(c, numberOf)
  local items, groups, keys, wanted = {}, {}, {}, {}
  for id, n in pairs(c.i) do items[#items + 1] = id .. "*" .. n end
  table.sort(items)
  for name, e in pairs(c.q) do
    local key = e[2] > 0 and (e[1] .. "/" .. e[2]) or tostring(e[1])
    if not groups[key] then groups[key] = {}; keys[#keys + 1] = key end
    table.insert(groups[key], numberOf(name))
  end
  table.sort(keys)
  for _, key in ipairs(keys) do
    table.sort(groups[key])
    for i, n in ipairs(groups[key]) do groups[key][i] = to36(n) end
    wanted[#wanted + 1] = key .. ":" .. table.concat(groups[key], ".")
  end
  return c.kills .. "," .. c.k .. "|" .. table.concat(items, "+") .. "|" .. table.concat(wanted, "+")
end

-- Adds these old kills to the condensed ones
local function condense(old)
  local number = {}
  for i, name in ipairs(DB.cn) do number[name] = i end
  local function numberOf(name)
    if not number[name] then DB.cn[#DB.cn + 1] = name; number[name] = #DB.cn end
    return number[name]
  end
  local sums = {}
  for _, r in ipairs(old) do
    local c = sums[r.npc]
    if not c then c = readCondensed(DB.c[r.npc] or ""); sums[r.npc] = c end
    c.kills = c.kills + 1
    if r.f.L or r.f.E then
      c.k = c.k + 1
      for id in pairs(r.items) do c.i[id] = (c.i[id] or 0) + 1 end
      for name, dropped in pairs(wantedOf(r)) do addCount(c.q, name, 1, dropped and 1 or 0) end
    end
    DB.ct = math.max(DB.ct or 0, r.t)
  end
  for npc, c in pairs(sums) do DB.c[npc] = writeCondensed(c, numberOf) end
end

-- Lists of wanted items no kept kill refers to any more go; the others get new numbers.
local function tidyNeeds()
  local map, needs = {}, {}
  local function renumber(i)
    if not i or i <= 0 or not DB.needs[i] then return 0 end
    if not map[i] then needs[#needs + 1] = DB.needs[i]; map[i] = #needs end
    return map[i]
  end
  for npc, str in pairs(DB.k) do
    DB.k[npc] = str:gsub(",(%d+)%f[;%z]", function(i)
      local n = renumber(tonumber(i))
      return "," .. (n > 0 and n or "")
    end)
  end
  for _, r in pairs(sess) do r.need = renumber(r.need) end
  DB.needs, needIndex = needs, {}
  for i, key in ipairs(needs) do needIndex[key] = i end
  needsDirty, needCache = true, nil
end

local function getRec(npc, tail)
  local r = sess[tail]
  if not r then
    r = { npc = npc, tail = tail, t = now(), f = {}, items = {}, need = currentNeedIndex() }
    if inGroup() then r.f.G = true end
    if seenNames[npc] then DB.n[npc] = seenNames[npc] end
    sess[tail] = r
  end
  return r
end

-- Change a record and keep the counts right.
local function update(npc, tail, fn)
  local r = getRec(npc, tail)
  apply(r, -1)
  fn(r)
  apply(r, 1)
  return r
end

local function flush()
  -- Write editable records into the compact strings (called at logout / reload).
  local by = {}
  for _, r in pairs(sess) do
    local list = by[r.npc]
    if not list then list = {}; by[r.npc] = list end
    list[#list + 1] = encode(r)
  end
  for npc, list in pairs(by) do
    table.sort(list)
    local old = DB.k[npc]
    DB.k[npc] = (old and old ~= "" and (old .. ";") or "") .. table.concat(list, ";")
  end
end
ns.flush = flush

local function load()
  local t0 = now()
  for k, key in ipairs(DB.needs) do needIndex[key] = k end
  local S = ForeverDropsShared
  if type(S) == "table" then
    if type(S.upto) == "table" and type(S.upto[DB.id]) == "number" then cutoff = S.upto[DB.id] end
    if type(S.g) == "string" then for tail in S.g:gmatch("[^;]+") do sharedGroup[tail] = true end end
  end
  -- the condensed kills are in the bundled data by now, or count along
  if DB.ct and cutoff >= DB.ct then DB.c, DB.cn, DB.ct = {}, {}, nil end
  for npc, s in pairs(DB.c) do
    local c = readCondensed(s)
    local a = { k = c.k, q = {} }
    for name, e in pairs(c.q) do a.q[name] = { e[1], e[2] } end
    agg[npc] = a
  end
  local old = {}
  for npc, str in pairs(DB.k) do
    local keep = {}
    for s in str:gmatch("[^;]+") do
      local r = decode(npc, s)
      if r then
        if r.t >= t0 - RECENT and not sess[r.tail] then
          sess[r.tail] = r
        elseif r.t < t0 - KEEP then
          -- (one that is in the bundled data already can go altogether)
          if r.t > cutoff and not (r.f.G and sharedGroup[r.tail]) then old[#old + 1] = r end
        else
          keep[#keep + 1] = s
        end
        apply(r, 1)
      end
    end
    DB.k[npc] = #keep > 0 and table.concat(keep, ";") or nil
  end
  if #old > 0 then condense(old) end
  tidyNeeds()
  -- names of mobs that were only seen, never killed
  local killed = {}
  for _, r in pairs(sess) do killed[r.npc] = true end
  for npc in pairs(DB.n) do
    if not (killed[npc] or DB.k[npc] or DB.c[npc]) then DB.n[npc] = nil end
  end
end

---------------------------------------------------------------------------
-- Kills: units you can see (target, mouseover, nameplates, party targets) that die
-- after fighting you or your group, and that are not tagged by someone else.
---------------------------------------------------------------------------
local GROUP = { "player", "pet", "party1", "party2", "party3", "party4",
                "partypet1", "partypet2", "partypet3", "partypet4" }

local function engaged(token)
  for _, who in ipairs(GROUP) do
    if safe(UnitExists, who) then
      if safe(UnitThreatSituation, who, token) ~= nil then return true end
      if safe(UnitIsUnit, token .. "target", who) then return true end
    end
  end
  return false
end

local function checkLoot(guid, npc, tail)
  local has, can = safe(CanLootUnit, guid)
  if type(has) ~= "boolean" then return nil end
  return has, can
end

local function onKill(guid, npc, tail)
  update(npc, tail, function(r) r.f.K = true end)
  local misses = 0
  local function check()
    local r = sess[tail]
    if not r or r.f.L or r.f.E then return end
    local has, can = checkLoot(guid, npc, tail)
    if has == nil then return end
    if has and can == false then
      update(npc, tail, function(x) x.f.O = true end)
    elseif not has then
      misses = misses + 1
      if misses >= 2 then update(npc, tail, function(x) x.f.E = true end) end
    end
  end
  ns.After(1.5, check)
  ns.After(4, check)
end
ns.onKill = onKill

function ns.After(sec, fn)
  if C_Timer and C_Timer.After then C_Timer.After(sec, guard(fn)) end
end

local function scan(token)
  if not safe(UnitExists, token) then return end
  if safe(UnitIsPlayer, token) then return end
  local guid = safe(UnitGUID, token)
  local npc, tail = parseGUID(guid)
  if not npc then return end
  local name = safe(UnitName, token)
  if type(name) == "string" and name ~= "" then seenNames[npc] = name end
  local dead = safe(UnitIsDead, token)
  if dead == nil then return end
  local c = cand[guid]
  if not dead then
    if not c then c = { npc = npc, tail = tail }; cand[guid] = c end
    c.seen = clock()
    if not c.threat then c.threat = engaged(token) end
  elseif c and c.threat and not c.done then
    if safe(UnitIsTapDenied, token) ~= true then
      c.done = true
      onKill(guid, npc, tail)
    end
  end
end
ns.scan = scan

local TOKENS = { "target", "focus", "mouseover", "pettarget",
                 "party1target", "party2target", "party3target", "party4target" }

local function scanAll()
  for _, t in ipairs(TOKENS) do scan(t) end
  for t in pairs(plates) do scan(t) end
  local c = clock()
  for guid, e in pairs(cand) do
    if c - (e.seen or 0) > 600 then cand[guid] = nil end
  end
end
ns.scanAll = scanAll

---------------------------------------------------------------------------
-- Loot
---------------------------------------------------------------------------
local function onLoot()
  if clock() - lastGather < 3 then return end
  if safe(IsFishingLoot) then return end
  local n = safe(GetNumLootItems)
  if type(n) ~= "number" then return end
  local tgt = safe(UnitGUID, "target")
  local tgtAlive = tgt and safe(UnitIsDead, "target") == false
  for slot = 1, n do
    local slotType = safe(GetLootSlotType, slot)
    local _, name, qty, _, _, _, isQuest, questID = safe(GetLootSlotInfo, slot)
    local link = safe(GetLootSlotLink, slot)
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
    if slotType ~= nil and slotType ~= 1 then id = nil end
    if id then
      if type(name) == "string" and name ~= "" then DB.i[id] = name end
      if isQuest then DB.q[id] = (type(questID) == "number" and questID > 0) and questID or 1 end
    end
    local src = { safe(GetLootSourceInfo, slot) }
    for i = 1, #src, 2 do
      local guid, count = src[i], tonumber(src[i + 1]) or tonumber(qty) or 1
      local npc, tail = parseGUID(guid)
      if npc and not (tgtAlive and guid == tgt) then
        update(npc, tail, function(r)
          r.f.L = true
          if id and count > 0 and (r.items[id] or 0) < count then r.items[id] = count end
        end)
      end
    end
  end
end
ns.onLoot = onLoot

---------------------------------------------------------------------------
-- Stats and tooltip
---------------------------------------------------------------------------
-- needKills, drops for (npc, item name): bundled data + your own newer data.
function ns.Stats(npc, name)
  local n, d = 0, 0
  local S = ForeverDropsShared
  local m = type(S) == "table" and type(S.m) == "table" and S.m[npc]
  if type(m) == "table" and type(m.q) == "table" and type(m.q[name]) == "table" then
    n, d = n + (m.q[name][1] or 0), d + (m.q[name][2] or 0)
  end
  local a = agg[npc]
  if a and a.q[name] then n, d = n + a.q[name][1], d + a.q[name][2] end
  return n, d
end

function ns.Names(npc)
  local names = {}
  local S = ForeverDropsShared
  local m = type(S) == "table" and type(S.m) == "table" and S.m[npc]
  if type(m) == "table" and type(m.q) == "table" then for k in pairs(m.q) do names[k] = true end end
  if agg[npc] then for k in pairs(agg[npc].q) do names[k] = true end end
  -- the items your quests need right now (also right after you picked up a new quest)
  if not liveNeeds then liveNeeds = scanNeeds() end
  for _, k in ipairs(liveNeeds) do names[k] = true end
  return names
end

function ns.Format(n, d)
  if n <= 0 then return COLOR .. "[no kills yet]|r" end
  local p = 100 * d / n
  local ps = p >= 10 and string.format("%.0f", p) or string.format("%.1f", p)
  return COLOR .. "[" .. ps .. "% of " .. n .. "]|r"
end

-- Put our rate behind Questie's "[80%]" on its objective lines of a mob tooltip. When Questie has
-- no rate for that item (WoW Forever's own mobs and items), it goes at the end of the objective line.
local busy = false
function ns.DecorateTooltip(tip)
  if busy or not DB or DB.tooltip == false then return end
  if safe(IsInInstance) then return end
  local _, unit = safe(tip.GetUnit, tip)
  if not unit then return end
  local npc = parseGUID(safe(UnitGUID, unit))
  if not npc then return end
  local names
  local changed = false
  local prefix = tip:GetName() or "GameTooltip"
  for i = 2, (safe(tip.NumLines, tip) or 0) do
    local fs = _G[prefix .. "TextLeft" .. i]
    local text = fs and safe(fs.GetText, fs)
    local questie = type(text) == "string" and text:find("%%]|r") ~= nil
    local plain = type(text) == "string" and text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or ""
    -- An objective line: Questie's "[80%]" on it, or a "0/1" counter (Questie's line without a rate)
    if type(text) == "string" and not text:find(COLOR, 1, true)
        and (questie or plain:find("%d+%s*/%s*%d+")) then
      names = names or ns.Names(npc)
      local best
      for name in pairs(names) do
        if plain:find(name, 1, true) and (not best or #name > #best) then best = name end
      end
      if best then
        local new
        if questie then
          local s, e = text:find("%%]|r")
          new = text:sub(1, e) .. " " .. ns.Format(ns.Stats(npc, best)) .. text:sub(e + 1)
        else
          new = text .. "  " .. ns.Format(ns.Stats(npc, best))
        end
        pcall(fs.SetText, fs, new)
        changed = true
      end
    end
  end
  if changed then
    busy = true
    pcall(tip.Show, tip)
    busy = false
  end
end

---------------------------------------------------------------------------
-- Status / slash
---------------------------------------------------------------------------
local function say(msg) print("|cffff9933Emberwake|r: " .. msg) end
ns.say = say

function ns.Counts()
  local recs, bytes = 0, 0
  for _, s in pairs(DB.k) do
    bytes = bytes + #s + 12
    for _ in s:gmatch("[^;]+") do recs = recs + 1 end
  end
  for _ in pairs(sess) do recs = recs + 1; bytes = bytes + 45 end
  for _, s in pairs(DB.c) do
    bytes = bytes + #s + 12
    recs = recs + (tonumber(s:match("^%d+")) or 0)
  end
  for _, s in pairs(DB.cn) do bytes = bytes + #s + 8 end
  for _, s in pairs(DB.needs) do bytes = bytes + #s + 8 end
  for _, s in pairs(DB.n) do bytes = bytes + #s + 16 end
  for _, s in pairs(DB.i) do bytes = bytes + #s + 16 end
  return recs, bytes
end

local function status()
  local recs, bytes = ns.Counts()
  local looted = 0
  for _, a in pairs(agg) do looted = looted + a.k end
  say("drop rates v" .. ns.VERSION .. "  ID: |cFFFFFFFF" .. DB.id .. "|r")
  say(recs .. " kills/corpses recorded, " .. looted .. " with known loot (not yet in the bundle). File about "
      .. string.format("%.0f", bytes / 1024) .. " KB.")
  local S = ForeverDropsShared
  if type(S) == "table" and type(S.built) == "string" then
    say("Bundled data: " .. (S.built or "?") .. ", " .. (S.files or 0) .. " files merged.")
  end
  say("File: WTF\\Account\\<account>\\SavedVariables\\Emberwake.lua (saved at /reload or logout).")
  say("Drop rates next to Questie's: " .. (DB.tooltip == false and "off" or "on") .. "  (/fdrops tooltip)")
end

local function targetReport()
  local npc = parseGUID(safe(UnitGUID, "target"))
  if not npc then say("Target a mob first.") return end
  say((DB.n[npc] or seenNames[npc] or npc) .. ":")
  local any = false
  for name in pairs(ns.Names(npc)) do
    local n, d = ns.Stats(npc, name)
    say("  " .. name .. " " .. d .. "/" .. n .. " " .. ns.Format(n, d))
    any = true
  end
  if not any then say("  no quest-item data yet") end
end

-- the Drop rates page of Emberwake's settings
if EW and EW.Options then
  local O = EW.Options
  O.Add("drops", "Drop rates", { kind = "note", id = "fd.about",
    text = "Emberwake writes down which quest items drop from the mobs you kill, and shows the drop rate it measured next to Questie's in the mob's tooltip." })
  O.Add("drops", "Drop rates", { kind = "check", id = "fd.tooltip", label = "Measured drop rates in mob tooltips",
    get = function() return DB ~= nil and DB.tooltip ~= false end,
    set = function(on) if DB then DB.tooltip = on and true or false end end })
  O.Add("drops", "Drop rates", { kind = "buttons", id = "fd.buttons", buttons = {
    { "Status in chat", function() status() end, "How many kills and drops are recorded (/fdrops)." },
    { "Target's drops in chat", function() targetReport() end, "What your target dropped so far (/fdrops target)." },
  } })
end

SLASH_FOREVERDROPS1 = "/fdrops"
SLASH_FOREVERDROPS2 = "/foreverdrops"
SlashCmdList = SlashCmdList or {}
SlashCmdList.FOREVERDROPS = function(msg)
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "tooltip" then
    DB.tooltip = DB.tooltip == false
    say("Drop rates next to Questie's: " .. (DB.tooltip and "on" or "off"))
  elseif msg == "target" then
    targetReport()
  else
    status()
  end
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
local function newID()
  local a = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
  local s = ""
  for _ = 1, 8 do
    local k = math.random(1, #a)
    s = s .. a:sub(k, k)
  end
  return "FD-" .. s
end
ns.newID = newID

function ns.Init()
  ForeverDropsDB = type(ForeverDropsDB) == "table" and ForeverDropsDB or {}
  DB = ForeverDropsDB
  local fresh = DB.id == nil
  if type(DB.id) ~= "string" then DB.id = newID() end
  DB.format = ns.FORMAT
  DB.made = DB.made or now()
  DB.addon = ns.VERSION
  for _, k in ipairs({ "k", "n", "i", "q", "needs", "chars", "c", "cn" }) do
    if type(DB[k]) ~= "table" then DB[k] = {} end
  end
  if type(DB.ct) ~= "number" then DB.ct = nil end
  local name, realm = safe(UnitName, "player"), safe(GetRealmName)
  if name then DB.chars[name .. "-" .. (realm or "?")] = now() end
  sess, agg, needIndex, sharedGroup, cutoff = {}, {}, {}, {}, 0
  needsDirty = true
  load()
  ns.DB = DB
  if fresh then
    say("is now recording kills and loot. Your ID is " .. DB.id .. ". Type /fdrops for status.")
  end
end

local f = CreateFrame("Frame")
ns.frame = f
local EVENTS = { "ADDON_LOADED", "PLAYER_LOGOUT", "LOOT_READY", "QUEST_LOG_UPDATE",
  "UNIT_HEALTH", "UNIT_FLAGS", "UNIT_THREAT_LIST_UPDATE", "PLAYER_TARGET_CHANGED",
  "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
  "UNIT_SPELLCAST_SUCCEEDED" }
for _, e in ipairs(EVENTS) do pcall(f.RegisterEvent, f, e) end

f:SetScript("OnEvent", guard(function(_, event, a1, a2, a3)
  if event == "ADDON_LOADED" then
    if a1 == ADDON then ns.Init() end
    return
  end
  if not DB then return end
  if event == "PLAYER_LOGOUT" then
    flush()
  elseif event == "LOOT_READY" then
    onLoot()
  elseif event == "QUEST_LOG_UPDATE" then
    needsDirty = true
    liveNeeds = nil
  elseif event == "NAME_PLATE_UNIT_ADDED" then
    plates[a1] = true; scan(a1)
  elseif event == "NAME_PLATE_UNIT_REMOVED" then
    scan(a1); plates[a1] = nil
  elseif event == "PLAYER_TARGET_CHANGED" then
    scan("target")
  elseif event == "UPDATE_MOUSEOVER_UNIT" then
    scan("mouseover")
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    if a1 == "player" then
      local sid = a3
      local name = nil
      if type(sid) == "number" and not secret(sid) then
        name = (C_Spell and safe(C_Spell.GetSpellName, sid)) or safe(GetSpellInfo, sid)
      end
      if name and GATHER[name] then lastGather = clock() end
    end
  elseif type(a1) == "string" then
    scan(a1)
  end
end))

local acc = 0
local safeScan = guard(scanAll)
f:SetScript("OnUpdate", function(_, el)
  acc = acc + (el or 0)
  if acc < 0.3 or not DB then return end
  acc = 0
  safeScan()
end)

if GameTooltip and hooksecurefunc then
  pcall(hooksecurefunc, GameTooltip, "Show", guard(ns.DecorateTooltip))
end

_G.ForeverDrops = ns
