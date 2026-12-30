"""Pins src_assignments of modules/runner/collect-planner-feeds: one row
per worker -> card from PLANNER_FEED_ASSIGNMENTS_CMD (#4325, part of #1728).
Run: python3 -I tests/runner/test_collect_planner_feeds_assignments.py"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
FEEDS = os.path.join(REPO, "modules", "runner", "collect-planner-feeds")
TWO = "claude1 #11 working 5m\nclaude2 #22 waiting-ci 1h\n"


class T(unittest.TestCase):
    def run_feed(self, script_text, cards="[]"):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        script = os.path.join(d, "a.sh")
        with open(script, "w") as f:
            f.write(script_text)
        cf = os.path.join(d, "cards.json")
        with open(cf, "w") as f:
            f.write(cards)
        env = dict(os.environ, STATE_DIR=os.path.join(d, "s"),
                   MASTER_LOG_DIR=os.path.join(d, "m"),
                   PLANNER_STATE_DIR=os.path.join(d, "p"))
        for n in ("PLAN", "UNITS", "MAINLOG", "PAIN", "DELEGATE"):
            env["PLANNER_FEED_%s_CMD" % n] = "true"
        env["PLANNER_FEED_CI_CMD"] = "echo []"
        env["PLANNER_FEED_TITLES_CMD"] = "echo []"
        env["PLANNER_FEED_CASES_CMD"] = 'echo {"cases":[]}'
        env["PLANNER_FEED_CARDS_CMD"] = "cat " + cf
        env["PLANNER_FEED_ASSIGNMENTS_CMD"] = "bash " + script
        p = subprocess.run([FEEDS, "--state-dir", env["STATE_DIR"]],
                           env=env, capture_output=True, text=True,
                           timeout=60)
        self.assertEqual(p.returncode, 0, p.stderr)
        with open(p.stdout.strip()) as f:
            rs = [json.loads(l) for l in f]
        return rs, p.stderr

    def test_two_workers_two_rows(self):
        rs, _ = self.run_feed("cat <<'X'\n" + TWO + "X\n")
        a = [r for r in rs if r["source"] == "assignments"]
        self.assertEqual(sorted((r["key"], r["card"], r["kind"]) for r in a),
                         [("assign-claude1", 11, "assignment"),
                          ("assign-claude2", 22, "assignment")])

    def test_idle_worker_has_no_card(self):
        rs, _ = self.run_feed("echo 'claude3 - paused'\n")
        a = [r for r in rs if r["source"] == "assignments"]
        self.assertEqual([(r["key"], r["card"]) for r in a],
                         [("assign-claude3", None)])

    def test_failure_logs_skipped_and_other_rows_stay(self):
        cards = json.dumps([{"number": 7, "title": "t", "state": "OPEN",
                             "status": "Queued", "labels": []}])
        rs, err = self.run_feed("echo boom >&2; exit 3\n", cards)
        self.assertIn("assignments: skipped (", err)
        self.assertEqual([r for r in rs if r["source"] == "assignments"], [])
        self.assertEqual([r["key"] for r in rs if r["kind"] == "feed-error"],
                         [])
        self.assertIn("card-7", [r["key"] for r in rs])


if __name__ == "__main__":
    unittest.main()
