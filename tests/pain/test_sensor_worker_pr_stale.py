#!/usr/bin/env python3
"""Sensor worker_pr_stale (#2286). usage: python3 -I tests/pain/test_sensor_worker_pr_stale.py"""
import json, os, subprocess, tempfile, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "worker-pr-stale")


def PR(hours, draft=False, n=5):
    t = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - hours * 3600))
    return {"number": n, "createdAt": t, "isDraft": draft, "labels": []}


class WorkerPrStale(unittest.TestCase):
    def run_s(self, text=None, env=True, limit=None):
        e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        if limit is not None:
            e["PAIN_PR_LIMIT_H"] = limit
        if env:
            td = tempfile.TemporaryDirectory()
            self.addCleanup(td.cleanup)
            p = os.path.join(td.name, "p.json")
            if text is not None:
                with open(p, "w") as f:
                    f.write(text)
            e["PAIN_PRS_FILE"] = p
        r = subprocess.run([SENSOR, "c1"], env=e, capture_output=True, timeout=30)
        return r.returncode, r.stdout.decode()

    def test_fresh(self):
        self.assertEqual(self.run_s(json.dumps([PR(1)]))[0], 0)

    def test_five_hours(self):
        rc, out = self.run_s(json.dumps([PR(5, n=42)]))
        self.assertEqual(rc, 1)
        self.assertIn("42", out)

    def test_draft_ignored(self):
        self.assertEqual(self.run_s(json.dumps([PR(50, draft=True)]))[0], 0)

    def test_empty(self):
        self.assertEqual(self.run_s("[]")[0], 0)

    def test_limit_from_env(self):
        self.assertEqual(self.run_s(json.dumps([PR(5)]), limit="6")[0], 0)
        self.assertEqual(self.run_s(json.dumps([PR(5)]), limit="2")[0], 1)

    def test_bad_input(self):
        self.assertEqual(self.run_s(env=False)[0], 1)
        self.assertEqual(self.run_s()[0], 1)  # file missing
        self.assertEqual(self.run_s("not json")[0], 1)
        self.assertEqual(self.run_s('{"a": 1}')[0], 1)
        self.assertEqual(self.run_s('[{"number": 1}]')[0], 1)
        self.assertEqual(self.run_s('[{"number":1,"createdAt":"x","isDraft":false}]')[0], 1)
        self.assertEqual(self.run_s("[]", limit="abc")[0], 1)


if __name__ == "__main__":
    unittest.main()
