#!/usr/bin/env python3
"""test_today_row.py: the "today" status row (#1916).

Fixed clock: NOW = 2026-12-10 18:00Z = 12:00 in America/Chicago, so
local midnight is 06:00Z. Fake git repo (commit dates set), fake cards
and router history; no network.
Run: python3 -I test_today_row.py   Prints PASS/FAIL and "failed N".
"""
import atexit, shutil, subprocess
import importlib.util, json, os, tempfile, time

H = os.path.dirname(os.path.abspath(__file__))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
NOW = 1796925600  # 2026-12-10T18:00:00Z
MID = 1796882400  # 2026-12-10T06:00:00Z, Chicago midnight


def git(*a, date=None):
    env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@x",
               GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@x")
    if date:
        env["GIT_COMMITTER_DATE"] = env["GIT_AUTHOR_DATE"] = date
    subprocess.run(["git", "-C", T + "/r"] + list(a), env=env, check=True,
                   capture_output=True)


os.makedirs(T + "/r")
git("init", "-q")
for i, d in enumerate(["2026-12-10T05:00:00Z",   # yesterday in Chicago
                       "2026-12-10T07:00:00Z", "2026-12-10T10:00:00Z"]):
    git("commit", "-q", "--allow-empty", "-m", f"#{i} change", date=d)


def card(n, moves):
    return {"number": n, "title": "c", "created": "2026-12-09T00:00:00Z",
            "closed": None, "labels": ["worker-ok"],
            "moves": [[t, a, b] for t, a, b in moves]}


cards = [
    card(1, [("2026-12-10T08:00:00Z", "Now", "Verify")]),   # done today
    card(2, [("2026-12-10T05:00:00Z", "Now", "Verify")]),   # done yesterday
    card(3, [("2026-12-10T07:00:00Z", "Now", "Verify"),
             ("2026-12-10T09:00:00Z", "Verify", "Queued"),
             ("2026-12-10T10:00:00Z", "Queued", "Now")])]   # sent back
json.dump(cards, open(T + "/c.json", "w"))
open(T + "/rh.jsonl", "w").write(
    '{"time":%d,"workers":{"a":{"state":"busy"},"b":{"state":"no-cards"}}}\n'
    '{"time":%d,"workers":{"a":{"state":"busy"},"b":{"state":"no-cards"}}}\n'
    % (MID + 3600, NOW - 60))
os.environ.update(FLOW_CARDS_FILE=T + "/c.json", ROUTER_HISTORY=T + "/rh.jsonl",
                  STATE_DIR=T, TODAY_GIT_DIR=T + "/r")
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


check("midnight is Chicago, not UTC", app.today_start(NOW) == (MID, "2026-12-10"))
check("just after UTC midnight is still yesterday there",
      app.today_start(MID - 3600 * 5)[1] == "2026-12-09")
check("merged counts today's commits only", app.today_merged(MID, NOW) == 2)
check("before first refresh: loading", app.today_row(NOW)["v"] == "loading")
app._TODAY.update(t=0.0, d=None, busy=False, day="")
app.today_cached(NOW, wait=True)
r = app.today_row(NOW)
print("row:", r)
check("row numbers", r["v"] == "2 merged, 2 done, busy 50%, 1 redo")
check("row key", r["k"] == "today")
check("row fits a phone line group", max(len(w) for w in r["v"].split(", ")) <= 20)
app._TODAY["busy"] = True  # no background refresh in this check
check("next day hides yesterday's numbers", app.today_row(NOW + 86400)["v"] == "loading")
app._TODAY["busy"] = False
os.environ["TODAY_GIT_DIR"] = T + "/nogit"
app._TODAY.update(t=0.0, d=None, busy=False, day="")
app.today_cached(NOW, wait=True)
check("git failure shows ? not a crash", app.today_row(NOW)["v"].startswith("? merged"))
print("failed %d" % fails)
