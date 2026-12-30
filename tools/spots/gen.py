"""Makes Emberwake/Chains/Data/Forever/Generated/Spots.lua: the place inside its zone (Nijel's Point, Goldshire)
where each quest starts, for the "Starts at" line of the quest tooltip.

    python3 -I tools/spots/gen.py <OpenMap folder> <QuestieDB folder>

Run it again after the quest data changed. It reads every `start = { npc, area, x, y }` in Chains/Data and looks the
spot up in OpenMap's outlines of the game's own places (Data/Forever/Explore.lua, MIT, (c) 2026 OpenMap contributors,
made from the game's terrain). QuestieDB's area list says which map a zone is. A spot is in a place when it lies inside
its outline, inside one of the circles below (camps the outlines don't have), or at most SNAP of the map's height
outside an outline (coordinates are rounded). Anything else gets no place: the tooltip then names the zone alone.
"""
import collections, glob, os, re, sys
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DATA = os.path.join(ROOT, "Emberwake", "Chains", "Data")
SNAP = 0.006

# zone: (area id, x, y, radius) in percent of the zone's map; places without an outline, each around its known residents
CAMPS = {
    14: [(2979, 43.1, 30.2, .5), (640, 38.8, 58.6, .8)],                        # Tor'kren Farm, Shrine of the Dormant Flame
    15: [(403, 29.7, 48.1, 1), (4047, 58.6, 60.1, .5), (2158, 56.7, 87.7, .5),  # Shady Rest Inn, Nat's Landing, Emberstrife's Den
         (4010, 41.0, 75.7, 1)],                                                # Mudsprocket
    16: [(3137, 11.9, 78.0, 1.2)],                                              # Talrendis Point
    17: [(720, 68.6, 49.2, .5)],                                                # Fray Island
    28: [(3197, 43.1, 84.2, 1.2), (196, 52.1, 83.3, .5)],                       # Chillwind Camp, Uther's Tomb
    33: [(3357, 15.0, 15.2, 2.2)],                                              # Yojamba Isle
    46: [(251, 65.3, 23.2, 1.8)],                                               # Flame Crest
    47: [(3317, 78.7, 79.8, 2.7), (1881, 26.8, 48.6, .5), (348, 14.5, 43.6, 1.5)],  # Revantusk Village, Shindigger's Camp, Aerie Peak
    51: [(1446, 38.3, 27.6, 1.4), (25, 32.1, 94.7, .5)],                        # Thorium Point, Blackrock Mountain
    85: [(163, 68.2, 42.0, .5)],                                                # Gunther's Retreat
    141: [(262, 44.9, 61.6, .5), (188, 58.7, 40.5, 1.6)],                       # Ban'ethil Barrow Den, Shadowglen
    215: [(221, 44.2, 77.0, 1)],                                                # Camp Narache
    331: [(2897, 11.9, 34.5, .7), (2358, 85.7, 45.3, 1), (3319, 61.7, 83.9, .5)],  # Zoram'gar Outpost, Forest Song, Silverwing Grove
    357: [(1116, 31.2, 44.6, 2.2), (489, 89.5, 46.4, .6), (1117, 26.3, 52.3, .5)],  # Feathermoon Stronghold, Thalanaar, Ruins of Solarsal
    361: [(1997, 34.6, 52.6, .6), (1770, 38.2, 50.5, .5), (1770, 35.9, 44.4, .5)],  # Bloodvenom Post, Shadow Hold
    400: [(2240, 79.4, 76.4, 3)],                                               # Mirage Raceway
    405: [(597, 56.0, 58.0, 2.4), (597, 52.4, 53.9, 1), (2617, 60.9, 61.9, .5)],  # Ghost Walker Post, Scrabblescrew's Camp
    490: [(541, 43.9, 7.9, 2.3), (541, 41.9, 2.7, .5)],                         # Marshal's Refuge
    493: [(2362, 36.3, 41.0, 1.5)],                                             # Shrine of Remulos
    618: [(2252, 55.8, 44.0, .8)],                                              # The Ruins of Kel'Theril
    1377: [(3447, 67.2, 69.8, .5)],                                             # Ortell's Hideout
    # Questie's stand-in for the continent map: these two spots are in Blackrock Mountain
    10074: [(25, 48.9, 63.9, .1), (25, 49.1, 64.1, .1)],
}

CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
CODE = {c: i for i, c in enumerate(CHARS)}

def decode(outline):
    loops = []
    for loop in outline.split(" "):
        n = [(CODE[loop[i]] * 64 + CODE[loop[i + 1]]) / 4095 * 1.25 - 0.125 for i in range(0, len(loop), 2)]
        loops.append(list(zip(n[::2], n[1::2])))
    return loops

