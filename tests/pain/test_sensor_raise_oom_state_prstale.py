#!/usr/bin/env python3
"""resource-oom, state-mismatch and worker-pr-stale raise their catalog
kind under PAIN_RAISE=1 (#2333, part of #1728; pattern of #2325).
usage: python3 -I tests/pain/test_sensor_raise_oom_state_prstale.py
A stub PAIN_CMD records its argv. Bad input + PAIN_RAISE=1: one call,
--kind from modules/pain/catalog.json, --source its RCA, --retry-s 0,
--subject, --severity, --evidence. PAIN_RAISE unset, or good input: no
call. Exit codes: pain 1, good 0, either way.
"""
import json, os, subprocess, sys, tempfile, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SENSORS = os.path.join(ROOT, "modules", "pain", "sensors")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import rcas_loader
CAT = rcas_loader.catalog()


def kind_of(source):
    """The catalog kind of an RCA source, e.g. rca.0032 -> past_due."""
    return CAT["rcas"][source[len("rca."):]]["kind"]


MEM = "MemTotal: %d kB\nMemFree: 1 kB\nMemAvailable: %d kB\n"
PR = '[{"number": 7, "createdAt": "%s", "isDraft": false, "labels": []}]'
HUB = json.dumps({"tasks": [{"id": "t1", "state": "claimed", "payload": {"card": 1}}]})
BOARD = '{"task_line": "#1 x", "cards": [{"card": 1, "column": "Now", "labels": [], "status_block": %s}]}'
# sensor: (files {env var: (bad body, good body)}, expected source)
CASES = {
    "resource-oom": ({"PAIN_MEMINFO_FILE": (MEM % (1000, 10), MEM % (1000, 900))}, "rca.0031"),
    "worker-pr-stale": ({"PAIN_PRS_FILE": (PR % "2000-01-01T00:00:00Z", "[]")}, "rca.0032"),
    "state-mismatch": ({"PAIN_HUB_TASKS_FILE": (HUB, HUB),
                        "PAIN_BOARD_FILE": (BOARD % "false", BOARD % "true")}, "rca.0024"),
}


class Raise(unittest.TestCase):
    def run_s(self, sensor, bad, raise_):
        files, _ = CASES[sensor]
        with tempfile.TemporaryDirectory() as d:
            log = os.path.join(d, "argv")
            stub = os.path.join(d, "stub")
            with open(stub, "w") as f:
                f.write('#!/usr/bin/env python3\nimport json, sys\n'
                        'open(%r, "a").write(json.dumps(sys.argv[1:]) + "\\n")\n' % log)
            os.chmod(stub, 0o755)
            env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "PAIN_CMD": stub}
            if raise_:
                env["PAIN_RAISE"] = "1"
            for var, (b, g) in files.items():
                p = env[var] = os.path.join(d, var)
                with open(p, "w") as f:
                    f.write(b if bad else g)
            r = subprocess.run([os.path.join(SENSORS, sensor), "c1"], env=env,
                               capture_output=True, text=True, timeout=30)
            calls = []
            if os.path.exists(log):
                with open(log) as f:
                    calls = [json.loads(x) for x in f]
            return r.returncode, calls

    def test_bad_input_raises_catalog_kind_once(self):
        for sensor, (_, source) in CASES.items():
            with self.subTest(sensor):
                rc, calls = self.run_s(sensor, True, True)
                self.assertEqual(rc, 1)
                self.assertEqual(len(calls), 1, calls)
                a = calls[0]
                arg = lambda k: a[a.index(k) + 1]
                self.assertEqual(arg("--source"), source)
                self.assertEqual(arg("--kind"), kind_of(source))
                self.assertIn(arg("--kind"), CAT["kinds"])
                self.assertEqual(arg("--retry-s"), "0")
                self.assertIn(arg("--severity"), ("1", "2", "3"))
                self.assertTrue(arg("--subject") and arg("--evidence"))

    def test_read_only_without_raise(self):
        for sensor in CASES:
            with self.subTest(sensor):
                self.assertEqual(self.run_s(sensor, True, False), (1, []))

    def test_good_input_no_call(self):
        for sensor in CASES:
            with self.subTest(sensor):
                self.assertEqual(self.run_s(sensor, False, True), (0, []))


if __name__ == "__main__":
    unittest.main()
