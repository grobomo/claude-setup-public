"""Tests for modules/runner/start-planner-run (#2266).
Run: python3 -I tests/runner/test_planner_run.py
A fake board, planner and secretary are shell commands set by env."""
import json
from importlib.machinery import SourceFileLoader
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
START = os.path.join(REPO, "modules", "runner", "start-planner-run")

ITEMS = [
    {"step": "B20", "title": "long-term fix", "files": ["tools/a"],
     "accept": "test a passes", "bleed": False},
    {"step": "B21", "title": "stop the leak", "files": ["tools/b"],
     "accept": "test b passes", "bleed": True},
    {"step": "B22", "title": "has an open card", "files": ["tools/c"],
     "accept": "c", "bleed": True},
    {"step": "B23", "title": "already on main", "files": ["tools/d"],
     "accept": "d", "bleed": True},
    {"step": "B24", "title": "no acceptance", "files": ["tools/e"]},
    {"step": "B25", "title": "fifth", "files": ["tools/f"], "accept": "f"},
    {"step": "B26", "title": "sixth", "files": ["tools/g"], "accept": "g"},
]
STARVED = [
    {"number": 1728, "state": "OPEN", "status": "Now", "labels": ["P0"],
     "title": "P0 pipeline"},
    {"number": 2300, "state": "OPEN", "status": "Queued",
     "labels": ["p0-of-1728", "blocked"], "title": "B22: has an open card"},
    {"number": 2301, "state": "OPEN", "status": "Queued",
     "labels": ["p0-of-1728", "manager"], "title": "x"},
]


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.posts = os.path.join(self.d, "posts")
        self.cards = self.write("cards.json", json.dumps(STARVED))
        self.items = self.write("items.json", json.dumps(ITEMS))
        self.log = self.write("log", "Plan B23: already on main (#1)\n")
        post = self.write("post", "#!/bin/sh\n"
                          f"cat \"$5\" >> {self.posts}\necho \"$@\" >> {self.posts}\n")
        os.chmod(post, 0o755)
        self.env = dict(os.environ, PLANNER_CARDS_CMD=f"cat {self.cards}",
                        PLANNER_DRAFT_CMD=f"cat {self.items}",
                        PLANNER_MAIN_LOG_CMD=f"cat {self.log}",
                        PLANNER_POST_CMD=post)

    def write(self, name, text):
        p = os.path.join(self.d, name)
        with open(p, "w") as f:
            f.write(text)
        return p

    def tick(self, *extra):
        return subprocess.run([sys.executable, "-I", START, "--state-dir",
                               os.path.join(self.d, "st"), *extra],
                              env=self.env, capture_output=True, text=True)

    def posted(self):
        return open(self.posts).read() if os.path.exists(self.posts) else ""

    def test_starved_posts_once_then_quiet_for_30_min(self):
        r = self.tick()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("posted 3 item(s) on #1728", r.stdout)
        p = self.posted()
        self.assertIn("--as L4 planner #1728 -F", p)
        self.assertTrue(p.startswith("Plan: no p0-of-1728 card is startable"))
        r2 = self.tick()
        self.assertIn("skip: posted", r2.stdout)
        self.assertEqual(self.posted(), p)

    def test_items_filtered_ordered_capped(self):
        out = self.tick("--dry-run").stdout
        self.assertTrue(out.startswith("[L4 planner] Plan:"))
        self.assertLess(out.index("B21"), out.index("B20"))  # bleed first
        for gone in ("B22", "B23", "B24", "B26"):  # open card, main, no accept, cap
            self.assertNotIn(gone, out)
        self.assertIn("Files: tools/b", out)
        self.assertIn("Acceptance: test b passes", out)
        self.assertEqual(self.posted(), "")  # dry run posts nothing
        self.assertIn("posted", self.tick().stdout)  # and writes no stamp

    def test_named_matches_whole_step_id(self):
        from importlib.machinery import SourceFileLoader
        mod = SourceFileLoader("spr", START).load_module()
        self.assertFalse(mod.named("B2", ["#9 B21: fix it"]))
        self.assertTrue(mod.named("B2", ["#9 B2: fix it"]))
        self.assertTrue(mod.named("b2", ["Plan B2, part"]))

    def test_startable_card_means_no_post(self):
        cards = STARVED + [{"number": 2302, "state": "OPEN", "status": "Queued",
                            "labels": ["p0-of-1728"], "title": "y"}]
        self.write("cards.json", json.dumps(cards))
        r = self.tick()
        self.assertIn("not starved: startable #2302", r.stdout)
        self.assertEqual(self.posted(), "")

    def test_parent_with_open_sub_card_is_not_startable(self):
        # #2709: same rule as the router (why D): a parent is skipped
        cards = STARVED + [
            {"number": 2302, "state": "OPEN", "status": "Queued",
             "labels": ["p0-of-1728"], "title": "parent"},
            {"number": 2303, "state": "OPEN", "status": "Now",
             "labels": ["manager"], "title": "X (part of #2302)"}]
        self.write("cards.json", json.dumps(cards))
        r = self.tick("--dry-run")
        self.assertNotIn("not starved", r.stdout)
        self.assertIn("no p0-of-1728 card is startable", r.stdout)

    def test_failed_board_shows_stderr_tail(self):
        # #2709: a 30-line traceback keeps its last line, not 200 chars
        tb = self.write("tb", "#!/bin/sh\nfor i in $(seq 29); do "
                        "echo \"  frame $i padding padding\" >&2; done\n"
                        "echo 'ValueError: the real cause' >&2\nexit 1\n")
        os.chmod(tb, 0o755)
        self.env["PLANNER_CARDS_CMD"] = tb
        r = self.tick()
        self.assertEqual(r.returncode, 1)
        self.assertIn("ValueError: the real cause", r.stderr)
        self.assertNotIn("frame 15 ", r.stderr)

    def test_only_now_cards_count_as_starved(self):
        cards = STARVED + [{"number": 2302, "state": "OPEN",
                            "status": "Now", "labels": ["p0-of-1728"],
                            "title": "y"}]
        self.write("cards.json", json.dumps(cards))
        r = self.tick()
        self.assertIn("posted 3 item(s)", r.stdout)

    def test_draft_output_with_prose_is_parsed(self):
        mod = SourceFileLoader("spr2", START).load_module()
        self.assertEqual(mod.parse_items('ok [x] done\n[{"step": "A"}]\n'),
                         [{"step": "A"}])
        with self.assertRaises(ValueError):
            mod.parse_items("no list")

    def test_default_draft_is_read_only(self):
        mod = SourceFileLoader("spr3", START).load_module()
        c = mod.default_draft(1728)
        self.assertIn("--tools Read,Grep,Glob", c)
        for bad in ("Bash", "Write", "Edit", "Web"):
            self.assertNotIn(bad, c)

    def test_failed_board_is_an_error_not_a_post(self):
        self.env["PLANNER_CARDS_CMD"] = "false"
        r = self.tick()
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.posted(), "")


if __name__ == "__main__":
    unittest.main()
