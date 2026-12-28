"""Tests for the planner feed trim (#3693, #1728): the Newest
comments part keeps only the newest planner Plan, and each user
block shows once in the whole feed.
Run: python3 -I tests/runner/test_planner_feed_trim.py"""
import os
import shutil
import tempfile
import unittest
from importlib.machinery import SourceFileLoader

HERE = os.path.dirname(os.path.abspath(__file__))
START = os.path.join(HERE, "..", "..", "modules", "runner",
                     "start-planner-run")
HEAD = "# Newest comments of #1728"


def blk(who, text):
    return f"\n[comment by {who}]\n{text}\n"


def mixed():
    """30 blocks: 12 Plans, 4 user, 4 claude, 10 router."""
    kinds = list("pucr" * 4) + list("pr" * 6) + list("pp")
    tags = {"p": "[L4 planner] Plan:", "u": "[user1]",
            "c": "[L4 claude]", "r": "[L4 router]"}
    cs, n = [], {"p": 0, "u": 0, "c": 0, "r": 0}
    for k in kinds:
        cs.append(blk("bot", f"{tags[k]} {k}{n[k]:02d}"))
        n[k] += 1
    return cs, n


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.mod = SourceFileLoader("spr", START).load_module()

    def feed(self, comments):
        cf = os.path.join(self.d, "comments")
        with open(cf, "w") as f:
            f.write("Card #1728: x\n\n[body, by u]\nb\n"
                    + "".join(comments))
        for k, v in (("PLANNER_COMMENTS_CMD", f"cat {cf}"),
                     ("PLANNER_FEEDS_CMD", "echo /dev/null"),
                     ("PLANNER_FEED_CARDS_CMD", "echo []")):
            os.environ[k] = v
            self.addCleanup(os.environ.pop, k, None)
        p = os.path.join(self.d, "feed.md")
        self.mod.write_feed(p, [], 1728, 0)
        with open(p) as f:
            t = f.read()
        return t, t.split(HEAD)[1].split("# Newest user items")[0]

    def test_mixed_keeps_newest_plan_only(self):
        cs, n = mixed()
        self.assertEqual(len(cs), 30)
        self.assertEqual(n, {"p": 12, "u": 4, "c": 4, "r": 10})
        whole, part = self.feed(cs)
        self.assertEqual(part.count("[L4 planner] Plan:"), 1)
        self.assertIn("p11", part)
        others = [c.strip() for c in cs
                  if "Plan:" not in c and "[user1]" not in c]
        pos = [part.index(o) for o in others]
        self.assertEqual(pos, sorted(pos))
        for i in range(4):
            self.assertEqual(whole.count(f"u{i:02d}"), 1)

    def test_no_plan_block_unchanged(self):
        cs = [blk("bot", f"[L4 router] r{i}") for i in range(8)]
        _, part = self.feed(cs)
        want = "\n".join(self.mod.comment_blocks("x\n" + "".join(cs)))
        self.assertEqual(part, "\n" + want + "\n\n")

    def test_cut_newest_plan_stays(self):
        big = "[L4 planner] Plan: NEW " + "z" * 3000
        cs = [blk("bot", "[L4 planner] Plan: OLD"),
              blk("bot", "[L4 router] r"), blk("bot", big)]
        _, part = self.feed(cs)
        self.assertNotIn("OLD", part)
        self.assertIn("Plan: NEW", part)
        self.assertIn("[cut ", part)


if __name__ == "__main__":
    unittest.main()
