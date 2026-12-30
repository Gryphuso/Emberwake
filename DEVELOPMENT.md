# Working on Emberwake

This repository is the source. The `Emberwake` and `!EmberwakeSettings` folders are the addon exactly as it is
installed: nothing is generated or assembled. Change a file here, run the tests, bump the version, copy the two
folders into `Interface\AddOns`.

## Layout

```
Emberwake/
  Emberwake.toc          load order, saved variables, version
  Libs/                  shared libraries, unchanged (HereBeDragons places the markers); see its README.md
  Main.lua               loaded first after Libs: the version (Emberwake_VERSION), old stand-alone addons switched off
  Settings/Options.lua   the settings window: pages (tabs), sections, rows; every feature adds its rows here
  QuestReady/            quest markers, quest list (tracker mode), hidden quests, map Show menu, /emberwake
  Chains/                quest chains (based on Completao!!), with their own data in Chains/Data
  ExtraGraphicSettings/  graphics switches, flicker settings, world map tint, fishing sound
  MinimapGameRing/       the game's minimap ring around OpenMap - MiniMap
  ForeverDrops/          kill and loot recording, drop rates in tooltips
  PlayTime/              play time tracking and report
  Hub.lua                Options > AddOns page (a button to the settings window), the General page's About rows
  Bindings.xml           key bindings
  Media/                 marker art
!EmberwakeSettings/      starting settings for a friend's first start (Emberwake and the addons of the set)
tools/                   tests and the release zip
```

All files share one namespace (`local ADDON, EW = ...`). Parts keep their own saved variables (see the toc).

## Adding a setting

In the feature's own file, while it loads:

```lua
local ADDON, EW = ...
EW.Options.Add("map", "Look", { kind = "check", id = "myFeature", label = "Do the thing",
    tip = "What it does.", get = function() return db.thing end, set = function(on) db.thing = on end })
```

Pages: general, map, tracker, chains, graphics, sound, playtime, drops (see `O.PAGES` in Settings/Options.lua).
Row kinds: check, slider, choice, buttons, note, table, custom. A row can have `indent`, `enabled()` (greyed out when
false) and `shown()`. A new feature never gets a window of its own for its settings.

A window for something else: `EW.Options.Window(name, title, w, h, icon)`; put its contents on `.body`. Buttons, check
boxes, lists and menus come from `Chains/Modules/UI/Theme.lua` and `ns.PopupMenu`, so everything has one look.

## Rules

- Lua 5.1. Guard every game API call (pcall, type checks); values can be secret (`issecretvalue`).
- Never touch protected frames in combat. Never overwrite the game's own data or functions: `hooksecurefunc`.
- Addon texts, comments and README in English.
- Versions: every update bumps the last number (1.5.37 -> 1.5.38) in `Emberwake/Main.lua`,
  `Emberwake/Emberwake.toc` and `!EmberwakeSettings/!EmberwakeSettings.toc` (`tools/build.py` checks they match).
  The next minor version (1.6) only for a bigger update.

## Tests

```
pip install lupa
python3 -I tools/test_all.py
```

A mock WoW client (`tools/sim/mock.lua`) loads the real addon files. `tools/sim/data.lua` is Questie's Forever
quest database as Lua tables (rebuild with `tools/sim/extract.py` from QuestieDB's files); `tools/sim/questie/`
holds the two Questie files the tests need for its blacklist. One suite: `python3 -I tools/sim/run.py t_tracker.lua`.
The drop rates' tests are in `tools/drops/`, with `merge.py`, which adds up the drop data of several players.

To see a window without the game: `python3 -I tools/view/view.py tools/view/scenes/settings.lua <output folder>` draws
the real addon's windows as pictures (also `chains.lua` and `menus.lua`). The game's own art shows as simple stand-ins.

`tools/spots/gen.py` makes `Chains/Data/Forever/Generated/Spots.lua` (the place inside its zone where a quest starts).
Run it again after a change to the quests' `start` data.

Every change gets a test for its new behaviour, and all suites pass before it is handed over.

## Release

`python3 -I tools/build.py` writes `Emberwake-<version>.zip`. Merging a new version into `main` publishes a GitHub
release with that zip, after every test suite passed there (`.github/workflows/release.yml`).
