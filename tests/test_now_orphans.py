"""#1756: a card in Now with no route row, no open PR and no blocked or
manager label goes back to Queued after ORPHAN_GRACE_S (route-act move)."""
import atexit, importlib.machinery, importlib.util, os, shutil, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
tmp = tempfile.mkdtemp()
atexit.register(shutil.rmtree, tmp, True)
os.environ["XDG_STATE_HOME"] = tmp
os.environ["ORPHAN_GRACE_S"] = "900"
loader = importlib.machinery.SourceFileLoader("rc", os.path.join(HERE, "..", "tools", "route-cards-to-workers"))
spec = importlib.util.spec_from_loader("rc", loader)
rc = importlib.util.module_from_spec(spec)
loader.exec_module(rc)

r = rc.Router(False)
r.workers = ["claude5"]
acts, prs = [], {}
r.act = lambda *a: acts.append(a)
r.prs = lambda w, n, since=None, fresh=False: prs.get(n, [])


def card(n, **kw):
    d = {"number": n, "status": "Now", "agent": "claude5", "labels": []}
    d.update(kw)
    return d


r.c.execute("INSERT INTO routes(card, worker, started, pid, state) VALUES(1752, 'claude5', 0, 0, 'running')")
cards = [card(1751), card(1752), card(1753, labels=["blocked"]), card(1754, labels=["manager"]),
         card(1755), card(1756, status="Queued")]
prs[1755] = [{"state": "OPEN"}]
fails = 0


def check(name, ok):
    global fails
    fails += not ok
    print("PASS" if ok else "FAIL", name)


r.now_orphans(cards, 1000)
check("first sight: only recorded, no move", acts == [])
r.now_orphans(cards, 1000 + 899)
check("inside the grace: no move", acts == [])
r.now_orphans(cards, 1000 + 900)
moves = [a for a in acts if a[0] == "move"]
check("after grace: only #1751 moves to Queued", moves == [("move", 1751, "Queued")])
check("running route, blocked, manager, open PR, Queued: kept", len(moves) == 1)
acts.clear()
r.now_orphans(cards, 3000)
check("moved card starts a new grace if still listed in Now", acts == [])
r.prs = lambda w, n, since=None, fresh=False: None
cards2 = [card(1760)]
r.now_orphans(cards2, 5000); acts.clear()
r.now_orphans(cards2, 9000)
check("failed PR lookup: card kept", acts == [])
# #2065: merged PRs
FULL = {"state": "MERGED", "url": "u/1", "title": "#1770 Fix it", "mergedAt": "2026-12-22T00:00:00Z"}
PART = {"state": "MERGED", "url": "u/2", "title": "#1771 Fix it (part of #1771)"}
r.prs = lambda w, n, since=None, fresh=False: {1770: [FULL], 1771: [PART]}.get(n, []) if since is not None else []
cards3 = [card(1770), card(1771)]
r.now_orphans(cards3, 20000); acts.clear()
r.now_orphans(cards3, 21000)
check("(a) merged full PR: verify-merged, no move",
      ("verify-merged", 1770, "u/1") in acts and not [a for a in acts if a[0] == "move" and a[1] == 1770])
check("(b) merged partial PR only: back to Queued", ("move", 1771, "Queued") in acts
      and not [a for a in acts if a[0] == "verify-merged" and a[1] == 1771])
acts.clear()
r.prs = lambda w, n, since=None, fresh=False: None
cards4 = [card(1780)]
r.now_orphans(cards4, 30000); acts.clear()
r.now_orphans(cards4, 31000)
check("(c) lookup fails: no action", acts == [])
def boom(*a):
    acts.append(a)
    if a[0] == "verify-merged":
        raise RuntimeError("rc 2")
r.act = boom
r.prs = lambda w, n, since=None, fresh=False: [dict(FULL, title="#1790 Fix it")] if since is not None else []
cards5 = [card(1790)]
r.now_orphans(cards5, 40000); acts.clear()
r.now_orphans(cards5, 41000)
check("(d) verify fails: kept in Now, no move", not [a for a in acts if a[0] == "move"])
# #3680: no note on the P0 card; others and no-P0 keep it
r.act = lambda *a: acts.append(a)
r.prs = lambda w, n, since=None, fresh=False: []
r.c.execute("DELETE FROM now_orphans")  # (d) left 1790 recorded
cards6 = [card(1790), card(1791)]
r.now_orphans(cards6, 50000, {"card": 1790}); acts.clear()
r.now_orphans(cards6, 51000, {"card": 1790})
check("P0 card: move, no note", ("move", 1790, "Queued") in acts and not [a for a in acts if a[0] == "note" and a[1] == 1790])
check("non-P0 card: note and move", [a[0] for a in acts if a[1] == 1791] == ["note", "move"])
cards7 = [card(1792), card(1793)]
r.now_orphans(cards7, 60000); acts.clear()
r.now_orphans(cards7, 61000)
check("no P0: every orphan noted", [a[1] for a in acts if a[0] == "note"] == [1792, 1793])
print("FAILED" if fails else "ok")
sys.exit(1 if fails else 0)
