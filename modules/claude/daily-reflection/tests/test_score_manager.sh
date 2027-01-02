#!/bin/sh
# Tests for score-manager.py (#325): stub history, PRs, queue.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'EOF'
import importlib.util, json, os, sqlite3, sys, types
d, t = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location(
    "s", os.path.join(d, "score-manager.py"))
s = importlib.util.module_from_spec(spec)
spec.loader.exec_module(s)
fails = 0

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

NOW = s.iso("2026-12-13T10:00:00Z")
H = 3600

def beat(ago, **w):
    return json.dumps({"time": NOW - ago, "workers": {
        k: {"state": v} for k, v in w.items()}})

# idle: 120 s beats; only cap and start-fails count
L = [beat(25 * H, w1="cap"),          # before the window
     beat(600, w1="cap", w2="busy"),
     beat(480, w1="start-fails", w2="no-cards"),
     beat(360, w1="busy", w2="cap"),
     beat(240, w1="limits", w2="busy"),
     beat(240, w1="limits", w2="busy"),  # duplicate beat
     "not json", '{"time": "x"}']
check("idle: cap + start-fails only, window, dedup",
      s.idle_minutes(L, NOW - 24 * H, NOW) ==
      {"w1": 4, "w2": 2})
check("idle: gap capped at 5 min (router off)",
      s.idle_minutes([beat(3 * H, w1="cap")], NOW - 24 * H, NOW)
      == {"w1": 5})
check("idle: no beat in window -> None",
      s.idle_minutes(L[:1], NOW - 24 * H, NOW) is None)

# #1061: cap with no worker-ok card queued is not idle time
def_q = lambda ago, q, **w: json.dumps({"time": NOW - ago, "queued_ok": q,
    "workers": {k: {"state": v} for k, v in w.items()}})
check("idle: empty queued_ok -> not counted",
      s.idle_minutes([def_q(240, [], w1="cap")], NOW - 24 * H, NOW)
      == {"w1": 0})
check("idle: queued_ok with cards -> counted",
      s.idle_minutes([def_q(240, [7], w1="cap")], NOW - 24 * H, NOW)
      == {"w1": 4})

# #916 starved: no-cards share of worker time (15 min cap)
SL = [beat(600, w1="no-cards", w2="busy"),   # 120 s each
      beat(480, w1="no-cards", w2="busy"),
      beat(360, w1="busy", w2="busy"),
      beat(240, w1="busy", w2="busy"),
      beat(120, w1="busy", w2="busy"),
      "junk"]
# 2 workers x 600 s = 1200 s; no-cards = 240 s -> 20 %
def sv(lines, lim=20):
    return s.starved_line(lines, NOW - 24 * H, NOW, lim)
check("starved: known share 20 %, equal is ok",
      sv(SL) == "- ok: starved: 20 % of worker time no-cards;"
      " limit 20 %")
check("starved: over the limit is OVER",
      sv(SL, 19).startswith("- OVER: starved: 20 %"))
# a 3 h gap counts 15 min: 900 s no-cards, 60 s busy -> 94 %
check("starved: 15 min cap on a long gap",
      "starved: 94 %" in sv([beat(3 * H, w1="no-cards"),
                             beat(60, w1="busy")], 60))
check("starved: empty history -> no data",
      sv([]).startswith("- no data: starved"))

PRS = [{"number": 5, "createdAt": "2026-12-13T04:00:00Z",
        "headRefName": "claude2/5-a"},
       {"number": 6, "createdAt": "2026-12-12T00:00:00Z",
        "headRefName": "claude1/6-mine"},
       {"number": 7, "createdAt": "2026-12-13T08:00:00Z",
        "headRefName": "claude3/7-b"}]
check("pr: oldest worker PR, manager branch ignored",
      s.oldest_pr(PRS, NOW) == (6.0, 5))
