local _, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)
local L = ns.L
local T = ns.Theme

-- The quest chains' settings: the "Quest chains" page of Emberwake's settings window (Settings\Options.lua).
-- (Up to 1.5.36 this was a window of its own.) Kept in ns.char: per character or shared by the account, as the
-- "Saved per character" switch says (Modules/Settings).
local O = EW.Options
local PAGE = "chains"

local function char() return ns.char or {} end
local function pct(label) return function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end end

local function add(section, def) if O then O.Add(PAGE, section, def) end end
local function check(section, id, label, get, set, tip)
    add(section, { kind = "check", id = "chains." .. id, label = label, tip = tip, get = get, set = set })
end
local function opacity(id, label, key, default, tip)
    add("Window", { kind = "slider", id = "chains." .. id, label = label, tip = tip, min = 0.1, max = 1, step = 0.05, fmt = pct(),
        get = function() return char()[key] or default end,
        set = function(v) if ns.char then ns.char[key] = v end end })
end

add("Quest chains", { kind = "buttons", id = "chains.open", buttons = {
    { "Open quest chains", function() ns.UI_Toggle() end, "The quest chain window (/chains)." },
} })

opacity("windowAlpha", "Opacity", "windowAlpha", 1)
opacity("fadeAlpha", "Opacity while moving", "fadeAlpha", 0.5)
opacity("fadeAlphaCombat", "Opacity in combat", "fadeAlphaCombat", 1)
check("Window", "clickThroughCombat", "Click-through in combat",
    function() return char().clickThroughCombat end, function(v) ns.char.clickThroughCombat = v or nil end)
check("Window", "clickThroughMoving", "Click-through while moving",
    function() return char().clickThroughMoving end, function(v) ns.char.clickThroughMoving = v or nil end)
check("Window", "hideDone", "Hide empty or completed categories",
    function() return char().hideDone end, function(v) ns.char.hideDone = v or nil; ns.UI_Refresh() end)
-- each view (the tree, the search, the quest log, the tracked quests, the ones to turn in) keeps its own filters; on,
-- they are one for all of them
check("Window", "sharedFilters", "Same filters in every view",
    function() return char().sharedFilters end, function(v) ns.char.sharedFilters = v or nil; ns.UI_FiltersChanged() end)
check("Window", "minimap", "Show the minimap button",
    function() return ns.Minimap_IsShown() end, function(v) ns.Minimap_SetShown(v) end,
    "Emberwake's button. Left-click: Emberwake settings. Right-click: the quest chain window.")

check("Quest log", "openWithQuestLog", "Open together with the game's quest log",
    function() return char().openWithQuestLog end, function(v) ns.char.openWithQuestLog = v or nil end)
check("Quest log", "openOnQuestLog", "Always open on the quest log view",
    function() return char().openOnQuestLog end, function(v) ns.char.openOnQuestLog = v or nil end)

-- on unless switched off: off, nothing pops up while questing (the focus window, waypoints, map markers)
check("Focus and waypoints", "helpers", "Quest helpers: waypoints and map markers",
    function() return not ns.HelpersOff() end, function(v) ns.Focus_SetHelpers(v) end)
check("Focus and waypoints", "focusAuto", "Autofocus tracked quests",
    function() return char().focusAuto end, function(v) ns.Focus_SetAuto(v) end)
-- off unless ticked: the focus follows the player, switching quests by distance as they go
check("Focus and waypoints", "focusLive", "Live focus: switch to the nearest quest as you go",
    function() return char().focusLive end, function(v) ns.Focus_SetLive(v) end)
-- on unless switched off: saved as false, since nil means "never chosen"
check("Focus and waypoints", "followBlizzardFocus", "Follow the quest selected in the game's tracker",
    function() return char().followBlizzardFocus ~= false end,
    function(v) ns.char.followBlizzardFocus = v; if v then ns.Focus_FollowBlizzard() end end)
check("Focus and waypoints", "setBlizzardFocus", "Focusing here also selects the quest in the game's tracker",
    function() return char().setBlizzardFocus ~= false end, function(v) ns.char.setBlizzardFocus = v end)
-- off unless ticked: Tab is the player's own key by default
check("Focus and waypoints", "tabTarget", "Tab targets quest creatures and turn-in NPCs first",
    function() return char().tabTarget end, function(v) ns.char.tabTarget = v or nil; ns.Focus_UpdateTargeting() end)
-- Distance units: automatic by the server's region (meters outside the US, yards in it), or one forced
add("Focus and waypoints", { kind = "choice", id = "chains.distanceUnit", label = "Distance units",
    options = { { false, "Automatic" }, { "m", "Meters" }, { "yd", "Yards" } },
    get = function() return char().distanceUnit or false end,
    set = function(v) ns.char.distanceUnit = v or nil; ns.Focus_Refresh(); ns.Search_Refresh() end,
    tip = "Automatic: meters, or yards on US servers." })

-- the game's own objective tracker: on the Quest list page, next to Emberwake's list
if O then
    O.Add("tracker", "The game's quest tracker", { kind = "check", id = "chains.hideBlizzardTracker",
        label = "Hide the game's objective tracker completely",
        tip = "Hides the game's quest tracker (and so Emberwake's quest list, which lives in it) until you switch this off.",
        get = function() return char().hideBlizzardTracker end,
        set = function(v) ns.char.hideBlizzardTracker = v or nil; ns.Tracker_Apply() end })
    O.Add("tracker", "The game's quest tracker", { kind = "check", id = "chains.questieOpensHere",
        label = "Clicking a quest in Questie's tracker opens it in the quest chains",
        get = function() return char().questieOpensHere end,
        set = function(v) ns.char.questieOpensHere = v or nil end })
end

-- As in Embolsao: decides where everything on this page is kept (Modules/Settings, ns.SetPerCharacter).
check("Saved per character", "perCharacter", "This character has its own quest chain settings",
    function() return ns.IsPerCharacter() end, function(v) ns.SetPerCharacter(v) end,
    "Off: the quest chain settings are shared by all your characters. (Emberwake's other settings are always shared.)")
check("Saved per character", "quiet", "Chat messages when the quest chains start",
    function() return not char().quiet end, function(v) ns.char.quiet = (not v) or nil end)

add("Reset", { kind = "buttons", id = "chains.reset", buttons = {
    { "Window position", function() ns.UI_ResetWindow() end, "Puts the quest chain window back in the middle of the screen." },
    { "Zoom", function() ns.UI_SetZoom(1) end, "The quest chain window's zoom back to 100%." },
    { "Filters", function()
        ns.char.filters = {} -- every view's
        ns.char.viewFilters = nil
        ns.UI_SyncFilters()
    end, "Clears the filters of every view." },
} })

function ns.Prefs_IsShown()
    return O ~= nil and O.IsShown() and O.Current() == PAGE
end

-- the gear on the quest chain window, /chains prefs, the key binding
function ns.Prefs_Toggle()
    if O then O.Toggle(PAGE) end
end
