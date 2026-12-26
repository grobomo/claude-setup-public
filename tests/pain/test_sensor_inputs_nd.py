#!/usr/bin/env python3
"""Card ND of #1728 (#3325): the 4 sensors master-log-health,
predictor-drift, detached-job-stale and hook-deny-repeat get their input
from producers. usage: python3 -I tests/pain/test_sensor_inputs_nd.py
(a) producer -> tools/fill-pain-inputs -> fresh inputs dir -> sensor under
    env -i (PATH plus verify.input_env): exit 0 healthy, non-zero sick.
(b) all inputs absent: run-pain-detectors says "unknown NAME: no input yet".
(c) guard: every catalog sensor has an INPUT_FILES row or a NO_INPUT
    reason, and each row has a TABLE row with the same max age."""
import json, os, re, subprocess, sys, tempfile, time, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PAIN = os.path.join(ROOT, "modules", "pain")
sys.path.insert(0, PAIN)
import verify  # noqa: E402

FOUR = ("master-log-health", "predictor-drift", "detached-job-stale", "hook-deny-repeat")
PRODUCERS = ("master-log", "detached-jobs", "hook-denials")
PATH = "/usr/bin:/bin"


def fill(tmp, extra):
    """Run fill-pain-inputs with only the ND producers; returns the inputs dir."""
    prod = os.path.join(tmp, "prod")
    os.makedirs(prod, exist_ok=True)
    for p in PRODUCERS:
        dst = os.path.join(prod, p)
        if not os.path.exists(dst):
            os.symlink(os.path.join(PAIN, "producers", p), dst)
    inputs = os.path.join(tmp, "inputs")
    env = {"PATH": PATH, "HOME": tmp}
    env.update(extra)
    r = subprocess.run(["env", "-i"] + ["%s=%s" % kv for kv in env.items()]
                       + [os.path.join(ROOT, "tools", "fill-pain-inputs"), "--inputs-dir", inputs,
                          "--producers-dir", prod], capture_output=True, text=True, timeout=60)
    return inputs, r


def sensor(name, inputs):
    add, why = verify.input_env(name, inputs)
    assert add is not None, why
    env = dict(add, PATH=PATH)
    r = subprocess.run(["env", "-i"] + ["%s=%s" % kv for kv in env.items()]
                       + [os.path.join(PAIN, "sensors", name)], capture_output=True, text=True,
                       timeout=60)
    return r.returncode, r.stdout


def log_lines(d, seqs, scores=()):
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "master.jsonl"), "w") as f:
        for s in seqs:
            f.write(json.dumps({"seq": s, "part": "x", "kind": "y"}) + "\n")
        for i, (day, m) in enumerate(scores):
            f.write(json.dumps({"seq": seqs[-1] + 1 + i if seqs else i, "part": "pain",
                                "kind": "score.merged_prs", "subject": day,
                                "msg": "mase=%s" % m}) + "\n")


