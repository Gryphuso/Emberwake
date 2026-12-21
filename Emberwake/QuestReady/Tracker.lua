-- QuestReady: its own quest list, by region
-- Optional (off by default). QuestReady draws the quest list on the right of the screen itself, in
-- the place of the game's tracker (which is hidden while this is on, the way Questie's tracker does
-- it on Forever):
--   * the quests of the region you are in (the regions of your quest log: zones, cities,
--     dungeons, class, profession, ...), lowest level first, each region under its gold name
--   * the region follows you: entering a zone switches to it
--   * the quest you have selected is always on top, under its own region's name
--   * a button in the list's bar lists the regions: tick more of them to have their quests
--     underneath, untick to take them away
--   * clearer text colours: title by difficulty, objectives by progress
-- The game's watch list holds the same quests (the tick boxes in the quest log, the map and other
-- addons go by it), but only WHICH quests: it is never re-sorted. Nothing is written into the game's
-- own frames or tables; its tracker is only hidden and shown again.
-- Also here: "Copy Wowhead link" in the game's own tracker menu (when this option is off).

local ADDON, ns = ...

local QL = C_QuestLog
local T = {}            -- state of this session
ns.Tracker = T

local function st() return ns.char and ns.char.tracker end

local function supported()
    return QL and QL.GetNumQuestLogEntries and QL.GetInfo and QL.GetNumQuestWatches
        and QL.GetQuestIDForQuestWatchIndex and QL.AddQuestWatch and QL.RemoveQuestWatch and true or false
end

local function on()
    return ns.db and ns.db.trackerMode and st() and supported()
end

---------------------------------------------------------------------------
-- The quest log, by region
---------------------------------------------------------------------------
local OTHER = "Other"

