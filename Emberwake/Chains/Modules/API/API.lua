local _, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)

-- Public API for other addons (Fabrikao!! uses it for the "View Quest" button of a recipe that comes from a quest). A global
-- table so that an addon can use it without Completao's private namespace.
--
--   CompletaoAPI.version              the API's version (1)
--   CompletaoAPI.HasQuest(questID)    does Completao know the quest (is it in one of its trees)?
--   CompletaoAPI.ShowQuest(questID)   opens Completao's window on the quest, in its tree with its panel; false when unknown
--   CompletaoAPI.AddLocale(locales, strings)   same as the addon's own ns.AddLocale (Localization/Locale.lua): lets a
--                                      separate language-pack addon add translations without touching Completao's files

local API = { version = 1 }
API.AddLocale = ns.AddLocale

function API.HasQuest(questID)
    if type(questID) ~= "number" then return false end
    local def = ns.FindQuestDef(questID)
    return def ~= nil and ns.entries[def.entryId] ~= nil
end

function API.ShowQuest(questID)
    if not API.HasQuest(questID) then return false end
    return ns.UI_ShowQuest(questID)
end

-- (Emberwake) whether the small pin of a chosen step is on the world map now; QuestReady's part asks it
function API.PinShown()
    return false -- (no map pin of its own since 1.5.2; kept for whoever asks)
end

EmberwakeChainsAPI = API
-- Completao itself is off while this runs (Switch.lua): addons written for Completao's API get this one
if rawget(_G, "CompletaoAPI") == nil then CompletaoAPI = API end
