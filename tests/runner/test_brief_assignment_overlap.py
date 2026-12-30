"""Brief names overlapping open cards (#4326).
Run: python3 -I tests/runner/test_brief_assignment_overlap.py"""
import importlib.util
import os
import sqlite3
import tempfile
import unittest

H = os.path.dirname(os.path.abspath(__file__))
P = os.path.join(H, "..", "..", "modules", "runner", "brief.py")
spec = importlib.util.spec_from_file_location(
    "brief", os.environ.get("BRIEF_PATH", P))
brief = importlib.util.module_from_spec(spec)
spec.loader.exec_module(brief)

MINE = ["modules/runner/brief.py", "wiki/a.md"]


def fake_db(path, cards):
    c = sqlite3.connect(path)
    c.execute("CREATE TABLE routes(card INTEGER, worker TEXT,"
              " started INTEGER, pid INTEGER, st INTEGER,"
              " state TEXT, pr TEXT)")
    c.execute("CREATE TABLE waits(pr TEXT, since INTEGER)")
    for card, w in cards:
        c.execute("INSERT INTO routes VALUES(?,?,0,0,0,"
                  "'running','')", (card, w))
    c.commit()
    c.close()


class T(unittest.TestCase):
    def brief_for(self, card_files):
        with tempfile.TemporaryDirectory() as t:
            db = os.path.join(t, "routes.db")
            fake_db(db, [(10, "w1"), (20, "w2")])
            rows, why = brief.read_assignments(db)
        self.assertIsNone(why)
        d = {"now": 0, "assignments": rows, "card_files": card_files,
             "task": {"id": "t", "card": 10, "files": MINE}}
        return brief.build_brief(d)

    def overlaps(self, text):
        return [x for x in text.splitlines()
                if x.startswith("overlap: #")]

    def test_one_overlap(self):
        out = self.brief_for({10: MINE, 20: ["wiki/a.md", "x"]})
        o = self.overlaps(out)
        self.assertEqual(len(o), 1, out)
        self.assertIn("#20 (w2, working)", o[0])
        self.assertIn("wiki/a.md", o[0])
        self.assertNotIn(", x", o[0])

    def test_no_overlap(self):
        out = self.brief_for({10: MINE, 20: ["other.py"]})
        self.assertEqual(self.overlaps(out), [], out)
        self.assertIn("overlap: none", out)

    def test_own_card_not_listed(self):
        out = self.brief_for({10: MINE})
        self.assertEqual(self.overlaps(out), [])

    def test_read_fails_run_goes_on(self):
        rows, why = brief.read_assignments("/nonexistent/r.db")
        self.assertIsNone(rows)
        self.assertTrue(why)
        out = brief.build_brief({"now": 0, "assignments_error": why})
        self.assertIn("assignments: not read (", out)
        self.assertIn("== JOURNAL", out)

    def test_overlap_inside_data_block(self):
        out = self.brief_for({20: MINE})
        i = out.index("overlap: #20")
        self.assertGreater(i, out.index(brief.DATA_OPEN))


if __name__ == "__main__":
    unittest.main()
