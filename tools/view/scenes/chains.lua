local ns = EW.Chains
-- the window at a common size
ns.char.window = { point = "CENTER", relPoint = "CENTER", x = 0, y = 0, w = 876, h = 560 }
local n = 0
for id, q in pairs(QUESTS) do local l = q[5] or 0 if l > 0 and l < 36 and id % 5 ~= 0 then COMPLETED_Q[id] = true n = n + 1 end end
if ns.UI_ProgressChanged then ns.UI_ProgressChanged() end
local byName = {}
for id, q in pairs(QUESTS) do if q[1] then byName[q[1]] = byName[q[1]] or id end end
local function Q(name, t) t = t or {} t[1] = byName[name] or 1 return t end
SETLOG({ "Arathi Highlands", Q("Deep Sea Salvage", { obj = { { text = "0/1 Goggles of Gem Hunting", finished = false, numFulfilled = 0, numRequired = 1, type = "item" } } }), Q("Sunken Treasure"), Q("Stones of Binding", { done = true, obj = { { text = "1/1 Burning Key", finished = true, numFulfilled = 1, numRequired = 1, type = "item" } } }),
  "Stranglethorn Vale", Q("Raptor Mastery", { obj = { { text = "4/10 Lashtail Raptor slain", finished = false, numFulfilled = 4, numRequired = 10, type = "monster" } } }), Q("Panther Mastery"), Q("Tiger Mastery", { done = true }), Q("Investigate the Camp"),
  "Tanaris", Q("Wastewander Justice", { obj = { { text = "0/10 Wastewander Bandit slain", finished = false, numFulfilled = 0, numRequired = 10, type = "monster" }, { text = "0/10 Wastewander Thief slain", finished = false, numFulfilled = 0, numRequired = 10, type = "monster" } } }), Q("Water Pouch Bounty"), Q("The Thirsty Goblin") })
TRY("event", FIRE, "QUEST_LOG_UPDATE") ADVANCE(1)
TRY("open", function() ns.UI_Toggle() ADVANCE(1) end)
local f = _G.EmberwakeChainsFrame
local list = {}
local function entry(cat, name) for _, d in ipairs(ns.entryList) do if ns.EntryName(d) == name or d.name == name then return d end end end
local function shot(n) ADVANCE(.6) SHOT(n, f) end
TRY("arathi", function() ns.UI_SelectEntry(entry("zones", "Arathi Highlands").id) shot("c_zone") end)
TRY("chain", function() local d = entry("zones", "Arathi Highlands") ns.UI_OpenQuest(d.id, byName["Stones of Binding"]) shot("c_chain") end)
TRY("list", function() ns.Detail_Hide() ns.UI_SetEntryView("list") shot("c_list") ns.UI_SetEntryView("tree") end)
for _, v in ipairs({ "log", "tracked", "turnin", "saved", "search" }) do TRY(v, function() ns.UI_SetSearchMode(true, v) shot("c_" .. v) end) end
TRY("collapsed", function() ns.UI_SetSearchMode(false) ns.UI_SetSideCollapsed(true) shot("c_collapsed") ns.UI_SetSideCollapsed(false) end)
TRY("filters", function() f.filtersButton:Click() shot("c_filters") f.filtersButton:Click() end)
TRY("min", function() ns.UI_SetMinimized(true) shot("c_min") ns.UI_SetMinimized(false) end)
TRY("playtime", function() SlashCmdList.EMBERWAKEPLAYTIME("") ADVANCE(1) SHOT("playtime", _G.EmberwakePlayTimeFrame) end)
