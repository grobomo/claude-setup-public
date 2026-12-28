#!/usr/bin/env python3
"""Tests: follow.py follow, a GitHub rate limit is one SKIP line and exit 0 (#3835).
Run: python3 -I tests/ingest/test_follow_rate_limit.py. Env INGEST_DIR: a mutated copy of modules/ingest."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ING = os.environ.get("INGEST_DIR") or os.path.join(HERE, "..", "..", "modules", "ingest")
FOLLOW = os.path.join(ING, "follow.py")
T0 = "2026-12-21T10:00:00Z"


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.bin = os.path.join(self.d, "bin")
        os.mkdir(self.bin)
        self.state = os.path.join(self.d, "state")
        with open(self.state, "w") as f:
            f.write(T0 + "\n")
        self.env = dict(os.environ, PATH=self.bin + ":" + os.environ["PATH"], HUB_AGENT_TOKEN="0a0b0c")

    def run_follow(self, gh_body, mode="follow"):
        with open(os.path.join(self.bin, "gh"), "w") as f:
            f.write("#!/bin/sh\n" + gh_body + "\n")
        os.chmod(os.path.join(self.bin, "gh"), 0o755)
        a = [sys.executable, "-I", FOLLOW, mode, "--socket", os.path.join(self.d, "hub.sock"), "--repo", "o/r"]
        a += ["--state-file", self.state] if mode == "follow" else ["--since", T0]
        r = subprocess.run(a, env=self.env, capture_output=True, text=True, timeout=30)
        with open(self.state) as f:
            self.assertEqual(f.read(), T0 + "\n")
        return r

    def test_rate_limit_text_skips(self):
        r = self.run_follow("echo 'gh: x' >&2; echo 'API rate limit exceeded for user ID 1.' >&2; exit 1")
        self.assertEqual(r.returncode, 0, r.stderr)
        lines = r.stdout.strip().splitlines()
        self.assertEqual(len(lines), 1)
        self.assertTrue(lines[0].startswith("SKIP follow.py: rate limited"), lines)

    def test_exit_75_skips(self):
        r = self.run_follow("exit 75")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(r.stdout.startswith("SKIP follow.py: rate limited"), r.stdout)

    def test_other_error_fails(self):
        r = self.run_follow("echo 'HTTP 500' >&2; exit 1")
        self.assertEqual(r.returncode, 1)
        self.assertIn("FAIL follow.py", r.stderr)
        self.assertNotIn("SKIP", r.stdout)

    def test_catchup_rate_limit_still_fails(self):
        r = self.run_follow("echo 'API rate limit exceeded' >&2; exit 1", mode="catchup")
        self.assertEqual(r.returncode, 1)
        self.assertIn("FAIL follow.py", r.stderr)


if __name__ == "__main__":
    unittest.main()
