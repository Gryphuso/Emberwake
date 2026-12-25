# Runs a ForeverDrops test with the mock client:  python3 -I run.py [the ForeverDrops folder]
import os
import subprocess
import sys
from lupa import lua51

here = os.path.dirname(os.path.abspath(__file__))
addon = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "..", "..", "Emberwake", "ForeverDrops"))
lua = lua51.LuaRuntime()
g = lua.globals()
g.ADDON_DIR = addon
g.TOOLS_DIR = here


def run_merge(outdir, *files):
    r = subprocess.run([sys.executable, "-I", os.path.join(here, "merge.py"), outdir] + list(files),
                       capture_output=True, text=True)
    return "%d|%s" % (r.returncode, r.stdout + r.stderr)


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w", encoding="utf-8").write(text)


def read(path):
    return open(path, encoding="utf-8").read()


g.py_merge = run_merge
g.py_write = write
g.py_read = read
lua.execute(open(os.path.join(here, "mock.lua")).read())
lua.execute(open(os.path.join(here, "t_drops.lua")).read())
