#!/usr/bin/env python3
"""Every sensor with a producer emits its catalog kind (#2312, part of #1728).
usage: python3 -I tests/pain/test_sensor_emits_catalog_kind.py

For each kind in modules/pain/catalog.json whose sensor is in
modules/pain/sensors/ and has a producer in modules/pain/producers/: write a
fixture input that makes the sensor fail, run it through verify.cleared with
PAIN_RAISE=1 and PAIN_CMD set to a stub pain-raise, and check every emitted
--kind equals the catalog kind and every --source is a row of
modules/pain/rcas.d with that kind. A kind with no producer goes in
UNPAIRED; a sensor that emits nothing or the wrong kind goes in
KNOWN_MISMATCH. Both need a reason; a stale entry fails.
"""
import json, os, stat, sys, tempfile, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
PAIN = os.path.join(ROOT, "modules", "pain")
SENSORS = os.path.join(PAIN, "sensors")
PRODUCERS = os.path.join(PAIN, "producers")
sys.path.insert(0, PAIN)
import verify  # noqa: E402

UNPAIRED = {
    "resource_oom": "reads /proc/meminfo directly, no producer",
    "producer_stale": "reads the producer's own heartbeat, no producer",
    "master_log_health": "reads the master log files directly, no producer (#2903)",
    "predictor_drift": "reads score lines in the master log directly, no producer (#3135)",
    "canary_touched": "no producer yet: reads saved canary_scan output; the producer is a later card (#3180)",
    "chain_unsealed": "reads seal.json written by tick.py directly, no producer; verify.py wiring is a later card (#3255)",
}
KNOWN_MISMATCH = {
    "detached_job_stale": "emits its kind, but no wiki/rca page serves it yet, so its source has no rca-signals.json row (#3325)",
    "hook_deny_repeat": "emits its kind, but no wiki/rca page serves it yet, so its source has no rca-signals.json row (#3325)",
    "planner_starved": "emits its kind, but no wiki/rca page serves it yet, so its source has no rca-signals.json row (#3350)",
    "planner_raised": "emits its kind, but no wiki/rca page serves it yet, so its source has no rca-signals.json row (#3350)",
}

# sensor -> list of runs; each run is {input file name: content}. Each run
# makes the sensor fail and should raise every RCA the sensor serves.
# A name "env:VAR" is no file: VAR is set to a new empty dir (data-wiped).
FIXTURES = {
    "bad-post": [{"bad-post": json.dumps([
        {"issue": 1, "author": "claude", "body": "done --react"},
        {"issue": 2, "author": "claude", "body": "x" * 9000},
        {"issue": 3, "author": "claude", "body": "reply"},
        {"issue": 4, "author": "claude", "body": "pick one <!-- ask: a -->"},
        {"issue": 4, "author": "claude", "body": "Closing note."}])}],
    "data-wiped": [{"data-wiped-baseline": json.dumps({"files": 3, "bytes": 30}),
                    "env:PAIN_DATA_DIR": ""}],
    "detached-job-stale": [{"detached-jobs": json.dumps({"jobs": [
        {"name": "j1", "every": 1, "last_mtime": 1}]})}],
    "hook-deny-repeat": [{"hook-denials": json.dumps({"denials": [
        {"task": "t1", "hook": "h1", "count": 3}]})}],
    "duplicate-post": [{"duplicate-post": json.dumps({"posts": [
        {"task": "t1", "step": "s1", "issue": 1, "body": "hi"}] * 2})}],
    "guard-refused": [{"guard-refused": json.dumps({"posts": [
        {"subject": "daily reflection", "ts": 1, "status": "refused"}]})}],
    "ci-failing": [{"ci-failing": json.dumps([
        {"name": n, "branch": "main", "event": "push", "conclusion": "failure",
         "createdAt": "2026-12-22T10:00:00Z"}
        for n in ("e2e-log", "log-e2e", "comms-app-browser", "screenshot-check")])}],
    "planner-starved": [{"planner-starved": json.dumps({"standby": [
        {"worker": "w1", "since": 1}], "last_post": None})}],
    "planner-raised": [{"planner-raised": json.dumps({
        "t": int(time.time()), "key": "k1", "text": "x"}) + "\n"}],
    "tool-crash": [{"tool-crash": json.dumps({"tool": "tools/" + n, "rc": 1, "log": "x"})}
                   for n in ("route-prs", "route-cards-to-workers")],
    "state-mismatch": [{
        "state-mismatch-hub-tasks": json.dumps({"tasks": [
            {"id": "t1", "state": "claimed", "payload": {"card": 1}}]}),
        "state-mismatch-board": json.dumps({"task_line": "#1 x", "cards": [
            {"card": 1, "column": "Later", "labels": [], "status_block": True}]})}],
    "idle-with-work": [{"idle-with-work": json.dumps({"startable": 2, "idle": [
        {"slot": "w1", "idleSince": "2020-01-01T00:00:00Z"}]})}],
    "main-red": [{"main-red": json.dumps([
        {"conclusion": "failure", "createdAt": "2026-01-01T00:00:00Z", "status": "completed"}])}],
    "past-due": [{"past-due": json.dumps({"deadlines": [
        {"id": "d1", "state": "pending", "due_at": 1}]})}],
    "session-overrun": [{"session-overrun": "123 99999 claude\n"}],
    "unchecked-push": [{"unchecked-push": json.dumps({
        "pushes": [{"tree": "a1"}], "checks": [{"tree": "b2", "ok": True}]})}],
    "unread-attachment": [{"unread-attachment": json.dumps({
        "now": 100000, "hours": 1, "messages": [{"id": "m1", "ts": 0, "attachments": ["a.png"]}],
        "opened": []})}],
    "unsaved-work": [{"unsaved-work-handoff": "x", "unsaved-work-last-run": "x"}],
    "verdict-invalid": [{"verdict-invalid": json.dumps({"verdicts": [
        {"pr": 1, "changed": ["a"], "looked": ["b"], "text": "ok"}]})}],
}
STUB = "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \"$PAIN_STUB_LOG\"\n"


