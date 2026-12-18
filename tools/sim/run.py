"""Runs one test file against the mock WoW client with Questie's real quest data.

Usage (from anywhere):  python3 -I tools/sim/run.py t_tracker.lua [path to the Emberwake addon folder]
Needs lupa (pip install lupa). The addon folder defaults to ../../Emberwake (this repository).
Exit code 1 when any check failed.
"""
import os, re, sys
from lupa import lua51
HERE = os.path.dirname(os.path.abspath(__file__))
test = sys.argv[1]
if not os.path.isabs(test) and not os.path.exists(test): test = os.path.join(HERE, test)
root = os.path.abspath(sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "..", "..", "Emberwake"))
lua = lua51.LuaRuntime()
g = lua.globals()
g.SIM, g.ROOT = HERE, root
lua.execute("package.path = SIM .. '/?.lua;' .. package.path")
lua.execute("""
function QR_FILES()   -- the settings window, then QuestReady's files, in the order Emberwake.toc loads them
    local files = { "../Settings/Options.lua" }
    for line in io.lines(ROOT .. "/Emberwake.toc") do
        local f = line:gsub("\\r", ""):match("^QuestReady[\\\\/](.+%.lua)$")
        if f then files[#files + 1] = f end
    end
    return files
end""")
lua.execute(open(os.path.join(HERE, "mock.lua")).read())
name = None; batch = []
def flush():
    global batch
    if batch: lua.execute("\n".join(batch)); batch = []
for line in open(os.path.join(HERE, "data.lua"), encoding="utf-8"):
    m = re.match(r"^(\w+) = \{$", line)
    if m:
        flush(); name = m.group(1); lua.execute(f"{name} = {{}}"); continue
    if line.startswith("}"): flush(); continue
    batch.append(f"{name}{line.rstrip().rstrip(',')}")
    if len(batch) >= 200: flush()
flush()
lua.execute("for id in pairs(QUESTS) do QuestieLoader:ImportModule('QuestieDB').QuestPointers[id] = true end")
print('blacklisted quests:', lua.eval("LOAD_BLACKLIST(SIM .. '/questie')"))
lua.execute(open(test, encoding="utf-8").read())
fails = lua.eval("FAILS")
sys.exit(1 if (fails or 0) > 0 else 0)
