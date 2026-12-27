"""Test (#3399): a board cards-json read that times out gets one retry.
Run: python3 -I tests/runner/test_planner_cards_retry.py"""
import contextlib
import importlib.machinery
import importlib.util
import io
import json
import os
import re
import shutil
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, "..", "..")
SRC = os.path.join(REPO, "modules", "runner", "start-planner-run")


def load():
    ld = importlib.machinery.SourceFileLoader("spr", SRC)
    spec = importlib.util.spec_from_loader("spr", ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        cf = os.path.join(self.d, "cards.json")
        json.dump([{"number": 1, "state": "OPEN", "status": "Queued",
                    "labels": [], "title": "x"}], open(cf, "w"))
        self.calls = os.path.join(self.d, "calls")
        self.cmd = os.path.join(self.d, "cards")
        self.cf = cf

    def fake(self, slow_calls):
        # call N (1-based) sleeps when N <= slow_calls, else prints cards
        with open(self.cmd, "w") as f:
            f.write("#!/bin/bash\necho x >> '%s'\n"
                    "n=$(wc -l < '%s')\n"
                    "[ $n -le %d ] && exec sleep 5\n"
                    "cat '%s'\n" % (self.calls, self.calls, slow_calls,
                                    self.cf))
        os.chmod(self.cmd, 0o755)

    def tick(self):
        m = load()
        m.CARDS_TIMEOUT_S = 1
        os.environ.update(PLANNER_CARDS_CMD=self.cmd,
                          PLANNER_ROUTER_STATE=os.path.join(self.d, "none"))
        # stop right after the board read: startable sees the cards
        seen = []

        def stop(c, p, t=()):
            seen.append(c)
            raise RuntimeError("past board read")
        m.startable = stop
        m.router_state = lambda: (set(), 3, "t")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            try:
                m.tick(1728, self.d, False)
                err = None
            except Exception as e:
                err = e
        rows = [json.loads(x) for x in
                open(os.path.join(self.d, "planner-ticks.jsonl"))]
        return m, out.getvalue(), err, seen, rows

    def test_retry_after_one_timeout(self):
        self.fake(1)
        m, out, err, seen, rows = self.tick()
        self.assertEqual(str(err), "past board read", out)
        self.assertEqual(seen[0][0]["number"], 1)
        self.assertIn("cards: try 2 gave the cards", out)
        self.assertEqual(len(open(self.calls).readlines()), 2)

    def test_timeout_every_call_is_error_row(self):
        self.fake(9)
        m, out, err, seen, rows = self.tick()
        self.assertIsInstance(err, m.subprocess.TimeoutExpired)
        self.assertEqual(seen, [])
        self.assertEqual(rows[-1]["result"], "error")
        self.assertEqual(len(open(self.calls).readlines()), 2)

    def test_timeout_sum_fits_runtime_max(self):
        m = load()
        job = open(os.path.join(REPO, "modules", "clock", "user-jobs.d",
                                "planner-run")).read()
        mx = int(re.search(r"RuntimeMaxSec=(\d+)", job).group(1))
        worst = (2 * m.CARDS_TIMEOUT_S + m.DRAFT_TIMEOUT_S
                 + m.REVISE_TIMEOUT_S + 2 * m.SHORT_TIMEOUT_S)
        self.assertGreaterEqual(mx - worst, 60)


if __name__ == "__main__":
    unittest.main()
