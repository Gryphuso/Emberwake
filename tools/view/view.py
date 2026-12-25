"""Draws Emberwake's windows as pictures, without the game: loads the real addon files in the mock client, works out where
every frame, text and texture sits (widgets.lua) and paints them. The game's own art isn't here: pictures from the game
are drawn as simple stand-ins (an icon is a coloured square). Good for checking layout: gaps, alignment, cut-off texts.

Usage:  python3 -I tools/view/view.py <scene.lua> <output folder> [addon folder] [saved variables file]
A scene is Lua: it opens windows and calls SHOT("name", frame, ...). Needs lupa and Pillow, and DejaVu Sans, whose letters
are as wide as the game's font.
"""
import hashlib, os, re, sys
from lupa import lua51
from PIL import Image, ImageChops, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
SIM = os.path.join(HERE, "..", "sim")
scene, outdir = sys.argv[1], sys.argv[2]
root = os.path.abspath(sys.argv[3] if len(sys.argv) > 3 and sys.argv[3] else os.path.join(HERE, "..", "..", "Emberwake"))
os.makedirs(outdir, exist_ok=True)
Z = float(os.environ.get("VIEW_ZOOM", "1.5"))          # pixels for one unit of the interface
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
_fonts = {}
def font(px):
    k = max(4, round(px * 4) / 4)
    if k not in _fonts: _fonts[k] = ImageFont.truetype(FONT, k)
    return _fonts[k]
_measure = ImageFont.truetype(FONT, 100)
_w = {}
def width(s, size):
    if s not in _w: _w[s] = _measure.getlength(s) / 100
    return _w[s] * size

TOKEN = re.compile(r"(\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t|\|A[^|]*\|a|\|n|\n|\|\||\|H[^|]*\|h|\|h)")
def tokens(text, color):
    """[(kind, value, color)]: words, spaces, icons and line ends of a text with the game's escape codes"""
    out, cur = [], color
    for p in TOKEN.split(text):
        if not p: continue
        if p.startswith("|c") and len(p) == 10: cur = tuple(int(p[i:i + 2], 16) / 255 for i in (4, 6, 8)) + (1,)
        elif p == "|r": cur = color
        elif p in ("|n", "\n"): out.append(("nl", None, cur))
        elif p.startswith("|T") or p.startswith("|A"):
            f = p[2:-2].split(":")
            h = float(f[1]) if len(f) > 1 and re.match(r"^\d", f[1]) else 0
            w = float(f[2]) if len(f) > 2 and re.match(r"^\d", f[2]) else h
            out.append(("icon", (f[0], w or h, h), cur))
        elif p.startswith("|H") or p == "|h": continue
        else:
            for w in re.findall(r" +|[^ ]+", "|" if p == "||" else p): out.append(("sp" if w[0] == " " else "w", w, cur))
    return out
def lines(text, size, wrap, color=(1, 1, 1, 1)):
    """the text's lines as [(width, [(kind, value, color, width)])]"""
    res, line, lw = [], [], 0
    def end():
        nonlocal line, lw
        while line and line[-1][0] == "sp": lw -= line[-1][3]; line.pop()
        res.append((lw, line)); line, lw = [], 0
    for kind, v, c in tokens(text, color):
        if kind == "nl": end(); continue
        w = (v[1] or size) if kind == "icon" else width(v, size)
        if wrap and lw + w > wrap + .01 and kind != "sp" and line: end()
        if kind == "sp" and not line and res and wrap: continue
        while wrap and kind == "w" and w > wrap and len(v) > 1:      # a word longer than the line
            n = len(v)
            while n > 1 and width(v[:n], size) > wrap: n -= 1
            line.append((kind, v[:n], c, width(v[:n], size))); lw = width(v[:n], size); end()
            v = v[n:]; w = width(v, size)
        line.append((kind, v, c, w)); lw += w
    end()
    return res
def measure(text, size, wrap, spacing):
    ls = lines(text, size, wrap)
    return max(l[0] for l in ls) + .5, len(ls) * size * 1.0 + (len(ls) - 1) * spacing + size * .1, len(ls)

lua = lua51.LuaRuntime(unpack_returned_tuples=True)
g = lua.globals()
g.SIM, g.ROOT, g.MEASURE = SIM, root, measure
g.DATE = lambda f, t=None: __import__("time").strftime(f, __import__("time").gmtime(t or 1.8e9))
def run(path): lua.execute(open(path, encoding="utf-8").read())
run(os.path.join(SIM, "mock.lua"))
name, batch = None, []
def flush():
    global batch
    if batch: lua.execute("\n".join(batch))
    batch = []
