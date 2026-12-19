-- Emberwake: quest markers and a quest list (QuestReady\), quest chains (Chains\), graphics and sound switches
-- (ExtraGraphicSettings\), the minimap ring (MinimapGameRing\), drop rates (ForeverDrops\) and a play time report
-- (PlayTime\), with one settings window for all of it (Settings\Options.lua). Loaded first.
-- Each part keeps its own saved data (see Emberwake.toc's SavedVariables).
local ADDON, EW = ...
Emberwake_VERSION = "1.5.39"   -- the one version number (also in Emberwake.toc and !EmberwakeSettings.toc)

-- Parts that used to be addons of their own. When one of those old addons is still installed and on, the part
-- stands aside for this session (both at once would draw everything twice), and the old addon is switched off
-- for the next start.
local OLD = { "QuestReady", "ExtraGraphicSettings", "MinimapGameRing", "ForeverDrops" }
local function loaded(name)
    local f = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if type(f) ~= "function" then return false end
    local ok, on = pcall(f, name)
    return ok and on and true or false
end
function EW.OldAddonLoaded(name) return loaded(name) end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    local disable = C_AddOns and C_AddOns.DisableAddOn or DisableAddOn
    local found = {}
    for _, name in ipairs(OLD) do
        if loaded(name) then
            found[#found + 1] = name
            if disable then pcall(disable, name) end
        end
    end
    if #found > 0 then
        print("|cffff9933Emberwake|r: the old addon(s) " .. table.concat(found, ", ") .. " are now part of Emberwake and have been switched off. Restart the game (or /reload), and you may delete their folders from Interface\\AddOns.")
    end
end)