def read_places(path, names):
    """{ uiMapID: [(area id, name, loops)] }"""
    text = open(path, encoding="utf-8").read()
    map_of_art = {int(art): int(m) for m, art in re.findall(r"\[\d+\] = \{ (\d+), (\d+) \},", text)}
    places, current = collections.defaultdict(list), None
    for line in text.splitlines():
        m = re.match(r"\t\t\[(\d+)\] = \{$", line)
        if m: current = map_of_art[int(m[1])]
        m = re.match(r'\t\t\t\["[\d:]+"\] = \{ \d+, \{ ([\d, ]+) \}, [\d.]+, [\d.]+, "([^"]+)".*?-- (.*)$', line)
        if m:
            ids = [int(x) for x in m[1].split(",")]
            area = next((i for i in ids if names.get(i) == m[3]), ids[0]) # the piece's own name, not a place in it
            places[current].append((area, m[3], decode(m[2])))
    return places

def read_areas(path):
    maps, names = {}, {}
    for line in open(path, encoding="utf-8"):
        m = re.match(r"\s*\[(\d+)\] = (\d+),(?: -- (.*?)(?: -> .*)?)?$", line)
        if m:
            maps.setdefault(int(m[1]), int(m[2]))
            if m[3]: names.setdefault(int(m[1]), m[3].strip())
    return maps, names

def inside(loops, x, y):
    c = False
    for p in loops:
        for i in range(len(p)):
            (x1, y1), (x2, y2) = p[i - 1], p[i]
            if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1: c = not c
    return c

def distance(loops, x, y): # in map heights (a map is 1.5 times as wide as high)
    best = 9
    for p in loops:
        for i in range(len(p)):
            (x1, y1), (x2, y2) = p[i - 1], p[i]
            dx, dy, px, py = (x2 - x1) * 1.5, y2 - y1, (x - x1) * 1.5, y - y1
            t = max(0, min(1, (px * dx + py * dy) / ((dx * dx + dy * dy) or 1)))
            best = min(best, ((px - t * dx) ** 2 + (py - t * dy) ** 2) ** 0.5)
    return best

def find(places, maps, zone, x, y):
    here = places.get(maps.get(zone), [])
    for area, _, loops in here:
        if inside(loops, x / 100, y / 100): return area
    for area, cx, cy, r in CAMPS.get(zone, []):
        if (x - cx) ** 2 + (y - cy) ** 2 <= r * r: return area
    near = min(((distance(loops, x / 100, y / 100), area) for area, _, loops in here), default=(9, None))
    return near[1] if near[0] <= SNAP else None

def main(openmap, questiedb):
    maps, names = read_areas(os.path.join(questiedb, "support", "Forever", "Zones", "areaIdToUiMapId.lua"))
    places = read_places(os.path.join(openmap, "Data", "Forever", "Explore.lua"), names)
    label = dict(names)
    for list_ in places.values():
        for area, name, _ in list_: label[area] = name
    spots = set()
    for path in glob.glob(os.path.join(DATA, "**", "*.lua"), recursive=True):
        for m in re.finditer(r"\bstart = \{[^}]*?\barea = (\d+), x = ([\d.]+), y = ([\d.]+)", open(path, encoding="utf-8").read()):
            spots.add((int(m[1]), float(m[2]), float(m[3])))
    found, none = collections.defaultdict(lambda: collections.defaultdict(list)), 0
    for zone, x, y in sorted(spots):
        area = find(places, maps, zone, x, y)
        if area and area != zone: found[zone][area].append("%.1f:%.1f" % (x, y))
        else: none += 1
    out = ["-- Generated by tools/spots/gen.py; regenerate rather than edit.",
        "-- The place inside its zone where quests start: ns.START_PLACES[zone area][place area] = \"x:y x:y ...\", the spots as",
        "-- in the quests' `start`. From OpenMap's outlines of the game's places (MIT, (c) 2026 OpenMap contributors).",
        "local _, EW = ...", "local ns = EW.Chains",
        "if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\\Switch.lua)",
        "ns.START_PLACES = {"]
    for zone in sorted(found):
        out.append("    [%d] = { -- %s" % (zone, label.get(zone, "?")))
        for area in sorted(found[zone]):
            out.append('        [%d] = "%s", -- %s' % (area, " ".join(found[zone][area]), label.get(area, "?")))
        out.append("    },")
    out.append("}")
    with open(os.path.join(DATA, "Forever", "Generated", "Spots.lua"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out) + "\n")
    print("%d spots, %d with a place, %d with their zone alone" % (len(spots), len(spots) - none, none))

if __name__ == "__main__":
    main(*sys.argv[1:3])