check("pr: none", s.oldest_pr(PRS[1:2], NOW) is None)
# #1063: a PR kept alive by many pushes still waits from its
# creation (PR 674: 9.6 h); a new push or comment must not reset it
_p = [{"number": 674, "headRefName": "claude3/844-x",
       "createdAt": "2026-12-12T23:24:00Z",
       "updatedAt": "2026-12-13T09:59:00Z"}]
check("pr: age counts from createdAt, not updatedAt (#1063)",
      round(s.oldest_pr(_p, NOW)[0], 1) == 10.6)

check("pr: a draft (held on purpose) is not counted (#2663)",
      s.oldest_pr([dict(PRS[0], isDraft=True)], NOW) is None
      and s.oldest_pr([dict(PRS[0], isDraft=True), PRS[2]], NOW)[1] == 7)

db = os.path.join(t, "secretary.db")
c = sqlite3.connect(db)
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, issue INTEGER,"
          " created TEXT, due TEXT, closed_at TEXT, status TEXT)")
c.executemany("INSERT INTO items VALUES(?,?,?,?,?,?)", [
    (1, 10, "2026-12-11T00:00:00Z", None, "2026-12-11T09:00:00Z",
     "done"),                                  # ended before window
    (2, 11, "2026-12-13T07:00:00Z", None, "2026-12-13T08:30:00Z",
     "done"),                                  # 90 min
    (3, 0, "2026-12-13T09:00:00Z", None, None, "given"),  # 60, open
    (4, 12, "2026-12-01T00:00:00Z", "2026-12-14T00:00:00Z", None,
     "waiting"),                               # reminder, not due
    (5, 13, "2026-12-13T09:50:00Z", None, "2026-12-13T09:55:00Z",
     "deferred")])
c.commit(); c.close()
check("item: longest wait in window, reminder from due",
      s.longest_item(db, NOW - 24 * H, NOW) == (90, 2, 11))

def ev(ago, event, key, streak=1):
    return json.dumps({"time": NOW - ago, "event": event, "key": key,
                       "streak": streak})
M = 60
W = [ev(25 * H, "seen", "manager:down"),            # before window
     ev(10 * M, "seen", "manager:down", 1),
     ev(9 * M, "seen", "manager:down", 2),
     ev(8 * M, "fixed", "manager:down"),            # 2 min
     ev(7 * M, "seen", "manager:down", 1),          # 2nd alarm
     ev(6 * M, "fixed", "manager:down"),            # 1 min
     ev(5 * M, "seen", "worker:w2 CRASHED: #3 x", 1),
     ev(4 * M, "seen", "worker:w3 idle", 1),
     ev(3 * M, "seen", "remote:h1:down", 1),
     ev(2 * M, "seen", "manager:restart", 1),
     ev(1 * M, "seen", "manager:abandoned", 1),
     "{bad", '{"time": 1}', "[]", "", ev(0, "mystery", "x")]
n, by, mx, bad = s.watchdog_alarms(W, NOW - 24 * H, NOW)
check("watchdog: count, by check, longest, bad lines",
      (n, mx, bad) == (7, 2, 3) and by == {
          "manager:down": 2, "worker": 2, "remote:down": 1,
          "manager:restart": 1, "manager:abandoned": 1})
check("watchdog: window edges inclusive",
      s.watchdog_alarms([ev(H, "seen", "a:b")], NOW - H, NOW)[0] == 1
      and s.watchdog_alarms([ev(0, "seen", "a:b")], NOW - H, NOW)[0] == 1
      and s.watchdog_alarms([ev(H + 1, "seen", "a:b")], NOW - H, NOW)[0] == 0
      and s.watchdog_alarms([ev(-1, "seen", "a:b")], NOW - H, NOW)[0] == 0)
def run_of(mins, fixed=False):
    r = [ev((mins + 1) * M, "seen", "a:b", 1)]
    r += [ev((mins + 1) * M - i * M, "seen", "a:b", i + 1)
          for i in range(1, mins + 1)]
    if fixed:
        r.append(ev(0, "fixed", "a:b"))
    return r
