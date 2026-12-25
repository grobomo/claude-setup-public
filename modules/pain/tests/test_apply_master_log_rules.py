#!/usr/bin/env python3
"""apply-master-log-rules checks (#2931). usage: python3 -I modules/pain/tests/test_apply_master_log_rules.py"""
import importlib.machinery, importlib.util, json, os, subprocess, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "apply-master-log-rules")
sys.path.insert(0, os.path.join(HERE, ".."))
import master_log_rules as M  # noqa: E402

_ld = importlib.machinery.SourceFileLoader("aml", SCRIPT)
_sp = importlib.util.spec_from_loader("aml", _ld)
A = importlib.util.module_from_spec(_sp)
_ld.exec_module(A)
T0 = 1790000000


def line(seq, kind="job.failed", part="jobs", n=0, **kw):
    d = {"seq": seq, "ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(T0 + n)),
         "part": part, "kind": kind, "level": 2, "subject": "nightly", "msg": "m"}
    d.update(kw)
    return json.dumps(d)


class T(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.d = self.tmp.name
        self.rules = os.path.join(self.d, "rules")
        os.mkdir(self.rules)
        with open(os.path.join(self.rules, "jobs.json"), "w") as f:
            json.dump({"part": "jobs", "rules": [{"kind": "job.failed", "level": 2}]}, f)
        self.calls = []
        self._orig = M.pain_raise
        M.pain_raise = lambda ev, level, count=1: self.calls.append((ev["seq"], level)) or 0
        os.environ.pop("MASTER_LOG_OFF", None)

    def tearDown(self):
        M.pain_raise = self._orig
        os.environ.pop("MASTER_LOG_OFF", None)
        self.tmp.cleanup()

    def write(self, lines, name="master.jsonl", mode="a"):
        with open(os.path.join(self.d, name), mode) as f:
            f.write("".join(x + "\n" for x in lines))

    def run_it(self, *extra, rules=True):
        import contextlib, io
        out = io.StringIO()
        args = ["--dir", self.d] + (["--rules-dir", self.rules] if rules else []) + list(extra)
        with contextlib.redirect_stdout(out):
            rc = A.main(args)
        rows = [json.loads(x) for x in out.getvalue().splitlines()]
        return rc, [r for r in rows if r.get("kind") == "repeat"], rows[-1]["summary"]

    def test_100_identical_give_one_raise_and_one_repeat_line(self):
        self.write([line(i + 1, n=i) for i in range(100)])
        rc, reps, s = self.run_it()
        self.assertEqual(rc, 0)
        self.assertEqual(self.calls, [(1, 2)])
        self.assertEqual(len(reps), 1)
        self.assertEqual(reps[0]["count"], 100)

    def test_shipped_rules_threshold_raises_once_more_at_level_3(self):
        # jobs.json: job.failed level 2, 2 in an hour -> 3; acted on once per level.
        self.write([line(i + 1, n=i) for i in range(100)])
        rc, reps, s = self.run_it(rules=False)
        self.assertEqual(self.calls, [(1, 2), (2, 3)])
        self.assertEqual(len(reps), 1)

    def test_origin_masterlog_never_raises(self):
        self.write([line(i + 1, n=i, origin="masterlog", level=4) for i in range(5)])
        rc, reps, s = self.run_it()
        self.assertEqual(self.calls, [])
        self.assertEqual(s["skipped"], 5)
        self.assertEqual(s["cursor"], 5)

    def test_second_run_reads_only_new_lines(self):
        self.write([line(1, subject="a")])
        self.run_it()
        self.assertEqual(self.calls, [(1, 2)])
        rc, reps, s = self.run_it()
        self.assertEqual((s["read"], self.calls), (0, [(1, 2)]))
        self.write([line(2, subject="b", n=5)])
        rc, reps, s = self.run_it()
        self.assertEqual((s["read"], self.calls), (1, [(1, 2), (2, 2)]))
        with open(os.path.join(self.d, A.CURSOR)) as f:
            self.assertEqual(f.read().strip(), "2")

    def test_rotated_copy_is_read_in_seq_order(self):
        self.write([line(1, subject="a")], name="master.jsonl.1")
        self.write([line(2, subject="b"), "not json", line(0, subject="old")])
        rc, reps, s = self.run_it()
        self.assertEqual(self.calls, [(1, 2), (2, 2)])

    def test_kill_switch_raises_nothing_but_moves_cursor(self):
        self.write([line(1)])
        os.environ["MASTER_LOG_OFF"] = "1"
        rc, reps, s = self.run_it()
        self.assertEqual((rc, self.calls, s["off"], s["cursor"]), (0, [], True, 1))
        del os.environ["MASTER_LOG_OFF"]
        self.run_it()
        self.assertEqual(self.calls, [])

    def test_failed_raise_exits_1(self):
        M.pain_raise = lambda ev, level, count=1: 1
        self.write([line(1)])
        self.assertEqual(self.run_it()[0], 1)

    def test_cli_runs_with_missing_dir(self):
        env = dict(os.environ, MASTER_LOG_DIR=os.path.join(self.d, "none"), MASTER_LOG_OFF="1")
        p = subprocess.run([sys.executable, "-I", SCRIPT], env=env, capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn('"read": 0', p.stdout)


if __name__ == "__main__":
    unittest.main()
