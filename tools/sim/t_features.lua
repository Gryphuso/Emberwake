dofile(SIM .. "/lib.lua")
local function section(t) print("== " .. t) end
local function tipText() return table.concat(GameTooltip._lines, "\n") end
local function findPin(ns, key)
    for icon in pairs(PINS.worldmapPinRegistry[ns.REF_WORLD] or {}) do
        for _, s in ipairs(icon.cluster and icon.cluster.starters or {}) do if s.key == key then return icon end end
    end
end
local function openMap(m) WorldMapFrame._mapID = m; WorldMapFrame:Hide(); WorldMapFrame:Show() end

---------------------------------------------------------------- every marker, every tooltip
section("draw every map and open every tooltip (level 25 human with professions)")
local ns = boot({ level = 25, profs = { [333] = 60 } })
local maps, pinsN, tips, merged = 0, 0, 0, 0
for m in pairs(ns.mapIndex) do
    maps = maps + 1
    openMap(m)
    for icon in pairs(PINS.worldmapPinRegistry[ns.REF_WORLD] or {}) do
        pinsN = pinsN + 1
        if #icon.cluster.starters > 1 then merged = merged + 1 end
        icon._scripts.OnEnter(icon)
        if #GameTooltip._lines >= 3 then tips = tips + 1 else check(false, "empty tooltip on map " .. m) end
        check(icon._tex ~= nil or icon.tex._tex ~= nil, "marker without art")
    end
end
print(("  %d maps, %d markers, %d tooltips, %d merged markers"):format(maps, pinsN, tips, merged))
check(pinsN > 100 and tips == pinsN, "tooltips for all markers")
noErrors("draw all")

---------------------------------------------------------------- the cases reported so far
section("reported cases")
ns = boot({ level = 15 })
check(state(ns, 7791) == "handinMissing", "A Donation of Wool: grey lock without wool, got " .. tostring(state(ns, 7791)))
check(state(ns, 8795) == nil, "AQ war effort quest hidden")
check(state(ns, 136) == "drop", "Captain Sanders at 15: loot marker, got " .. tostring(state(ns, 136)))
-- (Questie 12.18 hides Friend of the Library on the map itself, HIDE_ON_MAP: QuestReady follows Questie there)
local libraryHidden = QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests[78150] and true or false
check((libraryHidden and state(ns, 78150) == nil or (not libraryHidden and state(ns, 78150) == "handinMissing")), "Friend of the Library: grey lock without a book (hidden if Questie hides it), got " .. tostring(state(ns, 78150)))
check(state(ns, 91753) == nil, "An Enchanting Lesson hidden without Enchanting")
-- tooltip of the wool quest names the item and the amount
local s = ns.questStarters[7791][1]
local m = next(s.spawns)
openMap(m)
local pin = findPin(ns, s.key)
check(pin ~= nil, "wool quest giver has a marker")
if pin then
    pin._scripts.OnEnter(pin)
    check(tipText():find("Wool Cloth", 1, true) and tipText():find("0/60", 1, true), "wool tooltip shows 0/60: " .. tipText())
end
-- carrying wool, but not enough
PLAYER.items[2592] = 12
FIRE("BAG_UPDATE_DELAYED"); ADVANCE(3)
check(state(ns, 7791) == "handinMissing", "12 wool is not enough")
PLAYER.items[2592] = 60
FIRE("BAG_UPDATE_DELAYED"); ADVANCE(3)
check(state(ns, 7791) == "handin", "60 wool: yellow ?, got " .. tostring(state(ns, 7791)))
-- a library book in the bags makes Friend of the Library ready
PLAYER.items[203754] = 1
FIRE("BAG_UPDATE_DELAYED"); ADVANCE(3)
check((libraryHidden and state(ns, 78150) == nil or (not libraryHidden and state(ns, 78150) == "handin")), "Friend of the Library ready with a book (hidden if Questie hides it), got " .. tostring(state(ns, 78150)))
-- the treasure map in the bags: marker gone
PLAYER.items[1357] = 1
FIRE("BAG_UPDATE_DELAYED"); ADVANCE(3)
check(state(ns, 136) == nil and ns.ctx.carryingStart[136] == 1357, "Captain Sanders: marker gone once you carry the map")
noErrors("reported")

ns = boot({ level = 25, profs = { [333] = 60 } })
check(state(ns, 91753) == "available", "An Enchanting Lesson shown at 25 with Enchanting (grey, profession), got " .. tostring(state(ns, 91753)))
check(state(ns, 136) == nil, "Captain Sanders at 25: too low for a loot marker")
check(ns.WhyHidden(136):find("levels below you", 1, true), "why says too low: " .. tostring(ns.WhyHidden(136)))

---------------------------------------------------------------- smart refresh
section("bags that don't matter cause no refresh")
local before = ns.refreshCount
PLAYER.items[99999] = 5
for i = 1, 30 do FIRE("BAG_UPDATE_DELAYED") end
ADVANCE(3)
check(ns.refreshCount == before, "no refresh for unrelated loot (" .. (ns.refreshCount - before) .. ")")
for i = 1, 30 do FIRE("UPDATE_FACTION") end
ADVANCE(20)
check(ns.refreshCount == before + 1, "30 reputation events: one refresh (" .. (ns.refreshCount - before) .. ")")
PLAYER.combat = true
FIRE("QUEST_ACCEPTED"); ADVANCE(5)
check(ns.refreshCount == before + 1, "no refresh in combat")
PLAYER.combat = false; ADVANCE(2)
check(ns.refreshCount == before + 2, "refresh after combat")
noErrors("smart refresh")

