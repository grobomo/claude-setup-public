#!/usr/bin/env python3
"""test_queue_order.py: queue_order.py, the saved Queued order (#542).

Run: python3 -I test_queue_order.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, shutil
import os, sys, tempfile


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import queue_order as q  # noqa: E402

fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


S = [1, 2, 3, 4]
check("move first to last", q.move(S, 1, 0) == [2, 3, 4, 1])
check("move last to first", q.move(S, 4, 1) == [4, 1, 2, 3])
check("move to middle", q.move(S, 1, 4) == [2, 3, 1, 4])
check("same spot (drop on itself) -> None", q.move(S, 2, 2) is None)
check("same spot (drop above next) -> None", q.move(S, 2, 3) is None)
check("last card dropped at end -> None", q.move(S, 4, 0) is None)
check("non-queued card ignored", q.move(S, 9, 1) is None)
check("drop above a non-queued card ignored", q.move(S, 1, 9) is None)

d = _tmp()
check("missing file -> []", q.load(d) == [])
q.save(d, [3, 1, 2])
check("save then load", q.load(d) == [3, 1, 2])
open(q.path(d), "w").write("{bad")
check("damaged file -> []", q.load(d) == [])
open(q.path(d), "w").write('{"a": 1}')
check("wrong type -> []", q.load(d) == [])
open(q.path(d), "w").write('[3, "x", true, 3, 5]')
check("junk and duplicates dropped", q.load(d) == [3, 5])

cards = [{"n": 5}, {"n": 6}, {"n": 7}, {"n": 8}]
num = lambda c: c["n"]
got = [c["n"] for c in q.sort_cards(cards, [7, 5], num)]
check("saved first in saved order, others after in old order", got == [7, 5, 6, 8])
got = [c["n"] for c in q.sort_cards(cards, [], num)]
check("no saved order: unchanged", got == [5, 6, 7, 8])
got = [c["n"] for c in q.sort_cards(cards, [99, 8], num)]
check("saved number not in list is ignored", got == [8, 5, 6, 7])
got = [c["n"] for c in q.sort_cards(cards, [8], num, lambda c: -c["n"])]
check("fallback orders the unsaved ones", got == [8, 7, 6, 5])

# #542: priority (group) wins over the saved order
g = {5: 3, 6: 3, 7: 0, 8: 3}
gcards = [{"n": 5}, {"n": 6}, {"n": 7}, {"n": 8}]
grp = lambda c: g[c["n"]]
got = [c["n"] for c in q.sort_cards(gcards, [8, 6, 5], num, group=grp)]
check("P0 not in the saved list sorts above saved P3 cards", got == [7, 8, 6, 5])
got = [c["n"] for c in q.sort_cards(gcards, [8, 6, 5, 7], num, group=grp)]
check("a saved P0 is still above the P3 cards", got == [7, 8, 6, 5])
gs = [7, 8, 6, 5]
gf = lambda n: g[n]
check("cross-group drop (P3 above P0) -> None", q.move(gs, 5, 7, gf) is None)
check("cross-group drop (P0 above P3) -> None", q.move(gs, 7, 8, gf) is None)
check("same-group drop still works", q.move(gs, 5, 8, gf) == [7, 5, 8, 6])
check("drop at the end stays in the group (P0 -> after P0)", q.move([7, 9, 8], 7, 0, lambda n: {7: 0, 9: 0, 8: 3}[n]) == [9, 7, 8])

print("failed", fails)
sys.exit(1 if fails else 0)
