#!/usr/bin/python3 -I
"""#3936: the six retro questions. Fixture day folder, fake model."""
import datetime, importlib.util, json, os, shutil, sqlite3, sys, tempfile

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
T = tempfile.mkdtemp()
fails = 0


def load(n, f):
    s = importlib.util.spec_from_file_location(n, os.path.join(D, f))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond


ri = load("ri", "retro_inputs.py")
DAY = "2026-12-27"
st = os.path.join(T, "state")
os.makedirs(st)
open(os.path.join(st, "deploy-main.log"), "w").write(
    DAY + " 01:00:00 deployed abc\n" + DAY + " 02:00:00 WARN heal failed\n"
    "2026-12-26 01:00:00 old\n")
# the watchdog writes epoch seconds as "time" (check-office.py event())
ep = int(datetime.datetime(2026, 12, 27, 12, 0).timestamp())
ep_old = int(datetime.datetime(2026, 12, 26, 12, 0).timestamp())
open(os.path.join(st, "watchdog.log"), "w").write("".join(
    json.dumps({"time": t, "event": "seen", "key": k}) + "\n"
    for t, k in ((ep, "relay:unsent"), (ep, "relay:unsent"),
                 (ep_old, "old:key"))))
# the merge sweep and planner log to the journal, not to files
units = []


def fake_journal(unit, day):
    units.append((unit, day))
    return {"claude-merge-sweep.service": "a\nb failed\nc\n",
            "planner-run-run.service": "p1\n\nERROR p2\np3 refused\n"
            }.get(unit, "")


ri.journal_text = fake_journal
c = sqlite3.connect(os.path.join(st, "secretary.db"))
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, kind TEXT, status "
          "TEXT, created TEXT, closed_at TEXT, note TEXT)")
c.execute("INSERT INTO items VALUES(1,'ask','done','%sT01:00:00Z',"
          "'%sT03:00:00Z','twin: x')" % (DAY, DAY))
c.commit()
c.close()
hook = os.path.join(T, "hook.log")
open(hook, "w").write(DAY + " 04:00:00 stop: aa block: WAITING (x)\n")
out = os.path.join(T, "day")
os.makedirs(out)
f = ri.gather_retro(out, DAY, hook, st)
check("jobs: deploy counts 2 lines, 1 failure",
      any("deploy-main: 2 log lines, 1 failure" in l for l in f["jobs.txt"]))
check("jobs: merge sweep read from its journal unit, 1 failure",
      any("merge-sweep: 3 journal lines, 1 failure" in l
          for l in f["jobs.txt"]) and units[0][1] == DAY)
check("jobs: planner journal counts 3 lines (blank skipped), 2 failures",
      any("planner: 3 journal lines, 2 failure lines" in l
          for l in f["jobs.txt"])
      and ("planner-run-run.service", DAY) in units)
check("jobs: watchdog epoch time counts by local day (2, not 3)",
      any("watchdog: relay:unsent 2 alarms" in l for l in f["jobs.txt"])
      and not any("old:key" in l for l in f["jobs.txt"]))
check("secretary: kind/status and longest wait",
      "ask / done: 1 items" in f["secretary-day.txt"]
      and "longest item wait: 120 min" in f["secretary-day.txt"])
check("friction: one refusal line",
      f["friction.txt"][0].startswith("stop block"))

asked = []


def fake(p):
    asked.append(p)
    return "\n".join(f"## {i}. x\n\nfact (evidence 1: jobs.txt line 1)\n"
                     for i in range(1, 7))


txt = ri.answer(f, fake)
check("run on a fixture day writes six answers with a citation",
      all(("## %d. " % i) in txt for i in range(1, 7))
      and txt.count("(evidence 1: jobs.txt line 1)") == 6
      and "no data" not in txt)
check("the questions are the user's words",
      "most and the least useful or productive" in txt
      and "anything stuck or that you wish you did not have to do" in txt
      and "## 5. what are you grateful for today" in txt
      and "## 6. what are you proud of today" in txt)

# journal_text itself: the exact journalctl arguments
real = load("real", "retro_inputs.py")
got = []


def fake_run(cmd, **kw):
    import types
    got.append(cmd)
    return types.SimpleNamespace(returncode=0, stdout="ok\n")


real.subprocess.run = fake_run
check("journal_text asks the user journal for the day, DAY to NEXTDAY",
      real.journal_text("u.service", "2026-12-31") == "ok\n"
      and got[0][:8] == ["journalctl", "--user", "-u", "u.service",
                         "--since", "2026-12-31", "--until",
                         "2027-01-01"])

# input files removed: no data, no model call
empty = os.path.join(T, "empty")
os.makedirs(empty)
ri.journal_text = lambda unit, day: ""
g = ri.gather_retro(out, DAY, os.path.join(T, "none.log"), empty)
asked.clear()
txt = ri.answer(g, fake)
check("inputs removed: every question says no data, no model call",
      txt.count("no data") == 6 and not asked)

# only friction has data: Q1 and Q2 stay "no data" even if the model
# answers them (it is not asked, its text is ignored)
h = dict(g, **{"friction.txt": f["friction.txt"]})
txt = ri.answer(h, fake)
check("partial data: Q1, Q2 no data, Q3 to Q6 answered",
      txt.index("## 1.") < txt.index("no data") < txt.index("## 3.")
      and "## 1. which scheduled tasks were the most and the least useful"
      " or productive to help build the system\n\nno data" in txt
      and "evidence 1" in txt.split("## 3.")[1]
      and "evidence 1" in txt.split("## 6.")[1])

# wiring: the runner writes retro.md and costs it
r = load("r", "run-daily-reflection.py")
r.HOOKLOG = hook
r.STATE = st
ri.STATE = st
cmds = []


def runner(cmd, **kw):
    cmds.append(cmd)
    import types
    return types.SimpleNamespace(returncode=0, stderr="", stdout=
        '{"result": "## 1. a\\n\\nfact\\n", "total_cost_usd": 0.1}')


o2 = os.path.join(T, "o2")
os.makedirs(o2)
cost = r.retro(o2, datetime.datetime(2026, 12, 28, 5, 0), runner)
check("runner retro writes retro.md and returns the model cost",
      os.path.exists(os.path.join(o2, "retro.md")) and cost > 0)

# posting: the comment carries retro.md
os.environ["STATE_DIR"] = os.path.join(T, "pst")
os.environ["CLAIM_GATE_HOOK"] = "/nonexistent"
pm = load("pm", "post-daily-reflection.py")
pd = os.path.join(T, "pst", "reflection", "2026-12-28")
os.makedirs(pd)
for n in ("facts.md", "patterns.md", "proposals.md"):
    open(os.path.join(pd, n), "w").write("x")
open(os.path.join(pd, "retro.md"), "w").write(txt)
seen = []


def prun(cmd, **kw):
    import types
    seen.append(" ".join(map(str, cmd)))
    for a in cmd:
        if isinstance(a, str) and os.path.isfile(a):
            seen.append(open(a, errors="replace").read())
    return types.SimpleNamespace(returncode=0, stdout="", stderr="")


pm.main([pd, "o/r#9"], prun)
check("post: the comment includes the retro questions",
      "# Retro questions" in "\n".join(seen))
shutil.rmtree(T)
sys.exit(1 if fails else 0)