class ProducerToSensor(unittest.TestCase):
    def run_case(self, name, setup):
        with tempfile.TemporaryDirectory() as tmp:
            inputs, r = fill(tmp, setup(tmp))
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            return sensor(name, inputs)

    def test_master_log_health(self):
        ok = lambda t: (log_lines(os.path.join(t, "ml"), [1, 2, 3]) or {"MASTER_LOG_DIR": os.path.join(t, "ml")})
        sick = lambda t: (log_lines(os.path.join(t, "ml"), [1, 2, 5]) or {"MASTER_LOG_DIR": os.path.join(t, "ml")})
        self.assertEqual(self.run_case("master-log-health", ok)[0], 0)
        rc, out = self.run_case("master-log-health", sick)
        self.assertEqual(rc, 1)
        self.assertIn("seq gap: 5 after 2 (master.jsonl:3)", out)

    def test_master_log_health_stuck_spool(self):
        def sick(t):
            d = os.path.join(t, "ml")
            log_lines(d, [1])
            p = os.path.join(d, "spool.jsonl")
            with open(p, "w") as f:
                f.write('{"a": 1}\n')
            old = time.time() - 3600
            os.utime(p, (old, old))
            return {"MASTER_LOG_DIR": d}
        rc, out = self.run_case("master-log-health", sick)
        self.assertEqual(rc, 1)
        self.assertIn("spool stuck", out)

    def test_predictor_drift(self):
        days = ["2026-12-%02d" % d for d in range(1, 21)]

        def mk(m):
            def setup(t):
                log_lines(os.path.join(t, "ml"), [1], [(d, m) for d in days])
                return {"MASTER_LOG_DIR": os.path.join(t, "ml")}
            return setup
        self.assertEqual(self.run_case("predictor-drift", mk(0.5))[0], 0)
        rc, out = self.run_case("predictor-drift", mk(9))
        self.assertEqual(rc, 1, out)
        self.assertIn("predictor drift", out)

    def test_detached_job_stale(self):
        def mk(age):
            def setup(t):
                jobs, st = os.path.join(t, "jobs"), os.path.join(t, "st")
                os.makedirs(jobs)
                os.makedirs(st)
                with open(os.path.join(jobs, "j.json"), "w") as f:
                    f.write('{"every": 1}')
                p = os.path.join(st, "j.last")
                with open(p, "w") as f:
                    f.write("rc=0\n")
                os.utime(p, (time.time() - age, time.time() - age))
                return {"PAIN_JOBS_DIR": jobs, "PAIN_STATE_DIR": st}
            return setup
        self.assertEqual(self.run_case("detached-job-stale", mk(60))[0], 0)
        rc, out = self.run_case("detached-job-stale", mk(4 * 3600))
        self.assertEqual(rc, 2)
        self.assertIn("j (", out)

    def test_hook_deny_repeat(self):
        def mk(n):
            def setup(t):
                p = os.path.join(t, "src.json")
                with open(p, "w") as f:
                    json.dump({"denials": [{"task": "t1", "hook": "h", "count": n}]}, f)
                return {"PAIN_HOOK_DENIALS_SRC": p}
            return setup
        self.assertEqual(self.run_case("hook-deny-repeat", mk(1))[0], 0)
        rc, out = self.run_case("hook-deny-repeat", mk(3))
        self.assertEqual(rc, 1)
        self.assertIn("denied task t1 3 times", out)

    def test_no_source_is_skip(self):
        """Producers with no source exit 3: fill says SKIP, no file is left."""
        with tempfile.TemporaryDirectory() as tmp:
            inputs, r = fill(tmp, {})
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            for f in ("master-log-health", "predictor-drift-scores", "detached-jobs", "hook-denials"):
                self.assertIn("SKIP %s: no source" % f, r.stdout)
                self.assertFalse(os.path.exists(os.path.join(inputs, f)))


class Detectors(unittest.TestCase):
    def test_absent_inputs_are_unknown(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = {"PATH": PATH, "HOME": tmp, "PAIN_INPUTS_DIR": tmp}
            r = subprocess.run(["env", "-i"] + ["%s=%s" % kv for kv in env.items()]
                               + [os.path.join(ROOT, "tools", "run-pain-detectors")],
                               capture_output=True, text=True, timeout=180)
            for name in FOUR:
                self.assertIn("unknown %s: no input yet" % name, r.stderr)
                self.assertNotIn("would raise %s " % name, r.stdout)


class Guard(unittest.TestCase):
    def test_every_sensor_has_input_or_reason(self):
        with open(os.path.join(PAIN, "catalog.json")) as f:
            cat = json.load(f)
        sensors = {v["sensor"] for v in cat.values() if isinstance(v, dict) and v.get("sensor")}
        for s in sorted(sensors):
            has, why = s in verify.INPUT_FILES, verify.NO_INPUT.get(s, "")
            self.assertTrue(has or why.strip(), "%s: no INPUT_FILES row and no NO_INPUT reason" % s)
            self.assertFalse(has and s in verify.NO_INPUT, "%s: in both lists" % s)
        for s in FOUR:
            self.assertIn(s, verify.INPUT_FILES)

    def test_table_matches_max_age(self):
        with open(os.path.join(ROOT, "tools", "fill-pain-inputs")) as f:
            src = f.read()
        table = re.search(r"^TABLE='(.*?)'", src, re.S | re.M).group(1)
        ages = {ln.split()[0]: int(ln.split()[1]) for ln in table.splitlines() if ln.strip()}
        for s in FOUR:
            for _, fname, age in verify.INPUT_FILES[s]:
                self.assertEqual(ages.get(fname), age, "%s: TABLE age differs" % fname)


if __name__ == "__main__":
    unittest.main()
