"""#4308: a card sent to the manager at failure 2 of 2 goes back to
workers once, 60 min later; failure 3 keeps the manager label."""
import importlib.machinery
import importlib.util
import atexit
import os
import shutil
import sys
import tempfile

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
S = os.environ.get("S", os.path.join(D, "tools", "route-cards-to-workers"))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.environ["ROUTE_DB"] = os.path.join(T, "routes.db")
os.environ.pop("HANDBACK_S", None)
ld = importlib.machinery.SourceFileLoader("rctw", S)
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rctw", ld))
ld.exec_module(m)

r = object.__new__(m.Router)
r.dry = False
r.c, _ = m.db()
ACTS = []
r.act = lambda *a: ACTS.append(a)
FAILS = []


def chk(name, ok):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        FAILS.append(name)


def fail(card, n, now):
    """What check() does at 'ended without a PR' for failure n."""
    r.c.execute("INSERT OR REPLACE INTO fails VALUES(?,?)", (card, n))
    r.hold_for_handback(card, n, now)


def relabels(card):
    return [a for a in ACTS if a[:2] == ("relabel", card)]


fail(7, 2, 1000)
r.fail_handback(1000 + 3599)
chk("under 60 min: nothing changes", not ACTS)
r.fail_handback(1000 + 3600)
chk("60 min: worker-ok back", len(relabels(7)) == 1)
chk("60 min: a note on the card", any(a[:2] == ("note", 7) and "#4308" in a[2]
                                      for a in ACTS))
r.fail_handback(1000 + 9000)
chk("only once", len(relabels(7)) == 1)
fail(7, 3, 20000)
r.fail_handback(20000 + 99999)
chk("failure 3 stays manager", len(relabels(7)) == 1)
fail(8, 1, 1000)
r.fail_handback(99999)
chk("failure 1: no handback", not relabels(8))
fail(9, 2, 1000)
fail(9, 3, 2000)  # manager relabelled by hand, failed again before 60 min
r.fail_handback(99999)
chk("failure 3 before the handback: none", not relabels(9))
fail(10, 2, 1000)  # stale done=0 row: fails cleared, then 1 and 2 again
r.c.execute("DELETE FROM fails WHERE card=10")
fail(10, 1, 50000)
fail(10, 2, 50000)
r.fail_handback(50000 + 60)
chk("stale row reset: no handback at once", not relabels(10))
r.fail_handback(50000 + 3600)
chk("stale row reset: handback 60 min later", len(relabels(10)) == 1)
print(f"{len(FAILS)} failed")
sys.exit(1 if FAILS else 0)
