# Quest chains test against the mock client (QuestReady's sim mock, no Questie data needed):
#   python3 -I run.py <built Emberwake folder>      (needs lupa)
import os, sys
from lupa import lua51
HERE = os.path.dirname(os.path.abspath(__file__))
lua = lua51.LuaRuntime()
lua.execute(open(os.path.join(HERE, "mock.lua")).read())
lua.globals().EMBERWAKE_DIR = sys.argv[1]
lua.execute(open(os.path.join(HERE, "t_chains.lua")).read())
