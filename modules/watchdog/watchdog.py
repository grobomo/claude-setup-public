#!/usr/bin/env python3
"""watchdog.py (#1788, plan rebuild-phase-2 step 4): one pass over the checks.

Runs each executable in CHECKS (sorted). Exit 0 = ok, else fail; first output line = reason.
STATE/state.json keeps consecutive failures per check; a pass resets it. When a counter
reaches 2 the watchdog calls start-repair with the failed check names, then resets that
counter, so a lasting fault asks again every second run (lock and cap decide, E5, E6).
env: WATCHDOG_CHECKS (default: checks.d beside this file), WATCHDOG_STATE
     (default /var/lib/watchdog), START_REPAIR (default: start-repair beside this file).
Exit 0 always unless the state cannot be written (1): a failed check is data, not an error.
"""
import json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
FAILS = 2


def run_check(path):
    try:
        r = subprocess.run([path], capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as e:
        return False, "cannot run: %s" % type(e).__name__
    line = (r.stdout.strip().splitlines() or [""])[0][:200]
    return r.returncode == 0, line


def main():
    checks = os.environ.get("WATCHDOG_CHECKS", os.path.join(HERE, "checks.d"))
    state_dir = os.environ.get("WATCHDOG_STATE", "/var/lib/watchdog")
    path = os.path.join(state_dir, "state.json")
    try:
        counts = json.load(open(path))
    except (OSError, ValueError):
        counts = {}
    due = []
    for name in sorted(os.listdir(checks)):
        p = os.path.join(checks, name)
        if not (os.path.isfile(p) and os.access(p, os.X_OK)):
            continue
        ok, why = run_check(p)
        print("%s: %s %s" % (name, "ok" if ok else "fail", why))
        counts[name] = 0 if ok else counts.get(name, 0) + 1
        if counts[name] >= FAILS:
            due.append(name)
            counts[name] = 0
    if due:
        subprocess.run([os.environ.get("START_REPAIR", os.path.join(HERE, "start-repair"))] + due)
    try:
        tmp = path + ".tmp"
        with open(tmp, "w") as f:
            json.dump(counts, f)
        os.replace(tmp, path)
    except OSError as e:
        print("watchdog: cannot write state: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
