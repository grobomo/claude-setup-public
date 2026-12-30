#!/usr/bin/python3 -I
"""#2230: weekly, monthly, yearly reflection. Fake runner, fixture state."""
import atexit, shutil, datetime, importlib.util, json, os, tempfile, types

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
fails = 0


def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond


spec = importlib.util.spec_from_file_location(
    "rp", os.environ.get("RP_PATH") or os.path.join(D, "run-periodic-reflection.py"))
rp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rp)
S = os.path.join(T, "state")
rp.RDR.STATE = S
rp.RDR.STOP_ALL = os.path.join(T, "none")
rp.RDR.PACE = ""
calls = []


def fake(cmd, cwd=None, timeout=None):
    """Records what the model would see: cwd files, the prompt, the model."""
    seen = {}
    for root, _, fs in os.walk(cwd):
        for f in fs:
            p = os.path.join(root, f)
            seen[os.path.relpath(p, cwd)] = open(p).read()
    calls.append({"model": cmd[cmd.index("--model") + 1], "files": seen,
                  "prompt": cmd[cmd.index("--append-system-prompt") + 1]})
    return types.SimpleNamespace(returncode=0, stderr="", stdout=json.dumps(
        {"result": "## 1. Idea\nbody", "total_cost_usd": 0.1}))


def put(*parts, text="x"):
    p = os.path.join(S, *parts)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w").write(text)


def go(level, today):
    calls.clear()
    return rp.main([level, "o/r", "--today", today], runner=fake,
                   now=datetime.datetime(2026, 1, 1))


# friction history for the trend: rising user
H = os.path.join(T, "hist.jsonl")
t0 = datetime.date(2026, 12, 27)
with open(H, "w") as f:
    for age in range(14):
        n = 10 if age < 7 else 4
        f.write(json.dumps({"day": (t0 - datetime.timedelta(age)).isoformat(),
                            "user": "w2", "blocks": n, "errors": n, "streaks": 0,
                            "reasons": [[n, "hook error: A"]]}) + "\n")
os.environ["FRICTION_HISTORIES"] = H

# d: weekly gets the week's daily reflections and the trend
for i in range(1, 8):
    day = (datetime.date(2026, 12, 28) - datetime.timedelta(i)).isoformat()
    put(day, "patterns.md", text="daily pattern " + day)
    put(day, "proposals.md", text="daily proposal " + day)
put("2026-12-10", "patterns.md", text="too old")
rc = go("weekly", "2026-12-28")
f = calls[0]["files"] if calls else {}
daily = [k for k in f if k.startswith("daily/")]
check("d weekly runs: 14 daily files, none older than 7 days",
      rc == 0 and len(daily) == 14 and not any("2026-12-10" in k for k in daily))
check("d weekly gets the friction trend", "RISING" in f.get("friction-trend.txt", ""))
check("d two stages: sonnet then opus",
      [c["model"] for c in calls] == ["sonnet", "opus"])
check("d opus prompt asks for the Ideal system part",
      "## Ideal system" in calls[1]["prompt"] and "gap from today" in calls[1]["prompt"])
out = os.path.join(S, "weekly", "2026-12-28")
check("d output has facts, patterns, proposals like a daily folder",
      all(os.path.exists(os.path.join(out, n)) for n in
          ("facts.md", "patterns.md", "proposals.md")))
check("d costs.log line starts with the folder name",
      open(os.path.join(S, "weekly", "costs.log")).read().startswith("2026-12-28 "))
go("weekly", "2026-12-28")
check("d second run the same day: nothing", calls == [])

# e: monthly reads the month's weeklies, only on day 1
put("weekly", "2026-12-07", "patterns.md", text="w1")
put("weekly", "2026-12-21", "proposals.md", text="w3")
put("weekly", "2026-11-30", "patterns.md", text="other month")
rc = go("monthly", "2026-12-15")
check("e monthly not on day 15: nothing runs", rc == 0 and calls == [])
rc = go("monthly", "2027-01-01")
f = calls[0]["files"] if calls else {}
wk = sorted(k for k in f if k.startswith("weekly/"))
check("e monthly on day 1 reads December's weekly findings only",
      rc == 0 and wk == ["weekly/2026-12-07-patterns.md", "weekly/2026-12-21-proposals.md",
             "weekly/2026-12-28-patterns.md", "weekly/2026-12-28-proposals.md"])  # last two: test d's run
check("e monthly output folder is the month", os.path.isdir(os.path.join(S, "monthly", "2026-12")))

# f: yearly reads the year's monthlies, only on 1 Jan
put("monthly", "2026-03", "patterns.md", text="m3")
put("monthly", "2025-12", "patterns.md", text="last year")
rc = go("yearly", "2027-02-01")
check("f yearly not on 1 Feb: nothing runs", rc == 0 and calls == [])
rc = go("yearly", "2027-01-01")
f = calls[0]["files"] if calls else {}
check("f yearly on 1 Jan reads 2026's monthly findings only",
      rc == 0 and sorted(k for k in f if k.startswith("monthly/"))
      == ["monthly/2026-03-patterns.md", "monthly/2026-12-patterns.md",
         "monthly/2026-12-proposals.md"])  # last: test e's run
check("f yearly output folder is the year", os.path.isdir(os.path.join(S, "yearly", "2026")))

# no findings: skip, no model call
rc = go("yearly", "2031-01-01")
check("g no findings: skip, no model call", rc == 0 and calls == [])
check("g bad level: exit 2", rp.main(["daily", "o/r"], runner=fake) == 2)
raise SystemExit(1 if fails else 0)
