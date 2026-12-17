#!/usr/bin/env python3
"""test_free_worker_row.py: a worker the router calls free shows idle (#854).

A fresh task line "#838 Running tests" on a worker whose router verdict is
no-cards (its run ended, PR open) must render as idle + the reason, not the
last step. A busy verdict or a running route keeps the task line.
Run: python3 -I test_free_worker_row.py   Prints PASS/FAIL and "failed N".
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


app.STATE = st = _tmp()
os.makedirs(os.path.join(st, "status"))
os.environ["CLAUDE_STATUS_DIRS"] = ""
now = time.time()
app.board = lambda full=False, raw=False: {838: "Now"}
app.has_now_card = lambda n: True
app.manager_name = lambda: "claude"
hb = os.path.join(st, "router-heartbeat.json")


def status(name, task):
    d = os.path.join(st, "status")
    json.dump({"name": name, "time": now - 120, "text": "Running tests"}, open(os.path.join(d, name + ".json"), "w"))
    json.dump({"time": now - 120, "task": task}, open(os.path.join(d, name + ".task"), "w"))


def beat(state, routes=(), age=0):
    json.dump({"time": now - age, "workers": {"claude2": {"state": state}}, "routes": list(routes)}, open(hb, "w"))


def row(n="claude2"):
    return [b for b in app.status_blocks() if b["name"] == n][0]


status("claude2", "#838 Running tests")
beat("busy")
r = row()
check("busy verdict: task line stays", r["task"] == "#838 Running tests" and not r["idle"])
beat("no-cards", [{"card": 838, "worker": "claude2", "state": "review", "pr": "u/pull/618"}])
r = row()
check("no-cards: idle, no task, no step", r["idle"] and r["task"] == "" and r["step"] == "")
check("no-cards: reason", r["why"] == "no cards queued")
check("no-cards: idle line", app.idle_text(r).endswith("(no cards queued); #838 waits for review"))
beat("cap")
check("cap: reason", row()["why"] == "PRs wait for review" and row()["idle"])
beat("no-cards", [{"card": 838, "worker": "claude2", "state": "running"}])
check("a running route keeps the task line", row()["task"] == "#838 Running tests")
beat("no-cards", age=700)
check("stale heartbeat: no change", row()["task"] == "#838 Running tests")
beat("p0-standby")
check("other states: no change", row()["task"] == "#838 Running tests")
for st_, why_ in (("exam-failed", "failed exam"), ("login-missing", "not logged in")):
    beat(st_)
    r = row()
    check(st_ + ": idle row says " + why_, r["idle"] and r["task"] == "" and r["why"] == why_)
    check(st_ + ": wake text", app.WAKE_STATE_TEXT[st_] == why_)
status("claude", "#838 Running tests")
json.dump({"time": now, "workers": {"claude": {"state": "no-cards"}}, "routes": []}, open(hb, "w"))
check("the manager is never forced idle", row("claude")["task"] == "#838 Running tests")
print("failed", fails)
sys.exit(1 if fails else 0)
