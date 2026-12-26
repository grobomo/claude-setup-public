#!/usr/bin/env python3
"""canary-touched flags a stale scan file (#3229).
usage: python3 -I tests/pain/test_canary_touched_age.py"""
import os, subprocess, sys, tempfile, time, unittest

S = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..",
                 "modules", "pain", "sensors", "canary-touched")
TEXT = "no canary token SECRETTEXT"


def run(age, extra=None):
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, "scan")
        open(p, "w").write(TEXT + "\n")
        t = time.time() - age
        os.utime(p, (t, t))
        env = {"PATH": os.environ["PATH"], "PAIN_CANARY_SCAN_FILE": p}
        env.update(extra or {})
        return subprocess.run([sys.executable, "-I", S], env=env,
                              capture_output=True, text=True)


class T(unittest.TestCase):
    def test_fresh_ok(self):
        self.assertEqual(run(0).returncode, 0)

    def test_stale_fails_no_text(self):
        r = run(3 * 3600)
        self.assertEqual(r.returncode, 1)
        self.assertEqual(r.stdout.strip(), "canary scan stale")
        self.assertNotIn("SECRETTEXT", r.stdout + r.stderr)

    def test_custom_max_age(self):
        self.assertEqual(run(600, {"PAIN_CANARY_SCAN_MAX_AGE": "300"}).returncode, 1)
        self.assertEqual(run(3 * 3600, {"PAIN_CANARY_SCAN_MAX_AGE": "86400"}).returncode, 0)


if __name__ == "__main__":
    unittest.main()
