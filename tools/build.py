"""Checks the version numbers and makes the release zip.

    python3 -I tools/build.py [out folder]      (default: the repository's folder)

The addon is the repository's Emberwake and !EmberwakeSettings folders exactly as they are: nothing is
generated or copied together any more. This checks that Main.lua and both .toc files carry the same version and
that every file the toc lists exists, then writes Emberwake-<version>.zip with both folders inside.
"""
import os, re, sys, zipfile
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else ROOT
FOLDERS = ("Emberwake", "!EmberwakeSettings")

def read(*p): return open(os.path.join(ROOT, *p), encoding="utf-8").read()
toc = read("Emberwake", "Emberwake.toc")
v_toc = re.search(r"^## Version:\s*(\S+)", toc, re.M).group(1)
v_main = re.search(r'Emberwake_VERSION = "([^"]+)"', read("Emberwake", "Main.lua")).group(1)
v_set = re.search(r"^## Version:\s*(\S+)", read("!EmberwakeSettings", "!EmberwakeSettings.toc"), re.M).group(1)
if not (v_toc == v_main == v_set):
    sys.exit("versions differ: Emberwake.toc %s, Main.lua %s, !EmberwakeSettings.toc %s" % (v_toc, v_main, v_set))
missing = [l for l in (x.strip() for x in toc.splitlines()) if l and not l.startswith("#")
           and not os.path.exists(os.path.join(ROOT, "Emberwake", l.replace("\\", os.sep)))]
if missing: sys.exit("listed in Emberwake.toc but missing: " + ", ".join(missing))

zpath = os.path.join(OUT, "Emberwake-%s.zip" % v_toc)
with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as z:
    for folder in FOLDERS:
        for base, dirs, files in os.walk(os.path.join(ROOT, folder)):
            dirs.sort()
            for f in sorted(files):
                full = os.path.join(base, f)
                z.write(full, os.path.relpath(full, ROOT).replace(os.sep, "/"))
print("Emberwake %s: %s" % (v_toc, zpath))
