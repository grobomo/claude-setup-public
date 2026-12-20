#!/usr/bin/env python3
"""test_now_why.py: a Now card with no running worker says why (#650).

Fake router heartbeat "routes" + status files; checks now_why, the
"y" field of issue_list, the idle banner text and the client text.
Run: python3 -I test_now_why.py   Prints PASS/FAIL and "failed N".
"""
import atexit, shutil
import importlib.util, json, os, re, sys, tempfile, time


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(H, "..", "serve-comms-app.py")
sp = importlib.util.spec_from_file_location("app", SRC)
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def blk(name, task="", idle=""):
    return {"name": name, "task": task, "step": "x", "idle": idle, "at": "13:12", "standby": False, "waits": 0}


R = lambda **k: {602: dict(card=602, worker="claude4", **k)}
why = app.now_why
check("review row", why(602, "claude4", [blk("claude4", idle="13:12")],
      R(state="review", pr="https://x/o/r/pull/414", user=False)) == "claude4: PR 414 waits for review (idle since 13:12)")
check("review row, protected PR: the manager's OK", why(602, "claude4", [], R(
      state="review", pr="https://x/o/r/pull/414", user=True)) == "claude4: PR 414 waits for the manager's OK (free for other cards)")
check("#1398 busy on the card beats a review row", why(602, "claude4", [blk("claude4", "#602 rebase")], R(
      state="review", pr="u/pull/5", user=True)) == "")
check("#1398 busy on another card: PR waits, worker free", why(602, "claude4", [blk("claude4", "#9 other")], R(
      state="review", pr="u/pull/5", user=True)) == "claude4: PR 5 waits for the manager's OK (free for other cards)")
check("#1398 idle worker + review: names PR and idle time", why(602, "claude4", [blk("claude4", idle="09:30")], R(
      state="review", pr="u/pull/1066", user=True)) == "claude4: PR 1066 waits for the manager's OK (idle since 09:30)")
check("new route, no task line on the card yet", why(602, "claude4", [blk("claude4", "#9 other")],
      R(state="running", pr="", user=False)) == "claude4: waiting to start")
check("idle worker, no route row", why(602, "claude4", [blk("claude4", idle="13:12")], {}) == "claude4: idle since 13:12")
check("running card: no reason row", why(602, "claude4", [blk("claude4", "#602 coding")],
      R(state="running", pr="", user=False)) == "")
check("running card, no heartbeat: no reason row", why(602, "claude4", [blk("claude4", "#602 coding")], {}) == "")
check("no worker known: nothing", why(602, "", [], {}) == "")

st = _tmp()
os.makedirs(os.path.join(st, "status"))
app.STATE = st
now = time.time()
hb = os.path.join(st, "router-heartbeat.json")


def beat(routes, t=None):
    with open(hb, "w") as f:
        json.dump({"time": t or now, "workers": {}, "routes": routes}, f)


def status(name, task, age=0):
    d = os.path.join(st, "status")
    json.dump({"name": name, "time": now - age, "text": "step"}, open(os.path.join(d, name + ".json"), "w"))
    json.dump({"time": now - age, "task": task}, open(os.path.join(d, name + ".task"), "w"))


app.board = lambda full=False, raw=False: {602: "Now", 603: "Now"}
iss = lambda n: {"number": n, "title": f"t{n}", "updated_at": "2026-12-15", "labels": [], "comments": 1}
app.github_lists = lambda fresh=False: ({}, [iss(602), iss(603)])
app.has_now_card = lambda n: True
os.environ["CLAUDE_STATUS_DIRS"] = ""
app.now_rule = lambda: type("R", (), {"now_numbers": staticmethod(lambda: [(602, "claude4"), (603, "claude3")])})
status("claude4", "#9 other card")
status("claude3", "#603 coding")
beat([{"card": 602, "worker": "claude4", "state": "review", "pr": "u/pull/414", "user": True}])
rows = {r["n"]: r for r in app.issue_list()}
check("issue_list: review card has the reason, colored by its worker",
      rows[602]["y"] == "claude4: PR 414 waits for the manager's OK (free for other cards)" and rows[602]["w"] == "claude4")
check("issue_list: running card has no reason", rows[603]["y"] == "" and rows[603]["w"] == "claude3")
beat([{"card": 602, "worker": "claude4", "state": "review", "pr": "u/pull/414", "user": True}], now - 1000)
check("stale heartbeat: no reason rows", all(r["y"] == "" for r in app.issue_list()))
os.remove(hb)
check("no heartbeat: no reason rows, page still lists", all(r["y"] == "" for r in app.issue_list()))

# idle banner links to the waiting card
status("claude4", "", age=2000)
beat([{"card": 602, "worker": "claude4", "state": "review", "pr": "u/pull/414", "user": False}])
b = [x for x in app.status_blocks() if x["name"] == "claude4"][0]
check("idle block carries the waiting card", b["waits"] == 602 and b["idle"])
check("idle line: '; #602 waits for review'", app.idle_text(b).endswith("; #602 waits for review"))
beat([])
b = [x for x in app.status_blocks() if x["name"] == "claude4"][0]
check("idle line unchanged without a review row", app.idle_text(b) == f"claude4: idle since {b['idle']}")

src = open(SRC, encoding="utf-8").read()
check("client draws .wy header in the worker color", 'el("div","wy",i.y)' in src and "wy.dataset.w=i.w" in src)
check("CSS styles .wy like a worker block", re.search(r"#nowl \.wy\[data-w\]\+li\[data-w\]", src) is not None)
check("idle banner link scrolls to the Now card", 'el("a","wl"' in src and "li[data-n=" in src)
print("failed", fails)
sys.exit(1 if fails else 0)
