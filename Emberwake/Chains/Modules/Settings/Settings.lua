local _, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)

-- Settings per character or for the whole account, as in Embolsao ("Character specific preferences").
-- These keys are read from and written to the active store: the character's (EmberwakeChainsCharDB) or the
-- account's shared one (EmberwakeChainsDB.shared). The rest of ns.char (selected entry, open section) always
-- belongs to the character. The rest of the addon uses ns.char without knowing which one is behind it.
local SWITCHABLE = {
    windowAlpha = true, fadeAlpha = true, fadeAlphaCombat = true, quiet = true, minimap = true, zoom = true, window = true,
    filters = true, viewFilters = true, sharedFilters = true, distanceUnit = true,
    openWithQuestLog = true, openOnQuestLog = true, clickThroughCombat = true, clickThroughMoving = true,
    sideCollapsed = true, focusWindow = true, focusLocked = true, focusAuto = true, focusLive = true, followBlizzardFocus = true,
    setBlizzardFocus = true, hideDone = true, hideBlizzardTracker = true, tabTarget = true, helpersOff = true, consolidateAlts = true,
}

local function deepCopy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for k, v in pairs(value) do copy[k] = deepCopy(v) end
    return copy
end

local function activeStore()
    return EmberwakeChainsCharDB.perCharacter and EmberwakeChainsCharDB or EmberwakeChainsDB.shared
end

-- On load (ADDON_LOADED): prepares the saved variables and ns.db / ns.char.
function ns.InitSettings()
    EmberwakeChainsDB = EmberwakeChainsDB or {}
    EmberwakeChainsCharDB = EmberwakeChainsCharDB or {}
    ns.db = EmberwakeChainsDB
    ns.db.descriptions = nil -- texts saved by a development version; no longer saved
    -- version the welcome window's "Don't show this again" was ticked for; account-wide, like Embolsao's
    EmberwakeChainsDB.welcomeDismissedVersion = EmberwakeChainsDB.welcomeDismissedVersion or ""
    -- the first time, the shared settings come from the character that first uses them
    if not EmberwakeChainsDB.shared then
        EmberwakeChainsDB.shared = {}
        for key in pairs(SWITCHABLE) do EmberwakeChainsDB.shared[key] = deepCopy(EmberwakeChainsCharDB[key]) end
    end
    -- per character by default (as before); a new one starts with a copy of the shared ones
    if EmberwakeChainsCharDB.perCharacter == nil then
        for key in pairs(SWITCHABLE) do
            if EmberwakeChainsCharDB[key] == nil then EmberwakeChainsCharDB[key] = deepCopy(EmberwakeChainsDB.shared[key]) end
        end
        EmberwakeChainsCharDB.perCharacter = true
    end
    -- (1.5.37, Sven) the window no longer opens together with the game's quest log (L): switched off once, for
    -- every character and the shared settings; it can be switched on again on the Quest chains page
    if not EmberwakeChainsCharDB.ewQuestLogOff then
        EmberwakeChainsCharDB.openWithQuestLog = nil
        EmberwakeChainsCharDB.ewQuestLogOff = true
    end
    if not EmberwakeChainsDB.shared.ewQuestLogOff then
        EmberwakeChainsDB.shared.openWithQuestLog = nil
        EmberwakeChainsDB.shared.ewQuestLogOff = true
    end
    ns.char = setmetatable({}, {
        __index = function(_, key)
            if SWITCHABLE[key] then return activeStore()[key] end
            return EmberwakeChainsCharDB[key]
        end,
        __newindex = function(_, key, value)
            if SWITCHABLE[key] then activeStore()[key] = value else EmberwakeChainsCharDB[key] = value end
        end,
    })
    ns.char.filters = ns.char.filters or {}
end

function ns.IsPerCharacter()
    return EmberwakeChainsCharDB.perCharacter and true or false
end

-- Switching to per character copies the shared settings, so the change isn't noticed; switching back to
-- shared leaves the character's copy saved, unused. Then whatever is in the new store is applied.
function ns.SetPerCharacter(enabled)
    enabled = enabled and true or false
    if enabled == ns.IsPerCharacter() then return end
    if enabled then
        for key in pairs(SWITCHABLE) do EmberwakeChainsCharDB[key] = deepCopy(EmberwakeChainsDB.shared[key]) end
    end
    EmberwakeChainsCharDB.perCharacter = enabled
    ns.char.filters = ns.char.filters or {}
    ns.Minimap_Init()
    ns.UI_ApplySettings()
end
