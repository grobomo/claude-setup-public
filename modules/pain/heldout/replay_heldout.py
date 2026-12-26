#!/usr/bin/env python3
"""Replay held-out scenarios against sensors; print only counts (#3182).

usage: python3 -I replay_heldout.py SCENARIO_DIR SENSOR_DIR
Each SCENARIO_DIR/*.json: {name, sensor, env, expect_exit}. "sensor" is a
file name inside SENSOR_DIR. Output is ONLY 'passed N failed M': never a
scenario name, content or sensor output (no-leak rule). Exit 0 no failure,
1 any failure, 2 usage, missing dir or no .json scenario file (prints
'no scenarios': an empty set is not a pass, #3202). Read only.
"""
import json, os, subprocess, sys

TIMEOUT_S = 10


def _one(path, sensor_dir):
    """True if the scenario passes. Any error counts as a fail."""
    try:
        with open(path) as f:
            sc = json.load(f)
        sensor = sc["sensor"]
        if not isinstance(sensor, str) or sensor != os.path.basename(sensor) or not sensor:
            return False
        env = {str(k): str(v) for k, v in (sc.get("env") or {}).items()}
        env.setdefault("PATH", "/usr/bin:/bin")
        r = subprocess.run([os.path.join(sensor_dir, sensor)], env=env, cwd=sensor_dir,
                           stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=TIMEOUT_S)
        return r.returncode == int(sc["expect_exit"])
    except Exception:
        return False


def run(scenario_dir, sensor_dir):
    """Return (passed, failed)."""
    passed = failed = 0
    for n in sorted(os.listdir(scenario_dir)):
        if n.endswith(".json"):
            if _one(os.path.join(scenario_dir, n), sensor_dir):
                passed += 1
            else:
                failed += 1
    return passed, failed


def main(argv):
    if len(argv) != 3 or not os.path.isdir(argv[1]) or not os.path.isdir(argv[2]):
        print("usage: replay_heldout.py SCENARIO_DIR SENSOR_DIR")
        return 2
    if not any(n.endswith(".json") for n in os.listdir(argv[1])):
        print("no scenarios")
        return 2
    p, f = run(argv[1], argv[2])
    print("passed %d failed %d" % (p, f))
    return 1 if f else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
