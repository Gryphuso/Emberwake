-- Emberwake 1.5.11: QuestReady 2.90, ExtraGraphicSettings 1.1.2, Minimap Game Ring 1.2, ForeverDrops 1.0.1, PlayTime 1.1.1 and Quest chains 1.0 in one addon.
-- Each part keeps its own saved data (QuestReadyDB, ExtraGraphicSettingsDB, MinimapGameRingDB, ForeverDropsDB, EmberwakePlayTimeDB).
-- The old stand-alone addons must not run next to it: they are switched off for the next start.
local ADDON = ...
Emberwake_VERSION = "1.5.11"
local OLD = { "QuestReady", "ExtraGraphicSettings", "MinimapGameRing", "ForeverDrops" }
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    local disable = C_AddOns and C_AddOns.DisableAddOn or DisableAddOn
    local found = {}
    for _, name in ipairs(OLD) do
        local ok, a = pcall(loaded, name)
        if ok and a then
            found[#found + 1] = name
            if disable then pcall(disable, name) end
        end
    end
    if #found > 0 then
        print("|cffff9933Emberwake|r: the old addon(s) " .. table.concat(found, ", ") .. " are now part of Emberwake and have been switched off. Restart the game (or /reload), and you may delete their folders from Interface\\AddOns.")
    end
end)