for line in open(os.path.join(SIM, "data.lua"), encoding="utf-8"):
    m = re.match(r"^(\w+) = \{$", line)
    if m: flush(); name = m.group(1); lua.execute(f"{name} = {{}}"); continue
    if line.startswith("}"): flush(); continue
    batch.append(f"{name}{line.rstrip().rstrip(',')}")
    if len(batch) >= 200: flush()
flush()
lua.execute("for id in pairs(QUESTS) do QuestieLoader:ImportModule('QuestieDB').QuestPointers[id] = true end")
lua.eval("LOAD_BLACKLIST(SIM .. '/questie')")
if len(sys.argv) > 4: g.SAVED = os.path.abspath(sys.argv[4])

def lst(t): return [t[i + 1] for i in range(len(t))] if t is not None else None
def rgba(c, a=1.0):
    c = list(c) + [1] * (4 - len(c))
    return tuple(int(max(0, min(1, v)) * 255) for v in c[:3]) + (int(max(0, min(1, (1 if c[3] is None else c[3]) * a)) * 255),)

class Canvas:
    def __init__(self, l, b, r, t):
        self.l, self.t = l, t
        self.im = Image.new("RGB", (max(1, int((r - l) * Z)), max(1, int((t - b) * Z))), (62, 74, 60))
    def box(self, l, b, r, t): return ((l - self.l) * Z, (self.t - t) * Z, (r - self.l) * Z, (self.t - b) * Z)
    def put(self, layer, x, y, clip):
        """an RGBA picture at x, y (pixels), cut to clip"""
        x, y = int(round(x)), int(round(y))
        if clip:
            c = [int(round(v)) for v in self.box(*clip)]
            bx = (max(0, c[0] - x), max(0, c[1] - y), min(layer.width, c[2] - x), min(layer.height, c[3] - y))
            if bx[2] <= bx[0] or bx[3] <= bx[1]: return
            layer = layer.crop(bx); x += bx[0]; y += bx[1]
        self.im.paste(layer, (x, y), layer)
def shade(im, vc, alpha, desat=False):
    if desat:
        a = im.getchannel("A"); im = im.convert("L").convert("RGBA"); im.putalpha(a)
    vc = (list(vc) + [1] * 4)[:4] if vc else [1] * 4
    m = [max(0, min(1, v)) for v in vc[:3]] + [max(0, min(1, (1 if vc[3] is None else vc[3]) * alpha))]
    if m == [1, 1, 1, 1]: return im
    return Image.merge("RGBA", [ch.point(lambda p, k=k: int(p * k)) for ch, k in zip(im.split(), m)])

def glyph(w, h, ch, color):
    im = Image.new("RGBA", (w, h)); d = ImageDraw.Draw(im)
    f = ImageFont.truetype(FONT.replace("Sans.ttf", "Sans-Bold.ttf"), max(5, int(h * .95)))
    d.text((w / 2, h / 2), ch, font=f, fill=color, anchor="mm", stroke_width=1, stroke_fill=(0, 0, 0, 200))
    return im
def poly(w, h, pts, color):
    im = Image.new("RGBA", (w * 3, h * 3)); ImageDraw.Draw(im).polygon([(x * w * 3, y * h * 3) for x, y in pts], fill=color)
    return im.resize((w, h), Image.LANCZOS)
