-- the QuestReady part of the Emberwake addon (ROOT is set by run.py), files in the order of Emberwake.toc
DIR = ROOT .. "/QuestReady"
FILES = QR_FILES()
-- the addon's version, as Main.lua sets it before the quest part loads
for line in io.lines(ROOT .. "/Emberwake.toc") do
    local v = line:match("^## Version: *([%d%.]+)")
    if v then TOC_VERSION = v end
end
FAILS = 0
function check(cond, msg) if not cond then FAILS = FAILS + 1; print("  FAIL: " .. msg) end return cond end
function boot(p, keepDB)
    local saved = keepDB and QuestReadyDB
    RESET()
    QuestReadyDB = saved or nil
    for k, v in pairs({ level = 10, race = "Human", class = "MAGE", faction = "Alliance", map = 12, x = 0.42, y = 0.66,
        profs = {}, items = {}, shift = false, combat = false }) do PLAYER[k] = v end
    for k, v in pairs(p or {}) do PLAYER[k] = v end
    LOADED = { Questie = true, TomTom = true, Completao = true }
    ATLASES = { QuestNormal = true, QuestTurnin = true }
    REP_OK = true
    TomTom = { db = { profile = { worldmap = { enable = true }, minimap = { enable = true } } }, FireMessage = function() end,
        RegisterCallback = function(owner, ev, fn) TOMTOM_CB = fn end,
        AddWaypoint = function(_, m, x, y, o) LAST_WP = { m = m, x = x, y = y, title = o.title } return { m, x, y } end,
        RemoveWaypoint = function() end }
    Emberwake_VERSION = TOC_VERSION
    local ns = LOAD_ADDON(DIR, FILES)
    FIRE("ADDON_LOADED", "QuestReady")
    FIRE("PLAYER_LOGIN")
    ADVANCE(8)
    assert(ns.ready and ns.ctx, "addon did not get ready")
    return ns
end
function refresh(ns) ns.ScheduleRefresh(0); ADVANCE(3) end
function counts(ns)
    local c = { available = 0, locked = 0, handin = 0, handinMissing = 0, drop = 0 }
    for _, r in pairs(ns.ctx.cache) do if r then c[r.state] = c[r.state] + 1 end end
    return c
end
function noErrors(label)
    local n = #QuestReadyDB.errors + #ERRORS_THROWN
    if n > 0 then
        FAILS = FAILS + 1
        print("  FAIL: errors in " .. label)
        for _, e in ipairs(QuestReadyDB.errors) do print("     ", e.where, e.msg) end
        for _, e in ipairs(ERRORS_THROWN) do print("     thrown", e) end
        QuestReadyDB.errors = {}; ERRORS_THROWN = {}
    end
end
function state(ns, q) local r = ns.ctx.cache[q]; return r and r.state or nil end
