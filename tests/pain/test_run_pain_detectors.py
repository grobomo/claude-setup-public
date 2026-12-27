#!/usr/bin/python3 -I
"""Tests for tools/run-pain-detectors (#3097) with fake sensors in a temp dir."""
import os, subprocess, sys, tempfile, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
TOOL = os.path.join(ROOT, "tools", "run-pain-detectors")


def sensor(d, name, body):
    p = os.path.join(d, name)
    with open(p, "w") as f:
        f.write("#!/bin/sh\n" + body + "\n")
    os.chmod(p, 0o755)


class T(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.s = os.path.join(self.tmp.name, "s")
        self.i = os.path.join(self.tmp.name, "i")
        os.mkdir(self.s)
        os.mkdir(self.i)
        self.addCleanup(self.tmp.cleanup)

    def run_it(self, **env):
        e = {k: v for k, v in os.environ.items() if not k.startswith("PAIN_")}
        e.update(PAIN_SENSOR_DIR=self.s, PAIN_INPUTS_DIR=self.i)
        e.update(env)
        e = {k: v for k, v in e.items() if v is not None}
        return subprocess.run([sys.executable, "-I", TOOL], capture_output=True, text=True,
                              env=e, timeout=60)

    def test_pain_read_only(self):
        sensor(self.s, "tool-x", 'test -z "$PAIN_RAISE" || echo RAISE >&2; exit 1')
        sensor(self.s, "fine", "exit 0")
        open(os.path.join(self.s, "notes.md"), "w").write("x")
        r = self.run_it()
        self.assertEqual(r.returncode, 0)
        self.assertEqual(r.stdout.strip(), "would raise tool-x (exit 1)")

    def test_read_only_env_has_no_raise(self):
        sensor(self.s, "a", 'test -z "$PAIN_RAISE"')
        r = self.run_it(PAIN_RAISE="1")  # caller env must not leak through
        self.assertEqual(r.stdout, "")

    def test_live_sets_raise(self):
        sensor(self.s, "a", 'test "$PAIN_RAISE" = 1')
        self.assertEqual(self.run_it().stdout.strip(), "would raise a (exit 1)")
        self.assertEqual(self.run_it(PAIN_DETECT_LIVE="1").stdout, "")

    def test_live_list_names_sensors(self):
        for n in ("idle-with-work", "bad-post"):
            sensor(self.s, n, 'test "$PAIN_RAISE" = 1')
        for n in ("idle-with-work", "bad-post"):  # fresh inputs: else "unknown", not run
            open(os.path.join(self.i, n), "w").write("[]")
        r = self.run_it(PAIN_DETECT_LIVE_LIST="idle-with-work")
        self.assertEqual(r.stdout.strip(), "would raise bad-post (exit 1)")

    def test_live_list_unset_or_empty(self):
        sensor(self.s, "idle-with-work", 'test -z "$PAIN_RAISE"')
        open(os.path.join(self.i, "idle-with-work"), "w").write("[]")
        self.assertEqual(self.run_it().stdout, "")
        self.assertEqual(self.run_it(PAIN_DETECT_LIVE_LIST="").stdout, "")

    def test_live_all_beats_list(self):
        for n in ("idle-with-work", "bad-post"):
            sensor(self.s, n, 'test "$PAIN_RAISE" = 1')
        for n in ("idle-with-work", "bad-post"):
            open(os.path.join(self.i, n), "w").write("[]")
        r = self.run_it(PAIN_DETECT_LIVE="1", PAIN_DETECT_LIVE_LIST="idle-with-work")
        self.assertEqual(r.stdout, "")

    def test_stale_input(self):
        sensor(self.s, "ci-failing", "touch %s/ran" % self.tmp.name)
        p = os.path.join(self.i, "ci-failing")
        open(p, "w").write("[]")
        os.utime(p, (1, 1))
        r = self.run_it()
        self.assertEqual(r.returncode, 1)
        self.assertEqual(len(r.stderr.strip().splitlines()), 1)
        self.assertFalse(os.path.exists(os.path.join(self.tmp.name, "ran")))

    def test_timeout(self):
        sensor(self.s, "slow", "sleep 30")  # sh forks sleep: a grandchild
        t0 = time.monotonic()
        r = self.run_it(PAIN_DETECT_TIMEOUT="0.5")
        self.assertLess(time.monotonic() - t0, 10)
        self.assertEqual(r.returncode, 1)
        self.assertIn("timed out", r.stderr)

    def test_budget_skips_rest(self):
        sensor(self.s, "a-slow", "sleep 0.3")
        sensor(self.s, "b-late", "exit 1")
        r = self.run_it(PAIN_DETECT_BUDGET="0.1")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(r.stdout, "")
        self.assertIn("out of time (0.1s), skipped: b-late", r.stderr)

    def test_any_name_runs(self):
        sensor(self.s, "Odd_Name", "exit 1")
        self.assertEqual(self.run_it().stdout.strip(), "would raise Odd_Name (exit 1)")

    def test_no_inputs_dir(self):
        r = self.run_it(PAIN_INPUTS_DIR=None)
        self.assertEqual(r.returncode, 2)
        self.assertEqual(len(r.stderr.strip().splitlines()), 1)

    def marker(self):
        return os.path.join(self.tmp.name, "ran")

    def test_absent_input_is_unknown(self):
        sensor(self.s, "tool-crash", "touch %s" % self.marker())
        r = self.run_it()
        self.assertEqual(r.returncode, 0)
        self.assertIn("unknown tool-crash", r.stderr)
        self.assertFalse(os.path.exists(self.marker()))

    def test_partly_missing_is_bad(self):
        sensor(self.s, "state-mismatch", "touch %s" % self.marker())
        open(os.path.join(self.i, "state-mismatch-board"), "w").write("[]")
        r = self.run_it()
        self.assertEqual(r.returncode, 1)
        self.assertNotIn("unknown", r.stderr)
        self.assertFalse(os.path.exists(self.marker()))

    def test_unknown_next_to_stale_is_bad(self):
        sensor(self.s, "tool-crash", "exit 0")
        sensor(self.s, "ci-failing", "exit 0")
        p = os.path.join(self.i, "ci-failing")
        open(p, "w").write("[]")
        os.utime(p, (1, 1))
        r = self.run_it()
        self.assertEqual(r.returncode, 1)
        self.assertIn("unknown tool-crash", r.stderr)
        self.assertIn("ci-failing stale", r.stderr)


if __name__ == "__main__":
    unittest.main()
