import base64, cbor2, re, sys, collections
TOC = "/mnt/user-data/uploads/_forever_/Interface/AddOns/QuestieDB/QuestieDB_Forever.toc"
store = {}
for line in open(TOC, encoding="utf-8", errors="replace"):
    if line.startswith("## X-"):
        k, _, v = line[3:].rstrip("\n").partition(": ")
        store[k] = v
def get(key):
    v = store.get(key)
    if v is None: return None
    m = re.fullmatch(r"~(\d+)~", v)
    if m: v = "".join(store[f"{key}-{i}"] for i in range(1, int(m.group(1)) + 1))
    return v
def dec(key):
    v = get(key)
    return None if v is None else cbor2.loads(base64.b64decode(v))
def lua(v):
    if v is None: return "nil"
    if isinstance(v, bool): return "true" if v else "false"
    if isinstance(v, (int, float)): return repr(v)
    if isinstance(v, bytes): v = v.decode("utf-8", "replace")
    if isinstance(v, str): return '"' + v.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "") + '"'
    if isinstance(v, (list, tuple)): return "{" + ",".join(lua(x) for x in v) + "}"
    if isinstance(v, dict):
        return "{" + ",".join(("[%s]=%s" % (lua(k), lua(x))) for k, x in v.items() if not (isinstance(k, bytes) and k == b"p") and k != "p") + "}"
    raise TypeError(type(v))
def entity(prefix, eid, table_fields, want=None):
    row = dec(f"{prefix}-{eid}-S")
    if row is None: return None
    if isinstance(row, list): row = {i + 1: v for i, v in enumerate(row) if v is not None}
    out = {k: v for k, v in row.items() if isinstance(k, int)}
    mask = row.get("p", row.get(b"p", 0)) or 0
    for f in table_fields:
        if want and f not in want: continue
        if (mask >> (f - 1)) & 1:
            v = dec(f"{prefix}-{eid}-{f}")
            if v is not None: out[f] = v
    return out
def ids(prefix):
    s = set()
    pat = re.compile(re.escape(prefix) + r"-(\d+)-S$")
    for k in store:
        m = pat.match(k)
        if m: s.add(int(m.group(1)))
    return s
QT = [2,3,8,9,10,12,13,14,15,16,18,19,20,21,26,28,29,35]
quests = {q: entity("X-Quest", q, QT) for q in sorted(ids("X-Quest"))}
npcs_needed, objs_needed, items_needed = set(), set(), set()
def first(x, i):
    if isinstance(x, dict): return x.get(i) or []
    if isinstance(x, list): return x[i-1] if len(x) >= i and x[i-1] else []
    return []
for q, r in quests.items():
    for f in (2, 3):
        sb = r.get(f)
        npcs_needed |= set(first(sb, 1)); objs_needed |= set(first(sb, 2)); items_needed |= set(first(sb, 3))
    obj = r.get(10)
    for it in first(obj, 3):
        if isinstance(it, list) and it: items_needed.add(it[0])
items = {i: entity("X-Item", i, [2,3,4,5,6,14,15], want={2,3,14}) for i in sorted(items_needed)}
items = {k: v for k, v in items.items() if v}
for i, r in items.items():
    npcs_needed |= set(r.get(2) or []); objs_needed |= set(r.get(3) or []); npcs_needed |= set(r.get(14) or [])
npcs = {n: entity("X-Npc", n, [7,8,10,11], want={7,8}) for n in sorted(npcs_needed)}
objs = {o: entity("X-Object", o, [2,3,4,7], want={4}) for o in sorted(objs_needed)}
with open("data.lua", "w", encoding="utf-8") as f:
    for name, d in (("QUESTS", quests), ("NPCS", npcs), ("OBJECTS", objs), ("ITEMS", items)):
        f.write(f"{name} = {{\n")
        for k, v in d.items():
            if v: f.write(f"[{k}]={lua(v)},\n")
        f.write("}\n")
print(len(quests), "quests", sum(1 for v in npcs.values() if v), "npcs", sum(1 for v in objs.values() if v), "objects", len(items), "items")
print("sample quest 136", quests[136]); print("sample 7791", quests[7791]); print("npc 240", npcs.get(240))
