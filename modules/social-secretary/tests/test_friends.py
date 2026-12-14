"""Tests for friends.py (#191). Run: python3 -I modules/social-secretary/tests/test_friends.py"""
import datetime as dt
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import friends as F  # noqa: E402

D = dt.date


def mk(d, slug, header, notes=()):
    body = "\n".join(header) + "\n"
    for date, t in notes:
        body += f"\n## {date}\n{t}\n"
    (Path(d) / f"{slug}.md").write_text(body)


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.d = self.t.name

    def tearDown(self):
        self.t.cleanup()

    def test_parse(self):
        mk(self.d, "ann", ["name: Ann Example", "every_days: 14",
                           "birthday: 03-15", "date: 06-01 Wedding"],
           [("2026-12-01", "garden")])
        f = F.load_friends(self.d)["ann"]
        self.assertEqual(f["every_days"], 14)
        self.assertEqual(f["dates"], [("03-15", "birthday"), ("06-01", "Wedding")])
        self.assertEqual(f["notes"], [("2026-12-01", "garden")])

    def test_due_boundary(self):  # every 14 days, last note 15 days ago
        mk(self.d, "a", ["name: A", "every_days: 14"], [("2026-12-01", "x")])
        f = F.load_friends(self.d)["a"]
        self.assertIsNone(F.days_overdue(f, D(2026, 12, 14)))   # 13 days
        self.assertEqual(F.days_overdue(f, D(2026, 12, 15)), 0)  # 14: due today
        self.assertEqual(F.days_overdue(f, D(2026, 12, 16)), 1)  # 15: 1 over

    def test_never_talked_is_due_and_no_cadence_never(self):
        mk(self.d, "a", ["name: A", "every_days: 7"])
        mk(self.d, "b", ["name: B"], [("2020-01-01", "x")])
        fr = F.load_friends(self.d)
        self.assertEqual(F.days_overdue(fr["a"], D(2026, 12, 14)), 0)
        self.assertIsNone(F.days_overdue(fr["b"], D(2026, 12, 14)))

    def test_birthday_window(self):
        mk(self.d, "a", ["name: A", "birthday: 12-21"])
        f = F.load_friends(self.d)["a"]
        self.assertEqual(F.upcoming_dates(f, D(2026, 12, 14)), [(7, "birthday")])
        self.assertEqual(F.upcoming_dates(f, D(2026, 12, 21)), [(0, "birthday")])
        self.assertEqual(F.upcoming_dates(f, D(2026, 12, 22)), [])  # gone after
        self.assertEqual(F.upcoming_dates(f, D(2026, 12, 6)), [])   # 15 away

    def test_year_wrap_and_leap_day(self):
        self.assertEqual(F.next_occurrence("01-02", D(2026, 12, 30)), D(2027, 1, 2))
        self.assertEqual(F.next_occurrence("02-29", D(2027, 2, 1)), D(2027, 2, 28))
        self.assertEqual(F.next_occurrence("02-29", D(2028, 2, 1)), D(2028, 2, 29))

    def test_today_list_order(self):
        mk(self.d, "a", ["name: A", "every_days: 10"], [("2026-11-30", "x")])
        mk(self.d, "b", ["name: B", "every_days: 10", "birthday: 12-16"],
           [("2026-11-20", "x")])
        tl = F.today_list(F.load_friends(self.d), D(2026, 12, 14))
        self.assertEqual(tl["due"], [("b", 14), ("a", 4)])
        self.assertEqual(tl["dates"], [("b", 2, "birthday")])

    def test_search_one_of_sixty(self):
        for i in range(60):
            mk(self.d, f"f{i:02d}", [f"name: Friend{i:02d}"])
        mk(self.d, "ann-lee", ["name: Ann Lee"])
        fr = F.load_friends(self.d)
        self.assertEqual(F.search(fr, "ANN"), ["ann-lee"])
        self.assertEqual(len(fr), 61)

    def test_add_note_appends_and_cannot_forge(self):
        mk(self.d, "ann", ["name: Ann", "every_days: 5"])
        F.add_note(self.d, "ann", "2026-12-10", "hi\n## 2020-01-01\nevery_days: 1")
        f = F.load_friends(self.d)["ann"]
        self.assertEqual(len(f["notes"]), 1)
        self.assertEqual(f["every_days"], 5)
        self.assertEqual(F.last_contact(f), D(2026, 12, 10))

    def test_add_note_rejects_bad_input(self):
        mk(self.d, "ann", ["name: Ann"])
        for slug in ("../x", "Ann", "a/b", ""):
            with self.assertRaises(ValueError):
                F.add_note(self.d, slug, "2026-12-10", "x")
        with self.assertRaises(ValueError):
            F.add_note(self.d, "ann", "2026-13-40", "x")
        with self.assertRaises(ValueError):
            F.add_note(self.d, "ann", "2026-12-10", "   ")
        with self.assertRaises(FileNotFoundError):
            F.add_note(self.d, "nobody", "2026-12-10", "x")

    def test_commit_note(self):
        g = ["git", "-C", self.d]
        subprocess.run(g + ["init", "-q"], check=True)
        subprocess.run(g + ["config", "user.email", "t@example.com"], check=True)
        subprocess.run(g + ["config", "user.name", "t"], check=True)
        mk(self.d, "ann", ["name: Ann"])
        (Path(self.d) / "other.txt").write_text("unrelated")
        subprocess.run(g + ["add", "ann.md"], check=True)
        subprocess.run(g + ["commit", "-q", "-m", "init"], check=True)
        p = F.add_note(self.d, "ann", "2026-12-10", "hello")
        F.commit_note(self.d, p, "note: ann")
        out = subprocess.run(g + ["log", "--format=%s", "-1"], capture_output=True, text=True).stdout
        self.assertEqual(out.strip(), "note: ann")
        self.assertEqual(subprocess.run(g + ["status", "--porcelain", "ann.md"],
                                        capture_output=True, text=True).stdout, "")

    def test_summary_gets_only_that_file(self):
        mk(self.d, "ann", ["name: Ann"], [("2026-12-01", "ANN-SECRET")])
        mk(self.d, "bob", ["name: Bob"], [("2026-12-01", "BOB-SECRET")])
        s = F.summary_input(self.d, "ann")
        self.assertIn("ANN-SECRET", s)
        self.assertNotIn("BOB-SECRET", s)


if __name__ == "__main__":
    unittest.main(verbosity=2)
