#!/usr/bin/env python3
"""#4797 (part of #1728): the planner's user-priority lane.
(a) supply above the floor + one user full-spec row: the tick posts it;
(b) NEED = 1, an old normal row and a newer user row: the user row is
    picked (spec_items, and the lane on its own);
(c) a normal row still waits at the floor;
(d) uncarded counts a user row 61 min old and not one 59 min old
    (P0_STEP_USER_AGE_H default 1);
(f) a lane key with a standby worker to take it is left to that worker;
    at most 3 lane items per tick; a non-spec row goes to the small
    draft whose feed holds only lane rows and card titles.
Run: python3 -I tests/runner/test_planner_user_lane.py"""
import importlib.machinery
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
START = os.path.join(HERE, "..", "..", "modules", "runner",
                     "start-planner-run")
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "runner"))
SPEC = ("[L4] Plan: fix thing {k}. Facts: thing {k} is slow. "
        "Step 1: write wiki/rca/x.md. Step 2: build the fix. "
        "Files: modules/runner/p0_step.py, tests/runner/t_{k}.py (new). "
        "Done when: test {k} passes.")


def load():
    ld = importlib.machinery.SourceFileLoader("spr", START)
    spec = importlib.util.spec_from_loader("spr", ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


def row(k, t, user=False, spec=True):
    r = {"key": k, "kind": "delegate", "source": "delegate.jsonl",
         "card": None, "t": t,
         "fact": SPEC.format(k=k) if spec else "Make the thing better " + k}
    if user:
        r["priority"] = "user"
    return r


class Rows(unittest.TestCase):
    def test_b_user_row_picked_before_old_normal(self):
        m = load()
        rows = [row("dl-old", 1), row("dl-user", 900, True)]
        got = m.spec_items(rows, 1)
        self.assertEqual([i["step"] for i in got], ["dl-user"])

    def test_b_oldest_user_first(self):
        m = load()
        rows = [row("dl-n", 1), row("dl-u2", 900, True),
                row("dl-u1", 800, True)]
        got = m.spec_items(rows, 3)
        self.assertEqual([i["step"] for i in got],
                         ["dl-u1", "dl-u2", "dl-n"])

    def test_lane_rows(self):
        m = load()
        rows = [row("dl-n", 1)] + [row("dl-u%d" % i, 10 + i, True)
                                   for i in range(5)]
        self.assertEqual([r["key"] for r in m.lane_rows(rows, 0)],
                         ["dl-u0", "dl-u1", "dl-u2"])  # at most 3
        self.assertEqual([r["key"] for r in m.lane_rows(rows, 2)],
                         ["dl-u2", "dl-u3", "dl-u4"])  # standby take 2
        self.assertEqual([r["key"] for r in m.lane_rows(rows, 0, {"dl-u0"})],
                         ["dl-u1", "dl-u2", "dl-u3"])  # held key skipped
        self.assertEqual(m.lane_rows([row("dl-n", 1)], 0), [])  # normal

    def test_d_uncarded_age(self):
        import p0_step
        now = time.time()
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        feed = os.path.join(d, "feed.jsonl")
        with open(feed, "w") as f:
            for k, age in (("dl-61", 61), ("dl-59", 59)):
                f.write(json.dumps({"kind": "delegate", "key": k,
                                    "priority": "user", "title": k,
                                    "t": now - age * 60}) + "\n")
        os.environ.pop("P0_STEP_USER_AGE_H", None)
        got = p0_step.cardless_user_keys(feed, os.path.join(d, "c"), "",
                                         now, "", 2)
        self.assertEqual([k for k, _ in got], ["dl-61"])


class Tick(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)

    def sh(self, name, body):
        p = os.path.join(self.d, name)
        with open(p, "w") as f:
            f.write("#!/bin/sh\n" + body + "\n")
        os.chmod(p, 0o755)
        return p

    def tick(self, rows, supply, workers=5, standby=0, draft=None):
        d = self.d
        feed = os.path.join(d, "feed.jsonl")
        with open(feed, "w") as f:
            for r in rows:
                f.write(json.dumps(r) + "\n")
        cards = [{"number": 100 + i, "state": "OPEN", "status": "Queued",
                  "labels": ["p0-of-1728"], "title": "c%d" % i}
                 for i in range(supply)]
        cf = os.path.join(d, "cards.json")
        with open(cf, "w") as f:
            json.dump(cards, f)
        hb = os.path.join(d, "hb.json")
        ws = {"w%d" % i: {"state": "p0-standby" if i < standby else "busy"}
              for i in range(workers)}
        with open(hb, "w") as f:
            json.dump({"time": time.time(), "routes": [], "workers": ws}, f)
        self.posts = os.path.join(d, "posts")
        env = dict(os.environ, PLANNER_CARDS_CMD=f"cat {cf}",
                   PLANNER_FEEDS_CMD=self.sh("feeds", f"echo {feed}"),
                   PLANNER_COMMENTS_CMD="echo",
                   PLANNER_MAIN_HEAD_CMD="echo 0123abc",
                   PLANNER_DRAFT_CMD=draft or self.sh(
                       "draft", f"touch {d}/drafted; echo '[]'"),
                   PLANNER_MAIN_LOG_CMD="echo",
                   PLANNER_POST_CMD=self.sh("post",
                                            f'cat "$5" >> {self.posts}'),
                   PLANNER_CHAIN="0", STATE_DIR=os.path.join(d, "gs"),
                   PLANNER_ROUTER_STATE=hb)
        p = subprocess.run([sys.executable, "-I", START, "--p0", "1728",
                            "--state-dir", os.path.join(d, "st")],
                           env=env, capture_output=True, text=True,
                           timeout=120)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.out = p.stdout
        try:
            with open(self.posts) as f:
                self.text = f.read()
        except OSError:
            self.text = ""
        with open(os.path.join(d, "st", "planner-ticks.jsonl")) as f:
            return [json.loads(x) for x in f][-1]

    def test_a_supply_above_floor_user_row_posts(self):
        r = self.tick([row("dl-user", 5, True)], supply=9)
        self.assertEqual((r["result"], r["keys"]), ("posted", ["dl-user"]))
        self.assertIn("dl-user: fix thing dl-user", self.text)
        self.assertFalse(os.path.exists(os.path.join(self.d, "drafted")))

    def test_c_normal_row_waits_at_floor(self):
        r = self.tick([row("dl-norm", 5)], supply=9)
        self.assertEqual(r["result"], "not-starved")
        self.assertEqual(self.text, "")

    def test_no_user_row_leaves_not_starved(self):
        r = self.tick([], supply=9)
        self.assertEqual(r["result"], "not-starved")

    def test_standby_worker_takes_the_user_key(self):
        r = self.tick([row("dl-user", 5, True)], supply=9, standby=1)
        self.assertEqual(r["result"], "not-starved")

    def test_lane_max_three_apart_from_need(self):
        rows = [row("dl-u%d" % i, 5 + i, True) for i in range(5)]
        r = self.tick(rows, supply=6)  # floor 7, NEED 1
        self.assertEqual(r["keys"][:3], ["dl-u0", "dl-u1", "dl-u2"])
        self.assertEqual(r["keys"][3:], ["dl-u3"])  # NEED 1, user first

    def test_b_need_one_user_row_before_old_normal(self):
        rows = [row("dl-old", 1), row("dl-user", 900, True)]
        r = self.tick(rows, supply=6)
        self.assertEqual(r["keys"], ["dl-user", "dl-old"])

    def test_non_spec_row_small_draft(self):
        rows = [row("dl-user", 5, True, spec=False), row("dl-norm", 6)]
        self.tick(rows, supply=9)
        self.assertTrue(os.path.exists(os.path.join(self.d, "drafted")))
        with open(os.path.join(self.d, "st", "planner-lane-feed.md")) as f:
            feed = f.read()
        self.assertIn("dl-user", feed)
        self.assertNotIn("dl-norm", feed)
        self.assertIn("c0", feed)  # the open card titles

    def fake_draft(self, body):
        """A fake claude: gets the feed path as the last word of its
        prompt argument through the env the planner builds; here it reads
        the lane feed file itself."""
        return self.sh("draft2", f"F={self.d}/st/planner-lane-feed.md\n" +
                       body)

    def tick2(self, rows, body, supply=9):
        self.tick(rows, supply, draft=self.fake_draft(body))
        return self.out

    def test_bad_key_is_handed_on_after_two_fails(self):
        body = ('if grep -q dl-aaa "$F"; then echo boom-stderr >&2; '
                'exit 3; fi\n'
                'echo \'[{"step":"dl-bbb","title":"t","files":"x",'
                '"accept":"a"}]\'')
        rows = [row("dl-aaa", 5, True, spec=False),
                row("dl-bbb", 6, True, spec=False)]
        out1 = self.tick2(rows, body)
        self.assertIn("lane draft failed: dl-aaa (fail 1)", out1)
        self.assertIn("boom-stderr", out1)  # the cause, not cut at 120
        self.assertNotIn("dead-lettered", out1)
        out2 = self.tick2(rows, body)
        self.assertIn("lane draft failed: dl-aaa (fail 2)", out2)
        self.assertIn("dl-aaa dead-lettered", out2)
        with open(os.path.join(self.d, "gs", "delegate-cards.jsonl")) as f:
            dead = [json.loads(x) for x in f]
        self.assertEqual([r["key"] for r in dead], ["dl-aaa"])
        self.assertEqual(dead[0]["state"], "dead")
        out3 = self.tick2(rows, body)  # the next key is taken, aaa is out
        self.assertNotIn("dl-aaa", out3.split("user lane:")[-1])

    def tick3(self, rows, body, now_shift=0):
        """tick2 with a 1 s lane budget (PLANNER_LANE_KEY_MIN_S)."""
        os.environ["PLANNER_LANE_KEY_MIN_S"] = "1"
        os.environ["PLANNER_LANE_DRAFT_S"] = "1"
        self.addCleanup(os.environ.pop, "PLANNER_LANE_KEY_MIN_S", None)
        self.addCleanup(os.environ.pop, "PLANNER_LANE_DRAFT_S", None)
        return self.tick2(rows, body)

    def ledger(self):
        try:
            with open(os.path.join(self.d, "gs", "delegate-cards.jsonl")) as f:
                return [json.loads(x) for x in f]
        except OSError:
            return []

    def fails(self):
        with open(os.path.join(self.d, "st", "planner-lane-fails.json")) as f:
            return json.load(f)

    def test_timeout_requeues_itself_once_then_dead(self):
        rows = [row("dl-5100a001", 5, True, spec=False)]
        body = "sleep 5; echo '[]'"
        self.tick3(rows, body)
        out = self.tick3(rows, body)
        self.assertIn("retry in", out)
        self.assertEqual(self.ledger(), [])  # not dead: held for a delay
        e = self.fails()["dl-5100a001"]
        self.assertEqual((e["n"], e["auto"]), (0, 1))
        e["hold"] = 1  # the delay has passed
        with open(os.path.join(self.d, "st", "planner-lane-fails.json"),
                  "w") as f:
            json.dump({"dl-5100a001": e}, f)
        self.tick3(rows, body)
        out = self.tick3(rows, body)
        self.assertIn("dl-5100a001 dead-lettered", out)
        self.assertEqual([r["state"] for r in self.ledger()], ["dead"])

    def test_requeue_resets_the_fail_count(self):
        rows = [row("dl-aaaaaaa1", 5, True, spec=False)]
        body = "exit 3"
        self.tick3(rows, body)
        self.assertEqual(self.fails()["dl-aaaaaaa1"]["n"], 1)
        time.sleep(1.1)
        os.makedirs(os.path.join(self.d, "gs"), exist_ok=True)
        with open(os.path.join(self.d, "gs", "delegate-cards.jsonl"),
                  "a") as f:
            f.write(json.dumps({"key": "dl-aaaaaaa1", "t": int(time.time()),
                                "state": "requeue"}) + "\n")
        out = self.tick3(rows, body)
        self.assertIn("dl-aaaaaaa1 (fail 1)", out)  # not fail 2
        self.assertEqual(self.ledger()[-1]["state"], "requeue")

    def test_full_spec_key_skips_the_draft(self):
        self.tick([row("dl-user", 5, True)], supply=9)
        self.assertFalse(os.path.exists(os.path.join(self.d, "drafted")))

    def test_lane_draft_uses_medium_effort(self):
        m = load()
        self.assertIn("--effort medium", m.default_draft(
            1, "f", 1, effort=m.LANE_EFFORT))
        self.assertIn("--effort max", m.default_draft(1, "f", 1))

    def test_zero_cards_three_runs_is_a_pain(self):
        body = "echo '[]'"
        rows = [row("dl-ccc", 5, True, spec=False)]
        for n in (9, 10, 11):  # new card titles: new input each run
            self.tick2(rows, body, supply=n)
        with open(os.path.join(self.d, "st", "planner-pains.jsonl")) as f:
            pains = [json.loads(x) for x in f]
        self.assertTrue(any(p["key"] == "user-lane-zero" for p in pains))


if __name__ == "__main__":
    unittest.main(verbosity=1)
