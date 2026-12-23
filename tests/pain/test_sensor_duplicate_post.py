#!/usr/bin/env python3
"""Sensor duplicate_post (#2278). usage: python3 -I tests/pain/test_sensor_duplicate_post.py"""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "duplicate-post")


def P(task, step, issue, body):
    return {"task": task, "step": step, "issue": issue, "body": body}


class DuplicatePost(unittest.TestCase):
    def run_s(self, text=None, env=True):
        e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        if env:
            td = tempfile.TemporaryDirectory()
            self.addCleanup(td.cleanup)
            p = os.path.join(td.name, "posts.json")
            if text is not None:
                with open(p, "w") as f:
                    f.write(text)
            e["PAIN_POSTS_FILE"] = p
        return subprocess.run([SENSOR, "c1"], env=e, capture_output=True, timeout=30).returncode

    def posts(self, *rows):
        return json.dumps({"posts": list(rows)})

    def test_clean(self):
        self.assertEqual(self.run_s(self.posts(P("t1", 1, "9", "a"), P("t1", 2, "9", "b"),
                                               P("t2", 1, "9", "c"), P("t3", 1, "8", "a"))), 0)
        self.assertEqual(self.run_s(self.posts()), 0)

    def test_same_key(self):
        self.assertEqual(self.run_s(self.posts(P("t1", 1, "9", "a"), P("t1", 1, "9", "b"))), 1)

    def test_same_body_same_issue(self):
        self.assertEqual(self.run_s(self.posts(P("t1", 1, "9", "a"), P("t2", 1, "9", "a"))), 1)

    def test_bad_input(self):
        self.assertEqual(self.run_s(env=False), 1)
        self.assertEqual(self.run_s(), 1)  # file missing
        self.assertEqual(self.run_s("not json"), 1)
        self.assertEqual(self.run_s('{"posts": [{"task": "t"}]}'), 1)
        self.assertEqual(self.run_s('{"posts": 5}'), 1)


if __name__ == "__main__":
    unittest.main()
