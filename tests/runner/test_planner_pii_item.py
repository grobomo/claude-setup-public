"""#3963: a scanner hit drops only the planner items whose lines hit.
Run: python3 -I tests/runner/test_planner_pii_item.py"""
import json
import os
import sys
import unittest
from importlib.machinery import SourceFileLoader

HERE = os.path.dirname(os.path.abspath(__file__))
base = SourceFileLoader("tpr", os.path.join(HERE, "test_planner_run.py")).load_module()


def item(key, extra=""):
    return {"step": key, "title": "title " + key, "files": ["tools/" + key],
            "problem": "p" + extra, "found": "f", "approach": "a",
            "accept": "test " + key + " passes", "bleed": True}


class PiiItem(base.T):
    def setUp(self):
        super().setUp()
        scan = self.write("scan", "#!/bin/sh\n"
                          "! grep -q MARKERX \"$1/post.md\"\n")
        os.chmod(scan, 0o755)
        self.env["PLANNER_SCAN_CMD"] = scan

    def draft(self, items):
        self.env["PLANNER_DRAFT_CMD"] = "cat " + self.write(
            "d.json", json.dumps(items))

    def test_one_item_hit_posts_the_others(self):
        self.draft([item("Q1"), item("Q2", " MARKERX"), item("Q3")])
        r = self.tick()
        self.assertEqual(r.returncode, 0, r.stderr)
        row = self.rows()[-1]
        self.assertEqual(row["result"], "posted")
        self.assertEqual(row["keys"], ["Q1", "Q3"])
        self.assertIn("dropped pii Q2", row["why"])
        self.assertNotIn("MARKERX", self.posted())
        self.assertIn("title Q3", self.posted())

    def test_every_item_hit_posts_nothing(self):
        self.draft([item(k, " MARKERX") for k in ("Q1", "Q2", "Q3")])
        self.tick()
        self.assertEqual(self.posted(), "")
        self.assertEqual(self.rows()[-1]["result"], "pii")

    def test_hit_in_no_single_item_posts_nothing(self):
        # the word only appears when two items sit together
        scan = self.write("scan2", "#!/bin/sh\n"
                          "[ $(grep -c '^[0-9]*\\. ' \"$1/post.md\") -lt 3 ]\n")
        os.chmod(scan, 0o755)
        self.env["PLANNER_SCAN_CMD"] = scan
        self.draft([item("Q1"), item("Q2"), item("Q3")])
        self.tick()
        self.assertEqual(self.posted(), "")
        self.assertEqual(self.rows()[-1]["result"], "pii")


del base.T
if __name__ == "__main__":
    unittest.main()