---------------------------------------------------------------- hide / show again
section("Shift-click hides, the list and the faded markers bring back")
ns = boot({ level = 10 })
local giver = ns.starters["m240"]   -- Marshal Dughan, Goldshire
check(giver and giver.state == "available", "Marshal Dughan has an available quest")
openMap(12)
pin = findPin(ns, "m240")
local shownBefore = #ns.ShownQuests(giver, ns.ctx)
PLAYER.shift = true; pin:Click(); PLAYER.shift = false
ADVANCE(2)
check(ns.HiddenCount() >= shownBefore and shownBefore > 0, "quests are in the hidden list")
check(ns.starters["m240"].state == nil, "the marker is gone")
openMap(12)
check(findPin(ns, "m240") == nil, "no pin drawn for it")
local list = ns.HiddenList()
check(#list == ns.HiddenCount() and list[1].kind == "user" and list[1].npc ~= "?" and list[1].zone ~= "?", "hidden list names quest giver: " .. tostring(list[1] and list[1].npc) .. " " .. tostring(list[1] and list[1].kind) .. " " .. #list .. "/" .. ns.HiddenCount())
-- faded on the map, Shift-click brings back
ns.db.showHidden = true; ns.SettingChanged("showHidden"); ADVANCE(2)
openMap(12)
pin = findPin(ns, "m240")
check(pin and pin.cluster.faded and pin._alpha < 1, "hidden quest drawn faded")
pin._scripts.OnEnter(pin)
check(tipText():find("Hidden by you", 1, true), "tooltip says hidden by you")
PLAYER.shift = true; pin:Click(); PLAYER.shift = false
ADVANCE(2)
check(ns.HiddenCount() == 0 and ns.starters["m240"].state == "available", "Shift-click on the faded marker restores")
-- the panel: hide again, restore with the row button and with "Show all"
ns.db.showHidden = false
ns.HideQuest(giver.quests[1]); refresh(ns)
ns.ToggleHiddenPanel(true)
check(QuestReadyHiddenFrame and QuestReadyHiddenFrame:IsShown(), "hidden panel opens")
ns.UnhideAll(); refresh(ns)
check(ns.HiddenCount() == 0, "show all")
noErrors("hide/show")

---------------------------------------------------------------- learning from quest givers
section("quest giver doesn't offer a marked quest / offers an unmarked one")
local q1 = ns.ShownQuests(giver, ns.ctx)[1].id
NPC_GUID = "Creature-0-1-2-3-240-000001"
GOSSIP_AVAILABLE, GOSSIP_ACTIVE = {}, {}
FIRE("GOSSIP_SHOW"); ADVANCE(2)
check(ns.char.notOffered[q1] ~= nil, "not offered is noted")
check(state(ns, q1) == nil, "its marker is hidden")
check(ns.WhyHidden(q1):find("didn't offer", 1, true), "why explains it")
local l2 = ns.HiddenList()
check(#l2 > 0 and l2[1].kind == "npc", "listed under 'not offered'")
-- offered again later: comes back by itself
GOSSIP_AVAILABLE = { { questID = q1 } }
FIRE("GOSSIP_SHOW"); ADVANCE(2)
check(ns.char.notOffered[q1] == nil and state(ns, q1) == "available", "offered again: marker back")
-- level-up clears the rest
FIRE("PLAYER_LEVEL_UP", 11); ADVANCE(4)
check(ns.HiddenCount() == 0, "level-up re-checks not-offered quests")
-- an NPC offers a quest the database thinks is locked behind another quest
local lockedQ
for qid in pairs(QUESTS) do
    local r = ns.Evaluate(ns.ctx, qid, true)
    if r and r.state == "locked" and ns.questStarters[qid] and not ns.ctx.cache[qid] and not ns.dropOnly[qid] then lockedQ = qid break end
end
check(lockedQ ~= nil, "found a quest the database thinks is locked")
local lk = ns.questStarters[lockedQ][1]
NPC_GUID = "Creature-0-1-2-3-" .. lk.id .. "-000001"
GOSSIP_AVAILABLE = { { questID = lockedQ } }
FIRE("GOSSIP_SHOW"); ADVANCE(2)
check(state(ns, lockedQ) == "available" and ns.ctx.cache[lockedQ].learned, "offered quest is shown as available")
-- a quest window without a list: the giver has only that quest
GOSSIP_AVAILABLE = nil
NPC_GUID = "Creature-0-1-2-3-240-000001"
local dq = ns.ShownQuests(giver, ns.ctx)
if #dq >= 2 then
    DETAIL_QUEST = dq[1].id
    FIRE("GOSSIP_CLOSED"); NOW = NOW + 600
    FIRE("QUEST_DETAIL"); ADVANCE(2)
    check(ns.char.notOffered[dq[2].id] ~= nil and ns.char.notOffered[dq[1].id] == nil, "direct quest window: the others are not offered")
end
-- hand-in amounts from the progress window
DETAIL_QUEST = 7791
PROGRESS_ITEMS = { { 2592, 40 } }
FIRE("QUEST_PROGRESS"); ADVANCE(2)
check(ns.Amount(7791, 2592) == 40, "amount learned from the quest giver's window")
noErrors("learning")

---------------------------------------------------------------- filters, settings, windows, map button
section("filters and windows")
ns = boot({ level = 10 })
local c0 = counts(ns)
ns.db.showAvailable = false; ns.SettingChanged("showAvailable")
check(ns.starters["m240"].state ~= "available", "available filter off hides the yellow !")
ns.db.showAvailable = true; ns.SettingChanged("showAvailable")
check(ns.starters["m240"].state == "available", "and on again")
ns.db.showQuestLocked = true; ns.SettingChanged("showQuestLocked"); ADVANCE(3)
check(counts(ns).locked > c0.locked, "quest-locked markers appear when asked (" .. c0.locked .. " -> " .. counts(ns).locked .. ")")
-- a quest locked behind another quest: the tooltip names it and the next step
local shownLocked
for qid, r in pairs(ns.ctx.cache) do
    if r and r.state == "locked" then for _, re in ipairs(r.reasons) do if re.quests then shownLocked = qid end end end
end
if check(shownLocked ~= nil, "a quest locked behind a quest is shown") then
    GameTooltip:SetOwner()
    ns.AddQuestLines(GameTooltip, ns.ctx, shownLocked, ns.ctx.cache[shownLocked])
    check(tipText():find("complete", 1, true) or tipText():find("Complete", 1, true), "tooltip names the requirement: " .. tipText())
end
ns.db.showQuestLocked = false; ns.SettingChanged("showQuestLocked"); ADVANCE(3)
ns.db.hideTrivial = false; ns.SettingChanged("hideTrivial"); ADVANCE(3)
check(counts(ns).available >= c0.available, "low-level quests shown when asked")
QuestReady_Toggle()
check(EmberwakeSettingsFrame and EmberwakeSettingsFrame:IsShown(), "settings window opens")
SlashCmdList.QUESTREADY("hidden"); SlashCmdList.QUESTREADY("why 136"); SlashCmdList.QUESTREADY("report"); SlashCmdList.QUESTREADY("help")
check(QuestReadyDB.report and #QuestReadyDB.report > 10, "report saved")
openMap(12)
check(QuestReadyMapButton and QuestReadyMapButton:IsShown(), "map button exists")
QuestReadyMapButton:Click("LeftButton")
check(QuestReadyMapMenu and QuestReadyMapMenu:IsShown(), "map menu opens")
check(QuestReadyMapMenu._w <= 200 and QuestReadyMapButton._w == 26, "compact menu and round button")
QuestReadyMapButton:Click("RightButton")
-- the settings window is complete: the last option is there and sliders work
local found = {}
local function walk(f) for _, r in ipairs({ f:GetRegions() }) do if r._text then found[r._text] = true end end for _, ch in ipairs({ f:GetChildren() }) do walk(ch) end end
ns.Options.Open("map"); ns.Options.Open("tracker"); ns.Options.Open("general")
walk(EmberwakeSettingsFrame)
check(found["Quest list by region, lowest level first"] ~= nil and found["Hide Completao's pin on the world map"] == nil and found["Icon size"] ~= nil, "sliders, tracker and last options are in the settings window (Completao pin option gone, 2.88)")
-- QuestReady's section in the game's own Show menu
local mod = MENU_MODS and MENU_MODS.MENU_WORLD_MAP_TRACKING
if check(mod ~= nil, "the map's Show menu is extended") then
    local items = {}
    local root = { CreateDivider = function() end, CreateTitle = function(_, t) table.insert(items, { title = t }) end,
        CreateButton = function(_, t, fn) table.insert(items, { text = t, click = fn }) end,
        CreateCheckbox = function(_, t, isSel, set) table.insert(items, { text = t, isSel = isSel, set = set }) end }
    ns.db.mapButton = true; ns.db.showMenuSeen = nil; ns.UpdateMapButton()
    mod(nil, root)
    check(#items == 11 and items[1].title, "title, 8 marker types, hidden quests, settings: " .. #items)
    check(ns.db.mapButton == false and not QuestReadyMapButton:IsShown(), "the separate button is switched off once the game's menu carries the options")
    local before = ns.db.showAvailable
    check(items[2].isSel() == before, "checkbox reflects the setting")
    items[2].set(); check(ns.db.showAvailable == (not before) and items[2].isSel() == (not before), "checkbox toggles the setting")
    items[2].set()
    check(items[8].isSel() == (not ns.db.hideTrivial), "'Low-level too' is the reverse of 'hide low-level'")
end
noErrors("windows")

---------------------------------------------------------------- selected spot
section("selected spot: shaped glow on the marker")
ns = boot({ level = 10 })
openMap(12)
local sp = ns.starters["m240"].spawns[12][1]
TOMTOM_CB("ArrowTargetChanged", { 12, sp[1] / 100, sp[2] / 100 }); ADVANCE(1)
check(ns.HighlightInfo():find("world=own marker", 1, true), "glow sits on our marker: " .. ns.HighlightInfo())
pin = findPin(ns, "m240")
check(pin.tex._alpha == 0, "original is faded under the enlarged copy")
check(ns.HighlightInfo():find("(mask)", 1, true), "glow is drawn with masks: " .. ns.HighlightInfo())
openMap(12)   -- redraw: alpha restored on pooled frames, glow re-attached
pin = findPin(ns, "m240")
check(pin.tex._alpha == 0 and ns.HighlightInfo():find("world=own marker", 1, true), "re-attached after redraw")
-- another addon's icon on a spot of its own
local foreign = CreateFrame("Button"); foreign:SetSize(16, 16); foreign.texture = foreign:CreateTexture(); foreign.texture:SetTexture("Interface\\x")
PINS:AddWorldMapIconMap("Questie", foreign, 12, 0.10, 0.10)
TOMTOM_CB("ArrowTargetChanged", { 12, 0.101, 0.101 }); ADVANCE(1)
check(ns.HighlightInfo():find("world=another addon's icon", 1, true), "glow on another addon's icon: " .. ns.HighlightInfo())
check(foreign.texture._alpha == 0 and pin.tex._alpha == 1, "old marker restored, new one covered")
TOMTOM_CB("ArrowTargetChanged", { 12, 0.9, 0.9 }); ADVANCE(1)
check(ns.HighlightInfo():find("world=own pin", 1, true) and foreign.texture._alpha == 1, "no icon there: own pin, icon restored")
check(ns.HighlightInfo():find("minimap=none", 1, true) and not next(PINS.minimapPinRegistry["QuestReadyGlowMini"] or {}), "but no pin of ours on the minimap: " .. ns.HighlightInfo())
-- a click on an empty part of the map clears the selection (a waypoint QuestReady set: a marker click)
ns.SetWaypoint(12, 90, 90, "Our marker"); TOMTOM_CB("ArrowTargetChanged", ns.lastUid); ADVANCE(1)
local removed
TomTom.RemoveWaypoint = function(_, uid) removed = uid; TOMTOM_CB("ArrowTargetChanged", nil) end
check(CANVAS_CLICK ~= nil, "map click handler registered")
WorldMapFrame._mapID = 1                      -- looking at another map: nothing happens
CANVAS_CLICK(WorldMapFrame, "LeftButton")
check(ns.target ~= nil, "a click on another map leaves the selection")
WorldMapFrame._mapID = 12
CANVAS_CLICK(WorldMapFrame, "RightButton")
check(ns.target ~= nil, "right-click leaves the selection")
check(CANVAS_CLICK(WorldMapFrame, "LeftButton") == false, "the click is passed on to the game")
ADVANCE(1)
check(ns.target == nil and removed ~= nil, "left-click on an empty spot clears the waypoint and the glow")
TomTom.RemoveWaypoint = function() end
TOMTOM_CB("ArrowTargetChanged", nil); ADVANCE(1)
check(ns.target == nil, "arrow cleared")
check(TomTom.db.profile.worldmap.enable == false, "TomTom's map dot is off")
check(TomTom.db.profile.minimap.enable == false, "TomTom's minimap icon is off")
-- picking another quest that has nowhere to point: the old waypoint (one of ours) doesn't stay behind
ns.SetWaypoint(12, 50, 50, "Old step"); TOMTOM_CB("ArrowTargetChanged", ns.lastUid); ADVANCE(1)
local cleared
TomTom.RemoveWaypoint = function(_, uid) cleared = uid; TOMTOM_CB("ArrowTargetChanged", nil) end
SUPERTRACKED = 555; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(2)
check(cleared ~= nil and ns.target == nil, "stale waypoint cleared when another quest is picked")
-- ... but when the waypoint does move with the new quest, it is kept
TOMTOM_CB("ArrowTargetChanged", { 12, 0.5, 0.5, title = "Step A" }); ADVANCE(1)
cleared = nil
SUPERTRACKED = 556; FIRE("SUPER_TRACKING_CHANGED")
TOMTOM_CB("ArrowTargetChanged", { 12, 0.6, 0.6, title = "Step B" }); ADVANCE(2)
check(cleared == nil and ns.target and ns.target.title == "Step B", "a waypoint that follows the new quest stays")
-- Completao's waypoints are never taken away (2.86, Sven: "don't remove Completao waypoint anymore")
cleared = nil
local completaoWp = { 12, 0.3, 0.3, title = "Completao: next step" }    -- TomTom waypoint Completao set
TOMTOM_CB("ArrowTargetChanged", completaoWp); ADVANCE(1)
check(ns.target and ns.target.uid == completaoWp and not (ns.IsOwnWaypoint and ns.IsOwnWaypoint(ns.target)), "Completao's waypoint is selected, not ours")
SUPERTRACKED = 557; FIRE("SUPER_TRACKING_CHANGED"); ADVANCE(3)
check(cleared == nil and ns.target and ns.target.uid == completaoWp, "picking another quest keeps Completao's waypoint")
WorldMapFrame._mapID = 12
CANVAS_CLICK(WorldMapFrame, "LeftButton"); ADVANCE(1)
check(cleared == nil and ns.target and ns.target.uid == completaoWp, "a click on an empty map spot keeps Completao's waypoint")
-- our own marker click still replaces only our own previous waypoint, never Completao's
local addRemoved = {}
TomTom.RemoveWaypoint = function(_, uid) table.insert(addRemoved, uid) end
ns.SetWaypoint(12, 40, 40, "Ours A"); ns.SetWaypoint(12, 41, 41, "Ours B")
local hitCompletao = false
for _, u in ipairs(addRemoved) do if u == completaoWp then hitCompletao = true end end
check(not hitCompletao and #addRemoved >= 1, "our marker clicks only replace our own waypoint")
-- without TomTom: the game's own waypoint is only cleared when we set it
local saveTT = TomTom; TomTom = nil
local userCleared = 0
local saveClear = C_Map.ClearUserWaypoint
C_Map.ClearUserWaypoint = function() userCleared = userCleared + 1 end
ns.target = { m = 12, x = 30, y = 30 }      -- a game waypoint someone else (Completao) set
ns.ClearSelection()
check(userCleared == 0 and ns.target ~= nil, "the game's waypoint set by another addon stays")
ns.lastUserPoint = { m = 12, x = 30, y = 30 }  -- as if QuestReady had set it
ns.ClearSelection()
check(userCleared == 1 and ns.target == nil, "the game's waypoint we set ourselves is cleared")
C_Map.ClearUserWaypoint = saveClear; TomTom = saveTT
TomTom.RemoveWaypoint = function() end
TOMTOM_CB("ArrowTargetChanged", nil); ADVANCE(1)
noErrors("highlight")

---------------------------------------------------------------- other addons: off, and back
section("Completao's Focused Quest window")
local focus = CreateFrame("Frame", "CompletaoFocusFrame")     -- Completao makes it later, when it first needs it
focus:Show(); ADVANCE(3)
check(not focus:IsShown(), "hidden once it exists")
focus:Show()
check(not focus:IsShown(), "and stays hidden when Completao shows it again")
ns.db.hideCompletaoFocus = false; ns.SettingChanged("hideCompletaoFocus")
check(focus:IsShown(), "option off: back")
ns.db.hideCompletaoFocus = true; ns.SettingChanged("hideCompletaoFocus")
check(not focus:IsShown(), "option on: hidden")
noErrors("completao focus")

section("other addons switched off and restored")
check(Questie.db.profile.enableAvailable == false and Questie.db.profile.enableAvailableItems == false, "Questie start icons off")
ns.RestoreOtherAddons()
check(Questie.db.profile.enableAvailable == true and TomTom.db.profile.worldmap.enable == true and TomTom.db.profile.minimap.enable == true, "restore puts all three back")
check(next(ns.db.restore) == nil, "nothing left to restore")
noErrors("integrations")

---------------------------------------------------------------- waypoints
section("waypoints")
ns = boot({ level = 10 })
openMap(12)
pin = findPin(ns, "m240"); pin:Click()
check(LAST_WP and LAST_WP.m == 12 and LAST_WP.title == "Marshal Dughan", "waypoint on click")
noErrors("waypoints")

---------------------------------------------------------------- saved data survives a reload
section("reload keeps hidden quests and settings")
ns.HideQuest(783); ns.db.iconSize = 26
ns = boot({ level = 10 }, true)
check(ns.char.hidden[783] and ns.db.iconSize == 26, "kept across reload")

---------------------------------------------------------------- NPC mouseover
section("quest info on the quest giver")
ns = boot({ level = 10 })
NPC_GUID = "Creature-0-1-2-3-240-000001"
GameTooltip:SetOwner()
if TOOLTIP_UNIT_HOOK then TOOLTIP_UNIT_HOOK(GameTooltip) end
check(TOOLTIP_UNIT_HOOK ~= nil and tipText():find("Can accept now", 1, true), "mouseover tooltip lists the quest: " .. tipText())
noErrors("npc tooltip")

---------------------------------------------------------------- useful rewards on grey quests
section("grey quests kept for a bag or an upgrade")
ITEMINFO = {}
local bagQuest, gearQuest
ns = boot({ level = 40 })
for qid, items in pairs(ns.REWARD_ITEMS) do
    local q = QUESTS[qid]
    local pr = ns.Evaluate(ns.ctx, qid, true)
    if q and q[5] and q[5] > 0 and q[5] < 20 and ns.questStarters[qid] and not ns.ctx.cache[qid] and pr and pr.state == 'available' and not ns.HandinInfo(qid)
        and ns.WhyHidden(qid) and ns.WhyHidden(qid):find("low-level", 1, true) then
        if not bagQuest then bagQuest = qid; ITEMINFO[items[1]] = { class = 1, sub = 0, name = "Bag" }
        elseif not gearQuest and items[1] and not ITEMINFO[items[1]] then gearQuest = qid; ITEMINFO[items[1]] = { class = 4, sub = 1, loc = "INVTYPE_HEAD", name = "Hat", ilvl = 15 } end
    end
end
check(bagQuest and gearQuest, "found grey quests with rewards")
ns.ResetHandy(); refresh(ns)
check(state(ns, bagQuest) ~= nil and type(ns.ctx.keptGrey[bagQuest]) == "table" and ns.ctx.keptGrey[bagQuest].kind == "bag", "grey quest with a bag reward is shown")
check(state(ns, gearQuest) ~= nil and ns.ctx.keptGrey[gearQuest].kind == "upgrade", "grey quest with an upgrade (empty slot) is shown")
function GetInventoryItemLink() return "equipped" end
ITEMINFO.equipped = { ilvl = 40, name = "Equipped" }
FIRE("PLAYER_EQUIPMENT_CHANGED"); ADVANCE(8)
check(state(ns, gearQuest) == nil, "not an upgrade any more once you wear better")
function GetInventoryItemLink() return nil end
ITEMINFO = nil
noErrors("handy")

---------------------------------------------------------------- upgrade from version 1
section("settings from version 1 are taken over")
RESET()
QuestReadyDB = { enabled = true, showMinimap = true, glowTarget = true, hideCompletaoPin = true, showHandinMissing = true,
    showQuestLocked = false, showLocked = true, hideQuestie = true, showRepeatable = true, lockedLevelRange = 3,
    hideFQP = true, dropLevelBelow = 3, hideTrivial = true, iconSize = 18, v2 = true }
local v1 = QuestReadyDB
ns = boot({ level = 15 }, true)
check(ns.db == v1 and ns.db.iconSize == 18 and ns.db.showAvailable == true and ns.db.learn == true, "old settings kept, new ones defaulted")
check(ns.db.restore.questieAvailable == true or Questie.db.profile.enableAvailable == false, "restore info present")
ns.RestoreOtherAddons()
check(Questie.db.profile.enableAvailable == true, "restore works for a version 1 install")
noErrors("upgrade")

section("low-level quests that unlock something worth doing")
do
    local ns = boot({ level = 30 })
    ns.db.hideTrivial = true; refresh(ns)
    local c = ns.ctx
    local chain, shownChain, plain = 0, 0, 0
    for id, why in pairs(c.keptGrey) do
        if why == "chain" then
            chain = chain + 1
            local r = ns.Evaluate(c, id, false)
            if r then shownChain = shownChain + 1 end
            -- there really is something behind it
            local ok = false
            local function walk(q, d)
                for _, later in ipairs(ns.unlocks[q] or {}) do
                    local e = ns.Evaluate(c, later, true)
                    if e and ((e.qLevel or 0) >= c.level - c.greenRange or (e.qLevel or 0) <= 0 or ns.WhyRelevantWhenGrey(later) or ns.HandyReward(later)) then ok = true end
                    if not ok and d < 8 then walk(later, d + 1) end
                end
            end
            walk(id, 0)
            check(ok, "kept as 'chain' but nothing worthwhile behind it: " .. id)
            check(ns.LeadsOn(id) == true, "tracker agrees: no 'low level' tag for " .. id)
        end
    end
    print(("  %d low-level quests kept because they unlock something"):format(chain))
    print(("  %d of them have a marker now"):format(shownChain))
    check(chain > 0 and shownChain > 0, "such quests exist and are shown")
    -- and one with nothing behind it is still hidden
    local hiddenPlain
    for id in pairs(ns.questStarters) do
        if not hiddenPlain and ns.WhyHidden(id) and ns.WhyHidden(id):find("doesn't unlock", 1, true) then hiddenPlain = id end
    end
    check(hiddenPlain and ns.LeadsOn(hiddenPlain) == false, "a low-level quest that leads nowhere stays hidden")
    noErrors("chain")
end

section("an abandoned quest gets its marker back")
do
    local ns = boot({ level = 22 })
    COMPLETE[986] = true; COMPLETE[993] = true; COMPLETE[990] = true     -- (the follow-up is done)
    refresh(ns)
    check(ns.WhyHidden(994) ~= nil, "Escape Through Force: the database thinks it is closed: " .. tostring((ns.WhyHidden(994))))
    Questie.db.char.journey = { { Event = "Quest", SubType = "Accept", Quest = 994 }, { Event = "Quest", SubType = "Abandon", Quest = 994 } }
    check(ns.LearnAbandoned() == 1, "found in Questie's journal")
    refresh(ns)
    check(ns.WhyHidden(994) == nil and state(ns, 994) == "available", "abandoned: shown as available again")
    -- dropped while playing
    ns.char.offered[994] = nil; refresh(ns)
    FIRE("QUEST_REMOVED", 994); ADVANCE(4)
    check(ns.char.offered[994] == true, "dropping it in the game is noticed")
    check(state(ns, 994) == "available", "and the marker comes back: " .. tostring(state(ns, 994)))
    -- turned in is not abandoned
    ns.char.offered[995] = nil
    FIRE("QUEST_TURNED_IN", 995); FIRE("QUEST_REMOVED", 995); ADVANCE(2)
    check(not ns.char.offered[995], "a quest turned in is not taken for abandoned")
    Questie.db.char.journey = nil
    for _, id in ipairs({ 986, 993, 990 }) do COMPLETE[id] = nil end
    noErrors("abandoned")
end

section("a quest giver standing somewhere the data doesn't list")
do
    local ns = boot({ level = 24, map = 10, x = 0.687, y = 0.697 })
    local s = ns.starters["m271866"]
    check(s and #s.spawns[10] == 2, "the Night Watch Guard has two spots in the data")
    NPC_GUID = "Creature-0-1-2-3-271866-000001"
    GOSSIP_AVAILABLE, GOSSIP_ACTIVE = { { questID = 98372 } }, {}
    FIRE("GOSSIP_SHOW"); ADVANCE(3)
    check(#s.spawns[10] == 3 and math.abs(s.spawns[10][3][1] - 68.7) < 0.01, "talking to it here adds this spot")
    check(ns.db.learnedSpots and ns.db.learnedSpots["m271866"] and #ns.db.learnedSpots["m271866"] == 1, "and keeps it")
    FIRE("GOSSIP_SHOW"); ADVANCE(3)
    check(#s.spawns[10] == 3, "only once")
    -- after a reload the spot is still there
    ns = boot({ level = 24, map = 10 }, true)
    check(#ns.starters["m271866"].spawns[10] == 3, "kept after a reload")
    GOSSIP_AVAILABLE, GOSSIP_ACTIVE, NPC_GUID = nil, nil, nil
    noErrors("learned spot")
end

section("an item quest that a quest giver elsewhere also starts (Ira's Dagger, Lost Stalkers)")
do
    local ns = boot({ level = 26, map = 10, x = 0.10, y = 0.45 })
    local qid, item = 96137, 281143
    local d = ns.starters["d" .. item]
    check(d and d.spawns[10] and #d.spawns[10] > 0, "the Lost Stalkers' spots in Duskwood are known")
    check(state(ns, qid) == "available", "the quest itself stays available, got " .. tostring(state(ns, qid)))
    check(d and d.state == "drop", "Duskwood gets a loot-bag marker for it, got " .. tostring(d and d.state))
    check(not ns.dropOnly[qid], "it is not taken for an item-only quest")
    -- the quest giver the data lists keeps its normal marker
    local giver = ns.starters["m6176"]
    check(giver and giver.state == "available", "the quest giver keeps a yellow !")
    -- tooltip at the Lost Stalkers speaks of the item
    openMap(10)
    local pin = findPin(ns, "d" .. item)
    check(pin ~= nil, "the marker is drawn on the Duskwood map")
    if pin then
        pin._scripts.OnEnter(pin)
        local t = tipText()
        check(t:find("Starts from an item") and t:find("Lost Stalker"), "tooltip names the item and the Lost Stalker")
    end
    -- carrying the dagger: no marker at the Lost Stalkers any more
    PLAYER.items[item] = 1
    refresh(ns)
    check(d.state == nil, "no loot marker while the dagger is in your bags, got " .. tostring(d.state))
    PLAYER.items[item] = nil
    refresh(ns)
    check(d.state == "drop", "back once the dagger is gone")
    noErrors("item quest with a quest giver")
end

section("Silvia's Sword: Horde shaman only in the data, but an Alliance mage can take it (Grant's Shield unconfirmed)")
do
    local ns = boot({ level = 26, map = 10, race = "Human", faction = "Alliance" })
    do
        local qid, item = 79363, 281145
        check(state(ns, qid) == "available", qid .. " available for an Alliance human, got " .. tostring(state(ns, qid)))
        local d = ns.starters["d" .. item]
        check(d and d.spawns[10] and d.state == "drop", qid .. ": loot-bag marker in Duskwood")
        check(ns.WhyHidden(qid) == nil, qid .. ": not reported as hidden")
    end
    -- Grant's Shield keeps what the data says until confirmed in game
    check(not ns.ANY_RACE[79362], "Grant's Shield is not overridden")
    check(state(ns, 79362) == nil, "Grant's Shield follows the data (not shown for an Alliance mage), got " .. tostring(state(ns, 79362)))
    check(ns.WhyHidden(79362) ~= nil, "and /qready why says why")
    -- carrying Ira's Dagger: no marker at the Lost Stalkers, a chat reminder instead
    local printed = {}
    local oldPrint = ns.Print
    ns.Print = function(msg) printed[#printed + 1] = msg; oldPrint(msg) end
    PLAYER.items[281143] = 1
    refresh(ns)
    local reminded = false
    for _, m in ipairs(printed) do if m:find("Ira's Dagger", 1, true) and m:find("right-click", 1, true) then reminded = true end end
    check(reminded, "carrying Ira's Dagger gives a chat reminder")
    PLAYER.items[281143] = nil
    ns.Print = oldPrint
    noErrors("race fix")
end

section("an error during a refresh doesn't stop later updates of map and tracker")
do
    local ns = boot({ level = 12 })
    local before = ns.refreshCount or 0
    local real = ns.ResultAt
    local broke = false
    ns.ResultAt = function(...) if not broke then broke = true; error("test error") end return real(...) end
    refresh(ns)
    ns.ResultAt = real
    check(broke, "the test error was raised")
    check(not ns.refreshing, "not stuck in 'refreshing' after an error")
    refresh(ns)
    check((ns.refreshCount or 0) > before, "the next refresh runs and finishes")
    -- and a refresh that got lost some other way is given up after half a minute
    ns.refreshing = true
    ns.refreshStarted = GetTime()
    local n = ns.refreshCount
    refresh(ns)
    check(ns.refreshCount == n, "a running refresh is not doubled")
    ADVANCE(31)
    refresh(ns)
    check(ns.refreshCount > n and not ns.refreshing, "a lost refresh doesn't block updates")
    -- the test error was logged; clear it so the next sections start clean
    check(#QuestReadyDB.errors >= 1, "the error is written to the error log")
    for i = #QuestReadyDB.errors, 1, -1 do QuestReadyDB.errors[i] = nil end
    noErrors("refresh after an error")
end

section("a quest with several quest givers: one that doesn't offer it hides it everywhere (as in 2.38)")
do
    local ns = boot({ level = 12, map = 12 })
    local qid = 109   -- Report to Gryan Stoutmantle: several guards in Elwynn and Westfall start it
    local givers = {}
    for _, s in ipairs(ns.questStarters[qid] or {}) do givers[#givers + 1] = s end
    check(#givers >= 4, "all its quest givers are marked, got " .. #givers)
    local a, b = ns.starters["m240"], ns.starters["m261"]
    check(a and a.state and b and b.state, "two of them have a marker")
    local function has(s) for _, e in ipairs(ns.ShownQuests(s, ns.ctx)) do if e.id == qid then return true end end end
    check(has(a) and has(b), "both list the quest")
    NPC_GUID = "Creature-0-1-2-3-240-000001"
    GOSSIP_AVAILABLE, GOSSIP_ACTIVE = {}, {}
    FIRE("GOSSIP_SHOW"); ADVANCE(3)
    check(ns.char.notOffered[qid] ~= nil, "not offered at Marshal Dughan is noted")
    check(not has(a) and not has(b), "hidden at every quest giver")
    check(state(ns, qid) == nil, "the quest is hidden")
    check((ns.WhyHidden(qid) or ""):find("didn't offer", 1, true), "why explains it")
    -- the hidden-quests list and the map agree: listed once, and not on the map
    local listed = 0
    for _, e in ipairs(ns.HiddenList()) do if e.id == qid then listed = listed + 1 end end
    check(listed == 1, "listed once under hidden quests, got " .. listed)
    -- with "show hidden" it is faded at all of them
    ns.db.showHidden = true; refresh(ns)
    local fa, fb
    for _, e in ipairs(ns.ShownQuests(a, ns.ctx)) do if e.id == qid then fa = e.r end end
    for _, e in ipairs(ns.ShownQuests(b, ns.ctx)) do if e.id == qid then fb = e.r end end
    check(fa and fa.hidden == "npc" and fb and fb.hidden == "npc", "faded at every giver with show-hidden on")
    ns.db.showHidden = false; refresh(ns)
    -- a note saved by 2.40-2.42 (one quest giver in note.keys) also hides it everywhere
    ns.char.notOffered[qid] = { level = 12, key = "m240", keys = { m240 = true } }
    refresh(ns)
    check(state(ns, qid) == nil and not has(b), "old per-giver note: hidden everywhere")
    -- offered again by one of them: back everywhere
    NPC_GUID = "Creature-0-1-2-3-261-000001"
    GOSSIP_AVAILABLE = { { questID = qid } }
    FIRE("GOSSIP_CLOSED"); NOW = NOW + 600
    FIRE("GOSSIP_SHOW"); ADVANCE(3)
    check(ns.char.notOffered[qid] == nil, "offered again: the note is gone")
    check(state(ns, qid) == "available" and has(a) and has(b), "back at every quest giver")
    GOSSIP_AVAILABLE, GOSSIP_ACTIVE, NPC_GUID = nil, nil, nil
    noErrors("several quest givers")
end

section("/qready report says when the map last updated, and why it waits")
do
    local ns = boot({ level = 12 })
    refresh(ns)
    local line = ns.MapUpdateInfo()
    check(line:find("last finished", 1, true), "last update time shown: " .. line)
    check(not line:find("combat", 1, true), "no combat note outside combat")
    local found = false
    for _, l in ipairs(ns.BuildReport()) do if tostring(l):find("Map update", 1, true) then found = true end end
    check(found, "the report has a 'Map update' line")
    -- in combat a requested update waits; the report says so
    PLAYER.combat = true
    ns.ScheduleRefresh(0)
    ADVANCE(2)
    line = ns.MapUpdateInfo()
    check(line:find("in combat", 1, true) and line:find("waiting", 1, true), "combat and the waiting update shown: " .. line)
    PLAYER.combat = false
    ADVANCE(2)
    line = ns.MapUpdateInfo()
    check(not line:find("waiting", 1, true), "after combat the update ran: " .. line)
    -- a refresh that is running shows as such
    ns.refreshing, ns.refreshStarted = true, GetTime() - 5
    check(ns.MapUpdateInfo():find("running for 5 s", 1, true), "a running update shows: " .. ns.MapUpdateInfo())
    ns.refreshing = false
    noErrors("map update report")
end

section("every way a quest can start gets a marker (audit of the whole quest data)")
do
    for _, who in ipairs({ { faction = "Alliance", race = "Human", class = "MAGE" }, { faction = "Horde", race = "Orc", class = "WARRIOR" } }) do
        who.level = 30
        local ns = boot(who)
        local QDB = QuestieLoader:ImportModule("QuestieDB")
        local multi, missed = 0, {}
        for qid in pairs(QUESTS) do
            local sb = QDB.QueryQuestSingle(qid, "startedBy")
            if type(sb) == "table" then
                local srcs = {}
                for _, n in ipairs(sb[1] or {}) do
                    local fac = QDB.QueryNPCSingle(n, "friendlyToFaction")
                    local other = (fac == "H" and who.faction == "Alliance") or (fac == "A" and who.faction == "Horde")
                    if not other then srcs[#srcs + 1] = "m" .. n end
                end
                for _, o in ipairs(sb[2] or {}) do srcs[#srcs + 1] = "o" .. o end
                for _, i in ipairs(sb[3] or {}) do srcs[#srcs + 1] = "d" .. i end
                if #srcs > 1 then
                    multi = multi + 1
                    local linked = {}
                    for _, s in ipairs(ns.questStarters[qid] or {}) do linked[s.key] = true end
                    for _, k in ipairs(srcs) do
                        -- a start with a place on the world map must be linked to the quest
                        local s = ns.starters[k]
                        if s and next(s.spawns) and not linked[k] then missed[#missed + 1] = qid .. ":" .. k end
                        if s == nil then missed[#missed + 1] = qid .. ":" .. k .. "(never looked at)" end
                    end
                end
            end
        end
        print(("  %s: %d quests with more than one start, %d starts without a marker"):format(who.faction, multi, #missed))
        check(multi > 100, "found the quests with several starts")
        check(#missed == 0, "every start with a place is marked: " .. table.concat(missed, " "))
        noErrors("audit " .. who.faction)
    end
end

---------------------------------------------------------------- low-level item-drop quests (2.60)
section("item-drop quests below the level limit show with 'Low-level too' ticked")
ns = boot({ level = 31 })
ns.db.dropLevelBelow = 2
ns.db.hideTrivial = true
refresh(ns)
openMap(10)
check(findPin(ns, "d281143") == nil, "Ira's Dagger (25) drop marker hidden at 31 with low-level off")
check(findPin(ns, "d281142") ~= nil, "Merrick's Bow (30) drop marker shown at 31")
ns.db.hideTrivial = false
refresh(ns)
openMap(10)
check(findPin(ns, "d281143") ~= nil, "Ira's Dagger (25) drop marker shown at 31 with 'Low-level too'")
check(findPin(ns, "d281145") ~= nil, "Silvia's Sword (27) drop marker shown at 31 with 'Low-level too'")
noErrors("low-level drops")

section("a marker at the same spot as the game's own quest icon goes beside it")
do
    local was = C_QuestLog.GetQuestsOnMap
    C_QuestLog.GetQuestsOnMap = function(m) return { { questID = 1, x = 0.50, y = 0.40 }, { questID = 2, x = "bad" } } end
    local spots = ns.GameQuestSpots(1429)
    check(#spots == 1 and math.abs(spots[1].x - 50) < 0.01, "the game's icons are read (bad ones skipped)")
    local x, y = ns.BesideGameQuest(spots, 50.5, 40.2, 1.3, 1.9)
    check(x > 51.5 and y < 40, "ours on the same spot: moved beside it " .. x .. "," .. y)
    local x2, y2 = ns.BesideGameQuest(spots, 60, 40, 1.3, 1.9)
    check(x2 == 60 and y2 == 40, "ours elsewhere: stays")
    C_QuestLog.GetQuestsOnMap = function() error("boom") end
    check(#ns.GameQuestSpots(1429) == 0, "an error in the game call: no spots, no error")
    C_QuestLog.GetQuestsOnMap = was
    check(ns.DrawWorldZone(1429) ~= nil, "drawing a map still works")
end

section("(2.87) the player sees the name Emberwake, never the old QuestReady")
do
    local texts = {}
    local function walk(f) for _, r in ipairs({ f:GetRegions() }) do if type(r._text) == "string" then texts[#texts + 1] = r._text end end for _, ch in ipairs({ f:GetChildren() }) do walk(ch) end end
    walk(EmberwakeSettingsFrame)
    if QuestReadyHiddenFrame then walk(QuestReadyHiddenFrame) end
    local title, old = nil, {}
    for _, s in ipairs(texts) do
        if s:find("^Emberwake") then title = s end
        local plain = s:gsub("|T.-|t", "")   -- icon paths aren't shown as text
        if plain:find("QuestReady") or plain:find("qready") then old[#old + 1] = s end
    end
    check(title ~= nil, "the settings window's title starts with Emberwake")
    check(#old == 0, "no old name in the settings window or hidden-quests panel: " .. table.concat(old, " | "))
    check(ns.PREFIX:find("Emberwake") and not ns.PREFIX:find("QuestReady"), "chat lines start with Emberwake")
    check(SLASH_QUESTREADY3 == "/emberwake" and SLASH_QUESTREADY1 == "/qready", "/emberwake opens it, /qready still works too")
    local printed = {}
    local was = print
    print = function(...) printed[#printed + 1] = table.concat({ tostringall and tostringall(...) or tostring((...)) }, " ") end
    SlashCmdList.QUESTREADY("help")
    SlashCmdList.QUESTREADY("report")
    print = was
    local bad = 0
    for _, s in ipairs(printed) do if s:find("QuestReady[^D_]") or s:find("/qready") then bad = bad + 1; print("    old name: " .. s) end end
    check(#printed > 5 and bad == 0, "help and report lines say Emberwake (" .. #printed .. " lines)")
    check(ns.BuildReport()[1] == "Emberwake: " .. TOC_VERSION, "the report names Emberwake's version (one version for the whole addon): " .. ns.BuildReport()[1])
end

section("Completao's map pin: always small and still, but shown (2.89)")
do
    -- Sven had switched the old option off; the pin must get the small look anyway
    local saved = QuestReadyDB; saved.hideCompletaoPin = false
    ns = boot({ level = 10 }, true)
    check(ns.db.hideCompletaoPin == true, "the small look is switched on at every start, whatever was saved")
    -- Completao's pin as Completao builds it: 1x1 holder (DIALOG), a 44x44 pin with a base and an icon, a bounce
    local holder = CreateFrame("Frame", nil, WorldMapFrame:GetCanvas())
    holder:SetSize(1, 1); holder:SetFrameStrata("DIALOG"); holder:SetAlpha(1)
    local pinF = CreateFrame("Frame", nil, holder); pinF:SetSize(44, 44)
    local base = pinF:CreateTexture(); base:SetTexture("Interface\\AddOns\\Completao\\Icons\\PinBase.png")
    base.GetDrawLayer = function() return "ARTWORK" end
    local icon = pinF:CreateTexture(); icon:SetSize(22, 22); icon:SetPoint("CENTER", pinF, "TOP", 0, -18)
    icon.GetDrawLayer = function() return "OVERLAY" end
    local playing = true
    local hop = { Play = function() playing = true end, Stop = function() playing = false end, IsPlaying = function() return playing end }
    pinF.GetAnimationGroups = function() return hop end
    holder:Show()
    openMap(12); ADVANCE(1)
    check(holder:IsShown(), "Completao's pin stays on the map (it shows where a step you clicked is)")
    local w, h = pinF:GetSize()
    check(w == 24 and h == 24, "it is drawn small: " .. tostring(w))
    check(select(1, icon:GetSize()) == 12, "its icon is made small with it")
    check(not playing, "it doesn't bounce")
    hop:Play()
    check(not playing, "and doesn't start bouncing again")
    check(ns.CompletaoPinInfo():find("small and still", 1, true), "report: " .. ns.CompletaoPinInfo())
    -- a step clicked in Completao's chain: its waypoint; our own pin doesn't double it
    local completaoWp = { 12, 0.9, 0.9, title = "Completao: next step" }
    local gone
    TomTom.RemoveWaypoint = function(_, uid) gone = uid end
    TOMTOM_CB("ArrowTargetChanged", completaoWp); ADVANCE(1)
    check(ns.HighlightInfo():find("world=Completao's pin", 1, true), "no second pin of ours on it: " .. ns.HighlightInfo())
    CANVAS_CLICK(WorldMapFrame, "LeftButton"); ADVANCE(1)
    check(gone == nil and ns.target and ns.target.uid == completaoWp, "Completao's waypoint stays")
    -- Completao's pin not on this map (faded out by Completao): our own small pin marks the spot
    holder:SetAlpha(0); ns.UpdateHighlight()
    check(ns.HighlightInfo():find("world=own pin", 1, true), "Completao's pin faded out: our pin there: " .. ns.HighlightInfo())
    holder:SetAlpha(1)
    -- "Restore other addons" gives it its own look back
    ns.RestoreOtherAddons()
    check(select(1, pinF:GetSize()) == 44 and playing, "restore: its own size and bounce back")
    TomTom.RemoveWaypoint = function() end
    TOMTOM_CB("ArrowTargetChanged", nil); ADVANCE(1)
    noErrors("completao pin")
end

section("(2.90) Emberwake's own quest chains instead of Completao")
do
    local ns = boot({ level = 20 })
    LOADED.Completao = false
    local pinOn = false
    EmberwakeChainsAPI = { version = 1, HasQuest = function() return true end, ShowQuest = function() return true end,
        PinShown = function() return pinOn end }
    check(ns.ChainsActive(), "the quest chains are seen as running")
    check(not ns.CompletaoPinShown(), "no chain pin on the map: none reported")
    pinOn = true
    check(ns.CompletaoPinShown(), "the chains' own small pin on the map: QuestReady's round pin stands aside")
    pinOn = false
    EmberwakeChainsAPI.PinShown = function() error("broken") end
    check(not ns.CompletaoPinShown(), "an error in it is caught")
    -- the Focused Quest window of the chains follows the same option as Completao's did
    ns.db.hideCompletaoFocus = true
    ns.HookCompletaoFocus()
    local focus = CreateFrame("Frame", "EmberwakeChainsFocusFrame")
    focus:Show(); ADVANCE(3)
    check(not focus:IsShown(), "the chains' Focused Quest window is hidden with the option on")
    ns.db.hideCompletaoFocus = false; ns.SettingChanged("hideCompletaoFocus")
    check(focus:IsShown(), "option off: it shows")
    local line
    for _, l in ipairs(ns.BuildReport()) do if l:find("^Quest chains") then line = l end end
    check(line and line:find("Emberwake's own", 1, true), "report line: " .. tostring(line))
    EmberwakeChainsAPI = nil
    _G.EmberwakeChainsFocusFrame = nil
    noErrors("own quest chains")
end

section("(1.5.37) one settings window with tabs for everything")
do
    local ns = boot()
    openMap(12)
    local O = ns.Options
    check(O and type(O.Open) == "function", "the settings window's code is loaded")
    for _, p in ipairs(O.PAGES) do O.Open(p.id); check(O.Current() == p.id and O.Frame():IsShown(), "page opens: " .. p.id) end
    check(#O.PAGES == 8, "eight pages")
    -- no separate QuestReady settings window any more
    check(rawget(_G, "QuestReadyFrame") == nil, "no old quest settings window")
    -- one row for low-level quests (the old window had it twice: 'Hide low-level' and 'Low-level too')
    local n = 0
    for _, p in ipairs(O.PAGES) do for _, sct in ipairs(p.sections) do for _, d in ipairs(sct.defs) do if d.id == "hideTrivial" then n = n + 1 end end end end
    check(n == 1, "low-level quests: one switch, not two (" .. n .. ")")
    O.Open("map")
    local row = O.Find("showAvailable")
    if check(row ~= nil, "marker types are on the Map page") then
        local before = ns.db.showAvailable and true or false
        row.control:SetChecked(not before)   -- (the game flips the box before its click script runs)
        row:Click()
        check((ns.db.showAvailable and true or false) == not before and row.control:GetChecked() == not before, "a click on the row flips the setting and the box shows it")
        row.control:SetChecked(before); row:Click()
        check(tostring(row.icon and row.icon._text):find("|[TA]") ~= nil, "the marker type's row has its icon")
    end
    local low = O.Find("hideTrivial")
    ns.db.hideTrivial = true; ns.SettingChanged("hideTrivial")
    check(low.control:GetChecked() == false, "'Low-level too' is unticked while low-level quests are hidden")
    -- a change in the map's Show menu shows in the open window at once
    ns.db.showDrop = not ns.db.showDrop; ns.SettingChanged("showDrop")
    check((O.Find("showDrop").control:GetChecked() and true or false) == (ns.db.showDrop and true or false), "a change made elsewhere shows in the window")
    ns.db.showDrop = true; ns.SettingChanged("showDrop")
    local size = O.Find("iconSize")
    size.control:SetValue(24)
    check(ns.db.iconSize == 24, "a slider sets the value")
    -- the quest list's options are greyed out while the list is off
    O.Open("tracker")
    local was = ns.db.trackerMode
    ns.db.trackerMode = false; O.Refresh()
    check(O.Find("trackerColors").label._color[1] < 0.6, "sub-options greyed out while the quest list is off")
    ns.db.trackerMode = true; O.Refresh()
    check(O.Find("trackerColors").label._color[1] == 1, "and normal while it is on")
    ns.db.trackerMode = was
    -- ways in: /emberwake, the addon list's button (passes the addon's name), the map button's right-click
    O.Frame():Hide()
    SlashCmdList.QUESTREADY("")
    check(O.Frame():IsShown() and O.Current() == "tracker", "/emberwake opens the page it was last on")
    SlashCmdList.QUESTREADY("")
    check(not O.Frame():IsShown(), "and closes it again")
    Emberwake_OpenSettings("Emberwake")
    check(O.Frame():IsShown(), "the addon list's button opens it")
    O.Frame():Hide()
    QuestReadyMapButton:Click("RightButton")
    check(O.Frame():IsShown() and O.Current() == "map", "the map button's right-click opens the Map page")
    O.Frame():Hide()
    noErrors("settings window")
end

section("(1.5.46/47) a paladin sees the Torn Letter's droppers: map marker and the mob's tooltip")
do
    ITEMS[216956] = ITEMS[216956] or { [1] = "Torn Letter", [2] = { 4668, 4705, 217392 }, [12] = 12, [15] = { 79939 } }
    local pns = boot({ level = 38, class = "PALADIN" })
    local st = pns.starters["d216956"]
    check(st and #pns.ShownQuests(st, pns.ctx) == 1 and pns.ShownQuests(st, pns.ctx)[1].r.state == "drop",
        "a drop marker for The Broken Hammer")
    GameTooltip._lines = {}
    NPC_GUID = "Creature-0-0-0-0-4668-0000"
    local oldGetUnit = GameTooltip.GetUnit
    GameTooltip.GetUnit = function() return "Burning Blade Summoner", "mouseover" end
    if TOOLTIP_UNIT_HOOK then TOOLTIP_UNIT_HOOK(GameTooltip) end
    GameTooltip.GetUnit = oldGetUnit
    local t = table.concat(GameTooltip._lines, "\n")
    check(t:find("Torn Letter", 1, true) and t:find("The Broken Hammer", 1, true), "the mob's tooltip names the letter and its quest")
    NPC_GUID = nil
end

section("(1.5.61) item quests: one icon in the middle, dots on the other drop spots")
do
    local dns = boot({ level = 25, map = 10 })
    local icons, dots = dns.ClustersFor(10, 1.3, 1.9), dns.DotsFor(10)
    local function count(list, s)
        local n, first = 0, nil
        for _, cl in ipairs(list) do for _, st in ipairs(cl.starters) do if st == s then n = n + 1; first = first or cl end end end
        return n, first
    end
    local seen = 0
    for _, s in ipairs(dns.mapIndex[10]) do
        if s.kind == "drop" and s.state then
            seen = seen + 1
            local n, icon = count(icons, s)
            check(n == 1, s.name .. " has one icon: " .. n)
            local real, uncovered = false, 0
            for _, p in ipairs(s.spawns[10]) do
                if icon and math.abs(p[1] - icon.x) < 1.3 and math.abs(p[2] - icon.y) < 1.9 then real = true end
                local function apart(q) return math.sqrt((p[1] - q.x) ^ 2 + ((p[2] - q.y) / 1.5) ^ 2) end
                local ok = icon and apart(icon) < 6
                for _, i in ipairs(icons) do if i.state == "drop" and apart(i) < 3 then ok = true end end
                for _, d in ipairs(dots) do
                    if apart(d) < 6 then
                        for _, st in ipairs(d.starters) do if st == s then ok = true end end
                    end
                end
                if not ok then uncovered = uncovered + 1 end
            end
            check(real, s.name .. ": the icon is on a real drop spot")
            check(uncovered == 0, s.name .. ": every drop spot has a dot or the icon near, missing " .. uncovered)
            check(icon and icon.state ~= "available", s.name .. ": the icon isn't lost under a quest giver's")
        end
    end
    check(seen >= 4, "Duskwood has item quests: " .. seen)
    -- (1.5.64) few dots, spread evenly: none close to another
    local spots, closest = 0, 999
    for _, s in ipairs(dns.mapIndex[10]) do if s.kind == "drop" and s.state then spots = spots + #s.spawns[10] end end
    for i, a in ipairs(dots) do for j = 1, i - 1 do
        local b = dots[j]
        closest = math.min(closest, math.sqrt((a.x - b.x) ^ 2 + ((a.y - b.y) / 1.5) ^ 2))
    end end
    check(closest >= 6, "no two dots close together: " .. closest)
    check(#dots > 10 and #dots < 60 and spots > 500, ("a few dots for many spots: %d for %d"):format(#dots, spots))
    for _, d in ipairs(dots) do for _, st in ipairs(d.starters) do check(st.kind == "drop", "only item quests have dots") end end
    -- the middle, and beside a quest giver standing on it
    local line = { { 10, 50 }, { 50, 50 }, { 60, 50 }, { 90, 50 } }
    check(dns.CentralSpot(line)[1] == 50, "the spot closest to the middle")
    check(dns.CentralSpot(line, { { x = 50, y = 50 } })[1] == 60, "the next one when a quest giver stands there")
    check(dns.CentralSpot({ { 5, 5 } }, { { x = 5, y = 5 } })[1] == 5, "the only spot stays")
    -- drawn: small frames with a tooltip and clicks; a frame used again as an icon is whole again
    WorldMapFrame._mapID = 10; WorldMapFrame:Hide(); WorldMapFrame:Show(); ADVANCE(0.5)
    local dot, bag
    for _, f in ipairs(dns.WorldMarkers()) do
        if f.qrDot then dot = dot or f elseif f.cluster.state == "drop" then bag = bag or f end
    end
    if check(dot and bag, "dots and an icon are on the map") then
        check(dot:GetWidth() == 8 and dot.tex:GetTexture():find("dot.tga", 1, true) and bag:GetWidth() == 20 and not dot.badge:IsShown() and bag.badge:IsShown(), "small dots, the icon with its bag")
        GameTooltip._lines = {}
        dns.ShowTooltip(dot)
        local t = table.concat(GameTooltip._lines, "\n")
        check(t:find("Starts from an item", 1, true) and t:find("drops here", 1, true), "a dot's tooltip names the quest and its item: " .. t)
        LAST_WP = nil
        dns.PinClicked(dot)
        check(LAST_WP and math.abs(LAST_WP.x * 100 - dot.x) < 0.01, "a click on a dot sets the waypoint there")
    end
    -- (1.5.62) a dot never ends up on an icon: maps drawn again and again, frames used again
    local function whole(where)
        local n = 0
        for _, f in ipairs(dns.WorldMarkers()) do
            local l, t, _, b, r = f.tex:GetTexCoord()
            if not f.qrDot and not (l == 0 and t == 0 and b == 1 and r == 1) then n = n + 1 end
            if (f.qrDot or false) ~= (f.cluster.dot or false) then n = n + 1 end
        end
        check(n == 0, where .. ": every icon is whole, every dot a dot; wrong: " .. n)
    end
    for _, m in ipairs({ 10, 12, 10, 40, 10, 12 }) do
        WorldMapFrame._mapID = m; WorldMapFrame:Hide(); WorldMapFrame:Show(); ADVANCE(0.5)
        dns.RedrawAll()
        whole("map " .. m)
    end
    -- the selected dot's glow, then the glow on an icon
    local first, icon2
    WorldMapFrame._mapID = 10; WorldMapFrame:Hide(); WorldMapFrame:Show(); ADVANCE(0.5)
    for _, f in ipairs(dns.WorldMarkers()) do if f.qrDot then first = first or f else icon2 = icon2 or f end end
    icon2.badge:SetTexCoord(0.3, 0.7, 0.3, 0.7)      -- (another addon's cropped icon was highlighted before)
    dns.CopyArt(icon2.badge, icon2.tex)
    check((icon2.badge:GetTexCoord()) == 0, "a highlight used for a cropped icon shows a whole icon next")
    dns.RedrawAll()
    noErrors("dots")
end

section("(1.5.51) OpenMap's dungeon maps get the boss places OpenMap has none for")
do
    -- OpenMap's settings: Hamhock placed by the player, and an own place in a dungeon Emberwake doesn't know
    local own, other = { 1, 0.1, 0.2 }, { 1, 0.3, 0.4 }
    OpenMapDB = { worldmap = { dungeonBosses = true, bossPlaced = { [34] = { Hamhock = own }, [999] = { Someone = other } } } }
    local bns = boot({ level = 45 })
    check(OpenMapDB.worldmap.bossPlaced[3039] == nil, "nothing is added without OpenMap")
    LOADED.OpenMap = true
    local n = bns.AddDungeonBosses()
    local placed = OpenMapDB.worldmap.bossPlaced
    check(n > 80, "boss places added: " .. n)
    check(placed[3039] and placed[3039]["Overseer Mugg"] and placed[189]["Herod"][1] == 3, "Krol'dok Stronghold and Scarlet Monastery have bosses")
    check(placed[34].Hamhock == own and placed[34]["Bazil Thredd"], "a place set by the player stays, the others are added")
    check(bns.AddDungeonBosses() == 0, "a second time adds nothing")
    for inst, list in pairs(bns.DUNGEON_BOSSES) do
        for name, p in pairs(list) do
            check(p[1] >= 1 and p[1] % 1 == 0 and p[2] > 0 and p[2] < 1 and p[3] > 0 and p[3] < 1, "on the picture: " .. inst .. " " .. name)
        end
    end
    local moved = { 1, 0.5, 0.5 }
    placed[3039]["Nar'gurk"] = moved       -- moved with /openmap bosses while playing
    FIRE("PLAYER_LOGOUT")
    check(placed[34].Hamhock == own and placed[34]["Bazil Thredd"] == nil, "logging out takes only Emberwake's places out")
    check(placed[3039]["Nar'gurk"] == moved and placed[3039]["Overseer Mugg"] == nil, "a boss moved by the player stays")
    check(placed[189] == nil and placed[999].Someone == other, "no empty dungeons are left, and other places are untouched")
    OpenMapDB = { worldmap = false }
    check(bns.AddDungeonBosses() == 0, "settings in another shape are left alone")
    OpenMapDB = nil
    check(bns.AddDungeonBosses() == 0, "no settings at all is fine too")
    LOADED.OpenMap = nil
    noErrors("dungeon bosses")

    -- the login itself, and whose place the tooltip says it is
    OpenMapDB = { worldmap = { bossPlaced = {} } }
    LOADED.OpenMap = true
    FIRE("PLAYER_LOGIN"); ADVANCE(3)
    placed = OpenMapDB.worldmap.bossPlaced
    check(placed[3039] ~= nil, "added at login")
    local line = { SetText = function(self, t) self.text = t end }
    local oldLine, oldOwner = GameTooltipTextLeft2, GameTooltip.GetOwner
    GameTooltipTextLeft2 = line
    GameTooltip.GetOwner = function() return { name = "Overseer Mugg", mine = true } end
    GameTooltip:Show()
    check(line.text == "Place added by Emberwake", "the tooltip says the place is Emberwake's")
    line.text = nil
    GameTooltip.GetOwner = function() return { name = "Someone", mine = true } end
    GameTooltip:Show()
    check(line.text == nil, "and leaves the player's own places alone")
    GameTooltipTextLeft2, GameTooltip.GetOwner = oldLine, oldOwner
    OpenMapDB, LOADED.OpenMap = nil, nil
    noErrors("dungeon bosses at login")
end

section("(1.5.57) with OpenMap's dungeon map off, the dungeon map comes back instead of the world")
do
    local oldInside, oldMapUtil, oldOpen, oldGet = IsInInstance, MapUtil, C_Map.OpenWorldMap, WorldMapFrame and WorldMapFrame.GetMapID
    boot({ level = 45 })
    LOADED.OpenMap, LOADED.Leatrix_Maps = true, true
    OpenMapDB = { worldmap = { dungeonMaps = true, dungeonInside = false, bossPlaced = {} } }
    LeaMapsDB = { ShowDungeonMaps = "On" }
    local opened, current, inside, kind = {}, 947, true, "party"
    IsInInstance = function() return inside, kind end
    MapUtil = { GetDisplayableMapForPlayer = function() return 1414 end }
    C_Map.OpenWorldMap = function(id) opened[#opened + 1] = id; current = id end
    WorldMapFrame.GetMapID = function() return current end
    FIRE("PLAYER_LOGIN"); ADVANCE(3)
    local function open(id)
        WorldMapFrame:Hide(); ADVANCE(1)
        opened, current = {}, id
        WorldMapFrame:Show(); ADVANCE(0.2)
    end
    open(947)
    check(#opened == 1 and opened[1] == 1414, "the map of where you are is put up")
    current = 1436; ADVANCE(0.5)
    check(#opened == 2, "again when OpenMap's own view moved it as it opened")
    current = 1436; ADVANCE(5)
    check(#opened == 2, "browsing to another map later is left alone")
    open(1414); ADVANCE(2)
    check(#opened == 0, "nothing is changed when it is already there")
    PLAYER.combat = true; open(947); ADVANCE(1)
    check(#opened == 0, "never in combat")
    PLAYER.combat = false; FIRE("PLAYER_REGEN_ENABLED")
    check(#opened == 1, "but once the fight is over")
    LeaMapsDB.ShowDungeonMaps = "Off"; open(947); ADVANCE(1)
    check(#opened == 0, "not with Leatrix Maps' dungeon maps off")
    LeaMapsDB.ShowDungeonMaps = "On"; inside, kind = false, "none"; open(947); ADVANCE(1)
    check(#opened == 0, "not outside dungeons")
    inside, kind = true, "pvp"; open(947); ADVANCE(1)
    check(#opened == 0, "not in battlegrounds")
    kind = "party"
    local oldQuest = QuestMapFrame
    QuestMapFrame = { DetailsFrame = { questMapID = 947, IsShown = function() return true end } }
    open(947); ADVANCE(1)
    check(#opened == 0, "a map opened for a quest stays")
    QuestMapFrame = oldQuest
    -- OpenMap's view up, then its button "The game's map"
    OpenMapDB.worldmap.dungeonInside = true
    OpenMapDungeonView = CreateFrame("Frame", "OpenMapDungeonView")
    OpenMapDungeonView:Show()
    open(947); ADVANCE(1)
    check(#opened == 0, "OpenMap's own dungeon map is left alone")
    OpenMapDB.worldmap.dungeonInside = false
    OpenMapDungeonView:Hide(); ADVANCE(0.1)
    check(#opened == 1 and opened[1] == 1414, "its button \"The game's map\" brings the dungeon map")
    current = 947; OpenMapDungeonView:Show(); OpenMapDungeonView:Hide(); ADVANCE(1)
    check(#opened == 1, "back from another dungeon's map goes to the world map")
    WorldMapFrame:Hide()
    IsInInstance, MapUtil, C_Map.OpenWorldMap, WorldMapFrame.GetMapID = oldInside, oldMapUtil, oldOpen, oldGet
    OpenMapDB, LeaMapsDB, OpenMapDungeonView, LOADED.OpenMap, LOADED.Leatrix_Maps = nil, nil, nil, nil, nil
    noErrors("dungeon map")
end

section("(1.5.52) your regions, pins and hidden quests are found again, whatever the realm name says")
do
    local oldRealm, oldGUID, oldRace = GetRealmName, UnitGUID, UnitRace
    local realm, guid = "", "Player-6-0001"
    GetRealmName = function() return realm end
    UnitGUID = function(u) if u == "player" then return guid end return oldGUID(u) end
    -- as saved by 1.5.51: an old set with the test realm's name and the one in use without a realm
    local function start(level, class) return boot({ level = level or 45, class = class or "MAGE" }, true) end
    QuestReadyDB = { chars = { ["Tester-"] = { tracker = { pins = { [82] = 1 } }, hidden = { [5] = true } }, ["Tester-Realm 6"] = { offered = { [1] = true } } } }
    local live, old = QuestReadyDB.chars["Tester-"], QuestReadyDB.chars["Tester-Realm 6"]
    check(start().char == live, "no realm name: the set without one, as before")
    realm = "Thanedd"
    check(start().char == live, "the realm name shows up: still the same set")
    check(live.hidden[5] and live.who.guid == guid, "with everything in it")
    check(QuestReadyDB.chars["Tester-Thanedd"] == nil and QuestReadyDB.chars["Tester-Realm 6"] == old, "no new set made, the old one left alone")
    realm = ""
    check(start(46).char == live, "and gone again: still the same set")
    guid = nil
    check(start(46).char == live, "also when the game doesn't give the character's id")
    -- a set that was filed under a realm name, now without one
    QuestReadyDB = { chars = { ["Tester-Thanedd"] = { hidden = { [7] = true } }, ["Testerina-"] = {} } }
    guid = "Player-6-0001"
    check(start().char.hidden[7], "saved with a realm name, now without: found")
    -- really somebody else
    realm, guid = "Other", "Player-7-0002"
    local ns2 = start()
    check(not ns2.char.hidden[7] and ns2.charKey == "Tester-Other", "the same name on another realm: a set of its own")
    realm, guid = "", "Player-7-0003"
    QuestReadyDB = { chars = { ["Tester-"] = { hidden = { [7] = true }, who = { guid = "Player-6-0001", class = "MAGE", race = "Human", level = 45 } } } }
    local ns3 = start(12, "WARRIOR")
    check(not ns3.char.hidden[7] and QuestReadyDB.chars["Tester-"].hidden[7], "a new character with the same name but another class: its own set, the first one untouched")
    GetRealmName, UnitGUID, UnitRace = oldRealm, oldGUID, oldRace
    noErrors("character sets")
end

local names = {}
for k in pairs(UNKNOWN_METHODS or {}) do names[#names + 1] = k end
table.sort(names)
print("WIDGET METHODS CALLED: " .. table.concat(names, " "))
print("FAILS", FAILS)
