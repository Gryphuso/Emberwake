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

section("the settings window has every part's rows")
local O = EW.Options
local want = {
    general = { "about", "otherAddons", "troubleshooting" },
    map = { "legend", "enabled", "showAvailable", "hideTrivial", "iconSize", "mapButton", "egs.mapTint", "showMinimap", "ring.enabled", "npcTooltip" },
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

noErrors("whole addon")
check(#ERRORS_THROWN == 0, "nothing thrown: " .. table.concat(ERRORS_THROWN, " | "))
local names = {}
for k in pairs(UNKNOWN_METHODS or {}) do names[#names + 1] = k end
table.sort(names)
print("WIDGET METHODS CALLED: " .. table.concat(names, " "))
print("FAILS", FAILS)
