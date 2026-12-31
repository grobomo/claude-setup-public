#!/bin/sh
# Tests for run-daily-reflection.py (#206): fake runner, no model.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'EOF'
import datetime, importlib.util, json, os, sys, types
d, t = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location(
    "r", os.path.join(d, "run-daily-reflection.py"))
r = importlib.util.module_from_spec(spec)
spec.loader.exec_module(r)
r.STATE = os.path.join(t, "state")
r.RCA = os.path.join(t, "rca"); os.makedirs(r.RCA)
open(os.path.join(r.RCA, "0001-x.md"), "w").write("rca")
r.LESSONS = os.path.join(t, "lessons.md")
open(r.LESSONS, "w").write("old\n")
r.HOOKLOG = os.path.join(t, "hook.log")
r.PACE = ""  # #783: off unless a test sets a fake
now = datetime.datetime(2026, 12, 12, 5, 0)
fails = 0

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

L = ["2026-12-12 01:0%d:00 stop: aa block (active=True)" % i
     for i in range(6)]
L += ["2026-12-12 0%d:00:00 stop: bb block (active=True)" % i
      for i in range(8)]
L += ["2026-12-10 01:00:0%d stop: cc block (active=True)" % i
      for i in range(6)]
L += ["2026-12-12 01:00:00 stop: dd skip: headless"] * 6
loops = r.stop_loops(L, now - datetime.timedelta(days=1))
check("stop loops: only bursts (5 in 10 min) in window",
      len(loops) == 1 and loops[0].startswith("aa: 6 blocks")
      and "up to 6 in 10 min" in loops[0])
M = ["2026-12-12 02:00:%02d stop: ee block: WAITING with %d Queued card(s)" % (i, i + 1) for i in range(4)]
M += ["2026-12-12 02:01:00 stop: ee block: board lint (9 items)",
      "2026-12-12 02:01:01 stop: ee block: secretary #12",
      "2026-12-12 02:01:02 stop: ee block: secretary BLOCKED",
      "2026-12-12 02:01:03 stop: ee block (active=True)"]
mx = r.stop_loops(M, now - datetime.timedelta(days=1))
check("#364 reasons: counted per rule, most first",
      len(mx) == 1 and mx[0].splitlines()[1:] == [
          "  WAITING with: 4", "  secretary: 2",
          "  board lint: 1", "  (no reason): 1"])
check("new lessons: diff after snapshot",
      r.new_lessons("a\nb\n", "a\n") == "b\n")
check("new lessons: no snapshot -> tail",
      r.new_lessons("x\n" * 100, None).count("x") == 60)
open(r.HOOKLOG, "w").write("\n".join(L))

calls = []
def fake(cost=0.5, err=False, facts_rc=0, score_rc=0,
         label_rc=0, idle_rc=0, flow_rc=0):
    def go(c, **kw):
        calls.append((c, kw))
        o = types.SimpleNamespace(returncode=0, stdout="", stderr="")
        if "-p" in c:
            m = c[c.index("--model") + 1]
            o.stdout = json.dumps({"result": m + " says",
                                   "total_cost_usd": cost,
                                   "is_error": err})
        elif any(x.endswith("collect-issue-facts.py") for x in c):
            o.returncode, o.stdout = facts_rc, "FACTS"
            o.stderr = "boom"
        elif any(x.endswith("label-issue-types.py") for x in c):
            o.returncode, o.stdout = label_rc, "LABELS"
            o.stderr = "nolabel"
        elif any(x.endswith("score-manager.py") for x in c):
            o.returncode, o.stdout = score_rc, "SCORE"
            o.stderr = "nogh"
        elif any(x.endswith("board") for x in c):
            o.stdout = "Verify now: 3, due past 1, no watch 0"
        elif any(x.endswith("report-l1-dispatch") for x in c):
            o.stdout = "DISP"
        elif any(x.endswith("report-card-flow") for x in c):
            o.returncode, o.stdout = flow_rc, "FLOW"
            o.stderr = "noflow"
        elif any(x.endswith("report-no-cards-causes") for x in c):
            o.returncode, o.stdout = idle_rc, "IDLE"
            o.stderr = "noidle"
        else:
            o.stdout = "ASKS"
        return o
    return go

os.environ.pop("PUBLIC_REPO", None)
out = os.path.join(t, "state", "2026-12-12")
rc = r.main(["o/r"], fake(), now)
read = lambda n: open(os.path.join(out, n)).read()
check("run: rc 0", rc == 0)
check("run: inputs written", read("facts.md") == "FACTS\nVerify now: 3, due past 1, no watch 0\n"
      and read("ask-answers.txt") == "ASKS"
      and read("l1-dispatch.txt") == "DISP"
      and read("idle-causes.txt") == "IDLE"
      and read("card-flow.txt") == "FLOW"
      and read("stop-loops.txt").startswith("aa:")
      and os.path.exists(os.path.join(out, "rca", "0001-x.md")))
check("#3936 run: retro.md has the four questions, no data without inputs",
      read("retro.md").count("no data") >= 1 and "## 4. any changes" in read("retro.md"))
