"""Tests for the '# Newest user items' part of the planner feed
(#3606, #1728). Run: python3 -I tests/runner/test_planner_user_items.py
Comment, feeds and cards commands are stubbed by env."""
import os
import shutil
import tempfile
import unittest
from importlib.machinery import SourceFileLoader

HERE = os.path.dirname(os.path.abspath(__file__))
START = os.path.join(HERE, "..", "..", "modules", "runner",
                     "start-planner-run")


def blk(who, text, reaction=""):
    return f"\n[comment by {who}]\n{text}\n{reaction}"


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.mod = SourceFileLoader("spr", START).load_module()

    def feed(self, comments, max_bytes=None):
        cf = os.path.join(self.d, "comments")
        with open(cf, "w") as f:
            f.write("Card #1728: x\n\n[body, by u]\nb\n" + "".join(comments))
        for k, v in (("PLANNER_COMMENTS_CMD", f"cat {cf}"),
                     ("PLANNER_FEEDS_CMD", "echo /dev/null"),
                     ("PLANNER_FEED_CARDS_CMD", "echo []")):
            os.environ[k] = v
            self.addCleanup(os.environ.pop, k, None)
        if max_bytes:
            old = self.mod.FEED_MAX_BYTES
            self.mod.FEED_MAX_BYTES = max_bytes
            self.addCleanup(setattr, self.mod, "FEED_MAX_BYTES", old)
        p = os.path.join(self.d, "feed.md")
        self.mod.write_feed(p, [], 1728, 0)
        with open(p) as f:
            t = f.read()
        return t.split("# Newest user items")

    def test_unreacted_user_block_after_bot_blocks(self):
        cs = [blk("bot", f"[L4 planner] b{i}") for i in range(12)]
        cs.append(blk("x", "[user1] newest-ask"))
        self.assertEqual(len(cs), 13)
        self.assertIn("newest-ask", self.feed(cs)[1])

    def test_quoting_reply_counts(self):
        cs = [blk("x", "OWN WORDS (not the quote):\n[user1] > q\n"
                  "--- full body ---\n[user1] > q\nmy-reply")]
        self.assertIn("my-reply", self.feed(cs)[1])

    def test_old_by_you_still_shows(self):
        cs = [blk("x", "old-one", "  reaction: +1 by you")]
        cs += [blk("bot", "[L4 planner] n") for _ in range(50)]
        self.assertIn("old-one", self.feed(cs)[1])

    def test_bot_block_with_by_you_shows(self):
        cs = [blk("bot", "[L4 planner] Plan: keep", "  reaction: +1 by you")]
        self.assertIn("Plan: keep", self.feed(cs)[1])

    def test_only_newest_ten_oldest_first(self):
        cs = [blk("x", f"[user1] item{i:02d}") for i in range(12)]
        cs += [blk("bot", "[L4 planner] n") for _ in range(50)]
        u = self.feed(cs)[1]
        self.assertNotIn("item00", u)
        self.assertNotIn("item01", u)
        self.assertLess(u.index("item02"), u.index("item11"))

    def test_cap_drops_newest_comments_before_user_items(self):
        cs = [blk("x", "[user1] keep-me")]
        cs += [blk("bot", "[L4 planner] " + "z" * 2000) for _ in range(30)]
        a, u = self.feed(cs, max_bytes=20000)
        self.assertIn("keep-me", u)
        self.assertLess(a.count("[L4 planner]"), 30)


if __name__ == "__main__":
    unittest.main()
