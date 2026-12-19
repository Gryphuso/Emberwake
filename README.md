# Emberwake

One addon for **World of Warcraft: Forever** (game version 1.60.1) with these parts:

- **QuestReady**: clear quest markers on the world map and minimap (yellow ! = can accept now, grey ! with a lock = not yet, and the tooltip says what is missing), plus an optional tidy quest list sorted by level and grouped by region. Settings: the world map's "Show" menu, or `/qready`.
- **ExtraGraphicSettings**: on/off switches for graphics settings the game's own options don't offer, plus settings against flicker. Options > AddOns, or `/egs`.
- **Minimap Game Ring**: the game's own round minimap ring around OpenMap - MiniMap when its Border is set to None. `/gamering`.
- **ForeverDrops**: records your kills and loot and shows the measured drop rate next to Questie's. `/fdrops`.
- **PlayTime**: tracks where your play time goes (fighting, travel, idle, deaths, errands, quests) and explains what makes things take longer. `/playtime` opens the report, `/idle` prints idle time.
- **Quest chains**: every quest chain of the game as a tree (dungeons, raids, zones, classes, professions, races, events), with requirements, where each quest starts, search, your quest log, a focused-quest window, pinned chains and waypoints, in the game's own look. `/chains`. Based on [Completao!!](https://www.curseforge.com/wow/addons/completao) by LechuckThePirate; it only runs while the Completao addon is off (Emberwake offers to switch and copies Completao's settings).

Requires [Questie](https://www.curseforge.com/wow/addons/questie). Works with TomTom, Completao, OpenMap and OpenMap - MiniMap when they are installed.

## Install

With **WowUp**: Get Addons > Install from URL, paste `https://github.com/Gryphuso/Emberwake`. WowUp then keeps it up to date.

By hand: download `Emberwake-<version>.zip` from [Releases](https://github.com/Gryphuso/Emberwake/releases), and put both folders inside it (`Emberwake` and `!EmberwakeSettings`) in `World of Warcraft\_forever_\Interface\AddOns`. Restart the game.

`!EmberwakeSettings` gives the addons of this set starting settings on your first start. Settings you already have are kept.

## Licence

GPL-3.0-or-later. The quest chains part is based on Completao!! by LechuckThePirate (GPL-3.0; its licence is in `Emberwake/Chains/LICENSE`), and QuestReady's quest reward table comes from Completao's data.
