#!/usr/bin/python3 -I
"""check-job-results.py [GAP_HOURS] (#2870, part of #1728).

Runs list-scheduled-jobs.py --json. Fails, one line per job, when
the newest history row of a job has ok false, or the job has a gap
(a missed due run) in the last GAP_HOURS (3). Each entry of a run's
"jobs" list (#2864; missing = empty) is a job of its own: its newest
result 'failed' fails, 'running' and 'ok' pass. A job that is merely
late is check-timers-overdue.sh's business, not this one's.
Test hooks: JOBS_JSON_CMD (command printing the JSON, split like a
shell line), JOBS_NOW (epoch s).
"""
import json, os, shlex, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
LISTER = os.path.join(HERE, "..", "..", "scheduled-jobs",
                      "list-scheduled-jobs.py")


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
    for j in jobs:
        n += 1
        name = j.get("job") or j.get("unit") or "?"
        hist = j.get("history") or []
        if hist and hist[-1].get("ok") is False:
            bad.append(f"{name} failed ({hist[-1].get('result') or 'failed'})")
        late = [g for g in j.get("gaps") or [] if g >= now - hours * 3600]
        if late:
            bad.append(f"{name} missed {len(late)} due run(s) "
                       f"in the last {hours:g}h")
        sub = {}  # newest result per entry of the runs' jobs lists
        for r in hist:
            for e in r.get("jobs") or []:
                sub[e.get("name", "?")] = e.get("result")
        for s, res in sub.items():
            n += 1
            if res == "failed":
                bad.append(f"{name}/{s} failed")
    if bad:
        print("; ".join(bad) if len(bad) == 1 else "jobs failed:")
        if len(bad) > 1:
            print("\n".join(bad))
        return 1
    print(f"ok: {n} jobs checked")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
