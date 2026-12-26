#!/usr/bin/env python3
"""check-score-mismatch (#3169). usage: python3 -I tests/pain/test_check_score_mismatch.py"""
import os, subprocess, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain", "scorer"))
import pain_chain as C  # noqa: E402
CHK = os.path.join(ROOT, "modules", "pain", "scorer",
                   "check-score-mismatch")

# Fake COUNTS_CMD: answer N is line N of ANSWERS; a line is
# "exit K", "sleep S" or the JSON to print. Counts runs in RUNS.
FAKE = r'''
import sys, time
d = sys.argv[1]
with open(d + "/runs", "a+") as f:
    f.seek(0); n = len(f.read().splitlines()); f.write("x\n")
a = open(d + "/answers").read().splitlines()[n]
if a.startswith("exit "):
    sys.exit(int(a[5:]))
if a.startswith("sleep "):
    time.sleep(float(a[6:]))
print(a)
'''
OK = '{"merged": 100, "reverted": 5}'
BAD = '{"merged": 200, "reverted": 5}'


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name
        self.p = os.path.join(self.d, "c.log")
        C.append(self.p, {"seq": 1, "merged": 100, "reverted": 5})
        with open(self.p, "rb") as f:
            self.before = f.read()
        self.fake = os.path.join(self.d, "fake.py")
        with open(self.fake, "w") as f:
            f.write(FAKE)

    def go(self, answers, timeout=None):
        with open(os.path.join(self.d, "answers"), "w") as f:
            f.write("\n".join(answers) + "\n")
        env = dict(os.environ, SCORE_MISMATCH_WAIT="0")
        if timeout:
            env["SCORE_MISMATCH_TIMEOUT"] = timeout
        cmd = "%s -I %s %s" % (sys.executable, self.fake, self.d)
        r = subprocess.run([CHK, self.p, cmd], capture_output=True,
                           text=True, env=env)
        rp = os.path.join(self.d, "runs")
        runs = len(open(rp).read().split()) if os.path.exists(rp) else 0
        with open(self.p, "rb") as f:
            self.assertEqual(f.read(), self.before)
        return r.returncode, r.stdout, runs

    def test_first_try_match(self):
        c, o, n = self.go([OK])
        self.assertEqual((c, n), (0, 1))
        self.assertEqual(o, "match merged 100/100 reverted 5/5\n")

    def test_two_mismatches_then_match(self):
        c, o, n = self.go([BAD, BAD, OK])
        self.assertEqual((c, n), (0, 3))

    def test_three_mismatches(self):
        c, o, n = self.go([BAD, BAD, BAD, OK])
        self.assertEqual((c, n), (1, 3))
        self.assertEqual(
            o, "score-mismatch: mismatch merged head 100 own 200\n")

    def test_counts_cmd_fails(self):
        c, o, n = self.go(["exit 1"] * 3)
        self.assertEqual((c, n), (1, 3))
        self.assertEqual(o, "score-mismatch: counts command exit 1\n")

    def test_timeout_is_failed_try(self):
        c, o, n = self.go(["sleep 5", "sleep 5", OK], timeout="1")
        self.assertEqual((c, n), (0, 3))

    def test_timeout_all(self):
        c, o, n = self.go(["sleep 5"] * 3, timeout="0.5")
        self.assertEqual(c, 1)
        self.assertIn("timed out", o)

    def test_bad_json_named(self):
        c, o, n = self.go(["nope"] * 3)
        self.assertEqual((c, n), (1, 3))
        self.assertTrue(o.startswith("score-mismatch: bad counts JSON"))

    def test_usage(self):
        for args in ([], [self.p], [self.p, ""]):
            r = subprocess.run([CHK] + args, capture_output=True)
            self.assertEqual(r.returncode, 2)

    def test_counts_stderr_in_line(self):
        fk = os.path.join(self.d, "e.py")
        with open(fk, "w") as f:
            f.write("import sys\nsys.stderr.write('x\\ngh: HTTP 502\\n\\n')\nsys.exit(3)\n")
        env = dict(os.environ, SCORE_MISMATCH_WAIT="0")
        r = subprocess.run([CHK, self.p, "%s -I %s" % (sys.executable, fk)],
                           capture_output=True, text=True, env=env)
        self.assertEqual(r.returncode, 1)
        self.assertIn("exit 3: gh: HTTP 502", r.stdout)

    def test_no_stderr_old_line(self):
        c, o, n = self.go(["exit 3"] * 3)
        self.assertEqual((c, o.strip()),
                         (1, "score-mismatch: counts command exit 3"))

    def test_compare_timeout(self):
        sd = os.path.join(self.d, "s")
        os.mkdir(sd)
        chk = os.path.join(sd, "check-score-mismatch")
        for n in ("check-score-mismatch", "pain_chain.py"):
            src = os.path.join(ROOT, "modules", "pain", "scorer", n)
            if os.path.exists(src):
                with open(src) as a, open(os.path.join(sd, n), "w") as b:
                    b.write(a.read())
        os.chmod(chk, 0o755)
        cc = os.path.join(sd, "compare-chain-counts")
        with open(cc, "w") as f:
            f.write("#!/bin/sh\nsleep 5\n")
        os.chmod(cc, 0o755)
        with open(os.path.join(self.d, "answers"), "w") as f:
            f.write((OK + "\n") * 3)
        env = dict(os.environ, SCORE_MISMATCH_WAIT="0",
                   SCORE_MISMATCH_TIMEOUT="1")
        t0 = time.time()
        r = subprocess.run([chk, self.p, "%s -I %s %s" % (
            sys.executable, self.fake, self.d)],
            capture_output=True, text=True, env=env)
        self.assertEqual(r.returncode, 1)
        self.assertIn("compare timed out after 1s", r.stdout)
        self.assertLess(time.time() - t0, 15)


if __name__ == "__main__":
    unittest.main()
