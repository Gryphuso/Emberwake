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

local d = entry("zones", "Arathi Highlands")
TRY("quick", function() ns.UI_SelectEntry(d.id) f._regions = f._regions
  for _, c in ipairs(FRAMES) do if c.quickList then c:SetText("sto") c._scripts.OnTextChanged(c, true) SHOT("q_quick", f, c.quickList) c:SetText("") c.quickList:Hide() end end end)
TRY("pin", function() ns.UI_OpenQuest(d.id, byName["Stones of Binding"]) ns.Pin_Toggle(d.id, byName["Stones of Binding"]) ADVANCE(1)
  for _, c in ipairs(UIParent._children) do if c._shown and c._kind == "Frame" and c ~= f and RECT(c) then print(c._name, c:GetWidth(), c:GetHeight()) if (c:GetWidth()) > 100 then SHOT("p_" .. tostring(c._name) .. math.floor(c:GetWidth()), c) end end end end)
TRY("menu", function() ns.QuestMenu(f.pinButton, ns.FindQuestDef(byName["Raptor Mastery"])) ADVANCE(.2) for _, c in ipairs(UIParent._children) do if c.anchor and c.buttons then SHOT("p_menu", c) end end end)
TRY("hidden", function()
  local n = 0 EW.char.hidden = EW.char.hidden or {}
  for id, r in pairs(EW.ctx and EW.ctx.cache or {}) do if r and n < 5 then EW.char.hidden[id] = true n = n + 1 end end
  EW.ToggleHiddenPanel(true) ADVANCE(1) SHOT("hidden", QuestReadyHiddenFrame) end)
TRY("mapmenu", function() EW.db.mapButton = true WorldMapFrame._shown = true WorldMapFrame:ClearAllPoints() WorldMapFrame:SetPoint("CENTER", UIParent) WorldMapFrame:SetSize(700, 500) EW.OnWorldMapReady() QuestReadyMapButton:Click() QuestReadyMapMenu:ClearAllPoints() QuestReadyMapMenu:SetParent(UIParent) QuestReadyMapMenu:SetPoint("CENTER", UIParent) SHOT("mapmenu", QuestReadyMapMenu) end)
TRY("tracker", function() print("tracker", EW.db.trackerMode, QuestReadyTracker) if QuestReadyTracker then ADVANCE(1) SHOT("tracker", QuestReadyTracker) end end)
