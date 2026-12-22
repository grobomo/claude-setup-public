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
print("FAILED" if fails else "ok")
sys.exit(1 if fails else 0)
