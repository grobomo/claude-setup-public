"""#3395: a gate refusal that quotes a line of card 2 of 3 drops
only card 2; cards 1 and 3 are posted. A '(part of #N)' title end
is not posted. Ends with a run-mutation check that undoes the fix."""
import json
import os
import subprocess
import sys
import tempfile
import atexit
import shutil

D = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RUN = os.path.join(D, "modules", "runner", "start-planner-run")
fails = []


def check(ok, name):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)


T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
cards = [{"number": 1728, "state": "OPEN", "status": "Now",
          "labels": ["P0"], "title": "P0"}]
items = [
    {"step": "C1", "title": "first fix (part of #1728)",
     "files": ["tools/a"], "accept": "alpha test passes"},
    {"step": "C2", "title": "second fix",
     "files": ["tools/b"], "accept": "bravo claim was verified"},
    {"step": "C3", "title": "third fix",
     "files": ["tools/c"], "accept": "charlie test passes"},
]
for name, v in (("cards.json", cards), ("items.json", items)):
    with open(os.path.join(T, name), "w") as f:
        json.dump(v, f)
open(os.path.join(T, "log"), "w").close()
say = os.path.join(T, "say")
# fake post: refuses, on every try, any text holding card 2's line
with open(say, "w") as f:
    f.write("#!/bin/sh\n"
            f"n=$(cat {T}/n 2>/dev/null || echo 0); echo $((n+1)) > {T}/n\n"
            'if grep -q "bravo claim" "$5"; then\n'
            "  printf 'refused by the evidence gate (#1607):\\n"
            "  - check-claims refused: \"Acceptance: bravo claim was"
            " verified\" has no source\\n' >&2\n  exit 2\nfi\n"
            f'cp "$5" {T}/posted.md\n')
os.chmod(say, 0o755)
rev = os.path.join(T, "rev")
with open(rev, "w") as f:
    f.write("#!/bin/sh\ncat >/dev/null\necho 'Plan: REVISED'\n")
os.chmod(rev, 0o755)
env = dict(os.environ, CLAIM_GATE_HOOK="/nonexistent",
           PLANNER_CARDS_CMD=f"cat {T}/cards.json",
           PLANNER_DRAFT_CMD=f"cat {T}/items.json",
           PLANNER_MAIN_LOG_CMD=f"cat {T}/log", PLANNER_POST_CMD=say,
           PLANNER_REVISE_CMD=rev, PLANNER_SCAN_CMD="true",
           PLANNER_ROUTER_STATE=f"{T}/none")
p = subprocess.run([sys.executable, "-I", RUN, "--state-dir",
                    os.path.join(T, "ps")], env=env,
                   capture_output=True, text=True, timeout=60)
try:
    posted = open(os.path.join(T, "posted.md")).read()
except OSError:
    posted = ""
rows = open(os.path.join(T, "ps", "planner-ticks.jsonl")).read()
row = json.loads(rows.splitlines()[-1])
check(p.returncode == 0, f"exit 0 (got {p.returncode}: {p.stderr[-200:]})")
check(row["result"] == "posted", f"result posted (got {row['result']})")
check("first fix" in posted and "alpha test" in posted, "card 1 posted")
check("third fix" in posted and "charlie test" in posted, "card 3 posted")
check(not any(s in posted for s in ("second fix", "tools/b", "bravo")),
      "no line of card 2 posted")
check("REVISED" not in posted, "no reword call output posted")
check("(part of #" not in posted, "'(part of #N)' end not posted")
check(row["keys"] == ["C1", "C3"], f"keys C1, C3 (got {row['keys']})")
check("C2" in row["why"], "why names the dropped card")

if not os.environ.get("PRB_MUT"):
    m = subprocess.run(
        [os.path.join(D, "tools", "run-mutation"),
         "modules/runner/start-planner-run",
         "if bad and len(bad) < len(items):", "if False:", "--",
         "env", "PRB_MUT=1", sys.executable, "-I",
         "tests/runner/test_planner_refused_batch.py"],
        cwd=D, capture_output=True, text=True, timeout=300)
    check(m.stdout.startswith("CAUGHT") or "\nCAUGHT" in m.stdout,
          "mutation: undo the drop -> test fails")
sys.exit(1 if fails else 0)
