"""Tests for the sweep's merge-lock wait and busy-first order (#1660).
A child process holds merge.lock for N seconds.
Run: python3 -I tests/test_sweep_lock_wait.py"""
import importlib.machinery
import importlib.util
import atexit
import os
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.environ["XDG_STATE_HOME"] = T + "/x"
os.environ["STATE_DIR"] = T + "/st"
os.environ["REVIEW_DIR"] = T + "/rv"
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
import merge_lock  # noqa: E402

path = os.path.join(HERE, "..", "tools", "route-merge-green-prs")
ld = importlib.machinery.SourceFileLoader("sweepmod", path)
sp = importlib.util.spec_from_loader("sweepmod", ld)
mod = importlib.util.module_from_spec(sp)
ld.exec_module(mod)

fails = 0


def t(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += not ok


def holder(sec):
    os.makedirs(os.path.dirname(merge_lock.path()), exist_ok=True)
    code = ("import fcntl,os,sys,time;fd=os.open(sys.argv[1],os.O_RDWR|os.O_CREAT);"
            "fcntl.flock(fd,fcntl.LOCK_EX);print('x',flush=True);time.sleep(float(sys.argv[2]))")
    p = subprocess.Popen([sys.executable, "-I", "-c", code, merge_lock.path(), str(sec)],
                         stdout=subprocess.PIPE)
    p.stdout.readline()  # lock is held
    return p


logs = []
mod.log = logs.append
sw = mod.Sweep("o/r", False)

# held 3 s, wait 20 s -> acquired, wait logged
os.environ["SWEEP_LOCK_WAIT"] = "20"
p = holder(3)
with sw.lock("7") as held:
    t("3 s hold: lock acquired by waiting", held is True)
t("wait time logged", any("PR 7: waited" in m for m in logs))
t("not in busy list", 7 not in sw.seen.get("busy", []))
p.wait()

# held 30 s, wait 2 s -> busy
os.environ["SWEEP_LOCK_WAIT"] = "2"
p = holder(30)
t0 = time.monotonic()
with sw.lock("7") as held:
    t("30 s hold, wait 2: busy", held is False)
t("waited about 2 s", 1.5 < time.monotonic() - t0 < 6)
t("busy line logged", any("PR 7: merge lock busy" in m for m in logs))
t("PR 7 saved as busy", sw.seen.get("busy") == [7])
p.kill()
p.wait()

# next tick visits PR 7 first, and moves no cursor
prs = [{"number": n, "headRefOid": "%040d" % n} for n in (3, 5, 7, 9)]
sw.p0_cards = lambda: set()
order = sw.order(prs)
t("busy PR 7 first next tick", order[0][0]["number"] == 7 and order[0][1] is None)
t("others still follow", sorted(p["number"] for p, _ in order) == [3, 5, 7, 9])

# lock free: success clears the busy mark
with sw.lock("7") as held:
    t("free lock: acquired", held is True)
t("busy mark cleared", "busy" not in sw.seen)
t("order back to normal", sw.order(prs)[0][0]["number"] == 3)
# 30 s holder, 3 PRs, wait 2: one full wait, not three
sw.lock_busy_seen = False
sw.wait_until = None
sw.seen.pop("busy", None)
os.environ["SWEEP_LOCK_WAIT"] = "2"
p = holder(30)
t0 = time.monotonic()
for n in ("11", "12", "13"):
    with sw.lock(n) as held:
        t("PR %s busy" % n, held is False)
el = time.monotonic() - t0
t("3 PRs cost one wait (~2 s)", 1.5 < el < 4)
t("all 3 in busy list", sw.seen.get("busy") == [11, 12, 13])
# wait capped by budget - tail - elapsed, floor 0
sw.lock_busy_seen = False
sw.wait_until = time.monotonic() + 0.5
t0 = time.monotonic()
with sw.lock("14") as held:
    pass
t("wait capped to ~0.5 s", time.monotonic() - t0 < 1.5)
sw.lock_busy_seen = False
sw.wait_until = time.monotonic() - 5
t0 = time.monotonic()
with sw.lock("15") as held:
    pass
t("past deadline: wait 0", time.monotonic() - t0 < 0.5)
p.kill()
p.wait()
print("fail", fails)
sys.exit(1 if fails else 0)
