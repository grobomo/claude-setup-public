"""#4551: a draft refused twice by the gate is not dropped: the
refused line is cut and the gate checks the rest again. The fake gate
refuses one line every time it sees it; the post holds the rest and
the gate ran 3 times (draft, reword, cut)."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import atexit

D = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RUN = os.path.join(D, "modules", "runner", "start-planner-run")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
fails = []


def check(ok, name):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)


cards = [{"number": 1728, "state": "OPEN", "status": "Now",
          "labels": ["P0"], "title": "P0"}]
items = [{"step": "C1", "title": "only fix", "files": ["tools/a"],
          "problem": "p", "found": "f", "approach": "a",
          "accept": "alpha test passes"}]
for n, v in (("cards.json", cards), ("items.json", items)):
    with open(os.path.join(T, n), "w") as f:
        json.dump(v, f)
open(os.path.join(T, "log"), "w").close()
say = os.path.join(T, "say")
with open(say, "w") as f:
    f.write("#!/bin/sh\n"
            f"n=$(cat {T}/n 2>/dev/null || echo 0); echo $((n+1)) > {T}/n\n"
            'if grep -q "alpha test passes" "$5"; then\n'
            "  printf 'refused by the evidence gate (#1607):\\n"
            "  - check-claims refused: \"alpha test passes\" evidence"
            " says unclear\\n' >&2\n  exit 2\nfi\n"
            f'cp "$5" {T}/posted.md\n')
os.chmod(say, 0o755)
rev = os.path.join(T, "rev")  # reviser changes nothing
with open(rev, "w") as f:
    f.write("#!/bin/sh\nsed '1,/^Post:$/d'\n")
os.chmod(rev, 0o755)
env = dict(os.environ, CLAIM_GATE_HOOK="/nonexistent", PLANNER_CHAIN="0",
           PLANNER_CARDS_CMD=f"cat {T}/cards.json",
           PLANNER_DRAFT_CMD=f"cat {T}/items.json",
           PLANNER_MAIN_LOG_CMD=f"cat {T}/log", PLANNER_POST_CMD=say,
           PLANNER_REVISE_CMD=rev, PLANNER_SCAN_CMD="true",
           PLANNER_ROUTER_STATE=f"{T}/none")
p = subprocess.run([sys.executable, "-I", RUN, "--state-dir",
                    os.path.join(T, "ps")], env=env,
                   capture_output=True, text=True, timeout=60)
rows = open(os.path.join(T, "ps", "planner-ticks.jsonl")).read()
row = json.loads(rows.splitlines()[-1])
try:
    posted = open(os.path.join(T, "posted.md")).read()
except OSError:
    posted = ""
runs = int(open(os.path.join(T, "n")).read())
check(p.returncode == 0, f"exit 0 ({p.stderr[-200:]})")
check(row["result"] == "posted", f"posted (got {row['result']}: {row['why']})")
check("alpha test passes" not in posted, "refused line cut")
check("only fix" in posted, "rest of the draft held")
check(runs >= 3, f"gate ran again after the cut (runs {runs})")
sys.exit(1 if fails else 0)
