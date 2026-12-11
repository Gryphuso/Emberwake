-- Starting settings for this addon (from the pack author's own setup). See Pack.lua
local _, ns = ...
ns.data = ns.data or {}
ns.data["WT_PriceFaction"] = "auto"
ns.data["WT_HideWeaponSkillSwitcher"] = false
ns.data["WT_Crafting"] = {
  ["expandedProfessions"] = {
    [1] = {
      [197] = false,
    },
    [2] = {
    },
    [3] = {
      [185] = false,
    },
    [4] = {
    },
    [5] = {
    },
  },
  ["selectedProfessions"] = {
    [129] = true,
    [185] = true,
    [197] = true,
    [333] = true,
    [356] = true,
  },
  ["selectedSources"] = {
    ["crafted"] = false,
    ["drop"] = false,
    ["quest"] = true,
    ["trainer"] = true,
    ["vendor"] = true,
    ["world_object"] = false,
  },
  ["settings"] = {
    ["showMerchantsFavorRecipes"] = false,
    ["showOtherFactionRecipes"] = false,
    ["showReputationRecipes"] = false,
  },
}
