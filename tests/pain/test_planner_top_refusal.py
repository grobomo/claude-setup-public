#!/usr/bin/env python3
"""#4481: planner-starved producer reports the top refusal reason.
usage: python3 -I tests/pain/test_planner_top_refusal.py"""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
P = os.path.join(ROOT, "modules", "pain", "producers", "planner-starved")


class T(unittest.TestCase):
    def test_top_reason(self):
        with tempfile.TemporaryDirectory() as d:
            for n in ("router-heartbeat.json",):
                with open(os.path.join(d, n), "w") as f:
                    json.dump({"workers": {}}, f)
            rows = [("refused", "no evidence entry: x")] * 2 \
                + [("refused", "unclear plan")] \
                + [("posted", "")] * 3
            with open(os.path.join(d, "planner-ticks.jsonl"), "w") as f:
                for i, (r, w) in enumerate(rows):
                    f.write(json.dumps({"t": i, "result": r, "why": w}) + "\n")
            env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"),
                   "PAIN_STATE_DIR": d, "PLANNER_STATE_DIR": d}
            r = subprocess.run([P], env=env, capture_output=True, text=True,
                               timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(json.loads(r.stdout)["top_refusal"],
                         {"reason": "no evidence entry", "count": 2})


if __name__ == "__main__":
    unittest.main()
