-- Starting settings for this addon (from the pack author's own setup). See Pack.lua
local _, ns = ...
ns.data = ns.data or {}
ns.data["QuestieConfig"] = {
  ["profiles"] = {
    ["Default"] = {
      ["ICON_EVENT"] = "Interface\\Addons\\Questie\\Icons\\event.blp",
      ["ICON_INTERACT"] = "Interface\\Addons\\Questie\\Icons\\interact.blp",
      ["ICON_LOOT"] = "Interface\\Addons\\Questie\\Icons\\loot.blp",
      ["ICON_OBJECT"] = "Interface\\Addons\\Questie\\Icons\\object.blp",
      ["ICON_SLAY"] = "Interface\\Addons\\Questie\\Icons\\slay.blp",
      ["ICON_TALK"] = "Interface\\Addons\\Questie\\Icons\\chatbubblegossipicon.blp",
      ["enableAvailable"] = false,
      ["enableAvailableItems"] = false,
      ["enableMapIcons"] = false,
      ["enableObjectives"] = false,
      ["iconTheme"] = "blizzard",
      ["migrationVersion"] = 58,
      ["minimap"] = {
        ["minimapPos"] = 6.8427879259344389,
      },
      ["questieShutUp"] = true,
      ["trackerEnabled"] = false,
      ["trackerFollowSuperTracking"] = true,
      ["trackerQuestSort"] = "proximity",
      ["trackerZoneSort"] = "proximity",
      ["tutorialRejectInBattlegroundsDone"] = false,
      ["tutorialShowRunesDone"] = false,
      ["waypointMapEnabled"] = false,
      ["waypointMinimapEnabled"] = false,
    },
  },
}
