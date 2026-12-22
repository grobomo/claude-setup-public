"""#1931: the merge sweep starts the auto-review of a PR that merged
before the router reviewed it: once per head, guards honoured.
Run: python3 -I tests/test_merge_sweep_start_review.py"""
import atexit, importlib.machinery, importlib.util, os
import shutil, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.environ.pop("ROUTE_REVIEW", None)
os.environ["ROUTE_NO_SYSTEMD_RUN"] = "1"
os.environ.update(XDG_STATE_HOME=T + "/x", STATE_DIR=T + "/st",
                  REVIEW_DIR=T + "/rv", PR_REPO="o/p",
                  ROUTE_LIMITS=T + "/none.csv", ROUTE_LOADAVG=T + "/load",
                  ROUTE_MEMINFO=T + "/mem")
os.makedirs(T + "/rv")
open(T + "/load", "w").write("0.1 0.1 0.1 1/1 1\n")
open(T + "/mem", "w").write("MemAvailable:  4000000 kB\n")
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
path = os.path.join(HERE, "..", "tools", "route-merge-green-prs")
ld = importlib.machinery.SourceFileLoader("sweepmod", path)
mod = importlib.util.module_from_spec(importlib.util.spec_from_loader("sweepmod", ld))
ld.exec_module(mod)


def stub(name, body):
    p = f"{T}/{name}"
    open(p, "w").write("#!/bin/sh\n" + body)
    os.chmod(p, 0o755)
    return p


log = T + "/calls.log"
H = "a" * 40
board = stub("board", f'echo "board $*" >>{log}\n')
sec = stub("sec", f'echo "sec $*" >>{log}\n')
# fake reviewer: logs the call, writes a "changes" review for head H
fake = stub("review", f'echo "review $1" >>{log}\n'
            f'printf "[auto-review] changes\\n\\nFixes:\\n1. tools/x: fix\\n"'
            f' >{T}/rv/pr-$1-{H[:12]}-1.md\n')
os.environ.update(BOARD=board, SECRETARY=sec, ROUTE_REVIEW_CMD=fake)
fails = 0


def check(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += not ok


def count(word):
    if not os.path.exists(log):
        return 0
    return sum(1 for l in open(log) if l.startswith(word))


def wait_review(k, want):
    end = time.time() + 10
    while time.time() < end and count("review") < want:
        time.sleep(0.05)
    time.sleep(0.2)


sw = mod.Sweep("o/p", False)
pend = lambda: sw.state_list("review-pending.json")

# STOP-ALL: not started, row stays without "started"
os.makedirs(T + "/st", exist_ok=True)
open(T + "/st/STOP-ALL", "w").close()
sw.followup("PR 5", "5", "3", H)
time.sleep(0.5)
check("STOP-ALL: reviewer not started", count("review") == 0)
check("STOP-ALL: pending, no started", len(pend()) == 1
      and "started" not in pend()[0])
os.remove(T + "/st/STOP-ALL")

# ROUTE_REVIEW=off: not started
os.environ["ROUTE_REVIEW"] = "off"
sw.sweep_pending()
time.sleep(0.5)
check("ROUTE_REVIEW=off: not started", count("review") == 0)
del os.environ["ROUTE_REVIEW"]

# load high: not started
open(T + "/load", "w").write("999 1 1 1/1 1\n")
sw.sweep_pending()
time.sleep(0.5)
check("load high: not started", count("review") == 0)
open(T + "/load", "w").write("0.1 0.1 0.1 1/1 1\n")

# older row (no "started") -> sweep_pending starts it once (a slow
# fake that writes no file, so the row stays pending)
at = pend()[0]["at"]
fake_slow = stub("slow", f'echo "review $1" >>{log}\nsleep 1\n')
os.environ["ROUTE_REVIEW_CMD"] = fake_slow
sw.sweep_pending()
wait_review("5", 1)
check("older row: reviewer runs once", count("review") == 1)
check("older row: started recorded, at kept", "started" in pend()[0]
      and pend()[0]["at"] == at)
time.sleep(1.5)  # the slow fake is done: only "started" stops a rerun
sw.sweep_pending()
sw.followup("PR 5", "5", "3", H)
time.sleep(0.5)
check("second pass: not rerun", count("review") == 1)

# a new merged PR, fake writes the review -> follow-up card
os.environ["ROUTE_REVIEW_CMD"] = fake
sw.followup("PR 9", "9", "4", H)
wait_review("9", 2)
check("merged PR, no file: reviewer runs once", count("review") == 2)
check("reviewer got the PR number", "review 9\n" in open(log).read())
sw.sweep_pending()
check("review lands: one follow-up card", count("board add") == 1)
check("review lands: done, not pending",
      "9" in sw.state_list("review-followups.json")
      and all(str(e.get("pr")) != "9" for e in pend()))
sw.sweep_pending()
time.sleep(0.3)
check("after done: not rerun, no second card",
      count("review") == 2 and count("board add") == 1)
print("fails", fails)
sys.exit(1 if fails else 0)
