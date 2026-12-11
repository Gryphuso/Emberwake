-- Starting settings for this addon (from the pack author's own setup). See Pack.lua
local _, ns = ...
ns.data = ns.data or {}
ns.data["TomTomDB"] = {
  ["profiles"] = {
    ["Default"] = {
      ["arrow"] = {
        ["enable"] = false,
        ["position"] = {
          [1] = "CENTER",
          [3] = "CENTER",
          [4] = 0,
          [5] = 0,
        },
      },
      ["block"] = {
        ["enable"] = false,
        ["position"] = {
          [1] = "CENTER",
          [3] = "CENTER",
          [4] = 0,
          [5] = -100,
        },
      },
      ["minimap"] = {
        ["enable"] = false,
      },
      ["paste"] = {
        ["button"] = {
          ["showInCompartment"] = true,
        },
      },
      ["worldmap"] = {
        ["enable"] = false,
      },
    },
  },
}
