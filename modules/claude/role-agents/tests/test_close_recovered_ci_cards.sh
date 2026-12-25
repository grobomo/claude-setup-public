#!/bin/bash
# Tests for close-recovered-ci-cards.py (#2741): fake gh, board, secretary.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir "$T/f"
cat > "$T/gh" <<'SH'
#!/bin/sh
echo "$*" >> "$F/gh"
case "$*" in
"issue list"*) cat "$F/cards" ;;
*"/runs/"*"/jobs") id=${2#*runs/}; cat "$F/jobs-${id%/jobs}" ;;
*"actions/runs"*) cat "$F/runs" ;;
*) exit 1 ;;
esac
SH
for x in board sec; do
  cat > "$T/$x" <<SH
#!/bin/sh
echo "\$*" >> "\$F/$x"
SH
done
chmod +x "$T/gh" "$T/board" "$T/sec"
python3 -I - "$D" "$T" <<'PY'
import json, os, subprocess, sys
d, t = sys.argv[1], sys.argv[2]
f = t + "/f"
fails = 0
def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond
def card(n, title, labels=("role:ci", "infra"), body=""):
    return {"number": n, "title": title, "body": body,
            "createdAt": "2026-12-01T00:00:00Z",
            "labels": [{"name": x} for x in labels]}
cards = [card(1, "ci:unit:infra: runner lost"),       # 3 passes: finish
         card(2, "ci:lint:flake: timeouts", ("role:ci", "flake")),  # 1 fail
         card(3, "ci:docs:infra: quota"),             # only 2 runs
         card(4, "CI is slow sometimes"),             # no job in key
         card(5, "ci:unit:main-regression", ("role:ci", "ci")),  # now read
         card(7, "ci:take-screenshots-comms-app:main-regression",
              ("role:ci", "ci"), "Evidence: x\n2. Runs: https://x/o/code/"
              "actions/runs/900001 and 900004 (main)\n3. Next: y"),
         card(8, "ci:unit:infra: runner", ("role:ci", "infra"),
              "Runs: 900009 (unreadable)")]
runs, jobs = [], {}
def run(rid, day, **conc):
    runs.append({"id": rid, "created_at": f"2026-12-{day:02d}T00:00:00Z"})
    jobs[rid] = [{"name": k, "conclusion": v} for k, v in conc.items()]
run(10, 1, unit="failure", lint="failure", docs="failure")  # not after card
run(11, 2, unit="success", lint="success", docs="success", comms="failure")
run(12, 3, unit="success", lint="failure", docs="success", comms="success")
run(13, 4, unit="success", lint="success", docs="skipped", comms="success")
run(14, 5, unit="skipped", lint="success")
run(15, 6, unit="success", comms="success")
# the card 7 runs: not main-run list entries, only read for their jobs
jobs[900001] = [{"name": "comms", "conclusion": "failure"},
                {"name": "unit", "conclusion": "success"}]
jobs[900004] = [{"name": "comms", "conclusion": "failure"},
                {"name": "lint", "conclusion": "failure"}]
open(f + "/cards", "w").write(json.dumps(cards))
open(f + "/runs", "w").write(json.dumps({"workflow_runs": runs}))
for rid, j in jobs.items():
    open(f"{f}/jobs-{rid}", "w").write(json.dumps({"jobs": j}))
env = dict(os.environ, GH=t + "/gh", BOARD=t + "/board",
           SECRETARY=t + "/sec", CI_REPO="o/code", REPO="o/board",
           STATE_DIR=t + "/state", F=f)
def go(*a):
    for x in ("gh", "board", "sec"):
        if os.path.exists(f"{f}/{x}"):
            os.unlink(f"{f}/{x}")
    return subprocess.run(["python3", "-I", d + "/close-recovered-ci-cards.py",
                           *a], env=env, capture_output=True, text=True)
def lines(x):
    p = f"{f}/{x}"
    return open(p).read().splitlines() if os.path.exists(p) else []

r = go()
print(r.stdout + r.stderr)
check("exit 0", r.returncode == 0)
b = lines("board")
check("card 1 (3 passes since) -> verify",
      any(x.startswith("verify 1 --no-test ") for x in b))
check("card 5 (main-regression, ci label) -> verify",
      any(x.startswith("verify 5 --no-test ") for x in b))
check("card 7: lint failed in half its runs, so lint must pass too: left",
      not any(x.startswith("verify 7 ") for x in b)
      and "#7: job lint" in r.stdout)
check("card 8: unreadable runs -> key middle unit -> verify",
      any(x.startswith("verify 8 --no-test ") for x in b))
check("exactly cards 1, 5, 8 verified, every other card untouched",
      sorted(x.split()[:2] for x in b)
      == [["verify", "1"], ["verify", "5"], ["verify", "8"]])
s = lines("sec")
check("one note on #1 with the newest 3 run ids",
      any(x.startswith("say --no-ask o/board#1 ") and "15, 13, 12" in x
          for x in s))
check("card 2 (a failed run) left", "#2: job lint" in r.stdout
      and "left" in r.stdout.split("#2:")[1].splitlines()[0])
check("card 3 (2 runs since) left", "#3: job docs: 2 run(s)" in r.stdout)
check("card 4 (no job in key) left", "#4: no job name" in r.stdout)
check("cards read from the board repo, runs on main of the code repo",
      any(x.startswith("issue list -R o/board") for x in lines("gh"))
      and any("repos/o/code/actions/runs" in x and "branch=main" in x
              for x in lines("gh")))

# card 7 alone, lint passing in the newest runs: comms is read from its runs
open(f + "/cards", "w").write(json.dumps([cards[5]]))
jobs[900004] = [{"name": "comms", "conclusion": "failure"}]
os.path.exists(t + "/state/ci-card-jobs.json") and os.unlink(t + "/state/ci-card-jobs.json")
open(f"{f}/jobs-900004", "w").write(json.dumps({"jobs": jobs[900004]}))
r = go()
check("card 7 (slug key, run failed job comms): closes on 3 comms passes",
      lines("board") == ["verify 7 --no-test role ci: job comms green 3 "
                         "times on main"]
      and "15, 13, 12" in lines("sec")[0])
check("state file keeps the names for #7", "comms" in open(
      t + "/state/ci-card-jobs.json").read())
r = go()
check("second run: no jobs call for the cached card's own runs",
      not any("runs/900001/jobs" in x or "runs/900004/jobs" in x
              for x in lines("gh")))
open(f + "/cards", "w").write(json.dumps(cards))
os.unlink(t + "/state/ci-card-jobs.json")
r = go("--dry-run")
check("--dry-run: says would finish, calls no board or secretary",
      "#1: job unit passed" in r.stdout and not lines("board")
      and not lines("sec"))

open(f + "/cards", "w").write(json.dumps(
    [card(100 + i, "ci:unit:infra: x") for i in range(12)]))
r = go()
check("cap: at most 10 finished per run", len(lines("board")) == 10
      and "cap of 10" in r.stdout)

os.makedirs(t + "/state", exist_ok=True); open(t + "/state/STOP-ALL", "w").close()
r = go()
check("STOP-ALL: nothing called", r.returncode == 0 and not lines("gh"))
os.unlink(t + "/state/STOP-ALL")

os.unlink(f + "/cards")
r = go()
check("gh error: exit 2, nothing finished", r.returncode == 2
      and not lines("board"))
sys.exit(1 if fails else 0)
PY
