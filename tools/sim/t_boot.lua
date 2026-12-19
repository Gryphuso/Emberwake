local DIR = ROOT .. "/QuestReady"
local files = QR_FILES()
LOADED = { Questie = true, TomTom = true, Completao = true }
ATLASES = { QuestNormal = true }
TomTom = { db = { profile = { worldmap = { enable = true } } }, FireMessage = function() end,
    RegisterCallback = function(owner, ev, fn) TOMTOM_CB = fn end,
    AddWaypoint = function(_, m, x, y, o) LAST_WP = { m, x, y, o.title } return { m, x, y } end, RemoveWaypoint = function() end }
local ns = LOAD_ADDON(DIR, files)
FIRE("ADDON_LOADED", "QuestReady")
FIRE("PLAYER_LOGIN")
local t0 = os.clock()
ADVANCE(30)
for _, e in ipairs(QuestReadyDB and QuestReadyDB.errors or {}) do print("  ERR", e.where, e.msg) end
for _, e in ipairs(ERRORS_THROWN) do print("  THROWN", e) end
print("ready", ns.ready, "ctx", ns.ctx ~= nil, ("%.1fs cpu"):format(os.clock() - t0))
print("indexed", #ns.allQuests, "refreshes", ns.refreshCount, "frames", ns.lastRefreshFrames, ("ms %.0f"):format(ns.lastRefreshMs or -1))
local counts = {}
for _, r in pairs(ns.ctx.cache) do if r then counts[r.state] = (counts[r.state] or 0) + 1 end end
for k, v in pairs(counts) do print("  ", k, v) end
print("errors logged", #QuestReadyDB.errors)
for _, e in ipairs(QuestReadyDB.errors) do print("  ERR", e.where, e.msg) end
for _, e in ipairs(ERRORS_THROWN) do print("  THROWN", e) end