GOLD = (255, 209, 0, 255)
_tga = {}
MISSING = {}
def picture(n, w, h):
    """a stand-in for one of the game's pictures, or the addon's own file"""
    n = n.replace("/", "\\"); k = n.lower()
    if "addons\\emberwake\\" in k:
        p = os.path.join(root, *n.split("\\")[3:])
        for q in (p, p + ".tga"):
            if os.path.exists(q):
                if q not in _tga: _tga[q] = Image.open(q).convert("RGBA")
                return _tga[q].resize((w, h), Image.LANCZOS)
    if "white8x8" in k: return Image.new("RGBA", (w, h), (255,) * 4)
    if "icons\\" in k:
        c = hashlib.md5(k.encode()).digest()
        im = Image.new("RGBA", (w, h), (70 + c[0] // 3, 60 + c[1] // 3, 50 + c[2] // 3, 255)); d = ImageDraw.Draw(im)
        d.rectangle((0, 0, w - 1, h - 1), outline=(20, 16, 12, 255))
        d.ellipse((w * .22, h * .22, w * .78, h * .78), fill=(150 + c[3] // 3, 130 + c[4] // 3, 90 + c[5] // 3, 255))
        return im
    if "divider" in k: return Image.new("RGBA", (w, h), (130, 110, 75, 200))
    table = [("questnormal|availablequest", "!", GOLD), ("questturnin|activequest|quest-turnin", "?", GOLD), ("incomplete", "?", (150, 150, 150, 255)),
        ("checkbox-check", "\u2713", GOLD), ("readycheck-ready", "\u2713", (60, 230, 60, 255)), ("notready|redx|loot-pass|stopbutton", "\u2715", (230, 60, 40, 255)), ("plus", "+", GOLD), ("minus", "\u2212", GOLD),
        ("star|favorites", "\u2605", GOLD), ("waypoint|tracking\\\\none", "\u25c6", GOLD), ("lock", "\u25a3", (200, 180, 140, 255)), ("option|setting|gear", "\u2699", (230, 200, 120, 255)),
        ("informationicon", "i", (250, 190, 60, 255)), ("searchbox", "\u26b2", (200, 200, 200, 255)), ("friendonline|chatinvite", "\u263b", (150, 200, 250, 255)),
        ("zoomin", "+", (230, 200, 120, 255)), ("zoomout", "\u2212", (230, 200, 120, 255)), ("sizegrabber", "\u25e2", (190, 180, 150, 255)), ("arrow-up", "\u25b2", GOLD), ("arrow-down", "\u25bc", GOLD),
        ("pvp-horde", "H", (220, 60, 50, 255)), ("pvp-alliance", "A", (80, 130, 240, 255)), ("dungeon", "\u25c9", (140, 170, 240, 255)), ("prevpage", "\u25c0", GOLD), ("nextpage|expandarrow", "\u25b6", GOLD)]
    for pat, ch, col in table:
        if re.search(pat, k): return glyph(w, h, ch, col)
    if "rock" in k: return Image.new("RGBA", (w, h), (120, 105, 85, 255))
    if "titlehighlight" in k: return Image.new("RGBA", (w, h), (90, 80, 20, 120))
    if "divider" in k: return Image.new("RGBA", (w, h), (130, 110, 75, 200))
    if "actionbar-iconframe" in k or "quickslot" in k:
        im = Image.new("RGBA", (w, h)); ImageDraw.Draw(im).rounded_rectangle((0, 0, w - 1, h - 1), 3, outline=(150, 125, 85, 255), width=2); return im
    if "slider" in k and "button" in k: return glyph(w, h, "\u25c6", (230, 200, 120, 255))
    if "slider" in k:
        im = Image.new("RGBA", (w, h)); ImageDraw.Draw(im).rounded_rectangle((0, h * .3, w, h * .7), 2, fill=(70, 62, 50, 255)); return im
    if "actionbutton-border" in k or "hilight" in k or "highlight" in k: return Image.new("RGBA", (w, h), (120, 100, 40, 60))
    MISSING[n] = MISSING.get(n, 0) + 1
    im = Image.new("RGBA", (w, h), (120, 60, 120, 110)); return im

def draw_text(cv, o):
    s, size = o.s, o.size
    x0, x1 = o.l, o.r
    col = lst(o.color)
    ls = lines(o.text, size, (x1 - x0) / s if o.wrap and o.fixed else 0, tuple((col + [1])[:4]))
    if o.maxLines and len(ls) > o.maxLines: ls = ls[:o.maxLines]
    lh = size * s
    total = len(ls) * lh + (len(ls) - 1) * o.spacing * s
    top = o.t if o.jv == "TOP" else (o.b + total if o.jv == "BOTTOM" else (o.t + o.b + total) / 2)
    f = font(size * s * Z)
    for lw, items in ls:
        lw *= s
        cut = None
        if o.fixed and not o.wrap and lw > x1 - x0 + .5: cut = x1 - x0 - width("...", size) * s; lw = x1 - x0
        x = x0 if o.jh == "LEFT" else (x1 - lw if o.jh == "RIGHT" else (x0 + x1 - lw) / 2)
        start, stop = x, False
        im = Image.new("RGBA", (max(1, int(lw * Z) + 8), int(lh * Z * 1.5) + 4)); d = ImageDraw.Draw(im)
        base = lh * Z * .98
        for kind, v, c, w in items:
            if stop: break
            if kind == "icon":
                ih = int(max(4, (v[2] or size) * s * Z)); iw = int(max(4, (v[1] or size) * s * Z))
                im.alpha_composite(picture(v[0], iw, ih), (int((x - start) * Z), max(0, int((lh * Z - ih) / 2 + 2))) ) if (x - start) * Z + iw <= im.width else None
            else:
                if cut is not None and x - start + w * s > cut:
                    while v and x - start + width(v, size) * s > cut: v = v[:-1]
                    v += "..."; stop = True
                a = c[3] if len(c) > 3 and c[3] is not None else 1
                d.text(((x - start) * Z + 1, base + 1), v, font=f, fill=(0, 0, 0, int(200 * a)), anchor="ls")
                d.text(((x - start) * Z, base), v, font=f, fill=rgba(c), anchor="ls")
            x += w * s
        cv.put(shade(im, None, o.alpha), (start - cv.l) * Z, (cv.t - top) * Z, lst(o.clip))
        top -= lh + o.spacing * s

def edge(w, h, file, size, color):
    im = Image.new("RGBA", (w, h)); d = ImageDraw.Draw(im); k = (file or "").lower()
    if "white8x8" in k:
        for i in range(max(1, int(round(size)))): d.rectangle((i, i, w - 1 - i, h - 1 - i), outline=color)
    elif "dialogbox" in k:
        d.rounded_rectangle((2, 2, w - 3, h - 3), 6, outline=(150, 120, 80, 255), width=5); d.rounded_rectangle((3, 3, w - 4, h - 4), 6, outline=(70, 52, 34, 255), width=2)
    elif k: i = size * .18; d.rounded_rectangle((i, i, w - 1 - i, h - 1 - i), size * .35, outline=color, width=max(1, int(size * .16)))
    return im

def art(kind, w, h, o):
    im = Image.new("RGBA", (w, h)); d = ImageDraw.Draw(im)
    if kind == "redbutton":
        d.rounded_rectangle((0, 0, w - 1, h - 1), 4, fill=(110, 12, 8, 255) if not o.off else (60, 55, 55, 255), outline=(130, 125, 115, 255), width=2)
    elif kind == "close":
        d.rounded_rectangle((2, 2, w - 3, h - 3), 3, fill=(120, 14, 10, 255), outline=(150, 130, 90, 255), width=2); im.alpha_composite(glyph(w, h, "\u2715", GOLD).resize((w * 2 // 3, h * 2 // 3)), (w // 6, h // 6))
    elif kind == "check":
        d.rounded_rectangle((w * .16, h * .16, w * .84, h * .84), 3, fill=(22, 20, 18, 255), outline=(125, 118, 105, 255), width=2)
    elif kind in ("scrollup", "scrolldown"): im.alpha_composite(glyph(w, h, "\u25b2" if kind == "scrollup" else "\u25bc", GOLD))
    elif kind == "thumb": d.rounded_rectangle((w * .15, 0, w * .85, h - 1), 3, fill=(150, 120, 70, 255))
    elif kind == "portraitframe": d.rectangle((0, 0, w - 1, h - 1), fill=(24, 20, 17, 255), outline=(120, 92, 55, 255), width=4); d.rectangle((4, 4, w - 5, int(21 * Z)), fill=(52, 32, 20, 255))
    elif kind == "basicframe": d.rectangle((0, 0, w - 1, h - 1), fill=(24, 20, 17, 255), outline=(120, 110, 100, 255), width=3)
    elif kind == "dialogborder": d.rounded_rectangle((1, 1, w - 2, h - 2), 5, outline=(120, 92, 55, 255), width=5)
    elif kind == "tab": d.rounded_rectangle((0, -6, w - 1, h - 4), 5, fill=(40, 32, 24, 255), outline=(120, 92, 55, 255), width=2)
    return im

def draw(cv, o):
    x0, y0, x1, y1 = cv.box(o.l, o.b, o.r, o.t)
    clip = lst(o.clip)
    if o.kind == "text": return draw_text(cv, o)
    if o.kind == "line":
        l, r, b, t = min(o.l, o.r) - o.w, max(o.l, o.r) + o.w, min(o.b, o.t) - o.w, max(o.b, o.t) + o.w
        c = cv.box(l, b, r, t); im = Image.new("RGBA", (int(c[2] - c[0]) + 2, int(c[3] - c[1]) + 2))
        ImageDraw.Draw(im).line((x0 - c[0], y1 - c[1], x1 - c[0], y0 - c[1]), fill=rgba(lst(o.fill)), width=max(1, round(o.w * Z)))
        return cv.put(shade(im, None, o.alpha), c[0], c[1], clip)
    if o.kind == "tooltip":
        rows = lst(o.lines); size, pad = 12, 10
        wid = 0
        for r in rows:
            if not r[6]: wid = max(wid, measure(r[1], size, 0, 0)[0] + (measure(r[2], size, 0, 0)[0] + 20 if r[2] else 0))
        wid = max(wid, 220 if any(r[6] for r in rows) else 0); wid = min(wid, 420)
        hs = [measure(r[1], size, wid if r[6] else 0, 2)[1] for r in rows]; hh = sum(hs) + 2 * len(rows) + 2 * pad
        im = Image.new("RGBA", (int((wid + 2 * pad) * Z), int(hh * Z)), (10, 10, 24, 240)); im.alpha_composite(edge(im.width, im.height, "tooltip", 14 * Z, (190, 190, 190, 255)))
        l, t = o.r, o.t + hh
        cv.put(im, (l - cv.l) * Z, (cv.t - t) * Z, None)
        y = t - pad
        T = lua.table_from
        for r, h in zip(rows, hs):
            base = dict(kind="text", l=l + pad, r=l + pad + wid, b=y - h, t=y, s=1, size=size, jh="LEFT", jv="TOP", wrap=bool(r[6]), fixed=True, spacing=2, maxLines=0, alpha=1)
            draw_text(cv, T({**base, "text": r[1], "color": T([r[3], r[4], r[5], 1])}))
            if r[2]: draw_text(cv, T({**base, "text": r[2], "jh": "RIGHT", "color": T([r[7], r[8], r[9], 1])}))
            y -= h + 2
        return
    w, h = int(round(x1) - round(x0)), int(round(y1) - round(y0))
    if o.kind in ("tex", "art") and (w <= 0 or h <= 0):
        if x1 - x0 <= 0 or y1 - y0 <= 0: return
        w, h = max(1, w), max(1, h)
    if w <= 0 or h <= 0 or w > 6000 or h > 9000: return
    if o.kind == "art": return cv.put(shade(art(o.art, w, h, o), None, o.alpha), x0, y0, clip)
    if o.kind == "backdrop":
        if o.bg:
            i = int(o.inset * o.s * Z)
            if w > 2 * i and h > 2 * i: cv.put(Image.new("RGBA", (w - 2 * i, h - 2 * i), rgba(lst(o.bgc), o.alpha)), x0 + i, y0 + i, clip)
        if o.edge: cv.put(shade(edge(w, h, o.edge, max(1, o.size * o.s * Z), rgba(lst(o.edgec))), None, o.alpha), x0, y0, clip)
        return
    if o.grad:
        gr = lst(o.grad); c1, c2 = rgba(gr[1:5]), rgba(gr[5:9])
        n = h if gr[0] == "VERTICAL" else w
        strip = Image.new("RGBA", (1, n) if gr[0] == "VERTICAL" else (n, 1))
        for i in range(n):
            k = i / max(1, n - 1)
            if gr[0] == "VERTICAL": k = 1 - k
            strip.putpixel((0, i) if gr[0] == "VERTICAL" else (i, 0), tuple(int(a + (b - a) * k) for a, b in zip(c1, c2)))
        im = strip.resize((w, h))
    elif o.fill: im = Image.new("RGBA", (w, h), rgba(lst(o.fill)))
    elif o.art: im = art(o.art, w, h, o)
    elif o.atlas or o.tex: im = picture(o.atlas or o.tex, w, h)
    else: return
    if o.round:
        m = Image.new("L", (w, h)); ImageDraw.Draw(m).ellipse((0, 0, w - 1, h - 1), fill=255); im.putalpha(m)
    if o.rot: im = im.rotate(o.rot * 57.2958)
    cv.put(shade(im, lst(o.vc) if not o.grad else None, o.alpha, o.desat), x0, y0, clip)

def shot(name, *frames):
    ops = lst(g.COLLECT(*frames))
    ls, bs, rs, ts = zip(*[g.RECT(f) for f in frames])
    cv = Canvas(min(ls) - 14, min(bs) - 14, max(rs) + 14, max(ts) + 14)
    for o in ops:
        if o.r is not None: draw(cv, o)
    cv.im.save(os.path.join(outdir, name + ".png")); print("shot", name, cv.im.size)
g.SHOT = shot
run(os.path.join(HERE, "widgets.lua"))
run(os.path.join(HERE, "load.lua"))
run(scene)
if MISSING: print("no stand-in for:", ", ".join(sorted(MISSING)))
print("errors:", lua.eval("#ERRORS_THROWN"), *[e for e in lst(g.ERRORS_THROWN)][:8], sep="\n  ")
