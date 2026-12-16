#!/usr/bin/env python3
"""test_ram_wait.py: the board says "waiting for RAM (free X MB, need
Y MB)" on the top Queued worker-ok card when the router's last
admission row refuses a start for RAM (#875).

Fake router-history.jsonl and fake board data. Read-only feature.
Run: python3 -I test_ram_wait.py   Prints PASS/FAIL and "failed N".
"""
import importlib.util, json, os, sys, tempfile, time
H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


app.STATE = d = tempfile.mkdtemp()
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
check("shadow row refusing for RAM", app.ram_wait(now) == WANT)
put(adm(30, False, RAM, kind="admission"))
check("enforcing row kind too", app.ram_wait(now) == WANT)
put(adm(30, True, "ok: ram 3000 MB >= 2500, running 1 < 3"))
check("allowed -> ''", app.ram_wait(now) == "")
put(adm(30, False, "count: running 3 >= 3"))
check("refused for another reason -> ''", app.ram_wait(now) == "")
put(adm(60, False, RAM), adm(30, True, "ok: ram 3000 MB >= 2500, running 1 < 3"))
check("only the LAST admission row counts", app.ram_wait(now) == "")
put(adm(60, True, "ok: x"), adm(30, False, RAM),
    json.dumps({"time": int(now), "workers": {"claude2": {"state": "busy"}}}))
check("workers rows after it are skipped", app.ram_wait(now) == WANT)
put(adm(700, False, RAM))
check("stale row (router stopped) -> ''", app.ram_wait(now) == "")
put("not json", "[1,2]", '{"kind": "admission-shadow", "time": "x"}')
check("bad rows -> ''", app.ram_wait(now) == "")
put(adm(30, False, RAM.replace("900", "-40")))
check("negative free kept", "free -40 MB" in app.ram_wait(now))

# the board: only the top Queued worker-ok card carries it
def lab(*n):
    return [{"name": x} for x in n]


issues = [{"number": 1, "title": "a", "updated_at": "2026-12-16T01:00:00Z", "labels": lab("worker-ok"), "comments": 1},
          {"number": 2, "title": "b", "updated_at": "2026-12-16T02:00:00Z", "labels": lab("worker-ok"), "comments": 1},
          {"number": 3, "title": "c", "updated_at": "2026-12-16T03:00:00Z", "labels": lab(), "comments": 1},
          {"number": 4, "title": "d", "updated_at": "2026-12-16T04:00:00Z", "labels": lab("worker-ok"), "comments": 1}]
app.board = lambda full=False: {1: "Queued", 2: "Queued", 3: "Queued", 4: "Now"}
app.p0_read = lambda: None
app.now_workers = lambda: {}
app.heartbeat_routes = lambda: {}
app.status_blocks = lambda: []
app.github_lists = lambda fresh=False: ({}, issues)
app.queue_order.load = lambda s: []


def ys():
    return {r["n"]: r["y"] for r in app.issue_list()}


app.ram_wait = lambda now=None: ""
check("no refusal: no card has a line", set(ys().values()) == {""})
app.ram_wait = lambda now=None: WANT
y = ys()
check("exactly one card has the line", sum(1 for v in y.values() if v) == 1)
top = [n for n, v in y.items() if v]
check("it is a Queued worker-ok card (not #3 unlabelled, not #4 Now)", top and top[0] in (1, 2))
print("failed", fails)
sys.exit(1 if fails else 0)
