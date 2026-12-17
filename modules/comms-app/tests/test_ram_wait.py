#!/usr/bin/env python3
"""test_ram_wait.py: the board says "waiting for RAM (free X MB, need
Y MB)" on the top Queued card the router would pick when the router's last
admission row refuses a start for RAM (#875).

Fake router-history.jsonl and fake board data. Read-only feature.
Run: python3 -I test_ram_wait.py   Prints PASS/FAIL and "failed N".
"""
import atexit, shutil
import importlib.util, json, os, sys, tempfile, time


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


app.STATE = d = _tmp()
F = os.path.join(d, "router-history.jsonl")
now = time.time()
RAM = "ram: 900 MB free after reserve and ramp-up < 2500"


def adm(age, allow, reason, kind="admission-shadow"):
    return json.dumps({"time": int(now - age), "kind": kind, "allow": allow, "reason": reason})


def put(*lines):
    with open(F, "w") as f:
        f.write("\n".join(lines) + "\n")


WANT = "waiting for RAM (free 900 MB, need 2500 MB)"
check("missing file -> ''", app.ram_wait(now) == "")
put(adm(30, False, RAM))
SHADOW = "RAM low (free 900 MB, need 2500 MB):\nwould wait once admission is on"
check("shadow row: says it would wait, not that it waits", app.ram_wait(now) == SHADOW)
put(adm(30, False, RAM, kind="admission"))
check("enforcing row: waiting for RAM", app.ram_wait(now) == WANT)
put(adm(30, True, "ok: ram 3000 MB >= 2500, running 1 < 3"))
check("allowed -> ''", app.ram_wait(now) == "")
put(adm(30, False, "count: running 3 >= 3"))
check("refused for another reason -> ''", app.ram_wait(now) == "")
put(adm(60, False, RAM), adm(30, True, "ok: ram 3000 MB >= 2500, running 1 < 3"))
check("only the LAST admission row counts", app.ram_wait(now) == "")
put(adm(60, True, "ok: x"), adm(30, False, RAM),
    json.dumps({"time": int(now), "workers": {"claude2": {"state": "busy"}}}))
check("workers rows after it are skipped", app.ram_wait(now) == SHADOW)
put(adm(700, False, RAM))
check("stale row (router stopped) -> ''", app.ram_wait(now) == "")
put("not json", "[1,2]", '{"kind": "admission-shadow", "time": "x"}')
check("bad rows -> ''", app.ram_wait(now) == "")
put(adm(30, False, RAM.replace("900", "-40")))
check("negative free kept", "free -40 MB" in app.ram_wait(now))

# the board: the top Queued card the router would pick (no manager/blocked label)
def lab(*n):
    return [{"name": x} for x in n]


def mk(n, labels):
    return {"number": n, "title": "t", "updated_at": "2026-12-16T0%d:00:00Z" % n, "labels": lab(*labels), "comments": 1}


app.p0_read = lambda: None
app.now_workers = lambda: {}
app.heartbeat_routes = lambda: {}
app.status_blocks = lambda: []
app.queue_order.load = lambda s: []


def ys(issues, st):
    app.board = lambda full=False: st
    app.github_lists = lambda fresh=False: ({}, issues)
    return {r["n"]: r["y"] for r in app.issue_list()}


def tops(y):
    return [n for n, v in y.items() if v]


app.ram_wait = lambda now=None: ""
y = ys([mk(1, []), mk(2, [])], {1: "Queued", 2: "Queued"})
check("no refusal: no card has a line", set(y.values()) == {""})
app.ram_wait = lambda now=None: WANT
y = ys([mk(1, []), mk(2, []), mk(3, ["worker-ok"]), mk(4, [])], {1: "Queued", 2: "Queued", 3: "Queued", 4: "Now"})
check("exactly one card has the line", len(tops(y)) == 1)
check("it is a Queued card, not the Now one", tops(y)[0] in (1, 2, 3))
y = ys([mk(1, []), mk(2, [])], {1: "Queued", 2: "Queued"})
check("unlabelled Queued card gets the line (no worker-ok needed)", len(tops(y)) == 1)
y = ys([mk(1, ["manager"]), mk(2, ["blocked"]), mk(3, [])], {1: "Queued", 2: "Queued", 3: "Queued"})
check("manager and blocked cards do not; the unlabelled one does", tops(y) == [3])
y = ys([mk(1, ["manager"]), mk(2, ["blocked"])], {1: "Queued", 2: "Queued"})
check("only manager/blocked cards: no line", tops(y) == [])
print("failed", fails)
sys.exit(1 if fails else 0)