check("watchdog: open streak 29 vs 30 min",
      s.watchdog_alarms(run_of(29), NOW - H, NOW)[2] == 29 and
      s.watchdog_alarms(run_of(30), NOW - H, NOW)[2] == 30)
check("watchdog: fixed ends the streak",
      s.watchdog_alarms(run_of(5, True), NOW - H, NOW)[2] == 6)

wl = os.path.join(t, "w.log")
os.environ["P0_STEP_FEED"] = os.path.join(t, "nofeed")  # #4447
os.environ["P0_STEP_TITLES_CMD"] = "false"
check("score: no feed -> no-data uncarded line",
      "no data: user keys with no card" in s.uncarded_line(NOW))
fd = os.path.join(t, "feed.jsonl")
open(fd, "w").write(json.dumps({"kind": "delegate", "key": "dl-u",
    "priority": "user", "title": "x", "t": 1}) + chr(10))
os.environ["P0_STEP_FEED"] = fd
os.environ["P0_STEP_CLAIMS"] = os.path.join(t, "claims")
os.environ["P0_STEP_TITLES_CMD"] = "echo other"
check("score: old user key with no card is OVER",
      "OVER" in s.uncarded_line(NOW) and ": 1;" in s.uncarded_line(NOW))
os.environ["P0_STEP_TITLES_CMD"] = "echo dl-u: x"
check("score: carded user key -> 0",
      "OVER" not in s.uncarded_line(NOW) and ": 0;" in s.uncarded_line(NOW))
# #4797 (e): no P0_STEP_FEED: the feed is found through planner-feed.path
del os.environ["P0_STEP_FEED"]
os.environ["PLANNER_STATE_DIR"] = t
os.environ["P0_STEP_TITLES_CMD"] = "echo other"
open(os.path.join(t, "planner-feed.path"), "w").write(fd + chr(10))
check("score: feed found through planner-feed.path",
      "OVER" in s.uncarded_line(NOW) and ": 1;" in s.uncarded_line(NOW))
os.unlink(os.path.join(t, "planner-feed.path"))
check("score: no planner-feed.path -> no feed",
      "(no feed)" in s.uncarded_line(NOW))
os.environ["P0_STEP_FEED"] = os.path.join(t, "nofeed")
def sc():
    return s.score("o/r", 24, NOW, lambda c, **k: types.SimpleNamespace(
        returncode=0, stdout="[]"))
os.environ["WATCHDOG_LOG"] = os.path.join(t, "nolog")
check("score: no watchdog log -> one no-data line",
      "- no data: watchdog: no log\n" in sc())
open(wl, "w").close()
os.environ["WATCHDOG_LOG"] = wl
check("score: empty log -> no log", "- no data: watchdog: no log" in sc())
open(wl, "w").write("garbage\n{}\n")
check("score: only malformed -> ok, counted",
      "- ok: watchdog: 0 alarms, longest 0 min; limit 30; 2 bad "
      "lines skipped" in sc())
open(wl, "w").write("\n".join(run_of(29)) + "\n")
check("score: 29 min streak is ok",
      "- ok: watchdog: 1 alarms (a:b 1), longest 29 min" in sc())
open(wl, "w").write("\n".join(run_of(30)) + "\n")
check("score: 30 min streak is OVER",
      "- OVER: watchdog: 1 alarms (a:b 1), longest 30 min" in sc())
open(wl, "w").write("\n".join(W) + "\n")
check("score: top 3 only",
      "(manager:down 2, worker 2, manager:abandoned 1)" in sc())
os.environ["WATCHDOG_LOG"] = os.path.join(t, "nolog")

# L2 answers (#501): 2 auto_ask in window, 1 outside, 1 triage
import time
def l1(ago, **k):
    at = time.strftime("%Y-%m-%d %H:%M:%S %Z", time.localtime(NOW - ago))
    return json.dumps({"at": at, "issue": "#1", "posted": True, **k})
