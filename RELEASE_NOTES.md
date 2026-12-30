# Emberwake 1.5.66

Includes 1.5.44 to 1.5.65.

- 1.5.66: Quest chains: every kind of information has its own color, in the tooltip and the quest details. "Starts at" is green, the dungeon line yellow, a missing requirement red; people and quest names are white, places blue, and the level has its difficulty's color. A completed quest's "Starts at" line stays gray.
- 1.5.65: Quest chains: every quest of a dungeon or raid says in its tooltip and details whether it is done inside the instance, partly inside, just outside the entrance or outside it. Maraudon's Shadowshard Fragments, for example: "Done just outside the instance, before the entrance: Maraudon". Quests that wrongly said "Done inside the instance" are corrected.
- 1.5.64: Far fewer dots for item quests: they keep a distance from each other and from the quest's icon, spread evenly over the places where the item drops.
- 1.5.63: The dots of item quests are little gold studs with a soft shadow. Restart the game after this update.
- 1.5.62: Fixed: with 1.5.61, quest icons turned into large round blobs after the map had been drawn again. The dots of item quests are smaller.
- 1.5.61: Map: a quest that starts from an item has one icon per zone, on the drop spot closest to the middle of them all, and small dots on the other places where the item drops (before: up to six icons). The dots have the same tooltip and clicks. On the minimap too.
- 1.5.60: Quest chains: the tooltip of every quest says who starts it and where, down to the place inside the zone where it is known ("Starts at: Captain Pentigast, Nijel's Point, Desolace"). The line is green, and gray once the quest is done. Dungeon quests keep "Done inside the instance". The outlines of the places come from OpenMap (MIT). Restart the game after this update.
- 1.5.59: Quest chains: a quest that belongs to an event (Lunar Festival, Hallow's End, Love is in the Air, Midsummer, Harvest Festival, Children's Week, Winter Veil, Darkmoon Faire) is grey and says "Not available now" while its event isn't running, with the next dates in its tooltip. When the event starts it becomes available by itself. Dates come from WoW Forever's own calendar data.
- 1.5.58: Quest chains: "Only one can be done" no longer shows for a quest whose other version is for the other faction, another race or another class (such as Maraudon's Shadowshard Fragments), nor where taking the quest doesn't cost you the other one. Where only the quest itself can be lost, it now says which quest to take it before.
- 1.5.57: With OpenMap's dungeon map switched off, opening the map inside a dungeon shows Leatrix Maps' dungeon map again instead of the world map (needs "Show dungeon maps" on in Leatrix Maps).
- 1.5.56: Quest details name the dungeon an objective is done in, also for quests that go to several dungeons (such as the paladin's Materials of Significance), and the waypoint goes to that dungeon's entrance.
- 1.5.55: The map library that places the quest markers (HereBeDragons) is now part of Emberwake. Markers no longer need TomTom; without it you only miss its waypoint arrow. Restart the game after this update.
- 1.5.54: Quest chain window: the minimize line, the gear and the alts picture sit exactly in the middle of their buttons, and the line is bigger.
- 1.5.53: The design of every menu gone over.
  - Settings: the same window as the quest chains, wider, a title per page, every control in one column, short explanations under the marker types, drop-down lists for choices, equal buttons, commands in a table, a scroll bar only where needed.
  - Play time report: the main figures on top, bars, and tables with columns instead of one long text.
  - Quest tables: every column lines up, an arrow at the column it is sorted by, level (with + elite, D dungeon, R repeatable) in its own column, steps under their quest's name, the number of quests under the table.
  - Quest details: steps with their marks in front and long ones indented, level and ID on one line.
  - Quest cards, zone list, filters menu, legend, toolbar icons, pinned chains, hidden quests, the map menu and the right-click menu tidied up in the same bronze look. Menus say what they are about and tick what is chosen.
- 1.5.52: A clean-up of the whole addon.
  - Quest list: your regions, pinned and hidden quests stay yours when the game's realm name is empty or changes.
  - Quest list: buildings (Lakeshire Town Hall, an inn) count as the region they stand in and are out of the "Visited, no quests" menu.
  - Settings: "All tweaks on" and "Restore other addons" ask for a second click. "Leave these two to the game" lets go of the sharpening and frame rate sliders; a change in the game's own options does too.
  - Play time report: waits before handing in are no longer added up as lost time, and time after a mailbox or vendor window whose closing was missed no longer counts as mailbox or vendor.
  - Errors in every part go into the report (/emberwake report).
  - Drop rates: kills older than two weeks are added up per mob, so the saved file stays small. No rate changes.
  - Unused code, files and translations removed; the quest chain window's code split up. It looks and works the same.
- 1.5.51: Bosses on OpenMap's dungeon maps, for dungeons where OpenMap has no boss places (Scarlet Monastery, Stockade, Scholomance, Ragefire Chasm and most of WoW Forever's own). In Forever's own dungeons the places are approximate. Classic places: ForeverDungeonMap by kiszeldaniel (GPL-3.0) / CMaNGOS classic-db.
- 1.5.50: "Aeonas's Secret Refuge" no longer requires "Aeonas the Vindicated" (1.5.45 was wrong).
- 1.5.49: The new raids list their missing quests: Hyjal Summit has the druid quests to the Wild King ("The Darkness Below", "The Wild King Must Die"), Barrow Deeps has the Unsullied Owl Statuette (for The Watchers).
- 1.5.48: Quest list, "Regions and categories" menu: visited regions without quests are in a submenu "Visited, no quests (n)".
- 1.5.47: A mob that drops an item leading to a quest you can take says so in its tooltip.
- 1.5.46: Paladins get drop markers on the Burning Blade mobs in Desolace that drop the Torn Letter (The Broken Hammer).
- 1.5.45: "Aeonas's Secret Refuge" (paladin) now requires "Aeonas the Vindicated" in the quest chains.
- 1.5.44: Quests of the town of Dalaran are no longer listed as Dalaran dungeon quests.
- Built on 1.5.43 (shorter quest list objectives).

Install: unzip into `Interface/AddOns` (two folders: `Emberwake` and `!EmberwakeSettings`), then restart the game.
