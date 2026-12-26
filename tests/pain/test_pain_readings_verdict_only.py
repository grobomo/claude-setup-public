#!/usr/bin/env python3
"""write-pain-readings stores verdict-only readings (margin null) for
bad-post, producer-heartbeat and state-mismatch; clean_runs counts clean
verdicts and breaks on pain or stale input (#3114, part of #1728).
usage: python3 -I tests/pain/test_pain_readings_verdict_only.py
"""
import json, os, subprocess, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "..", "tools", "write-pain-readings")
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "pain"))
import rewards  # noqa: E402

NAMES = ("bad-post", "producer-heartbeat", "state-mismatch")
BAD = [{"issue": 1, "author": "claude", "body": "use --react ok"}]


class VerdictOnly(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = self.tmp.name
        self.inp = os.path.join(d, "inputs")
        os.mkdir(self.inp)
        self.store = os.path.join(d, "rewards")
        self.env = {"PATH": os.environ["PATH"],
                    "PAIN_REWARDS_DIR": self.store,
                    "PAIN_INPUTS_DIR": self.inp,
                    "PAIN_RAISE": "1", "PAIN_CMD": "/bin/false"}
        self.put("bad-post", [])
        self.put(".heartbeat", {})
        self.put("state-mismatch-board", {"task_line": "", "cards": []})
        self.put("state-mismatch-hub-tasks", {"tasks": []})

    def tearDown(self):
        self.tmp.cleanup()

    def put(self, name, obj):
        with open(os.path.join(self.inp, name), "w") as f:
            json.dump(obj, f)

    def age(self, name, secs):
        t = time.time() - secs
        os.utime(os.path.join(self.inp, name), (t, t))

    def run_tool(self):
        return subprocess.run([sys.executable, "-I", TOOL], env=self.env,
                              capture_output=True, text=True)

    def rec(self, n):
        return rewards.read_reading(n, self.store)

    def test_clean_verdicts_margin_null(self):
        r = self.run_tool()
        for n in NAMES:
            d = self.rec(n)
            self.assertEqual((d["verdict"], d["margin"], d["limit"]),
                             ("clean", None, None), n)
            self.assertEqual(d["clean_runs"], 1, n)
            self.assertIn("%s verdict clean" % n, r.stdout)

    def test_streak_grows_then_breaks_on_pain(self):
        self.run_tool()
        self.run_tool()
        self.assertEqual(self.rec("bad-post")["clean_runs"], 2)
        self.put("bad-post", BAD)
        self.run_tool()
        d = self.rec("bad-post")
        self.assertEqual((d["verdict"], d["clean_runs"]), ("pain", 0))
        self.assertEqual(d["last_pain_at"], d["checked_at"])
        self.assertEqual(self.rec("state-mismatch")["clean_runs"], 3)

    def test_pain_keeps_hit_lines_in_detail(self):
        # one planted bad post on issue 4242; the detail names it (#3341)
        self.put("bad-post", [{"issue": 4242, "author": "claude", "body": "use --react ok"}])
        self.run_tool()
        d = self.rec("bad-post")
        self.assertIn("#4242", d["detail"])
        self.assertLessEqual(len(d["detail"].splitlines()), 5)
        self.assertIsNone(self.rec("state-mismatch")["detail"])

    def test_detail_capped_at_5_lines_and_cleared_when_clean(self):
        self.put("bad-post", [{"issue": i, "author": "claude", "body": "--react x"}
                              for i in range(100, 108)])
        self.run_tool()
        lines = self.rec("bad-post")["detail"].splitlines()
        self.assertEqual(len(lines), 5)
        self.assertIn("#100", lines[0])
        self.put("bad-post", [])
        self.run_tool()
        self.assertIsNone(self.rec("bad-post")["detail"])

    def test_heartbeat_old_is_pain(self):
        self.age(".heartbeat", 3600)
        self.run_tool()
        self.assertEqual(self.rec("producer-heartbeat")["verdict"], "pain")

    def test_state_mismatch_pain(self):
        self.put("state-mismatch-board", {"task_line": "#5 x", "cards": []})
        self.run_tool()
        self.assertEqual(self.rec("state-mismatch")["verdict"], "pain")

    def test_stale_input_breaks_streak(self):
        self.run_tool()
        self.run_tool()
        self.age("bad-post", 7200)
        r = self.run_tool()
        self.assertEqual(r.returncode, 1)
        self.assertIn("bad-post", r.stderr)
        d = self.rec("bad-post")
        self.assertEqual((d["verdict"], d["clean_runs"]), (None, 0))

    def test_bad_json_is_stale_not_pain(self):
        with open(os.path.join(self.inp, "bad-post"), "w") as f:
            f.write("garbage")
        r = self.run_tool()
        self.assertEqual(r.returncode, 1)
        self.assertIsNone(self.rec("bad-post")["verdict"])

    def test_not_configured_is_skipped(self):
        env = dict(self.env)
        del env["PAIN_INPUTS_DIR"]
        r = subprocess.run([sys.executable, "-I", TOOL], env=env,
                           capture_output=True, text=True)
        self.assertIn("bad-post: no input set, skipped", r.stdout)
        self.assertFalse(os.path.exists(os.path.join(self.store, "bad-post.json")))

    def test_write_verdict_rejects_other_words(self):
        with self.assertRaises(ValueError):
            rewards.write_verdict("bad-post", "ok", directory=self.store)


if __name__ == "__main__":
    unittest.main()
