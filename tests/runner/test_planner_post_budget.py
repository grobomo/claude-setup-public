"""#3730: the post step has its own timeout PLANNER_POST_TIMEOUT_S,
capped by the time left in the run (PLANNER_RUN_BUDGET_S)."""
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


def sleeper(name, n):
    return script(name, f"exec sleep {n}\n")


def draft(n):
    return script(f"draft{n}", f"sleep {n}\ncat {T}/items.json\n")


base = dict(os.environ, CLAIM_GATE_HOOK="/nonexistent", PLANNER_CHAIN="0",
            PLANNER_CARDS_CMD=f"cat {T}/cards.json",
            PLANNER_DRAFT_CMD=f"cat {T}/items.json",
            PLANNER_MAIN_LOG_CMD=f"cat {T}/log", PLANNER_SCAN_CMD="true",
            PLANNER_ROUTER_STATE=f"{T}/none",
            PLANNER_SHORT_TIMEOUT_S="2", PLANNER_POST_TIMEOUT_S="6")


def tick(sd, **kw):
    p = subprocess.run([sys.executable, "-I", RUN, "--state-dir", sd],
                       env=dict(base, **kw), capture_output=True,
                       text=True, timeout=60)
    f = os.path.join(sd, "planner-ticks.jsonl")
    rows = [json.loads(l) for l in open(f)] if os.path.exists(f) else []
    return p, (rows[-1] if rows else {})


# 1: a 3 s post beats SHORT (2 s) because POST is 6 s
p, r = tick(os.path.join(T, "s1"), PLANNER_POST_CMD=sleeper("p3", 3))
check(r.get("result") == "posted", f"3 s post under POST 6: {r} {p.stderr[-200:]}")
# 2: an 8 s post passes POST 6
p, r = tick(os.path.join(T, "s2"), PLANNER_POST_CMD=sleeper("p8", 8))
check(r.get("result") == "post-timeout", f"8 s post: {r}")
check("post timed out after 6 s" in r.get("why", ""), f"why: {r}")
# 3: run budget 8: draft 5 s leaves ~3 s, a 4 s post is cut
p, r = tick(os.path.join(T, "s3"), PLANNER_RUN_BUDGET_S="8",
            PLANNER_DRAFT_CMD=draft(5), PLANNER_POST_CMD=sleeper("p4", 4))
check(r.get("result") == "post-timeout", f"budget cut: {r}")
check(r.get("why", "") in ("post timed out after 1 s",
                           "post timed out after 2 s",
                           "post timed out after 3 s"), f"why: {r}")

sys.exit(1 if fails else 0)
