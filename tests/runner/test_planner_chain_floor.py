"""Tests for the second-draft floor of start-planner-run (#3546).
Run: python3 -I tests/runner/test_planner_chain_floor.py
In-process: a frozen fake clock and a set budget, so no case waits."""
import io
import json
from importlib.machinery import SourceFileLoader
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout, redirect_stderr
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
START = os.path.join(REPO, "modules", "runner", "start-planner-run")
mod = SourceFileLoader("spr_floor", START).load_module()

ITEMS = [{"step": "B20", "title": "long-term fix", "files": ["tools/a"],
          "problem": "p", "found": "f", "approach": "a", "accept": "a", "bleed": True}]
ITEMS2 = [{"step": "B30", "title": "thirty", "files": ["tools/g"],
           "problem": "p", "found": "f", "approach": "a", "accept": "g", "bleed": True}]
CARDS = [{"number": 1728, "state": "OPEN", "status": "Now",
          "labels": ["P0"], "title": "P0 pipeline"}]
# left = budget - 0 (frozen clock) - this
OVERHEAD = (mod.REVISE_TIMEOUT_S + 2 * mod.SHORT_TIMEOUT_S
            + 2 * mod.CARDS_TIMEOUT_S)


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.sd = os.path.join(self.d, "state")
        os.makedirs(self.sd)
        w = self.write
        a, b = w("a.json", json.dumps(ITEMS)), w("b.json", json.dumps(ITEMS2))
        n = os.path.join(self.d, "n")
        self.draft = w("draft", "#!/bin/sh\n"
                       f"if [ -e {n} ]; then cat {b}; else touch {n};"
                       f" cat {a}; fi\n")
        post = w("post", "#!/bin/sh\nexit 0\n")
        for f in (self.draft, post):
            os.chmod(f, 0o755)
        env = dict(PLANNER_CARDS_CMD="cat " + w("c.json", json.dumps(CARDS)),
                   PLANNER_DRAFT_CMD=self.draft,
                   PLANNER_MAIN_LOG_CMD="cat " + w("log", ""),
                   PLANNER_POST_CMD=post, PLANNER_CHAIN="1",
                   STATE_DIR=os.path.join(self.d, "gs"),
                   PLANNER_ROUTER_STATE=os.path.join(self.d, "none"),
                   PLANNER_FEEDS_CMD="true")
        p = mock.patch.dict(os.environ, env)
        p.start()
        self.addCleanup(p.stop)
        c = mock.patch.object(mod.time, "monotonic", lambda: 0.0)
        c.start()
        self.addCleanup(c.stop)
        self.caps = []
        real = mod.run
        self.cut = None

        def run(cmd, stdin=None, timeout=mod.SHORT_TIMEOUT_S, extra_env=None):
            if cmd == self.draft:
                self.caps.append(timeout)
                if self.cut and len(self.caps) in self.cut:
                    raise subprocess.TimeoutExpired(cmd, timeout)
            return real(cmd, stdin, timeout, extra_env)
        r = mock.patch.object(mod, "run", run)
        r.start()
        self.addCleanup(r.stop)

    def write(self, name, text):
        p = os.path.join(self.d, name)
        with open(p, "w") as f:
            f.write(text)
        return p

    def seed(self, n, s):
        with open(os.path.join(self.sd, "planner-ticks.jsonl"), "w") as f:
            for i in range(n):
                f.write(json.dumps({"t": i, "result": "posted",
                                    "draft_s": s}) + "\n")

    def tick(self, left):
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.object(mod, "TICK_BUDGET_S", left + OVERHEAD), \
                mock.patch.object(sys, "argv",
                                  ["x", "--state-dir", self.sd]), \
                redirect_stdout(out), redirect_stderr(err):
            rc = mod.main()
        return rc, out.getvalue() + err.getvalue()

    def rows(self):
        with open(os.path.join(self.sd, "planner-ticks.jsonl")) as f:
            return [json.loads(x) for x in f]

    def test_1_p90_above_left_no_second_draft(self):
        self.seed(5, 1100)
        rc, out = self.tick(900)
        self.assertEqual(rc, 0, out)
        self.assertIn("no second draft", out)
        self.assertEqual(len(self.caps), 1)

    def test_2_enough_left_second_draft_capped(self):
        self.seed(5, 1100)
        rc, out = self.tick(1600)
        self.assertEqual(rc, 0, out)
        self.assertEqual(self.caps, [mod.DRAFT_TIMEOUT_S, 1500])
        new = self.rows()[5:]
        self.assertEqual([r["result"] for r in new], ["posted", "posted"])
        self.assertTrue(all("draft_s" in r for r in new))

    def test_3_few_rows_floor_900(self):
        self.seed(3, 100)
        self.assertEqual(mod.chain_floor(self.sd), 900)
        rc, out = self.tick(899)
        self.assertIn("no second draft", out)
        self.assertEqual(len(self.caps), 1)
        os.remove(os.path.join(self.d, "n"))
        os.remove(os.path.join(self.sd, "planner-last-post"))
        self.caps.clear()
        self.seed(3, 100)
        rc, out = self.tick(900)
        self.assertEqual(len(self.caps), 2, out)

    def test_4_cut_second_draft_exits_0(self):
        self.seed(5, 600)
        self.cut = (2,)
        rc, out = self.tick(700)
        self.assertEqual(rc, 0, out)
        self.assertEqual(self.caps[1], 700)
        last = self.rows()[-1]
        self.assertIn("draft timed out after 700 s", last["why"])
        self.assertEqual(last["draft_s"], 700)
        self.assertIn("second draft cut", out)

    def test_5_first_draft_timeout_exits_1(self):
        self.cut = (1,)
        rc, out = self.tick(1600)
        self.assertEqual(rc, 1, out)
        last = self.rows()[-1]
        self.assertIn("draft timed out after", last["why"])
        self.assertIn("draft_s", last)

    def test_p90_nearest_rank_of_newest_20(self):
        with open(os.path.join(self.sd, "planner-ticks.jsonl"), "w") as f:
            for v in [5000] * 5 + list(range(10, 210, 10)):
                f.write(json.dumps({"draft_s": v}) + "\n")
            f.write(json.dumps({"result": "skip"}) + "\n")
        self.assertEqual(mod.chain_floor(self.sd), 180)


if __name__ == "__main__":
    unittest.main()
