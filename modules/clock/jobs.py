#!/usr/bin/env python3
"""jobs (#1920, part of #1728): the clock tick's job drop-dir.

Drop-dir JOBS_DIR holds, per job, an executable NAME and a manifest NAME.json:
  {"every": N, "timeout": SECONDS}   (every default 1 tick, timeout default 60)
  or {"at": "HH:MM", "tz": "Area/City", "timeout": SECONDS} (#2523): daily, on
  the first tick at or after HH:MM in tz (default: system zone), at most once
  a day (stamp STATE_DIR/NAME.day holds the last run date). at + every: refused.
Optional "memory_max": "600M" (#2604): the job runs in a transient scope with that
cap (systemd-run --scope -q -p MemoryMax=600M -p MemorySwapMax=100M, plus --user in the user clock).
Value: digits with an optional K, M, G or T suffix. Without the key the job runs as before.
The tick counter lives in STATE_DIR/ticks (one integer). A job is due when
counter % every == 0. Due jobs run side by side, at most max_parallel at once
(#2566; default 1 = one at a time, the root clock; --run-due uses CLOCK_PARALLEL,
default 4), each under its own flock (STATE_DIR/NAME.lock) and timeout. A failure, timeout, bad manifest or a lock
held by a previous run raises one pain signal and never stops the other jobs.

usage: jobs.py --list-jobs | --run-due
env: HUB_SOCK, CLOCK_JOBS_DIR, CLOCK_STATE_DIR, CLOCK_PARALLEL
"""
import concurrent.futures, contextlib, datetime, fcntl, json, os, re, subprocess, sys, time
from zoneinfo import ZoneInfo

DEFAULT_TIMEOUT = 60


def list_jobs(jobs_dir):
    """[{name, path, every, timeout, error}] sorted by name. A bad manifest sets error."""
    out = []
    if not os.path.isdir(jobs_dir):
        return out
    for name in sorted(os.listdir(jobs_dir)):
        path = os.path.join(jobs_dir, name)
        if name.endswith(".json") or not os.path.isfile(path) or not os.access(path, os.X_OK):
            continue
        job = {"name": name, "path": path, "every": 1, "timeout": DEFAULT_TIMEOUT, "at": None, "tz": None,
               "memory_max": None, "error": None}
        try:
            mf = os.path.join(jobs_dir, name + ".json")
            if os.path.exists(mf):
                with open(mf) as f:
                    m = json.load(f)
                job["every"], job["timeout"] = int(m.get("every", 1)), float(m.get("timeout", DEFAULT_TIMEOUT))
                if job["every"] < 1 or job["timeout"] <= 0:
                    raise ValueError("every and timeout must be positive")
                if m.get("memory_max") is not None:
                    if not re.fullmatch(r"[1-9]\d*[KMGT]?", str(m["memory_max"])):
                        raise ValueError("memory_max must be digits and an optional K, M, G or T")
                    job["memory_max"] = str(m["memory_max"])
                if "at" in m:
                    if "every" in m:
                        raise ValueError("set at or every, not both")
                    if not re.fullmatch(r"([01]\d|2[0-3]):[0-5]\d", str(m["at"])):
                        raise ValueError("at must be HH:MM (24 h)")
                    job["at"] = m["at"]
                    if m.get("tz"):
                        ZoneInfo(m["tz"])  # raises on an unknown zone
                        job["tz"] = m["tz"]
        except (OSError, ValueError, TypeError, AttributeError, KeyError) as e:
            job["error"] = "bad manifest: %s" % e
        out.append(job)
    return out


def next_tick(state_dir):
    """Increment and return the persisted tick counter (1 on first use)."""
    os.makedirs(state_dir, exist_ok=True)
    p = os.path.join(state_dir, "ticks")
    try:
        with open(p) as f:
            n = int(f.read().strip()) + 1
    except (OSError, ValueError):
        n = 1
    tmp = p + ".tmp"
    with open(tmp, "w") as f:
        f.write("%d\n" % n)
    os.replace(tmp, p)
    _note_gap(p + ".ts")
    return n


