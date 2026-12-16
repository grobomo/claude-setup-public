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
t("38 cols in blocks", all(len(x) <= 38 for x in m.splitlines()))
t("no label row", "none" in m)
sys.path.insert(0, os.path.join(os.path.dirname(sys.argv[1]), "..", "..", "comms-app"))
import ask_rules
t("#629 facts pass the #440 guard", ask_rules.bad_commands(m) == [])
t("#629 bare fence would be refused",
  ask_rules.bad_commands(m.replace("```text", "```")) != [])
t("#629 no bare opening fence", all(
  x.strip() == "```" or x.startswith("```text") or
  not x.startswith("```") for x in m.splitlines())
  and m.count("```text") == m.count("```") // 2)
t("bad args->2", c.main(["x"], lambda r: I, NOW) == 2)
t("bad days->2", c.main(["o/r", "--days"], lambda r: I, NOW) == 2)
def boom(r): raise OSError("no gh")
t("fetch fail->2", c.main(["o/r"], boom, NOW) == 2)
t("ok->0", c.main(["o/r", "--json"], lambda r: I, NOW) == 0)
print(f"passed {ok}, failed {bad}")
sys.exit(1 if bad else 0)
PY
