"""Tests: start-planner-run chains a second draft while still short (#3748).
Run: python3 -I tests/runner/test_planner_chain_short.py
Fake cards, draft and post commands; frozen clock, so no case waits."""
import io
import json
import os
import shutil
import sys
import tempfile
import unittest
from contextlib import redirect_stdout, redirect_stderr
from importlib.machinery import SourceFileLoader
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
START = os.path.join(HERE, "..", "..", "modules", "runner", "start-planner-run")
mod = SourceFileLoader("spr_short", START).load_module()

A = [{"step": "S1", "title": "one", "files": ["tools/a"], "problem": "p", "found": "f", "approach": "a", "accept": "a",
      "bleed": True}]
B = [{"step": "S2", "title": "two", "files": ["tools/b"], "problem": "p", "found": "f", "approach": "a", "accept": "b",
      "bleed": True}]
P0 = [{"number": 1728, "state": "OPEN", "status": "Now",
       "labels": ["P0"], "title": "P0 pipeline"}]
READY = P0 + [{"number": n, "state": "OPEN", "status": "Queued",
               "labels": ["p0-of-1728"], "title": "ready %d" % n}
              for n in range(10, 12)]
OVERHEAD = (mod.REVISE_TIMEOUT_S + 2 * mod.SHORT_TIMEOUT_S
            + 2 * mod.CARDS_TIMEOUT_S)


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.sd = os.path.join(self.d, "state")
        os.makedirs(self.sd)
        p = mock.patch.object(mod.time, "monotonic", lambda: 0.0)
        p.start()
        self.addCleanup(p.stop)

    def w(self, name, text, x=False):
        p = os.path.join(self.d, name)
        with open(p, "w") as f:
            f.write(text)
        if x:
            os.chmod(p, 0o755)
        return p

    def go(self, cards, first, second=B, left=1600, seed=None):
        n = os.path.join(self.d, "n")
        a = self.w("a.json", json.dumps(first))
        b = self.w("b.json", json.dumps(second))
        cnt = self.w("count", "")
        draft = self.w("draft", "#!/bin/sh\necho x >> %s\n"
                       "if [ -e %s ]; then cat %s; else touch %s; cat %s; fi\n"
                       % (cnt, n, b, n, a), True)
        post = self.w("post", "#!/bin/sh\nexit 0\n", True)
        env = dict(PLANNER_CARDS_CMD="cat " + self.w("c.json", json.dumps(cards)),
                   PLANNER_DRAFT_CMD=draft, PLANNER_POST_CMD=post,
                   PLANNER_MAIN_LOG_CMD="cat " + self.w("log", ""),
                   PLANNER_CHAIN="1", STATE_DIR=os.path.join(self.d, "gs"),
                   PLANNER_ROUTER_STATE=os.path.join(self.d, "none"),
                   PLANNER_FEEDS_CMD="true")
        if seed:
            seed()
        out = io.StringIO()
        with mock.patch.dict(os.environ, env), \
                mock.patch.object(mod, "TICK_BUDGET_S", left + OVERHEAD), \
                mock.patch.object(sys, "argv", ["x", "--state-dir", self.sd]), \
                redirect_stdout(out), redirect_stderr(out):
            rc = mod.main()
        with open(cnt) as f:
            drafts = len(f.read().split())
        return rc, out.getvalue(), drafts

    def rows(self):
        with open(os.path.join(self.sd, "planner-ticks.jsonl")) as f:
            return [json.loads(x) for x in f]

    def test_a_still_short_after_drafted_pass_second_tick(self):
        rc, out, drafts = self.go(P0, A)
        self.assertEqual(rc, 0, out)
        self.assertEqual(drafts, 2, out)
        self.assertEqual([r["result"] for r in self.rows()],
                         ["posted", "posted"])

    def test_b_not_starved_no_draft(self):
        rc, out, drafts = self.go(READY, A)
        self.assertEqual(drafts, 0, out)
        self.assertEqual([r["result"] for r in self.rows()], ["not-starved"])

    def test_c_empty_draft_no_rerun(self):
        rc, out, drafts = self.go(P0, [])
        self.assertEqual(drafts, 1, out)
        self.assertEqual(len(self.rows()), 1)
        self.assertNotIn("second draft", out)

    def test_d_too_little_budget(self):
        rc, out, drafts = self.go(P0, A, left=10)
        self.assertIn("no second draft", out)
        self.assertEqual(drafts, 1)

    def test_e_chain_off_no_second(self):
        with mock.patch.dict(os.environ, {"PLANNER_CHAIN": "0"}), \
                mock.patch.object(mod, "env", lambda k, default="":
                                  "0" if k == "PLANNER_CHAIN" else
                                  os.environ.get(k, default)):
            rc, out, drafts = self.go(P0, A)
        self.assertEqual(drafts, 1, out)


if __name__ == "__main__":
    unittest.main()
