#!/usr/bin/env python3
"""test_wake_result.py: the Wake button shows what happened (#826).

Fake router heartbeat for each result: started #N, no card, held
(memory gate), busy, paused, plus: no tick yet, a tick from before the
tap, the 30 s limit, the manager, and the remote idle time (starved).
Run: python3 -I test_wake_result.py   Prints PASS/FAIL and "failed N".
"""
import atexit, shutil
import importlib.util, json, os, sys, tempfile, time


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
# #944: manager_name() is $CLAUDE_STATUS_NAME or the login name. Pin it,
# so a worker login (claude2) is not taken for the manager row.
MGR = "mgr-test"
os.environ["CLAUDE_STATUS_NAME"] = MGR
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


app.STATE = d = _tmp()
HB = os.path.join(d, "router-heartbeat.json")
T0 = 1_000_000.0  # the tap


def beat(t, state, routes=(), starved=()):
    with open(HB, "w") as f:
        json.dump({"time": int(t), "workers": {"claude2": {"state": state}},
                   "routes": list(routes), "starved": list(starved)}, f)


def fresh(name="claude2"):
    app.WAKE_LAST.clear(); app.WAKE_RES.clear()
    app.WAKE_LAST[name] = T0


cases = [
    ("started", "busy", [{"card": 7, "worker": "claude2", "state": "running"},
                         {"card": 9, "worker": "claude3", "state": "running"}], "started #7"),
    ("busy, no running route", "busy", [], "busy"),
    ("no card", "no-cards", [], "no worker-ok card for claude2"),
    ("memory gate", "host-busy", [], "held: memory gate"),
    ("paused (Stop all)", "stop-all", [], "paused"),
    ("paused (Stop on row)", "stopped", [], "paused"),
    ("review cap", "cap", [], "held: PRs wait for review"),
    ("unknown state is shown as is", "weird", [], "weird"),
]
for label, st, routes, want in cases:
    fresh(); beat(T0 + 20, st, routes)
    got = app.wake_text("claude2", T0 + 25)
    check(f"{label} -> {want!r}", got == want)

fresh(); os.remove(HB)
check("no heartbeat yet -> waiting", app.wake_text("claude2", T0 + 5) == "Wake sent, waiting for the router")
fresh(); beat(T0 - 30, "no-cards")
check("tick from before the tap is not the answer", app.wake_text("claude2", T0 + 5).startswith("Wake sent, waiting"))
check("waiting for too long -> button back", app.wake_text("claude2", T0 + app.WAKE_WAIT + 1) == "")
fresh(); beat(T0 + 20, "no-cards")
check("result shown", app.wake_text("claude2", T0 + 21) != "")
beat(T0 + 140, "busy", [{"card": 5, "worker": "claude2", "state": "running"}])
check("a later tick does not change a shown result", app.wake_text("claude2", T0 + 45) == "no worker-ok card for claude2")
check("gone after 30 s -> button back", app.wake_text("claude2", T0 + 21 + app.WAKE_SHOW) == "")
app.WAKE_LAST.clear(); app.WAKE_RES.clear()
check("never tapped -> no text", app.wake_text("claude2", T0) == "")
fresh(MGR)
check("manager: plain 'Wake sent'", app.wake_text(MGR, T0 + 5) == "Wake sent")
check("manager: button back after a minute", app.wake_text(MGR, T0 + app.WAKE_GAP + 1) == "")

# remote idle time from starved.since
since = T0 - 600
beat(T0, "no-cards", starved=[{"worker": "claude5", "since": since}, "junk"])
want = time.strftime("%H:%M", time.localtime(since))
check("starved_since -> HH:MM", app.starved_since(T0 + 10) == {"claude5": want})
check("stale heartbeat -> {}", app.starved_since(T0 + 2000) == {})
os.remove(HB)
check("no heartbeat -> {}", app.starved_since(T0) == {})
with open(HB, "w") as f:
    f.write("not json")
check("bad heartbeat -> {}", app.starved_since(T0) == {} and app.wake_text("x", T0) == "")

# status_blocks: a worker with no status file (remote) gets the real idle time
now = time.time()
beat(now, "no-cards", starved=[{"worker": "claude5", "since": now - 600}])
with open(HB) as f:
    hb = json.load(f)
hb["workers"]["claude5"] = {"state": "no-cards"}
with open(HB, "w") as f:
    json.dump(hb, f)
app.WAKE_LAST.clear(); app.WAKE_RES.clear()
b = {x["name"]: x for x in app.status_blocks()}.get("claude5")
check("status_blocks: remote row has the real idle time, not ?",
      b is not None and b["idle"] == time.strftime("%H:%M", time.localtime(now - 600)))
print("failed", fails)
sys.exit(1 if fails else 0)
