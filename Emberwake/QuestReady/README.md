# QuestReady

Quest markers for **WoW Forever** that tell apart the quests you can accept right now from
the ones that need something first, and say what that is. It runs on top of
[Questie](https://github.com/Questie/Questie) and uses its quest database.

## Markers

| Marker | Meaning |
|---|---|
| Yellow **!** | You can accept this quest now. |
| Yellow **?** | A hand-in (cloth donation, library book, ...) and you carry what it asks for. |
| **!** with a loot bag | The quest starts from an item that drops or is sold here. |
| Grey **!** with a lock | Not yet: you need a level, a reputation, a profession skill or certain items. The tooltip says which. |

Quests this character can never do (other race or class, an alternative already done) get no
marker. Neither do quests of events that aren't running.

- **Hover** a marker for the details: what is required, how many items a hand-in wants and
  how many you have, the next step towards a locked quest and where it starts.
- **Click** a marker for a waypoint (TomTom if installed, else the game's own map pin).
- **Shift-click** a marker to hide its quests. Bring them back from the map button >
  *Hidden quests*, with `/qready hidden`, or switch on *Hidden quests, faded* and Shift-click
  the faded marker.
- Mouse over a quest giver in the world for the same information.
- The spot your waypoint arrow points to is drawn larger with a blue glow. A spot without an
  icon gets a pin.

## What is shown

- Low-level (grey) quests are left out, except the ones still worth doing: class, profession,
  active holiday, reputation, repeatable, hand-in and special quests, and quests whose reward
  is a bag or an upgrade for what you wear.
- Locked quests are shown up to 3 levels above you (adjustable). Quests locked behind another
  quest are left out until they unlock (can be switched on).
- Item-drop quests are shown while they are at most 3 levels below you (adjustable).

- Special quests are tinted: your class colour for class quests, copper for profession quests,
  red-orange for dungeon and raid quests, blue for repeatable quests.

## Quest tracker (optional)

*Game's tracker: one region at a time, by level* keeps the game's own quest tracker and decides
what it tracks: the quests of the region you are in, lowest level first. It follows you from
region to region, and the button at the top of the tracker lists your regions: tick more to have
their quests listed underneath, each region under its own name. Titles are coloured by difficulty and objectives by progress. Questie's own tracker has to be off for this;
QuestReady asks. Right-click a quest in the tracker for *Copy Wowhead link*.
When a region has no quests, the tracker's bar stays, with the region button in it.
A quest the game files under a category (Cooking, Mage, Camping, ...) is also listed with the
region it is handed in, and can still be ticked by its category.

## It corrects itself

QuestReady reads what quest givers actually offer when you talk to them:

- A quest giver that doesn't offer a marked quest: the marker is hidden until you level up or
  finish a related quest. It is listed under *Hidden quests* in case you want it back sooner.
- A quest giver that offers a quest without a marker: it is marked from then on.
- A hand-in's window says how many items it wants: remembered for the tooltip.

## Commands

| Command | |
|---|---|
| `/qready` | Settings |
| `/qready hidden` | Hidden quests |
| `/qready why <questID>` | Why a quest has no marker |
| `/qready report` | Status and logged errors (include this in a bug report) |
| `/qready questie` | Set Questie up for QuestReady |
| `/qready restore` | Give the other addons their own markers back |
| `/qready refresh` | Work everything out again |

The marker types are in the map's own *Show* menu (the round button at the top right of the
map), under the game's own filters, together with the hidden quests and the settings. Click an
empty part of the map to clear the selected spot.

## Other addons

To avoid two markers per quest, QuestReady switches off Questie's *available quest* icons
once, on first use (its objective and turn-in icons stay). After that Questie's settings are
yours; *Set up Questie for QuestReady* in the settings applies them again when needed. It also
hides Forever Quest Pins' markers, Completao's bouncing map pin and Focused Quest window, and TomTom's own map and minimap
dots, each with its own checkbox. *Restore other addons* (or `/qready restore`) puts everything
back. Do that before removing QuestReady.

With [OpenMap](https://www.curseforge.com/wow/addons/openmap) (one seamless world map), the markers
of every zone are put on its map as it opens, unseen (so none has to load later), and fade in as you zoom in on a
zone (once it fills most of the window; always fully shown or not at all) or, zoomed in, as a
zone comes into view. Questie's own map icons fade in and out with them, and Leatrix Maps' points of interest (zone
crossings, spirit healers ...) are drawn with them, for the zone in the centre of the view only (learned from Leatrix
Maps the first time a zone's map is open, and kept between sessions). After a long pan, the icons round the new view are placed at once instead of waiting for OpenMap to switch the map underneath. Zoomed out to a
continent or the whole world there are none, as on the game's own map. A click on the
empty map clears the selected spot only over that spot's own zone, and a pin dropped on
OpenMap's map gets no second pin from QuestReady.

## Install

Copy the `QuestReady` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
Questie is required. TomTom, Completao, Forever Quest Pins and OpenMap are optional.

## Known limits

- Quest data comes from Questie's database: a quest it has no location for gets no marker
  until a quest giver is seen offering it.
- How many items a hand-in wants is only known for the cloth donations until you have seen
  the quest giver's window once.
- Inside instances the game restricts tooltips; the quest-giver mouseover is off there.

## Credits and licence

GPL-3.0-or-later, see `LICENSE`.
Quest data: [Questie / QuestieDB](https://github.com/Questie/QuestieDB) (GPL-3.0), read at
run time. Quest reward lists (`Rewards.lua`): from the data of
[Completao!!](https://www.curseforge.com/wow/addons/completao) by LechuckThePirate (GPL-3.0).
Map pins: HereBeDragons, as shipped with Questie.
