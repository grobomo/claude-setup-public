#!/usr/bin/env python3
"""Replay held-out scenarios against sensors; print only counts (#3182).

usage: python3 -I replay_heldout.py [--runner fork|systemd-run] [--result FILE] SCENARIO_DIR SENSOR_DIR
--result FILE (#3247): also write {week, pass, fail, retired, rejected}
(integers, week = ISO week text) to FILE through a temp file and a
rename, mode 0600, for the scorer tick (split_scores.heldout). retired and
rejected count the files in the retired/ and rejected/ dirs next to
SCENARIO_DIR (the store, plan section 3). No names ever go in it.
--runner (#3212): "fork" (default) runs the sensor as a plain child; the
tests use it. "systemd-run" runs each sensor in its own sandboxed
transient unit (SANDBOX below; plan wiki/plans/pain-heldout-weekly.md
section 4); the weekly unit uses it. Needs root.
Each SCENARIO_DIR/*.json: {name, sensor, env, expect_exit}. "sensor" is a
file name inside SENSOR_DIR. Output is ONLY 'passed N failed M': never a
scenario name, content or sensor output (no-leak rule). Exit 0 no failure,
1 any failure, 2 usage, missing dir or no .json scenario file (prints
'no scenarios': an empty set is not a pass, #3202). Read only.
"""
import datetime, json, os, subprocess, sys, tempfile

TIMEOUT_S = 10
# The -p properties of the plan, section 4. Keep in step with
# pain-heldout-replay.service (tests/test_replay_heldout_units.sh).
SANDBOX = ["DynamicUser=yes", "PrivateNetwork=yes", "ProtectSystem=strict",
           "ProtectHome=yes", "PrivateTmp=yes", "NoNewPrivileges=yes",
           "CapabilityBoundingSet=", "RuntimeMaxSec=120",
           "InaccessiblePaths=/var/lib/pain-scorer"]


def command(runner, sensor_dir, sensor, env):
    """argv for one sensor run. Pure, so a test can read it."""
    if runner == "fork":
        return [os.path.join(sensor_dir, sensor)]
    cmd = ["/usr/bin/systemd-run", "--wait", "--pipe", "--collect", "--quiet"]
    for p in SANDBOX + ["BindReadOnlyPaths=%s:/in" % sensor_dir]:
        cmd += ["-p", p]
    for k, v in env.items():
        cmd.append("--setenv=%s=%s" % (k, v))
    return cmd + ["/in/" + sensor]


def _one(path, sensor_dir, runner="fork"):
    """True if the scenario passes. Any error counts as a fail."""
    try:
        with open(path) as f:
            sc = json.load(f)
        sensor = sc["sensor"]
        if not isinstance(sensor, str) or sensor != os.path.basename(sensor) or not sensor:
            return False
        env = {str(k): str(v) for k, v in (sc.get("env") or {}).items()}
        env.setdefault("PATH", "/usr/bin:/bin")
        # systemd-run (#3220): fixed env, so the scenario env cannot pick
        # which systemd-run runs; it reaches the sensor only via --setenv.
        call_env = env if runner == "fork" else {"PATH": "/usr/bin:/bin"}
        r = subprocess.run(command(runner, sensor_dir, sensor, env), env=call_env, cwd=sensor_dir,
                           stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=TIMEOUT_S)
        return r.returncode == int(sc["expect_exit"])
    except Exception:
        return False


def run(scenario_dir, sensor_dir, runner="fork"):
    """Return (passed, failed)."""
    passed = failed = 0
    for n in sorted(os.listdir(scenario_dir)):
        if n.endswith(".json"):
            if _one(os.path.join(scenario_dir, n), sensor_dir, runner):
                passed += 1
            else:
                failed += 1
    return passed, failed


def _count(d):
    try:
        return len(os.listdir(d))
    except OSError:
        return 0


def write_result(path, scenario_dir, passed, failed, today=None):
    """Write the week's numbers atomically: temp file in the same dir, rename."""
    iso = (today or datetime.date.today()).isocalendar()
    store = os.path.dirname(os.path.abspath(scenario_dir))
    data = {"week": "%d-W%02d" % (iso[0], iso[1]), "pass": passed,
            "fail": failed, "retired": _count(os.path.join(store, "retired")),
            "rejected": _count(os.path.join(store, "rejected"))}
    fd, tmp = tempfile.mkstemp(prefix=".result.", dir=os.path.dirname(os.path.abspath(path)))
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(data, f)
            f.write("\n")
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


def main(argv):
    runner, result = "fork", None
    argv = list(argv)
    while len(argv) > 3 and argv[1] in ("--runner", "--result"):
        if argv[1] == "--runner":
            if argv[2] not in ("fork", "systemd-run"):
                break
            runner = argv[2]
        else:
            result = argv[2]
        argv = argv[:1] + argv[3:]
    if len(argv) != 3 or not os.path.isdir(argv[1]) or not os.path.isdir(argv[2]):
        print("usage: replay_heldout.py [--runner fork|systemd-run] SCENARIO_DIR SENSOR_DIR")
        return 2
    if not any(n.endswith(".json") for n in os.listdir(argv[1])):
        print("no scenarios")
        return 2
    p, f = run(argv[1], argv[2], runner)
    print("passed %d failed %d" % (p, f))
    if result:
        try:
            write_result(result, argv[1], p, f)
        except OSError:
            print("cannot write result")
            return 2
    return 1 if f else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
