-- The whole Emberwake addon at once: every file of Emberwake.toc in its order, in one namespace, as the game loads
-- it. Checks that all parts load together without errors and that the settings window has every part's rows.
dofile(SIM .. "/lib.lua")
local function section(t) print("== " .. t) end

local function allFiles()
    local files = {}
    for line in io.lines(ROOT .. "/Emberwake.toc") do
        line = line:gsub("\r", "")
        if line:match("%.lua$") then files[#files + 1] = (line:gsub("\\", "/")) end
    end
    return files
end

section("every file of the toc exists and compiles (Lua 5.1)")
local files = allFiles()
local missing, bad = {}, {}
for _, f in ipairs(files) do
    local fh = io.open(ROOT .. "/" .. f)
    if not fh then missing[#missing + 1] = f else
        local ok, err = loadstring(fh:read("*a"), f)
        fh:close()
        if not ok then bad[#bad + 1] = f .. ": " .. tostring(err) end
    end
end
check(#missing == 0, "missing: " .. table.concat(missing, ", "))
check(#bad == 0, "do not compile: " .. table.concat(bad, " | "))

section("all parts load together")
RESET()
for k, v in pairs({ level = 20, race = "Human", class = "MAGE", faction = "Alliance", map = 12, x = 0.42, y = 0.66,
    profs = {}, items = {}, shift = false, combat = false }) do PLAYER[k] = v end
LOADED = { Questie = true }
ATLASES = { QuestNormal = true, QuestTurnin = true }
REP_OK = true
-- (1.5.38) saved from before: the quest chain window opened together with the quest log
EmberwakeChainsCharDB = { openWithQuestLog = true, perCharacter = true }
EmberwakeChainsDB = { shared = { openWithQuestLog = true } }
local EW = {}
local failed = {}
for _, f in ipairs(files) do
    local chunk = assert(loadfile(ROOT .. "/" .. f))
    local ok, err = pcall(chunk, "Emberwake", EW)
    if not ok then failed[#failed + 1] = f .. ": " .. tostring(err) end
end
check(#failed == 0, "load errors: " .. table.concat(failed, " | "))
FIRE("ADDON_LOADED", "Emberwake")
FIRE("PLAYER_LOGIN")
ADVANCE(8)
check(EW.ready, "the quest part got ready")
check(Emberwake_VERSION and Emberwake_VERSION == EW.VERSION, "one version for the whole addon (the quest part has none of its own)")
local toc = io.open(ROOT .. "/Emberwake.toc"):read("*a")
check(toc:find("## Version: " .. Emberwake_VERSION:gsub("%.", "%%."), 1) ~= nil, "Emberwake.toc and Main.lua have the same version")

section("(1.5.60) a chain quest without a start of its own gets it from the quest markers")
do
    local without, filled, shown = 0, 0, {}
    for _, e in ipairs(EW.Chains.entryList) do
        for _, q in ipairs(e.quests) do
            if not q.start and not q.giver then
                without = without + 1
                local text = EW.Chains.QuestStartText(q)
                if text then filled = filled + 1 if #shown < 6 then shown[#shown + 1] = q.name .. ": " .. text end end
            end
        end
    end
    print(("  %d without, %d of them filled in (%s)"):format(without, filled, table.concat(shown, " | ")))
    check(filled > 0, "some are filled in")
end

section("(1.5.38) the quest chains no longer open with the quest log; a key and a tracker button open them")
check(EmberwakeChainsCharDB.openWithQuestLog == nil and EmberwakeChainsDB.shared.openWithQuestLog == nil, "opening together with the quest log (L) is switched off once")
EmberwakeChainsCharDB.openWithQuestLog = true
EW.Chains.InitSettings()
check(EmberwakeChainsCharDB.openWithQuestLog == true, "only once: switched on again on the settings page, it stays on")
EmberwakeChainsCharDB.openWithQuestLog = nil
check(BINDING_NAME_EMBERWAKECHAINS_TOGGLE:find("Quest chains", 1, true) and type(EmberwakeChains_Toggle) == "function", "a key binding for the quest chain window")
-- (the chain window itself is tested in tools/chains; here: does each way in reach it?
-- This mock can't build that window, so the toggle is counted instead.)
local realToggle, toggles = EW.Chains.UI_Toggle, 0
EW.Chains.UI_Toggle = function() toggles = toggles + 1 end
EmberwakeChains_Toggle()
check(toggles == 1, "the key opens or closes the quest chain window")
EW.db.trackerMode = true; EW.SettingChanged("trackerMode"); ADVANCE(2)
local book = rawget(_G, "QuestReadyTrackerChainsButton")
if check(book ~= nil and book:IsShown(), "the quest list's bar has the quest chains book") then
    book:Click()
    check(toggles == 2, "a click on it opens the quest chain window")
end
EW.db.trackerMode = false; EW.SettingChanged("trackerMode"); ADVANCE(2)

local mm = rawget(_G, "EmberwakeChainsMinimapButton")
if check(mm ~= nil, "the minimap button exists") then
    if EW.Options.IsShown() then EW.Options.Toggle() end
    mm:Click("LeftButton")
    check(EW.Options.IsShown(), "a left-click on the minimap button opens the Emberwake settings")
    mm:Click("LeftButton")
    check(not EW.Options.IsShown(), "a second left-click closes them")
    local before = toggles
    mm:Click("RightButton")
    check(toggles == before + 1 and not EW.Options.IsShown(), "a right-click opens the quest chain window")
end
EW.Chains.UI_Toggle = realToggle

section("the settings window has every part's rows")
local O = EW.Options
local want = {
    general = { "about", "commands", "otherAddons", "troubleshooting" },
    map = { "enabled", "showAvailable", "hideTrivial", "iconSize", "mapButton", "egs.mapTint", "showMinimap", "ring.enabled", "npcTooltip" },
    tracker = { "trackerMode", "trackerMaxRegions", "chains.hideBlizzardTracker" },
    chains = { "chains.open", "chains.windowAlpha", "chains.focusLive", "chains.distanceUnit", "chains.perCharacter", "chains.reset", "hideCompletaoFocus" },
    graphics = { "egs.all", "egs.ResampleSharpness", "egs.vsync", "egs.groundEffectDensity" },
    sound = { "egs.fishLoud", "egs.fishVolume", "egs.Sound_NumChannels" },
    playtime = { "pt.buttons", "pt.idleAfter", "pt.wanderAfter", "pt.reset" },
    drops = { "fd.tooltip", "fd.buttons" },
}
for _, p in ipairs(O.PAGES) do
    O.Open(p.id)
    check(O.Current() == p.id, "page " .. p.id .. " opens")
    for _, id in ipairs(want[p.id] or {}) do
        local r = O.Find(id)
        check(r ~= nil and r.def.page == p.id, p.id .. " page has " .. id)
    end
    -- rows don't overlap: each shown row starts below the previous one
    local lastY
    for _, it in ipairs(p.items) do
        if it.frame:IsShown() then
            local _, _, _, _, y = it.frame:GetPoint(1)
            if lastY then check(y < lastY, p.id .. ": rows go down the page") end
            lastY = y
        end
    end
end
-- (1.5.53) the menus' new shape
do
    O.Open("general")
    local cmds = O.Find("commands")
    check(cmds and cmds.def.kind == "table", "the commands are a two-column table")
    O.Open("map")
    local r = O.Find("showLocked")
    check(r and r.icon and r.desc and r.desc._text == r.def.desc, "a marker row has its marker in front and what it means under it")
    local n = 0
    local w = O.Window("EmberwakeTestWindow", "Test", 300, 200)
    for _, name in ipairs(UISpecialFrames) do if name == "EmberwakeTestWindow" then n = n + 1 end end
    check(w.body and w.title._text == "Test" and not w:IsShown() and n == 1, "a window of the shared kind: a body, its title, closed at first, Escape closes it")
    w:Show(); w.closeButton:Click()
    check(not w:IsShown(), "its close button closes it")
    local cb = CreateFrame("CheckButton", nil, UIParent)
    EW.Chains.Theme.StyleCheck(cb, 16)
    check(cb.ewBox, "a check box gets the bronze box")
end
-- the chains' page has its sections in order: what you open first, then the window, then focus
local chains
for _, p in ipairs(O.PAGES) do if p.id == "chains" then chains = p end end
check(chains.items[1].frame and chains.items[1].isHeading, "a page starts with a heading")

section("ways in")
SlashCmdList.EXTRAGRAPHICSETTINGS("")
check(O.IsShown() and O.Current() == "graphics", "/egs: the Graphics page")
SlashCmdList.EXTRAGRAPHICSETTINGS("")
check(not O.IsShown(), "/egs again closes it")
SlashCmdList.EMBERWAKECHAINS("prefs")
check(O.IsShown() and O.Current() == "chains", "/chains prefs: the Quest chains page")
O.Frame():Hide()
EmberwakeChains_TogglePreferences()
check(O.IsShown(), "the key binding opens the settings")
O.Frame():Hide()
Emberwake_OpenOptions()
check(O.IsShown(), "the button on the Options > AddOns page opens the settings")
O.Frame():Hide()

section("one chat colour for every part")
local printed = {}
local was = print
print = function(...) printed[#printed + 1] = table.concat({ tostringall and tostringall(...) or tostring((...)) }, " ") end
SlashCmdList.FOREVERDROPS("")
SlashCmdList.MINIMAPGAMERING(""); SlashCmdList.MINIMAPGAMERING("")
SlashCmdList.EMBERWAKEPLAYTIME("help")
SlashCmdList.QUESTREADY("help")
print = was
local odd = {}
for _, l in ipairs(printed) do if not l:find("^|cffff9933Emberwake|r: ") then odd[#odd + 1] = l end end
check(#printed >= 4 and #odd == 0, "every chat line starts with the same orange 'Emberwake:' (" .. table.concat(odd, " | ") .. ")")

section("(1.5.52) buttons that change a lot ask first; every part logs its errors")
do
    O.Open("general")
    local row = O.Find("otherAddons")
    local real, restored = EW.RestoreOtherAddons, 0
    EW.RestoreOtherAddons = function() restored = restored + 1 end
    local b = row.buttons[2]
    b:Click(); check(restored == 0, "Restore other addons: the first click only asks")
    O.Open("map"); O.Open("general")
    b:Click(); b:Click()
    check(restored == 1, "the second click does it")
    EW.RestoreOtherAddons = real
    local tipText = O.Find("chains.hideBlizzardTracker") or (O.Open("tracker") or O.Find("chains.hideBlizzardTracker"))
    check(not tipText.def.tip:find("and so Emberwake", 1, true), "hiding the game's tracker doesn't claim to hide Emberwake's list")
    noErrors("before")
    local function logged(where)
        local hit
        for i = #QuestReadyDB.errors, 1, -1 do
            if QuestReadyDB.errors[i].where:find(where, 1, true) then hit = true; table.remove(QuestReadyDB.errors, i) end
        end
        return hit
    end
    -- settings
    local def = O.Find("enabled").def
    local get = def.get
    def.get = function() error("boom") end
    O.Open("map"); def.get = get; O.Refresh()
    check(logged("settings"), "an error in a setting is logged")
    -- quest chains
    EW.Chains.Guard("test", function() error("boom") end)()
    check(logged("chains test"), "an error in the quest chains is logged")
    -- play time (drop rates: tools/drops)
    local realOpen = EmberwakePlayTime.S.open
    EmberwakePlayTime.S.open = nil
    ADVANCE(3); EmberwakePlayTime.S.open = realOpen
    check(logged("play time"), "an error in the play time clock is logged")
end

noErrors("whole addon")
check(#ERRORS_THROWN == 0, "nothing thrown: " .. table.concat(ERRORS_THROWN, " | "))
local names = {}
for k in pairs(UNKNOWN_METHODS or {}) do names[#names + 1] = k end
table.sort(names)
print("WIDGET METHODS CALLED: " .. table.concat(names, " "))
print("FAILS", FAILS)
