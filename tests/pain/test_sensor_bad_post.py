#!/usr/bin/env python3
"""Sensor bad_post (#2279). usage: python3 -I tests/pain/test_sensor_bad_post.py
One bad and one good comment per RCA (0011, 0013, 0016, 0017)."""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "bad-post")
ASK = "Which? <!-- ask: a|b -->"


def c(body, author="claude", issue=1):
    return {"issue": issue, "author": author, "body": body}


class BadPost(unittest.TestCase):
    def run_s(self, rows, raw=None):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "c.json")
            with open(p, "w") as f:
                f.write(raw if raw is not None else json.dumps(rows))
            r = subprocess.run([SENSOR, "x"], capture_output=True, text=True,
                               env={"PATH": "/usr/bin:/bin", "PAIN_COMMENTS_FILE": p})
        return r.returncode, r.stdout

    def bad(self, rows, rca):
        rc, out = self.run_s(rows)
        self.assertEqual(rc, 1)
        self.assertIn("rca." + rca, out)

    def good(self, rows):
        self.assertEqual(self.run_s(rows)[0], 0)

    def test_0011_flag_as_text(self):
        self.bad([c("Done. --react +1")], "0011")
        self.good([c("Done, thanks.")])

    def test_0013_cut(self):
        self.bad([c("word " * 30 + "and then the")], "0013")
        self.bad([c("x" * 8999 + ".")], "0013")
        self.good([c("word " * 30 + "end.")])
        self.good([c("ok")])

    def test_0016_placeholder(self):
        self.bad([c("reply")], "0016")
        self.bad([c("[claude] reply")], "0016")
        self.good([c("Fixed in the last commit.")])

    def test_0017_note_hides_ask(self):
        self.bad([c(ASK), c("Posted the plan.")], "0017")
        self.good([c(ASK), c("Other: " + ASK)])
        self.good([c(ASK), c("A", "user"), c("Thanks.")])
        self.good([c(ASK), c("Posted.", issue=2)])

    def test_bad_input(self):
        self.assertEqual(self.run_s(None, raw="nope")[0], 1)
        self.assertEqual(self.run_s([{"x": 1}])[0], 1)


if __name__ == "__main__":
    unittest.main()
