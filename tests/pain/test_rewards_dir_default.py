#!/usr/bin/env python3
"""Readings default to the user state dir (#3116, decision 0227).
usage: python3 -I tests/pain/test_rewards_dir_default.py
"""
import os, stat, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "pain"))
import rewards


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.addCleanup(self.t.cleanup)
        self.old = dict(os.environ)
        self.addCleanup(lambda: (os.environ.clear(), os.environ.update(self.old)))
        os.environ.pop("PAIN_REWARDS_DIR", None)

    def test_unset_uses_xdg_state_home_mode_0700(self):
        os.environ["XDG_STATE_HOME"] = self.t.name
        rewards.write_reading("resource-oom", 35, 8, "percent")
        d = os.path.join(self.t.name, "claude-setup", "pain-readings")
        self.assertTrue(os.path.isfile(os.path.join(d, "resource-oom.json")))
        self.assertEqual(stat.S_IMODE(os.stat(d).st_mode), 0o700)

    def test_verdict_unset_uses_state_dir_mode_0700(self):
        os.environ["XDG_STATE_HOME"] = self.t.name
        rewards.write_verdict("resource-oom", "clean")
        d = os.path.join(self.t.name, "claude-setup", "pain-readings")
        self.assertTrue(os.path.isfile(os.path.join(d, "resource-oom.json")))
        self.assertEqual(stat.S_IMODE(os.stat(d).st_mode), 0o700)

    def test_unset_no_xdg_uses_home(self):
        os.environ.pop("XDG_STATE_HOME", None)
        os.environ["HOME"] = self.t.name
        self.assertEqual(rewards.rewards_dir(),
                         os.path.join(self.t.name, ".local/state/claude-setup/pain-readings"))

    def test_env_dir_wins(self):
        os.environ["XDG_STATE_HOME"] = self.t.name
        e = os.path.join(self.t.name, "mine")
        os.environ["PAIN_REWARDS_DIR"] = e
        rewards.write_reading("resource-oom", 35, 8, "percent")
        self.assertTrue(os.path.isfile(os.path.join(e, "resource-oom.json")))
        self.assertFalse(os.path.exists(os.path.join(self.t.name, "claude-setup")))

    def test_never_run_pain_rewards(self):
        os.environ.pop("XDG_STATE_HOME", None)
        self.assertNotIn("/run/", rewards.rewards_dir())


if __name__ == "__main__":
    unittest.main()
