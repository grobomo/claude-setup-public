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


    def stale_idle(self, stub_rc):
        """200 s old idle-with-work input; the stub logs its args, rewrites it, exits stub_rc (#3519)."""
        sensor(self.s, "idle-with-work", "touch %s" % self.marker())
        p = os.path.join(self.i, "idle-with-work")
        open(p, "w").write("[]")
        t = time.time() - 200
        os.utime(p, (t, t))
        log = os.path.join(self.tmp.name, "refill.log")
        stub = os.path.join(self.tmp.name, "refill")
        with open(stub, "w") as f:
            f.write('#!/bin/sh\necho "$*" >>%s\n' % log)
            if stub_rc == 0:
                f.write("echo '[]' >%s\n" % p)
            f.write("exit %d\n" % stub_rc)
        os.chmod(stub, 0o755)
        r = self.run_it(PAIN_REFILL_CMD=stub)
        return r, open(log).read()

    def test_stale_idle_is_refilled_once(self):
        r, log = self.stale_idle(0)
        self.assertEqual(log, "idle-with-work\n")
        self.assertTrue(os.path.exists(self.marker()))
        self.assertNotIn("skip idle-with-work", r.stderr)
        self.assertEqual(r.returncode, 0)

    def test_refill_fails_keeps_skip(self):
        r, log = self.stale_idle(1)
        self.assertEqual(log, "idle-with-work\n")
        self.assertIn("skip idle-with-work", r.stderr)
        self.assertEqual(r.returncode, 1)
        self.assertFalse(os.path.exists(self.marker()))

    # #3607: each would-raise line ends with the sensor's last output line.
    def lines(self, **env):
        r = self.run_it(**env)
        return r.stdout.splitlines()

    def test_reason_from_stdout(self):
        sensor(self.s, "fake", "echo 'data wiped: /x files 3->0 bytes 9->0'; exit 1")
        self.assertEqual(self.lines(), ["would raise fake (exit 1): data wiped: /x files 3->0 bytes 9->0"])

    def test_reason_from_stderr_last_line(self):
        sensor(self.s, "fake", "echo first >&2; echo no baseline >&2; echo >&2; exit 1")
        out = self.lines()
        self.assertEqual(len(out), 1)
        self.assertTrue(out[0].endswith(": no baseline"), out)

    def test_no_output_no_reason(self):
        sensor(self.s, "fake", "exit 1")
        self.assertEqual(self.lines(), ["would raise fake (exit 1)"])

    def test_long_line_cut_to_200(self):
        sensor(self.s, "fake", "printf 'a%.0s' $(seq 300); echo; exit 1")
        out = self.lines()
        self.assertEqual(out, ["would raise fake (exit 1): " + "a" * 200])

    def test_non_ascii_and_control_become_question_mark(self):
        sensor(self.s, "fake", "printf 'a\\303\\251b\\033[31mc\\001\\n'; exit 1")
        out = self.lines()
        self.assertEqual(out, ["would raise fake (exit 1): a??b?[31mc?"])

    def test_output_then_hang_is_killed(self):
        mark = os.path.join(self.tmp.name, "alive")
        sensor(self.s, "fake", "echo started; (sleep 2; touch %s) & sleep 30" % mark)
        t0 = time.monotonic()
        r = self.run_it(PAIN_DETECT_TIMEOUT="0.5")
        self.assertLess(time.monotonic() - t0, 10)
        self.assertEqual(r.returncode, 1)
        self.assertIn("timed out", r.stderr)
        self.assertEqual(r.stdout, "")
        time.sleep(2.5)
        self.assertFalse(os.path.exists(mark))  # grandchild died with the group

    def test_every_line_starts_would_raise(self):
        sensor(self.s, "a", "echo x; exit 1")
        sensor(self.s, "b", "exit 3")
        sensor(self.s, "c", "echo y >&2; exit 2")
        out = self.lines()
        self.assertEqual(len(out), 3)
        for line, n in zip(out, ((1, "a"), (3, "b"), (2, "c"))):
            self.assertTrue(line.startswith("would raise %s (exit %d)" % (n[1], n[0])), line)

    def test_unset_variable_is_unknown(self):  # #3615
        for n, var in (("chain-unsealed", "PAIN_SEAL_FILE"), ("data-wiped", "PAIN_DATA_DIR")):
            sensor(self.s, n, "exit 1")
            r = self.run_it()
            self.assertEqual(r.returncode, 0)
            self.assertEqual(r.stdout, "")
            self.assertIn("run-pain-detectors: unknown %s: %s not set" % (n, var), r.stderr)
            os.remove(os.path.join(self.s, n))

    def test_set_variable_runs_sensor(self):  # #3615
        sensor(self.s, "chain-unsealed", "exit 1")
        open(os.path.join(self.i, "seal.json"), "w").write("{}")
        r = self.run_it(PAIN_SEAL_FILE=os.path.join(self.i, "seal.json"))
        self.assertNotIn("unknown", r.stderr)
        self.assertEqual(r.stdout.strip(), "would raise chain-unsealed (exit 1)")


if __name__ == "__main__":
    unittest.main()