-- Returns regions = { [name] = { quest, ... } }, byId = { [questID] = quest }; quest = { id, level, title, region }
local function readLog()
    local regions, byId = {}, {}
    local header = OTHER
    local n = QL.GetNumQuestLogEntries() or 0
    local entries = {}
    for i = 1, n do
        local info = QL.GetInfo(i)
        if info then
            if info.isHeader then
                header = (info.title and info.title ~= "") and info.title or OTHER
            elseif info.questID and info.questID > 0 and not info.isHidden and not info.isTask and not info.isBounty then
                entries[#entries + 1] = { info = info, header = header }
                -- a heading that is a part of a region (Northshire Valley): the quest data says which
                if ns.LearnPart and ns.QuestZoneRegion and header ~= OTHER then
                    local ok, region = pcall(ns.QuestZoneRegion, info.questID)
                    if ok and region and region ~= header then ns.LearnPart(header, region) end
                end
            end
        end
    end
    for _, e in ipairs(entries) do
        local info = e.info
        local region = ns.RegionOf and ns.RegionOf(e.header) or e.header      -- Northshire -> Elwynn Forest
        local q = { id = info.questID, level = info.difficultyLevel or info.level or 0,
                    title = info.title or "", region = region }
        if q.level <= 0 then q.level = UnitLevel("player") or 0 end   -- scales with you
        byId[q.id] = q
        regions[region] = regions[region] or {}
        table.insert(regions[region], q)
        -- A quest the game files under a category (Cooking, Mage, ...) also belongs to the
        -- region it plays in: it is listed there as well, and stays selectable by category.
        local ok, place = pcall(ns.QuestRegion, q.id)
        if ok and type(place) == "string" and place ~= region then
            q.place = place
            regions[place] = regions[place] or {}
            table.insert(regions[place], q)
        end
    end
    return regions, byId
end

local function byLevel(a, b)
    if a.level ~= b.level then return a.level < b.level end
    if a.title ~= b.title then return a.title < b.title end
    return a.id < b.id
end

-- The region you are in (a building, a valley or a tower counts as the region it lies in).
-- The zone text is what the quest log uses, so that leads; it is folded into its region, also
-- when only the map knows that the text names a part of one.
local function currentZone()
    local z = GetRealZoneText and GetRealZoneText()
    if not z or z == "" then return nil end
    local folded = ns.RegionOf and ns.RegionOf(z) or z
    if folded ~= z then return folded end
    local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if m and ns.MapName and ns.MapName(m) == z then
        local region = ns.RegionNameOfMap(m)
        if type(region) == "string" and region ~= "" then return region end
    end
    return z
end

-- The regions in the tracker: the one you are in first, then the ones ticked in the menu in the
-- order you ticked them, so a new one comes at the bottom and pushes nothing down
local function shownRegions()
    local s = st()
    local out = {}
    local first = s.autoRegion
    if not first then
        -- the region you are in, ticked like any other: still on top
        local zone = currentZone()
        if zone and s.regions[zone] then first = zone end
    end
    if first then out[1] = first end
    local extra = {}
    for name in pairs(s.regions) do if name ~= first then extra[#extra + 1] = name end end
    local at = type(s.pickedAt) == "table" and s.pickedAt or {}
    table.sort(extra, function(a, b)
        local x, y = at[a] or 0, at[b] or 0
        if x ~= y then return x < y end          -- in the order you ticked them: a new one at the bottom
        return a < b
    end)
    for _, name in ipairs(extra) do out[#out + 1] = name end
    return out
end
T.ShownRegions = shownRegions

local function isShown(name)
    local s = st()
    return name ~= nil and (s.autoRegion == name or s.regions[name] == true)
end


-- How far down the list may go, measured from the bottom of the list's "Quests" bar to the bottom
-- of the screen (100% = the standard length, 120% = down to the bottom edge). Each quest's height
-- is measured when it is drawn and remembered, so the list is cut where it would pass that line.
T.heights = {}                 -- questId -> height on screen (in screen pixels), as last drawn
local GUESS, BETWEEN, NAME_ROOM = 48, 5, 30
function T.Fits(ids, assigned)
    local bar = T.bar
    local bottom, scale
    if type(bar) == "table" and bar.GetBottom and bar:IsVisible() then
        bottom, scale = bar:GetBottom(), bar.GetEffectiveScale and bar:GetEffectiveScale()
    end
    if type(bottom) ~= "number" or type(scale) ~= "number" or scale <= 0
        or (issecretvalue and (issecretvalue(bottom) or issecretvalue(scale))) then
        -- the bar isn't on screen (yet): use where it was last
        bottom, scale = T.barBottom, T.barScale
        if not bottom then return #ids end
    else
        T.barBottom, T.barScale = bottom, scale
    end
    -- 100% is the standard length: most of the way down to the bottom of the screen.
    -- Below 100 the list is that much of the standard; 120% reaches the bottom edge.
    local pct = tonumber(ns.db.trackerLength) or 100
    -- (2.82) the standard reaches a little further (was 0.8: about two quests more), 120% = the bottom edge
    local STD = T.STD or 0.87 -- (2.84: 0.97 was two quests too long for Sven; T.STD: the tests)
    local share = pct <= 100 and (pct * STD / 100) or math.min(1, STD + (1 - STD) * (pct - 100) / 20)
    local room = bottom * scale * share            -- screen pixels from the bar down to the line
    room = room - 30 * scale                       -- (2.80) for the "more above / below" notes
    local used, previous = 0, nil
    for i, id in ipairs(ids) do
        local need = (T.heights[id] or GUESS * scale) + BETWEEN * scale
        local name = assigned and assigned[id]
        if ns.db.trackerHeaders and name ~= previous then need = need + NAME_ROOM * scale end
        previous = name
        if i > 1 and used + need > room then return i - 1 end
        used = used + need
    end
    return #ids
end

-- Remembers how tall each drawn quest is; a change means the list has to be fitted again
function T.Measure(list)
    local changed = false
    for _, row in ipairs(list) do
        local h = row.GetHeight and row:GetHeight()
        local scale = row.GetEffectiveScale and row:GetEffectiveScale()
        if type(h) == "number" and h > 1 and type(scale) == "number" and scale > 0
            and not (issecretvalue and (issecretvalue(h) or issecretvalue(scale))) then
            local px = h * scale
            local was = T.heights[row.id]
            if not was or math.abs(was - px) > 1 then T.heights[row.id] = px; changed = true end
        end
    end
    return changed
end

-- The quests the tracker should show, in order: region after region, each lowest level first,
-- then the quest you have selected, if it is of another region
local function desired()
    local s = st()
    local regions, byId = readLog()
    -- forget notes about quests that left the log
    for id in pairs(s.untracked) do if not byId[id] then s.untracked[id] = nil end end
    -- (2.70) quests of other regions you ticked yourself: pinned, any number (2.63 kept one: s.picked)
    s.pins = type(s.pins) == "table" and s.pins or {}
    s.picked = nil
    for id in pairs(s.pins) do
        if not byId[id] or s.untracked[id] then s.pins[id] = nil end
    end
    -- (2.73) Active quests: the ones you lit up by clicking their round icon (any number), and the
    -- one the game points its arrow at (selected). They go on top, newest first, each with its
    -- region: that region's name and its other quests come along. Never left out for room. A quest of
    -- a region that isn't ticked stands under its own region's name for as long as it is active.
    s.focus = type(s.focus) == "table" and s.focus or {}
    s.focus = {}           -- (2.83) no more several active quests: only the selected one
    local arrow = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
    if type(arrow) ~= "number" or (issecretvalue and issecretvalue(arrow)) or not byId[arrow] then arrow = nil end
    local act, activeSet = {}, {}
    for id in pairs(s.focus) do act[#act + 1] = id end
    if arrow and not s.focus[arrow] then act[#act + 1] = arrow end
    table.sort(act, function(a, b)
        if a == arrow then return true elseif b == arrow then return false end   -- the arrow's quest first
        local x, y = tonumber(s.focus[a]) or 0, tonumber(s.focus[b]) or 0
        if x ~= y then return x > y end                                           -- then newest first
        return a < b
    end)
    for _, id in ipairs(act) do activeSet[id] = true end
    T.activeSet = activeSet
    local ids, seen, assigned = {}, {}, {}
    local order = {}
    for i, name in ipairs(shownRegions()) do order[i] = name end
    local inShown = {}
    for _, name in ipairs(order) do
        for _, q in ipairs(regions[name] or {}) do if not inShown[q.id] then inShown[q.id] = name end end
    end
    -- the regions of the active quests, in their order
    local top, topSet, activeIn = {}, {}, {}
    for _, id in ipairs(act) do
        local q = byId[id]
        local name = inShown[id] or q.place or q.region or OTHER
        if not topSet[name] then topSet[name] = true; top[#top + 1] = name; activeIn[name] = {} end
        table.insert(activeIn[name], id)
    end
    local function addRegion(name)
        for _, id in ipairs(activeIn[name] or {}) do
            if not seen[id] then ids[#ids + 1] = id; seen[id] = true; assigned[id] = name end
        end
        if not isShown(name) then return end      -- (an unticked region: only its active quests)
        local list = {}
        for _, q in ipairs(regions[name] or {}) do
            if not s.untracked[q.id] and not seen[q.id] then
                list[#list + 1] = q; seen[q.id] = true
                assigned[q.id] = name          -- the name it stands under in the list
            end
        end
        table.sort(list, byLevel)
        for _, q in ipairs(list) do ids[#ids + 1] = q.id end
    end
    for _, name in ipairs(top) do addRegion(name) end
    T.activeTop = topSet
    for _, name in ipairs(order) do if not topSet[name] then addRegion(name) end end
    -- pinned quests of regions that aren't ticked: after the ticked ones, each under its own region's
    -- name (in the order you pinned them, lowest level first within a region)
    local extra, groups = {}, {}
    for id, seq in pairs(s.pins) do
        if not seen[id] then
            local q = byId[id]
            local name = q.place or q.region or "?"
            if not groups[name] then groups[name] = { name = name, seq = seq, list = {} }; extra[#extra + 1] = groups[name] end
            local g = groups[name]
            if type(seq) == "number" and type(g.seq) == "number" and seq < g.seq then g.seq = seq end
            g.list[#g.list + 1] = q
        end
    end
    table.sort(extra, function(a, b)
        local x, y = tonumber(a.seq) or 0, tonumber(b.seq) or 0
        if x ~= y then return x < y end
        return a.name < b.name
    end)
    for _, g in ipairs(extra) do
        table.sort(g.list, byLevel)
        for _, q in ipairs(g.list) do
            ids[#ids + 1] = q.id; seen[q.id] = true; assigned[q.id] = g.name
        end
    end
    -- No longer than the setting allows: what doesn't fit drops off at the bottom, the selected
    -- quest excepted (the one under it goes instead)
    T.cut, T.above = 0, 0
    -- (2.80) scrolled with the mouse wheel: the first quests (not the active ones) step out at the
    -- top, so the ones further down come into view. Never further than the last one coming in.
    if T.Fits and T.Fits(ids, assigned) < #ids then
        local want = math.max(0, math.floor(tonumber(s.scroll) or 0))
        local held = function(id) return activeSet[id] or s.pins[id] end
        local took = 0
        while took < want do
            if T.Fits(ids, assigned) >= #ids then break end
            local first
            for i, id in ipairs(ids) do if not held(id) then first = i break end end
            if not first then break end
            table.remove(ids, first)
            took = took + 1
        end
        s.scroll, T.above = took, took
    else
        s.scroll = 0
    end
    if T.Fits then
        local guard = #ids
        while #ids > 1 and guard > 0 and T.Fits(ids, assigned) < #ids do
            guard = guard - 1
            local drop = #ids
            while drop >= 1 and (activeSet[ids[drop]] or s.pins[ids[drop]]) do drop = drop - 1 end
            if drop < 1 then break end
            table.remove(ids, drop)
            T.cut = T.cut + 1
        end
    end
    T.assigned = assigned
    return ids, regions, byId
end

local function watched()
    local out = {}
    for i = 1, QL.GetNumQuestWatches() or 0 do
        local id = QL.GetQuestIDForQuestWatchIndex(i)
        if id then out[#out + 1] = id end
    end
    return out
end

local function same(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

local function reversed(a)
    local out = {}
    for i = #a, 1, -1 do out[#out + 1] = a[i] end
    return out
end


---------------------------------------------------------------------------
-- The game's watch list: the same quests as the list
---------------------------------------------------------------------------
-- Only which quests are on it: the order is the list's own business, so the watch list is never
-- re-sorted (that fought the game and moved things about). Quests are added and taken away, never
-- the selected quest's watch (the game drops the selection then).
local MANUAL = Enum and Enum.QuestWatchType and Enum.QuestWatchType.Manual or nil
local QUIET = 0.4          -- seconds after our own changes in which watch events are ours
T.quietUntil = 0

-- true when the game says it tracks this quest by itself (Automatic), not because you ticked it
local function byHandOff(id)
    if not (QL.GetQuestWatchType and Enum and Enum.QuestWatchType) then return false end
    local ok, kind = pcall(QL.GetQuestWatchType, id)
    if not ok or kind == nil or (issecretvalue and issecretvalue(kind)) then return false end
    return kind == Enum.QuestWatchType.Automatic
end

-- the quest you have selected (super-tracked), or nil
local function superTracked()
    if not (C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID) then return nil end
    local ok, id = pcall(C_SuperTrack.GetSuperTrackedQuestID)
    if not ok or type(id) ~= "number" or id == 0 or (issecretvalue and issecretvalue(id)) then return nil end
    return id
end
T.SuperTracked = superTracked

local function setArrow(id)
    if not (C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID) then return end
    T.ownArrowAt = GetTime()
    pcall(C_SuperTrack.SetSuperTrackedQuestID, id or 0)
end

local function newestActive(except)
    local s = st()
    local best, seq
    for id, n in pairs(s and s.focus or {}) do
        if id ~= except and type(n) == "number" and (not seq or n > seq) then best, seq = id, n end
    end
    return best
end

T.ourAdds = {}             -- quest -> when we tracked it ourselves (its event may come late: not a pin of yours)

-- Makes the watch list hold exactly these quests (the selected one is never taken off)
local function setWatches(ids)
    local keep = superTracked()
    local want, have = {}, {}
    for _, id in ipairs(ids) do want[id] = true end
    local current = watched()
    for _, id in ipairs(current) do have[id] = true end
    local changes = 0
    local function quiet() T.quietUntil = GetTime() + QUIET end    -- (only around changes of our own)
    for _, id in ipairs(current) do
        if not want[id] and id ~= keep then
            quiet()
            if pcall(QL.RemoveQuestWatch, id) then changes = changes + 1 end
        end
    end
    local now = GetTime()
    for _, id in ipairs(ids) do
        if not have[id] then
            quiet()
            T.ourAdds[id] = now
            if pcall(QL.AddQuestWatch, id, MANUAL) then changes = changes + 1 end
        end
    end
    if changes > 0 then quiet() end
    return changes
end
T.SetWatches = setWatches

-- Switches a region or category on (as if you ticked it), at the bottom of the list
local function tickRegion(name)
    local s = st()
    if not s or not name or isShown(name) then return false end
    s.regions[name] = true
    s.pickedAt = type(s.pickedAt) == "table" and s.pickedAt or {}
    s.pickSeq = (s.pickSeq or 0) + 1
    s.pickedAt[name] = s.pickSeq
    if T.Trim then T.Trim() end
    if T.UpdateButton then T.UpdateButton() end
    return true
end

-- Something happened in a region that isn't listed: a quest of it was accepted (also one that
-- sends you there), or an objective of one of its quests moved. The region is switched on then,
-- so you see it. Quests you untracked yourself don't count.
local snapshot          -- questId -> its objectives as text, from the last look
local function progressOf(id)
    local parts = {}
    local list = QL.GetQuestObjectives and QL.GetQuestObjectives(id)
    if type(list) == "table" then
        for i, o in ipairs(list) do
            if type(o) == "table" then
                local n, done = o.numFulfilled, o.finished
                if issecretvalue and (issecretvalue(n) or issecretvalue(done)) then n, done = nil, nil end
                parts[i] = tostring(n or 0) .. (done and "!" or "")
            end
        end
    end
    local ready = QL.IsComplete and QL.IsComplete(id)
    if issecretvalue and issecretvalue(ready) then ready = nil end
    return table.concat(parts, ",") .. (ready and "#" or "")
end

local function noticeChanges()
    local s = st()
    local _, byId = readLog()
    local first = snapshot == nil
    snapshot = snapshot or {}
    local wake = {}
    for id, q in pairs(byId) do
        local now = progressOf(id)
        local before = snapshot[id]
        snapshot[id] = now
        if not first and not s.untracked[id] then
            local listed = isShown(q.region) or (q.place and isShown(q.place))
            local where = q.place or q.region          -- the region it plays in, else its category
            if listed then
                -- already in the list
            elseif before == nil then
                -- new in the log; only when it was really just accepted (not on a log refresh)
                if T.accepted and T.accepted[id] and GetTime() - T.accepted[id] < 10 then wake[where] = true end
            elseif before ~= now then
                wake[where] = true
            end
        end
    end
    for id in pairs(snapshot) do if not byId[id] then snapshot[id] = nil end end
    if not ns.db.trackerAutoTick then return end
    for region in pairs(wake) do tickRegion(region) end
end
T.NoticeChanges = noticeChanges

local function sync()
    if not on() then return end
    noticeChanges()
    if T.Frozen and T.Frozen() then
        -- in a fight with an item button showing: the list waits (only its texts are brought up to
        -- date), and so does the watch list, which holds the quests as drawn
        T.dirty = true
        if T.Render then T.Render() end
        return
    end
    -- (2.73) the arrow's quest is gone (handed in) and others are still active: the arrow goes to the newest
    if not superTracked() and st().focus and next(st().focus) then
        local _, byId0 = readLog()
        local best = newestActive()
        if best and byId0[best] then setArrow(best) end
    end
    local want, _, byId = desired()
    T.list, T.byId = want, byId
    setWatches(want)
    if T.Render then T.Render() end
end
T.Sync = sync

local syncAt
local function syncSoon(delay)
    local at = GetTime() + (delay or 0.2)
    if not syncAt or at < syncAt then syncAt = at end
end

---------------------------------------------------------------------------
-- Regions
---------------------------------------------------------------------------
-- Keeps the list short: with more ticked regions than the setting allows, the ones ticked longest
-- ago are switched off again. The region you are in doesn't count and always stays.
function T.Trim(quiet)
    local s = st()
    if not s then return end
    local max = tonumber(ns.db.trackerMaxRegions) or 4
    local extra = {}
    local here = currentZone()
    for name in pairs(s.regions) do if name ~= s.autoRegion and name ~= here then extra[#extra + 1] = name end end
    if #extra <= max then return end
    local at = type(s.pickedAt) == "table" and s.pickedAt or {}
    table.sort(extra, function(a, b)
        local x, y = at[a] or 0, at[b] or 0
        if x ~= y then return x < y end          -- oldest first
        return a < b
    end)
    local dropped = {}
    for i = 1, #extra - max do
        s.regions[extra[i]] = nil
        at[extra[i]] = nil
        dropped[#dropped + 1] = extra[i]
    end
    if not quiet and #dropped > 0 then
        ns.Print(("tracker: %s switched off to keep the list short (at most %d besides the region you are in; see /emberwake)."):format(table.concat(dropped, ", "), max))
    end
    return dropped
end

-- Ticks or unticks a region in the tracker
function T.ToggleRegion(name)
    local s = st()
    if not s or not name then return end
    if isShown(name) then
        s.regions[name] = nil
        if s.autoRegion == name then s.autoRegion = nil end   -- away until you enter a region again
    elseif name == currentZone() then
        s.autoRegion = name      -- the region you are in: back in its place on top
    else
        tickRegion(name)     -- at the bottom of the list
    end
    if T.UpdateButton then T.UpdateButton() end
    if on() then sync() end
end

-- Only the region you are in (the starting point)
function T.OnlyHere()
    local s = st()
    if not s then return end
    for name in pairs(s.regions) do s.regions[name] = nil end
    s.pickedAt, s.pickSeq = nil, nil
    s.pins, s.pinSeq = {}, nil          -- (2.70) your pinned quests too: only the region you're in
    s.autoRegion = currentZone() or s.autoRegion
    if T.UpdateButton then T.UpdateButton() end
    if on() then sync() end
end

-- Shows exactly this one region
function T.SetRegion(name)
    local s = st()
    if not s or not name then return end
    for k in pairs(s.regions) do s.regions[k] = nil end
    s.autoRegion = name
    if T.UpdateButton then T.UpdateButton() end
    if on() then sync() end
end

-- The list for the menu: regions with quests (with count), then visited ones without
function T.Regions()
    local s = st()
    local regions = {}
    if supported() then regions = readLog() end
    local withQuests, without = {}, {}
    for name, quests in pairs(regions) do withQuests[#withQuests + 1] = { name = name, count = #quests } end
    for name in pairs(s and s.visited or {}) do
        if not regions[name] then without[#without + 1] = { name = name, count = 0 } end
    end
    local function alpha(a, b) return a.name < b.name end
    table.sort(withQuests, alpha); table.sort(without, alpha)
    return withQuests, without
end

local function enteredZone()
    local s = st()
    local zone = currentZone()
    if not (s and zone) then return end
    s.visited[zone] = true
    if T.zone ~= zone then
        T.zone = zone
        s.autoRegion = zone          -- entering a region switches to it; ticked regions stay
        T.Trim()
        if T.UpdateButton then T.UpdateButton() end
        if on() then sync() end
    end
end

---------------------------------------------------------------------------
-- Switching the option on and off
---------------------------------------------------------------------------
function ns.TrackerApplyMode()
    local s = st()
    if not s then return end
    s.visited = type(s.visited) == "table" and s.visited or {}
    s.untracked = type(s.untracked) == "table" and s.untracked or {}
    s.pinned = nil       -- (up to 2.18: quests of unticked regions stayed listed once selected; also 2.67's)
    if not s.foldedParts and ns.RegionOf then
        -- up to 2.27 parts of regions (Northshire, Lakeshire Inn, ...) were listed as regions
        local function fold(set)
            local names = {}
            for name in pairs(set or {}) do names[#names + 1] = name end
            for _, name in ipairs(names) do
                local region = ns.RegionOf(name)
                if region ~= name then set[name] = nil; set[region] = true end
            end
        end
        fold(s.visited); fold(s.regions)
        if s.autoRegion then s.autoRegion = ns.RegionOf(s.autoRegion) end
        if type(s.pickedAt) == "table" then
            local names = {}
            for name in pairs(s.pickedAt) do names[#names + 1] = name end
            for _, name in ipairs(names) do
                local region = ns.RegionOf(name)
                if region ~= name then
                    s.pickedAt[region] = s.pickedAt[region] or s.pickedAt[name]
                    s.pickedAt[name] = nil
                end
            end
        end
        s.foldedParts = true
    end
    s.regions = type(s.regions) == "table" and s.regions or {}
    if s.region then s.autoRegion, s.region = s.region, nil end   -- from version 2.2
    if not supported() then
        if ns.db.trackerMode then
            ns.db.trackerMode = false
            ns.Print("this game client has no quest-watch list Emberwake can use: the tracker option stays off.")
        end
        if T.UpdateButton then T.UpdateButton() end
        return
    end
    if ns.db.trackerMode then
        if not s.active then
            s.saved = watched()        -- what you were tracking, to put back when the option goes off
            s.active = true
        end
        T.zone = nil
        enteredZone()
        if not s.autoRegion and not next(s.regions) then s.autoRegion = currentZone() or OTHER end
        if T.ApplyGame then T.ApplyGame() end
        sync()
    elseif s.active then
        s.active = false
        local _, _, byId = desired()
        local back = {}
        for _, id in ipairs(s.saved or {}) do if byId[id] then back[#back + 1] = id end end
        s.saved = nil
        setWatches(back)
        if T.ApplyGame then T.ApplyGame() end
    end
    if T.UpdateButton then T.UpdateButton() end
    if T.Render then T.Render() end
end

---------------------------------------------------------------------------
-- Text colours
---------------------------------------------------------------------------
-- Titles: how hard the quest is (red = far above you, orange = above you, yellow = fine for
-- you), and green once everything is done and it can be handed in. Objectives: how far you are, in light
-- tints (white = to do, light blue = started, light green = done). A title is always a full,
-- strong colour and an objective always a pale one, so the two never look alike.
local TITLE = {
    red     = { 1.00, 0.25, 0.25 },   -- far above you
    orange  = { 1.00, 0.55, 0.25 },   -- above you
    yellow  = { 1.00, 0.84, 0.10 },   -- your level or a few below
    green   = { 0.25, 0.82, 0.25 },   -- ready to hand in
    trivial = { 0.72, 0.79, 0.92 },   -- too low for experience: pale blue-grey, still readable
}
local DONE     = { 0.76, 1.00, 0.76 }   -- finished objective: pale green
local PROGRESS = { 0.62, 0.90, 1.00 }   -- started
local TODO     = { 0.97, 0.97, 0.97 }   -- nothing done yet

local function difficultyColor(questId)
    -- everything done, ready to hand in: green, whatever its level
    local ready = (QL.IsComplete and QL.IsComplete(questId)) or (QL.ReadyForTurnIn and QL.ReadyForTurnIn(questId))
    if ready and not (issecretvalue and issecretvalue(ready)) then
        return TITLE.green[1], TITLE.green[2], TITLE.green[3]
    end
    local level = QL.GetQuestDifficultyLevel and QL.GetQuestDifficultyLevel(questId)
    local mine = UnitLevel("player") or 1
    if not level or level <= 0 then level = mine end
    local diff = level - mine
    local c
    if diff >= 5 then c = TITLE.red
    elseif diff >= 3 then c = TITLE.orange
    elseif level >= mine - (ns.GreenRange and ns.GreenRange() or 8) then c = TITLE.yellow   -- your level and the levels below it
    else c = TITLE.trivial end
    return c[1], c[2], c[3]
end
-- "low level" in small grey behind the title of a quest that is too low to give experience and
-- has nothing else going for it (not a profession, class or repeatable quest, no reward that is
-- still a bag or an upgrade for you): the ones you can safely drop.
local function lowLevelOnly(questId)
    local level = QL.GetQuestDifficultyLevel and QL.GetQuestDifficultyLevel(questId)
    local mine = UnitLevel("player") or 1
    if type(level) ~= "number" or level <= 0 then return false end
    if level >= mine - (ns.GreenRange and ns.GreenRange() or 8) then return false end
    local ok, useful = pcall(function()
        return (ns.QuestType and ns.QuestType(questId))
            or (ns.WhyRelevantWhenGrey and ns.WhyRelevantWhenGrey(questId))
            or (ns.HandyReward and ns.HandyReward(questId))
            or (ns.LeadsOn and ns.LeadsOn(questId))       -- it unlocks quests still worth doing
    end)
    return ok and not useful
end
local INFO = "|cff9a9a9a"
local function infoFor(id)
    local texts = {}
    if type(id) ~= "number" then return texts end
    if ns.db.trackerChain and ns.ChainStage then
        local ok, step, total = pcall(ns.ChainStage, id)
        if ok and step then texts[#texts + 1] = ("(%d/%d)"):format(step, total) end
    end
    if ns.db.trackerLowLevel ~= false and lowLevelOnly(id) then texts[#texts + 1] = "low level" end
    return texts
end

local function stripOurs(text)
    return (text:gsub("  " .. INFO .. ".-|r$", ""))
end
T.StripInfo = stripOurs

local function titleFor(text, id)
    local base = stripOurs(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local texts = infoFor(id)
    if #texts == 0 then return base end
    return base .. "  " .. INFO .. table.concat(texts, "  ") .. "|r"
end
local measureFS
local function textWidth(fs, text)
    if not measureFS then
        measureFS = UIParent:CreateFontString(nil, "BACKGROUND")
        measureFS:Hide()
    end
    local ok = false
    if fs.GetFont then
        local font, size, flags = fs:GetFont()
        if type(font) == "string" and type(size) == "number" then ok = pcall(measureFS.SetFont, measureFS, font, size, flags or "") end
    end
    if not ok and fs.GetFontObject and measureFS.SetFontObject then
        local obj = fs:GetFontObject()
        if obj then ok = pcall(measureFS.SetFontObject, measureFS, obj) end
    end
    measureFS:SetText(text)
    local w = measureFS.GetUnboundedStringWidth and measureFS:GetUnboundedStringWidth()
    if type(w) ~= "number" then w = measureFS:GetStringWidth() end
    if type(w) ~= "number" or (issecretvalue and issecretvalue(w)) then return nil end
    return w
end

local function completao()
    -- Emberwake's own quest chain window (2.90) when it runs, else Completao's
    local api = _G.EmberwakeChainsAPI or _G.CompletaoAPI
    if type(api) == "table" and type(api.ShowQuest) == "function" and type(api.HasQuest) == "function" then return api end
end

-- where "(2/9)" sits inside the title: x from the title's left edge, and which line it is on
-- (titles wrap word by word, as the game does it). Nil when it can't be worked out.
local function chainSpot(fs, before, chain, after)
    local room = fs.GetWidth and fs:GetWidth()
    local lines = fs.GetNumLines and fs:GetNumLines()
    if type(lines) ~= "number" or (issecretvalue and issecretvalue(lines)) or lines < 1 then lines = 1 end
    if lines == 1 then
        local x = textWidth(fs, before)
        return x, 1
    end
    if type(room) ~= "number" or (issecretvalue and issecretvalue(room)) or room <= 0 then return nil end
    -- the whole title is wrapped, also what comes after the step ("low level"): it can be what
    -- pushes the title onto a second line while the step itself stays on the first
    local words, chainAt = {}, nil
    for w in before:gmatch("%S+") do words[#words + 1] = w end
    chainAt = #words + 1
    for w in chain:gmatch("%S+") do words[#words + 1] = w end
    for w in (after or ""):gmatch("%S+") do words[#words + 1] = w end
    local line, lineNo, x, chainLine = "", 1, nil, nil
    for i, w in ipairs(words) do
        local try = line == "" and w or (line .. " " .. w)
        local tw = textWidth(fs, try)
        if not tw then return nil end
        if tw > room + 0.5 and line ~= "" then
            lineNo = lineNo + 1
            line = w
        else
            line = try
        end
        if i == chainAt then
            chainLine = lineNo
            if line == w then x = 0 else x = textWidth(fs, line:sub(1, #line - #w)) end
        end
    end
    if lineNo ~= lines or not chainLine then return nil end   -- our count differs from the game's: don't guess
    return x, chainLine
end

-- why each quest's chain step has no click spot (or "shown"), for /qready report
local chainWhy = {}
T.chainWhy = chainWhy

-- the game's own colours, for when "clearer colours" is off
local PLAIN_TITLE, PLAIN_TITLE_HOVER = { 0.75, 0.61, 0 }, { 1, 0.82, 0 }
local PLAIN_LINE, PLAIN_LINE_DONE = { 0.8, 0.8, 0.8 }, { 0.6, 0.6, 0.6 }
local FAILED = { 1, 0.25, 0.25 }

local function active() return ns.db and ns.db.trackerMode and ns.db.trackerColors end

local panel                    -- the list (built on first use)
local headerPool, headersUsed = {}, 0
-- The ticked regions that can change places: all but the region you are in (always on top)
local function movable()
    local s = st()
    local list = shownRegions()
    local top = list[1]
    if top and (top == s.autoRegion or top == currentZone()) then table.remove(list, 1) end
    return list
end

-- Moves a region one place up (-1) or down (+1) in the tracker
function T.MoveRegion(name, dir)
    local s = st()
    if not s or not name then return false end
    local list = movable()
    local held = T.activeTop or {}          -- (held on top by an active quest: skipped over)
    local drawn = T.drawnRegions            -- (not in the list now: skipped over too, it stays where it is)
    local function skip(n) return held[n] or (type(drawn) == "table" and not drawn[n]) end
    local at
    for i, n in ipairs(list) do if n == name then at = i end end
    if not at or held[name] then return false end
    local to = at + dir
    while list[to] and skip(list[to]) do to = to + dir end
    if to < 1 or to > #list then return false end
    list[at], list[to] = list[to], list[at]
    -- the order is kept as "ticked 1st, 2nd, ...": renumber to the new order
    s.pickedAt = {}
    for i, n in ipairs(list) do s.pickedAt[n] = i end
    s.pickSeq = #list
    if T.UpdateButton then T.UpdateButton() end
    if on() then T.Sync() end
    return true
end

local function arrow(parent, up)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(15, 15)
    local art = up and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up"
    b:SetNormalTexture(art)
    b:SetHighlightTexture(art, "ADD")
    b:SetAlpha(0.75)
    b:SetScript("OnClick", ns.Protect("trackerMove", function(self)
        local region = self:GetParent().region
        if region then T.MoveRegion(region, up and -1 or 1) end
    end))
    b:SetScript("OnEnter", function(self)
        self:SetAlpha(1)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(up and "Move this region up" or "Move this region down", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) self:SetAlpha(0.75); GameTooltip:Hide() end)
    return b
end

-- (2.80) the mouse wheel over the list scrolls it when not everything fits (not in a fight with an
-- item button showing: then nothing in the list may move)
function T.Scroll(delta)
    local s = st()
    if not s or type(delta) ~= "number" or T.Frozen() then return false end
    if delta > 0 and (T.above or 0) == 0 then return false end
    if delta < 0 and (T.cut or 0) == 0 then return false end
    s.scroll = math.max(0, (tonumber(s.scroll) or 0) + (delta > 0 and -1 or 1))
    T.Sync()
    return true
end
local function wheel(f)
    if f.EnableMouseWheel then f:EnableMouseWheel(true) end
    f:SetScript("OnMouseWheel", ns.Protect("trackerScroll", function(_, d) T.Scroll(d) end))
end

local function header(i)
    local h = headerPool[i]
    if not h then
        h = CreateFrame("Frame", nil, panel)
        h:SetFrameStrata("LOW")
        wheel(h)
        h:SetHeight(18)
        local font = _G.ObjectiveTrackerHeaderFont and "ObjectiveTrackerHeaderFont" or "GameFontNormal"
        h.text = h:CreateFontString(nil, "OVERLAY", font)
        h.text:SetPoint("BOTTOMLEFT", 2, 4)
        h.text:SetJustifyH("LEFT")
        h.text:SetTextColor(1, 0.82, 0)
        h.line = h:CreateTexture(nil, "ARTWORK")
        h.line:SetHeight(1.5)
        h.line:SetPoint("BOTTOMLEFT", 0, 0)
        h.line:SetPoint("BOTTOMRIGHT", 0, 0)
        h.line:SetColorTexture(1, 0.82, 0, 0.75)
        if h.line.SetGradient and CreateColor then
            pcall(h.line.SetGradient, h.line, "HORIZONTAL", CreateColor(1, 0.82, 0, 0.85), CreateColor(1, 0.82, 0, 0.05))
        end
        -- a tiny cross at the right end: take this region out of the list
        h.close = CreateFrame("Button", nil, h)
        h.close:SetSize(13, 13)
        h.close:SetPoint("BOTTOMRIGHT", -2, 3)
        h.close:SetNormalTexture("Interface\\Buttons\\UI-StopButton")
        h.close:SetHighlightTexture("Interface\\Buttons\\UI-StopButton", "ADD")
        h.close:SetAlpha(0.75)
        h.close:SetScript("OnClick", ns.Protect("trackerRemove", function(self)
            local region = self:GetParent().region
            if region then T.RemoveRegion(region) end
        end))
        h.close:SetScript("OnEnter", function(self)
            self:SetAlpha(1)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine("Take this region out of the list", 1, 1, 1)
            local region = self:GetParent().region
            if region and not isShown(region) then
                GameTooltip:AddLine("Its quests here were tracked one by one (or selected): they stop being tracked.", 1, 0.82, 0, true)
            end
            GameTooltip:Show()
        end)
        h.close:SetScript("OnLeave", function(self) self:SetAlpha(0.75); GameTooltip:Hide() end)
        -- small arrows left of it: change this region's place in the list
        h.down = arrow(h, false)
        h.down:SetPoint("RIGHT", h.close, "LEFT", -3, -1)
        h.up = arrow(h, true)
        h.up:SetPoint("RIGHT", h.down, "LEFT", -1, 2)
        -- how many of its quests are listed, small and grey behind the name
        h.count = h:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        h.count:SetPoint("BOTTOMLEFT", h.text, "BOTTOMRIGHT", 5, 1)
        h.count:SetTextColor(0.62, 0.62, 0.62)
        headerPool[i] = h
    end
    return h
end

local button, fallbackMenu

local function menuEntries()
    local withQuests, without = T.Regions()
    return withQuests, without
end

local function openMenu(owner)
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle("Regions and categories in the tracker")
            local withQuests, without = menuEntries()
            local here = currentZone()
            local function label(e)
                local text = e.count > 0 and ("%s (%d)"):format(e.name, e.count) or ("|cff999999" .. e.name .. "|r")
                if e.name == here then text = text .. " |cff66ccff- you are here|r" end
                return text
            end
            -- (2.96) the regions you visited where you have no quests are many: they sit in a submenu
            -- (a ticked one stays in the main list, so it can be unticked there)
            local main, rest = {}, {}
            for _, e in ipairs(withQuests) do main[#main + 1] = e end
            for _, e in ipairs(without) do
                if isShown(e.name) then main[#main + 1] = e else rest[#rest + 1] = e end
            end
            withQuests = main
            for _, e in ipairs(withQuests) do
                root:CreateCheckbox(label(e), isShown, ns.Protect("trackerRegion", T.ToggleRegion), e.name)
            end
            if #withQuests > 22 and root.SetScrollMode then pcall(root.SetScrollMode, root, 22 * 20) end
            if #rest > 0 then
                root:CreateDivider()
                local sub = root:CreateButton(("Visited, no quests (%d)"):format(#rest))
                if type(sub) == "table" and sub.CreateCheckbox then
                    for _, e in ipairs(rest) do
                        sub:CreateCheckbox(label(e), isShown, ns.Protect("trackerRegion", T.ToggleRegion), e.name)
                    end
                    if #rest > 22 and sub.SetScrollMode then pcall(sub.SetScrollMode, sub, 22 * 20) end
                end
            end
            root:CreateDivider()
            root:CreateButton("Only the region I'm in", ns.Protect("trackerOnlyHere", T.OnlyHere))
        end)
        return
    end
    -- clients without the game's menu system: a plain list, click to tick or untick
    if not fallbackMenu then
        fallbackMenu = CreateFrame("Frame", "QuestReadyTrackerMenu", UIParent, "BackdropTemplate")
        fallbackMenu:SetFrameStrata("TOOLTIP")
        fallbackMenu:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        fallbackMenu:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
        fallbackMenu.rows = {}
        fallbackMenu:Hide()
    end
    if fallbackMenu:IsShown() and not fallbackMenu.refill then fallbackMenu:Hide() return end
    fallbackMenu.refill = nil
    local withQuests, without = menuEntries()
    local all = {}
    for _, e in ipairs(withQuests) do all[#all + 1] = e end
    for _, e in ipairs(without) do all[#all + 1] = e end
    for i, e in ipairs(all) do
        local row = fallbackMenu.rows[i]
        if not row then
            row = CreateFrame("Button", nil, fallbackMenu)
            row:SetSize(190, 16)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", 4, 0)
            row:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 16)
            row:SetScript("OnClick", ns.Protect("trackerRegion", function(self)
                T.ToggleRegion(self.region)
                fallbackMenu.refill = true
                openMenu(owner)
            end))
            fallbackMenu.rows[i] = row
        end
        row.region = e.name
        row.text:SetText((isShown(e.name) and "|cff40ff40+|r " or "   ") .. e.name .. (e.count > 0 and (" (" .. e.count .. ")") or ""))
        row:Show()
    end
    for i = #all + 1, #fallbackMenu.rows do fallbackMenu.rows[i]:Hide() end
    fallbackMenu:SetSize(202, 12 + #all * 16)
    fallbackMenu:ClearAllPoints()
    fallbackMenu:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -2)
    fallbackMenu:Show()
end

---------------------------------------------------------------------------
-- The game's own tracker: out of sight while the list is on
---------------------------------------------------------------------------
-- Only hidden and shown again (and made see-through), the way Questie's and Completao's options do
-- it on Forever: nothing is written into it or moved. A protected tracker can't be hidden in combat:
-- it is made see-through then and hidden after the fight. While Edit Mode is open it shows, so it
-- can be moved; the list stands where it stands.
local gameHooked = false
T.gameHidden = false

local function editMode()
    local e = _G.EditModeManagerFrame
    if type(e) ~= "table" or type(e.IsEditModeActive) ~= "function" then return false end
    local ok, yes = pcall(e.IsEditModeActive, e)
    return ok and yes == true
end
T.EditMode = editMode

local function combat() return InCombatLockdown and InCombatLockdown() and true or false end

local function wantGameHidden() return on() and not editMode() and true or false end

function T.ApplyGame()
    local f = _G.ObjectiveTrackerFrame
    if type(f) ~= "table" or type(f.Hide) ~= "function" then return end
    local okP, protected = pcall(f.IsProtected, f)
    protected = okP and protected and true or false
    if wantGameHidden() then
        if not gameHooked and f.HookScript then
            gameHooked = true
            -- straight away when the game shows it again, before it is drawn
            f:HookScript("OnShow", ns.Protect("trackerGameShown", function()
                if wantGameHidden() then T.ApplyGame() end
            end))
        end
        if not T.gameHidden then T.gameWasShown = f:IsShown() and true or false end
        T.gameHidden = true
        if f.SetAlpha then f:SetAlpha(0) end
        if combat() and protected then T.pendingGame = true return end
        T.pendingGame = nil
        if f:IsShown() then f:Hide() end
    elseif T.gameHidden then
        if combat() and protected then T.pendingGame = true return end
        T.pendingGame = nil
        T.gameHidden = false
        if f.SetAlpha then f:SetAlpha(1) end
        if T.gameWasShown ~= false and not f:IsShown() then f:Show() end
    end
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------
-- A "Quests" bar like the game's, with the region button and a button to fold the list; under it
-- region after region: the gold name (arrows and a cross on the right), then its quests. A quest:
-- the round icon (click: select it, the arrow on your screen points to it), the title (click: open
-- the quest; shift-click: stop tracking; right-click: a menu) and its objectives.
-- Quest items get a button of their own; those are the game's secure buttons, which can't be moved
-- in combat: while one is showing in a fight, the list only updates its texts and rearranges itself
-- right after the fight.
local LEFT_TEXT = 24           -- where titles and objectives start: right of the round icon
local ICON = 20                -- the round icon's size; a title's first line is centred on it
local ITEM_SIZE = 24
local rowPool = {}
local itemPool = {}
T.rows = {}                    -- the quests as drawn, top to bottom
T.items = {}                   -- questId -> its item button, as shown
local chainButtons = setmetatable({}, { __mode = "k" })   -- row -> its click spot over "(2/9)"
T.chainButtons = chainButtons

local function fontName(list, fallback)
    for _, n in ipairs(list) do if type(_G[n]) == "table" then return n end end
    return fallback
end

local function num(v, fallback)
    if type(v) ~= "number" or (issecretvalue and issecretvalue(v)) or v <= 1 then return fallback end
    return v
end

local function stringHeight(fs, fallback)
    local h = fs.GetStringHeight and fs:GetStringHeight()
    return num(h, fallback)
end

local function openQuest(id)
    if type(QuestMapFrame_OpenToQuestDetails) == "function" and pcall(QuestMapFrame_OpenToQuestDetails, id) then return true end
    local okI, index = pcall(function() return QL.GetLogIndexForQuestID and QL.GetLogIndexForQuestID(id) end)
    if okI and type(index) == "number" and index > 0 and type(QuestLog_OpenToQuest) == "function"
        and pcall(QuestLog_OpenToQuest, index) then return true end
    if type(ToggleQuestLog) == "function" then pcall(ToggleQuestLog) end
    return false
end
T.OpenQuest = openQuest

-- (2.73) Clicking a quest's round icon makes it active (lit up, on top with its region) or not
-- any more. Any number can be active; the game's arrow points to the one you clicked last (it can
-- point to one quest only). Taking the arrow's quest off moves the arrow to the newest other one.
function T.ToggleActive(id)
    -- (2.83) one selected quest at a time, as in the game: a click selects it (map, arrow, top of
    -- the list); a click on the selected one unselects it. (2.73-2.82 had several; Sven: one is fine)
    local s = st()
    if not s or type(id) ~= "number" then return false end
    s.focus = {}
    if superTracked() == id then setArrow(nil) else setArrow(id) end
    T.superAt = GetTime()
    syncSoon(0.05)
    return true
end
T.Select = T.ToggleActive

-- (2.82) every active quest off at once, the map's selection too
function T.UnselectAll()
    local s = st()
    if not s then return false end
    s.focus = {}
    if superTracked() then setArrow(nil) end
    T.superAt = GetTime()
    syncSoon(0)
    return true
end

-- Stops tracking a quest (shift-click, or the menu): out of the list and off the watch list
function T.StopTracking(id)
    local s = st()
    if not s or type(id) ~= "number" then return end
    local _, byId = readLog()
    local q = byId[id]
    if type(s.pins) == "table" then s.pins[id] = nil end
    if type(s.focus) == "table" then s.focus[id] = nil end
    if q and (isShown(q.region) or (q.place and isShown(q.place))) then s.untracked[id] = true end
    if superTracked() == id then setArrow(newestActive(id)) end
    sync()
end

-- (2.91) The cross on a region's name: a ticked region is unticked; a region that is only listed
-- because you tracked some of its quests by hand (or selected one) loses those quests instead
function T.RemoveRegion(region)
    if type(region) ~= "string" then return false end
    if isShown(region) then T.ToggleRegion(region) return true end
    local ids = {}
    for _, r in ipairs(T.rows or {}) do
        if r.region == region and type(r.id) == "number" then ids[#ids + 1] = r.id end
    end
    for _, id in ipairs(ids) do T.StopTracking(id) end
    return #ids > 0
end

-- what the game knows about a quest's own item (the button in the tracker), or nil
local function questItem(id)
    if type(GetQuestLogSpecialItemInfo) ~= "function" or not QL.GetLogIndexForQuestID then return nil end
    local okI, index = pcall(QL.GetLogIndexForQuestID, id)
    if not okI or type(index) ~= "number" or index <= 0 then return nil end
    local ok, link, icon, _, showComplete = pcall(GetQuestLogSpecialItemInfo, index)
    if not ok or type(link) ~= "string" or (issecretvalue and issecretvalue(link)) then return nil end
    local itemId = link:match("item:(%d+)")
    if not itemId then return nil end
    local done = QL.IsComplete and QL.IsComplete(id)
    if done and not (issecretvalue and issecretvalue(done)) and not showComplete then return nil end
    return "item:" .. itemId, icon, link
end

local function itemButton(n)
    local b = itemPool[n]
    if b then return b end
    b = CreateFrame("Button", "QuestReadyItemButton" .. n, UIParent, "SecureActionButtonTemplate")
    b:SetSize(ITEM_SIZE, ITEM_SIZE)
    b:SetFrameStrata("LOW")
    if b.RegisterForClicks then b:RegisterForClicks("AnyUp", "AnyDown") end
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    if b.icon.SetTexCoord then b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    -- a proper action-button frame around it, like the game's own quest item buttons
    b.frame = b:CreateTexture(nil, "OVERLAY")
    b.frame:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    b.frame:SetSize(math.floor(ITEM_SIZE * 1.62 + 0.5), math.floor(ITEM_SIZE * 1.62 + 0.5))
    b.frame:SetPoint("CENTER", b, "CENTER", 0, 0)
    if b.SetPushedTexture then b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress") end
    if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD") end
    local okCd, cd = pcall(CreateFrame, "Cooldown", nil, b, "CooldownFrameTemplate")
    if okCd and cd then cd:SetAllPoints(b.icon); b.cooldown = cd end
    b:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        if GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, self.link) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    itemPool[n] = b
    return b
end

local function itemsShown()
    for _, b in pairs(itemPool) do if b:IsShown() then return true end end
    return false
end
function T.Frozen() return combat() and itemsShown() end

-- the chain step "(2/9)" in a title can be clicked: it opens Completao!! on that quest, in its chain
-- tree (CompletaoAPI.ShowQuest). A small invisible button over the step's text.
local function chainButton(row)
    local b = chainButtons[row]
    if b then return b end
    b = CreateFrame("Button", nil, row)
    b.qrChain = true
    b:EnableMouse(true)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp") end
    -- right-click still reaches the quest below (its menu)
    if b.SetPassThroughButtons and not combat() then pcall(b.SetPassThroughButtons, b, "RightButton") end
    b:SetScript("OnClick", ns.Protect("trackerChainClick", function(self)
        local api = completao()
        if api and type(self.questId) == "number" then
            local ok, shown = pcall(api.ShowQuest, self.questId)
            if not ok or shown == false then ns.Print("no quest chain is known for this quest.") end
        end
    end))
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Quest chain")
        GameTooltip:AddLine("Click to show this quest in its quest chain", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    chainButtons[row] = b
    return b
end

local function placeChain(row)
    local fs, id = row.title, row.id
    local api = completao()
    local function no(why)
        if type(id) == "number" then chainWhy[id] = why end
        local b = chainButtons[row]
        if b then b:Hide(); b.questId = nil end
    end
    if not (api and on() and ns.db.trackerChain and ns.ChainStage and type(id) == "number" and type(fs) == "table") then
        return no(not api and "no quest chain API" or "off")
    end
    local okHas, has = pcall(api.HasQuest, id)
    local ok, step, total = pcall(ns.ChainStage, id)
    if not (ok and step) then return no("no chain") end
    if not (okHas and has) then return no(okHas and "no chain known" or "HasQuest error") end
    local text = fs.GetText and fs:GetText()
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return no("title unreadable") end
    local chain = ("(%d/%d)"):format(step, total)
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local base = stripOurs(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    if plain:sub(#base + 1, #base + 2 + #chain) ~= "  " .. chain then return no("step not where expected") end
    local after = plain:sub(#base + 3 + #chain)
    local x, lineNo = chainSpot(fs, base .. "  ", chain, after)
    local w = textWidth(fs, chain)
    if not (x and w) then return no(x and "no text width" or "wrap differs") end
    local lines = fs.GetNumLines and fs:GetNumLines()
    if type(lines) ~= "number" or (issecretvalue and issecretvalue(lines)) or lines < 1 then lines = 1 end
    local h = stringHeight(fs, 12 * lines)
    local lineH = h / lines
    local b = chainButton(row)
    b.questId = id
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", fs, "TOPLEFT", x - 2, -(lineNo - 1) * lineH)
    b:SetSize(w + 4, lineH)
    b:Show()
    chainWhy[id] = "shown"
end
T.PlaceChain = placeChain

-- (Emberwake 1.4.12) the quest's link in the chat box, as shift-click does in the game's quest log: added to what is
-- being typed, or a new line opened with it
local function linkInChat(id, title)
    local link
    if GetQuestLink then
        local ok, l = pcall(GetQuestLink, id)
        if ok and type(l) == "string" and l ~= "" then link = l end
    end
    link = link or ("[" .. (title or ("Quest " .. id)) .. "]")
    local inserted = false
    if ChatEdit_InsertLink then
        local ok, r = pcall(ChatEdit_InsertLink, link)
        inserted = ok and r and true or false
    end
    if not inserted and ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, link) end
end

-- (Emberwake 1.5.8) sharing the quest with the group, as the game's quest log "Share" button. canShare: whether it
-- can be shared now, and why not (the menu shows "Share quest" grey then).
local function questLogIndex(id)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local ok, i = pcall(C_QuestLog.GetLogIndexForQuestID, id)
        if ok and type(i) == "number" and i > 0 then return i end
    end
    if GetNumQuestLogEntries and GetQuestLogTitle then
        local okN, n = pcall(GetNumQuestLogEntries)
        for i = 1, (okN and tonumber(n) or 0) do
            local ok, _, _, _, isHeader, _, _, _, qid = pcall(GetQuestLogTitle, i)
            if ok and not isHeader and qid == id then return i end
        end
    end
    return nil
end
local function canShare(id)
    if not (IsInGroup and IsInGroup()) then return false, "You are not in a group." end
    if C_QuestLog and C_QuestLog.IsPushableQuest then
        local ok, push = pcall(C_QuestLog.IsPushableQuest, id)
        if ok then return push and true or false, "This quest can't be shared." end
    end
    local idx = questLogIndex(id)
    if not idx then return false, "This quest is not in your quest log." end
    if not (SelectQuestLogEntry and GetQuestLogPushable) then return false, "This quest can't be shared." end
    local before = GetQuestLogSelection and GetQuestLogSelection()
    local ok, push = pcall(function() SelectQuestLogEntry(idx) return GetQuestLogPushable() end)
    if before and before > 0 then pcall(SelectQuestLogEntry, before) end
    return ok and push and true or false, "This quest can't be shared."
end
local function shareQuest(id)
    if not canShare(id) then return end
    if C_QuestLog and C_QuestLog.SetSelectedQuest and QuestLogPushQuest then
        pcall(C_QuestLog.SetSelectedQuest, id)
        pcall(QuestLogPushQuest)
        return
    end
    local idx = questLogIndex(id)
    if idx and SelectQuestLogEntry and QuestLogPushQuest then
        local before = GetQuestLogSelection and GetQuestLogSelection()
        pcall(SelectQuestLogEntry, idx)
        pcall(QuestLogPushQuest, idx)
        if before and before > 0 and before ~= idx then pcall(SelectQuestLogEntry, before) end
    end
end
T.CanShareQuest = canShare

-- (2.92) abandoning the quest, the game's own way: the quest is set to be abandoned and the game's own
-- "Abandon quest?" question comes up (with the items you would lose); only "Accept" there abandons it
function T.AbandonQuest(id)
    if type(id) ~= "number" then return false end
    local QLx = C_QuestLog
    local title
    if QLx and QLx.SetSelectedQuest and QLx.SetAbandonQuest then
        local before = QLx.GetSelectedQuest and select(2, pcall(QLx.GetSelectedQuest))
        pcall(QLx.SetSelectedQuest, id)
        local ok = pcall(QLx.SetAbandonQuest)
        if QLx.GetAbandonQuest then
            local okT, aid = pcall(QLx.GetAbandonQuest)
            if okT and aid ~= id then ok = false end
        end
        if type(before) == "number" and before ~= id then pcall(QLx.SetSelectedQuest, before) end
        if not ok then return false end
        if QLx.GetTitleForQuestID then
            local okT, t = pcall(QLx.GetTitleForQuestID, id)
            if okT and type(t) == "string" then title = t end
        end
        local items = QLx.GetAbandonQuestItems and select(2, pcall(QLx.GetAbandonQuestItems))
        if type(items) == "table" and #items > 0 and type(GetItemInfo) == "function" then
            local names = {}
            for _, item in ipairs(items) do
                local okN, n = pcall(GetItemInfo, item)
                if okN and type(n) == "string" then names[#names + 1] = n end
            end
            if #names > 0 and StaticPopup_Show then
                pcall(StaticPopup_Show, "ABANDON_QUEST_WITH_ITEMS", title or "", table.concat(names, ", "))
                return true
            end
        end
        if StaticPopup_Show then pcall(StaticPopup_Show, "ABANDON_QUEST", title or "") end
        return true
    end
    -- older clients: by the quest log's line
    local idx = questLogIndex(id)
    if not (idx and SelectQuestLogEntry and SetAbandonQuest) then return false end
    local before = GetQuestLogSelection and GetQuestLogSelection()
    pcall(SelectQuestLogEntry, idx)
    pcall(SetAbandonQuest)
    local name = GetAbandonQuestName and select(2, pcall(GetAbandonQuestName))
    if before and before > 0 and before ~= idx then pcall(SelectQuestLogEntry, before) end
    if StaticPopup_Show then pcall(StaticPopup_Show, "ABANDON_QUEST", type(name) == "string" and name or "") end
    return true
end

local function openQuestMenu(row)
    local id = row.id
    if type(id) ~= "number" then return end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then openQuest(id) return end
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(row.plainTitle or "Quest")
        local isActive = T.activeSet and T.activeSet[id]
        root:CreateButton(isActive and "Not active any more" or "Make active (on top, the arrow points to it)",
            ns.Protect("trackerSelect", function() T.ToggleActive(id) end))
        root:CreateButton("Open the quest", ns.Protect("trackerOpen", function() openQuest(id) end))
        root:CreateButton("Link in chat", ns.Protect("trackerLink", function() linkInChat(id, row.plainTitle) end))
        local shareable, why = canShare(id)
        local share = root:CreateButton("Share quest", ns.Protect("trackerShare", function() shareQuest(id) end))
        if not shareable and share then
            if share.SetEnabled then pcall(share.SetEnabled, share, false) end -- grey, as the game shows a button off
            if share.SetTooltip then
                pcall(share.SetTooltip, share, function(tooltip)
                    if GameTooltip_SetTitle then GameTooltip_SetTitle(tooltip, "Share quest") end
                    if GameTooltip_AddNormalLine then GameTooltip_AddNormalLine(tooltip, why) end
                end)
            end
        end
        local api = completao()
        local okHas, has = false, false
        if api then okHas, has = pcall(api.HasQuest, id) end
        if okHas and has then
            root:CreateButton("Show its quest chain", ns.Protect("trackerChainMenu", function() pcall(api.ShowQuest, id) end))
        end
        root:CreateButton("Stop tracking", ns.Protect("trackerUntrack", function() T.StopTracking(id) end))
        root:CreateButton("|cffff5a4aAbandon quest|r", ns.Protect("trackerAbandon", function() T.AbandonQuest(id) end))
        root:CreateDivider()
        root:CreateButton("Copy Wowhead link", function() ns.ShowWowheadLink(id) end)
    end)
end

local TITLE_FONT, LINE_FONT

local function newRow(n)
    local r = CreateFrame("Button", nil, panel)
    r:SetHeight(20)
    wheel(r)
    if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    r.icon = CreateFrame("Button", nil, r)
    r.icon:SetSize(ICON - 3, ICON - 3)
    r.icon:SetPoint("CENTER", r, "TOPLEFT", ICON / 2, -ICON / 2)
    r.icon.tex = r.icon:CreateTexture(nil, "ARTWORK")
    r.icon.tex:SetAllPoints()
    r.icon:SetScript("OnClick", ns.Protect("trackerIcon", function(self) T.ToggleActive(self:GetParent().id) end))
    r.icon:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        local id = self:GetParent().id
        if T.activeSet and T.activeSet[id] then
            GameTooltip:AddLine("Active: on top of the list" .. (superTracked() == id and ", the arrow points to it" or "") .. ". Click to make it not active.", 1, 1, 1, true)
        else
            GameTooltip:AddLine("Click to make this quest active: on top of the list, and the arrow points to it. Several can be active.", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    r.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- The game's own round quest button (the one its tracker shows), when this client can make one:
    -- it looks and works the same (click: select; selected: lit up). Our simple icon otherwise.
    local okP, poi = pcall(CreateFrame, "Button", nil, r, "POIButtonTemplate")
    if okP and type(poi) == "table" and type(rawget(poi, "SetQuestID")) == "function"
        and type(rawget(poi, "UpdateButtonStyle")) == "function" then
        -- as large as our icon (the game's button is drawn bigger than a line of text)
        local ph = poi.GetHeight and poi:GetHeight()
        if type(ph) == "number" and ph > 1 and not (issecretvalue and issecretvalue(ph)) and poi.SetScale then
            poi:SetScale(ICON / ph)
        end
        poi:SetPoint("CENTER", r.icon, "CENTER", 0, 0)
        -- a click makes the quest active or not (our own button: its click is ours to set)
        poi:SetScript("OnClick", ns.Protect("trackerPoi", function(self) T.ToggleActive(self:GetParent().id) end))
        poi:SetScript("OnEnter", r.icon:GetScript("OnEnter"))
        poi:SetScript("OnLeave", r.icon:GetScript("OnLeave"))
        r.poi = poi
        r.icon:Hide()
    elseif okP and type(poi) == "table" then
        poi:Hide()
    end
    r.title = r:CreateFontString(nil, "OVERLAY", TITLE_FONT)
    r.title:SetPoint("TOPLEFT", r, "TOPLEFT", LEFT_TEXT, 0)
    r.title:SetJustifyH("LEFT")
    r.lines = {}
    -- (2.75) the game's quest-title highlight: soft on hover, faint and golden behind an active quest
    r.shine = r:CreateTexture(nil, "BACKGROUND")
    r.shine:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    if r.shine.SetBlendMode then r.shine:SetBlendMode("ADD") end
    r.shine:SetPoint("TOPLEFT", r, "TOPLEFT", ICON / 2, 1)
    r.shine:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, -1)
    r.shine:Hide()
    -- (2.76) the quest's level, small on the right of its title line
    r.level = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.level:SetJustifyH("RIGHT")
    -- (2.76) a thin gold line above it, fading out to the right (between quests of one region)
    r.sep = r:CreateTexture(nil, "ARTWORK")
    r.sep:SetHeight(1)
    r.sep:SetPoint("TOPLEFT", r, "TOPLEFT", LEFT_TEXT, 3)
    r.sep:SetPoint("TOPRIGHT", r, "TOPRIGHT", -8, 3)
    r.sep:SetColorTexture(1, 0.82, 0, 0.18)
    if r.sep.SetGradient and CreateColor then
        pcall(r.sep.SetGradient, r.sep, "HORIZONTAL", CreateColor(1, 0.82, 0, 0.30), CreateColor(1, 0.82, 0, 0))
    end
    r.sep:Hide()
    r:SetScript("OnClick", ns.Protect("trackerRowClick", function(self, button)
        if button == "RightButton" then openQuestMenu(self)
        elseif IsShiftKeyDown and IsShiftKeyDown() then T.StopTracking(self.id)
        else openQuest(self.id) end
    end))
    r:SetScript("OnEnter", function(self)
        T.hovered = self; if T.PaintRow then T.PaintRow(self) end
        if not (T.PartyTooltip and T.PartyTooltip(self)) and T.FullTooltip then T.FullTooltip(self) end
    end)
    r:SetScript("OnLeave", function(self)
        if T.hovered == self then T.hovered = nil end; if T.PaintRow then T.PaintRow(self) end
        if T.partyTipOwner == self then T.partyTipOwner = nil; GameTooltip:Hide() end
    end)
    rowPool[n] = r
    return r
end

-- (2.85) In a group, hovering a quest shows who else is on it and how far they are, as the game's
-- own tracker does (the game's party-progress tooltip; else the names Questie heard from them)
local function questieRemote(id)
    if type(QuestieLoader) ~= "table" or type(QuestieLoader.ImportModule) ~= "function" then return nil end
    local ok, comms = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieComms")
    local logs = ok and type(comms) == "table" and rawget(comms, "remoteQuestLogs")
    local players = type(logs) == "table" and logs[id]
    if type(players) ~= "table" then return nil end
    local names = {}
    for name in pairs(players) do if type(name) == "string" then names[#names + 1] = name end end
    table.sort(names)
    return #names > 0 and names or nil
end
-- (2.95) a quest whose lines were shortened (merged or cut off): hovering shows them all in full
function T.FullTooltip(row)
    if not (row and row.hasMore and type(row.lines) == "table" and type(row.lines.all) == "table") then return false end
    local tip = GameTooltip
    tip:SetOwner(row, "ANCHOR_NONE")
    tip:ClearAllPoints()
    tip:SetPoint("TOPRIGHT", row, "TOPLEFT", -12, 0)
    tip:AddLine(row.plainTitle or "Quest", 1, 0.82, 0)
    for _, l in ipairs(row.lines.all) do
        for _, one in ipairs(l.full or { l }) do
            local c = one[2] or {}
            tip:AddLine("- " .. tostring(one[1]), c[1] or 1, c[2] or 1, c[3] or 1, true)
        end
    end
    tip:Show()
    T.partyTipOwner = row
    return true
end
function T.PartyTooltip(row)
    local id = row and row.id
    if type(id) ~= "number" or not (IsInGroup and IsInGroup()) then return false end
    local tip = GameTooltip
    tip:SetOwner(row, "ANCHOR_NONE")
    tip:ClearAllPoints()
    tip:SetPoint("TOPRIGHT", row, "TOPLEFT", -12, 0)
    local shown = false
    if type(tip.SetQuestPartyProgress) == "function" then
        local ok, res = pcall(tip.SetQuestPartyProgress, tip, id, false, false)
        shown = ok and res ~= false
    end
    if not shown then
        local names = questieRemote(id)
        if not names then tip:Hide() return false end
        tip:ClearLines()
        local title = row.title and row.title.GetText and row.title:GetText()
        tip:AddLine(type(title) == "string" and title or "Quest", 1, 0.82, 0)
        tip:AddLine("Also on this quest: " .. table.concat(names, ", "), 1, 1, 1, true)
    end
    tip:Show()
    T.partyTipOwner = row
    return true
end

local function rowLine(r, i)
    local l = r.lines[i]
    if not l then
        l = { dash = r:CreateFontString(nil, "OVERLAY", LINE_FONT), text = r:CreateFontString(nil, "OVERLAY", LINE_FONT) }
        l.dash:SetText("-")
        l.text:SetJustifyH("LEFT")
        -- (2.95) a very long objective takes two lines at most (ending in "..."); the whole text is
        -- in the quest's tooltip
        if l.text.SetMaxLines then pcall(l.text.SetMaxLines, l.text, 2) end
        r.lines[i] = l
    end
    return l
end

-- what a quest's lines say, and in what colour: { text, colour }
local function linesOf(id)
    local out = {}
    local failed = QL.IsFailed and QL.IsFailed(id)
    if failed and not (issecretvalue and issecretvalue(failed)) then
        out[1] = { _G.FAILED or "Failed", FAILED }
        return out
    end
    local done = QL.IsComplete and QL.IsComplete(id)
    if issecretvalue and issecretvalue(done) then done = false end
    if done then
        local text
        if type(GetQuestLogCompletionText) == "function" and QL.GetLogIndexForQuestID then
            local ok, index = pcall(QL.GetLogIndexForQuestID, id)
            if ok and type(index) == "number" and index > 0 then
                local okT, t = pcall(GetQuestLogCompletionText, index)
                if okT and type(t) == "string" and t ~= "" and not (issecretvalue and issecretvalue(t)) then text = t end
            end
        end
        out[1] = { text or _G.QUEST_WATCH_QUEST_READY or "Ready for turn-in", active() and TODO or PLAIN_LINE }
        return out
    end
    local list = QL.GetQuestObjectives and QL.GetQuestObjectives(id)
    if type(list) ~= "table" then return out end
    for _, o in ipairs(list) do
        if type(o) == "table" then
            local text = o.text
            if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) or text == "" then
                local n, need = o.numFulfilled, o.numRequired
                if type(n) == "number" and type(need) == "number" and not (issecretvalue and (issecretvalue(n) or issecretvalue(need))) then
                    text = ("%d/%d"):format(n, need)
                else
                    text = nil
                end
            end
            if text then
                local finished, n = o.finished, o.numFulfilled
                if issecretvalue and (issecretvalue(finished) or issecretvalue(n)) then finished, n = nil, nil end
                local c
                if active() then
                    if finished then c = DONE elseif (tonumber(n) or 0) > 0 then c = PROGRESS else c = TODO end
                else
                    c = finished and PLAIN_LINE_DONE or PLAIN_LINE
                end
                out[#out + 1] = { text, c, finished = finished and true or false, n = tonumber(n) or 0 }
            end
        end
    end
    return T.MergeLines(out)
end

-- (2.95) Objectives that differ only in their last part ("0/1 Green Hills of Stranglethorn - Page 1",
-- "... - Page 4", ...) become one line: "0/4 Green Hills of Stranglethorn - Pages 1, 4, 6, 8", listing
-- only the ones still to do. The separate lines stay available as l.full (for the quest's tooltip).
function T.MergeLines(out)
    local groups, order = {}, {}
    for i, l in ipairs(out) do
        local text = l[1]
        local name, part
        if type(text) == "string" then name, part = text:match("^%d+/%d+%s+(.-)%s+%-%s+(.+)$") end
        if name and name ~= "" then
            local g = groups[name]
            if not g then g = { name = name, items = {} }; groups[name] = g; order[#order + 1] = g end
            g.items[#g.items + 1] = { i = i, part = part, l = l }
        end
    end
    local drop, merged = {}, {}
    for _, g in ipairs(order) do
        if #g.items >= 2 then
            local done, todo, progress, full = 0, {}, false, {}
            for _, it in ipairs(g.items) do
                full[#full + 1] = it.l
                if it.l.finished then done = done + 1 else todo[#todo + 1] = it.part end
                if (it.l.n or 0) > 0 then progress = true end
            end
            -- "Page 1", "Page 4" -> "Pages 1, 4"
            local word = todo[1] and todo[1]:match("^(%a+)%s+%S+$")
            local same = word ~= nil
            for _, t in ipairs(todo) do if not t:match("^" .. (word or "") .. "%s+%S+$") then same = false end end
            local list
            if same and #todo > 1 then
                local rest = {}
                for _, t in ipairs(todo) do rest[#rest + 1] = t:match("^%a+%s+(%S+)$") end
                list = word .. "s " .. table.concat(rest, ", ")
            else
                list = table.concat(todo, ", ")
            end
            local text = ("%d/%d %s"):format(done, #g.items, g.name) .. (#todo > 0 and (" - " .. list) or "")
            local first = g.items[1].l
            local c
            if active() then
                if #todo == 0 then c = DONE elseif done > 0 or progress then c = PROGRESS else c = TODO end
            else
                c = #todo == 0 and PLAIN_LINE_DONE or PLAIN_LINE
            end
            merged[g.items[1].i] = { text, c, finished = #todo == 0, n = done, full = full }
            for k = 2, #g.items do drop[g.items[k].i] = true end
        end
    end
    if next(merged) == nil then return out end
    local res = {}
    for i, l in ipairs(out) do
        if merged[i] then res[#res + 1] = merged[i] elseif not drop[i] then res[#res + 1] = l end
    end
    return res
end

function T.PaintRow(r)
    if type(r) ~= "table" or type(r.id) ~= "number" then return end
    local hover = T.hovered == r
    local cr, cg, cb
    if active() then
        cr, cg, cb = difficultyColor(r.id)
        if hover then cr, cg, cb = cr + (1 - cr) * 0.4, cg + (1 - cg) * 0.4, cb + (1 - cb) * 0.4 end
    else
        local c = hover and PLAIN_TITLE_HOVER or PLAIN_TITLE
        cr, cg, cb = c[1], c[2], c[3]
    end
    r.title:SetTextColor(cr, cg, cb)
    r.titleColor = { cr, cg, cb }
    -- the level in the title's colour, a little muted
    if r.level then r.level:SetTextColor(cr * 0.8, cg * 0.8, cb * 0.8) end
    local lit = T.activeSet and T.activeSet[r.id]
    if hover then
        r.shine:SetVertexColor(0.6, 0.6, 0.6); r.shine:SetAlpha(0.35); r.shine:Show()
    elseif lit then
        r.shine:SetVertexColor(1, 0.82, 0.3); r.shine:SetAlpha(0.22); r.shine:Show()
    else
        r.shine:Hide()
    end
end

-- the round icon: a yellow "?" when it can be handed in, grey while in progress; lit up when selected
local function poiStyle(id, done)
    local util = _G.POIButtonUtil
    if type(util) ~= "table" then return nil end
    if type(util.GetStyle) == "function" then
        local ok, style = pcall(util.GetStyle, id)
        if ok and style ~= nil then return style end
    end
    local styles = type(util.Style) == "table" and util.Style
    return styles and (done and styles.QuestComplete or styles.QuestInProgress) or nil
end

local function paintIcon(r)
    local tex = r.icon.tex
    local done = QL.IsComplete and QL.IsComplete(r.id)
    if issecretvalue and issecretvalue(done) then done = false end
    r.selected = (T.activeSet and T.activeSet[r.id] or superTracked() == r.id) and true or false
    r.arrow = superTracked() == r.id
    r.done = done and true or false
    if r.poi then
        local poi, id, selected = r.poi, r.id, r.selected
        local ok = pcall(function()
            poi:SetQuestID(id)
            local style = poiStyle(id, done)
            if style ~= nil and poi.SetStyle then poi:SetStyle(style) end
            if poi.SetSelected then poi:SetSelected(selected) end
            poi:UpdateButtonStyle()
        end)
        if ok then
            poi:Show(); r.icon:Hide()
            r.iconKind = "game"
            return
        end
        poi:Hide(); r.icon:Show()      -- (the game's button wouldn't take it: our own icon)
    end
    r.iconKind = "own"
    local atlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("QuestTurnin") and "QuestTurnin"
    if atlas and tex.SetAtlas and pcall(tex.SetAtlas, tex, atlas) then
        if tex.SetDesaturated then tex:SetDesaturated(not done) end
        if tex.SetVertexColor then
            if done then tex:SetVertexColor(1, 1, 1) else tex:SetVertexColor(0.85, 0.85, 0.85) end
        end
    else
        tex:SetTexture(done and "Interface\\GossipFrame\\ActiveQuestIcon" or "Interface\\GossipFrame\\IncompleteQuestIcon")
    end
    -- selected: in full colour and a little larger (no frame around it)
    if r.selected then
        tex:SetDesaturated(false); tex:SetVertexColor(1, 1, 1)
        r.icon:SetSize(ICON, ICON)
    else
        r.icon:SetSize(ICON - 3, ICON - 3)
    end
end

-- fills one quest's row and lays it out; returns its height
local function fillRow(r, id, q, width, hasItem)
    r.id = id
    local base = (q and q.title) or (QL.GetTitleForQuestID and QL.GetTitleForQuestID(id)) or ("Quest " .. id)
    if issecretvalue and issecretvalue(base) then base = "Quest " .. id end
    r.plainTitle = base
    local right = hasItem and (ITEM_SIZE + 10) or 0
    local level = q and tonumber(q.level)
    if level and level > 0 then r.level:SetText("Lv " .. level) else r.level:SetText("") end   -- (2.79) "Lv": plain what the number is
    local textW = width - LEFT_TEXT - right - 34
    r.title:SetWidth(textW)
    r.title:SetText(titleFor(base, id))
    -- the title's first line centred on the round icon; everything below follows on from the title
    local th = stringHeight(r.title, 14)
    local lines1 = r.title.GetNumLines and r.title:GetNumLines()
    if type(lines1) ~= "number" or (issecretvalue and issecretvalue(lines1)) or lines1 < 1 then lines1 = 1 end
    local top = math.max(0, math.floor((ICON - th / lines1) / 2 + 0.5))
    r.title:ClearAllPoints()
    r.title:SetPoint("TOPLEFT", r, "TOPLEFT", LEFT_TEXT, -top)
    r.level:ClearAllPoints()
    r.level:SetPoint("TOPRIGHT", r, "TOPRIGHT", -right - 4, -top - 1)
    T.PaintRow(r)
    paintIcon(r)
    local y = top + th + 2
    local more = false
    local lines = linesOf(id)
    for i, l in ipairs(lines) do
        local fs = rowLine(r, i)
        fs.dash:ClearAllPoints()
        fs.dash:SetPoint("TOPLEFT", r, "TOPLEFT", LEFT_TEXT, -y)
        fs.text:ClearAllPoints()
        fs.text:SetPoint("TOPLEFT", r, "TOPLEFT", LEFT_TEXT + 10, -y)
        -- (2.93) lines beside the quest's item button wrap before it, not under it
        local besideItem = hasItem and y < ITEM_SIZE + 10
        fs.text:SetWidth(width - LEFT_TEXT - 10 - (besideItem and (right + 6) or 0))
        fs.text:SetText(l[1])
        fs.text:SetTextColor(l[2][1], l[2][2], l[2][3])
        fs.dash:SetTextColor(l[2][1], l[2][2], l[2][3])
        fs.dash:Show(); fs.text:Show()
        local lh = stringHeight(fs.text, 12)
        if fs.text.GetLineHeight then
            local okL, one = pcall(fs.text.GetLineHeight, fs.text)
            one = okL and num(one, nil) or nil
            if one and one > 0 then lh = math.min(lh, one * 2 + 2) end
        end
        y = y + lh + 1
        local cut = false
        if fs.text.IsTruncated then
            local okT, t = pcall(fs.text.IsTruncated, fs.text)
            cut = okT and t == true
        end
        if cut or l.full then more = true end
    end
    r.lines.all, r.hasMore = lines, more
    for i = #lines + 1, #r.lines do r.lines[i].dash:Hide(); r.lines[i].text:Hide() end
    local h = math.max(y, hasItem and ITEM_SIZE or ICON)
    r:SetHeight(h)
    r:SetWidth(width)
    return h
end

-- In a fight with an item button showing nothing may move: only the texts of the quests already
-- drawn are brought up to date; the rest waits for the end of the fight.
local function refreshTexts()
    for _, r in ipairs(T.rows) do
        if type(r.id) == "number" then
            local q = T.byId and T.byId[r.id]
            if q then r.title:SetText(titleFor(q.title, r.id)) end
            T.PaintRow(r)
            local lines = linesOf(r.id)
            for i, l in ipairs(lines) do
                local fs = r.lines[i]
                if fs then
                    fs.text:SetText(l[1])
                    fs.text:SetTextColor(l[2][1], l[2][2], l[2][3])
                    fs.dash:SetTextColor(l[2][1], l[2][2], l[2][3])
                end
            end
        end
    end
end

local function buildPanel()
    TITLE_FONT = fontName({ "ObjectiveTrackerLineFont", "GameFontNormal" }, "GameFontNormal")
    LINE_FONT = fontName({ "ObjectiveTrackerLineFont", "GameFontHighlight" }, "GameFontHighlight")
    panel = CreateFrame("Frame", "QuestReadyTracker", UIParent)
    panel:SetFrameStrata("LOW")
    panel:SetSize(248, 30)
    panel:SetScript("OnUpdate", ns.Protect("trackerGlide", function(_, elapsed) if T.Glide then T.Glide(elapsed) end end))
    local bar = CreateFrame("Frame", "QuestReadyTrackerBar", panel)
    bar:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
    bar:SetHeight(26)
    local font = fontName({ "ObjectiveTrackerHeaderFont" }, "GameFontNormal")
    bar.title = bar:CreateFontString(nil, "OVERLAY", font)
    bar.title:SetPoint("LEFT", 6, 0)
    bar.title:SetTextColor(1, 0.82, 0)
    bar.art = bar:CreateTexture(nil, "BACKGROUND")
    bar.art:SetAllPoints()
    bar.line = bar:CreateTexture(nil, "ARTWORK")
    bar.line:SetHeight(1.5)
    bar.line:SetPoint("BOTTOMLEFT", 0, 0)
    bar.line:SetPoint("BOTTOMRIGHT", 0, 0)
    bar.line:SetColorTexture(1, 0.82, 0, 0.75)
    if bar.line.SetGradient and CreateColor then
        pcall(bar.line.SetGradient, bar.line, "HORIZONTAL", CreateColor(1, 0.82, 0, 0.85), CreateColor(1, 0.82, 0, 0.05))
    end
    -- fold the list away (and back)
    bar.fold = CreateFrame("Button", nil, bar)
    bar.fold:SetSize(16, 16)
    bar.fold:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    bar.fold:SetScript("OnClick", ns.Protect("trackerFold", function()
        local s = st()
        if not s then return end
        s.folded = not s.folded or nil
        T.Render()
    end))
    bar.fold:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(st() and st().folded and "Show the quest list" or "Fold the quest list away", 1, 1, 1)
        GameTooltip:Show()
    end)
    bar.fold:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- (1.5.37) a book left of the fold button: opens the quest chain window
    bar.chains = CreateFrame("Button", "QuestReadyTrackerChainsButton", bar)
    bar.chains:SetSize(16, 16)
    bar.chains:SetPoint("RIGHT", bar.fold, "LEFT", -4, 0)
    bar.chains.icon = bar.chains:CreateTexture(nil, "ARTWORK")
    bar.chains.icon:SetAllPoints()
    bar.chains.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
    bar.chains.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local chl = bar.chains:CreateTexture(nil, "HIGHLIGHT")
    chl:SetAllPoints()
    chl:SetColorTexture(1, 1, 1, 0.2)
    bar.chains:SetScript("OnClick", ns.Protect("trackerChains", function()
        local chains = ns.Chains
        if chains and not chains.waiting and type(chains.UI_Toggle) == "function" then chains.UI_Toggle()
        else ns.Print("the quest chains are not running (/chains).") end
    end))
    bar.chains:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Quest chains", 1, 1, 1)
        GameTooltip:AddLine("Opens or closes the quest chain window: every chain, its steps and your progress.", 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    bar.chains:SetScript("OnLeave", function() GameTooltip:Hide() end)
    wheel(panel)
    -- (2.80) how many quests are out of view, above and below: scroll to see them
    panel.more = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.more:SetJustifyH("RIGHT")
    panel.moreUp = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.moreUp:SetJustifyH("RIGHT")
    -- (2.82) a small "Unselect all" under the list while any quest is active
    panel.clear = CreateFrame("Button", nil, panel)
    panel.clear:SetHeight(14)
    panel.clear.text = panel.clear:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.clear.text:SetPoint("LEFT", 0, 0)
    panel.clear.text:SetText("Unselect")
    panel.clear:SetWidth(70)
    if panel.clear.RegisterForClicks then panel.clear:RegisterForClicks("LeftButtonUp") end
    panel.clear:SetScript("OnClick", ns.Protect("trackerUnselectAll", function() T.UnselectAll() end))
    panel.clear:SetScript("OnEnter", function(self)
        self.text:SetTextColor(1, 0.82, 0)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Unselect", 1, 1, 1)
        GameTooltip:AddLine("Clears the selected quest (on the map and in this list).", 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    panel.clear:SetScript("OnLeave", function(self) self.text:SetTextColor(0.5, 0.5, 0.5); GameTooltip:Hide() end)
    panel.clear.text:SetTextColor(0.5, 0.5, 0.5)
    panel.clear:Hide()
    bar.none = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    bar.none:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 6, -7)
    bar.none:SetJustifyH("LEFT")
    T.bar = bar
    panel:Hide()
end

-- the bar dressed like the game's own (its title and art, read from it; nothing is changed there)
local function dressBar(bar, width)
    local tracker = _G.QuestObjectiveTracker
    local header = type(tracker) == "table" and tracker.Header
    local title, atlas, height = nil, nil, 26
    if type(header) == "table" then
        height = num(header.GetHeight and header:GetHeight(), height)
        local text = type(header.Text) == "table" and header.Text.GetText and header.Text:GetText()
        if type(text) == "string" and text ~= "" and not (issecretvalue and issecretvalue(text)) then title = text end
        local art = header.Background
        if type(art) == "table" and art.GetAtlas then
            local ok, name = pcall(art.GetAtlas, art)
            if ok and type(name) == "string" and name ~= "" then atlas = name end
        end
    end
    bar:SetHeight(height)
    bar.title:SetText(title or _G.TRACKER_HEADER_QUESTS or _G.QUESTS_LABEL or "Quests")
    if atlas and bar.art.SetAtlas and pcall(bar.art.SetAtlas, bar.art, atlas) then
        bar.art:Show(); bar.line:Hide()       -- the game's own bar art already has the line
    else
        bar.art:Hide(); bar.line:Show()
    end
    local folded = st() and st().folded
    bar.fold:SetNormalTexture(folded and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    bar.fold:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    return height
end

-- where the list stands: where the game's tracker stands (also when it is hidden), as wide
local function anchorPanel()
    local f = _G.ObjectiveTrackerFrame
    panel:ClearAllPoints()
    local width = 248
    if type(f) == "table" and f.GetPoint then
        panel:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
        width = num(f.GetWidth and f:GetWidth(), width)
        if width < 200 or width > 420 then width = 248 end
    else
        panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -40, -260)
    end
    panel:SetWidth(width)
    return width
end

local function hideHeaders(from)
    for i = from, #headerPool do headerPool[i]:Hide() end
end

-- (2.77) Moving smoothly: a quest line or region name that changes place glides there (fast at
-- first, slowing down at the end, about a quarter of a second); a new one fades in. Not in combat
-- (secure item buttons hang on the quest lines): there everything goes straight to its place.
local byQuest = {}                 -- questId -> its line, as last drawn
local takenRows, takenNames = {}, {}
local GLIDE = 12                   -- how quickly a line closes in on its place (per second)

local function moveTo(f, y)
    f.curY = y
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -y)
end

local function placeAt(f, y, fresh)
    f.targetY = y
    if fresh or f.curY == nil or combat() or ns.db.trackerAnimate == false then
        moveTo(f, y)
        if fresh and not combat() and ns.db.trackerAnimate ~= false then f:SetAlpha(0) else f:SetAlpha(1) end
    end
end

function T.Glide(elapsed)
    if not (panel and panel:IsShown()) then return end
    -- a change waiting to be shown: at once (the next frame), not at the next half-second tick
    if syncAt and GetTime() >= syncAt and on() then syncAt = nil; sync() end
    if combat() then
        -- in a fight: no gliding (and nothing at all moved while an item button hangs on the list)
        if itemsShown() then return end
        for _, list in ipairs({ rowPool, headerPool }) do
            for _, f in ipairs(list) do
                if f:IsShown() and f.targetY and f.curY ~= f.targetY then moveTo(f, f.targetY) end
                if f:IsShown() and f:GetAlpha() < 1 then f:SetAlpha(1) end
            end
        end
        return
    end
    elapsed = tonumber(elapsed) or 0
    local k = math.min(1, elapsed * GLIDE)
    for _, list in ipairs({ rowPool, headerPool }) do
        for _, f in ipairs(list) do
            if f:IsShown() then
                if f.targetY and f.curY and f.curY ~= f.targetY then
                    local d = f.targetY - f.curY
                    if math.abs(d) < 0.5 then moveTo(f, f.targetY) else moveTo(f, f.curY + d * k) end
                end
                local a = f:GetAlpha()
                if type(a) == "number" and a < 1 then f:SetAlpha(math.min(1, a + elapsed * 3)) end
            end
        end
    end
end

function T.Render()
    if not panel then
        if not on() then return end
        buildPanel()
    end
    local frozen = combat() and itemsShown()
    if not on() or editMode() then
        if frozen then T.dirty = true return end
        panel:Hide()
        if not combat() then
            for _, b in pairs(itemPool) do b:Hide(); b:ClearAllPoints() end
            T.items = {}
        end
        return
    end
    if frozen then
        T.dirty = true
        refreshTexts()
        return
    end
    T.dirty = nil
    local width = anchorPanel()
    panel:Show()
    local bar = T.bar
    local y = dressBar(bar, width)
    local s = st()
    local list, assigned, byId = T.list or {}, T.assigned or {}, T.byId or {}
    local used, items = 0, {}
    headersUsed = 0
    takenRows, takenNames = {}, {}
    T.rows = {}
    if s.folded then
        bar.none:Hide()
    elseif #list == 0 then
        local region = shownRegions()[1]
        bar.none:SetText(region and ("No quests in " .. region) or "No quests here")
        bar.none:Show()
        y = y + 24
    else
        bar.none:Hide()
        y = y + 4
        if (T.above or 0) > 0 then
            panel.moreUp:ClearAllPoints()
            panel.moreUp:SetPoint("TOPRIGHT", panel, "TOPLEFT", width - 4, -y)
            panel.moreUp:SetText(("%d more above  -  scroll up"):format(T.above))
            panel.moreUp:Show()
            y = y + 14
        end
        local previous
        -- arrows only where a move shows: not on a region held on top by an active quest
        local counts = {}
        for _, id in ipairs(list) do
            local q = byId[id]
            local name = assigned[id] or (q and (q.place or q.region)) or OTHER
            counts[name] = (counts[name] or 0) + 1
        end
        -- (2.77) every quest keeps its own line, and every region its own name, from one drawing to
        -- the next: what changes place slides there (see glide below), what is new fades in
        local wantIds, wantNames = {}, {}
        for _, id in ipairs(list) do
            wantIds[id] = true
            local q = byId[id]
            wantNames[assigned[id] or (q and (q.place or q.region)) or OTHER] = true
        end
        T.drawnRegions = wantNames
        -- (2.79) and only among regions that are in the list now: a ticked region without quests
        -- here (or cut for room) is not drawn, so swapping with it would show nothing
        local order = {}
        for _, n in ipairs(movable()) do
            if wantNames[n] and not (T.activeTop and T.activeTop[n]) then order[#order + 1] = n end
        end
        local function rowFor(id)
            local r = byQuest[id]
            if r and not takenRows[r] then takenRows[r] = true return r, not r:IsShown() end
            for _, c in ipairs(rowPool) do
                if not takenRows[c] and not (c.id and wantIds[c.id] and byQuest[c.id] == c) then takenRows[c] = true return c, true end
            end
            local c = newRow(#rowPool + 1)
            takenRows[c] = true
            return c, true
        end
        local function nameFor(name)
            for _, h in ipairs(headerPool) do
                if h.region == name and not takenNames[h] then takenNames[h] = true return h, not h:IsShown() end
            end
            for _, h in ipairs(headerPool) do
                if not takenNames[h] and not (h.region and wantNames[h.region]) then takenNames[h] = true return h, true end
            end
            local h = header(#headerPool + 1)
            takenNames[h] = true
            return h, true
        end
        for _, id in ipairs(list) do
            local q = byId[id]
            local region = assigned[id] or (q and (q.place or q.region)) or OTHER
            local named = nil
            if ns.db.trackerHeaders and region ~= previous then
                named = region
                headersUsed = headersUsed + 1
                local h, fresh = nameFor(region)
                placeAt(h, y + 4, fresh)
                h:SetWidth(width)
                h.text:SetText(region)
                h.count:SetText(counts[region] and tostring(counts[region]) or "")
                h.region = region
                local place, count = nil, #order
                for k, n in ipairs(order) do if n == region then place = k end end
                h.up:SetShown(place ~= nil and place > 1)
                h.down:SetShown(place ~= nil and place < count)
                h.close:Show()                         -- (2.91) on every region, also one of only pinned or selected quests
                h:Show()
                y = y + NAME_ROOM
            end
            previous = region
            used = used + 1
            local r, fresh = rowFor(id)
            r.region, r.nameAbove = region, named     -- (for the report and the tests)
            placeAt(r, y, fresh)
            local item, icon, link = nil, nil, nil
            if not combat() then item, icon, link = questItem(id) end
            local h = fillRow(r, id, q, width, item ~= nil)
            r.sep:SetShown(not named and used > 1)        -- not under a region's name
            r:Show()
            T.rows[used] = r
            placeChain(r)
            if item then items[#items + 1] = { row = r, item = item, icon = icon, link = link, id = id } end
            y = y + h + BETWEEN
        end
    end
    for k in pairs(byQuest) do byQuest[k] = nil end
    for _, r in ipairs(rowPool) do
        if takenRows[r] then
            byQuest[r.id] = r
        else
            r:Hide(); r.id = nil; r.curY = nil
            local b = chainButtons[r]
            if b then b:Hide() end
        end
    end
    for _, h in ipairs(headerPool) do
        if not takenNames[h] then h:Hide(); h.region = nil; h.curY = nil end
    end
    -- quest items: out of combat only (secure buttons); in a fight the ones there stay as they are
    if not combat() then
        T.items = {}
        for n, it in ipairs(items) do
            local b = itemButton(n)
            b:SetAttribute("type", "item")
            b:SetAttribute("item", it.item)
            b.link = it.link
            b.icon:SetTexture(it.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local cdFn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
            local itemNum = type(it.item) == "string" and tonumber(it.item:match("(%d+)")) or nil
            if b.cooldown and b.cooldown.SetCooldown and type(cdFn) == "function" and itemNum then
                local ok, st, dur = pcall(cdFn, itemNum)
                if ok and type(st) == "number" and type(dur) == "number" and not (issecretvalue and (issecretvalue(st) or issecretvalue(dur))) then
                    pcall(b.cooldown.SetCooldown, b.cooldown, st, dur)
                end
            end
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", it.row, "TOPRIGHT", -4, -2)
            -- above the quest's own clickable line, so a click reaches the item
            b:SetFrameLevel((panel:GetFrameLevel() or 1) + 10)
            b:Show()
            T.items[it.id] = b
        end
        -- (an unused one is also let go of its quest line: nothing secure hangs on the list then)
        for n = #items + 1, #itemPool do
            itemPool[n]:SetAttribute("item", nil); itemPool[n]:Hide(); itemPool[n]:ClearAllPoints()
        end
    end
    -- (2.80) out of view: a quiet note at the bottom (and one under the bar when scrolled down)
    local below, above = s.folded and 0 or (T.cut or 0), s.folded and 0 or (T.above or 0)
    local anyActive = not s.folded and (next(T.activeSet or {}) ~= nil)
    if below > 0 then
        panel.more:ClearAllPoints()
        panel.more:SetPoint("TOPRIGHT", panel, "TOPLEFT", width - 4, -y)
        panel.more:SetText(("%d more below  -  scroll"):format(below))
        panel.more:Show()
    else
        panel.more:Hide()
    end
    if anyActive then
        panel.clear:ClearAllPoints()
        panel.clear:SetPoint("TOPLEFT", panel, "TOPLEFT", LEFT_TEXT, -y + 1)
        panel.clear:Show()
    else
        panel.clear:Hide()
    end
    if below > 0 or anyActive then y = y + 16 end
    if above == 0 then panel.moreUp:Hide() end
    panel:SetHeight(math.max(y, 30))
    if T.Measure(T.rows) then syncSoon(0.1) end
    if T.UpdateButton then T.UpdateButton() end
end
T.Recolor = function() if T.Render then T.Render() end end
T.LayoutHeaders = T.Recolor


-- The region button in the list's bar, left of the fold button
local function chainsShown()
    local chains = ns.Chains
    return chains ~= nil and not chains.waiting and type(chains.UI_Toggle) == "function"
end

local function placeButton()
    if not (button and T.bar) then return end
    local book = T.bar.chains
    if book then book:SetShown(chainsShown()) end
    button:ClearAllPoints()
    button:SetPoint("RIGHT", (book and book:IsShown()) and book or T.bar.fold, "LEFT", -4, 0)
end

-- room for the region button between the bar's title and the buttons on the right (the title never moves)
local function buttonRoom()
    local bar = T.bar
    local w = bar and bar.GetWidth and bar:GetWidth()
    local tw = bar and bar.title and bar.title.GetStringWidth and bar.title:GetStringWidth()
    if type(w) ~= "number" or type(tw) ~= "number" or w <= 0 then return 190 end
    local right = 4 + 16 + 4 + ((bar.chains and chainsShown()) and 20 or 0)
    return math.min(190, w - 6 - tw - 10 - right)
end

function T.UpdateButton()
    if not on() then
        if button then button:Hide() end
        return
    end
    if not T.bar then return end         -- (the list isn't built yet: it calls this itself)
    if not button then
        button = CreateFrame("Button", "QuestReadyTrackerButton", T.bar)
        button:SetHeight(18)
        local font = _G.ObjectiveTrackerHeaderFont and "ObjectiveTrackerHeaderFont" or "GameFontNormal"
        button.text = button:CreateFontString(nil, "OVERLAY", font)
        button.text:SetPoint("RIGHT", -12, 0)
        button.text:SetJustifyH("RIGHT")
        button.text:SetTextColor(1, 0.82, 0)
        button.arrow = button:CreateTexture(nil, "OVERLAY")
        button.arrow:SetSize(10, 10)
        button.arrow:SetPoint("RIGHT", 0, -1)
        button.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
        button.arrow:SetRotation(-math.pi / 2)     -- pointing down
        local hl = button:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.12)
        button:SetScript("OnClick", ns.Protect("trackerButton", function(self) openMenu(self) end))
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine("Emberwake: regions and categories in the list", 1, 0.82, 0)
            GameTooltip:AddLine("Click to tick the zones, cities and other categories whose quests you want listed.", 1, 1, 1)
            GameTooltip:AddLine("The region you are in is added by itself.", 0.7, 0.7, 0.7)
            if (T.cut or 0) > 0 then
                GameTooltip:AddLine(("%d more quests don't fit in the list (the limit is set in /emberwake)."):format(T.cut), 1, 0.6, 0.2)
            end
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    -- with the names above the quests the button is just "Regions and categories" (zones, cities,
    -- class, profession and other groups are all in its list); without them it names the first
    local long = ns.db.trackerHeaders and true or false
    if button.text.SetFontObject then
        -- the long label in a smaller letter, so it stays clear of the bar's "Quests"
        button.text:SetFontObject(long and "GameFontNormal" or (_G.ObjectiveTrackerHeaderFont and "ObjectiveTrackerHeaderFont" or "GameFontNormal"))
        button.text:SetTextColor(1, 0.82, 0)
    end
    button.text:SetText(long and "Regions and categories" or shownRegions()[1] or "No region")
    local room = buttonRoom()
    -- too long next to the title (the book takes room too): the short name
    if long and (button.text:GetStringWidth() or 60) + 18 > room then button.text:SetText("Regions") end
    button:SetWidth(math.min(room, (button.text:GetStringWidth() or 60) + 18))
    placeButton()
    button:Show()
end

---------------------------------------------------------------------------
-- The game's own tracker: which quest the pointer is on (for "Copy Wowhead link" in its menu, used
-- while the option is off). Hooks only: nothing of the game's is changed.
---------------------------------------------------------------------------
local function hookTracker()
    local tracker = _G.QuestObjectiveTracker
    if type(tracker) ~= "table" or T.hooked then return end
    T.hooked = true
    if type(tracker.OnBlockHeaderEnter) == "function" then
        hooksecurefunc(tracker, "OnBlockHeaderEnter", ns.Protect("trackerEnter", function(_, block) T.gameHovered = block end))
    end
    if type(tracker.OnBlockHeaderLeave) == "function" then
        hooksecurefunc(tracker, "OnBlockHeaderLeave", ns.Protect("trackerLeave", function(_, block)
            if T.gameHovered == block then T.gameHovered = nil end
        end))
    end
    -- the Wowhead link is not in FQP's hands any more once that addon is gone
    if Menu and type(Menu.ModifyMenu) == "function" and type(tracker.GetContextMenuParent) == "function"
        and not ns.IsLoaded("ForeverQuestPins") then
        Menu.ModifyMenu("MENU_QUEST_OBJECTIVE_TRACKER", ns.Protect("trackerMenu", function(owner, root)
            if owner ~= tracker:GetContextMenuParent() then return end
            local questId = T.gameHovered and T.gameHovered.id
            if type(questId) ~= "number" or questId <= 0 then return end
            root:CreateDivider()
            root:CreateButton("Copy Wowhead link", function() ns.ShowWowheadLink(questId) end)
        end))
        T.wowheadMenu = true
    end
    -- Edit Mode open: the game's tracker shows (to be moved) and the list steps aside; closed: back
    local e = _G.EditModeManagerFrame
    if type(e) == "table" and e.HookScript then
        local redo = ns.Protect("trackerEditMode", function() T.ApplyGame(); T.Render() end)
        pcall(e.HookScript, e, "OnShow", redo)
        pcall(e.HookScript, e, "OnHide", redo)
    end
end

---------------------------------------------------------------------------
-- "Copy Wowhead link" in the tracker's right-click menu
---------------------------------------------------------------------------
local POPUP = "QUESTREADY_WOWHEAD_URL"

function ns.ShowWowheadLink(questId)
    if type(questId) ~= "number" or questId <= 0 or not (StaticPopupDialogs and StaticPopup_Show) then return false end
    StaticPopupDialogs[POPUP] = StaticPopupDialogs[POPUP] or {
        text = "Wowhead link\nPress Ctrl+C (Cmd+C) to copy it.",
        button1 = CLOSE or "Close",
        hasEditBox = true,
        editBoxWidth = 350,
        maxLetters = 128,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
        OnShow = function(dialog, link)
            local box = (dialog.GetEditBox and dialog:GetEditBox()) or dialog.editBox or dialog.EditBox
            if not box then return end
            box:SetText(link)
            box:SetFocus()
            box:HighlightText()
        end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
    }
    return StaticPopup_Show(POPUP, nil, nil, ("https://www.wowhead.com/forever/quest=%d"):format(questId)) ~= nil
end
---------------------------------------------------------------------------
-- Questie's own tracker would stand on top of the list: ask to switch it off
---------------------------------------------------------------------------
function ns.AskQuestieTrackerOff()
    if not (StaticPopupDialogs and StaticPopup_Show) then
        ns.Print("Questie's own tracker is on as well as Emberwake's quest list. Switch it off in Questie's options (Tracker > Enable Tracker).")
        return
    end
    StaticPopupDialogs.QUESTREADY_QUESTIE_TRACKER = StaticPopupDialogs.QUESTREADY_QUESTIE_TRACKER or {
        text = "Emberwake's quest list takes the place of the quest tracker, but Questie's own tracker is on too: the two would stand on top of each other.\n\nSwitch Questie's tracker off? This reloads the interface.",
        button1 = YES or "Yes",
        button2 = NO or "No",
        OnAccept = function() ns.QuestieTrackerOff() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
    StaticPopup_Show("QUESTREADY_QUESTIE_TRACKER")
end

---------------------------------------------------------------------------
-- Report (what this client's tracker looks like, for fixing things from a bug report)
---------------------------------------------------------------------------
-- the chain steps' click spots: how many are up, why the others aren't, and the first one's place
local function chainInfo()
    local api = completao()
    local count, shown, first = {}, 0, nil
    for _, why in pairs(chainWhy) do count[why] = (count[why] or 0) + 1 end
    for block, b in pairs(chainButtons) do
        if b:IsShown() then
            shown = shown + 1
            if not first then first = b end
        end
    end
    local parts = {}
    for why, n in pairs(count) do parts[#parts + 1] = why .. "=" .. n end
    table.sort(parts)
    local where = "none"
    if first then
        local ok, l, b, w, h = pcall(first.GetRect, first)
        where = ("%s/%s vis=%s mouse=%s rect=%s"):format(tostring(first:GetFrameStrata()), tostring(first:GetFrameLevel()),
            tostring(first:IsVisible()), tostring(first:IsMouseEnabled()),
            ok and l and ("%d,%d %dx%d"):format(l, b, w, h) or "?")
    end
    return ("chain: api=%s v=%s shown=%d %s first=%s"):format(api and "yes" or "no",
        tostring(api and rawget(api, "version")), shown, table.concat(parts, " "), where)
end
T.ChainInfo = chainInfo

function ns.TrackerInfo()
    local lines = {}
    local frame = _G.ObjectiveTrackerFrame
    local okP, protected = false, nil
    if type(frame) == "table" and frame.IsProtected then okP, protected = pcall(frame.IsProtected, frame) end
    lines[#lines + 1] = ("mode=%s supported=%s gameTracker=%s gameHidden=%s pending=%s protected=%s editMode=%s questieTracker=%s"):format(
        tostring(ns.db and ns.db.trackerMode), tostring(supported()), tostring(frame ~= nil),
        tostring(T.gameHidden), tostring(T.pendingGame), tostring(okP and protected), tostring(editMode()),
        tostring(ns.QuestieTrackerOn and ns.QuestieTrackerOn()))
    local s = st()
    if s then
        local pins = 0
        for _ in pairs(s.pins or {}) do pins = pins + 1 end
        lines[#lines + 1] = ("regions=%s zone=%s pins=%d selected=%s rows=%d cut=%d items=%d folded=%s dirty=%s wowheadMenu=%s"):format(
            table.concat(s.regions and shownRegions() or {}, "+"), tostring(currentZone()), pins, tostring(superTracked()),
            #T.rows, T.cut or 0, (function() local n = 0 for _ in pairs(T.items) do n = n + 1 end return n end)(),
            tostring(s.folded), tostring(T.dirty), tostring(T.wowheadMenu)) .. " icons=" .. tostring(T.rows[1] and T.rows[1].iconKind)
    end
    local okChain, chainLine = pcall(chainInfo)
    lines[#lines + 1] = okChain and chainLine or ("chain: ? " .. tostring(chainLine))
    if supported() and s and s.regions then
        local ok, want = pcall(desired)
        lines[#lines + 1] = "list=" .. (ok and table.concat(want, ",") or "-") .. " watched=" .. table.concat(watched(), ",")
    end
    if panel then
        local okR, l, b, w, h = pcall(panel.GetRect, panel)
        lines[#lines + 1] = ("panel: shown=%s rect=%s fonts=%s/%s"):format(tostring(panel:IsShown()),
            okR and l and ("%d,%d %dx%d"):format(l, b, w, h) or "?", tostring(TITLE_FONT), tostring(LINE_FONT))
    end
    return lines
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", ns.Protect("tracker", function(self, event, arg1, arg2)
    if event == "PLAYER_LOGIN" then
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "QUEST_LOG_UPDATE",
                             "QUEST_WATCH_LIST_CHANGED", "QUEST_ACCEPTED", "QUEST_REMOVED", "SUPER_TRACKING_CHANGED",
                             "PLAYER_REGEN_ENABLED", "BAG_UPDATE_DELAYED" }) do
            pcall(self.RegisterEvent, self, e)
        end
        ns.After(1, "trackerStart", function()
            hookTracker()
            ns.TrackerApplyMode()
            if ns.db.trackerMode and ns.QuestieTrackerOn() then
                ns.Print("the tracker option is on, but Questie's own tracker is on too. Use 'Set up Questie' in /emberwake.")
            end
        end)
        C_Timer.NewTicker(0.5, ns.Protect("trackerTick", function()
            if not on() then
                if T.gameHidden or (panel and panel:IsShown()) then T.ApplyGame(); T.Render() end
                return
            end
            -- the game showing its tracker again (or Edit Mode closed): hidden again
            local f = _G.ObjectiveTrackerFrame
            if T.pendingGame or (type(f) == "table" and f.IsShown and f:IsShown() ~= not wantGameHidden()) then T.ApplyGame() end
            if syncAt and GetTime() >= syncAt then syncAt = nil; sync()
            else T.Render() end
        end))
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        -- after a fight: what had to wait (the game's tracker hidden, the list rearranged)
        if T.pendingGame then T.ApplyGame() end
        if T.dirty or on() then syncSoon(0) ; if on() then sync() elseif T.Render then T.Render() end end
        return
    end
    if not on() then return end
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" then
        enteredZone()
        syncSoon(0.5)
    elseif event == "QUEST_ACCEPTED" then
        local id = (type(arg2) == "number" and arg2) or arg1
        T.accepted = T.accepted or {}
        if type(id) == "number" then T.accepted[id] = GetTime() end
        syncSoon(0.2)
    elseif event == "QUEST_WATCH_LIST_CHANGED" then
        local id, added = arg1, arg2
        if type(id) == "number" and type(added) ~= "boolean" then
            -- (a client that doesn't say which way it went: look at the watch list)
            added = false
            for _, w in ipairs(watched()) do if w == id then added = true; break end end
        end
        if GetTime() > T.quietUntil and type(id) == "number" and type(added) == "boolean" then
            -- a change you (or the game) made, in the quest log: remember it
            local s = st()
            local _, byId = readLog()
            local q = byId[id]
            local justAccepted = T.accepted and T.accepted[id] and GetTime() - T.accepted[id] < 3
            if q and added then
                s.untracked[id] = nil
                -- a quest of a region that isn't listed, ticked by you: pinned. It stays (also when the
                -- list is full), listed under its region's name; the region isn't switched on. Any
                -- number; untick it to unpin it. Not: the game's own tracking of a quest you just
                -- accepted or selected, its automatic tracking, or our own tracking arriving late.
                local now = GetTime()
                local ours = T.ourAdds[id] and now - T.ourAdds[id] < 3
                local bySelecting = (T.superAt and now - T.superAt < 1.5) or superTracked() == id
                -- (2.94) also one of a listed region: it can only get here when it had been left out
                -- (no room, or untracked earlier); tracked by you it is pinned and always shown
                if not justAccepted and not ours and not bySelecting and not byHandOff(id) then
                    s.pins = type(s.pins) == "table" and s.pins or {}
                    s.pinSeq = (s.pinSeq or 0) + 1
                    s.pins[id] = s.pinSeq
                end
            elseif q and not added then
                if type(s.pins) == "table" then s.pins[id] = nil end
                if isShown(q.region) or (q.place and isShown(q.place)) then s.untracked[id] = true end
            end
        end
        syncSoon(0.1)
    elseif event == "SUPER_TRACKING_CHANGED" then
        T.superAt = GetTime()
        syncSoon(0.1)        -- another quest selected: on top with its region
    else
        syncSoon(0.1)
    end
end))
