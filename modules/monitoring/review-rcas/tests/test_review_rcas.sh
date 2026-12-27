#!/bin/sh
# Tests for review-rcas.py (#524): fixture RCAs, fake claude/board.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import datetime, importlib.util, json, os, sys, types
d, t = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location(
    "r", os.path.join(d, "review-rcas.py"))
r = importlib.util.module_from_spec(spec)
spec.loader.exec_module(r)
r.RCA = os.path.join(t, "rca"); os.makedirs(r.RCA)
for n in ("0001-a", "0002-b", "0003-c", "README"):
    open(os.path.join(r.RCA, n + ".md"), "w").write("rca " + n)
r.STATE = os.path.join(t, "state")
r.STOP_ALL = os.path.join(t, "STOP")
r.reflection.SCOPE = []
r.reflection.CLAUDE = "FAKECLAUDE"
r.BOARD = "FAKEBOARD"
r.SECRETARY = "FAKESEC"
now = datetime.datetime(2026, 12, 20, 9, 0)
fails = 0

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

def fake(answer, open_cards="", model_rc=0, twin=None):
    calls = []
    def go(c, **kw):
        calls.append(c)
        o = types.SimpleNamespace(returncode=0, stdout="", stderr="")
        if c[0] == "FAKECLAUDE":
            o.returncode = model_rc
            o.stdout = json.dumps({"result": answer,
                                   "total_cost_usd": 0.25})
        elif c[0] == "FAKEBOARD" and c[1] == "list":
            o.stdout = open_cards
        elif (c[0] == "FAKEBOARD" and c[1] == "add" and twin
              and c[3] == twin):
            o.returncode = 1
            o.stderr = "error: board: #77 looks like a twin: x"
        return o
    return go, calls

def adds(calls):
    return [c for c in calls if c[0] == "FAKEBOARD" and c[1] == "add"]

def reset():
    import shutil
    shutil.rmtree(r.STATE, ignore_errors=True)

REPEAT = json.dumps({"classes": [
    {"name": "Race", "rcas": ["0001-a.md", "0002-b.md"]},
    {"name": "no alarm", "rcas": ["0003-c.md"]}]})
NONE = json.dumps({"classes": [
    {"name": "race", "rcas": ["0001-a.md"]},
    {"name": "no alarm", "rcas": ["0003-c.md"]}]})
out = os.path.join(t, "out")

reset()
go, calls = fake("Here:\n```json\n" + REPEAT + "\n```")
rc = r.main(["--out", out], go, now)
a = adds(calls)
check("repeated class -> exactly one card", rc == 0 and len(a) == 1)
check("card is Queued, titled, links both RCAs",
      a and a[0][2] == "Queued"
      and a[0][3] == "process change: race"
      and "wiki/rca/0001-a.md" in a[0][4]
      and "wiki/rca/0002-b.md" in a[0][4]
      and "0003" not in a[0][4])
check("summary written, usage logged",
      "card made" in open(os.path.join(out, "summary.md")).read()
      and "review-rcas sonnet 0.2500" in
      open(os.path.join(r.STATE, "costs.log")).read())
check("model call is read-only tools",
      any("Read,Grep,Glob" in c for c in calls if c[0] == "FAKECLAUDE"))
check("no secretary post without REVIEW_ISSUE",
      not [c for c in calls if c[0] == "FAKESEC"])

go, calls = fake(REPEAT)
r.main(["--out", out], go, now)
check("second week, same pages -> no repeat card", not adds(calls))

reset()
go, calls = fake(NONE)
r.main(["--out", out], go, now)
check("no repeats -> no card", not adds(calls))
check("no repeats -> summary says so",
      "No class seen 2+ times" in open(os.path.join(out, "summary.md")).read())

reset()
go, calls = fake(REPEAT, "#7 [Queued] process change: race\n")
r.main(["--out", out], go, now)
check("open card exists -> none", not adds(calls))

reset()
go, calls = fake(json.dumps({"classes": [{"name": "x", "rcas": [
    "9999-ghost.md", "9999-ghost.md", "0001-a.md"]}]}))
r.main(["--out", out], go, now)
check("unknown or duplicate pages do not count", not adds(calls))

reset()
go, calls = fake("not json")
check("bad answer -> exit 2, no card",
      r.main(["--out", out], go, now) == 2 and not adds(calls))
go, calls = fake("x", model_rc=1)
check("model failure -> exit 2", r.main(["--out", out], go, now) == 2)

# #1824: a twin refusal skips that card, the run goes on
TWO = json.dumps({"classes": [
    {"name": "race", "rcas": ["0001-a.md", "0002-b.md"]},
    {"name": "no alarm", "rcas": ["0003-c.md", "0001-a.md"]}]})
reset()
go, calls = fake(TWO, twin="process change: no alarm")
rc = r.main(["--out", out], go, now)
check("twin refused -> both tried, exit 0", rc == 0 and len(adds(calls)) == 2)
sm = open(os.path.join(out, "summary.md")).read()
check("summary names the twin", "skipped: twin of #77" in sm
      and "race: 2 RCAs, card made" in sm)
go, calls = fake(TWO)
def boom(c, **kw):
    o = go(c, **kw)
    if c[0] == "FAKEBOARD" and c[1] == "add":
        o.returncode, o.stderr = 1, "error: board: boom"
    return o
reset()
check("other board error still fails", r.main(["--out", out], boom, now) == 2)
# the real run() keeps a caller's timeout (was: TypeError)
import subprocess
seen = {}
orig = subprocess.run
subprocess.run = lambda cmd, **kw: seen.update(kw)
r.run(["x"], timeout=900); a1 = seen["timeout"]
r.run(["x"]); a2 = seen["timeout"]
subprocess.run = orig
check("run(): caller timeout wins, default 120", (a1, a2) == (900, 120))

os.environ["REVIEW_ISSUE"] = "o/n#5"
go, calls = fake(NONE)
r.main(["--out", out], go, now)
check("REVIEW_ISSUE set -> summary posted",
      [c for c in calls if c[0] == "FAKESEC"
       and c[1:3] == ["say", "o/n#5"]])
del os.environ["REVIEW_ISSUE"]

open(r.STOP_ALL, "w").close()
go, calls = fake(REPEAT)
check("STOP-ALL -> no claude", r.main(["--out", out], go, now) == 0
      and not calls)
sys.exit(1 if fails else 0)
PY
