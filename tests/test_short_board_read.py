"""#4770: a short board read must not stop routes or trigger adopts.
1 board: hasNextPage false below totalCount -> full read (light) / retry
  then exit 1 (items).
2 router check(): a running card absent from the list is stopped only on
  the second tick; a CLOSED card stops at once.
3 label_orphans: a running card missing -> no adopt; "already on the
  board" -> not marked done.
Run: python3 -I tests/test_short_board_read.py  (hermetic, no gh)"""
import atexit, importlib.machinery, importlib.util, json, os, shutil
import sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
tmp = tempfile.mkdtemp()
atexit.register(shutil.rmtree, tmp, True)
os.environ.update(XDG_STATE_HOME=tmp, STATE_DIR=tmp + "/st")
os.makedirs(tmp + "/st")
sys.path.insert(0, os.path.join(HERE, "..", "tools"))


def load(name, f):
    ld = importlib.machinery.SourceFileLoader(name, os.path.join(HERE, "..", "tools", f))
    m = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, ld))
    ld.exec_module(m)
    return m


fails = 0


def check(name, ok):
    global fails
    fails += not ok
    print("PASS" if ok else "FAIL", name)


# 1 board
b = load("boardmod", "board")
cls = [v for v in vars(b).values() if isinstance(v, type) and hasattr(v, "items_light")][0]
o = cls.__new__(cls)
node = {"id": "I1", "updatedAt": "t", "content": {"number": 1, "state": "OPEN"}}
calls = []


def short_page(body, args=()):
    calls.append(1)
    return {"items": {"totalCount": 5, "pageInfo": {"hasNextPage": False, "endCursor": None},
                      "nodes": [node]}}


o.project_query = short_page
try:
    o.items_light()
    check("items_light short read raises", False)
except b.ShortRead:
    check("items_light short read raises", True)
calls.clear()
try:
    o.items(rank=True)
    check("items: exits non-zero", False)
except SystemExit as e:
    check("items: exits non-zero", e.code == 1)
check("items: retried once (2 reads)", len(calls) == 2)
o.project_query = lambda body, args=(): {"items": {"totalCount": 1, "pageInfo": {
    "hasNextPage": False}, "nodes": [node]}}
check("complete read passes", len(o.items_light()) == 1)
o.project_query = lambda body, args=(): {"items": {"pageInfo": {"hasNextPage": False}, "nodes": [node]}}
check("no totalCount: no check", len(o.items_light()) == 1)

# 1b delta_items: a short light read -> None (caller does a full read)
import time
b.CARDS_CACHE = tmp + "/cards.json"
json.dump({"v": b.CACHE_V, "full": time.time(), "status": ["Now"], "n_full": 1,
           "items": [{"number": 1, "updated": "t", "iu": None, "prio": 0,
                      "pin": 0, "labels": [], "title": "x"}]}, open(b.CARDS_CACHE, "w"))
o.project_query = short_page
check("delta_items short read -> None", o.delta_items() is None)
o.project_query = lambda body, args=(): {"items": {"totalCount": 1, "pageInfo": {
    "hasNextPage": False}, "nodes": [node]}}
check("delta_items complete read -> list", o.delta_items() is not None)

# 2 router
rc = load("rcmod", "route-cards-to-workers")
rc.alive = lambda *a: True
r = rc.Router(False)
r.workers = ["claude5"]
acts, stops, freed = [], [], []
r.act = lambda *a: acts.append(a)
r.stop = lambda *a: stops.append(a)
r.free = lambda *a: freed.append(a)
r.where = lambda w: None
r.prefetch_prs = lambda *a: None
r.fix_agent = lambda *a: None
r.c.execute("INSERT INTO routes(card, worker, started, pid, state) VALUES(7, 'claude5', 0, 5, 'running')")
r.check([], 5000)
check("tick 1 absent: no stop", not stops and not freed)
r.check([{"number": 7, "status": "Now", "agent": "claude5", "state": "OPEN",
          "labels": ["worker-ok"]}], 5100)
r.check([], 5200)
check("seen in between: absent again is tick 1", not stops)
r.check([], 5300)
check("tick 2 absent: stop", len(stops) == 1 and len(freed) == 1)
r.c.execute("INSERT INTO routes(card, worker, started, pid, state) VALUES(8, 'claude5', 0, 5, 'running')")
stops.clear()
r.check([{"number": 8, "status": "Now", "agent": "claude5", "state": "CLOSED", "labels": []}], 6000)
check("CLOSED stops at once", len(stops) == 1)

# 3 label_orphans
r.c.execute("DELETE FROM routes")
r.c.execute("INSERT INTO routes(card, worker, started, pid, state) VALUES(9, 'claude5', 0, 5, 'running')")
ad = []
os.environ["ROUTE_LABELLED_CMD"] = "echo"
real_run = rc.run
out = {"labelled": json.dumps([{"number": 55, "labels": [{"name": "p0-of-9"}]}]), "adopt": ""}


def fake_run(cmd, *a, **k):
    if a and a[0] == "adopt":
        ad.append(a)
        return out["adopt"]
    return out["labelled"]


rc.run = fake_run
hits = r.label_orphans([{"number": 1}])
check("running card missing: no adopt", ad == [] and hits == [])
r.c.execute("DELETE FROM routes")
out["adopt"] = "#55 already on the board\n"
r.label_orphans([{"number": 1}])
done = json.load(open(tmp + "/st/label-orphans.json"))
check("already on the board: adopt tried, not done", len(ad) == 1 and done == [])
out["adopt"] = "#55 added\n"
r.label_orphans([{"number": 1}])
done = json.load(open(tmp + "/st/label-orphans.json"))
check("really added: done", done == [55])
sys.exit(1 if fails else 0)
