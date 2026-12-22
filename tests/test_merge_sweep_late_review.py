"""#1868: a review that lands after the merge still gets its card.
Run: python3 -I tests/test_merge_sweep_late_review.py"""
import atexit, glob, importlib.machinery, importlib.util, json, os
import shutil, stat, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.environ.update(XDG_STATE_HOME=T + "/x", STATE_DIR=T + "/st",
                  REVIEW_DIR=T + "/rv", PR_REPO="o/p",
                  ROUTE_REVIEW="off")  # #1931: no real reviewer
os.makedirs(T + "/rv")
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
board = stub("board", f'echo "board $*" >>{log}\n[ "$1" = cards-json ] && echo "[]"\nexit 0\n')
sec = stub("sec", f'echo "sec $*" >>{log}\n')
os.environ.update(BOARD=board, SECRETARY=sec)
sw = mod.Sweep("o/p", False)
H = "d" * 40
REVIEW = ("[auto-review] changes\n\nFixes:\n1. tools/x.py: handle the empty case\n")
fails = 0


def check(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += not ok


def count(word):
    return sum(1 for l in open(log) if l.startswith(word)) if os.path.exists(log) else 0


def cards():
    return sum(1 for l in open(log) if l.startswith("board add")) if os.path.exists(log) else 0


clock = [1000.0]
sw.now = lambda: clock[0]
pend = lambda: sw.state_list("review-pending.json")

sw.followup("PR 7", "7", "5", H)  # merged, review not written yet
check("no file: no card", cards() == 0)
check("no file: pending, not done", len(pend()) == 1
      and "7" not in sw.state_list("review-followups.json"))
sw.sweep_pending()
check("still no file: still pending, no alert", len(pend()) == 1 and count("sec") == 0)
open(f"{T}/rv/pr-7-{H[:12]}-1.md", "w").write(REVIEW)
sw.sweep_pending()
check("review lands: one card", cards() == 1)
check("review lands: done, not pending", not pend()
      and "7" in sw.state_list("review-followups.json"))
sw.sweep_pending()
sw.followup("PR 7", "7", "5", H)
check("second tick: no second card", cards() == 1)

sw.followup("PR 8", "8", "6", "e" * 40)  # never reviewed
clock[0] += 3599
sw.sweep_pending()
check("59 min: no alert", count("sec") == 0)
clock[0] += 2
sw.sweep_pending()
check("60 min: one alert", count("sec") == 1)
sw.sweep_pending()
check("after alert: no second alert, done",
      count("sec") == 1 and "8" in sw.state_list("review-followups.json") and not pend())

# three PRs time out in one tick: one alert listing all
for k in ("21", "22", "23"):
    sw.followup("PR " + k, k, "5", k * 20)
clock[0] += 86400 + 3601  # past the 24 h alert window
sw.sweep_pending()
check("3 timeouts: one more alert", count("sec") == 2)
body = [l for l in open(log) if l.startswith("sec") and "3 merged" in l]
check("alert names all three", len(body) == 1
      and all(f"PR {k} " in open(log).read() for k in ("21", "22", "23")))
check("3 timeouts: all done, none pending", not pend()
      and {"21", "22", "23"} <= set(sw.state_list("review-followups.json")))
# a fourth within 24 h waits, then joins the next alert
sw.followup("PR 24", "24", "5", "4" * 40)
clock[0] += 3601
sw.sweep_pending()
check("within 24h: no alert, still pending", count("sec") == 2 and len(pend()) == 1)
clock[0] += 86400
sw.sweep_pending()
check("after 24h: next alert", count("sec") == 3 and not pend())

# backfill: PR 9 marked done with a changes review and no card
sw.save_list("review-followups.json", ["9"])
open(f"{T}/rv/pr-9-{'f' * 12}-1.md", "w").write(REVIEW)
gh = stub("gh", 'echo \'[{"number":9,"headRefName":"claude4/9-x",'
          f'"headRefOid":"{"f" * 40}","mergedAt":"2026-12-20T10:00:00Z"}}]\'\n')
sw.gh = gh
sw.now = lambda: 1766235600.0  # 2026-12-20 13:00 UTC
before = cards()
sw.backfill_followups()
check("backfill: card for lost PR 9", cards() == before + 1)
sw.backfill_followups()
check("backfill runs once", cards() == before + 1)
print("fails", fails)
sys.exit(1 if fails else 0)