sys.path.insert(0, PAIN)
import rcas_loader


def load(name):
    with open(os.path.join(PAIN, name) if name == "catalog.json"
              else os.path.join(ROOT, "tests", "pain", name)) as f:
        return json.load(f)


def has_producer(sensor):
    files = [f for _, f, _ in verify.INPUT_FILES.get(sensor, [])]
    return any(os.path.exists(os.path.join(PRODUCERS, n)) for n in [sensor] + files)


def emitted(sensor, runs, sensor_dir=SENSORS):
    """[(kind, source)] from the stub log over all fixture runs."""
    out = []
    with tempfile.TemporaryDirectory() as tmp:
        stub, log = os.path.join(tmp, "pain-raise"), os.path.join(tmp, "log")
        with open(stub, "w") as f:
            f.write(STUB)
        os.chmod(stub, stat.S_IRWXU)
        old = dict(os.environ)
        os.environ.update(PAIN_RAISE="1", PAIN_CMD=stub, PAIN_STUB_LOG=log)
        try:
            for i, run in enumerate(runs):
                ind = os.path.join(tmp, "in%d" % i)
                os.mkdir(ind)
                for name, text in run.items():
                    if name.startswith("env:"):
                        os.environ[name[4:]] = os.path.join(ind, name[4:])
                        os.mkdir(os.environ[name[4:]])
                        continue
                    with open(os.path.join(ind, name), "w") as f:
                        f.write(text)
                if verify.cleared(sensor, "c1", sensor_dir, inputs_dir=ind):
                    out.append(("CLEARED", "fixture did not make it fail"))
        finally:
            os.environ.clear(); os.environ.update(old)
        if os.path.exists(log):
            with open(log) as f:
                lines = f.read().splitlines()
            for line in lines:
                a = line.split()
                get = lambda o: a[a.index(o) + 1] if o in a[:-1] else None
                out.append((get("--kind"), get("--source")))
    return out


def problems(cat, sig, sensor_dir=SENSORS, mismatch=KNOWN_MISMATCH):
    rows = {v["signal"]["source"]: v["signal"]["kind"] for v in sig.values()}
    out = []
    for kind, row in sorted(cat["kinds"].items()):
        s = row.get("sensor")
        if s is None:
            continue
        if not has_producer(s):
            if kind not in UNPAIRED:
                out.append("%s: no producer; add it to UNPAIRED" % kind)
            continue
        if kind in UNPAIRED:
            out.append("%s: has a producer, drop it from UNPAIRED" % kind)
        got = emitted(s, FIXTURES.get(s, [{}]), sensor_dir)
        bad = [g for g in got if g[0] != kind or rows.get(g[1]) != kind]
        if not got:
            bad = [(None, None)]
        if kind in mismatch:
            if not bad:
                out.append("%s: emits its kind, drop it from KNOWN_MISMATCH" % kind)
        else:
            out += ["%s: sensor %s emitted kind %s source %s" % (kind, s, k, src)
                    for k, src in bad]
    return out


class Emits(unittest.TestCase):
    def test_main(self):
        self.assertEqual(problems(load("catalog.json"), rcas_loader.signals()), [])

    def test_reasons(self):
        for d in (UNPAIRED, KNOWN_MISMATCH):
            for k, why in d.items():
                self.assertTrue(why.strip(), k)

    def test_plain_run_raises_nothing(self):
        for name in ("unchecked-push", "unread-attachment", "unsaved-work", "verdict-invalid"):
            with tempfile.TemporaryDirectory() as tmp:
                stub, log = os.path.join(tmp, "pain-raise"), os.path.join(tmp, "log")
                with open(stub, "w") as f:
                    f.write(STUB)
                os.chmod(stub, stat.S_IRWXU)
                ind = os.path.join(tmp, "in")
                os.mkdir(ind)
                for k, v in FIXTURES[name][0].items():
                    with open(os.path.join(ind, k), "w") as f:
                        f.write(v)
                old = dict(os.environ)
                os.environ.pop("PAIN_RAISE", None)
                os.environ.update(PAIN_CMD=stub, PAIN_STUB_LOG=log)
                try:
                    self.assertFalse(verify.cleared(name, "c1", SENSORS, inputs_dir=ind))
                finally:
                    os.environ.clear(); os.environ.update(old)
                self.assertFalse(os.path.exists(log), name)

    def test_wrong_kind_fails(self):
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(SENSORS, "tool-crash")) as f:
                src = f.read()
            p = os.path.join(d, "tool-crash")
            with open(p, "w") as f:
                f.write(src.replace('"tool_crash"', '"main_red"').replace(
                    'os.path.dirname(os.path.abspath(__file__))', repr(SENSORS)))
            os.chmod(p, stat.S_IRWXU)
            got = emitted("tool-crash", FIXTURES["tool-crash"], d)
        self.assertIn(("main_red", "rca.0018"), got)


if __name__ == "__main__":
    unittest.main()