ll = os.path.join(t, "l1.log")
os.environ["L1_LOG"] = os.path.join(t, "nol1")
check("L2: no log -> no data, no crash",
      "- no data: L2 answers: no log\n" in sc())
open(ll, "w").write("\n".join([
    l1(H, auto_ask=True), l1(23 * H, auto_ask=True),
    l1(25 * H, auto_ask=True), l1(H, mode="triage")]) + "\n")
os.environ["L1_LOG"] = ll
check("L2: 2 in window, 1 old, 1 triage -> 2",
      "- ok: L2 answers: 2 in 24 h\n" in sc())
check("L2: window edges",
      s.l2_answers([l1(24 * H, auto_ask=True)], NOW - 24 * H, NOW)[0] == 1
      and s.l2_answers([l1(24 * H + 1, auto_ask=True)],
                       NOW - 24 * H, NOW)[0] == 0)
check("L2: auto_ask must be true, not truthy",
      s.l2_answers([l1(H, auto_ask="yes"), l1(H, auto_ask=False)],
                   NOW - 24 * H, NOW) == (0, 0))
open(ll, "w").write("garbage\n{}\n" + l1(H, auto_ask=True) + "\n")
check("L2: bad lines skipped and counted",
      "- ok: L2 answers: 1 in 24 h; 2 bad lines skipped" in sc())
open(ll, "w").write("")
check("L2: empty log -> 0", "- ok: L2 answers: 0 in 24 h" in sc())
os.environ["L1_LOG"] = os.path.join(t, "nol1")
os.environ["USAGE_CSV"] = os.path.join(t, "nousage")

hist = os.path.join(t, "h.jsonl")
open(hist, "w").write("\n".join(L) + "\n")
calls = []
def gh(out, rc=0):
    def go(cmd, **kw):
        calls.append(cmd)
        return types.SimpleNamespace(returncode=rc, stdout=out)
    return go
os.environ.update(ROUTER_HISTORY=hist, SECRETARY_DB=db,
                  SCORE_NOW=str(NOW))
txt = s.score("o/r", 24, NOW, gh(json.dumps(PRS)))
lines = txt.splitlines()
check("score: 8 lines; PR 6 h and item 90 min over defaults",
      lines[0] == "## Manager scorecard (24 h)" and
      [x.split(":")[0] for x in lines[2:]] ==
      ["- ok", "- ok", "- info", "- OVER", "- OVER", "- no data",
       "- no data", "- no data", "- no data"]
      and "item 2 (#11); limit 60" in lines[6])
check("score: gh gets the repo", calls[-1][-2:] == ["-R", "o/r"])
os.environ.pop("PUBLIC_REPO", None)
s.score("o/r", 24, NOW, gh("[]"), "p/pub")
check("#730 pr-repo arg wins", calls[-1][-2:] == ["-R", "p/pub"])
os.environ["PUBLIC_REPO"] = "e/pub"
s.score("o/r", 24, NOW, gh("[]"))
check("#730 env PUBLIC_REPO used", calls[-1][-2:] == ["-R", "e/pub"])
s.score("o/r", 24, NOW, gh("[]"), "p/pub")
check("#730 arg beats env", calls[-1][-2:] == ["-R", "p/pub"])
del os.environ["PUBLIC_REPO"]
s.score("o/r", 24, NOW, gh("[]"))
check("#730 neither -> board repo", calls[-1][-2:] == ["-R", "o/r"])
s.main(["o/r", "--pr-repo", "q/pub"], gh("[]"))
check("#730 main parses --pr-repo", calls[-1][-2:] == ["-R", "q/pub"])
check("#730 bad --pr-repo -> 2", s.main(["o/r", "--pr-repo", "x"]) == 2
      and s.main(["o/r", "--pr-repo"]) == 2)
os.environ.update(SCORE_IDLE_MIN="5", SCORE_PR_HOURS="5",
                  SCORE_ITEM_MIN="90")
