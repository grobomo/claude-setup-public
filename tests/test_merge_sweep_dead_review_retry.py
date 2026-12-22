"""#2218: the merge sweep retries a dead merged-PR review job once (at
most 3 per run, obeys the load gate), and drops a row whose retry died
too, with one log line and no alert entry.
Run: python3 -I tests/test_merge_sweep_dead_review_retry.py"""
import atexit, contextlib, fcntl, importlib.machinery, importlib.util
import io, os, shutil, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.environ.update(XDG_STATE_HOME=T + "/x", STATE_DIR=T + "/st",
                  PR_REPO="o/p", REVIEW_DIR=T + "/rv",
                  ROUTE_LIMITS=T + "/none.csv", ROUTE_LOADAVG=T + "/load",
                  ROUTE_MEMINFO=T + "/mem")
os.makedirs(T + "/rv")
open(T + "/load", "w").write("0.1 0.1 0.1 1/1 1\n")
open(T + "/mem", "w").write("MemAvailable:  4000000 kB\n")
ld = importlib.machinery.SourceFileLoader(
    "m", HERE + "/../tools/route-merge-green-prs")
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("m", ld))
ld.exec_module(m)
D = T + "/st/review-jobs/"
os.makedirs(D)
H = "c" * 40
fails = 0


def check(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += not ok


def job(n, rc=False, old=True):
    s = D + f"merged-pr-{n}-{H[:12]}"
    for x in (".out", ".lock") + ((".rc",) if rc else ()):
        open(s + x, "w").close()
        if old:
            os.utime(s + x, (1, 1))


def run(rows):
    """Fresh state, rows of (pr, retried?); returns (started, log, sweep)."""
    sw = m.Sweep("o/p", False)
    now = time.time()
    sw.save_list("review-followups.json", [])
    sw.save_list("review-pending.json", [
        dict({"pr": n, "card": "1", "head": H, "at": now,
              "started": now - 2000}, **({"retried": now - 2000} if r else {}))
        for n, r in rows])
    started = []
    sw.start_review = lambda who, n, head: started.append(n) or True
    sent = []
    m.call = lambda *a: sent.append(a) or (0, "")
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        sw.sweep_pending()
    return started, buf.getvalue(), sw, sent


job("10")
st, lg, sw, _ = run([("10", False)])
check("dead job -> one retry", st == ["10"])
check("retried recorded",
      sw.state_list("review-pending.json")[0].get("retried"))

job("11")
f = open(D + f"merged-pr-11-{H[:12]}.lock")
fcntl.flock(f, fcntl.LOCK_EX)
st, *_ = run([("11", False)])
check("live lock -> no retry", st == [])
fcntl.flock(f, fcntl.LOCK_UN)

job("12", rc=True)
st, *_ = run([("12", False)])
check(".rc present -> no retry", st == [])

job("13", old=False)
st, *_ = run([("13", False)])
check("young job (< REVIEW_TIMEOUT) -> no retry", st == [])

job("14")
st, lg, sw, _ = run([("14", True)])
pend = [str(x["pr"]) for x in sw.state_list("review-pending.json")]
check("dead twice -> not started again", st == [])
check("dead twice -> row dropped", "14" not in pend)
check("dead twice -> one log line",
      lg.count("PR 14: review job died twice; no post-merge review") == 1)
# alert path: a late row plus the dead-twice row; alert lists only 15
job("15", rc=True)
sw = m.Sweep("o/p", False)
sw.save_list("review-followups.json", [])
sw.save_list("review-pending.json", [
    {"pr": "14", "card": "1", "head": H, "at": 1, "started": 1, "retried": 1},
    {"pr": "15", "card": "1", "head": H, "at": 1, "started": 1}])
sw.seen.pop("lastNoReviewAlert", None)
sent = []
m.call = lambda *a: sent.append(a) or (0, "")
with contextlib.redirect_stdout(io.StringIO()):
    sw.sweep_pending()
body = " ".join(str(x) for a in sent for x in a)
check("alert sent for the late row", "PR 15" in body)
check("dead-twice row not in the alert", "PR 14" not in body)

for n in ("20", "21", "22", "23", "24"):
    job(n)
st, *_ = run([(n, False) for n in ("20", "21", "22", "23", "24")])
check("5 dead rows -> 3 retries in one run", len(st) == 3)

# load gate: real start_review refuses when busy, so no "retried"
job("30")
open(T + "/load", "w").write("99 99 99 1/1 1\n")
sw = m.Sweep("o/p", False)
now = time.time()
sw.save_list("review-pending.json", [{"pr": "30", "card": "1", "head": H,
                                      "at": now, "started": now - 2000}])
with contextlib.redirect_stdout(io.StringIO()):
    sw.sweep_pending()
check("busy host -> not marked retried",
      "retried" not in sw.state_list("review-pending.json")[0])
print("fails", fails)
sys.exit(1 if fails else 0)
