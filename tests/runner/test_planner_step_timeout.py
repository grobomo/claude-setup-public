"""#3610: a revise or post timeout is a named tick row and exit 0, not
a crash; drafts stay; the next tick on the same input drafts again."""
import atexit
import json
import os
import shutil
import subprocess
import sys
import tempfile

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
items = [{"step": "C1", "title": "first fix (part of #1728)",
          "files": ["tools/a"], "problem": "p", "found": "f", "approach": "a", "accept": "alpha test passes"}]
for name, v in (("cards.json", cards), ("items.json", items)):
    with open(os.path.join(T, name), "w") as f:
        json.dump(v, f)
open(os.path.join(T, "log"), "w").close()


def script(name, body):
    p = os.path.join(T, name)
    with open(p, "w") as f:
        f.write("#!/bin/sh\n" + body)
    os.chmod(p, 0o755)
    return p


refuse = script("refuse", "printf 'refused by the evidence gate (#1607):"
                "\\n  - something no card line holds\\n' >&2\nexit 2\n")
slow = script("slow", "exec sleep 20\n")
base = dict(os.environ, CLAIM_GATE_HOOK="/nonexistent", PLANNER_CHAIN="0",
            PLANNER_CARDS_CMD=f"cat {T}/cards.json",
            PLANNER_DRAFT_CMD=f"cat {T}/items.json",
            PLANNER_MAIN_LOG_CMD=f"cat {T}/log", PLANNER_SCAN_CMD="true",
            PLANNER_ROUTER_STATE=f"{T}/none",
            PLANNER_SHORT_TIMEOUT_S="2", PLANNER_POST_TIMEOUT_S="2",
            PLANNER_REVISE_TIMEOUT_S="2")


def tick(sd, **kw):
    p = subprocess.run([sys.executable, "-I", RUN, "--state-dir", sd],
                       env=dict(base, **kw), capture_output=True,
                       text=True, timeout=60)
    f = os.path.join(sd, "planner-ticks.jsonl")
    rows = [json.loads(l) for l in open(f)] if os.path.exists(f) else []
    return p, rows


# 1: revise sleeps past its timeout
sd = os.path.join(T, "s1")
p, rows = tick(sd, PLANNER_POST_CMD=refuse, PLANNER_REVISE_CMD=slow)
check(p.returncode == 0, f"revise: exit 0 (got {p.returncode}: {p.stderr[-200:]})")
check(os.path.exists(os.path.join(sd, "planner-last-draft.md")),
      "revise: draft kept")
r = rows[-1] if rows else {}
check(r.get("result") == "revise-timeout", f"revise: result ({r})")
check("revise timed out after 2 s" in r.get("why", ""), "revise: why")

# 3: next tick, same input: drafts again, no 'no new input'
p, rows2 = tick(sd, PLANNER_POST_CMD=refuse, PLANNER_REVISE_CMD=slow)
check("no new input" not in p.stdout, "next tick: no 'no new input'")
check("asking for at most" in p.stdout, "next tick: starts a draft")

# 2: post sleeps past POST_TIMEOUT_S
sd = os.path.join(T, "s2")
p, rows = tick(sd, PLANNER_POST_CMD=slow, PLANNER_REVISE_CMD=slow)
r = rows[-1] if rows else {}
check(p.returncode == 0, f"post: exit 0 (got {p.returncode}: {p.stderr[-200:]})")
check(r.get("result") == "post-timeout", f"post: result ({r})")
check("post timed out after 2 s" in r.get("why", ""), "post: why")
check(os.path.exists(os.path.join(sd, "planner-last-draft.md")),
      "post: draft kept")

sys.exit(1 if fails else 0)
