#!/usr/bin/env python3
"""test_idle_no_worker_cards.py: idle reason counts the queued cards
workers may not take (#938). Run: python3 -I test_idle_no_worker_cards.py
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


def card(n, *labels):
    return {"number": n, "labels": [{"name": l} for l in labels]}


# 1 worker-ok queued (not counted), 2 manager, 3 blocked, 4 no label,
# 5 Now, 6 Queued but asked (Needs decision), 7 a PR
issues = [card(1, "worker-ok"), card(2, "manager"), card(3, "blocked"), card(4),
          card(5), card(6), dict(card(7), pull_request={})]
cols = {1: "Queued", 2: "Queued", 3: "Backlog", 4: "", 5: "Now", 6: "Queued", 7: "Queued"}
app.board = lambda full=False, raw=False: cols
app.github_lists = lambda fresh=False, cached_only=False: ({6: ("decision", 1)}, issues)
check("count: 3 not-worker-ok Queued cards", app.queued_not_worker_ok() == 3)
check("text n=3", app.idle_no_cards_text(3) == "no worker cards; 3 queued: manager/blocked")
check("text n=0 keeps the plain text", app.idle_no_cards_text(0) == "no cards queued")


def boom(fresh=False, cached_only=False):
    raise OSError("gh down")


app.github_lists = boom
check("error -> 0", app.queued_not_worker_ok() == 0)
app.github_lists = lambda fresh=False, cached_only=False: ({6: ("decision", 1)}, issues)

app.STATE = st = _tmp()
os.makedirs(os.path.join(st, "status"))
os.environ["CLAUDE_STATUS_DIRS"] = ""
now = time.time()
app.has_now_card = lambda n: True
app.manager_name = lambda: "claude"
json.dump({"name": "claude2", "time": now - 2000, "text": "x"}, open(os.path.join(st, "status", "claude2.json"), "w"))
json.dump({"time": now, "workers": {"claude2": {"state": "no-cards"}}, "routes": []}, open(os.path.join(st, "router-heartbeat.json"), "w"))
r = [b for b in app.status_blocks() if b["name"] == "claude2"][0]
check("row says the count", r["why"] == "no worker cards; 3 queued: manager/blocked")
check("idle line", app.idle_text(r).endswith("(no worker cards; 3 queued: manager/blocked)"))
issues[:] = [card(1, "worker-ok")]
r = [b for b in app.status_blocks() if b["name"] == "claude2"][0]
check("nothing else queued: plain text", r["why"] == "no cards queued")
print("failed", fails)
sys.exit(1 if fails else 0)
