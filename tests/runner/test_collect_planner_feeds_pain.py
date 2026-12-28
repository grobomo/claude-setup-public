"""Pins what src_pain of modules/runner/collect-planner-feeds makes
from run-pain-detectors output (#3697, part of #1728).
Run: python3 -I tests/runner/test_collect_planner_feeds_pain.py"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
FEEDS = os.path.join(REPO, "modules", "runner", "collect-planner-feeds")


class T(unittest.TestCase):
    def rows(self, text):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        src = os.path.join(d, "pain")
        with open(src, "w") as f:
            f.write(text)
        env = dict(os.environ, STATE_DIR=os.path.join(d, "s"),
                   PLANNER_FEED_PAIN_CMD="cat " + src)
        for n in ("PLAN", "CARDS", "UNITS", "CI", "TITLES", "CASES",
                  "MAINLOG"):
            env["PLANNER_FEED_%s_CMD" % n] = "true"
        env["MASTER_LOG_DIR"] = os.path.join(d, "m")
        p = subprocess.run([FEEDS, "--state-dir", env["STATE_DIR"]],
                           env=env, capture_output=True, text=True,
                           timeout=60)
        self.assertEqual(p.returncode, 0, p.stderr)
        with open(p.stdout.strip()) as f:
            rs = [json.loads(l) for l in f]
        return [r for r in rs if r["source"] == "pain pass"]

    def test_no_pain_lines_no_rows(self):
        self.assertEqual(self.rows("ok foo\nfresh x\nfilled y\n"), [])

    def test_would_raise_one_row_each(self):
        rs = self.rows("would raise ci-failing (exit 1): why\n"
                       "ok foo\n"
                       "would raise idle (exit 2)\n"
                       "would raise ci-failing (exit 1): again\n")
        self.assertEqual([(r["key"], r["kind"], r["fact"]) for r in rs], [
            ("pain-ci-failing", "pain",
             "would raise ci-failing (exit 1): why"),
            ("pain-idle", "pain", "would raise idle (exit 2)")])

    def test_open_case_line_is_not_a_row(self):
        self.assertEqual(self.rows("open case disk-full\n"), [])


if __name__ == "__main__":
    unittest.main()
