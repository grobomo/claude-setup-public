#!/usr/bin/env python3
"""Sensor verdict_invalid (#2283). usage: python3 -I tests/pain/test_sensor_verdict_invalid.py"""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "verdict-invalid")


def V(changed, looked, text="ok: looks right"):
    return {"pr": 7, "changed": changed, "looked": looked, "text": text}


class VerdictInvalid(unittest.TestCase):
    def run_s(self, text=None, env=True):
        e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        if env:
            td = tempfile.TemporaryDirectory()
            self.addCleanup(td.cleanup)
            p = os.path.join(td.name, "v.json")
            if text is not None:
                with open(p, "w") as f:
                    f.write(text)
            e["PAIN_VERDICTS_FILE"] = p
        return subprocess.run([SENSOR, "c1"], env=e, capture_output=True, timeout=30).returncode

    def j(self, *rows):
        return json.dumps({"verdicts": list(rows)})

    def test_healthy(self):
        self.assertEqual(self.run_s(self.j(V(["a.py", "b.py"], ["b.py", "c.py"]))), 0)
        self.assertEqual(self.run_s(self.j()), 0)

    def test_body_only_change_missed(self):
        # the push changed only the PR body file; review read other files
        self.assertEqual(self.run_s(self.j(V(["body.md"], ["a.py", "b.py"]))), 1)
        self.assertEqual(self.run_s(self.j(V(["a.py"], []))), 1)

    def test_empty_verdict(self):
        self.assertEqual(self.run_s(self.j(V(["a.py"], ["a.py"], ""))), 1)
        self.assertEqual(self.run_s(self.j(V(["a.py"], ["a.py"], "  \n"))), 1)

    def test_bad_input(self):
        self.assertEqual(self.run_s(env=False), 1)
        self.assertEqual(self.run_s(), 1)  # file missing
        self.assertEqual(self.run_s("not json"), 1)
        self.assertEqual(self.run_s('{"verdicts": [{"pr": 1}]}'), 1)
        self.assertEqual(self.run_s('{"verdicts": 5}'), 1)
        self.assertEqual(self.run_s(self.j({"pr": 1, "changed": "a", "looked": "a", "text": "x"})), 1)


if __name__ == "__main__":
    unittest.main()
