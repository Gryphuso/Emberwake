dofile(SIM .. "/lib.lua")
local function section(t) print("== " .. t) end
local CUR          -- the addon as loaded now
-- The quests as QuestReady's list shows them, top to bottom; and the game's watch list must hold
-- exactly those quests (in any order)
local function watches()
    local T = CUR and CUR.Tracker
    if not (T and CUR.db.trackerMode and QuestReadyTracker and QuestReadyTracker:IsShown()) then return table.concat(WATCHES, ",") end
    local ids, set, w = {}, {}, {}
    for _, r in ipairs(T.rows) do ids[#ids + 1] = r.id; set[r.id] = true end
    for _, id in ipairs(WATCHES) do w[id] = true end
    local same = true
    for id in pairs(set) do if not w[id] then same = false end end
    for id in pairs(w) do if not set[id] then same = false end end
    if not (CUR.char.tracker.folded) then
        check(same, "the watch list holds the listed quests: listed " .. table.concat(ids, ",") .. " watched " .. table.concat(WATCHES, ","))
    end
    return table.concat(ids, ",")
end
local function setLog()
    QUESTLOG = {
        { header = "Elwynn Forest" }, { id = 101, level = 10, title = "A" }, { id = 102, level = 7, title = "B" }, { id = 103, level = 12, title = "C" },
        { header = "Westfall" }, { id = 201, level = 14, title = "D" }, { id = 202, level = 11, title = "E" },
        { header = "Mage" }, { id = 301, level = 10, title = "F" },
    }
end
local function start(opts)
    local ns = boot({ level = 10 })
    CUR = ns
    ns.db.trackerAutoTick = false       -- has a section of its own below
    setLog()
    WATCHES = { 201, 101 }
    for k, v in pairs(opts or {}) do _G[k] = v end
    return ns
end
local function enable(ns)
    Questie.db.profile.trackerEnabled = false     -- Questie's own tracker already off
    ns.db.trackerMode = true; ns.SettingChanged("trackerMode"); ADVANCE(2)
end
local function rowOf(id) for _, r in ipairs(CUR.Tracker.rows) do if r.id == id then return r end end end
local function nameAbove(id) local r = rowOf(id) return r and r.nameAbove end
local function headers()
    local out = {}
    for _, f in ipairs(FRAMES) do
        if f.line and f.text and f.up and f._shown and f.text._text then out[#out + 1] = f.text._text end
    end
    table.sort(out)
    return table.concat(out, ",")
end
section("off by default: nothing is touched")
local ns = start()
ADVANCE(3)
check(watches() == "201,101", "watches untouched while off: " .. watches())
check(QuestReadyTrackerButton == nil and not (QuestReadyTracker and QuestReadyTracker:IsShown()), "no list and no button while off")
check(ObjectiveTrackerFrame:IsShown(), "the game's tracker stays as it is")

section("switching on asks about Questie's tracker")
ns.db.trackerMode = true; ns.SettingChanged("trackerMode")
check(POPUP_SHOWN and POPUP_SHOWN.name == "QUESTREADY_QUESTIE_TRACKER", "popup asks to switch Questie's tracker off")
StaticPopupDialogs.QUESTREADY_QUESTIE_TRACKER.OnAccept()
check(Questie.db.profile.trackerEnabled == false and RELOADED == true and ns.db.restore.questieTracker == true, "Questie tracker off + reload")
ADVANCE(2)
check(watches() == "102,101,103", "current region, lowest level first: " .. watches())
check(not ObjectiveTrackerFrame:IsShown() and QuestReadyTracker:IsShown(), "the list takes the game's tracker's place")
check(select(2, QuestReadyTracker:GetPoint(1)) == ObjectiveTrackerFrame, "standing where the game's tracker stands")
check(QuestReadyTrackerButton and QuestReadyTrackerButton:IsShown() and QuestReadyTrackerButton.text._text == "Regions and categories", "button shows the region")
noErrors("enable")

section("entering a region switches to it")
ZONE = "Westfall"; FIRE("ZONE_CHANGED_NEW_AREA"); ADVANCE(2)
check(watches() == "202,201", "Westfall by level: " .. watches())
check(QuestReadyTrackerButton.text._text == "Regions and categories", "button follows")

section("the menu lists regions; ticking adds one, unticking takes it away")
local function menuItem(name) for _, it in ipairs(MENU.items) do if it.data == name then return it end end end
QuestReadyTrackerButton:Click()
local names = {}
for _, it in ipairs(MENU.items) do if it.data then names[#names + 1] = it.data .. (it.selected and "*" or "") end end
check(table.concat(names, " | ") == "Elwynn Forest | Mage | Westfall*", "menu: " .. table.concat(names, " | "))
check(menuItem("Westfall").text:find("you are here", 1, true) and menuItem("Mage").text:find("(1)", 1, true), "labels: count and where you are")
menuItem("Mage").click(); ADVANCE(2)
check(watches() == "202,201,301", "Westfall, then Mage underneath: " .. watches())
check(QuestReadyTrackerButton.text._text == "Regions and categories", "button names the first region: " .. tostring(QuestReadyTrackerButton.text._text))
menuItem("Elwynn Forest").click(); ADVANCE(2)
check(watches() == "202,201,301,102,101,103", "three regions, each by level: " .. watches())
menuItem("Westfall").click(); ADVANCE(2)       -- untick the region you are in
check(watches() == "301,102,101,103", "the current region can be taken away: " .. watches())
FIRE("ZONE_CHANGED"); ADVANCE(2)               -- moving around inside the same zone
check(watches() == "301,102,101,103", "and stays away while you remain in the zone")
ZONE = "Duskwood"; FIRE("ZONE_CHANGED_NEW_AREA"); ADVANCE(2)
check(watches() == "301,102,101,103", "entering a region without quests: ticked regions stay: " .. watches())
check(QuestReadyTrackerButton:IsShown() and QuestReadyTrackerButton.text._text == "Regions and categories", "button: " .. tostring(QuestReadyTrackerButton.text._text))
ZONE = "Westfall"; FIRE("ZONE_CHANGED_NEW_AREA"); ADVANCE(2)
check(watches() == "202,201,301,102,101,103", "the region you enter comes first: " .. watches())
QuestReadyTrackerButton:Click()
check(menuItem("Duskwood") ~= nil and (menuItem("Duskwood").sub or ""):find("Visited, no quests (1)", 1, true),
    "(1.5.48) visited region without quests is in the submenu \"Visited, no quests\"")
for _, it in ipairs(MENU.items) do if it.text == "Only the region I'm in" then it.click() end end
ADVANCE(2)
check(watches() == "202,201", "'Only the region I'm in' resets: " .. watches())
ZONE = "Elwynn Forest"; FIRE("ZONE_CHANGED_NEW_AREA"); ADVANCE(2)
check(watches() == "102,101,103", "back to following: " .. watches())
noErrors("regions")

section("tracking and untracking by hand is remembered")
C_QuestLog.RemoveQuestWatch(101); ADVANCE(2)
check(watches() == "102,103", "untracked quest stays away: " .. watches())
-- (2.67) ticking quests in the quest log yourself pins them: any number, each listed under its own
-- region's name without switching that region on, until you untick it
C_QuestLog.AddQuestWatch(201); ADVANCE(2)
check(watches() == "102,103,201", "a quest of an unticked region tracked by hand: pinned at the bottom, alone: " .. watches())
check(not ns.char.tracker.regions["Westfall"] and ns.char.tracker.pins[201], "its region isn't switched on, the quest is pinned")
check(ns.Tracker.assigned[201] == "Westfall", "under Westfall's name: " .. tostring(ns.Tracker.assigned[201]))
Enum.QuestWatchType = Enum.QuestWatchType or { Automatic = 0, Manual = 1 }
C_QuestLog.GetQuestWatchType = function(id) return 1 end
C_QuestLog.AddQuestWatch(301); ADVANCE(2)
check(watches() == "102,103,201,301", "a second one, another region: both pinned, in the order you pinned them: " .. watches())
C_QuestLog.AddQuestWatch(202); ADVANCE(2)
check(watches() == "102,103,202,201,301", "a third, same region as the first: grouped under Westfall, lowest level first: " .. watches())
ns.Tracker.ToggleRegion("Westfall"); ADVANCE(2)
check(watches() == "102,103,202,201,301", "Westfall ticked: all its quests, the pinned ones among them: " .. watches())
ns.Tracker.ToggleRegion("Westfall"); ADVANCE(2)
check(watches() == "102,103,202,201,301", "unticked again: the pinned ones stay: " .. watches())
C_QuestLog.RemoveQuestWatch(202); ADVANCE(2)
C_QuestLog.RemoveQuestWatch(201); ADVANCE(2)
C_QuestLog.RemoveQuestWatch(301); ADVANCE(2)
check(watches() == "102,103" and not next(ns.char.tracker.pins), "untracked by you: unpinned and gone: " .. watches())
check(not ns.char.tracker.untracked[201] and not ns.char.tracker.untracked[301], "and not remembered as untracked (their regions aren't listed)")
-- the game's own (automatic) tracking pins nothing
C_QuestLog.GetQuestWatchType = function(id) return 0 end
C_QuestLog.AddQuestWatch(202); ADVANCE(2)
check(watches() == "102,103" and not ns.char.tracker.pins[202], "automatic tracking by the game: not pinned: " .. watches())
C_QuestLog.GetQuestWatchType = nil
check(watches() == "102,103", "back: " .. watches())
SUPERTRACKED = 201; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
check(watches() == "201,102,103", "the quest you have selected is listed, whatever its region, on top: " .. watches())
ZONE = "Westfall"; FIRE("ZONE_CHANGED_NEW_AREA"); ADVANCE(2)
ZONE = "Elwynn Forest"; FIRE("ZONE_CHANGED_NEW_AREA"); ADVANCE(2)
check(watches() == "201,102,103", "and survives switching regions: " .. watches())
C_QuestLog.AddQuestWatch(101); ADVANCE(2)
check(watches() == "201,102,101,103", "tracking it again brings it back in place: " .. watches())
SUPERTRACKED = 301; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
check(watches() == "301,102,101,103", "another quest selected: the previous one goes: " .. watches())
SUPERTRACKED = nil; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
check(watches() == "102,101,103", "nothing selected: only the ticked regions: " .. watches())

section("new quests")
table.insert(QUESTLOG, 6, { id = 203, level = 9, title = "G" })      -- accepted, belongs to Westfall
FIRE("QUEST_ACCEPTED", 203); C_QuestLog.AddQuestWatch(203); ADVANCE(2)   -- the game tracks new quests itself
check(watches() == "102,101,103", "a new quest of another region isn't shown here: " .. watches())
table.insert(QUESTLOG, 2, { id = 104, level = 5, title = "H" })
FIRE("QUEST_ACCEPTED", 104); FIRE("QUEST_LOG_UPDATE"); ADVANCE(2)
check(watches() == "104,102,101,103", "a new quest of this region is added by level: " .. watches())
noErrors("manual")
section("colours")
QOBJECTIVES = { [102] = { { text = "Wolves: 4/4", finished = true, numFulfilled = 4, numRequired = 4 },
                          { text = "Bears: 2/6", finished = false, numFulfilled = 2, numRequired = 6 },
                          { text = "Note: 0/1", finished = false, numFulfilled = 0, numRequired = 1 } } }
QCOMPLETE = { [104] = true }
ADVANCE(1)
local function tc(id) return rowOf(id).titleColor end
-- player is level 10: 104 is level 5 (below), 101 level 10 (same), 103 level 12, 102 level 7
check(tc(101)[1] == 1 and math.abs(tc(101)[2] - 0.84) < 0.01, "same level: yellow title")
check(tc(102)[1] == 1 and math.abs(tc(102)[2] - 0.84) < 0.01, "a few levels below: yellow too")
check(tc(104)[2] > 0.75 and tc(104)[1] < 0.35, "ready to hand in: green title")
check(rowOf(101).title._text == "A", "the title is the quest's name: " .. tostring(rowOf(101).title._text))
PLAYER.level = 30; ADVANCE(1)
check(tc(102)[3] > 0.9 and tc(102)[1] > 0.7, "far below: pale blue, readable (not dark grey)")
local function lowIn(id) return rowOf(id).title._text:find("low level", 1, true) ~= nil end
check(lowIn(102) and rowOf(102).title._text:find("|cff9a9a9a", 1, true), "far below and nothing special: 'low level' in grey behind the name: " .. rowOf(102).title._text)
local realType = ns.QuestType
ns.QuestType = function(id) return id == 102 and "profession" or realType(id) end
ADVANCE(1)
check(not lowIn(102), "a profession quest doesn't get it")
ns.QuestType = realType
ADVANCE(1)
local withTag = rowOf(102).title._text
ns.db.trackerLowLevel = false; ns.SettingChanged("trackerLowLevel"); ADVANCE(1)
check(not lowIn(102) and not rowOf(102).title._text:find("|cff9a9a9a", 1, true), "option off: no 'low level', no grey tail: " .. rowOf(102).title._text)
check(tc(102)[3] > 0.9 and tc(102)[1] > 0.7, "option off: still pale blue")
ns.db.trackerLowLevel = true; ns.SettingChanged("trackerLowLevel"); ADVANCE(1)
check(lowIn(102) and rowOf(102).title._text == withTag, "option on again: back exactly as before")
PLAYER.level = 10; ADVANCE(1)
check(not lowIn(102), "not low any more: gone")
PLAYER.level = 3; ADVANCE(1)
check(tc(103)[1] == 1 and tc(103)[2] < 0.35, "far above: red")
PLAYER.level = 10; ADVANCE(1)
local l = rowOf(102).lines
check(l[1].text._text == "Wolves: 4/4" and l[2].text._text == "Bears: 2/6" and l[3].text._shown, "the objectives under the title")
check(l[1].text._color[2] == 1 and l[1].text._color[1] >= 0.7 and l[1].text._color[1] - tc(104)[1] > 0.4, "finished objective: pale green, well apart from the strong green title")
check(l[2].text._color[3] == 1 and l[2].text._color[1] < 0.7, "started objective: light blue")
check(l[3].text._color[1] > 0.95 and l[3].text._color[3] > 0.95, "untouched objective: white")
check(rowOf(104).lines[1].text._text == "Ready for turn-in", "a quest ready to hand in says so: " .. tostring(rowOf(104).lines[1].text._text))
check(rowOf(104).icon.tex._atlas == "QuestTurnin" and not rowOf(104).icon.tex._desat and rowOf(101).icon.tex._desat, "its icon: a yellow '?', grey while in progress")
-- no gaps, no overlaps: every line straight under the one above it
do
    local r = rowOf(102)
    local th = select(5, r.lines[1].text:GetPoint(1))
    check(th == -(36 + 2) and select(5, r.lines[2].text:GetPoint(1)) == -(36 + 2 + 37), "objectives follow the title and each other: " .. tostring(th))
    check(r:GetHeight() == 36 + 2 + 3 * 37, "the quest is as tall as its lines: " .. r:GetHeight())
    local prevBottom
    for i, row in ipairs(ns.Tracker.rows) do
        local y = -select(5, row:GetPoint(1))
        if prevBottom then
            local gap = y - prevBottom
            check(gap == 5 or gap == 35, "quest " .. row.id .. " starts right under the one above (5, or 35 with a region name: 8 below its line): " .. gap)
        end
        prevBottom = y + row:GetHeight()
    end
end
ns.db.trackerColors = false; ns.SettingChanged("trackerColors"); ADVANCE(1)
check(math.abs(tc(101)[1] - 0.75) < 0.01 and math.abs(rowOf(102).lines[2].text._color[1] - 0.8) < 0.01, "colours off: the game's own")
ns.db.trackerColors = true; ns.SettingChanged("trackerColors"); ADVANCE(1)
QOBJECTIVES, QCOMPLETE = nil, nil
noErrors("colours")

section("region names above each region")
ns.Tracker.ToggleRegion("Westfall"); ns.Tracker.ToggleRegion("Mage"); ADVANCE(2)
check(watches() == "104,102,101,103,203,202,201,301", "three regions listed: " .. watches())
check(headers() == "Elwynn Forest,Mage,Westfall", "a name above every region: " .. headers())
check(nameAbove(104) == "Elwynn Forest" and nameAbove(203) == "Westfall" and nameAbove(301) == "Mage" and not nameAbove(102) and not nameAbove(202),
    "each name above its region's first quest")
do
    local cnt = {}
    for _, f in ipairs(FRAMES) do if f.line and f.count and f._shown then cnt[f.text._text] = f.count._text end end
    check(cnt["Elwynn Forest"] == "4" and cnt["Westfall"] == "3" and cnt["Mage"] == "1", "each name says how many of its quests are listed")
    ns.Tracker.hovered = rowOf(102); ns.Tracker.PaintRow(rowOf(102))
    check(rowOf(102).shine._shown and not rowOf(101).shine._shown, "the quest under the pointer is lit softly")
    ns.Tracker.hovered = nil; ns.Tracker.PaintRow(rowOf(102))
    check(not rowOf(102).shine._shown, "and not after")
    check(rowOf(104).level._text == "Lv 5" and rowOf(103).level._text == "Lv 12", "each quest's level on the right")
    check(rowOf(102).sep._shown and not rowOf(104).sep._shown and not rowOf(203).sep._shown, "a thin line between quests, not under a region's name")
end
-- the game keeping its watch list in an order of its own changes nothing in the list
local adds, removes = 0, 0
local realAdd, realRemove = C_QuestLog.AddQuestWatch, C_QuestLog.RemoveQuestWatch
C_QuestLog.AddQuestWatch = function(...) adds = adds + 1 return realAdd(...) end
C_QuestLog.RemoveQuestWatch = function(...) removes = removes + 1 return realRemove(...) end
WATCHES = { 301, 201, 202, 203, 103, 101, 102, 104 }
FIRE("QUEST_LOG_UPDATE"); ADVANCE(3)
check(watches() == "104,102,101,103,203,202,201,301" and adds == 0 and removes == 0, "the game's own order: left alone, the list keeps its own (" .. adds .. " adds, " .. removes .. " removes)")
C_QuestLog.AddQuestWatch, C_QuestLog.RemoveQuestWatch = realAdd, realRemove
PLAYER.combat = true; ADVANCE(1)
check(headers() == "Elwynn Forest,Mage,Westfall", "in combat: the names stay (the list is our own)")
PLAYER.combat = false; ADVANCE(1)
ns.db.trackerHeaders = false; ns.SettingChanged("trackerHeaders"); ADVANCE(1)
check(headers() == "" and not nameAbove(104), "option off: no names")
do
    local prevBottom, ok = nil, true
    for _, row in ipairs(ns.Tracker.rows) do
        local y = -select(5, row:GetPoint(1))
        if prevBottom and y - prevBottom ~= 5 then ok = false end
        prevBottom = y + row:GetHeight()
    end
    check(ok, "and no room left where they were")
end
ns.db.trackerHeaders = true; ns.SettingChanged("trackerHeaders"); ADVANCE(1)
check(headers() == "Elwynn Forest,Mage,Westfall", "option on again")
-- the region ticked last goes straight under the one you are in
ns.Tracker.OnlyHere(); ADVANCE(2)
ns.Tracker.ToggleRegion("Mage"); ns.Tracker.ToggleRegion("Westfall"); ADVANCE(2)
check(watches() == "104,102,101,103,301,203,202,201", "ticked last = at the bottom, nothing pushed down: " .. watches())
-- a selected quest of a region that isn't ticked stands under that region's name, on top
ns.Tracker.OnlyHere(); ADVANCE(2)
SUPERTRACKED = 301; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(1)
check(watches() == "301,104,102,101,103" and nameAbove(301) == "Mage" and nameAbove(104) == "Elwynn Forest", "the selected quest: on top, under its own region's name: " .. watches())
SUPERTRACKED = nil; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(1)
check(headers() == "Elwynn Forest", "one region: its name above its quests: " .. headers())
ns.db.trackerHeaders = false; ns.SettingChanged("trackerHeaders"); ADVANCE(1)
check(QuestReadyTrackerButton.text._text ~= "Regions and categories" and headers() == "", "names off: the button shows the first region again: " .. tostring(QuestReadyTrackerButton.text._text))
ns.db.trackerHeaders = true; ns.SettingChanged("trackerHeaders"); ADVANCE(1)
check(QuestReadyTrackerButton.text._text == "Regions and categories", "names on: the button is called Regions and categories")
noErrors("headers")

section("the bar: the region button, folding, nothing listed")
local bar = QuestReadyTrackerBar
check(bar and bar:IsShown() and bar.title._text == "Quests", "a 'Quests' bar of our own")
check(QuestReadyTrackerButton:GetParent() == bar and select(2, QuestReadyTrackerButton:GetPoint(1)) == bar.fold and QuestReadyTrackerButton:IsShown(), "the region button sits in it, left of the fold button")
bar.fold:Click(); ADVANCE(1)
check(#ns.Tracker.rows == 0 and headers() == "" and table.concat(WATCHES, ","):find("101", 1, true), "folded: the quests go out of sight, still tracked")
bar.fold:Click(); ADVANCE(1)
check(watches() == "104,102,101,103", "unfolded: back")
ns.Tracker.ToggleRegion(ZONE); ADVANCE(2)
check(watches() == "" and bar.none._shown and bar.none._text:find("No quests", 1, true), "nothing listed: the bar says so: " .. tostring(bar.none._text))
ns.Tracker.ToggleRegion(ZONE); ADVANCE(2)
check(watches() == "104,102,101,103" and not bar.none._shown, "back")

section("(1.5.38) a book in the bar opens the quest chains")
do
    local ns = CUR
    check(not bar.chains:IsShown(), "no quest chains running: no book")
    local toggled = 0
    ns.Chains = { UI_Toggle = function() toggled = toggled + 1 end }
    ns.Tracker.UpdateButton()
    check(bar.chains:IsShown() and select(2, QuestReadyTrackerButton:GetPoint(1)) == bar.chains, "chains running: the book sits left of the fold button, the region button left of the book")
    bar.chains:Click()
    check(toggled == 1, "a click opens the quest chain window")
    ns.Chains.waiting = true; ns.Tracker.UpdateButton()
    check(not bar.chains:IsShown(), "Completao still on (chains waiting): no book")
    ns.Chains.waiting = nil
    -- a narrow bar: the long label would run into the title, so the short one is used
    local w, gw = bar._w, bar.title.GetStringWidth
    bar._w = 200
    bar.title.GetStringWidth = function() return 60 end
    local sw = QuestReadyTrackerButton.text.GetStringWidth
    QuestReadyTrackerButton.text.GetStringWidth = function(self) return #(self._text or "") * 7 end
    ns.Tracker.UpdateButton()
    check(QuestReadyTrackerButton.text._text == "Regions", "not enough room: the button says just Regions (" .. tostring(QuestReadyTrackerButton.text._text) .. ")")
    bar._w, bar.title.GetStringWidth, QuestReadyTrackerButton.text.GetStringWidth = w, gw, sw
    ns.Chains = nil
    ns.Tracker.UpdateButton()
    check(QuestReadyTrackerButton.text._text == "Regions and categories" and select(2, QuestReadyTrackerButton:GetPoint(1)) == bar.fold, "back as before")
    noErrors("chains book")
end
noErrors("bar")

section("the list stays short")
ns.Tracker.OnlyHere(); ADVANCE(2)
ns.db.trackerMaxRegions = 1
ns.Tracker.ToggleRegion("Mage"); ADVANCE(1)
check(watches() == "104,102,101,103,301", "one extra region fits: " .. watches())
ns.Tracker.ToggleRegion("Westfall"); ADVANCE(1)
check(watches() == "104,102,101,103,203,202,201", "one more: the one ticked longest ago is switched off, your own region stays on top: " .. watches())
QuestReadyTrackerButton:Click()
check(menuItem("Mage") and not menuItem("Mage").selected and menuItem("Westfall").selected, "and it is unticked in the menu")
ns.db.trackerMaxRegions = 4
ns.Tracker.ToggleRegion("Mage"); ADVANCE(1)
check(watches() == "104,102,101,103,203,202,201,301", "limit raised: both fit again: " .. watches())
ns.db.trackerMaxRegions = 1; ns.SettingChanged("trackerMaxRegions"); ADVANCE(1)
check(watches() == "104,102,101,103,301", "limit lowered in the settings: trimmed at once, newest kept: " .. watches())
ns.db.trackerMaxRegions = 4
ns.Tracker.OnlyHere(); ADVANCE(2)
noErrors("trim")

section("your own region stays on top, also after switching it off and on")
ns.Tracker.OnlyHere(); ADVANCE(2)
ns.Tracker.ToggleRegion(ZONE); ADVANCE(1)
check(watches() == "", "switched off: " .. watches())
ns.Tracker.ToggleRegion(ZONE); ADVANCE(1)
ns.Tracker.ToggleRegion("Mage"); ns.Tracker.ToggleRegion("Westfall"); ADVANCE(1)
check(watches() == "104,102,101,103,301,203,202,201", "on again, then two more: still on top: " .. watches())
ns.char.tracker.autoRegion = nil; ns.char.tracker.regions[ZONE] = true; ns.Tracker.Sync(); ADVANCE(1)   -- as saved by an older version
check(watches() == "104,102,101,103,301,203,202,201", "ticked like any other region: on top all the same: " .. watches())
ns.Tracker.OnlyHere(); ADVANCE(2)
section("the selected quest goes on top with its region, and its watch is never taken away (2.70, own list 2.71)")
do
    ns.Tracker.OnlyHere(); ADVANCE(2)
    ns.Tracker.ToggleRegion("Westfall"); ADVANCE(2)
    check(watches() == "104,102,101,103,203,202,201", "two regions, yours first: " .. watches())
    -- the game drops the selection when its quest's watch is taken away (as retail does)
    local realRemove = C_QuestLog.RemoveQuestWatch
    local dropped = 0
    C_QuestLog.RemoveQuestWatch = function(id, ...)
        if SUPERTRACKED == id then SUPERTRACKED = nil; dropped = dropped + 1 end
        return realRemove(id, ...)
    end
    SUPERTRACKED = 202; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
    check(watches() == "202,203,201,104,102,101,103", "a Westfall quest selected: Westfall on top, that quest first: " .. watches())
    check(SUPERTRACKED == 202 and dropped == 0, "still selected: its watch was never taken away (dropped " .. dropped .. "x)")
    check(ns.Tracker.assigned and ns.Tracker.assigned[202] == "Westfall", "under Westfall's name")
    -- the game moving the selected quest elsewhere in its list: left alone (no re-sorting fight)
    realRemove(202); C_QuestLog.AddQuestWatch(202); ADVANCE(2)
    check(SUPERTRACKED == 202 and watches():sub(1, 4) == "202,", "the game moving the selected quest in its watch list changes nothing: " .. watches())
    -- a quest of a region that isn't ticked
    SUPERTRACKED = 301; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
    check(watches():sub(1, 4) == "301," and dropped == 0, "an unticked region's quest: on top: " .. watches())
    check(ns.Tracker.assigned and ns.Tracker.assigned[301] == "Mage", "under its own region's name")
    check(not next(ns.char.tracker.pins or {}), "selecting quests pins nothing")
    SUPERTRACKED = nil; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
    check(SUPERTRACKED == nil and watches() == "104,102,101,103,203,202,201", "deselected: back to the normal order: " .. watches())
    C_QuestLog.RemoveQuestWatch = realRemove
    ns.Tracker.OnlyHere(); ADVANCE(2)
    noErrors("selected quest on top")
end

section("our own changes arriving late are not taken for yours")
ns.Tracker.OnlyHere(); ADVANCE(2)
SUPERTRACKED = 301; ns.Tracker.Sync(); ADVANCE(2)
check(watches() == "301,104,102,101,103", "one quest of another region tracked by hand: " .. watches())
-- from here the game reports watch changes a second late
local realFire, queue = FIRE, {}
FIRE = function(ev, ...) if ev == "QUEST_WATCH_LIST_CHANGED" then queue[#queue + 1] = { ... } else realFire(ev, ...) end end
local function deliver() FIRE = realFire; for _, e in ipairs(queue) do realFire("QUEST_WATCH_LIST_CHANGED", e[1], e[2]) end queue = {} end
ns.Tracker.ToggleRegion("Westfall")          -- reorders: everything is taken out and put back
ADVANCE(1)                                    -- (the quiet moment has passed)
deliver(); ADVANCE(2)
check(next(ns.char.tracker.untracked) == nil, "nothing forgotten or marked as untracked by you")
check(next(ns.char.tracker.pins or {}) == nil, "and our own late re-tracking pins nothing (2.67)")
check(watches() == "301,104,102,101,103,203,202,201", "all still listed: " .. watches())
C_QuestLog.RemoveQuestWatch(102); ADVANCE(2)   -- you untrack one yourself
check(ns.char.tracker.untracked[102] == true, "your own untracking is still remembered")
C_QuestLog.AddQuestWatch(102); ADVANCE(2)
SUPERTRACKED = nil
ns.Tracker.OnlyHere(); ADVANCE(2)
noErrors("late events")

section("a region switches itself on when something happens in it")
ns.Tracker.OnlyHere(); ADVANCE(2)
ns.db.trackerAutoTick = true
ns.Tracker.Sync(); ADVANCE(1)
check(watches() == "104,102,101,103", "nothing happened: only your own region: " .. watches())
QOBJECTIVES = QOBJECTIVES or {}
QOBJECTIVES[301] = { { finished = false, numFulfilled = 1, numRequired = 4 } }
FIRE("QUEST_LOG_UPDATE"); ADVANCE(2)
check(watches() == "104,102,101,103,301", "an objective of a Mage quest moved: Mage is switched on, at the bottom: " .. watches())
table.insert(QUESTLOG, { header = "Duskwood" }); table.insert(QUESTLOG, { id = 401, level = 20, title = "Z" })
FIRE("QUEST_ACCEPTED", 401); FIRE("QUEST_LOG_UPDATE"); ADVANCE(2)
check(watches() == "104,102,101,103,301,401", "a quest accepted for another region: that region is switched on too: " .. watches())
C_QuestLog.RemoveQuestWatch(104); ADVANCE(2)       -- your own untracking doesn't count as something happening
ns.Tracker.ToggleRegion("Mage"); ADVANCE(1)
check(watches() == "102,101,103,401", "switched off by you: " .. watches())
FIRE("QUEST_LOG_UPDATE"); ADVANCE(2)
check(watches() == "102,101,103,401", "and it stays off while nothing changes: " .. watches())
ns.db.trackerAutoTick = false
QOBJECTIVES[301] = { { finished = false, numFulfilled = 2, numRequired = 4 } }
FIRE("QUEST_LOG_UPDATE"); ADVANCE(2)
check(watches() == "102,101,103,401", "option off: nothing switches on: " .. watches())
C_QuestLog.AddQuestWatch(104); ADVANCE(2)
table.remove(QUESTLOG); table.remove(QUESTLOG); QOBJECTIVES[301] = nil
ns.Tracker.OnlyHere(); ADVANCE(2)
noErrors("auto tick")

section("arrows on the region names change their place")
ns.Tracker.OnlyHere(); ADVANCE(2)
ns.Tracker.ToggleRegion("Mage"); ns.Tracker.ToggleRegion("Westfall"); ADVANCE(2)
ADVANCE(1)
check(watches() == "104,102,101,103,301,203,202,201", "start: own region, Mage, Westfall: " .. watches())
local function headFor(name)
    for _, f in ipairs(FRAMES) do if f.line and f.text and f.up and f._shown and f.text._text == name then return f end end
end
local hE, hM, hW = headFor("Elwynn Forest"), headFor("Mage"), headFor("Westfall")
check(hE and not hE.up:IsShown() and not hE.down:IsShown(), "your own region has no arrows: it stays on top")
check(hM and not hM.up:IsShown() and hM.down:IsShown(), "first of the others: only down")
check(hW and hW.up:IsShown() and not hW.down:IsShown(), "last: only up")
hW.up._scripts.OnClick(hW.up); ADVANCE(2)
check(watches() == "104,102,101,103,203,202,201,301", "Westfall moved up: " .. watches())
ADVANCE(1)
hW = headFor("Westfall")
hW.down._scripts.OnClick(hW.down); ADVANCE(2)
check(watches() == "104,102,101,103,301,203,202,201", "and down again: " .. watches())
ADVANCE(1)
hE, hM = headFor("Elwynn Forest"), headFor("Mage")
check(hM.close and hM.close:IsShown() and hE.close:IsShown(), "every listed region has a small cross")
hM.close._scripts.OnClick(hM.close); ADVANCE(2)
check(watches() == "104,102,101,103,203,202,201", "the cross takes the region out of the list: " .. watches())
QuestReadyTrackerButton:Click()
check(menuItem("Mage") and not menuItem("Mage").selected, "and it is unticked in the menu too")
ns.Tracker.ToggleRegion("Mage"); ADVANCE(2)
check(watches() == "104,102,101,103,203,202,201,301", "(ticked again: at the bottom) " .. watches())
check(ns.Tracker.MoveRegion("Elwynn Forest", 1) == false and ns.Tracker.MoveRegion("Mage", 1) == false, "nowhere to go: nothing happens")
ns.Tracker.OnlyHere(); ADVANCE(2)
noErrors("move")

section("(2.91) the cross on a region of quests you tracked by hand, or selected")
do
    ns.Tracker.OnlyHere(); ADVANCE(2)
    C_QuestLog.AddQuestWatch(201); ADVANCE(3)
    check(watches() == "104,102,101,103,201" and nameAbove(201) == "Westfall", "a Westfall quest tracked by hand: listed under Westfall: " .. watches())
    local hW
    for _, f in ipairs(FRAMES) do if f.line and f.text and f.close and f._shown and f.text._text == "Westfall" then hW = f end end
    check(hW and hW.close:IsShown(), "its region has a cross too")
    hW.close._scripts.OnClick(hW.close); ADVANCE(2)
    check(watches() == "104,102,101,103" and not ns.char.tracker.pins[201], "the cross: no longer tracked, region gone: " .. watches())
    SUPERTRACKED = 202; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
    check(watches():sub(1, 4) == "202,", "a selected Westfall quest: on top: " .. watches())
    hW = nil
    for _, f in ipairs(FRAMES) do if f.line and f.text and f.close and f._shown and f.text._text == "Westfall" then hW = f end end
    check(hW and hW.close:IsShown(), "with a cross")
    hW.close._scripts.OnClick(hW.close); ADVANCE(2)
    check((SUPERTRACKED == nil or SUPERTRACKED == 0) and watches() == "104,102,101,103", "the cross: unselected and gone: " .. watches())
    noErrors("cross on pinned")
end

section("a category quest is also listed under the region it plays in")
ns.Tracker.OnlyHere(); ADVANCE(2)
table.insert(QUESTLOG, { header = "Cooking" }); table.insert(QUESTLOG, { id = 2178, level = 12, title = "Easy Strider Living" })
local place = ns.QuestRegion(2178)
check(type(place) == "string" and place ~= "Cooking", "the quest plays in a region: " .. tostring(place))
check(ns.QuestRegion(101) == nil, "a quest the game files under a region has no second place")
ns.Tracker.Sync(); ADVANCE(1)
check(watches() == "104,102,101,103", "neither ticked: not listed: " .. watches())
QuestReadyTrackerButton:Click()
check(menuItem("Cooking") and menuItem("Cooking").text:find("(1)", 1, true) and menuItem(place) and menuItem(place).text:find("(1)", 1, true),
    "the menu offers it both ways: by category and by region")
ns.Tracker.ToggleRegion(place); ADVANCE(2)
check(watches() == "104,102,101,103,2178", "region ticked: listed with that region: " .. watches())
check(nameAbove(2178) == place, "under the region's name: " .. tostring(nameAbove(2178)))
ns.Tracker.ToggleRegion(place); ADVANCE(1)
ns.Tracker.ToggleRegion("Cooking"); ADVANCE(2)
check(watches() == "104,102,101,103,2178" and nameAbove(2178) == "Cooking", "category ticked instead: listed under the category: " .. tostring(nameAbove(2178)))
ns.Tracker.ToggleRegion(place); ADVANCE(2)
check(watches() == "104,102,101,103,2178", "both ticked: listed once: " .. watches())
ns.Tracker.OnlyHere(); ADVANCE(2)
ns.db.trackerAutoTick = true; ns.Tracker.Sync(); ADVANCE(1)
QOBJECTIVES = QOBJECTIVES or {}
QOBJECTIVES[2178] = { { finished = false, numFulfilled = 3, numRequired = 5 } }
FIRE("QUEST_LOG_UPDATE"); ADVANCE(2)
QuestReadyTrackerButton:Click()
check(watches() == "104,102,101,103,2178" and menuItem(place).selected and not menuItem("Cooking").selected, "progress switches its region on, not the category: " .. watches())
ns.db.trackerAutoTick = false; QOBJECTIVES[2178] = nil
table.remove(QUESTLOG); table.remove(QUESTLOG)
ns.Tracker.OnlyHere(); ADVANCE(2)
noErrors("place")

section("how far down the list goes")
ns.Tracker.STD = 0.88     -- (the numbers below were worked out for 2.82's standard)
QOBJECTIVES, QCOMPLETE = nil, nil
ns.Tracker.OnlyHere(); ADVANCE(2)
ns.Tracker.ToggleRegion("Westfall"); ADVANCE(2)
check(watches() == "104,102,101,103,203,202,201", "nothing measured yet: nothing cut: " .. watches())
-- the bar sits 1000 px above the bottom of the screen; every quest is 100 px tall (scale 0.71)
local S = 0.71
QuestReadyTrackerBar._bottom = 1000 / S
BLOCK_HEIGHT = {}
for _, id in ipairs({ 104, 102, 101, 103, 203, 202, 201 }) do BLOCK_HEIGHT[id] = 100 / S end
-- (a quest's height on screen: its title's, as measured when drawn)
STRING_HEIGHT = function(fs)
    local r = fs._parent
    if r and r.title == fs and BLOCK_HEIGHT and BLOCK_HEIGHT[r.id] then return BLOCK_HEIGHT[r.id] - 2 end
end
ADVANCE(2)
-- 7 quests of 100+6 px and two names of 30 px: 784 px, fits in 1000
check(watches() == "104,102,101,103,203,202,201", "standard length (800 px here): all fit: " .. watches())
ns.db.trackerLength = 60; ns.SettingChanged("trackerLength"); ADVANCE(2)
-- 60% of the standard = 480 px: own region's name + 4 quests = 30*0.71 + 4*(100+6*0.71) = 438; the next region's name and quest don't fit
check(watches() == "104,102,101,103", "half the room: the bottom ones are left out: " .. watches())
SUPERTRACKED = 201; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
check(watches() == "201,203,202,104", "the selected quest is shown all the same, on top with its region, the bottom ones left out (list stays in its room): " .. watches())
SUPERTRACKED = nil; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
check(next(ns.char.tracker.untracked) == nil, "left-out quests aren't taken for untracked by you")
BLOCK_HEIGHT[104] = 300 / S                      -- one quest grows (long text): measured, list fitted again
ADVANCE(3)
check(watches() == "104,102", "a quest that got taller pushes others out: " .. watches())
BLOCK_HEIGHT[104] = 100 / S
ADVANCE(3)
check(watches() == "104,102,101,103", "and back when it shrinks: " .. watches())
-- (2.67) list full: a quest you pin stays, also one of a region not listed (the ones above it go)
ns.Tracker.ToggleRegion("Westfall"); ADVANCE(3)
check(watches() == "104,102,101,103" and not ns.char.tracker.regions["Westfall"], "Westfall unticked: " .. watches())
C_QuestLog.AddQuestWatch(201); ADVANCE(3)
check(watches() == "104,102,101,201" and not ns.char.tracker.regions["Westfall"] and nameAbove(201) == "Westfall",
    "full list: the quest you pinned stays, under its region's name, region not switched on: " .. watches())
ns.Tracker.ToggleRegion("Westfall"); ADVANCE(3)
check(watches() == "104,102,101,201", "region ticked: the others of it are cut for room, the pinned one stays: " .. watches())
ns.Tracker.ToggleRegion("Westfall"); ADVANCE(3)
check(watches() == "104,102,101,201", "region unticked: the pinned one stays: " .. watches())
C_QuestLog.RemoveQuestWatch(201); ADVANCE(3)
check(watches() == "104,102,101,103" and not ns.char.tracker.pins[201] and not ns.char.tracker.untracked[201], "untracked by you: unpinned: " .. watches())
ns.Tracker.ToggleRegion("Westfall"); ADVANCE(3)
check(watches() == "104,102,101,103", "ticked again: cut for room as before: " .. watches())
C_QuestLog.AddQuestWatch(202); ADVANCE(3)
check(ns.char.tracker.pins[202] and watches():find("202", 1, true), "(2.94) a quest of a listed region left out for room, tracked by you in the quest log: pinned and shown: " .. watches())
C_QuestLog.RemoveQuestWatch(202); ADVANCE(3)
check(watches() == "104,102,101,103" and not ns.char.tracker.pins[202], "untracked again in the log: left out for room as before: " .. watches())
ns.char.tracker.untracked[202] = nil
-- (2.61) the list full with the region's own quests: selecting one of them puts it on top
SUPERTRACKED = 103; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
check(watches() == "103,104,102,101", "a selected quest of the region goes to the top: " .. watches())
BLOCK_HEIGHT[104] = 300 / S
ADVANCE(3)
check(watches() == "103,104", "full: the selected quest stays on top, the bottom ones make room: " .. watches())
SUPERTRACKED = 101; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(3)
check(watches() == "101,104", "another one selected while full: it takes the top, the least relevant goes: " .. watches())
for _ = 1, 5 do ADVANCE(2) end
check(watches() == "101,104", "and it stays put (no back-and-forth): " .. watches())
SUPERTRACKED = nil; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
BLOCK_HEIGHT[104] = 100 / S
ADVANCE(3)
check(watches() == "104,102,101,103", "nothing selected: back by level: " .. watches())
ns.db.trackerLength = 100; ns.SettingChanged("trackerLength"); ADVANCE(2)
check(watches() == "104,102,101,103,203,202,201", "standard again: all back: " .. watches())
for _, id in ipairs({ 104, 102, 101, 103, 203, 202, 201 }) do BLOCK_HEIGHT[id] = 120 / S end
ADVANCE(3)
-- 7 x (120+4.26) + 2 names of 21.3 = 912 px: more than the standard (880, minus room for the notes), less than the full 1000
check(watches() == "104,102,101,103,203,202", "taller quests: the standard stops short of the bottom (room kept for the 'more below' note): " .. watches())
do  -- (2.80) the mouse wheel scrolls what doesn't fit into view, and back
    local P = QuestReadyTracker
    check(ns.Tracker.cut == 1 and P.more:IsShown() and P.more._text:find("1 more below", 1, true), "a note says how many are below: " .. tostring(P.more._text))
    check(ns.Tracker.Scroll(1) == false, "nothing above: scrolling up does nothing")
    P._scripts.OnMouseWheel(P, -1); ADVANCE(1)
    check(watches() == "102,101,103,203,202,201", "one notch down: one quest steps out at the top, the next comes in: " .. watches())
    check(ns.Tracker.cut == 0 and P.moreUp:IsShown() and not P.more:IsShown(), "the last one in: a note above, none below")
    rowOf(103)._scripts.OnMouseWheel(rowOf(103), -1); ADVANCE(1)
    check(watches() == "102,101,103,203,202,201", "no further than the last one (wheel over a quest line): " .. watches())
    rowOf(103)._scripts.OnMouseWheel(rowOf(103), 1); ADVANCE(1)
    check(watches() == "104,102,101,103,203,202" and not P.moreUp:IsShown(), "scrolled back up (wheel over a quest line): as before: " .. watches())
end
ns.Tracker.STD = nil; ns.db.trackerLength = 100; ns.SettingChanged("trackerLength"); ADVANCE(2)
check(watches() == "104,102,101,103,203,202", "(2.84) the standard (0.87): " .. watches())
ns.db.trackerLength = 120; ns.SettingChanged("trackerLength"); ADVANCE(2)
check(watches() == "104,102,101,103,203,202,201", "120%: down to the bottom edge: " .. watches())
ns.db.trackerLength = 100
BLOCK_HEIGHT = nil; STRING_HEIGHT = nil; QuestReadyTrackerBar._bottom = nil
ns.Tracker.barBottom = nil
for k in pairs(ns.Tracker.heights) do ns.Tracker.heights[k] = nil end
ns.Tracker.OnlyHere(); ADVANCE(2)
noErrors("length")

section("parts of a region (Northshire, a building) are folded into the region")
ns.Tracker.OnlyHere(); ADVANCE(2)
MAPS = {
    [1] = { "Azeroth", 1, 0 }, [13] = { "Eastern Kingdoms", 2, 1 }, [12] = { "Kalimdor", 2, 1 },
    [37] = { "Elwynn Forest", 3, 13 }, [425] = { "Northshire", 3, 37 }, [84] = { "Stormwind City", 3, 13 },
    [49] = { "Redridge Mountains", 3, 13 }, [700] = { "Lakeshire Inn", 5, 49 },
    [57] = { "Teldrassil", 3, 12 }, [89] = { "Darnassus", 3, 57 }, [291] = { "The Deadmines", 4, 52 }, [52] = { "Westfall", 3, 13 },
    [56] = { "Wetlands", 3, 13 },
}
-- (the mock turns area 12 into map 12: let that be Elwynn Forest for the quest data)
MAPS[12] = { "Elwynn Forest", 3, 13 }
local realMap = PLAYER.map
PLAYER.map = 425
ADVANCE(31)                        -- (learned nothing from the mock's plain maps earlier: tries again)
check(ns.RegionOf("Northshire") == "Elwynn Forest", "Northshire is part of Elwynn Forest")
check(ns.RegionOf("Lakeshire Inn") == "Redridge Mountains", "a building is part of its region")
check(ns.RegionOf("Darnassus") == "Darnassus", "a capital city stays itself")
check(ns.RegionOf("The Deadmines") == "The Deadmines" and ns.RegionOf("Westfall") == "Westfall", "dungeons and regions stay themselves")
ZONE = "Northshire"; FIRE("ZONE_CHANGED_NEW_AREA"); ADVANCE(2)
QuestReadyTrackerButton:Click()
check(not menuItem("Northshire") and menuItem("Elwynn Forest") and menuItem("Elwynn Forest").text:find("you are here", 1, true),
    "in Northshire: you are in Elwynn Forest, no separate Northshire")
table.insert(QUESTLOG, { header = "Northshire" }); table.insert(QUESTLOG, { id = 990001, level = 3, title = "Wolves" })
ns.Tracker.Sync(); ADVANCE(1)
check(watches() == "990001,104,102,101,103", "a quest the log files under Northshire is listed with Elwynn Forest: " .. watches())
table.remove(QUESTLOG); table.remove(QUESTLOG)
-- headings the game itself uses for parts: "Northshire Valley" (quest data says Elwynn Forest),
-- "Excavation Site: Wetlands" (named after the region)
table.insert(QUESTLOG, { header = "Northshire Valley" }); table.insert(QUESTLOG, { id = 91772, level = 4, title = "Shhh" })
table.insert(QUESTLOG, { header = "Excavation Site: Wetlands" }); table.insert(QUESTLOG, { id = 95772, level = 31, title = "Songblade" })
ns.Tracker.ToggleRegion("Wetlands"); ADVANCE(1)
ns.Tracker.Sync(); ADVANCE(1)
check(watches() == "91772,104,102,101,103,95772", "both are listed with their region: " .. watches())
QuestReadyTrackerButton:Click()
check(not menuItem("Northshire Valley") and not menuItem("Excavation Site: Wetlands") and menuItem("Wetlands"), "and neither is in the menu on its own")
check(ns.RegionOf("Westfall") == "Westfall" and ns.RegionOf("Darnassus") == "Darnassus", "real regions and cities are never folded")
ns.Tracker.ToggleRegion("Wetlands"); ADVANCE(1)
for _ = 1, 4 do table.remove(QUESTLOG) end
-- lists saved by an older version are folded once
local s = ns.char.tracker
s.visited["Lakeshire Inn"] = true; s.regions["Northshire"] = true; s.foldedParts = nil
ns.TrackerApplyMode()
check(not s.visited["Lakeshire Inn"] and s.visited["Redridge Mountains"] and not s.regions["Northshire"], "old saved parts are folded into their region")
section("(1.5.52) buildings are no regions")
do
    PLAYER.map = 49; ZONE = "Lakeshire Town Hall"; FIRE("ZONE_CHANGED_NEW_AREA"); ADVANCE(2)
    check(s.autoRegion == "Redridge Mountains" and not s.visited["Lakeshire Town Hall"], "in a town hall the map doesn't know: you are in Redridge Mountains, got " .. tostring(s.autoRegion))
    local real = IsInInstance
    IsInInstance = function() return true, "party" end
    PLAYER.map = nil; ZONE = "Krol'dok Stronghold"; FIRE("ZONE_CHANGED_NEW_AREA"); ADVANCE(2)
    check(s.autoRegion == "Krol'dok Stronghold" and s.visited["Krol'dok Stronghold"], "a dungeon is a place of its own")
    IsInInstance = real
    -- saved from before
    for _, n in ipairs({ "Lion's Pride Inn", "Jorell's Lab", "tanarisruins", "Crypt" }) do s.visited[n] = true end
    s.visited["Stormwind City"], s.visited["Wetlands"], s.visited["Stormwind Stockade"], s.visited["City of Dalaran"] = true, true, true, true
    ns.Chains = { entryList = { { name = "City of Dalaran", category = "dungeons" }, { name = "Crypt", category = "zones" } } }
    s.realRegions = nil
    ns.TrackerApplyMode()
    check(not s.visited["Lion's Pride Inn"] and not s.visited["Jorell's Lab"] and not s.visited["tanarisruins"] and not s.visited["Crypt"], "buildings noted earlier are out of the list")
    check(s.visited["Stormwind City"] and s.visited["Wetlands"] and s.visited["Stormwind Stockade"] and s.visited["City of Dalaran"] and s.visited["Krol'dok Stronghold"],
        "zones, cities and dungeons stay")
    ns.Chains = nil
end
ZONE = "Elwynn Forest"; PLAYER.map = realMap; MAPS = nil
FIRE("ZONE_CHANGED_NEW_AREA"); ADVANCE(2)
ns.Tracker.OnlyHere(); ADVANCE(2)
noErrors("fold")


section("the step in a quest chain")
ns.Tracker.OnlyHere(); ADVANCE(2)
table.insert(QUESTLOG, { header = "Elwynn Forest" }); table.insert(QUESTLOG, { id = 966, level = 14, title = "The Tower of Althalaxx" })
ns.Tracker.Sync(); ADVANCE(1)
local function tagText(id) local r = rowOf(id) return r and r.title._text:match("%((%d+/%d+)%)") end
check(tagText(966) == "2/9", "(step/steps) behind the name: " .. tostring(rowOf(966) and rowOf(966).title._text))
ns.db.trackerChain = false; ns.SettingChanged("trackerChain"); ADVANCE(1)
check(not tagText(966), "option off: gone")
ns.db.trackerChain = true; ns.SettingChanged("trackerChain"); ADVANCE(1)
check(tagText(966) == "2/9", "option on: back")
table.remove(QUESTLOG); table.remove(QUESTLOG)
ns.Tracker.OnlyHere(); ADVANCE(2)
noErrors("chain")

section("clicking a quest: the icon selects it, the title opens it, shift-click stops tracking, right-click a menu")
ns.Tracker.OnlyHere(); ns.Tracker.ToggleRegion("Westfall"); ADVANCE(2)
check(watches() == "104,102,101,103,203,202,201", "start: " .. watches())
rowOf(202).icon:Click(); ADVANCE(1)
check(SUPERTRACKED == 202 and watches() == "202,203,201,104,102,101,103", "icon clicked: that quest is selected, on top with its region: " .. watches())
check(rowOf(202).selected and rowOf(202).icon._w == 20 and not rowOf(202).icon.tex._desat and rowOf(203).icon._w == 17, "its icon is lit up (full colour, a little larger, no box around it)")
rowOf(202).icon:Click(); ADVANCE(1)
check(SUPERTRACKED == nil and watches() == "104,102,101,103,203,202,201", "clicked again: deselected, back in its place: " .. watches())
local opened
QuestMapFrame_OpenToQuestDetails = function(id) opened = id end
rowOf(101):Click("LeftButton")
check(opened == 101, "the title opens the quest: " .. tostring(opened))
QuestMapFrame_OpenToQuestDetails = nil
PLAYER.shift = true; rowOf(101):Click("LeftButton"); PLAYER.shift = false; ADVANCE(1)
check(watches() == "104,102,103,203,202,201" and ns.char.tracker.untracked[101], "shift-click: no longer tracked, and remembered: " .. watches())
C_QuestLog.AddQuestWatch(101); ADVANCE(2)
check(watches() == "104,102,101,103,203,202,201", "ticked again in the quest log: back: " .. watches())
rowOf(103):Click("RightButton")
local labels = {}
for _, it in ipairs(MENU.items) do if it.text then labels[#labels + 1] = it.text end end
local function menuDo(text) for _, it in ipairs(MENU.items) do if it.text == text then it.click() return true end end end
check(MENU.items[1].title == "C" and table.concat(labels, "|"):find("Stop tracking", 1, true) and table.concat(labels, "|"):find("Copy Wowhead link", 1, true),
    "right-click: a menu for that quest: " .. table.concat(labels, "|"))
menuDo("Copy Wowhead link")
check(POPUP_SHOWN and POPUP_SHOWN.data == "https://www.wowhead.com/forever/quest=103", "Wowhead link from the menu")
menuDo("Make active (on top, the arrow points to it)"); ADVANCE(1)
check(SUPERTRACKED == 103 and watches():sub(1, 4) == "103,", "select from the menu: " .. watches())
rowOf(103):Click("RightButton"); menuDo("Stop tracking"); ADVANCE(1)
check(SUPERTRACKED == nil and not watches():find("103", 1, true), "stop tracking the selected quest: deselected and gone: " .. watches())
C_QuestLog.AddQuestWatch(103); ADVANCE(2)
do  -- (2.92) "Abandon quest": the game's own question, for that quest
    local abandon, sel, popup = nil, 77, nil
    local QLm = C_QuestLog
    local saved = { QLm.SetSelectedQuest, QLm.GetSelectedQuest, QLm.SetAbandonQuest, QLm.GetAbandonQuest, QLm.GetAbandonQuestItems, QLm.GetTitleForQuestID, StaticPopup_Show }
    QLm.GetSelectedQuest = function() return sel end
    QLm.SetSelectedQuest = function(q) sel = q end
    QLm.SetAbandonQuest = function() abandon = sel end
    QLm.GetAbandonQuest = function() return abandon end
    QLm.GetAbandonQuestItems = function() return {} end
    QLm.GetTitleForQuestID = function(q) return "Quest " .. q end
    StaticPopup_Show = function(which, a1) popup = { which = which, text = a1 } end
    rowOf(103):Click("RightButton")
    local found = false
    for _, it in ipairs(MENU.items) do if it.text and it.text:find("Abandon quest", 1, true) then found = true; it.click() end end
    check(found, "the menu has 'Abandon quest'")
    check(abandon == 103 and sel == 77 and popup and popup.which == "ABANDON_QUEST" and popup.text == "Quest 103",
        "it sets that quest to be abandoned and asks with the game's own question (the quest log's selection put back)")
    check(watches():find("103", 1, true), "nothing gone before you answer the question: " .. watches())
    QLm.SetSelectedQuest, QLm.GetSelectedQuest, QLm.SetAbandonQuest, QLm.GetAbandonQuest, QLm.GetAbandonQuestItems, QLm.GetTitleForQuestID, StaticPopup_Show = unpack(saved)
end
ns.Tracker.OnlyHere(); ADVANCE(2)
noErrors("clicks")

section("(2.83) one selected quest: click its icon; it goes on top with its region")
do
    ns.Tracker.OnlyHere(); ADVANCE(2)
    ns.Tracker.ToggleRegion("Westfall"); ADVANCE(2)
    check(watches() == "104,102,101,103,203,202,201", "start: " .. watches())
    rowOf(202).icon:Click(); ADVANCE(1)
    check(SUPERTRACKED == 202 and watches() == "202,203,201,104,102,101,103", "selected: Westfall on top, the arrow on it: " .. watches())
    rowOf(103).icon:Click(); ADVANCE(1)
    check(SUPERTRACKED == 103 and watches() == "103,104,102,101,203,202,201", "another one: only that one, on top with its region: " .. watches())
    check(rowOf(103).selected and not rowOf(202).selected, "only it lit up")
    rowOf(103).icon:Click(); ADVANCE(1)
    check((SUPERTRACKED == nil or SUPERTRACKED == 0) and watches() == "104,102,101,103,203,202,201", "clicked again: unselected, the normal order: " .. watches())
    SUPERTRACKED = 101; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(1)
    check(watches() == "101,104,102,103,203,202,201", "selected on the map: on top: " .. watches())
    SUPERTRACKED = nil; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(1)
    ns.Tracker.OnlyHere(); ADVANCE(2)
    noErrors("one selected quest")
end

section("a quest that changes place glides there; a new one fades in")
do
    ns.Tracker.OnlyHere(); ADVANCE(2)
    local r103 = rowOf(103)
    local from = -select(5, r103:GetPoint(1))
    r103.icon:Click()
    ADVANCE(0.15)                     -- the list is redrawn at once: 103 now belongs on top
    local mid = -select(5, rowOf(103):GetPoint(1))
    check(rowOf(103) == r103, "the quest keeps its own line")
    check(mid < from and mid > r103.targetY, "a moment later it is on its way up, not there yet: " .. from .. " > " .. mid .. " > " .. r103.targetY)
    ADVANCE(1)
    check(-select(5, r103:GetPoint(1)) == r103.targetY, "and then exactly in its place")
    table.insert(QUESTLOG, 2, { id = 106, level = 8, title = "J" }); FIRE("QUEST_ACCEPTED", 106); FIRE("QUEST_LOG_UPDATE")
    for _ = 1, 20 do ADVANCE(0.05); if rowOf(106) then break end end
    local r106 = rowOf(106)
    check(r106 and r106:GetAlpha() < 0.5, "a new quest fades in: " .. tostring(r106 and r106:GetAlpha()))
    ADVANCE(1)
    check(r106:GetAlpha() == 1, "fully there after a moment")
    PLAYER.combat = true
    r103.icon:Click(); ADVANCE(0.3)
    check(-select(5, r103:GetPoint(1)) == r103.targetY, "in combat: straight to its place, no gliding")
    PLAYER.combat = false
    table.remove(QUESTLOG, 2); FIRE("QUEST_LOG_UPDATE"); ADVANCE(2)
    ns.char.tracker.focus = {}; SUPERTRACKED = nil; ns.Tracker.OnlyHere(); ADVANCE(2)
    noErrors("glide")
end

section("arrows only on regions that can move: not on one held on top by an active quest")
do
    ns.Tracker.OnlyHere(); ADVANCE(2)
    table.insert(QUESTLOG, { header = "Darkshore" }); table.insert(QUESTLOG, { id = 990002, level = 20, title = "Z" })
    local D = ns.RegionOf("Darkshore")       -- (what the region is called after the folding tests above)
    ns.Tracker.ToggleRegion(D); ns.Tracker.ToggleRegion("Westfall"); ADVANCE(2)
    local function headFor(name)
        for _, f in ipairs(FRAMES) do if f.line and f.text and f.up and f._shown and f.text._text == name then return f end end
    end
    check(watches() == "104,102,101,103,990002,203,202,201", "start: " .. watches())
    rowOf(202).icon:Click(); ADVANCE(1)
    check(watches() == "202,203,201,104,102,101,103,990002", "Westfall held on top by its active quest: " .. watches())
    local hW, hD = headFor("Westfall"), headFor(D)
    check(not hW.up:IsShown() and not hW.down:IsShown(), "no arrows on it (they couldn't move it)")
    check(not hD.up:IsShown() and not hD.down:IsShown(), "Darkshore is the only other one: nowhere to go, no arrows")
    check(ns.Tracker.MoveRegion("Westfall", -1) == false and ns.Tracker.MoveRegion(D, 1) == false, "and moving does nothing")
    rowOf(202).icon:Click(); ADVANCE(1)
    hD = headFor(D)
    check(hD.down:IsShown(), "not active any more: arrows back")
    hD.down._scripts.OnClick(hD.down); ADVANCE(1)
    check(watches() == "104,102,101,103,203,202,201,990002", "and they work: " .. watches())
    -- a ticked region with no quests in the list sits between them: the arrows step over it
    ns.Tracker.OnlyHere(); ADVANCE(2)
    ns.Tracker.ToggleRegion(D); ns.Tracker.ToggleRegion("Duskwood"); ns.Tracker.ToggleRegion("Westfall"); ADVANCE(2)
    check(watches() == "104,102,101,103,990002,203,202,201", "Duskwood ticked but empty: " .. watches())
    local hW2, hD2 = headFor("Westfall"), headFor(D)
    check(hW2.up:IsShown() and not hW2.down:IsShown() and hD2.down:IsShown() and not hD2.up:IsShown(), "arrows only toward regions you can see")
    hW2.up._scripts.OnClick(hW2.up); ADVANCE(1)
    check(watches() == "104,102,101,103,203,202,201,990002", "one click on up and Westfall is above Darkshore: " .. watches())
    hW2 = headFor("Westfall")
    hW2.down._scripts.OnClick(hW2.down); ADVANCE(1)
    check(watches() == "104,102,101,103,990002,203,202,201", "one click on down and it is back: " .. watches())
    table.remove(QUESTLOG); table.remove(QUESTLOG)
    ns.Tracker.OnlyHere(); ADVANCE(2)
    noErrors("arrows held")
end

section("the round icon is the game's own quest button when the game can make one")
do
    local realCreate = CreateFrame
    local made = {}
    CreateFrame = function(kind, name, parent, template)
        local f = realCreate(kind, name, parent, template)
        if template == "POIButtonTemplate" then
            rawset(f, "SetQuestID", function(self, id) self.questID = id end)
            rawset(f, "SetSelected", function(self, v) self.isSel = v end)
            rawset(f, "SetStyle", function(self, v) self.style = v end)
            rawset(f, "UpdateButtonStyle", function(self) self.updated = true end)
            made[#made + 1] = f
        end
        return f
    end
    POIButtonUtil = { Style = { QuestInProgress = 1, QuestComplete = 2 } }
    -- rows made from now on get it: start afresh
    local keepDB = QuestReadyDB
    ns = boot({ level = 10 }, true); CUR = ns
    setLog(); WATCHES = { 101 }; Questie.db.profile.trackerEnabled = false
    ns.db.trackerMode = true; ns.SettingChanged("trackerMode"); ADVANCE(2)
    ns.Tracker.OnlyHere(); ADVANCE(2)
    SUPERTRACKED = 101; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(1)
    local r = rowOf(101)
    check(#made > 0 and r and r.poi and r.poi._shown and not r.icon._shown and r.iconKind == "game", "the game's quest button, our own icon hidden")
    check(r.poi.questID == 101 and r.poi.isSel == true and r.poi.style == 1 and r.poi.updated, "set up for its quest, selected, in progress")
    check(rowOf(102).poi.isSel == false, "the others not selected")
    CreateFrame = realCreate; POIButtonUtil = nil
    SUPERTRACKED = nil; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(1)
    table.insert(QUESTLOG, 2, { id = 104, level = 5, title = "H" }); FIRE("QUEST_LOG_UPDATE"); ADVANCE(2)   -- (as before this section)
    noErrors("game's quest button")
end

section("quest items get a button; in a fight with one showing the list only updates its texts")
ns.Tracker.OnlyHere(); ADVANCE(2)
GetQuestLogSpecialItemInfo = function(index)
    local e = QUESTLOG[index]
    if e and e.id == 102 then return "|cffffffff|Hitem:5555::::|h[Torch]|h|r", "torch.blp", 1, false end
end
ADVANCE(1)
local ib = ns.Tracker.items[102]
check(ib and ib:IsShown() and ib:GetAttribute("type") == "item" and ib:GetAttribute("item") == "item:5555", "a secure button that uses the quest's item")
check(select(2, ib:GetPoint(1)) == rowOf(102) and ib:GetParent() == UIParent, "next to its quest (on the screen, not inside the list)")
check(rowOf(102).title._w < rowOf(101).title._w, "the title leaves room for it")
QOBJECTIVES = { [101] = { { text = "Boars: 1/8", numFulfilled = 1, numRequired = 8 } }, [102] = { { text = "Wolves: 1/8", numFulfilled = 1, numRequired = 8 } } }
STRING_HEIGHT = function() return 14 end         -- (one line of text, as in the game)
ns.Tracker.Sync(); ADVANCE(1)
check(rowOf(102).lines[1] and rowOf(101).lines[1] and rowOf(102).lines[1].text._w < rowOf(101).lines[1].text._w,
      "(2.93) so does the objective line beside it: it wraps before the button, not under it")
QOBJECTIVES = nil; STRING_HEIGHT = nil; ns.Tracker.Sync(); ADVANCE(1)
check(ib.frame and ib.frame:GetTexture() == "Interface\\Buttons\\UI-Quickslot2" and ib.frame:IsShown() ~= false and select(1, ib.frame:GetSize()) > select(1, ib:GetSize()),
      "it has a proper button frame around it, not a bare square")
QOBJECTIVES = { [101] = { { text = "Boars: 1/8", finished = false, numFulfilled = 1, numRequired = 8 } } }
ADVANCE(1)
PLAYER.combat = true
QOBJECTIVES = { [101] = { { text = "Boars: 3/8", finished = false, numFulfilled = 3, numRequired = 8 } } }
local before = watches()
local y102 = select(5, rowOf(102):GetPoint(1))
table.insert(QUESTLOG, 2, { id = 105, level = 6, title = "I" })
FIRE("QUEST_ACCEPTED", 105); FIRE("QUEST_LOG_UPDATE"); ADVANCE(2)
check(watches() == before and select(5, rowOf(102):GetPoint(1)) == y102 and ns.Tracker.dirty, "in combat: nothing moves (the new quest waits): " .. watches())
check(rowOf(101).lines[1].text._text == "Boars: 3/8", "the texts are brought up to date where they stand: " .. tostring(rowOf(101).lines[1].text._text))
PLAYER.combat = false; FIRE("PLAYER_REGEN_ENABLED"); ADVANCE(1)
check(watches() == "104,105,102,101,103", "after the fight: rearranged, the new quest in: " .. watches())
check(not ns.Tracker.dirty, "nothing left waiting")
GetQuestLogSpecialItemInfo = nil; ADVANCE(1)
check(not ib:IsShown() and next(ns.Tracker.items) == nil, "no item any more: the button goes")
-- without an item button, the list keeps up in combat
PLAYER.combat = true
table.remove(QUESTLOG, 2); FIRE("QUEST_LOG_UPDATE"); ADVANCE(2)
check(watches() == "104,102,101,103" and not ns.Tracker.dirty, "in combat without item buttons: the list keeps up: " .. watches())
PLAYER.combat = false; QOBJECTIVES = nil; ADVANCE(1)
noErrors("items")

section("the game's tracker stays hidden while the list is on")
ObjectiveTrackerFrame:Show()                        -- the game shows it again
check(not ObjectiveTrackerFrame:IsShown() and ObjectiveTrackerFrame._alpha == 0, "hidden again at once")
ObjectiveTrackerFrame.IsProtected = function() return true end
PLAYER.combat = true
ObjectiveTrackerFrame:Show()                        -- shown by the game in a fight
check(ObjectiveTrackerFrame:IsShown() and ObjectiveTrackerFrame._alpha == 0, "in combat a protected tracker can't be hidden: see-through until the fight ends")
PLAYER.combat = false; FIRE("PLAYER_REGEN_ENABLED"); ADVANCE(1)
check(not ObjectiveTrackerFrame:IsShown(), "hidden after the fight")
ObjectiveTrackerFrame.IsProtected = nil
EditModeManagerFrame = CreateFrame("Frame", "EditModeManagerFrame"); EditModeManagerFrame:Hide()
EditModeManagerFrame.IsEditModeActive = function(self) return self:IsShown() end
EditModeManagerFrame:Show(); ADVANCE(1)
check(ObjectiveTrackerFrame:IsShown() and ObjectiveTrackerFrame._alpha == 1 and not QuestReadyTracker:IsShown(), "Edit Mode: the game's tracker shows, to be moved; the list steps aside")
EditModeManagerFrame:Hide(); ADVANCE(1)
check(not ObjectiveTrackerFrame:IsShown() and QuestReadyTracker:IsShown(), "Edit Mode closed: the list is back where the tracker stands")
EditModeManagerFrame = nil
local info = table.concat(ns.TrackerInfo(), "\n")
check(info:find("gameHidden=true", 1, true) and info:find("list=104,102,101,103", 1, true) and info:find("rows=4", 1, true), "the report tells how it stands: " .. info)
noErrors("game tracker")

section("QuestReady never writes into the game's own tracker values (they would taint it)")
ns.Tracker.OnlyHere(); ADVANCE(2)
ns.db.trackerMode = false; ns.SettingChanged("trackerMode"); ADVANCE(2)
local function snapshot(t)
    local out = {}
    for k, v in pairs(t) do if type(k) ~= "string" or k:sub(1, 1) ~= "_" then out[k] = v end end
    return out
end
local frames = { QuestObjectiveTracker, ObjectiveTrackerFrame, QuestObjectiveTracker.Header }
local before = {}
for i, f in ipairs(frames) do before[i] = snapshot(f) end
ns.db.trackerMode = true; ns.SettingChanged("trackerMode"); ADVANCE(2)
ns.Tracker.ToggleRegion("Westfall"); SUPERTRACKED = 202; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
SUPERTRACKED = nil; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
ns.db.trackerMode = false; ns.SettingChanged("trackerMode"); ADVANCE(2)
ns.db.trackerMode = true; ns.SettingChanged("trackerMode"); ADVANCE(2)
local changed = {}
for i, f in ipairs(frames) do
    local after = snapshot(f)
    for k, v in pairs(before[i]) do if after[k] ~= v and type(v) ~= "function" then changed[#changed + 1] = tostring(k) end end
    for k in pairs(after) do if before[i][k] == nil then changed[#changed + 1] = tostring(k) end end
end
check(#changed == 0, "the tracker's own values are untouched: " .. table.concat(changed, ","))
ns.Tracker.OnlyHere(); ADVANCE(2)
noErrors("no taint")

section("switching off puts back what was tracked before, and the game's tracker")
ns.db.trackerMode = false; ns.SettingChanged("trackerMode"); ADVANCE(2)
local set = {}
for _, id in ipairs(WATCHES) do set[id] = true end
check(#WATCHES == 2 and set[201] and set[101], "restored: " .. table.concat(WATCHES, ","))
check(not QuestReadyTrackerButton:IsShown() and not QuestReadyTracker:IsShown() and ObjectiveTrackerFrame:IsShown() and ObjectiveTrackerFrame._alpha == 1,
    "list and button gone, the game's tracker back")
C_QuestLog.AddQuestWatch(301); ADVANCE(3)
check(#WATCHES == 3, "and nothing is managed any more: " .. table.concat(WATCHES, ","))
noErrors("off")

section("a game that sorts its own watch list, or adds new watches on top: the list keeps its order, nothing is fought over")
for _, opts in ipairs({ { GAME_SORTS = true }, { GAME_ADDS_TOP = true } }) do
    ns = start(opts)
    enable(ns)
    ADVANCE(3)
    local changes = 0
    local realAdd, realRemove = C_QuestLog.AddQuestWatch, C_QuestLog.RemoveQuestWatch
    C_QuestLog.AddQuestWatch = function(...) changes = changes + 1 return realAdd(...) end
    C_QuestLog.RemoveQuestWatch = function(...) changes = changes + 1 return realRemove(...) end
    ADVANCE(20)
    check(watches() == "102,101,103" and changes == 0, "by level, quiet: " .. watches() .. " (" .. changes .. " changes)")
    ZONE = "Westfall"; FIRE("ZONE_CHANGED_NEW_AREA"); ADVANCE(3)
    check(watches() == "202,201", "and follows the region: " .. watches())
    C_QuestLog.AddQuestWatch, C_QuestLog.RemoveQuestWatch = realAdd, realRemove
    ZONE = "Elwynn Forest"
    noErrors("game order")
end
GAME_SORTS, GAME_ADDS_TOP = false, false

section("reload keeps the ticked regions")
ns = start()
enable(ns)
ns.Tracker.ToggleRegion("Mage"); ADVANCE(2)
local keep = QuestReadyDB
RESET(); QuestReadyDB = keep
PLAYER.level = 10
local ns2 = LOAD_ADDON(DIR, FILES)
CUR = ns2
setLog(); WATCHES = { 301 }; Questie.db.profile.trackerEnabled = false
FIRE("ADDON_LOADED", "QuestReady"); FIRE("PLAYER_LOGIN"); ADVANCE(8)
check(ns2.db.trackerMode == true and QuestReadyTrackerButton and QuestReadyTrackerButton:IsShown(), "still on after reload")
check(watches() == "102,101,103,301", "the ticked region is kept across a reload: " .. watches())
noErrors("reload")

section("Wowhead link, quest-type colours, Questie set-up")
check(MENU_MODS and MENU_MODS.MENU_QUEST_OBJECTIVE_TRACKER ~= nil, "the game's own tracker menu extended (for when the option is off)")
ns2.Tracker.gameHovered = { id = 783 }
MENU = { items = {} }
local root = { CreateDivider = function() end, CreateButton = function(_, t, fn) table.insert(MENU.items, { text = t, click = fn }) end }
MENU_MODS.MENU_QUEST_OBJECTIVE_TRACKER(QuestObjectiveTracker, root)
check(MENU.items[1] and MENU.items[1].text == "Copy Wowhead link", "menu entry added")
MENU.items[1].click()
check(POPUP_SHOWN and POPUP_SHOWN.data == "https://www.wowhead.com/forever/quest=783", "link: " .. tostring(POPUP_SHOWN and POPUP_SHOWN.data))
-- type colours
ns = boot({ level = 10 })
local classStarter, anyTyped = nil, {}
for _, s in pairs(ns.starters) do
    if s and s.qtype then anyTyped[s.qtype] = (anyTyped[s.qtype] or 0) + 1; if s.qtype == "class" and s.state == "available" then classStarter = s end end
end
print("  markers with a type colour:", (anyTyped.class or 0) .. " class", (anyTyped.profession or 0) .. " profession", (anyTyped.repeatable or 0) .. " repeatable", (anyTyped.dungeon or 0) .. " dungeon")
if check(classStarter ~= nil, "a class quest giver is marked for a mage") then
    local f = ns.NewMarkerFrame(UIParent)
    local col
    f.tex.SetVertexColor = function(_, r, g, b) col = { r, g, b } end
    ns.ApplyLook(f, "available", 20, "class")
    check(col and math.abs(col[1] - 0.25) < 0.01 and f.tex._desat == true, "class quest marker in the class colour")
    ns.ApplyLook(f, "locked", 20, "class")
    check(math.abs(col[1] - 0.82) < 0.01, "locked markers stay grey")
    ns.db.typeColors = false
    ns.ApplyLook(f, "available", 20, "class")
    check(col[1] == 1 and f.tex._desat == false, "colours off: yellow")
    ns.db.typeColors = true
    GameTooltip:SetOwner()
    local q = ns.ShownQuests(classStarter, ns.ctx)[1]
    ns.AddQuestLines(GameTooltip, ns.ctx, q.id, q.r)
    check(GameTooltip._lines[1]:find("(Class)", 1, true), "tooltip names the kind: " .. GameTooltip._lines[1])
end
-- Questie set-up: once on first use, then only on demand
check(Questie.db.profile.enableAvailable == false and ns.db.questieSetupDone == true, "first use: Questie's start icons switched off")
Questie.db.profile.enableAvailable = true            -- the player turns them back on in Questie
local keep2 = QuestReadyDB
ns = boot({ level = 10 }, true)
check(Questie.db.profile.enableAvailable == true, "not enforced at the next login")
QuestReadyDB = keep2
ns.SetupQuestie(false)
check(Questie.db.profile.enableAvailable == false, "the button applies it again")
ns.RestoreOtherAddons()
check(Questie.db.profile.enableAvailable == true, "restore puts Questie back")
noErrors("misc")

section("chain steps also show when QuestReady's data is ready only after the list was first drawn (login)")
do
    local saved = QuestReadyDB
    saved.trackerMode, saved.trackerColors, saved.trackerChain = true, true, true
    RESET()
    QuestReadyDB = saved
    for k, v in pairs({ level = 30, race = "Human", class = "MAGE", faction = "Alliance", map = 12, x = 0.42, y = 0.66,
        profs = {}, items = {}, shift = false, combat = false }) do PLAYER[k] = v end
    LOADED = { Questie = true }
    Questie.db.profile.trackerEnabled = false
    ZONE = "Ashenvale"
    QUESTLOG = { { header = "Ashenvale" }, { id = 966, level = 28, title = "The Tower of Althalaxx" },
                 { id = 1022, level = 30, title = "The Howling Vale" } }
    WATCHES = { 966, 1022 }
    local dirty = 0
    QuestObjectiveTracker.MarkDirty = function() dirty = dirty + 1 end
    local ns = LOAD_ADDON(DIR, FILES)
    CUR = ns
    FIRE("ADDON_LOADED", "QuestReady")
    FIRE("PLAYER_LOGIN")
    ADVANCE(8)
    check(ns.ready, "ready")
    local function tag(id) local r = rowOf(id) return r and r.title._text:match("%((%d+/%d+)%)") end
    check(tag(966) == "2/9", "Tower of Althalaxx gets (2/9): " .. tostring(rowOf(966) and rowOf(966).title._text))
    check(tag(1022) == "1/9", "The Howling Vale gets (1/9): " .. tostring(rowOf(1022) and rowOf(1022).title._text))
    check(dirty == 0, "QuestReady never calls into the game's tracker: " .. dirty)
    noErrors("chain at login")
end

section("the chain step (2/9) in a title opens Completao!! on that quest")
do
    local saved = QuestReadyDB
    saved.trackerMode, saved.trackerColors, saved.trackerChain = true, true, true
    RESET()
    QuestReadyDB = saved
    for k, v in pairs({ level = 30, race = "Human", class = "MAGE", faction = "Alliance", map = 12, x = 0.42, y = 0.66,
        profs = {}, items = {}, shift = false, combat = false }) do PLAYER[k] = v end
    LOADED = { Questie = true, Completao = true }
    ZONE = "Ashenvale"
    Questie.db.profile.trackerEnabled = false
    QUESTLOG = { { header = "Ashenvale" }, { id = 966, level = 28, title = "The Tower of Althalaxx" },
                 { id = 1022, level = 30, title = "The Howling Vale" } }
    WATCHES = { 966, 1022 }
    local shown = {}
    CompletaoAPI = { version = 1, HasQuest = function(id) return id == 966 end,
        ShowQuest = function(id) shown[#shown + 1] = id return true end }
    local ns = LOAD_ADDON(DIR, FILES)
    CUR = ns
    FIRE("ADDON_LOADED", "QuestReady")
    FIRE("PLAYER_LOGIN")
    ADVANCE(8)
    local T = ns.Tracker
    local r966, r1022 = rowOf(966), rowOf(1022)
    local title966 = r966.title._text
    local btn = T.chainButtons[r966]
    check(title966:find("(2/9)", 1, true) ~= nil, "Tower of Althalaxx shows (2/9): " .. tostring(title966))
    check(btn and btn:IsShown() and btn.questId == 966, "a click spot lies over (2/9)")
    local p, rel, rp, x, y = btn:GetPoint(1)
    check(rel == r966.title and p == "TOPLEFT" and rp == "TOPLEFT" and y == 0 and x > 0, "anchored on the title's first line, behind the name: " .. tostring(x) .. "," .. tostring(y))
    check(not (T.chainButtons[r1022] and T.chainButtons[r1022]:IsShown()), "no click spot when Completao doesn't know the quest")
    local info = T.ChainInfo()
    check(info:find("api=yes", 1, true) and info:find("shown=1", 1, true) and info:find("no chain known=1", 1, true),
        "report says how many click spots are up and why the others aren't: " .. info)
    btn:Click("LeftButton")
    check(shown[1] == 966, "clicking it opens Completao on Tower of Althalaxx: " .. tostring(shown[1]))
    r966:Click("RightButton")
    local has = false
    for _, it in ipairs(MENU.items) do if it.text == "Show its quest chain" then has = true; it.click() end end
    check(has and shown[2] == 966, "and from the quest's menu")
    -- a wrapped title: the step's line and spot follow the word wrap; if our count differs, no spot
    local m
    for _, reg in ipairs({ UIParent:GetRegions() }) do if reg._kind == "FontString" then m = reg end end
    m.GetUnboundedStringWidth = function(self) return #(self._text or "") * 6 end
    local fs = r966.title
    local realTitle = fs._text
    fs._text = "Towers of  |cff9a9a9a(2/9)|r"
    fs._w = 70
    fs.GetNumLines = function() return 2 end
    fs.GetStringHeight = function() return 28 end
    T.PlaceChain(r966)
    p, rel, rp, x, y = btn:GetPoint(1)
    check(btn:IsShown() and y == -14 and x == -2, "wrapped title: spot at the start of the second line: " .. tostring(x) .. "," .. tostring(y))
    fs.GetNumLines = function() return 3 end
    T.PlaceChain(r966)
    check(not btn:IsShown(), "line count differs from the real one: no spot rather than a wrong one")
    fs.GetNumLines = nil; fs.GetStringHeight = nil; fs._text = realTitle
    ns.db.trackerChain = false; T.Recolor()
    check(not btn:IsShown(), "no spot when chain steps are switched off")
    ns.db.trackerChain = true; T.Recolor()
    check(T.chainButtons[rowOf(966)]:IsShown(), "back when switched on")
    CompletaoAPI = nil; T.Recolor()
    check(not T.chainButtons[rowOf(966)]:IsShown(), "no spot without Completao")
    check(T.ChainInfo():find("api=no", 1, true) and T.ChainInfo():find("no quest chain API", 1, true), "report: no quest chain API: " .. T.ChainInfo())
    local found = false
    for _, l in ipairs(ns.TrackerInfo()) do if l:find("^chain: ") then found = true end end
    check(found, "the chain line is in /qready report's tracker lines")
    noErrors("chain click")

    -- (2.90) Emberwake's own quest chain window: used when it runs (it also answers as CompletaoAPI then)
    local ours = {}
    EmberwakeChainsAPI = { version = 1, HasQuest = function(id) return id == 966 or id == 1022 end,
        ShowQuest = function(id) ours[#ours + 1] = id return true end }
    CompletaoAPI = { version = 1, HasQuest = function() return false end, ShowQuest = function() error("not this one") end }
    T.Recolor()
    local b2 = T.chainButtons[rowOf(966)]
    check(b2 and b2:IsShown(), "(2.90) a click spot with Emberwake's own quest chains")
    b2:Click("LeftButton")
    check(ours[1] == 966, "(2.90) the click opens Emberwake's own quest chain window: " .. tostring(ours[1]))
    GameTooltip:SetOwner(); b2._scripts.OnEnter(b2)
    local tipOk = false
    for _, l in ipairs(GameTooltip._lines) do if l == "Click to show this quest in its quest chain" then tipOk = true end end
    check(tipOk, "(2.90) the tooltip doesn't name Completao")
    rowOf(966):Click("RightButton")
    local item
    for _, it in ipairs(MENU.items) do if it.text == "Show its quest chain" then item = it end end
    check(item ~= nil, "(2.90) the menu says Show its quest chain")
    if item then item.click() end
    check(ours[2] == 966, "(2.90) and opens ours from the menu")
    EmberwakeChainsAPI, CompletaoAPI = nil, nil; T.Recolor()
    noErrors("chain click, Emberwake's own chains")
end
section("one selected quest; a small 'Unselect' under the list")
do
    local ns = CUR
    local T = ns.Tracker
    local QA, QB = T.rows[1].id, T.rows[2].id
    local P = QuestReadyTracker
    SUPERTRACKED = nil; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(1)
    check(not P.clear:IsShown(), "nothing selected: no 'Unselect'")
    T.ToggleActive(QA); ADVANCE(1)
    T.ToggleActive(QB); ADVANCE(1)
    local n = 0 for _ in pairs(T.activeSet) do n = n + 1 end
    check(SUPERTRACKED == QB and n == 1, "a second click on another quest: only that one is selected")
    check(P.clear:IsShown() and P.clear.text._text == "Unselect", "'Unselect' shows")
    P.clear._scripts.OnClick(P.clear); ADVANCE(1)
    check(next(T.activeSet) == nil and (SUPERTRACKED == nil or SUPERTRACKED == 0) and not P.clear:IsShown(), "clicked: nothing selected, and it goes")
    T.ToggleActive(QA); ADVANCE(1); T.ToggleActive(QA); ADVANCE(1)
    check(next(T.activeSet) == nil, "a click on the selected quest unselects it")
    noErrors("one selected")
end
section("(2.85) in a group, hovering a quest shows who else is on it")
do
    local ns = CUR
    local T = ns.Tracker
    local r = T.rows[1]
    local id = r.id
    r._scripts.OnEnter(r)
    check(GameTooltip:IsShown() ~= true or T.partyTipOwner == nil, "alone: no party tooltip")
    r._scripts.OnLeave(r)
    IsInGroup = function() return true end
    local asked
    GameTooltip.SetQuestPartyProgress = function(_, q) asked = q; return true end
    r._scripts.OnEnter(r)
    check(asked == id and GameTooltip:IsShown() and T.partyTipOwner == r, "in a group: the game's party progress for that quest")
    r._scripts.OnLeave(r)
    check(not GameTooltip:IsShown() and T.partyTipOwner == nil, "gone when the mouse leaves")
    GameTooltip.SetQuestPartyProgress = function() return false end
    QuestieLoader:ImportModule("QuestieComms").remoteQuestLogs = { [id] = { Bob = {}, Ann = {} } }
    r._scripts.OnEnter(r)
    local text = table.concat(GameTooltip._lines, "|")
    check(text:find("Also on this quest: Ann, Bob", 1, true), "the game has nothing: the names Questie heard: " .. text)
    r._scripts.OnLeave(r)
    GameTooltip.SetQuestPartyProgress = function() error("boom") end
    QuestieLoader:ImportModule("QuestieComms").remoteQuestLogs = nil
    r._scripts.OnEnter(r); r._scripts.OnLeave(r)
    IsInGroup = nil; GameTooltip.SetQuestPartyProgress = nil
    noErrors("party tooltip")
end
local nm = {} for k in pairs(UNKNOWN_METHODS or {}) do nm[#nm + 1] = k end table.sort(nm) print("WIDGET METHODS CALLED: " .. table.concat(nm, " "))
print("FAILS", FAILS)
