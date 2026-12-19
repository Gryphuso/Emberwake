-- Emberwake
-- Comes with Emberwake: gives the addons of the set starting settings on a first start.
--
-- Starting settings: the files in Settings\ hold the pack author's settings for each addon of
-- the pack. This addon loads before the others (its name starts with "!"). For an addon it has
-- not handled before, it puts those settings where the addon expects its saved settings. If you
-- already have saved settings for that addon, the game loads yours over them, so yours are kept.
-- Each addon is handled once only (remembered in EmberwakeSettingsDone), so a later change you
-- make is never undone, also not after an update of the pack. An addon added to a later version
-- of the pack gets its starting settings on the first start after that update.
local ADDON, ns = ...

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    if type(EmberwakeSettingsDone) ~= "table" then EmberwakeSettingsDone = {} end
    local done, applied = EmberwakeSettingsDone, 0
    for global, value in pairs(ns.data or {}) do
        if type(global) == "string" and not done[global] then
            if _G[global] == nil then
                _G[global] = value
                applied = applied + 1
            end
            done[global] = true
        end
    end
    ns.data = nil
    if applied > 0 then
        print("|cffff9933Emberwake|r: starting settings applied. Addons you had already set up keep your own settings.")
    end
end)
