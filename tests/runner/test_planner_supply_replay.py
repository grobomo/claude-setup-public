#!/usr/bin/env python3
"""dl-aa70087f (part of #1728): replay 24 h of planner ticks and
delegate filings and count keys posted against delegates filed.

The day is rebuilt from the numbers on the card (the live state is
outside the repo): 87 ticks 15 min apart, 32 of them posted 41 keys
by drafts, 55 did not post (30 not-starved, 25 empty, refused or cut);
292 delegates open at the start and 159 filed evenly over the day, each a full spec ("Plan:
... Step 1: ... Files: ... Done when: ..."), and a tick needs 5 items.
Old rule: only the drafts post (41 a day < 159 filed). New rule: a
starved tick posts up to NEED full-spec delegates with no draft, using
the real spec_items() and recent_posted() of start-planner-run.
A second case runs one real tick end to end: a spec row posts, and the
draft command (which would fail) is never run.
Run: python3 -I tests/runner/test_planner_supply_replay.py
"""
import importlib.machinery
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
START = os.path.join(HERE, "..", "..", "modules", "runner",
                     "start-planner-run")
DAY, TICK_S, NEED = 86400, 900, 5
BACKLOG = 292  # open delegates at the start of the day (card)
SPEC = ("[L4] Plan: fix thing {k}. Facts: thing {k} is slow. "
        "Step 1: write wiki/rca/x.md. Step 2: build the fix. "
        "Files: [modules/runner/p0_step.py](https://x/y), "
        "tests/runner/t_{k}.py (new). Done when: test {k} passes.")


def load():
    loader = importlib.machinery.SourceFileLoader("spr", START)
    spec = importlib.util.spec_from_loader("spr", loader)
    m = importlib.util.module_from_spec(spec)
    loader.exec_module(m)
    return m


