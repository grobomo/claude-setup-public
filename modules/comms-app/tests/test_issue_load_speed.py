#!/usr/bin/env python3
"""test_issue_load_speed.py: opening an issue in the app stays fast
(#947: "tapping an issue takes up to 30 s"). A performance test with
stubs, no network: every gh call takes GH_S seconds, `board list`
takes BOARD_S seconds. An open may cost one gh round trip (issue and
first comment page read at once), never the board read or the quota
check (both run in the background). Run:
python3 -I test_issue_load_speed.py   Prints PASS/FAIL and "failed N".
"""
import importlib.util, os, stat, sys, tempfile, threading, time
H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0
GH_S, BOARD_S = 0.5, 3.0
# budget: one gh round trip plus slack; two in a row (the old serial
# read) or any board wait is over it
BUDGET = GH_S * 1.6


def check(name, ok, detail=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name + (f" ({detail})" if detail else ""))
    fails += 0 if ok else 1


d = tempfile.mkdtemp()
app.STATE = d
open(os.path.join(d, "board-snapshot.txt"), "w").write("#8 [Queued] other\n")
B = os.path.join(d, "board")
open(B, "w").write(f"#!/bin/sh\nsleep {BOARD_S}\necho '#7 [Verify] seven'\n"
                   f"echo built >> {d}/board.log\n")
os.chmod(B, stat.S_IRWXU)
app.BOARD = B
CACHE = os.path.join(d, "reception-board.txt")
open(CACHE, "w").write("#7 [Parked] seven\n")
os.utime(CACHE, (1, 1))  # older than BOARD_MAX_AGE: due for a rebuild

calls, lock = [], threading.Lock()


def fake_gh(path, *a, **k):
    with lock:
        calls.append(path)
    time.sleep(GH_S)
    if path == "rate_limit":
        return {"resources": {"core": {"remaining": 4000}}}
    if "/comments" in path:
        return [{"id": 1, "created_at": "2026-12-16T00:00:00Z", "body": "hi"}]
    return {"title": "seven", "html_url": "u", "created_at": "2026-12-16T00:00:00Z",
            "body": "b", "labels": [], "state": "open"}


app.gh = fake_gh
app.QUOTA["t"] = 0  # quota check due as well

t = time.monotonic()
got = app.issue_cached(7)
s = time.monotonic() - t
check(f"S1 first open with a stale board cache: under {BUDGET:.1f} s", s < BUDGET, f"{s:.2f} s")
check("S2 the open still returns the issue", got["title"] == "seven" and got["total"] == 2)
check("S3 stale board copy used meanwhile (Parked)", got["status"] == "Parked", got["status"])
app.ISSUE_CACHE[(7, 5)]["t"] -= 10  # cached but older than ISSUE_TTL
t = time.monotonic()
app.issue_cached(7)  # reads the quota (due): in the background
s = time.monotonic() - t
check(f"S3b re-read with quota check due: under {BUDGET:.1f} s", s < BUDGET, f"{s:.2f} s")

t = time.monotonic()
app.ISSUE_CACHE.clear()
for _ in range(3):  # three opens while the board build runs
    app.issue_cached(7)
    app.ISSUE_CACHE.clear()
time.sleep(BOARD_S + 0.5)
n_builds = len(open(os.path.join(d, "board.log")).read().split())
check("S4 a burst of opens runs one board build", n_builds == 1, f"{n_builds} builds")
check("S5 the background build replaced the cache", "[Verify]" in open(CACHE).read())
check("S6 the background quota check ran", "rate_limit" in calls)

# no cache at all: the first open waits once (nothing else to show)
os.remove(CACHE)
t = time.monotonic()
app.ISSUE_CACHE.clear()
app.issue_cached(7)
s = time.monotonic() - t
check("S7 no cache at all: waits for the board", s >= BOARD_S, f"{s:.2f} s")

# a gh error on the issue read still reaches the caller
def bad_gh(path, *a, **k):
    if "/comments" in path:
        return []
    raise RuntimeError("gh down")


app.gh = bad_gh
app.ISSUE_CACHE.clear()
try:
    app.issue(7)
    check("S8 issue read error is raised", False)
except RuntimeError as e:
    check("S8 issue read error is raised", "gh down" in str(e))
print(f"failed {fails}")
sys.exit(1 if fails else 0)