txt = s.score("o/r", 24, NOW, gh(json.dumps(PRS)))
check("score: limits from env; equal is not over",
      "- OVER: workers idle 6 min while worker-ok cards were queued"
      " (w1 4, w2 2); limit 5" in txt
      and "- OVER: oldest open worker PR #5 waits 6.0 h; limit 5"
      in txt and "- ok: longest secretary item wait 90 min" in txt)
os.environ.update(ROUTER_HISTORY=os.path.join(t, "none"),
                  SECRETARY_DB=os.path.join(t, "none.db"))
txt = s.score("o/r", 24, NOW, gh("", 1))
check("score: missing sources -> 8 no-data lines, no OVER",
      txt.count("- no data:") == 8 and "OVER" not in txt)
txt = s.score("o/r", 24, NOW, gh('[{"number": 1, "headRefName": "claude2/1-x"}]'))
check("score: bad PR JSON -> no data",
      "- no data: worker PRs (bad JSON)" in txt)
check("main: bad args -> 2", s.main([]) == 2
      and s.main(["o/r", "--hours"]) == 2
      and s.main(["o/r", "--hours", "0"]) == 2)

# #781: usage-limited time is not the manager's fault
def csvrow(ago, h5, wk, reset=0):
    return [str(NOW - ago), str(h5), str(wk), str(NOW - reset)]
R = [csvrow(5 * H, 10, 50),
     csvrow(4 * H, 20, 100, -H),      # limited from -4 h
     csvrow(3 * H, 20, 100, -H),
     csvrow(2 * H, 20, 60),           # ends -2 h
     csvrow(90 * M, 100, 60),         # 5h limit -90 min ...
     ["x", "1", "2"], [str(NOW - 80 * M), "", "50"],  # bad rows
     csvrow(60 * M, 30, 60)]          # ... to -60 min
