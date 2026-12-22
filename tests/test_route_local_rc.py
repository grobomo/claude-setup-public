"""#2025: a local run's rc comes from tools/as-worker's step log
(as-WORKER.log) when the router has none; rc 124 reaches the
run-limit timeout path."""
import atexit, datetime, importlib.machinery, importlib.util, os, shutil, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
tmp = tempfile.mkdtemp()
atexit.register(shutil.rmtree, tmp, True)
os.environ["XDG_STATE_HOME"] = tmp
os.environ["ROUTE_AS_WORKER_LOG_DIR"] = tmp
loader = importlib.machinery.SourceFileLoader("rc", os.path.join(HERE, "..", "tools", "route-cards-to-workers"))
spec = importlib.util.spec_from_loader("rc", loader)
rc = importlib.util.module_from_spec(spec)
loader.exec_module(rc)
fails = 0


def check(name, ok):
    global fails
    fails += not ok
    print("PASS" if ok else "FAIL", name)


def iso(t):
    return datetime.datetime.fromtimestamp(t).astimezone().strftime("%Y-%m-%dT%H:%M:%S%z")


def log(worker, *lines):
    with open(os.path.join(tmp, f"as-{worker}.log"), "w") as f:
        f.write("".join(l + "\n" for l in lines))


T = 1_800_000_000
log("claude4",
    f"{iso(T - 9000)}\troute-1756\tstart\tbash -lc x",
    f"{iso(T - 5000)}\troute-1756\tend\trc=1",
    f"{iso(T)}\troute-1756\tstart\tbash -lc x",
    f"{iso(T + 3660)}\troute-1756\tend\trc=124",
    f"{iso(T + 3700)}\troute-1757\tend\trc=0",
    f"{iso(T + 3800)}\troute-1756\tend\trc=oops",
    "garbage line")
check("current run's end wins over an older one", rc.local_log_rc("claude4", 1756, T) == 124)
check("other card's line not used", rc.local_log_rc("claude4", 1758, T) is None)
check("line before the start time ignored", rc.local_log_rc("claude4", 1756, T + 4000) is None)
check("no log file -> None", rc.local_log_rc("claude9", 1756, T) is None)
log("claude5", f"{iso(T + 10)}\troute-1756\tend\trc=124 extra",
    f"{iso(T + 10)} route-1756 end rc=124")
check("malformed lines -> None", rc.local_log_rc("claude5", 1756, T) is None)
check("note shows rc 124", rc.end_cause(1756, T, T + 3660, rc.local_log_rc("claude4", 1756, T)).startswith("rc 124,"))
check("no line keeps rc ?", rc.end_cause(1756, T, T + 3660, None).startswith("rc ?,"))

# End to end: a local row whose run ended; rc 124 must reach timed_out.
r = rc.Router(False)
r.workers = ["claude4"]
acts, seen = [], []
r.act = lambda *a: acts.append(a)
r.prs = lambda w, n, since=None, fresh=False: []
r.where = lambda w: None
r.reap_left = lambda *a: None
r.timed_out = lambda card, worker, h, pid, started, now: seen.append(r.rcs.get(card)) or " (timed out)"
for name in ("last_message", "flag", "needs_pr", "start_error", "card_target_pr", "grace_read"):
    setattr(rc, name, lambda *a, **k: None)
rc.alive = lambda *a, **k: False
r.c.execute("INSERT INTO routes(card, worker, started, pid, state) VALUES(1756, 'claude4', ?, 0, 'running')", (T,))
card = {"number": 1756, "status": "Now", "agent": "claude4", "labels": [rc.LABEL], "state": "OPEN"}
try:
    r.check([card], T + 3660)
except Exception as e:
    print("check raised", type(e).__name__, e)
notes = [a for a in acts if a[0] == "note"]
check("rc 124 from the log reaches the timeout path", seen == [124])
check("the card note says rc 124", any("rc 124," in str(a) for a in notes))
print("FAILED" if fails else "ok")
sys.exit(1 if fails else 0)
