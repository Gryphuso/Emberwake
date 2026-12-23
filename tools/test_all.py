"""Runs every test suite of Emberwake, one after another, and says which failed.

    python3 -I tools/test_all.py            (needs: pip install lupa)

Suites: the quest part against Questie's real data (tools/sim: t_tracker, t_features, t_invariants, t_play,
t_openmap), the graphics and sound switches (t_egs), the whole addon loaded at once (t_addon), the map library in
Libs with no other addon that has it (t_library), the quest chains
(tools/chains), the play time report (tools/playtime) and the drop rates (tools/drops). Exit code 1 when any of them failed.
"""
import os, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = os.path.join(HERE, "..", "Emberwake")
SUITES = [(name, [sys.executable, "-I", os.path.join(HERE, "sim", "run.py"), name + ".lua", ADDON])
          for name in ("t_addon", "t_library", "t_features", "t_tracker", "t_egs", "t_openmap", "t_invariants", "t_play")]
SUITES.append(("t_chains", [sys.executable, "-I", os.path.join(HERE, "chains", "run.py"), ADDON]))
SUITES.append(("t_playtime", [sys.executable, "-I", os.path.join(HERE, "playtime", "run.py"), os.path.join(ADDON, "PlayTime", "PlayTime.lua")]))

SUITES.append(("t_drops", [sys.executable, "-I", os.path.join(HERE, "drops", "run.py"), os.path.join(ADDON, "ForeverDrops")]))

failed = []
for name, cmd in SUITES:
    t0 = time.time()
    r = subprocess.run(cmd, capture_output=True, text=True)
    out = r.stdout + r.stderr
    fails = [l for l in out.splitlines() if "FAIL" in l and not l.startswith("FAILS\t0")]
    bad = r.returncode != 0 or any(l.strip().startswith("FAIL") for l in fails) or "Traceback" in out
    print(("FAIL " if bad else "ok   ") + "%-14s %5.0f s" % (name, time.time() - t0))
    if bad:
        failed.append(name)
        for l in (fails or out.splitlines()[-15:])[:30]: print("       " + l)
print("all suites pass" if not failed else "failed: " + ", ".join(failed))
sys.exit(1 if failed else 0)
