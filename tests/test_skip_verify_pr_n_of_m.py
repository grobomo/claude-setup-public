"""#1756: "(PR n of m)" with n < m keeps card N open at merge.

Unit test of skip_verify in tools/route-merge-green-prs.
"""
import importlib.machinery
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "tools", "route-merge-green-prs")
loader = importlib.machinery.SourceFileLoader("rmg", SRC)
spec = importlib.util.spec_from_loader("rmg", loader)
rmg = importlib.util.module_from_spec(spec)
loader.exec_module(rmg)

CASES = [
    # (title, partial?)
    ("#1754 Hub API contract (PR 1 of 2)", True),
    ("#1754 Hub stub (PR 2 of 2)", False),
    ("#1754 Hub stub (pr 2 of 3)", True),
    ("#1754 Hub stub", False),
    ("#1755 Harness (part of #1728)", False),
    ("#1751 Deny hook (part of #1751)", True),
    ("Docs fix (PR 1 of 2)", True),
    # #4511: a bare "part N" keeps the lead card open
    ("#9 X part 1", True),
    ("#4466 Worker reviews part 1: decision 0316", True),
    ("#9 X part 2 of 3", True),
    ("#9 X part 3 of 3", False),
    ("#9 X (part of #9)", True),
    ("#9 Departure 1 fix", False),
]

fails = 0
for title, want in CASES:
    got = rmg.skip_verify(title) is not None
    ok = got == want
    fails += not ok
    print(("PASS" if ok else "FAIL"), repr(title), "partial" if got else "full")
note = rmg.skip_verify("#1754 X (PR 1 of 2)") or ""
if "#1754 stays open" not in note:
    fails += 1
    print("FAIL note text:", note)

# #4511 heal: a part-N PR that verified #9 moves #9 back to Queued.
import json, time
calls = []
sw = rmg.Sweep.__new__(rmg.Sweep)
sw.seen, sw.dry, sw.repo, sw.gh, sw.board = {}, False, "o/r", "gh", "board"
sw.verify = lambda *a: calls.append(("verify",) + a)
at = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 600))
def fake(cmd, *a, **k):
    calls.append((cmd,) + a)
    if cmd == "gh":
        return 0, json.dumps([{"number": 5, "title": "#9 X part 1", "mergedAt": at}])
    if a[:1] == ("cards-json",):
        return 0, json.dumps([{"number": 9, "status": "Verify"}])
    return 0, ""
rmg.call = fake
rmg.log = lambda m: calls.append(("log", m))
sw.heal_part_of()
moved = ("board", "move", "9", "Queued") in calls
fails += not moved
print("PASS" if moved else "FAIL", "heal moves Verify #9 back to Queued")
sw.seen["heal_at"] = 0
calls.clear(); sw.heal_part_of()
once = ("board", "move", "9", "Queued") not in calls
fails += not once
print("PASS" if once else "FAIL", "heal runs once per PR")
print(f"{len(CASES) + 3 - fails} passed, {fails} failed")
sys.exit(1 if fails else 0)
