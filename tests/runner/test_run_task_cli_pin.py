"""run-task refuses a Claude CLI below the hook pin 2.1.295 (#3015, decision 0144).
Run: python3 -I tests/runner/test_run_task_cli_pin.py
RUN_TASK_PATH points at a mutated copy for a mutation check."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
RUN_TASK = os.environ.get("RUN_TASK_PATH", os.path.join(HERE, "..", "..", "modules", "runner", "run-task"))


class CliPin(unittest.TestCase):
    def run_with(self, version_out, version_rc=0):
        t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, t, True)
        os.mkdir(os.path.join(t, "bin"))
        c = os.path.join(t, "bin", "claude")
        with open(c, "w") as f:
            f.write('#!/bin/bash\nif [ "$1" = --version ]; then echo "$FAKE_VER"; exit $FAKE_RC; fi\n'
                    'echo "$@" >> "%s/calls"\nexit 0\n' % t)
        os.chmod(c, 0o755)
        env = dict(os.environ, FAKE_VER=version_out, FAKE_RC=str(version_rc),
                   PATH=os.path.join(t, "bin") + os.pathsep + os.environ["PATH"])
        # no hub: a run that passes the check dies on the brief ("cannot build
        # brief", exit 2) before any claude call; a refusal says so on stderr
        p = subprocess.run([sys.executable, RUN_TASK, "--task", "x", "--lease", "x",
                            "--role", "builder", "--sock", os.path.join(t, "none"),
                            "--run-dir", os.path.join(t, "run"), "--token", "t"],
                           env=env, capture_output=True, text=True, timeout=60)
        return p, os.path.exists(os.path.join(t, "calls"))

    def refused(self, p, called):
        self.assertEqual(p.returncode, 2, p.stderr)
        self.assertFalse(called)
        self.assertEqual(len(p.stderr.strip().splitlines()), 1, p.stderr)
        self.assertIn("2.1.295", p.stderr)
        self.assertIn("run not started", p.stderr)

    def test_below_pin(self):
        p, called = self.run_with("2.1.294 (Claude Code)")
        self.refused(p, called)
        self.assertIn("2.1.294", p.stderr)

    def test_old_major_minor(self):
        p, called = self.run_with("1.9.999")
        self.refused(p, called)

    def test_garbage(self):
        for out in ("garbage", "", "v2.1.400"):
            p, called = self.run_with(out)
            self.refused(p, called)

    def test_failing_version(self):
        p, called = self.run_with("2.1.400", 1)
        self.refused(p, called)

    def test_at_and_above_pin_start(self):
        for v in ("2.1.295 (Claude Code)", "2.1.332 (Claude Code)", "2.2.0", "10.0.0"):
            p, called = self.run_with(v)
            self.assertNotIn("below the pin", p.stderr, v)
            self.assertNotIn("cannot read", p.stderr, v)
            self.assertIn("cannot build brief", p.stderr, v)  # got past the check
            self.assertFalse(called)


if __name__ == "__main__":
    unittest.main()
