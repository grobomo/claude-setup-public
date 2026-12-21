#!/usr/bin/env python3
"""jobs (#1920, part of #1728): the clock tick's job drop-dir.

Drop-dir JOBS_DIR holds, per job, an executable NAME and a manifest NAME.json:
  {"every": N, "timeout": SECONDS}   (every default 1 tick, timeout default 60)
The tick counter lives in STATE_DIR/ticks (one integer). A job is due when
counter % every == 0. Jobs run one at a time, each under its own flock
(STATE_DIR/NAME.lock) and timeout. A failure, timeout, bad manifest or a lock
held by a previous run raises one pain signal and never stops the other jobs.

usage: jobs.py --list-jobs   env: CLOCK_JOBS_DIR, CLOCK_STATE_DIR
"""
import fcntl, json, os, subprocess, sys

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
        job = {"name": name, "path": path, "every": 1, "timeout": DEFAULT_TIMEOUT, "error": None}
        try:
            mf = os.path.join(jobs_dir, name + ".json")
            if os.path.exists(mf):
                with open(mf) as f:
                    m = json.load(f)
                job["every"], job["timeout"] = int(m.get("every", 1)), float(m.get("timeout", DEFAULT_TIMEOUT))
                if job["every"] < 1 or job["timeout"] <= 0:
                    raise ValueError("every and timeout must be positive")
        except (OSError, ValueError, TypeError, AttributeError) as e:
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
    return n


def _pain(hub, name, tick_no, why):
    try:
        hub.call("POST", "/pain", {"kind": "clock-job-failed", "text": "Clock job %s: %s" % (name, why)},
                 key="clock-job-%s-%d" % (name, tick_no))
    except Exception:  # pain is best effort; the tick must go on
        pass


def run_job(job, state_dir, hub, tick_no):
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
            return "locked"
        try:
            r = subprocess.run([job["path"]], timeout=job["timeout"], stdin=subprocess.DEVNULL,
                               stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        except subprocess.TimeoutExpired:
            _pain(hub, name, tick_no, "timed out after %gs" % job["timeout"])
            return "timeout"
        except Exception as e:  # cannot exec, etc.
            _pain(hub, name, tick_no, "could not run: %s" % e)
            return "failed"
        if r.returncode != 0:
            tail = r.stderr.decode("utf-8", "replace").strip()[-200:]
            _pain(hub, name, tick_no, "exit %d. %s" % (r.returncode, tail))
            return "failed"
        return "ok"
    finally:
        lock.close()


def run_due(hub, jobs_dir, state_dir):
    """Advance the counter, run due jobs. Returns {name: result}. Never raises."""
    results = {}
    try:
        n = next_tick(state_dir)
        for job in list_jobs(jobs_dir):
            if n % job["every"] == 0 or job["error"]:
                try:
                    results[job["name"]] = run_job(job, state_dir, hub, n)
                except Exception as e:
                    _pain(hub, job["name"], n, "runner error: %s" % e)
                    results[job["name"]] = "failed"
    except Exception as e:
        results["_error"] = str(e)
    return results


def main(argv):
    jobs_dir = os.environ.get("CLOCK_JOBS_DIR", "jobs.d")
    if argv[1:] == ["--list-jobs"]:
        for j in list_jobs(jobs_dir):
            print("%s\tevery=%d\ttimeout=%g%s" % (j["name"], j["every"], j["timeout"],
                  "\tERROR " + j["error"] if j["error"] else ""))
        return 0
    print("usage: jobs.py --list-jobs", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
