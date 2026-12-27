"""Test (#3414): one planner tick reads the board once; the real
collect-planner-feeds gets the tick's cards in a file.
Run: python3 -I tests/runner/test_planner_feed_cards_once.py"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
START = os.path.join(REPO, "modules", "runner", "start-planner-run")
FEEDS = os.path.join(REPO, "modules", "runner", "collect-planner-feeds")
CARDS = [
    {"number": 1728, "state": "OPEN", "status": "Now", "labels": ["P0"],
     "title": "P0 pipeline"},
    {"number": 4242, "state": "OPEN", "status": "Queued", "labels": [],
     "title": "the queued card"},
]


class T(unittest.TestCase):
    def test_feed_has_card_row_and_board_read_once(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        bin_ = os.path.join(d, "bin")
        os.mkdir(bin_)

        def w(name, text, mode=0o755):
            p = os.path.join(d, name)
            with open(p, "w") as f:
                f.write(text)
            os.chmod(p, mode)
            return p
        cj = w("cards.json", json.dumps(CARDS), 0o644)
        calls = os.path.join(d, "calls")
        board = w("board", "#!/bin/sh\necho x >> %s\ncat %s\n" % (calls, cj))
        w("bin/gh", "#!/bin/sh\nexit 1\n")   # a real board read would fail
        empty = w("empty", "#!/bin/sh\nexit 0\n")
        items = w("items.json", "[]", 0o644)
        env = dict(os.environ, PATH=bin_ + ":" + os.environ["PATH"],
                   PLANNER_CARDS_CMD=board,
                   PLANNER_FEEDS_CMD=FEEDS,
                   PLANNER_DRAFT_CMD="cat " + items,
                   PLANNER_MAIN_LOG_CMD=empty,
                   PLANNER_COMMENTS_CMD=empty,
                   PLANNER_POST_CMD=empty,
                   PLANNER_ROUTER_STATE=os.path.join(d, "none"),
                   STATE_DIR=os.path.join(d, "gs"))
        for k in ("PLAN", "UNITS", "UNITLOG", "PAIN", "CASES", "CI",
                  "TITLES", "DELEGATE"):
            env["PLANNER_FEED_%s_CMD" % k] = empty
        env.pop("PLANNER_FEED_CARDS_CMD", None)
        st = os.path.join(d, "st")
        r = subprocess.run([sys.executable, "-I", START, "--state-dir", st],
                           env=env, capture_output=True, text=True)
        feed = open(os.path.join(st, "planner-feed.md")).read()
        self.assertIn("feeds: ok", r.stdout, r.stdout + r.stderr)
        self.assertEqual(len(open(calls).read().split()), 1)
        self.assertIn('"key": "card-4242"', feed)
        self.assertNotIn("feed-error-cards", feed)


if __name__ == "__main__":
    unittest.main()
