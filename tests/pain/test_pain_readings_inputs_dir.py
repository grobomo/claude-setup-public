#!/usr/bin/env python3
"""write-pain-readings finds data-wiped and past-due inputs under
PAIN_INPUTS_DIR when their env vars are unset (#3110).
usage: python3 -I tests/pain/test_pain_readings_inputs_dir.py
"""
import json, os, subprocess, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "..", "tools", "write-pain-readings")


class InputsDir(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = self.tmp.name
        self.inp = os.path.join(d, "inputs")
        os.mkdir(self.inp)
        self.data = os.path.join(d, "data")
        os.mkdir(self.data)
        open(os.path.join(self.data, "a"), "w").close()
        self.store = os.path.join(d, "rewards")
        ps = os.path.join(d, "ps")
        with open(ps, "w") as f:
            f.write("10 60 claude\n")
        self.env = {"PATH": os.environ["PATH"], "PAIN_PS_FILE": ps,
                    "PAIN_REWARDS_DIR": self.store,
                    "PAIN_DATA_DIR": self.data,
                    "PAIN_INPUTS_DIR": self.inp}
        self.put("data-wiped-baseline", {"files": 1})
        self.put("past-due", {"deadlines": [
            {"id": 1, "state": "pending", "due_at": time.time() + 600}]})
        self.put("worker-pr-stale", [])
        # clean inputs for the verdict-only sensors (#3114)
        self.put("bad-post", [])
        self.put(".heartbeat", {})
        self.put("state-mismatch-board", {"task_line": "", "cards": []})
        self.put("state-mismatch-hub-tasks", {"tasks": []})

    def tearDown(self):
        self.tmp.cleanup()

    def put(self, name, obj):
        with open(os.path.join(self.inp, name), "w") as f:
            json.dump(obj, f)

    def run_tool(self, env=None):
        return subprocess.run([sys.executable, "-I", TOOL],
                              env=env or self.env, capture_output=True,
                              text=True)

    def has(self, n):
        return os.path.exists(os.path.join(self.store, n + ".json"))

    def test_unset_env_fresh_files(self):
        r = self.run_tool()
        self.assertTrue(self.has("data-wiped"), r.stderr)
        self.assertTrue(self.has("past-due"), r.stderr)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_stale_file_skips_only_that_reading(self):
        p = os.path.join(self.inp, "past-due")
        old = time.time() - 7200
        os.utime(p, (old, old))
        r = self.run_tool()
        self.assertFalse(self.has("past-due"))
        self.assertTrue(self.has("data-wiped"))
        self.assertTrue(self.has("worker-pr-stale"))
        lines = [l for l in r.stderr.splitlines() if "past-due" in l]
        self.assertEqual(len(lines), 1, r.stderr)
        self.assertIn("stale", lines[0])

    def test_missing_file_one_line(self):
        os.remove(os.path.join(self.inp, "data-wiped-baseline"))
        r = self.run_tool()
        self.assertFalse(self.has("data-wiped"))
        self.assertTrue(self.has("past-due"))
        self.assertEqual(len(r.stderr.strip().splitlines()), 1, r.stderr)

    def test_env_var_wins(self):
        other = os.path.join(self.tmp.name, "dl.json")
        with open(other, "w") as f:
            json.dump({"deadlines": [{"id": 2, "state": "pending",
                                      "due_at": time.time() + 6000}]}, f)
        os.remove(os.path.join(self.inp, "past-due"))
        env = dict(self.env, PAIN_DEADLINES_FILE=other)
        self.run_tool(env)
        with open(os.path.join(self.store, "past-due.json")) as f:
            self.assertGreater(json.load(f)["margin"], 90)

    # #3841: all inputs absent = unknown, no reading, exit 0
    def test_pr_stale_absent_is_unknown(self):
        os.remove(os.path.join(self.inp, "worker-pr-stale"))
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(any(l.startswith("unknown worker-pr-stale: no input yet")
                            for l in r.stdout.splitlines()), r.stdout)
        self.assertFalse(self.has("worker-pr-stale"))

    def test_state_mismatch_both_absent_is_unknown(self):
        for n in ("state-mismatch-board", "state-mismatch-hub-tasks"):
            os.remove(os.path.join(self.inp, n))
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(any(l.startswith("unknown state-mismatch: no input yet")
                            for l in r.stdout.splitlines()), r.stdout)
        self.assertFalse(self.has("state-mismatch"))

    def test_state_mismatch_one_absent_fails(self):
        os.remove(os.path.join(self.inp, "state-mismatch-board"))
        self.assertEqual(self.run_tool().returncode, 1)

    def test_pr_stale_stale_fails(self):
        old = time.time() - 7200
        os.utime(os.path.join(self.inp, "worker-pr-stale"), (old, old))
        self.assertEqual(self.run_tool().returncode, 1)

    def test_pr_stale_future_fails(self):
        t = time.time() + 7200
        os.utime(os.path.join(self.inp, "worker-pr-stale"), (t, t))
        r = self.run_tool()
        self.assertEqual(r.returncode, 1)
        self.assertIn("future", r.stderr)


if __name__ == "__main__":
    unittest.main()
