"""Pins src_stuck of modules/runner/collect-planner-feeds: stuck-point
rows from PLANNER_STUCK_CMD (#3771, part of #1728).
Run: python3 -I tests/runner/test_collect_planner_feeds_stuck.py"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
FEEDS = os.path.join(REPO, "modules", "runner", "collect-planner-feeds")
TWO = ('{"key": "sp-a", "kind": "stuck-point", "fact": "A is stuck"}\n'
       '{"key": "sp-b", "kind": "stuck-point", "fact": "B is stuck"}\n')


class T(unittest.TestCase):
    def run_feed(self, cmd, cards="[]", extra=None):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        script = os.path.join(d, "stuck.sh")
        with open(script, "w") as f:
            f.write(cmd)
        marker = os.path.join(d, "called")
        cf = os.path.join(d, "cards.json")
        with open(cf, "w") as f:
            f.write(cards)
        env = dict(os.environ, STATE_DIR=os.path.join(d, "s"),
                   MASTER_LOG_DIR=os.path.join(d, "m"),
                   PLANNER_STATE_DIR=os.path.join(d, "p"),
                   MARKER=marker)
        env.pop("PLANNER_STUCK_CMD", None)
        for n in ("PLAN", "UNITS", "CI", "TITLES", "CASES", "MAINLOG",
                  "PAIN", "DELEGATE"):
            env["PLANNER_FEED_%s_CMD" % n] = "true"
        for n in ("CI", "TITLES"):
            env["PLANNER_FEED_%s_CMD" % n] = "echo []"
        env["PLANNER_FEED_CASES_CMD"] = "echo {\"cases\":[]}"
        env["PLANNER_FEED_CARDS_CMD"] = "cat " + cf
        if extra is not None:
            env["PLANNER_STUCK_CMD"] = "bash " + script
            env.update(extra)
        p = subprocess.run([FEEDS, "--state-dir", env["STATE_DIR"]],
                           env=env, capture_output=True, text=True,
                           timeout=60)
        self.assertEqual(p.returncode, 0, p.stderr)
        with open(p.stdout.strip()) as f:
            rs = [json.loads(l) for l in f]
        return rs, p.stderr, os.path.exists(marker)

    def test_two_rows_reach_the_feed(self):
        rs, _, _ = self.run_feed("cat <<'X'\n" + TWO + "X\n", extra={})
        self.assertEqual(sorted((r["key"], r["kind"], r["fact"]) for r in rs),
                         [("sp-a", "stuck-point", "A is stuck"),
                          ("sp-b", "stuck-point", "B is stuck")])

    def test_key_in_open_card_title_is_left_out(self):
        cards = json.dumps([{"number": 5, "title": "Fix sp-a now",
                             "state": "OPEN", "status": "Verify",
                             "labels": []}])
        rs, _, _ = self.run_feed("cat <<'X'\n" + TWO + "X\n", cards,
                                 extra={})
        self.assertEqual([r["key"] for r in rs], ["sp-b"])

    def test_failing_command_one_error_row_others_run(self):
        cards = json.dumps([{"number": 7, "title": "t", "state": "OPEN",
                             "status": "Queued", "labels": []}])
        rs, _, _ = self.run_feed("exit 3\n", cards, extra={})
        self.assertEqual([r["key"] for r in rs if r["kind"] == "feed-error"],
                         ["feed-error-stuck"])
        self.assertEqual([r["key"] for r in rs if r["kind"] == "card"],
                         ["card-7"])

    def test_timeout_one_error_row(self):
        rs, _, _ = self.run_feed("sleep 20\n", extra={"PLANNER_STUCK_S": "1"})
        self.assertEqual([r["key"] for r in rs], ["feed-error-stuck"])

    def test_unset_no_row_no_call(self):
        rs, _, called = self.run_feed("touch $MARKER\n" + TWO)
        self.assertEqual(rs, [])
        self.assertFalse(called)

    def test_bad_lines_dropped_with_stderr(self):
        text = ('not json\n{"fact": "no key"}\n{"key": "k"}\n'
                '{"key": "sp-ok", "fact": "fine"}\n')
        rs, err, _ = self.run_feed("cat <<'X'\n" + text + "X\n", extra={})
        self.assertEqual([r["key"] for r in rs], ["sp-ok"])
        self.assertEqual(rs[0]["kind"], "stuck-point")
        self.assertEqual(len([l for l in err.splitlines()
                              if l.startswith("stuck: dropped")]), 3)

    def test_docstring_names_env_and_shape(self):
        with open(FEEDS) as f:
            s = f.read()
        self.assertIn("PLANNER_STUCK_CMD", s)
        self.assertIn('"kind": "stuck-point"', s)


if __name__ == "__main__":
    unittest.main()
