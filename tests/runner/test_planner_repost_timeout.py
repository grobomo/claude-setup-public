"""#4119 (RCA 0053 chain A): a kept draft whose repost times out again
is dropped (no mark, result repost-timeout), so a slow post cannot
repost every tick; the next tick drafts anew. Also: a timed-out post
leaves no live child process (the whole process group is killed)."""
import atexit
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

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


# the slow post leaves a grandchild that writes its pid, then sleeps
slow = script("slow", f"sh -c 'echo $$ >> {T}/kids; exec sleep 30' &\n"
              "wait\n")
draft = script("draft", f"echo draft >> {T}/drafts\ncat {T}/items.json\n")
base = dict(os.environ, CLAIM_GATE_HOOK="/nonexistent", PLANNER_CHAIN="0",
            PLANNER_CARDS_CMD=f"cat {T}/cards.json",
            PLANNER_DRAFT_CMD=draft,
            PLANNER_MAIN_LOG_CMD=f"cat {T}/log", PLANNER_SCAN_CMD="true",
            PLANNER_ROUTER_STATE=f"{T}/none",
            PLANNER_SHORT_TIMEOUT_S="2", PLANNER_POST_TIMEOUT_S="2")


def tick(sd):
    t0 = time.monotonic()
    p = subprocess.run([sys.executable, "-I", RUN, "--state-dir", sd],
                       env=dict(base, PLANNER_POST_CMD=slow),
                       capture_output=True, text=True, timeout=60)
    f = os.path.join(sd, "planner-ticks.jsonl")
    rows = [json.loads(l) for l in open(f)] if os.path.exists(f) else []
    return p, rows, time.monotonic() - t0


def count(name):
    f = os.path.join(T, name)
    return len(open(f).read().split()) if os.path.exists(f) else 0


def alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    return True


sd = os.path.join(T, "s")
mark = os.path.join(sd, "planner-kept-post")
p, rows, secs = tick(sd)
check(rows and rows[-1]["result"] == "post-timeout", f"run 1: {rows[-1:]}")
check(os.path.exists(mark), "run 1: mark written")
check(secs < 15, f"run 1: ends near the 2 s cap, not 30 s ({secs:.0f} s)")
time.sleep(0.5)
kids = [int(x) for x in open(os.path.join(T, "kids")).read().split()]
check(kids and not any(alive(k) for k in kids),
      f"run 1: no live grandchild {kids}")
p, rows, secs = tick(sd)
check(rows[-1]["result"] == "repost-timeout", f"run 2: {rows[-1]}")
check("kept draft dropped" in rows[-1]["why"], f"run 2 why: {rows[-1]}")
check(not os.path.exists(mark), "run 2: mark dropped")
check(count("drafts") == 1, "run 2: no new draft")
p, rows, secs = tick(sd)
check(count("drafts") == 2, "run 3: drafts again, no repost loop")
check(rows[-1]["result"] == "post-timeout", f"run 3: {rows[-1]}")
sys.exit(1 if fails else 0)
