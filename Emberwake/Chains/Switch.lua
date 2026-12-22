local ADDON, EW = ...
-- Emberwake's quest chains next to the Completao addon. The two must not run together (same quest data, same kind of
-- windows, both setting waypoints), so the quest chains only run while Completao is off. This file always runs:
--   * Completao on: a dialog once offers to switch (copies Completao's settings, pinned chains and the progress of your
--     other characters into Emberwake, turns Completao off, reloads); "/chains switch" does the same later.
--   * Emberwake's chains on: "/chains completao" turns Completao back on (and reloads).
-- The key bindings (Bindings.xml) call into here, so they never call a missing function.
EW.Chains = EW.Chains or {}
local ns = EW.Chains

local function call(fn, ...) if type(fn) == "function" then return pcall(fn, ...) end end
local function say(msg) print("|cffff9933Emberwake|r: " .. msg) end
local function api(name) return C_AddOns and C_AddOns[name] or _G[name] end

local function completaoLoaded()
    local f = api("IsAddOnLoaded")
    if type(f) ~= "function" then return false end
    local ok, on = pcall(f, "Completao")
    return ok and on and true or false
end
ns.CompletaoLoaded = completaoLoaded
-- read once at load: the chain files skip themselves on the same check (see their first lines)
ns.waiting = completaoLoaded()

local function deepCopy(v, seen)
    if type(v) ~= "table" then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local c = {}
    seen[v] = c
    for k, x in pairs(v) do c[deepCopy(k, seen)] = deepCopy(x, seen) end
    return c
end
ns.DeepCopy = deepCopy

-- Errors in the quest chains go into Emberwake's error log (/emberwake report) and never stop the rest: event
-- handlers, timers and the ways in run through this.
function ns.Guard(where, fn)
    return EW.Protect and EW.Protect("chains " .. where, fn) or fn
end

local function reload()
    if InCombatLockdown and InCombatLockdown() then
        say("in combat: type /reload once the fight is over.")
        return
    end
    if not call(C_UI and C_UI.Reload) then call(ReloadUI) end
end

-- Copies Completao's saved settings into Emberwake's (only what Emberwake doesn't have yet, so a second switch
-- never overwrites what was changed since), turns Completao off and reloads.
function ns.SwitchFromCompletao()
    local src, srcChar = rawget(_G, "CompletaoDB"), rawget(_G, "CompletaoCharDB")
    local copied = false
    if type(src) == "table" and type(rawget(_G, "EmberwakeChainsDB")) ~= "table" then
        EmberwakeChainsDB = deepCopy(src)
        copied = true
    end
    if type(srcChar) == "table" and type(rawget(_G, "EmberwakeChainsCharDB")) ~= "table" then
        EmberwakeChainsCharDB = deepCopy(srcChar)
        copied = true
    end
    if type(EmberwakeChainsDB) == "table" then EmberwakeChainsDB.switchedFromCompletao = date and date("%Y-%m-%d %H:%M") or true end
    local disable = api("DisableAddOn")
    if type(disable) ~= "function" or not pcall(disable, "Completao") then
        say("could not turn Completao off. Turn it off in the AddOns list, then reload.")
        return false
    end
    say(copied and "your Completao settings are copied. Completao is turned off; reloading..." or "Completao is turned off; reloading...")
    reload()
    return true
end

function ns.SwitchBackToCompletao()
    local enable = api("EnableAddOn")
    if type(enable) ~= "function" or not pcall(enable, "Completao") then
        say("could not turn Completao on. Turn it on in the AddOns list, then reload.")
        return false
    end
    say("Completao is turned on again (Emberwake's quest chains wait while it runs); reloading...")
    reload()
    return true
end

-- the keys of Options > Keybindings > Emberwake
function EmberwakeChains_Toggle()
    if ns.waiting then say("Completao is still on. Type /chains switch to use Emberwake's quest chains.") return end
    call(ns.Toggle)
end
-- (the binding's name is the old one, so a key someone already set keeps working)
function EmberwakeChains_TogglePreferences()
    if EW.Options then EW.Options.Toggle() end
end
BINDING_NAME_EMBERWAKECHAINS_TOGGLE = "Quest chains (quest progress): open / close"
BINDING_NAME_EMBERWAKECHAINS_PREFS = "Emberwake settings: open / close"
_G["BINDING_NAME_CLICK EmberwakeChainsTargetButton:LeftButton"] = "Quest chains: target quest creatures and turn-in NPCs"

-- the settings window's Quest chains page, while Completao still runs
if EW.Options then
    EW.Options.Add("chains", "Quest chains", { kind = "note", id = "chains.waiting",
        text = "The Completao addon is on, so Emberwake's quest chains wait. Switch to use Emberwake's own (your Completao settings are copied over).",
        shown = function() return ns.waiting end })
    EW.Options.Add("chains", "Quest chains", { kind = "buttons", id = "chains.switch",
        buttons = { { "Switch to Emberwake's quest chains", function() ns.SwitchFromCompletao() end } },
        shown = function() return ns.waiting end })
end

if not ns.waiting then return end

-- Completao is on: only the switch is offered.
SLASH_EMBERWAKECHAINS1 = "/chains"
SLASH_EMBERWAKECHAINS2 = "/questchains"
SlashCmdList.EMBERWAKECHAINS = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "switch" then
        ns.SwitchFromCompletao()
    else
        say("Completao is on, so Emberwake's own quest chain window waits. /chains switch copies your Completao settings, turns Completao off and reloads (/chains completao goes back).")
    end
end

local ASK = "EMBERWAKE_CHAINS_SWITCH"
if type(StaticPopupDialogs) == "table" then
    StaticPopupDialogs[ASK] = {
        text = "Emberwake now has its own quest chain window (everything Completao does, in the game's own look).\n\nSwitch to it? Your Completao settings and pinned chains are copied, Completao is turned off and the interface reloads. /chains completao goes back.",
        button1 = "Switch",
        button2 = "Not now",
        OnAccept = function() ns.SwitchFromCompletao() end,
        OnCancel = function(_, _, reason)
            if reason == "clicked" then
                EmberwakeChainsAsked = true
                say("OK. Type /chains switch whenever you want to try it.")
            end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if EmberwakeChainsAsked then return end
    C_Timer.After(4, function()
        if InCombatLockdown and InCombatLockdown() then return end
        if not call(StaticPopup_Show, ASK) then
            say("Emberwake has its own quest chain window now. Type /chains switch to use it instead of Completao.")
        end
    end)
end)
