#!/usr/bin/python3 -I
"""check-job-results.py [GAP_HOURS] (#2870, part of #1728).

Runs list-scheduled-jobs.py --json. Fails, one line per job, when
the newest history row of a job has ok false, or the job has a gap
(a missed due run) in the last GAP_HOURS (3). Each entry of a run's
"jobs" list (#2864; missing = empty) is a job of its own: its newest
result 'failed' fails, 'running' and 'ok' pass. A job that is merely
late is check-timers-overdue.sh's business, not this one's.
Sticky (#4949): a failure is remembered in a state file (JOBS_STATE,
default ~/.local/state/health-checks/job-results.json) and stays a
failure until that job has a newer passing run; a failed row that ages
out of the journal window, or a job with no history, is not a recovery.
Test hooks: JOBS_STATE, JOBS_JSON_CMD (command printing the JSON, split like a
shell line), JOBS_NOW (epoch s).
"""
import json, os, shlex, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
LISTER = os.path.join(HERE, "..", "..", "scheduled-jobs",
                      "list-scheduled-jobs.py")


STATE = os.environ.get("JOBS_STATE") or os.path.expanduser(
    "~/.local/state/health-checks/job-results.json")
KEEP = 7 * 86400  # a remembered failure older than this is dropped


def load():
    try:
        d = json.load(open(STATE))
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def save(d):
    try:
        os.makedirs(os.path.dirname(STATE), exist_ok=True)
        tmp = STATE + ".tmp"
        json.dump(d, open(tmp, "w"))
        os.replace(tmp, STATE)
    except OSError as e:
        print(f"cannot save state: {e}", file=sys.stderr)


def main(argv):
    hours = float(argv[1]) if len(argv) > 1 else 3
    now = float(os.environ.get("JOBS_NOW") or time.time())
    cmd = shlex.split(os.environ.get("JOBS_JSON_CMD", "")) or [
        sys.executable, "-I", LISTER, "--json"]
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=50)
        data = json.loads(p.stdout)
        jobs = data["jobs"]
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as e:
        print(f"cannot read job list: {e}")
        return 1
    bad, n = [], 0
    cur = {}   # key -> (run time, text) seen failing now
    fixed = {}  # key -> newest passing run time seen now
    for j in jobs:
        n += 1
        name = j.get("job") or j.get("unit") or "?"
        hist = j.get("history") or []
        if hist and hist[-1].get("ok") is False:
            cur[name] = (hist[-1].get("at") or 0, f"{name} failed "
                         f"({hist[-1].get('result') or 'failed'})")
        elif hist and hist[-1].get("ok") is True:
            fixed[name] = hist[-1].get("at") or 0
        late = [g for g in j.get("gaps") or [] if g >= now - hours * 3600]
        if late:
            bad.append(f"{name} missed {len(late)} due run(s) "
                       f"in the last {hours:g}h")
        sub = {}  # newest (run time, result) per entry of the jobs lists
        for r in hist:
            for e in r.get("jobs") or []:
                sub[e.get("name", "?")] = (r.get("at") or 0, e.get("result"))
        for s, (at, res) in sub.items():
            n += 1
            if res == "failed":
                cur[f"{name}/{s}"] = (at, f"{name}/{s} failed")
            elif res == "ok":
                fixed[f"{name}/{s}"] = at
    old = load()
    new = {}
    for k, v in old.items():
        at = v.get("at", 0) if isinstance(v, dict) else 0
        if k in cur or fixed.get(k, -1) > at or now - at > KEEP:
            continue  # re-seen below, recovered by a newer run, or stale
        new[k] = v
        bad.append(f"{k} failed, no newer passing run")
    for k, (at, text) in cur.items():
        new[k] = {"at": max(at, (old.get(k) or {}).get("at", 0)
                            if isinstance(old.get(k), dict) else 0)}
        bad.append(text)
    save(new)
    if bad:
        print("; ".join(bad) if len(bad) == 1 else "jobs failed:")
        if len(bad) > 1:
            print("\n".join(bad))
        return 1
    print(f"ok: {n} jobs checked")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
