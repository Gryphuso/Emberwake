# Runs the PlayTime tests with a small mock client:  python3 -I run.py [path to PlayTime.lua]
import os, sys
from lupa.lua51 import LuaRuntime
here = os.path.dirname(os.path.abspath(__file__))
src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "..", "..", "parts", "PlayTime", "PlayTime.lua")
L = LuaRuntime(unpack_returned_tuples=True)
g = L.globals()
g.ADDON_SRC = open(src, encoding="utf-8").read()
L.execute(open(os.path.join(here, "mock.lua")).read())
L.execute(open(os.path.join(here, "t_playtime.lua")).read())
sys.exit(1 if L.eval("FAILS") > 0 else 0)