check("#325 run: scorecard written, 24 h for 1 day",
      read("scorecard.md") == "SCORE" and any(
          c[-2:] == ["--hours", "24"] and c[-3] == "o/r"
          for c, kw in calls if "-p" not in c))
check("#366 run: labels before facts",
      read("labels.txt") == "LABELS" and [
          i for i, (c, kw) in enumerate(calls)
          if any(x.endswith(("label-issue-types.py",
                             "collect-issue-facts.py")) for x in c)
      ] == [0, 1])
check("run: outputs written", read("patterns.md") == "sonnet says"
      and read("proposals.md") == "opus says")
p = [c for c, kw in calls if "-p" in c]
check("run: read-only tools, restricted, cwd=out",
      len(p) == 2 and all("--restricted" in c and "--add-dir" in c and
          c[c.index("--tools") + 1] == "Read,Grep,Glob" for c in p)
      and all(kw.get("cwd") == out for c, kw in calls if "-p" in c))
check("run: cost logged", "sonnet 0.5000 opus 0.5000" in
      open(os.path.join(t, "state", "costs.log")).read())
check("run: snapshot saved", open(os.path.join(
    r.STATE, "lessons-snapshot.md")).read() == "old\n")
open(r.LESSONS, "a").write("new\n")
r.main(["o/r"], fake(), now)
check("2nd run: only new lessons", read("lessons-new.md") == "new\n")

os.remove(os.path.join(r.STATE, "lessons-snapshot.md"))
open(r.LESSONS, "a").write("newer\n")
r.STOP_ALL = os.path.join(t, "STOP-ALL"); open(r.STOP_ALL, "w").close()
def boom(*a, **k): raise AssertionError("ran while stopped")
check("SA17 STOP-ALL: exit 0, nothing runs (#250)", r.main(["o/r"], boom, now) == 0)
os.remove(r.STOP_ALL)
check("model error -> 2", r.main(["o/r"], fake(err=True), now) == 2)
check("model error: snapshot not moved", not os.path.exists(
    os.path.join(r.STATE, "lessons-snapshot.md")))
check("#325 scorer fails: still rc 0, reason kept",
      r.main(["o/r"], fake(score_rc=1), now) == 0
      and read("scorecard.md") == "score-manager failed: nogh")
check("#366 labeller fails: still rc 0, reason kept",
      r.main(["o/r"], fake(label_rc=1), now) == 0
      and read("labels.txt") == "label-issue-types failed: nolabel")
check("#1364 idle report fails: still rc 0, reason kept",
      r.main(["o/r"], fake(idle_rc=1), now) == 0
      and read("idle-causes.txt")
      == "report-no-cards-causes failed: noidle")
check("#2400 flow report fails: still rc 0, reason kept",
      r.main(["o/r"], fake(flow_rc=1), now) == 0
      and read("card-flow.txt") == "report-card-flow failed: noflow")
check("#2400 flow report gets days and repo",
      any(x[0][0].endswith("report-card-flow") and x[0][1:] ==
          ["--days", "1", "--repo", "o/r"] for x in calls))
check("facts error -> 2",
      r.main(["o/r"], fake(facts_rc=1), now) == 2)
check("bad args -> 2", r.main([], fake(), now) == 2
      and r.main(["o/r", "--days"], fake(), now) == 2
      and r.main(["o/r", "--days", "x"], fake(), now) == 2)
n0 = len(calls)
os.environ["PUBLIC_REPO"] = "p/pub"
r.main(["o/r"], fake(), now)
del os.environ["PUBLIC_REPO"]
check("#730 run: --pr-repo p/pub reaches the scorer", any(
          c[-2:] == ["--pr-repo", "p/pub"]
          for c, kw in calls[n0:] if "-p" not in c))
# #783: usage pace lean/triage skips the run; ok or a broken tool runs it
def boom2(*a, **k): raise AssertionError("ran in lean/triage")
for mode in ("lean", "triage", "ok"):
    r.PACE = os.path.join(t, "pace-" + mode)
    open(r.PACE, "w").write("#!/bin/sh\necho '%s weekly=90%% elapsed=50%%'\n" % mode)
    os.chmod(r.PACE, 0o755)
    if mode != "ok":
        check("pace %s: exit 0, nothing runs (#783)" % mode, r.main(["o/r"], boom2, now) == 0)
check("pace ok: runs as before (#783)", r.main(["o/r"], fake(), now) == 0)
r.PACE = os.path.join(t, "no-such-pace")
check("pace tool missing: runs as before (#783)", r.main(["o/r"], fake(), now) == 0)
r.PACE = ""
# #2452: the poster keeps one bundle = Evidence 1; never number 2, 3
allp = " ".join(v for k, v in vars(r).items()
                if k.isupper() and isinstance(v, str))
check("#2452 no prompt numbers evidence 2 or higher",
      "evidence 2" not in allp and "2, 3 in alphabetical" not in allp)
check("#2452 prompt cites (evidence 1: FILE line N)",
      "(evidence 1: FILE line N)" in r.PATTERNS)
sys.exit(1 if fails else 0)
EOF
