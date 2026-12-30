# Emberwake

One addon for **World of Warcraft: Forever** (game version 1.60.1):

- **Quest markers** on the world map and minimap: yellow ! = can accept now, grey ! with a lock = not yet (the tooltip says what is missing), ? = hand-in ready, ! with a bag = starts from an item (small dots: the other places where it drops).
- **Quest list** by region, lowest level first, in the place of the game's quest tracker.
- **Quest chains**: every chain, its steps and where to go next (`/chains`).
- **Graphics and sound**: on/off switches for graphics settings the game's own options don't offer, settings against flicker, a world map tint like the minimap, and a clear bite splash while fishing.
- **Minimap ring**: the game's own round ring around OpenMap - MiniMap when its Border is set to None.
- **Drop rates**: measured drop rates of quest items next to Questie's.
- **Play time**: where your play time goes and what makes things take longer (`/playtime`).

**Settings:** one window with a tab per subject: `/emberwake`, click the minimap button, or Options > AddOns > Emberwake. The world map's round Show button also has the marker switches.

Requires [Questie](https://www.curseforge.com/wow/addons/questie). The map library its markers use (HereBeDragons by Nevcairiel) is included. Works with TomTom (waypoint arrow), OpenMap and OpenMap - MiniMap when they are installed.

## Install

With **WowUp**: Get Addons > Install from URL, paste `https://github.com/Gryphuso/Emberwake`. WowUp then keeps it up to date.

By hand: download `Emberwake-<version>.zip` from [Releases](https://github.com/Gryphuso/Emberwake/releases), and put both folders inside it (`Emberwake` and `!EmberwakeSettings`) in `World of Warcraft\_forever_\Interface\AddOns`. Restart the game.

`!EmberwakeSettings` gives the addons of this set starting settings on your first start. Settings you already have are kept.

## Development

See [DEVELOPMENT.md](DEVELOPMENT.md).

## Licence

GPL-3.0-or-later. The quest chains are based on Completao!! (GPL-3.0); the quest reward table comes from Completao's data. The places where quests start are worked out with [OpenMap](https://www.curseforge.com/wow/addons/openmap)'s outlines of the game's areas (MIT, (c) 2026 OpenMap contributors).
