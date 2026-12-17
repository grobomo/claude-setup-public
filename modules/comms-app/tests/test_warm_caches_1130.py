#!/usr/bin/env python3
"""test_warm_caches_1130.py: no cold waits after a restart (#1130).
Real HTTP server, slow stubbed GitHub and schedule script (5 s):
first /api/sched-runs and /api/list answer under 1 s with warming;
after the startup warm they return data. approvals() is
stale-while-revalidate with one refresh thread.
Run: python3 -I test_warm_caches_1130.py   Prints PASS/FAIL, "failed N".
"""
import atexit, http.client, importlib.util, inspect, json, os, shutil, sys, tempfile, threading, time

H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
fake = os.path.join(d, "fake.py")
open(fake, "w").write("import time\ntime.sleep(5)\nprint('{\"jobs\": []}')\n")
app.SCHED = fake
app.LOGIN = type("L", (), {"valid": lambda s, c: True, "enabled": False})()
app.board = lambda full=False, raw=False: {}
app.p0_read = lambda: None
app.now_workers = lambda: {}
app.heartbeat_routes = lambda: []
app.status_blocks = lambda: []
app.prefetch_issues = lambda rows: None
runs = []


def slow_issues():
    time.sleep(5)
    return [{"number": 1, "title": "t", "labels": [], "body": "", "comments": 0,
             "updated_at": "2026-01-01T00:00:00Z", "created_at": "2026-01-01T00:00:00Z"}]


app.open_issues = slow_issues
app.newest_comments = lambda: {}
app.open_asks = lambda a, i: {}


def slow_gh(*a, **k):
    runs.append(1)
    time.sleep(1)
    return {"workflow_runs": [{"name": "w", "html_url": "https://github.com/o/r/actions/runs/1"}]}


app.gh = slow_gh
app.APPROVE_REPOS = ["o/r"]
srv = app.http.server.ThreadingHTTPServer(("127.0.0.1", 0), app.H)
threading.Thread(target=srv.serve_forever, daemon=True).start()


def get(path):
    t = time.time()
    c = http.client.HTTPConnection("127.0.0.1", srv.server_address[1], timeout=20)
    c.request("GET", path)
    r = c.getresponse()
    return time.time() - t, r.status, r.getheader("X-Warming"), r.read().decode()


app.warm_caches()  # what main() does after the server binds
dt, st, w, b = get("/api/sched-runs")
check("cold /api/sched-runs < 1 s, warming (%.2f)" % dt, dt < 1 and st == 200 and json.loads(b).get("warming") is True)
dt, st, w, b = get("/api/list")
check("cold /api/list < 2 s, X-Warming, empty (%.2f)" % dt, dt < 2 and w == "1" and b == "[]")
dt, st, w, b = get("/api/approvals")
check("cold /api/approvals < 1 s (%.2f)" % dt, dt < 1 and st == 200)
time.sleep(5.5)
dt, st, w, b = get("/api/sched-runs")
check("warm /api/sched-runs has data, no warming", "warming" not in json.loads(b) and dt < 1)
dt, st, w, b = get("/api/list")
check("warm /api/list has rows, no X-Warming", w is None and len(json.loads(b)) == 1 and dt < 1)
dt, st, w, b = get("/api/approvals")
check("warm /api/approvals has the run", json.loads(b) == [{"name": "w", "url": "https://github.com/o/r/actions/runs/1"}])

# approvals(): stale copy at once, one refresh thread
app.APPROVALS_TTL = 0.2
time.sleep(0.3)
n0 = len(runs)
t = time.time()
ths = [threading.Thread(target=app.approvals) for _ in range(6)]
[x.start() for x in ths]
[x.join() for x in ths]
check("stale approvals() returns at once (%.2f)" % (time.time() - t), time.time() - t < 0.5)
time.sleep(1.5)
check("one refresh only (%d gh calls)" % (len(runs) - n0), len(runs) - n0 == 1)

# a failed first schedule read: error shown, retry not at once
app._SCHED.clear()
app._SCHED_BUSY.clear()
app.SCHED = os.path.join(d, "missing.py")
app._SCHED_NEXT[0] = 0
app.schedule_data()
time.sleep(1)
try:
    app.schedule_data()
    check("failed first read raises", False)
except RuntimeError:
    check("failed first read raises", True)
check("main() starts warm_caches", "warm_caches()" in inspect.getsource(app.main))
print("failed %d" % fails)
sys.exit(1 if fails else 0)
