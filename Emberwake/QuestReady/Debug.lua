-- QuestReady: error log and status report
-- Every entry point of the addon runs through ns.Protect, so an error never stops the addon for
-- the rest of the session and is written to the saved variables instead ("/qready debug").

local ADDON, ns = ...

ns.VERSION = type(Emberwake_VERSION) == "string" and Emberwake_VERSION or "?"   -- one version for the whole addon (Main.lua)
ns.PREFIX = "|cffff9933Emberwake|r: "
function ns.Print(msg) print(ns.PREFIX .. tostring(msg)) end

local MAX_ERRORS = 30
local pendingErrors = {}   -- errors from before the saved variables were loaded
local seen = {}
local told = false

local function store(entry)
    local db = QuestReadyDB
    if not (db and db.errors) then pendingErrors[#pendingErrors + 1] = entry return end
    for _, e in ipairs(db.errors) do
        if e.where == entry.where and e.msg == entry.msg then
            e.count = (e.count or 1) + 1
            e.last = entry.last
            return
        end
    end
    table.insert(db.errors, entry)
    while #db.errors > MAX_ERRORS do table.remove(db.errors, 1) end
end

function ns.FlushErrors()
    for _, e in ipairs(pendingErrors) do store(e) end
    pendingErrors = {}
end

function ns.LogError(where, err, stack)
    local msg = tostring(err)
    local key = where .. "|" .. msg
    store({ where = where, msg = msg, stack = stack, version = ns.VERSION, count = 1,
            last = date and date("%Y-%m-%d %H:%M:%S") or "?" })
    if not seen[key] then
        seen[key] = true
        if not told then
            told = true
            ns.Print("ran into an error and carried on. Type |cffffffff/emberwake debug|r for details.")
        end
    end
end

local function finish(ok, ...)
    if ok then return ... end
end

-- Wraps a function: errors are logged instead of thrown.
function ns.Protect(where, fn)
    local function handler(err)
        ns.LogError(where, err, debugstack and debugstack(2, 6, 0) or nil)
    end
    return function(...)
        return finish(xpcall(fn, handler, ...))
    end
end

function ns.After(delay, where, fn)
    C_Timer.After(delay, ns.Protect(where, fn))
end

---------------------------------------------------------------------------
-- Status report
---------------------------------------------------------------------------
local function loaded(name)
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return f and f(name) and true or false
end
ns.IsLoaded = loaded

-- One line on the map updates, to catch "the map stopped updating": when the last one finished,
-- whether one is running or waiting, and whether combat holds it back.
function ns.MapUpdateInfo()
    local st = ns.RefreshState and ns.RefreshState()
    if not st then return "?" end
    local parts = {}
    parts[#parts + 1] = st.lastAt and ("last finished %.0f s ago"):format(st.lastAt) or "none finished yet"
    if st.busyFor then parts[#parts + 1] = ("running for %.0f s"):format(st.busyFor) end
    if st.waitingFor then
        if st.waitingFor >= 0 then parts[#parts + 1] = ("one waiting for %.0f s"):format(st.waitingFor)
        else parts[#parts + 1] = "one due shortly" end
    end
    if st.combat then parts[#parts + 1] = "in combat (updates wait until it ends)" end
    if not st.ready then parts[#parts + 1] = "Questie data not ready" end
    return table.concat(parts, ", ")
end

local function addonVersion(name)
    local f = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return f and f(name, "Version") or "?"
end

-- Diagnostics: which other map icons sit on top of our visible world-map markers, with their frame
-- levels and strata (a marker covered by OpenMap's townsfolk icons, 2.64/2.65). Read only: nothing is
-- changed. Only while the map is open; at most a few lines.
local function screenBox(f)
    local ok, x, y = pcall(f.GetCenter, f)
    if not ok or type(x) ~= "number" or type(y) ~= "number" then return end
    if issecretvalue and (issecretvalue(x) or issecretvalue(y)) then return end
    local okS, s = pcall(f.GetEffectiveScale, f)
    local okW, w = pcall(f.GetWidth, f)
    local okH, h = pcall(f.GetHeight, f)
    if not (okS and type(s) == "number" and okW and type(w) == "number" and okH and type(h) == "number") then return end
    return x * s, y * s, w * s, h * s
end
local function effAlpha(f)
    local ok, a = pcall(function() return f:GetEffectiveAlpha() end)
    return ok and type(a) == "number" and a or -1
end
local function describe(f)
    local name = (f.GetName and f:GetName()) or (f.GetObjectType and f:GetObjectType()) or "?"
    local tex = ""
    if f.GetRegions then
        for _, r in ipairs({ f:GetRegions() }) do
            if r.GetTexture and r.IsShown and r:IsShown() then
                local t = (r.GetAtlas and r:GetAtlas()) or r:GetTexture()
                if t then tex = tostring(t) break end
            end
        end
    end
    local p = f.GetParent and f:GetParent()
    return ("%s L%s %s a=%.2f %s parent=%s L%s"):format(tostring(name), tostring(f:GetFrameLevel()),
        tostring(f:GetFrameStrata()), effAlpha(f), tex,
        tostring(p and ((p.GetName and p:GetName()) or (p.GetObjectType and p:GetObjectType())) or "-"),
        tostring(p and p.GetFrameLevel and p:GetFrameLevel() or "-"))
end
function ns.OverlapInfo()
    local out = {}
    local map = WorldMapFrame
    if not (map and map.IsVisible and map:IsVisible()) then
        return { "map closed (open the map on the spot, then /emberwake report)" }
    end
    local sc = map.ScrollContainer
    local markers = ns.WorldMarkers and ns.WorldMarkers() or {}
    local ours = {}
    for _, f in ipairs(markers) do if f.IsVisible and f:IsVisible() then ours[#ours + 1] = f end end
    if not sc or #ours == 0 then return { ("no visible markers (%d on the map)"):format(#markers) } end
    local sx, sy, sw, sh = screenBox(sc)
    if not sx then return { "view size unknown" } end
    -- every shown frame on the map's view (canvas pins, OpenMap's icons ...), not ours, icon-sized
    local others, seen = {}, 0
    local function walk(f, depth)
        if depth > 12 or seen > 20000 then return end
        for _, c in ipairs({ f:GetChildren() }) do
            seen = seen + 1
            -- (not ours, nor the map pin holding one of ours)
            local holdsOurs = type(c.icon) == "table" and c.icon.questReady
            if not c.questReady and not holdsOurs and c.IsVisible and c:IsVisible() then
                local x, y, w, h = screenBox(c)
                if x and w > 2 and w < 80 and h > 2 and h < 80 then others[#others + 1] = { c, x, y, w, h } end
                walk(c, depth + 1)
            end
        end
    end
    pcall(walk, sc, 0)
    out[#out + 1] = ("%d markers shown, %d other icons on the view (%d frames looked at)"):format(#ours, #others, seen)
    for _, f in ipairs(ours) do
        local x, y, w = screenBox(f)
        if x and math.abs(x - sx) < sw / 2 and math.abs(y - sy) < sh / 2 then
            for _, o in ipairs(others) do
                if math.abs(o[2] - x) < (w + o[4]) / 3 and math.abs(o[3] - y) < (w + o[5]) / 3 then
                    out[#out + 1] = ("ours %s L%d %s a=%.2f holder L%s | over it? %s"):format(
                        ("map %s %.1f,%.1f"):format(tostring(f.uiMap), f.x or -1, f.y or -1), f:GetFrameLevel(), tostring(f:GetFrameStrata()),
                        effAlpha(f), tostring(f:GetParent() and f:GetParent():GetFrameLevel() or "-"), describe(o[1]))
                    if #out >= 9 then return out end
                end
            end
        end
    end
    if #out == 1 then out[#out + 1] = "no other icon on any of our markers" end
    return out
end

function ns.BuildReport()
    local r = {}
    local function add(k, v) r[#r + 1] = k .. ": " .. tostring(v) end
    local version, build, _, toc = GetBuildInfo()
    add("Emberwake", ns.VERSION)
    add("Client", ("%s (%s) interface %s, %s"):format(tostring(version), tostring(build), tostring(toc), GetLocale and GetLocale() or "?"))
    add("Character", ("level %s %s %s"):format(tostring(UnitLevel("player")), tostring(select(2, UnitRace("player"))), tostring(select(2, UnitClass("player")))))
    add("Questie", loaded("Questie") and addonVersion("Questie") or "NOT LOADED")
    add("Questie ready", ns.ready and "yes" or "no")
    add("TomTom", loaded("TomTom") and addonVersion("TomTom") or "no")
    add("Completao", loaded("Completao") and addonVersion("Completao") or "no")
    add("Quest chains", (ns.ChainsActive and ns.ChainsActive()) and "Emberwake's own" or (loaded("Completao") and "Completao's" or "none"))
    add("ForeverQuestPins", loaded("ForeverQuestPins") and addonVersion("ForeverQuestPins") or "no")
    add("Map library", ns.PinsLibInfo and ns.PinsLibInfo() or "?")
    add("Native icons", ns.NativeIconInfo and ns.NativeIconInfo() or "?")
    if ns.ready then
        local counts, total = {}, 0
        for _, res in pairs(ns.ctx and ns.ctx.cache or {}) do
            if res then counts[res.state] = (counts[res.state] or 0) + 1; total = total + 1 end
        end
        local parts = {}
        for state, n in pairs(counts) do parts[#parts + 1] = state .. "=" .. n end
        table.sort(parts)
        add("Quests indexed", #ns.allQuests)
        add("Quests shown", total .. " (" .. table.concat(parts, ", ") .. ")")
        add("Last refresh", ns.lastRefreshMs and (("%.0f ms over %d frames"):format(ns.lastRefreshMs, ns.lastRefreshFrames or 0)) or "?")
        add("Refreshes this session", ns.refreshCount or 0)
        add("Map update", ns.MapUpdateInfo and ns.MapUpdateInfo() or "?")
    end
    local ch = ns.char or {}
    local function count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
    add("Hidden by you", count(ch.hidden))
    add("Not offered (learned)", count(ch.notOffered))
    add("Offered (learned)", count(ch.offered))
    add("Hand-in amounts learned", count(QuestReadyDB and QuestReadyDB.amounts))
    add("Completao pin", ns.CompletaoPinInfo and ns.CompletaoPinInfo() or "?")
    add("Selected spot", ns.HighlightInfo and ns.HighlightInfo() or "?")
    add("OpenMap", loaded("OpenMap") and (addonVersion("OpenMap") .. "; " .. (ns.OM and ns.OM.Info and ns.OM.Info() or "?")) or "no")
    if ns.OverlapInfo then
        local ok, lines = pcall(ns.OverlapInfo)
        for _, line in ipairs(ok and lines or { "failed: " .. tostring(lines) }) do add("Map icons on ours", line) end
    end
    add("OpenMap MiniMap", loaded("OpenMap_MiniMap") and addonVersion("OpenMap_MiniMap") or "no")
    add("Upgrade check", ns.HandyInfo and ns.HandyInfo() or "?")
    for _, line in ipairs(ns.TrackerInfo and ns.TrackerInfo() or {}) do add("Tracker", line) end
    local s = {}
    for k, v in pairs(ns.db or {}) do
        if type(v) ~= "table" then s[#s + 1] = k .. "=" .. tostring(v) end
    end
    table.sort(s)
    add("Settings", table.concat(s, " "))
    add("Errors logged", QuestReadyDB and QuestReadyDB.errors and #QuestReadyDB.errors or 0)
    return r
end

function ns.DebugCommand()
    local report = ns.BuildReport()
    if QuestReadyDB then
        QuestReadyDB.report = report
        QuestReadyDB.reportTime = date and date("%Y-%m-%d %H:%M:%S") or "?"
    end
    for _, line in ipairs(report) do ns.Print(#line > 220 and (line:sub(1, 220) .. ' ...') or line) end
    local errs = QuestReadyDB and QuestReadyDB.errors or {}
    for i = math.max(1, #errs - 4), #errs do
        local e = errs[i]
        ns.Print(("|cffff5555error|r [%s] x%d: %s"):format(e.where, e.count or 1, e.msg))
    end
    ns.Print("Report saved. It is written to disk on |cffffffff/reload|r or logout (WTF\\Account\\...\\SavedVariables\\Emberwake.lua).")
end
