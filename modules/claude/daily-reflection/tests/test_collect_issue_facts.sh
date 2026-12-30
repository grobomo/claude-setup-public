#!/bin/sh
# test_collect_issue_facts.sh: canned issues, no network.
# Prints "passed N, failed M"; exit 1 on any failure.
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
python3 -I - "$HERE/collect-issue-facts.py" <<'PY'
import datetime as d, importlib.util as u, sys, os
s = u.spec_from_file_location("c", sys.argv[1])
c = u.module_from_spec(s); s.loader.exec_module(c)
NOW = d.datetime(2026, 12, 12, 12, tzinfo=d.timezone.utc)
def ev(t, a=None, b=None):
    if a is None:
        return {"__typename": "ReopenedEvent", "createdAt": t}
    return {"__typename": "ProjectV2ItemStatusChangedEvent",
            "createdAt": t, "previousStatus": a, "status": b}
def iss(n, lab, st, cr, cl=None, evs=()):
    return {"number": n, "title": "t", "state": st,
            "createdAt": cr, "closedAt": cl,
            "labels": {"nodes": [{"name": x} for x in lab]},
            "timelineItems": {"nodes": list(evs)}}
I = [iss(1, ["ux", "pinned"], "OPEN", "2026-12-12T00:00:00Z",
         evs=[ev("2026-12-12T02:00:00Z", "Queued", "Now"),
              ev("2026-12-12T03:00:00Z", "Now", "Queued")]),
     iss(2, ["bug"], "CLOSED", "2026-12-01T00:00:00Z",
         "2026-12-12T01:00:00Z",
         evs=[ev("2026-12-12T00:30:00Z")]),
     iss(3, [], "OPEN", "2026-12-01T00:00:00Z",
         evs=[ev("2026-12-05T00:00:00Z", "Queued", "Now")])]
I[0]["body"] = "[L4 router] first\nmore"
I[1]["body"] = "[L2 support] x"
ok = bad = 0
def t(name, cond):
    global ok, bad
    print(("ok  " if cond else "FAIL ") + name)
    ok += bool(cond); bad += not cond
f = c.facts(I, NOW, 1)
C = f["counts"]
t("ux open+new", C["ux"] == {"open": 1, "new": 1, "closed": 0})
t("bug closed", C["bug"]["closed"] == 1 and C["bug"]["open"] == 0)
t("reopened in window", f["reopened"] == [2])
t("unlabelled open", f["unlabelled"] == [3])
t("column hours", f["median_hours"] == {"Queued": 2.0, "Now": 1.0})
t("old move ignored", sum(f["moves"].values()) == 2)
f7 = c.facts(I, NOW, 10)
t("window 10d", f7["moves"]["Queued"] == 2)
m = c.markdown(f)
t("#2406 no code fence, each line 20+ chars", "```" not in m
  and all(len(x) >= 20 for x in m.splitlines()))
t("#2406 labelled lines", "Type none: open 1, new 0, closed 0" in m
  and "Median hours in Queued: 2.0 (1 moves)" in m
  and "Reopened in the last 1 day(s): #2" in m
  and "Open cards with no type label: #3" in m)
t("#2406 reopened none is labelled", "Reopened in the last 1 day(s): none"
  in c.markdown(c.facts(I[:1], NOW, 1)))
O = f["openers"]
t("#2086 opener tag", O["[L4 router]"] == {"open": 1, "new": 1, "closed": 0}
  and O["[L2 support]"]["closed"] == 1)
t("#2086 missing body is untagged", O["untagged"]["open"] == 1)
t("#2086 tag only on first line", c.opener({"body": "hi\n[L1 x]"}) == "untagged")
t("#2086 markdown lines", "Opener [L4 router]: new 1, closed 0, open 1" in c.markdown(f)
  and "New issues under a named opener: 1 of 1" in c.markdown(f))
t("bad args->2", c.main(["x"], lambda r: I, NOW) == 2)
t("bad days->2", c.main(["o/r", "--days"], lambda r: I, NOW) == 2)
def boom(r): raise OSError("no gh")
t("fetch fail->2", c.main(["o/r"], boom, NOW) == 2)
t("ok->0", c.main(["o/r", "--json"], lambda r: I, NOW) == 0)
print(f"passed {ok}, failed {bad}")
sys.exit(1 if bad else 0)
PY
