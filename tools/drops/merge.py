#!/usr/bin/env python3
"""Merge ForeverDrops save files from several players.

Usage:  python3 -I merge.py OUTDIR file1.lua [file2.lua | folder ...]

Every input is a WTF/Account/<account>/SavedVariables/Emberwake.lua (any file name, any
folder: folders are searched for *.lua files that contain ForeverDropsDB).
The same kill seen by several group members is counted once (matched by the mob's spawn ID).
Kills older than two weeks come added up per mob (Core.lua, "Condensed kills"): those can't be matched any more, so a
group kill in two players' files counts twice there. That weighs it double, but doesn't shift the rate.
Writes to OUTDIR:
  Shared.lua   - merged counts to bundle into the addon (replaces ForeverDrops/Shared.lua)
  report.md    - readable drop rates per mob
  drops.csv    - every mob/item pair with counts
  files.csv    - which files (install IDs, characters) went in
"""
import csv
import datetime
import os
import re
import sys


# ---------------------------------------------------------------- Lua SavedVariables reader
class LuaReader:
    def __init__(self, text):
        self.s = text
        self.i = 0

    def ws(self):
        s, n = self.s, len(self.s)
        while self.i < n:
            c = s[self.i]
            if c in " \t\r\n,;":
                self.i += 1
            elif s.startswith("--", self.i):
                j = s.find("\n", self.i)
                self.i = n if j < 0 else j + 1
            else:
                break

    def value(self):
        self.ws()
        s = self.s
        c = s[self.i]
        if c == "{":
            return self.table()
        if c in "\"'":
            return self.string()
        m = re.compile(r"-?(0x[0-9a-fA-F]+|\d+\.?\d*(e[-+]?\d+)?|\.\d+)").match(s, self.i)
        if m:
            self.i = m.end()
            t = m.group(0)
            if "x" in t:
                return int(t, 16)
            return float(t) if any(ch in t for ch in ".eE") else int(t)
        for word, v in (("true", True), ("false", False), ("nil", None)):
            if s.startswith(word, self.i):
                self.i += len(word)
                return v
        raise ValueError("unexpected %r at %d" % (s[self.i:self.i + 20], self.i))

    def string(self):
        q = self.s[self.i]
        self.i += 1
        out = []
        s = self.s
        while True:
            c = s[self.i]
            if c == q:
                self.i += 1
                return "".join(out)
            if c == "\\":
                self.i += 1
                e = s[self.i]
                if e.isdigit():
                    m = re.compile(r"\d{1,3}").match(s, self.i)
                    out.append(chr(int(m.group(0))))
                    self.i = m.end()
                    continue
                out.append({"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"', "'": "'", "\n": "\n"}.get(e, e))
                self.i += 1
            else:
                out.append(c)
                self.i += 1

    def table(self):
        self.i += 1
        t = {}
        n = 1
        while True:
            self.ws()
            if self.s[self.i] == "}":
                self.i += 1
                return t
            if self.s[self.i] == "[":
                self.i += 1
                k = self.value()
                self.ws()
                assert self.s[self.i] == "]"
                self.i += 1
                self.ws()
                assert self.s[self.i] == "="
                self.i += 1
                t[k] = self.value()
            else:
                m = re.compile(r"([A-Za-z_]\w*)\s*=").match(self.s, self.i)
                if m:
                    self.i = m.end()
                    t[m.group(1)] = self.value()
                else:
                    t[n] = self.value()
                    n += 1


def read_db(path):
    text = open(path, encoding="utf-8", errors="replace").read()
    m = re.search(r"^ForeverDropsDB\s*=\s*", text, re.M)
    if not m:
        return None
    r = LuaReader(text)
    r.i = m.end()
    return r.value()


def lst(t):
    """Lua array (dict with 1..n keys) -> python list."""
    if isinstance(t, list):
        return t
    if not isinstance(t, dict):
        return []
    return [t[k] for k in sorted(k for k in t if isinstance(k, int))]


# ---------------------------------------------------------------- merge
def parse_records(npc, s):
    for part in s.split(";"):
        if not part:
            continue
        f = part.split(",")
        if len(f) < 2:
            continue
        tail, t = f[0], int(f[1], 36)
        flags = set(f[2]) if len(f) > 2 else set()
        items = {}
        if len(f) > 3 and f[3]:
            for it in f[3].split("+"):
                if "*" in it:
                    a, b = it.split("*")
                    items[int(a)] = int(b)
                elif it:
                    items[int(it)] = 1
        need = int(f[4]) if len(f) > 4 and f[4] else 0
        yield tail, t, flags, items, need


def parse_condensed(s, names):
    """'kills,checked|id*count+...|n/d:a.b+n:c' -> kills, checked, {item id: count}, {item name: [n, d]}"""
    head, items, wanted = s.split("|")
    kills, checked = (int(x) for x in head.split(","))
    counts = {int(a): int(b) for a, b in (x.split("*") for x in items.split("+") if x)}
    q = {}
    for group in wanted.split("+"):
        if not group:
            continue
        nd, idx = group.split(":")
        n, _, d = nd.partition("/")
        for i in idx.split("."):
            q[names[int(i, 36) - 1]] = [int(n), int(d or 0)]
    return kills, checked, counts, q


def merge(paths):
    kills = {}        # (npc, tail) -> dict
    condensed = {}    # install id -> (time of its newest kill, {npc: parsed})
    npc_names, item_names, quest_items = {}, {}, {}
    files, upto = [], {}
    seen_paths = set()
    for p in paths:
        db = read_db(p)
        if not isinstance(db, dict) or "id" not in db:
            print("skipped (no ForeverDrops data):", p)
            continue
        fid = db["id"]
        needs = lst(db.get("needs", {}))
        for k, v in (db.get("n") or {}).items():
            npc_names[int(k)] = v
        for k, v in (db.get("i") or {}).items():
            item_names[int(k)] = v
        for k, v in (db.get("q") or {}).items():
            quest_items[int(k)] = v
        nrec, last = 0, 0
        for npc, s in (db.get("k") or {}).items():
            npc = int(npc)
            for tail, t, flags, items, need in parse_records(npc, s):
                nrec += 1
                last = max(last, t)
                key = (npc, tail)
                e = kills.get(key)
                if not e:
                    e = kills[key] = {"t": t, "flags": set(), "items": {}, "need": set(), "who": set(), "when": {}}
                e["t"] = min(e["t"], t)
                e["flags"] |= flags
                e["who"].add(fid)
                e["when"][fid] = t
                for i, c in items.items():
                    e["items"][i] = max(e["items"].get(i, 0), c)
                if need and need <= len(needs):
                    e["need"] |= set(needs[need - 1].split("|"))
        ct = int(db.get("ct") or 0)
        if db.get("c") and ct >= condensed.get(fid, (0, None))[0]:      # (a newer file of the same install replaces)
            names = lst(db.get("cn", {}))
            condensed[fid] = (ct, {int(npc): parse_condensed(s, names) for npc, s in db["c"].items()})
            nrec += sum(c[0] for c in condensed[fid][1].values())
        last = max(last, ct)
        upto[fid] = max(upto.get(fid, 0), last)
        chars = ", ".join(sorted((db.get("chars") or {}).keys()))
        files.append({"file": p, "id": fid, "records": nrec, "addon": db.get("addon", ""),
                      "last": datetime.datetime.fromtimestamp(last, datetime.timezone.utc).strftime("%Y-%m-%d %H:%M") if last else "",
                      "characters": chars})
    # an older file of an install may still hold kills one by one that its newer file has added up already
    for key, e in list(kills.items()):
        if e["who"] and all(w in condensed and t <= condensed[w][0] for w, t in e["when"].items()):
            del kills[key]
    return kills, condensed, npc_names, item_names, quest_items, files, upto


def stats(kills, condensed, item_names, quest_items):
    m = {}
    for (npc, tail), e in kills.items():
        a = m.setdefault(npc, {"kills": 0, "checked": 0, "items": {}, "q": {}, "solo": 0})
        a["kills"] += 1
        if not (e["flags"] & {"L", "E"}):
            continue
        a["checked"] += 1
        for i in e["items"]:
            a["items"][i] = a["items"].get(i, 0) + 1
        names = {n: False for n in e["need"]}
        for i in e["items"]:
            if i in quest_items and i in item_names:
                names[item_names[i]] = True
        for n, dropped in names.items():
            q = a["q"].setdefault(n, [0, 0])
            q[0] += 1
            if dropped:
                q[1] += 1
    for _, mobs in condensed.values():
        for npc, (n, checked, items, wanted) in mobs.items():
            a = m.setdefault(npc, {"kills": 0, "checked": 0, "items": {}, "q": {}, "solo": 0})
            a["kills"] += n
            a["checked"] += checked
            for i, c in items.items():
                a["items"][i] = a["items"].get(i, 0) + c
            for name, (k, d) in wanted.items():
                q = a["q"].setdefault(name, [0, 0])
                q[0] += k
                q[1] += d
    return m


def lua_str(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def write_shared(path, m, kills, files, upto):
    built = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    out = ["-- Merged drop data from everyone's ForeverDrops files, bundled with the addon.",
           "-- Generated by tools/merge.py on %s from %d players' files. Do not edit by hand." % (built, len(upto)),
           "ForeverDropsShared = {",
           "  built = %s," % lua_str(built),
           "  files = %d," % len(upto),
           "  upto = {"]
    for fid in sorted(upto):
        out.append("    [%s] = %d," % (lua_str(fid), upto[fid]))
    out.append("  },")
    out.append("  m = {")
    for npc in sorted(m):
        a = m[npc]
        if not a["q"] and not a["checked"]:
            continue
        q = ", ".join("[%s] = {%d, %d}" % (lua_str(n), v[0], v[1]) for n, v in sorted(a["q"].items()))
        out.append("    [%d] = { k = %d, q = { %s } }," % (npc, a["checked"], q))
    out.append("  },")
    group = sorted("%s" % tail for (npc, tail), e in kills.items() if "G" in e["flags"])
    out.append("  g = %s," % lua_str(";".join(group)))
    out.append("}")
    open(path, "w", encoding="utf-8").write("\n".join(out) + "\n")


def pct(d, n):
    return "%.1f%%" % (100.0 * d / n) if n else "-"


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    outdir = argv[1]
    paths = []
    for p in argv[2:]:
        if os.path.isdir(p):
            for root, _, names in os.walk(p):
                paths += [os.path.join(root, n) for n in sorted(names) if n.lower().endswith(".lua")]
        else:
            paths.append(p)
    kills, condensed, npc_names, item_names, quest_items, files, upto = merge(paths)
    m = stats(kills, condensed, item_names, quest_items)
    os.makedirs(outdir, exist_ok=True)
    write_shared(os.path.join(outdir, "Shared.lua"), m, kills, files, upto)

    with open(os.path.join(outdir, "files.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, ["id", "records", "last", "addon", "characters", "file"])
        w.writeheader()
        for f in files:
            w.writerow(f)

    with open(os.path.join(outdir, "drops.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["npc_id", "mob", "kills", "kills_with_known_loot", "item_id", "item", "quest_item",
                    "drops", "rate", "kills_while_needed", "drops_while_needed", "rate_while_needed"])
        for npc in sorted(m):
            a = m[npc]
            name = npc_names.get(npc, "")
            for i, d in sorted(a["items"].items()):
                iname = item_names.get(i, "")
                q = a["q"].get(iname) if i in quest_items else None
                w.writerow([npc, name, a["kills"], a["checked"], i, iname, "yes" if i in quest_items else "",
                            d, pct(d, a["checked"]), q[0] if q else "", q[1] if q else "",
                            pct(q[1], q[0]) if q else ""])

    lines = ["# ForeverDrops merged report", "",
             "%d files, %d unique kills/corpses, %d mobs." % (len(files), sum(a["kills"] for a in m.values()), len(m)), "",
             "Quest items: rate = drops / kills (with known loot) while someone needed the item.", ""]
    for npc in sorted(m, key=lambda n: -m[n]["checked"]):
        a = m[npc]
        lines.append("## %s (%d)  - %d kills, %d with known loot" % (npc_names.get(npc, "?"), npc, a["kills"], a["checked"]))
        for n, (k, d) in sorted(a["q"].items()):
            lines.append("- quest: %s  %d/%d = %s" % (n, d, k, pct(d, k)))
        top = sorted(a["items"].items(), key=lambda x: -x[1])[:10]
        for i, d in top:
            if i in quest_items:
                continue
            lines.append("- %s  %d/%d = %s" % (item_names.get(i, i), d, a["checked"], pct(d, a["checked"])))
        lines.append("")
    open(os.path.join(outdir, "report.md"), "w", encoding="utf-8").write("\n".join(lines))
    print("merged %d files (%d installs)" % (len(files), len(upto)), end=", ")
    print("%d unique kills, %d mobs -> %s" % (sum(a["kills"] for a in m.values()), len(m), outdir))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
