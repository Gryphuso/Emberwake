local ADDON, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)
local C_QuestLog = ns.QuestLog or C_QuestLog -- never the game's table directly (QuestLogCompat.lua)

-- Entry point of Emberwake's quest chains: events, chat messages, /chains and key bindings. Loaded last, once the
-- modules (Modules/) and the data (Data/) are in. (Emberwake: based on Completao!! by LechuckThePirate, GPL-3.0.)

function ns.Print(...)
    print("|cffff9933Emberwake|r:", ...)
end

-- Redraws the window (if open) shortly after a change, batching changes that come together.
local pending
function ns.RequestRefresh()
    if pending then return end
    pending = true
    C_Timer.After(0.2, ns.Guard("refresh", function()
        pending = false
        ns.Focus_Refresh() -- the focus window lives on its own, with or without the main window
        ns.Pin_Refresh() -- so do the pinned chains
        if ns.UI and ns.UI:IsShown() then
            ns.UI_Refresh()
        end
    end))
end

function ns.Version()
    local getMeta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    return getMeta and getMeta(ADDON, "Version") or "?"
end

-- Chat notice, like Embolsao: "Completao!! vX -- initializing..." when the addon loads and
-- "... initialization complete" once the player is in the world with the data indexed.
local function announce(text)
    if ns.char and ns.char.quiet then return end -- Preferences: chat messages turned off
    print(("|cffff9933Emberwake|r: %s -- %s"):format(ns.L["Quest Chains"], text))
end

local announcedReady = false
local function announceReady()
    if announcedReady then return end
    announcedReady = true
    local quests = 0
    for _, d in ipairs(ns.entryList) do quests = quests + #d.quests end
    announce(ns.L["initialization complete (%d quests)"]:format(quests))
end

-- What the window shows depends on the quest log (taking, progressing, abandoning and turning in quests) and
-- on the character's level (low level / too high, locked by level), so those events redraw it. Some of
-- them may not exist in every client, and registering an unknown event is an error: they are optional.
local REFRESH_EVENTS = {
    "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_DATA_LOAD_RESULT",
    "UNIT_QUEST_LOG_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_LEVEL_CHANGED", "QUEST_WATCH_LIST_CHANGED",
}
-- the level may not be updated yet when the event fires, so these redraw again a moment later
local LEVEL_EVENTS = { PLAYER_LEVEL_UP = true, PLAYER_LEVEL_CHANGED = true }

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
for _, name in ipairs(REFRESH_EVENTS) do pcall(events.RegisterEvent, events, name) end
events:SetScript("OnEvent", ns.Guard("event", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        ns.InitSettings()
        ns.Minimap_Init()
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- also fires after /reload; announced (and the welcome window shown, if new) once per UI load
        C_Timer.After(1, ns.Guard("ready", announceReady))
        -- the game shows its tracker again after a reload; the OnShow hook (BlizzardTracker.lua) covers a later show
        ns.Tracker_Apply()
        C_Timer.After(1, ns.Guard("tracker", ns.Tracker_Apply))
        ns.HookQuestieTracker()
        ns.RequestRefresh()
    else
        if event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" then ns.ForgetTrackedQuest(arg1) end
        ns.RequestRefresh()
        if LEVEL_EVENTS[event] then C_Timer.After(1, ns.RequestRefresh) end
    end
end))

local CACHE_LABELS = { titleCache = "titles", objectiveCache = "objectives", descriptionCache = "descriptions" }
local function dumpCacheStats()
    local stats, totalCount, totalBytes, locale = ns.CacheStats()
    ns.Print(ns.L["Cache (%s):"]:format(locale))
    for _, s in ipairs(stats) do
        print(ns.L["  %s: %d (%.1f KB)"]:format(ns.L[CACHE_LABELS[s.name]], s.count, s.bytes / 1024))
    end
    print(ns.L["  Total: %d (%.1f KB)"]:format(totalCount, totalBytes / 1024))
end

local function dumpQuestLog()
    ns.Print(ns.L["Quests in your log (id - title):"])
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader then
            print(ns.L["  %d - %s (level %d)"]:format(info.questID, info.title, info.level or 0))
        end
    end
end

-- The ways into the windows, called from everywhere (buttons, clicks on a quest, the other parts of Emberwake): an
-- error in one is logged and the rest goes on.
for _, name in ipairs({ "UI_Toggle", "UI_Refresh", "UI_ShowQuest", "UI_OpenQuest", "UI_EnterChain", "UI_LeaveChain",
    "UI_SetSearchMode", "UI_SetEntryView", "UI_FiltersChanged", "Detail_Show", "Detail_Toggle", "Detail_Refresh",
    "Focus_Refresh", "Focus_Set", "Pin_Refresh", "Pin_Toggle", "Prefs_Toggle", "ShowOnMap" }) do
    if type(ns[name]) == "function" then ns[name] = ns.Guard(name, ns[name]) end
end

-- Key bindings (Emberwake's Bindings.xml, section "Emberwake"); the key functions themselves are in Switch.lua, which
-- also runs while Completao is on.
ns.Toggle = function() ns.UI_Toggle() end

-- /chains (and, since Completao itself is off while these run, its old /completao and /cpl too)
SLASH_EMBERWAKECHAINS1 = "/chains"
SLASH_EMBERWAKECHAINS2 = "/questchains"
SLASH_EMBERWAKECHAINS3 = "/completao"
SLASH_EMBERWAKECHAINS4 = "/cpl"
SlashCmdList.EMBERWAKECHAINS = ns.Guard("command", function(msg)
    msg = strtrim((msg or ""):lower())
    if msg == "dump" then
        dumpQuestLog()
    elseif msg == "cache" then
        dumpCacheStats()
    elseif msg == "prefs" or msg == "options" or msg == "config" then
        ns.Prefs_Toggle()
    elseif msg == "minimap" then
        ns.Minimap_Toggle()
    elseif msg == "helpers" then
        ns.Focus_ToggleHelpers()
    elseif msg == "target" then
        ns.Focus_TargetReport()
    elseif msg == "here" then
        ns.Focus_HereReport()
    elseif msg == "completao" then
        if ns.SwitchBackToCompletao then ns.SwitchBackToCompletao() end
    elseif msg:match("^fade") then
        local percent = tonumber(msg:match("^fade%s+(%d+)"))
        if percent then ns.char.fadeAlpha = math.max(0.1, math.min(1, percent / 100)) end
        ns.Print(ns.L["Opacity while moving: %d%%"]:format(math.floor((ns.char.fadeAlpha or 0.5) * 100 + 0.5)))
    elseif msg == "" then
        ns.UI_Toggle()
    else
        ns.Print("/chains (open) | prefs | minimap | helpers | fade <10-100> | dump | cache | completao (go back to the Completao addon)")
    end
end)
