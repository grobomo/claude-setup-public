"""#4100 (RCA 0037, #3957): a post timeout keeps the draft; the next
run reposts it once and makes no new draft."""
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
          "files": ["tools/a"], "problem": "p", "found": "f",
          "approach": "a", "accept": "alpha test passes"}]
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


slow = script("slow", "exec sleep 20\n")
good = script("good", f"echo post >> {T}/posts\n")
draft = script("draft", f"echo draft >> {T}/drafts\ncat {T}/items.json\n")
base = dict(os.environ, CLAIM_GATE_HOOK="/nonexistent", PLANNER_CHAIN="0",
            PLANNER_CARDS_CMD=f"cat {T}/cards.json",
            PLANNER_DRAFT_CMD=draft,
            PLANNER_MAIN_LOG_CMD=f"cat {T}/log", PLANNER_SCAN_CMD="true",
            PLANNER_ROUTER_STATE=f"{T}/none",
            PLANNER_SHORT_TIMEOUT_S="2", PLANNER_POST_TIMEOUT_S="2")


def tick(sd, post):
    p = subprocess.run([sys.executable, "-I", RUN, "--state-dir", sd],
                       env=dict(base, PLANNER_POST_CMD=post),
                       capture_output=True, text=True, timeout=60)
    f = os.path.join(sd, "planner-ticks.jsonl")
    rows = [json.loads(l) for l in open(f)] if os.path.exists(f) else []
    return p, rows


def count(name):
    f = os.path.join(T, name)
    return len(open(f).read().split()) if os.path.exists(f) else 0


sd = os.path.join(T, "s")
p, rows = tick(sd, slow)
check(rows and rows[-1]["result"] == "post-timeout", "run 1: post timeout")
check(count("drafts") == 1, "run 1: one draft")
p, rows = tick(sd, good)
check(p.returncode == 0, f"run 2: exit 0 ({p.stderr[-200:]})")
check(count("posts") == 1, "run 2: one repost")
check(count("drafts") == 1, "run 2: no new draft")
check(rows[-1]["result"] == "reposted", f"run 2: result {rows[-1]}")
p, rows = tick(sd, good)
check(count("drafts") == 2, "run 3: normal draft again")
sys.exit(1 if fails else 0)
