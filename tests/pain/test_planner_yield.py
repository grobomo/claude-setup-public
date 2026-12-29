#!/usr/bin/env python3
"""Planner yield alarm (card 4121 of #1728).
usage: python3 -I tests/pain/test_planner_yield.py"""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
S = os.path.join(ROOT, "modules", "pain", "sensors", "planner-starved")
P = os.path.join(ROOT, "modules", "pain", "producers", "planner-starved")


def run(path, env):
    e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
    e.update(env)
    return subprocess.run([path], env=e, capture_output=True, text=True, timeout=30)


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name

    def sensor(self, ticks):
        f = os.path.join(self.d, "in.json")
        with open(f, "w") as fh:
            json.dump({"standby": [], "last_post": None, "ticks": ticks}, fh)
        return run(S, {"PAIN_PLANNER_FILE": f})

    def ticks(self, posted, n=12):
        return ["posted"] * posted + ["refused"] * (n - posted)

    def test_5_of_12_raises_with_counts(self):
        r = self.sensor(self.ticks(5))
        self.assertEqual(r.returncode, 1)
        self.assertIn("5 of 12", r.stdout)
        self.assertIn("refused=7", r.stdout)

    def test_6_of_12_ok(self):
        self.assertEqual(self.sensor(self.ticks(6)).returncode, 0)

    def test_fewer_than_12_no_judgement(self):
        self.assertEqual(self.sensor(self.ticks(0, 11)).returncode, 0)

    def test_only_newest_12_count(self):
        self.assertEqual(self.sensor(["refused"] * 20 + ["posted"] * 5 + ["error"] * 7).returncode, 1)
        self.assertEqual(self.sensor(["refused"] * 20 + ["posted"] * 12).returncode, 0)

    def test_producer_emits_newest_12(self):
        sd = os.path.join(self.d, "s")
        pd = os.path.join(self.d, "p")
        os.makedirs(sd), os.makedirs(pd)
        with open(os.path.join(sd, "router-heartbeat.json"), "w") as f:
            f.write('{"workers": {}}')
        with open(os.path.join(pd, "planner-ticks.jsonl"), "w") as f:
            for i in range(15):
                f.write(json.dumps({"t": i, "result": "posted" if i >= 10 else "error"}) + "\n")
            f.write("junk\n")
        r = run(P, {"PAIN_STATE_DIR": sd, "PLANNER_STATE_DIR": pd})
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(json.loads(r.stdout)["ticks"], ["error"] * 7 + ["posted"] * 5)


if __name__ == "__main__":
    unittest.main()
