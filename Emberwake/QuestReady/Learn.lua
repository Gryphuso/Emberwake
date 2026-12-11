-- QuestReady: learning from the quest givers themselves, and the hidden-quest lists
--   * A quest giver that doesn't offer a quest QuestReady marked as available: the marker is
--     hidden ("not offered") until you level up or finish a related quest.
--   * A quest giver that offers a quest QuestReady didn't show: it is shown from then on.
--   * A hand-in's window says how many items it wants: remembered for the tooltip and the "?".
--   * Quests you hide yourself (Shift-click a marker).
-- Everything here can be restored from the map button > Hidden quests.

local ADDON, ns = ...

---------------------------------------------------------------------------
-- Hidden quests
---------------------------------------------------------------------------
function ns.HideQuest(qid)
    ns.char.hidden[qid] = true
end

function ns.UnhideQuest(qid)
    ns.char.hidden[qid] = nil
    ns.char.notOffered[qid] = nil
end

-- kind: "user", "npc" or nil for both
function ns.UnhideAll(kind)
    if kind ~= "npc" then for k in pairs(ns.char.hidden) do ns.char.hidden[k] = nil end end
    if kind ~= "user" then for k in pairs(ns.char.notOffered) do ns.char.notOffered[k] = nil end end
end

local function describe(qid, kind)
    local s, m = nil, nil
    if ns.ready then s, m = ns.QuestLocation(qid) end
    return {
        id = qid, kind = kind,
        name = ns.ready and ns.QuestName(qid) or ("Quest " .. qid),
        level = ns.ready and (ns.Q(qid, "questLevel") or 0) or 0,
        npc = s and s.name or "?",
        zone = m and ns.MapName(m) or "?",
    }
end

