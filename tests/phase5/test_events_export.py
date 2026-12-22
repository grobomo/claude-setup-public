"""Tests for modules/phase5/events_export.py and tools/phase5-export-events (#2151).
Run: python3 -I tests/phase5/test_events_export.py"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
EXPORT = os.path.join(ROOT, "tools", "phase5-export-events")
MEASURE = os.path.join(ROOT, "tools", "phase5-measure")
DAY = 86400
T0 = 1700000000  # a multiple of 20, so the log timestamps are exact


def iso(t):
    import time
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(t))


def seed(d):
    """4 days after the flip, 21 replies a day, 60 s each; day 3 has no pain."""
    entries, log, n = [], [], 0

    def j(typ, at, body):
        entries.append({"id": "j%d" % len(entries), "task": "phase5-events", "type": typ,
                        "agent": "t", "at": at, "body": body})
    j("switch_flip", T0, {"pair": "replies", "word": "new"})
    entries.append({"id": "other", "task": "wake", "type": "wake", "agent": "t", "at": T0, "body": {}})
    for day in range(1, 4):
        for i in range(21):
            n += 1
            t = T0 + day * DAY - DAY // 2 + i * 600
            log.append("%s routed item c%d (comment) on #5 to claude1" % (iso(t), n))
            j("reply_sent", t + 60, {"key": "c%d" % n})
    j("user_wait", T0 + DAY, {"item": "u1"})
    j("user_done", T0 + DAY + 600, {"item": "u1"})
    j("break_glass", T0 + 10, {"pair": "builds"})  # other pair: not a reason for replies
    p = os.path.join(d, "journal.json")
    json.dump({"entries": entries}, open(p, "w"))
    lp = os.path.join(d, "secretary-routed.log")
    open(lp, "w").write("\n".join(log) + "\nnot a routed line\n")
    return p, lp


def run(*a, env=None):
    e = dict(os.environ, **(env or {}))
    return subprocess.run(["bash"] + list(a), capture_output=True, text=True, env=e)


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.j, self.l = seed(self.d)
        self.out = os.path.join(self.d, "state", "phase5-events.jsonl")

    def export(self):
        r = run(EXPORT, "--journal", self.j, "--log", self.l, "--out", self.out)
        self.assertEqual(r.returncode, 0, r.stderr)
        return r

    def kinds(self):
        c = {}
        for l in open(self.out):
            k = json.loads(l)["type"]
            c[k] = c.get(k, 0) + 1
        return c

    def test_counts(self):
        self.export()
        self.assertEqual(self.kinds(), {"msg_in": 63, "reply_sent": 63, "switch_flip": 1,
                                        "user_wait": 1, "user_done": 1, "break_glass": 1})

    def test_rerun_no_duplicates(self):
        self.export()
        first = open(self.out).read()
        r = self.export()
        self.assertEqual(open(self.out).read(), first)
        self.assertIn("130 events", r.stdout)

    def test_new_rows_added_old_kept(self):
        self.export()
        open(self.l, "a").write("%s routed item cX (comment) on #5 to w\n" % iso(T0 + 5 * DAY))
        self.export()
        self.assertEqual(self.kinds()["msg_in"], 64)

    def test_measure_reads_it_with_default_path(self):
        self.export()
        r = run(MEASURE, "--clean", "replies", "--now", str(T0 + 3 * DAY), env={"PHASE5_EVENTS": self.out})
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("replies: 3 clean in a row, DONE", r.stdout)
        r = run(MEASURE, "--targets", "--now", str(T0 + 3 * DAY - 600), env={"PHASE5_EVENTS": self.out})
        self.assertIn("reply: p95=60 s (n=", r.stdout)
        r = run(MEASURE, "--clean", "replies", env={"STATE_DIR": os.path.dirname(self.out)})
        self.assertIn("clean in a row", r.stdout)  # no flag, no env: STATE default path

    def test_measure_without_file_says_how(self):
        r = run(MEASURE, "--clean", "replies", env={"STATE_DIR": self.d + "/none", "PHASE5_EVENTS": ""})
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("phase5-export-events", r.stderr)


if __name__ == "__main__":
    unittest.main()