def recorded_day():
    """(ticks, delegates): tick rows {t, result, keys}; delegates
    {key, t}."""
    ticks = []
    for i in range(87):
        if i < 32:
            res, keys = "posted", ["old-%d-%d" % (i, j)
                                   for j in range(2 if i < 9 else 1)]
        elif i < 62:
            res, keys = "not-starved", []
        else:
            res, keys = "empty", []
        ticks.append({"t": i * TICK_S, "result": res, "keys": keys})
    # spread the posting ticks over the day (stable, no randomness)
    order = sorted(range(87), key=lambda i: (i * 37) % 87)
    for t, i in zip(order, range(87)):
        ticks[i]["t"] = t * TICK_S + 60
    ticks.sort(key=lambda r: r["t"])
    filed = [{"key": "dl-%08x" % n, "t": n * DAY // 159}
             for n in range(159)]
    backlog = [{"key": "dl-old%05d" % n, "t": -1 - n} for n in range(BACKLOG)]
    return ticks, backlog + filed


def replay(m, state, use_spec=True):
    ticks, dels = recorded_day()
    path = os.path.join(state, "planner-ticks.jsonl")
    done, posted = set(), 0
    for r in ticks:
        row = dict(r)
        if r["result"] != "not-starved" and use_spec:
            feed = [{"key": d["key"], "kind": "delegate",
                     "fact": SPEC.format(k=d["key"])}
                    for d in dels if d["t"] <= r["t"]
                    and d["key"] not in done]
            got = m.spec_items(feed, NEED, m.recent_posted(state, r["t"]))
            if got:
                row = {"t": r["t"], "result": "posted",
                       "keys": [it["step"] for it in got]}
                done |= set(row["keys"])
        if row["result"] == "posted":
            posted += len(row["keys"])
        with open(path, "a") as f:
            f.write(json.dumps(row) + "\n")
    return posted, len(dels) - BACKLOG


class Replay(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.m = load()

    def test_old_rule_posts_less_than_filed(self):
        posted, filed = replay(self.m, self.d, use_spec=False)
        print(f"old rule: {posted} keys posted, {filed} filed")
        self.assertEqual((posted, filed), (41, 159))

    def test_spec_rule_posts_more_than_filed(self):
        posted, filed = replay(self.m, self.d)
        print(f"spec rule: {posted} keys posted, {filed} filed")
        self.assertGreater(posted, filed)

    def test_spec_item_fields(self):
        it = self.m.spec_item("dl-1", SPEC.format(k="dl-1"))
        self.assertEqual(it["title"], "fix thing dl-1")
        self.assertEqual(it["files"], ["modules/runner/p0_step.py",
                                       "tests/runner/t_dl-1.py"])
        self.assertEqual(it["accept"], "test dl-1 passes.")
        self.assertIn("Step 2: build the fix.", it["approach"])

    def test_real_rows_fixture(self):
        """#4759, #4915: 7 real delegate.jsonl rows (sha256
        5c5d6f92...0dd32a; key, text; paths set to /home/USER), mapped
        as collect-planner-feeds does (text -> fact, done rows drop the
        key). All 6 text rows are old-format and must be rejected. One
        inline full-spec row (the only made-up text) must parse, so the
        test fails when 0 rows parse (the bug state: no fast path)."""
        with open(os.path.join(HERE, "fixtures", "delegate-rows.jsonl")) as f:
            raw = [json.loads(x) for x in f if x.strip()]
        self.assertEqual([r["key"] for r in raw], [
            "dl-85d5f43f", "dl-5b3494be", "dl-2f3f97a3", "dl-c5f3785e",
            "dl-40c4ccdd", "dl-e5629aea", "dl-77f6c7db"])
        rows = [{"key": r["key"], "kind": "delegate", "fact": r["text"]}
                for r in raw if "text" in r]
        self.assertEqual(len(rows), 6)
        self.assertEqual(self.m.spec_items(rows, 10), [])
        for r in rows:
            self.assertIsNone(self.m.spec_item(r["key"], r["fact"]), r["key"])
        fixed = rows[0]["fact"] + (" Step 1: do it. Files: a.py."
                                   " Done when: a test passes.")
        spec = {"key": "dl-85d5f43f", "kind": "delegate", "fact": fixed}
        got = self.m.spec_items(rows[1:] + [spec], 10)
        self.assertGreaterEqual(len(got), 1, "0 rows parse")
        self.assertEqual([it["step"] for it in got], ["dl-85d5f43f"])

    def test_not_a_spec(self):
        for fact in ("fix the thing", "[L4] Plan: x. Files: a.py. "
                     "Done when: ok.", "Plan: x. Step 1: y. Files: a.py."):
            self.assertIsNone(self.m.spec_item("k", fact), fact)

    def test_held_key_skipped(self):
        rows = [{"key": "a", "kind": "delegate", "fact": SPEC.format(k="a")},
                {"key": "b", "kind": "delegate", "fact": SPEC.format(k="b")}]
        got = self.m.spec_items(rows, 5, {"a"})
        self.assertEqual([it["step"] for it in got], ["b"])

    def test_tick_posts_spec_without_draft(self):
        d = self.d
        feed = os.path.join(d, "feed.jsonl")
        with open(feed, "w") as f:
            f.write(json.dumps({"key": "dl-abc", "kind": "delegate",
                                "fact": SPEC.format(k="dl-abc")}) + "\n")
        posts = os.path.join(d, "posts")

        def sh(name, body):
            p = os.path.join(d, name)
            with open(p, "w") as f:
                f.write("#!/bin/sh\n" + body + "\n")
            os.chmod(p, 0o755)
            return p
        cards = os.path.join(d, "cards.json")
        with open(cards, "w") as f:
            f.write("[]")
        env = dict(os.environ, PLANNER_CARDS_CMD=f"cat {cards}",
                   PLANNER_FEEDS_CMD=sh("feeds", f"echo {feed}"),
                   PLANNER_COMMENTS_CMD="echo",
                   PLANNER_MAIN_HEAD_CMD="echo 0123abc",
                   PLANNER_DRAFT_CMD=sh("draft", f"touch {d}/drafted; exit 1"),
                   PLANNER_MAIN_LOG_CMD="echo",
                   PLANNER_POST_CMD=sh("post", f'cat "$5" >> {posts}'),
                   PLANNER_CHAIN="0", STATE_DIR=os.path.join(d, "gs"),
                   PLANNER_ROUTER_STATE=os.path.join(d, "none"))
        p = subprocess.run([sys.executable, "-I", START, "--state-dir",
                            os.path.join(d, "st")], env=env,
                           capture_output=True, text=True, timeout=120)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertFalse(os.path.exists(os.path.join(d, "drafted")))
        with open(posts) as f:
            self.assertIn("dl-abc: fix thing dl-abc", f.read())
        with open(os.path.join(d, "st", "planner-ticks.jsonl")) as f:
            row = json.loads(f.read())
        self.assertEqual((row["result"], row["keys"]), ("posted", ["dl-abc"]))
        self.assertNotIn("draft_s", row)
        self.assertEqual(row["spec"], 1)  # #4759


if __name__ == "__main__":
    unittest.main(verbosity=1)