function ns.HiddenList()
    local out = {}
    for qid in pairs(ns.char.hidden) do out[#out + 1] = describe(qid, "user") end
    for qid in pairs(ns.char.notOffered) do
        if not ns.char.hidden[qid] then out[#out + 1] = describe(qid, "npc") end
    end
    table.sort(out, function(a, b)
        if a.kind ~= b.kind then return a.kind == "user" end
        if a.zone ~= b.zone then return a.zone < b.zone end
        if a.level ~= b.level then return a.level < b.level end
        return a.id < b.id
    end)
    return out
end

function ns.HiddenCount()
    local n = 0
    for _ in pairs(ns.char.hidden) do n = n + 1 end
    for qid in pairs(ns.char.notOffered) do if not ns.char.hidden[qid] then n = n + 1 end end
    return n
end

-- "Not offered" notes expire: on a new level everything is looked at again ...
function ns.OnLevelUp()
    for qid in pairs(ns.char.notOffered) do ns.char.notOffered[qid] = nil end
end

-- ... and finishing a quest re-opens the ones from the same quest giver or the same zone/category.
function ns.OnQuestTurnedIn(doneId)
    if not (ns.ready and doneId) then return end
    local sort = ns.Q(doneId, "zoneOrSort")
    local givers = {}
    for _, s in ipairs(ns.questStarters[doneId] or {}) do givers[s.key] = true end
    for qid, note in pairs(ns.char.notOffered) do
        local same = type(note) == "table" and ((sort and note.sort == sort) or (note.key and givers[note.key]))
        if same or type(note) ~= "table" then ns.char.notOffered[qid] = nil end
    end
end

---------------------------------------------------------------------------
-- Reading a quest giver's window
---------------------------------------------------------------------------
local listSeen = {}      -- guid -> time its quest list was last read
local endedAt            -- time the last quest/gossip window closed

local function dialogNpc(unit)
    local guid = UnitGUID(unit)
    if not guid or (issecretvalue and issecretvalue(guid)) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    id = tonumber(id)
    if id and (kind == "Creature" or kind == "Vehicle") then return guid, "m" .. id end
    if id and kind == "GameObject" then return guid, "o" .. id end
    return guid
end

local function onQuest(qid)
    if C_QuestLog and C_QuestLog.IsOnQuest then return ns.safe(C_QuestLog.IsOnQuest, qid) end
    return false
end

local function playerSpot()
    local m = C_Map.GetBestMapForUnit("player")
    local pos = m and C_Map.GetPlayerMapPosition(m, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    if not x or (x == 0 and y == 0) then return nil end
    return m, x * 100, y * 100
end

-- offered / others: sets of quest IDs the quest giver lists as available / as already yours.
-- complete: the list is the quest giver's whole list (then missing quests are "not offered").
local function reconcile(key, offered, others, complete)
    local c, ch = ns.ctx, ns.char
    if not (ns.ready and c and ch and ns.db.learn) then return end
    local changed = false
    local notes = {}

    -- a quest giver standing where the database doesn't put it: mark this spot too
    if key and next(offered) and ns.starters[key] then
        local m, x, y = playerSpot()
        if m and ns.AddLearnedSpot(key, m, x, y, true) then
            changed = true
            notes[#notes + 1] = ("|cffffffff%s|r also stands here: marked."):format(ns.starters[key].name or "?")
        end
    end

    for qid in pairs(offered) do
        if ch.notOffered[qid] then ch.notOffered[qid] = nil; changed = true end
        local shown = c.cache[qid]
        local acceptable = shown and (shown.state == "available" or shown.state == "handin")
        if not acceptable and not c.complete[qid] and not c.active[qid] and not onQuest(qid) and not ns.dropOnly[qid] then
            -- Did the database think it can't be taken, or was it only filtered from view?
            local pr = ns.Evaluate(c, qid, true)
            local dbWrong = pr == nil or pr.state == "locked" or c.eventOnly[qid]
            if dbWrong and not ch.offered[qid] then
                ch.offered[qid] = true
                changed = true
                notes[#notes + 1] = ("learned that |cffffd100%s|r is on offer here."):format(ns.QuestName(qid))
            end
            if dbWrong and not ns.questStarters[qid] then
                local m, x, y = playerSpot()
                if m then
                    local rec = { key = key, m = m, x = x, y = y, name = UnitName("npc") or UnitName("questnpc") or "?" }
                    ns.db.learnedStarts[qid] = rec
                    ns.AddLearnedStart(qid, rec)
                    changed = true
                end
            end
        end
    end

    local s = complete and key and ns.starters[key]
    if s then
        for _, qid in ipairs(s.quests) do
            local r = c.cache[qid]
            if r and r.state == "available" and not r.hidden and not r.learned
                and not offered[qid] and not others[qid] and not onQuest(qid)
                and not ns.IsTrivial(c, r.qLevel or 0) then
                ch.notOffered[qid] = { level = c.level, sort = ns.Q(qid, "zoneOrSort"), key = key }
                ch.offered[qid] = nil
                changed = true
                notes[#notes + 1] = ("|cffffffff%s|r doesn't offer |cffffd100%s|r right now: marker hidden.")
                    :format(s.name, ns.QuestName(qid))
            end
        end
    end

    if changed then
        for i = 1, math.min(#notes, 3) do ns.Print(notes[i]) end
        ns.ScheduleRefresh(0.2)
    end
end

local function gossipLists()
    local avail, active
    if ns.QCompat and ns.QCompat.GetAvailableQuests then
        avail, active = ns.safe(ns.QCompat.GetAvailableQuests), ns.safe(ns.QCompat.GetActiveQuests)
    elseif C_GossipInfo and C_GossipInfo.GetAvailableQuests then
        avail, active = C_GossipInfo.GetAvailableQuests(), C_GossipInfo.GetActiveQuests()
    end
    return avail, active
end

local function onGossip()
    local guid, key = dialogNpc("npc")
    local avail, active = gossipLists()
    if type(avail) ~= "table" then return end
    local offered, others, complete = {}, {}, true
    for _, q in pairs(avail) do
        if type(q) == "table" and q.questID and q.questID > 0 then offered[q.questID] = true else complete = false end
    end
    for _, q in pairs(type(active) == "table" and active or {}) do
        if type(q) == "table" and q.questID and q.questID > 0 then others[q.questID] = true else complete = false end
    end
    if guid then listSeen[guid] = GetTime() end
    reconcile(key, offered, others, complete and key ~= nil)
end

local function onGreeting()
    local guid, key = dialogNpc("npc")
    local offered, others, complete = {}, {}, true
    for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
        local qid = GetAvailableQuestInfo and select(5, GetAvailableQuestInfo(i))
        if type(qid) == "number" and qid > 0 then offered[qid] = true else complete = false end
    end
    for i = 1, (GetNumActiveQuests and GetNumActiveQuests() or 0) do
        local qid = GetActiveQuestID and GetActiveQuestID(i)
        if type(qid) == "number" and qid > 0 then others[qid] = true else complete = false end
    end
    if guid then listSeen[guid] = GetTime() end
    reconcile(key, offered, others, complete and key ~= nil)
end

-- A quest window that opens without a list first means the quest giver has only this quest.
local function onDetail()
    local qid = GetQuestID and GetQuestID()
    if not qid or qid == 0 then return end
    local guid, key = dialogNpc("questnpc")
    if not guid then guid, key = dialogNpc("npc") end
    local seen = guid and listSeen[guid]
    local fromList = seen and (not endedAt or endedAt < seen or GetTime() - endedAt < 0.5)
    reconcile(key, { [qid] = true }, {}, key ~= nil and not fromList)
end

-- The hand-in window lists what it wants and how many.
local function onProgress()
    local qid = GetQuestID and GetQuestID()
    if not (ns.ready and qid and qid > 0 and GetNumQuestItems and GetQuestItemInfo) then return end
    if not ns.HandinInfo(qid) then return end
    local changed = false
    for i = 1, GetNumQuestItems() do
        local _, _, count, _, _, itemId = GetQuestItemInfo("required", i)
        if not itemId and GetQuestItemLink then
            local link = GetQuestItemLink("required", i)
            itemId = link and tonumber(link:match("item:(%d+)"))
        end
        if itemId and type(count) == "number" and count > 0 then
            local t = ns.db.amounts[qid]
            if not t then t = {}; ns.db.amounts[qid] = t end
            if t[itemId] ~= count then t[itemId] = count; changed = true end
        end
    end
    if changed then ns.ScheduleRefresh(0.2) end
end

---------------------------------------------------------------------------
-- Abandoned (or failed and abandoned) quests
---------------------------------------------------------------------------
-- A quest you took and then dropped can be taken again from its quest giver, whatever the
-- database thinks (it may believe the quest closed because a later one is done). Such a quest
-- is marked as offered, so its marker comes back.
local turnedIn = {}
function ns.OnQuestAbandoned(qid)
    if not (ns.char and type(qid) == "number" and qid > 0) then return end
    if turnedIn[qid] then return end
    local done = C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(qid)
    if done == true then return end
    if not ns.char.offered[qid] then
        ns.char.offered[qid] = true
        ns.char.notOffered[qid] = nil
        if ns.ready then ns.ScheduleRefresh(0.5) end
    end
end

-- The same for quests dropped before this was in place: Questie keeps a journal
function ns.LearnAbandoned()
    local journey = Questie and Questie.db and Questie.db.char and Questie.db.char.journey
    if type(journey) ~= "table" then return 0 end
    local last = {}
    for _, e in ipairs(journey) do
        if type(e) == "table" and e.Event == "Quest" and type(e.Quest) == "number" then last[e.Quest] = e.SubType end
    end
    local complete = Questie.db.char.complete or {}
    local n = 0
    for qid, sub in pairs(last) do
        if sub == "Abandon" and not complete[qid] then
            local active = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(qid)
            if not active and not ns.char.offered[qid] then ns.char.offered[qid] = true; n = n + 1 end
        end
    end
    if n > 0 and ns.ready then ns.ScheduleRefresh(0.5) end
    return n
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "GOSSIP_CLOSED", "QUEST_FINISHED",
                     "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_LOGIN" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", ns.Protect("learn", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        ns.After(8, "learnAbandoned", function() if ns.char then ns.LearnAbandoned() end end)
    elseif event == "QUEST_TURNED_IN" then
        if type(arg1) == "number" then turnedIn[arg1] = true end
    elseif event == "QUEST_REMOVED" then
        -- removed without being turned in: abandoned. (Turning in fires QUEST_TURNED_IN first.)
        local qid = arg1
        if type(qid) == "number" then
            ns.After(0.5, "abandon" .. qid, function() ns.OnQuestAbandoned(qid) end)
        end
    elseif event == "GOSSIP_CLOSED" or event == "QUEST_FINISHED" then
        endedAt = GetTime()
    elseif not (ns.ready and ns.char) then
        return
    elseif event == "GOSSIP_SHOW" then
        onGossip()
    elseif event == "QUEST_GREETING" then
        onGreeting()
    elseif event == "QUEST_DETAIL" then
        onDetail()
    elseif event == "QUEST_PROGRESS" then
        onProgress()
    end
end))