wins, mg = s.limit_windows(R, NOW)
check("limits: weekly and 5h windows, bad rows skipped",
      [(k, (b - a) // 60) for a, b, k in wins] ==
      [("weekly", 120), ("5h", 30)] and len(mg) == 2)
check("limits: open window ends at NOW or its reset",
      s.limit_windows([csvrow(H, 5, 100)], NOW)[0][0][1] == NOW and
      s.limit_windows([csvrow(H, 5, 100, 30 * M)], NOW)[0][0][1]
      == NOW - 30 * M)
# #795: the wake check logs "T,100,," / "T,,100," while blocked
wins, _ = s.limit_windows([[str(NOW - 70 * M), "", "100", ""],
                           csvrow(5 * M, 30, 60)], NOW)
check("limits: blocked row (weekly only) starts the window there",
      [(k, (b - a) // 60) for a, b, k in wins] == [("weekly", 65)])
wins, _ = s.limit_windows([[str(NOW - 70 * M), "100", "", ""]], NOW)
check("limits: blocked row (5h only), open -> runs to NOW",
      [(k, (b - a) // 60) for a, b, k in wins] == [("5h", 70)])
check("limits: empty field below 100 is still skipped (#271)",
      s.limit_windows([[str(NOW - 70 * M), "", "50", ""]], NOW) == ([], []))
check("limits: no rows -> no windows",
      s.limit_windows([], NOW) == ([], []))
check("outside: inside, partial, none",
      s.outside(NOW - 3 * H, NOW - 2 * H, mg) == 0 and
      s.outside(NOW - 5 * H, NOW - 3 * H, mg) == 3600 and
      s.outside(NOW - H, NOW, mg) == 3600)
# item 7 waited 178 min
c = sqlite3.connect(db)
c.execute("INSERT INTO items VALUES(7, 14, ?, NULL, ?, 'done')",
          ("2026-12-13T05:02:00Z", "2026-12-13T08:00:00Z"))
c.commit(); c.close()
mg2 = [[NOW - 5 * H, NOW - 2 * H]]
check("item: wait fully in window -> not counted",
      s.longest_item(db, NOW - 24 * H, NOW, mg2)[:2] == (60, 3))
check("item: no windows -> unchanged",
      s.longest_item(db, NOW - 24 * H, NOW)[:2] == (178, 7))
mg3 = [[NOW - 6 * H, NOW - 4 * H]]
check("item: partial overlap -> only outside minutes",
      s.longest_item(db, NOW - 24 * H, NOW, mg3)[:2] == (120, 7))
WL = [ev(100 * M, "seen", "k:down", 1), ev(10 * M, "seen", "k:down", 9)]
check("watchdog: streak cut by window",
      s.watchdog_alarms(WL, NOW - 24 * H, NOW,
                        [[NOW - 100 * M, NOW - 40 * M]])[2] == 30
      and s.watchdog_alarms(WL, NOW - 24 * H, NOW)[2] == 90)
u = os.path.join(t, "usage.csv")
open(u, "w").write("\n".join(",".join(r) for r in R) + "\n")
os.environ.update(USAGE_CSV=u, SCORE_ITEM_MIN="60", SECRETARY_DB=db)
txt = s.score("o/r", 24, NOW, gh("[]"))
check("score: info lines, minutes by kind",
      "- info: manager usage-limited 120 min (weekly)" in txt
      and "- info: manager usage-limited 30 min (5h)" in txt)
check("score: limited item wait is ok",
      "- ok: longest secretary item wait 60 min, item 3;" in txt)
os.environ["USAGE_CSV"] = os.path.join(t, "nousage")
txt = s.score("o/r", 24, NOW, gh("[]"))
check("score: no CSV -> old wait + no data line",
      "wait 178 min, item 7 (#14); limit 60" in txt
      and "- no data: usage limits" in txt)
# #2087: under replies new the hub owns comment/issue items, so an
# open one is never given to the manager and its wait is not scored
db2 = os.path.join(t, "hub.db")
c = sqlite3.connect(db2)
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, issue INTEGER,"
          " created TEXT, due TEXT, closed_at TEXT, status TEXT,"
          " kind TEXT)")
c.executemany("INSERT INTO items VALUES(?,?,?,?,?,?,?)", [
    (1, 10, "2026-12-13T04:00:00Z", None, None, "waiting", "comment"),
    (2, 11, "2026-12-13T05:00:00Z", None, None, "waiting", "issue"),
    (3, 12, "2026-12-13T08:00:00Z", None, None, "given", "alert"),
    (4, 13, "2026-12-13T06:00:00Z", None, "2026-12-13T07:00:00Z",
     "done", "comment")])
c.commit(); c.close()
check("item: hub off -> open hub item counts",
      s.longest_item(db2, NOW - 24 * H, NOW)[:2] == (360, 1))
check("item: hub on -> open hub kinds skipped, closed one counts",
      s.longest_item(db2, NOW - 24 * H, NOW, (), True)[:2] == (120, 3))
sd = os.path.join(t, "st"); os.makedirs(os.path.join(sd, "cutover"))
s.STATE = sd
check("hub_owns_items: no switch file -> False", not s.hub_owns_items())
for w, want in (("old", False), ("shadow", False), ("new", True),
                ("retired", True)):
    open(os.path.join(sd, "cutover", "replies"), "w").write(w + "\n")
    check("hub_owns_items: " + w, s.hub_owns_items() == want)
os.environ.update(USAGE_CSV=os.path.join(t, "nousage"),
                  SECRETARY_DB=db2)
txt = s.score("o/r", 24, NOW, gh("[]"))
check("score: replies new -> wait 120 min, item 3",
      "longest secretary item wait 120 min, item 3" in txt)
open(os.path.join(sd, "cutover", "replies"), "w").write("old\n")
txt = s.score("o/r", 24, NOW, gh("[]"))
check("score: replies old -> hub item 1 counts",
      "longest secretary item wait 360 min, item 1" in txt)
sys.exit(1 if fails else 0)
EOF