GAP_S = 2 * 15 * 60  # more than two 15 min ticks missed -> job.gap


def _note_gap(ts_path, now=None):
    """Store this tick's wall time; write one job.gap line when the last
    tick was more than GAP_S ago (#2937, part of #1728). No ts file or a
    bad one writes nothing. Best effort: never fails a tick."""
    now = time.time() if now is None else now
    try:
        try:
            with open(ts_path) as f:
                last = float(f.read().strip())
        except (OSError, ValueError):
            last = None
        tmp = ts_path + ".tmp"
        with open(tmp, "w") as f:
            f.write("%d\n" % now)
        os.replace(tmp, ts_path)
        if last is not None and now - last > GAP_S:
            _mlog("job.gap", "clock", "%d min since last tick" % ((now - last) // 60), 2)
    except Exception:
        pass


def _pain(hub, name, tick_no, why):
    try:
        hub.call("POST", "/pain", {"kind": "clock-job-failed", "text": "Clock job %s: %s" % (name, why),
                                    # one case per job: a repeat failure merges (#2676)
                                    "fingerprint": "clock-job-failed:" + name},
                 key="clock-job-%s-%d" % (name, tick_no))
    except Exception:  # pain is best effort; the tick must go on
        pass


MASTER_LOG = os.environ.get("CLOCK_MASTER_LOG") or os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools", "master-log")


def _mlog(kind, name, msg, level=1):
    """Best effort master-log event (#2897, part of #1728): part=jobs,
    subject=job name. Any error (tool missing, broken, disk) is ignored:
    the master log must never fail a job."""
    try:
        import importlib.machinery, importlib.util
        loader = importlib.machinery.SourceFileLoader("master_log", MASTER_LOG)
        spec = importlib.util.spec_from_loader("master_log", loader)
        mod = importlib.util.module_from_spec(spec)
        loader.exec_module(mod)
        mod.add("jobs", kind, level, name, msg)
    except (Exception, SystemExit):  # a broken tool may sys.exit on load
        pass


def _track_fails(state_dir, name, failed):
    """Repeat failure alarm (#5007, part of #1728): count consecutive failed
    runs in STATE/NAME.fails; the 2nd in a row raises one pain under the
    fingerprint clock-job-repeat:NAME (the pain route files a card; nothing
    goes to the user). A good run resets. Best effort, never fails a job."""
    p = os.path.join(state_dir, name + ".fails")
    try:
        if not failed:
            if os.path.exists(p):
                os.remove(p)
            return 0
        try:
            k = int(open(p).read().strip() or 0)
        except (OSError, ValueError):
            k = 0
        k += 1
        here = os.path.dirname(os.path.abspath(__file__))
        sys.path.insert(0, os.path.join(here, "..", "..", "tools"))
        from atomic_write import write_atomic
        write_atomic(p, "%d\n" % k)
        return k
    except OSError:
        return 0


def _pain_repeat(hub, name, tick_no, k, why):
    """The pain for the 2nd and later failure in a row (see _track_fails)."""
    if k < 2:
        return
    try:
        hub.call("POST", "/pain",
                 {"kind": "clock-job-repeat", "fingerprint": "clock-job-repeat:" + name,
                  "text": "Clock job %s failed %d runs in a row: %s" % (name, k, why)},
                 key="clock-job-repeat-%s-%d" % (name, tick_no))
    except Exception:
        pass


def job_command(job, user_scope=False):
    """argv for a job: its path, wrapped in a capped scope (MemoryMax and MemorySwapMax=100M) when memory_max is set (#2604, #2873)."""
    if not job.get("memory_max"):
        return [job["path"]]
    return ["systemd-run"] + (["--user"] if user_scope else []) + [
        "--scope", "-q", "-p", "MemoryMax=" + job["memory_max"],
        "-p", "MemorySwapMax=100M", job["path"]]


def run_job(job, state_dir, hub, tick_no, user_scope=False):
    """Run one job under its lock and timeout. Returns "ok" | "failed" | "timeout" | "locked" | "bad"."""
    name = job["name"]
    if job["error"]:
        _pain(hub, name, tick_no, job["error"])
        return "bad"
    os.makedirs(state_dir, exist_ok=True)
    lock = open(os.path.join(state_dir, name + ".lock"), "w")  # plain-write: empty flock file, no content
    try:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            _pain(hub, name, tick_no, "previous run still holds the lock, skipped")
            _mlog("job.late", name, "previous run still holds the lock, skipped", 2)
            return "locked"
        _mlog("job.started", name, "started (tick %d)" % tick_no)
        t0 = time.monotonic()  # run time on the done line (card LX of #1728, #3272)
        try:
            r = subprocess.run(job_command(job, user_scope), timeout=job["timeout"], stdin=subprocess.DEVNULL,
                               stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        except subprocess.TimeoutExpired:
            _pain(hub, name, tick_no, "timed out after %gs" % job["timeout"])
            _mlog("job.failed", name, "timed out after %gs" % job["timeout"], 2)
            _pain_repeat(hub, name, tick_no, _track_fails(state_dir, name, True), "timed out after %gs" % job["timeout"])
            return "timeout"
        except Exception as e:  # cannot exec, etc.
            _pain(hub, name, tick_no, "could not run: %s" % e)
            _mlog("job.failed", name, "could not run: %s" % e, 2)
            _pain_repeat(hub, name, tick_no, _track_fails(state_dir, name, True), "could not run: %s" % e)
            return "failed"
        if r.returncode != 0:
            tail = r.stderr.decode("utf-8", "replace").strip()[-200:]
            _pain(hub, name, tick_no, "exit %d. %s" % (r.returncode, tail))
            _mlog("job.failed", name, "exit %d. %s" % (r.returncode, tail), 2)
            _pain_repeat(hub, name, tick_no, _track_fails(state_dir, name, True), "exit %d. %s" % (r.returncode, tail))
            return "failed"
        _track_fails(state_dir, name, False)
        _mlog("job.done", name, "ok in %.1f s" % (time.monotonic() - t0))
        return "ok"
    finally:
        lock.close()


def _local_now(job, now):
    """now (aware datetime, default: the clock) in the job's zone."""
    now = now or datetime.datetime.now(datetime.timezone.utc)
    return now.astimezone(ZoneInfo(job["tz"])) if job["tz"] else now.astimezone()


def _daily_due(job, state_dir, now):
    """(due, today) for an at job: past HH:MM and no stamp for today yet."""
    local = _local_now(job, now)
    today = local.strftime("%Y-%m-%d")
    try:
        with open(os.path.join(state_dir, job["name"] + ".day")) as f:
            if f.read().strip() == today:
                return False, today
    except OSError:
        pass
    return local.strftime("%H:%M") >= job["at"], today


def _stamp(state_dir, name, today):
    p = os.path.join(state_dir, name + ".day")
    with open(p + ".tmp", "w") as f:
        f.write(today + "\n")
    os.replace(p + ".tmp", p)


def run_due(hub, jobs_dir, state_dir, now=None, max_parallel=1, user_scope=False, step=None, clock=time.monotonic):
    """Advance the counter, run due jobs. Returns {name: result}. Never raises.
    now: aware datetime for tests (default: the clock). max_parallel > 1 runs
    due jobs in a thread pool of that size (#2566); hub.call must be thread-safe
    (tick.Hub opens a new connection per call, StderrHub only prints).
    user_scope: capped jobs use systemd-run --user (the user clock, #2604).
    step: optional context manager factory, step("job NAME") wraps each run
    (the root tick passes tick.step: start/end lines with seconds, #2809).
    clock: monotonic seconds source (tests inject a fake). The tick prints
    'tick N took S s'; over CLOCK_SLOW_TICK_SEC (default 120) it posts a
    clock-slow-tick pain (#3108, part of #1728)."""
    results = {}
    t0 = clock()
    n = None
    try:
        n = next_tick(state_dir)
        due_jobs = []
        for job in list_jobs(jobs_dir):
            today = None
            if job["at"] and not job["error"]:
                due, today = _daily_due(job, state_dir, now)
            else:
                due = n % job["every"] == 0 or job["error"]
            if due:
                due_jobs.append((job, today))

        def one(job, today):
            try:
                with (step("job %s" % job["name"]) if step else contextlib.nullcontext()):
                    r = run_job(job, state_dir, hub, n, user_scope)
                if today and r != "locked":
                    _stamp(state_dir, job["name"], today)
                return r
            except Exception as e:
                _pain(hub, job["name"], n, "runner error: %s" % e)
                return "failed"

        if max_parallel > 1 and len(due_jobs) > 1:
            with concurrent.futures.ThreadPoolExecutor(max_workers=max_parallel) as pool:
                futs = {j["name"]: pool.submit(one, j, t) for j, t in due_jobs}
            for name, f in futs.items():
                results[name] = f.result()
        else:
            for j, t in due_jobs:
                results[j["name"]] = one(j, t)
    except Exception as e:
        results["_error"] = str(e)
    _report_tick(hub, n, clock() - t0)
    return results


def _report_tick(hub, n, secs):
    """Print the real tick duration; pain if too slow. Never raises."""
    try:
        print("tick %s took %.1f s" % (n, secs))
        try:
            limit = float(os.environ.get("CLOCK_SLOW_TICK_SEC", "120"))
        except ValueError:
            limit = 120.0
        if secs > limit:
            hub.call("POST", "/pain",
                     {"kind": "clock-slow-tick", "fingerprint": "clock-slow-tick",
                      "text": "Clock tick %s took %.0f s (limit %g s)" % (n, secs, limit)},
                     key="clock-slow-tick-%s" % n)
    except Exception:  # best effort; the tick must go on
        pass


def parallel_from_env():
    """CLOCK_PARALLEL (default 4, #2566); a bad or < 1 value means 1."""
    try:
        return max(1, int(os.environ.get("CLOCK_PARALLEL", "4")))
    except ValueError:
        return 1


class StderrHub:
    """Stand-in when no hub answers: each pain call is one stderr line."""

    def call(self, method, path, body=None, key=None):
        if path == "/pain":
            print("clock-user-jobs: pain: %s" % (body or {}).get("text", ""), file=sys.stderr)
        return {}


def run_due_cli(jobs_dir, state_dir):
    """--run-due (#2536): run due user-account jobs (cleanups.timer calls it).
    Pain goes to the hub at HUB_SOCK if it answers, else to stderr.
    Always exit 0: a failed job is reported, never a crash of the runner."""
    sock = os.environ.get("HUB_SOCK", "/run/claude-hub/hub.sock")
    hub = None
    try:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I drops the script dir
        import tick
        hub = tick.Hub(sock, os.environ.get("HUB_TOKEN", "clock"))
        hub.call("GET", "/time")
    except Exception as e:
        print("clock-user-jobs: pain: hub not answering at %s (%s); pain goes to stderr"
              % (sock, e), file=sys.stderr)
        hub = StderrHub()
    res = run_due(hub, jobs_dir, state_dir, max_parallel=parallel_from_env(), user_scope=True)
    if "_error" in res:
        print("clock-user-jobs: pain: runner error: %s" % res["_error"], file=sys.stderr)
    return 0


def main(argv):
    jobs_dir = os.environ.get("CLOCK_JOBS_DIR", "jobs.d")
    if argv[1:] == ["--list-jobs"]:
        for j in list_jobs(jobs_dir):
            when = "at=%s%s" % (j["at"], " " + j["tz"] if j["tz"] else "") if j["at"] else "every=%d" % j["every"]
            print("%s\t%s\ttimeout=%g%s" % (j["name"], when, j["timeout"],
                  "\tERROR " + j["error"] if j["error"] else ""))
        return 0
    if argv[1:] == ["--run-due"]:
        return run_due_cli(jobs_dir, os.environ.get("CLOCK_STATE_DIR", "state"))
    print("usage: jobs.py --list-jobs | --run-due", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
