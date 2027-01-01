"""Tests for modules/runner/start-planner-run (#2266).
Run: python3 -I tests/runner/test_planner_run.py
A fake board, planner and secretary are shell commands set by env."""
import contextlib
import io
import json
from importlib.machinery import SourceFileLoader
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
START = os.path.join(REPO, "modules", "runner", "start-planner-run")

ITEMS = [
    {"step": "B20", "title": "long-term fix", "files": ["tools/a"],
     "problem": "p", "found": "f", "approach": "a", "accept": "test a passes", "bleed": False},
    {"step": "B21", "title": "stop the leak", "files": ["tools/b"],
     "problem": "p", "found": "f", "approach": "a", "accept": "test b passes", "bleed": True},
    {"step": "B22", "title": "has an open card", "files": ["tools/c"],
     "problem": "p", "found": "f", "approach": "a", "accept": "c", "bleed": True},
    {"step": "B23", "title": "already on main", "files": ["tools/d"],
     "problem": "p", "found": "f", "approach": "a", "accept": "d", "bleed": True},
    {"step": "B24", "title": "no acceptance", "files": ["tools/e"]},
    {"step": "B25", "title": "fifth", "files": ["tools/f"], "problem": "p", "found": "f", "approach": "a", "accept": "f"},
    {"step": "B26", "title": "sixth", "files": ["tools/g"], "problem": "p", "found": "f", "approach": "a", "accept": "g"},
]
STARVED = [
    {"number": 1728, "state": "OPEN", "status": "Now", "labels": ["P0"],
     "title": "P0 pipeline"},
    {"number": 2300, "state": "OPEN", "status": "Queued",
     "labels": ["p0-of-1728", "blocked"], "title": "B22: has an open card"},
    {"number": 2301, "state": "OPEN", "status": "Queued",
     "labels": ["p0-of-1728", "manager"], "title": "x"},
]


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.posts = os.path.join(self.d, "posts")
        self.cards = self.write("cards.json", json.dumps(STARVED))
        self.items = self.write("items.json", json.dumps(ITEMS))
        self.log = self.write("log", "Plan B23: already on main (#1)\n")
        post = self.write("post", "#!/bin/sh\n"
                          f"cat \"$5\" >> {self.posts}\necho \"$@\" >> {self.posts}\n")
        os.chmod(post, 0o755)
        # #3577: feed, comment and main-head stubs, so no tick reads live data
        feed = self.write("stub-feed.md", '{"key": "stub-marker"}\n')
        fcmd = self.write("stub-feeds", f"#!/bin/sh\necho {feed}\n")
        os.chmod(fcmd, 0o755)
        cmt = self.write("stub-comment", "\n[comment by x]\nstub-comment\n")
        self.env = dict(os.environ, PLANNER_CARDS_CMD=f"cat {self.cards}",
                        PLANNER_FEEDS_CMD=fcmd,
                        PLANNER_COMMENTS_CMD=f"cat {cmt}",
                        PLANNER_MAIN_HEAD_CMD="echo 0123abc",
                        PLANNER_DRAFT_CMD=f"cat {self.items}",
                        PLANNER_MAIN_LOG_CMD=f"cat {self.log}",
                        PLANNER_POST_CMD=post,
                        PLANNER_CHAIN="0",  # #3507: off; own cases below
                        STATE_DIR=os.path.join(self.d, "gs"),  # #2758
                        PLANNER_ROUTER_STATE=os.path.join(self.d, "no-heartbeat"))

    def write(self, name, text):
        p = os.path.join(self.d, name)
        with open(p, "w") as f:
            f.write(text)
        return p

    def tick(self, *extra):
        return subprocess.run([sys.executable, "-I", START, "--state-dir",
                               os.path.join(self.d, "st"), *extra],
                              env=self.env, capture_output=True, text=True)

    def posted(self):
        return open(self.posts).read() if os.path.exists(self.posts) else ""

    def test_starved_posts_again_next_tick_no_age_skip(self):
        r = self.tick()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("posted 4 item(s) on #1728", r.stdout)
        p = self.posted()
        self.assertIn("--as L4 planner #1728 -F", p)
        self.assertNotIn("no p0-of-1728 card is startable", p)  # #3828
        r2 = self.tick()
        self.assertNotIn("skip: posted", r2.stdout)

    def test_item_without_reasoning_dropped_one_log_line(self):
        """#3828: no approach: not posted, one log line names it."""
        bad = dict(ITEMS[0], step="B77", files=["tools/zz"])
        del bad["approach"]
        self.write("items.json", json.dumps([ITEMS[0], bad]))
        r = self.tick()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout.count("dropped B77"), 1, r.stdout)
        self.assertIn("dropped B77: no approach", r.stdout)
        self.assertNotIn("B77", self.posted())
        self.assertIn("Problem: p", self.posted())

    def stamp(self, age):
        os.makedirs(os.path.join(self.d, "st"), exist_ok=True)
        self.write("st/planner-last-post", str(time.time() - age))

    def test_stamp_30s_old_starts_a_draft(self):
        self.stamp(30)  # #3555: no post-age skip
        r = self.tick()
        self.assertIn("posted 4 item(s) on #1728", r.stdout, r.stderr)
        self.assertNotIn("skip: posted", r.stdout)

    def empty_env(self):
        self.env["PLANNER_MAIN_LOG_CMD"] = "echo " + " ".join(
            f"B{n}" for n in range(20, 27))
        self.env["PLANNER_MAIN_HEAD_CMD"] = "echo abc123"

    def test_no_new_input_after_empty_draft_starts_no_draft(self):
        self.empty_env()
        r1 = self.tick()
        self.assertIn("nothing to post", r1.stdout, r1.stderr)
        r2 = self.tick()
        self.assertEqual(r2.returncode, 0, r2.stderr)
        self.assertIn("no new input since the last empty draft", r2.stdout)
        self.assertEqual(self.posted(), "")
        r3 = self.tick()  # still quiet: the skip row is not the newest draft
        self.assertIn("no new input since the last empty draft", r3.stdout)

    def test_new_main_head_or_delegate_row_starts_a_draft(self):
        self.empty_env()
        self.tick()
        self.env["PLANNER_MAIN_HEAD_CMD"] = "echo def456"
        r = self.tick()
        self.assertNotIn("no new input", r.stdout)
        feeds = self.write("feeds.md", "row dl-1 delegate\n")
        fcmd = self.write("fc", f"#!/bin/sh\necho {feeds}\n")
        os.chmod(fcmd, 0o755)
        self.env["PLANNER_FEEDS_CMD"] = fcmd
        r = self.tick()  # a delegate row was added after the empty row
        self.assertNotIn("no new input", r.stdout)
        self.assertIn("nothing to post", r.stdout)

    def set_feed(self, rows):
        """#3589: the feed collector prints a file of JSON rows."""
        feeds = self.write("feeds-%d.md" % len(os.listdir(self.d)), "".join(
            json.dumps(r, sort_keys=True) + "\n" for r in rows))
        fcmd = self.write("fc-%d" % len(os.listdir(self.d)),
                          f"#!/bin/sh\necho {feeds}\n")
        os.chmod(fcmd, 0o755)
        self.env["PLANNER_FEEDS_CMD"] = fcmd

    def base_rows(self, fails=2, last="err a", secs=3):
        return [
            {"key": "unit-b.service", "kind": "unit", "source": "units",
             "fact": f"failed {fails} times in 24 h; last: {last}"},
            {"key": "feed-error-ci", "kind": "feed-error", "source": "ci",
             "fact": f"TimeoutExpired: timed out after {secs} seconds"},
            {"key": "dl-1", "kind": "delegate", "source": "d",
             "fact": "look at backups"}]

    def empty_then(self, rows2, comment=None, head=None):
        self.empty_env()
        self.set_feed(self.base_rows())
        r1 = self.tick()
        self.assertIn("nothing to post", r1.stdout, r1.stderr)
        self.set_feed(rows2)
        if comment:
            self.env["PLANNER_COMMENTS_CMD"] = "echo '\n[comment by x]\n%s'" % comment
        if head:
            self.env["PLANNER_MAIN_HEAD_CMD"] = "echo " + head
        return self.tick()

    def test_churn_only_feed_change_starts_no_draft(self):
        """#3589 (1): count, 'last:' text and error seconds are not input."""
        r = self.empty_then(self.base_rows(fails=5, last="err b", secs=9))
        self.assertIn("no new input since the last empty draft", r.stdout)
        self.assertEqual(self.posted(), "")

    def test_one_more_delegate_key_starts_a_draft(self):
        rows = self.base_rows() + [{"key": "dl-2", "kind": "delegate",
                                    "source": "d", "fact": "x"}]
        self.assertNotIn("no new input", self.empty_then(rows).stdout)

    def test_delegate_fact_change_starts_a_draft(self):
        rows = self.base_rows()
        rows[2]["fact"] = "look at restores"
        self.assertNotIn("no new input", self.empty_then(rows).stdout)

    def test_one_more_comment_starts_a_draft(self):
        r = self.empty_then(self.base_rows(), comment="a new comment")
        self.assertNotIn("no new input", r.stdout)

    def test_only_main_head_differs_starts_a_draft(self):
        r = self.empty_then(self.base_rows(), head="fff999")
        self.assertNotIn("no new input", r.stdout)

    def test_items_filtered_ordered_capped(self):
        out = self.tick("--dry-run").stdout
        self.assertIn("\n1. ", "\n" + out)
        self.assertLess(out.index("B21"), out.index("B20"))  # bleed first
        for gone in ("B22", "B23", "B24"):  # open card, main, no accept
            self.assertNotIn(gone, out)
        self.assertIn("Files: tools/b", out)
        self.assertIn("Acceptance: test b passes", out)
        self.assertEqual(self.posted(), "")  # dry run posts nothing
        self.assertIn("posted", self.tick().stdout)  # and writes no stamp

    def test_named_matches_whole_step_id(self):
        from importlib.machinery import SourceFileLoader
        mod = SourceFileLoader("spr", START).load_module()
        self.assertFalse(mod.named("B2", ["#9 B21: fix it"]))
        self.assertTrue(mod.named("B2", ["#9 B2: fix it"]))
        self.assertTrue(mod.named("b2", ["Plan B2, part"]))

    def test_startable_card_means_no_post(self):
        cards = STARVED + [{"number": 2302, "state": "OPEN", "status": "Queued",
                            "labels": ["p0-of-1728"], "title": "y"}]
        self.write("cards.json", json.dumps(cards))
        r = self.tick()
        self.assertIn("not starved: startable #2302", r.stdout)
        self.assertEqual(self.posted(), "")

    def test_parent_with_open_sub_card_is_not_startable(self):
        # #2709: same rule as the router (why D): a parent is skipped
        cards = STARVED + [
            {"number": 2302, "state": "OPEN", "status": "Queued",
             "labels": ["p0-of-1728"], "title": "parent"},
            {"number": 2303, "state": "OPEN", "status": "Now",
             "labels": ["manager"], "title": "X (part of #2302)"}]
        self.write("cards.json", json.dumps(cards))
        r = self.tick("--dry-run")
        self.assertNotIn("not starved", r.stdout)
        self.assertIn("Problem: p", r.stdout)  # #3828: no fixed header

    def test_failed_board_shows_stderr_tail(self):
        # #2709: a 30-line traceback keeps its last line, not 200 chars
        tb = self.write("tb", "#!/bin/sh\nfor i in $(seq 29); do "
                        "echo \"  frame $i padding padding\" >&2; done\n"
                        "echo 'ValueError: the real cause' >&2\nexit 1\n")
        os.chmod(tb, 0o755)
        self.env["PLANNER_CARDS_CMD"] = tb
        r = self.tick()
        self.assertEqual(r.returncode, 1)
        self.assertIn("ValueError: the real cause", r.stderr)
        self.assertNotIn("frame 15 ", r.stderr)

    def test_only_now_cards_count_as_starved(self):
        cards = STARVED + [{"number": 2302, "state": "OPEN",
                            "status": "Now", "labels": ["p0-of-1728"],
                            "title": "y"}]
        self.write("cards.json", json.dumps(cards))
        r = self.tick()
        self.assertIn("posted 4 item(s)", r.stdout)

    def test_draft_output_with_prose_is_parsed(self):
        mod = SourceFileLoader("spr2", START).load_module()
        self.assertEqual(mod.parse_items('ok [x] done\n[{"step": "A"}]\n'),
                         ([{"step": "A"}], None))
        env_ = json.dumps({"result": 'x [{"step": "A"}]',
                           "usage": {"input_tokens": 5, "output_tokens": 7}})
        self.assertEqual(mod.parse_items(env_),
                         ([{"step": "A"}], {"in": 5, "out": 7}))
        with self.assertRaises(ValueError):
            mod.parse_items("no list")

    def test_default_draft_is_read_only(self):
        mod = SourceFileLoader("spr3", START).load_module()
        c = mod.default_draft(1728, "/x/feed.md")
        self.assertIn("--tools Read,Grep,Glob", c)
        for bad in ("Bash", "Write", "Edit", "Web"):
            self.assertNotIn(bad, c)

    def test_failed_board_is_an_error_not_a_post(self):
        self.env["PLANNER_CARDS_CMD"] = "false"
        r = self.tick()
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.posted(), "")

    def heartbeat(self, standby, routed, age_s=60, busy=0):
        """#2731: a router heartbeat with `standby` p0-standby workers
        and `busy` running ones (#3526)."""
        ws = {f"w{i}": {"state": "p0-standby"} for i in range(standby)}
        ws.update({f"b{i}": {"state": "running"} for i in range(busy)})
        hb = {"time": int(time.time()) - age_s, "workers": ws,
              "routes": [{"card": n, "worker": "w0", "state": "running"} for n in routed]}
        self.env["PLANNER_ROUTER_STATE"] = self.write("hb.json", json.dumps(hb))

    def queued(self, *nums):
        self.write("cards.json", json.dumps(STARVED + [
            {"number": n, "state": "OPEN", "status": "Queued",
             "labels": ["p0-of-1728"], "title": f"c{n}"} for n in nums]))

    def test_routed_card_is_not_supply(self):
        # #2731: 2 standby workers, one Queued card that has a routes row
        self.queued(2302)
        self.heartbeat(2, [2302])
        r = self.tick("--dry-run")
        self.assertIn("starved: 0 startable, 2 standby + 5 spare, 2 workers + 2 = 7 needed", r.stdout)
        self.assertNotIn("not starved", r.stdout)
        self.assertIn("Problem: p", r.stdout)  # #3828: no fixed header

    def test_enough_unrouted_cards_is_not_starved(self):
        self.queued(*range(2302, 2309))
        self.heartbeat(2, [])
        r = self.tick("--dry-run")
        self.assertIn("not starved: 7 startable, 2 standby + 5 spare, 2 workers + 2 = 7 needed", r.stdout)

    def test_one_short_of_target_is_starved(self):
        self.queued(*range(2302, 2308))
        self.heartbeat(2, [])
        r = self.tick("--dry-run")
        self.assertIn("starved: 6 startable, 2 standby", r.stdout)

    def test_six_cards_for_five_busy_workers_is_starved(self):
        # #3526, decision 0246: floor = max(5 + 2, 0 + 5) = 7
        self.queued(*range(2302, 2308))
        self.heartbeat(0, [], busy=5)
        r = self.tick("--dry-run")
        self.assertIn("starved: 6 startable, 0 standby + 5 spare,"
                      " 5 workers + 2 = 7 needed", r.stdout)
        self.assertNotIn("not starved", r.stdout)

    def test_seven_cards_for_five_busy_workers_is_not_starved(self):
        self.queued(*range(2302, 2309))
        self.heartbeat(0, [], busy=5)
        r = self.tick("--dry-run")
        self.assertIn("not starved: 7 startable", r.stdout)

    def test_old_or_missing_router_state_keeps_old_rule(self):
        self.queued(2302)
        r = self.tick("--dry-run")  # no heartbeat file
        self.assertIn("not starved: startable #2302 (router state missing; old rule)", r.stdout)
        self.heartbeat(2, [2302], age_s=16 * 60)
        r = self.tick("--dry-run")
        self.assertIn("(router state 16 min old; old rule)", r.stdout)

    # ---- #3348
    def rows(self):
        p = os.path.join(self.d, "st", "planner-ticks.jsonl")
        return [json.loads(l) for l in open(p)] if os.path.exists(p) else []

    def test_argv_has_every_flag(self):
        import shlex
        mod = SourceFileLoader("spr4", START).load_module()
        a = shlex.split(mod.default_draft(1728, "/x/feed.md", 4))
        for flag in ("--strict-mcp-config", "--output-format"):
            self.assertIn(flag, a)
        self.assertEqual(a[a.index("--model") + 1], "opus")
        self.assertEqual(a[a.index("--effort") + 1], "max")
        self.assertEqual(a[a.index("--setting-sources") + 1], "")
        self.assertEqual(a[a.index("--output-format") + 1], "json")
        self.assertEqual(a[a.index("--tools") + 1], "Read,Grep,Glob")
        dirs = [a[i + 1] for i, x in enumerate(a) if x == "--add-dir"]
        self.assertEqual(dirs[0], "/x")
        self.assertTrue(dirs[1].endswith("/memory"))
        self.assertIn("at most 4 items", a[2])

    def test_need_items(self):
        mod = SourceFileLoader("spr5", START).load_module()
        self.assertEqual(mod.worker_card.SPLIT_SPARE, 5)  # 0241
        self.assertEqual(mod.need_items(5, 0), 10)
        self.assertEqual(mod.need_items(5, 3), 7)
        self.assertEqual(mod.need_items(9, 0), 10)
        self.assertEqual(mod.need_items(0, 3, 5), 4)  # #3526: 5 + 2 - 3
        self.assertEqual(mod.MAX_ITEMS, 10)
        many = [{"step": f"Z{i}", "title": "t", "files": ["f"], "problem": "p", "found": "f", "approach": "a", "accept": "a"}
                for i in range(12)]
        self.assertEqual(len(mod.pick(many, [], [])), 10)
        self.assertEqual(mod.WINDOW_S, 300)  # #3526

    def test_adopt_kept_only_for_feed_card(self):
        items = [{"step": "K1", "adopt": 2300}, {"step": "K2", "adopt": 99999,
                 "title": "t", "files": ["f"], "problem": "p", "found": "f", "approach": "a", "accept": "a"}]
        self.write("items.json", json.dumps(items))
        r = self.tick()
        self.assertIn("dropped adopt 99999", r.stdout)
        p = self.posted()
        self.assertIn("Adopt: #2300 (key K1)", p)
        self.assertNotIn("#99999", p)
        self.assertEqual(self.rows()[-1]["adopted"], [2300])

    def test_pain_goes_only_to_pains_file(self):
        items = [{"step": "P1", "pain": "worker idle 3h", "title": "t",
                  "files": ["f"], "problem": "p", "found": "f", "approach": "a", "accept": "a"}]
        self.write("items.json", json.dumps(items))
        r = self.tick()
        self.assertNotIn("worker idle", self.posted())
        pains = open(os.path.join(self.d, "st", "planner-pains.jsonl")).read()
        self.assertIn("worker idle 3h", pains)
        self.assertEqual(self.rows()[-1]["result"], "empty")

    def test_scanner_hit_means_no_post_and_pii_row(self):
        self.env["PLANNER_SCAN_CMD"] = "false"
        r = self.tick()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.posted(), "")
        self.assertEqual([x["result"] for x in self.rows()], ["pii"])
        self.assertFalse(os.path.exists(os.path.join(self.d, "st", "planner-last-post")))

    def test_each_path_writes_exactly_one_row(self):
        self.tick()                      # posted
        self.tick()                      # skip (window)
        self.write("cards.json", json.dumps(STARVED + [
            {"number": 2302, "state": "OPEN", "status": "Queued",
             "labels": ["p0-of-1728"], "title": "y"}]))
        self.tick()                      # not-starved
        self.env["PLANNER_CARDS_CMD"] = "false"
        self.assertEqual(self.tick().returncode, 1)   # error
        res = [x["result"] for x in self.rows()]
        self.assertEqual(res, ["posted", "empty", "not-starved", "error"])
        base = {"t", "result", "why", "keys", "adopted", "tokens", "spec"}  # #4759: spec on every row
        for x in self.rows():  # #3546: draft_s only where a draft ran
            ran = x["result"] == "posted"
            extra = ({"draft_s", "input"} if ran or x["result"] == "empty" else set())
            if ran:  # #4039: ask and s per item only where items posted
                extra |= {"ask", "item_s"}
            elif x["result"] == "empty":
                extra |= {"ask"}
            self.assertEqual(set(x), base | extra)
        self.assertEqual(self.rows()[0]["keys"], ["B21", "B20", "B25", "B26"])

    def test_dry_run_writes_no_row(self):
        self.tick("--dry-run")
        self.assertEqual(self.rows(), [])

    def test_feed_file_has_cards_feeds_and_comments(self):
        rows = self.write("rows.jsonl", '{"key": "card-77"}\n')
        feeds = self.write("feeds", "#!/bin/sh\necho " + rows + "\n")
        os.chmod(feeds, 0o755)
        self.env["PLANNER_FEEDS_CMD"] = feeds
        cm = "\n".join(f"\n[comment by x]\nc{i}" for i in range(50))
        self.env["PLANNER_COMMENTS_CMD"] = f"printf %s '{cm}'"
        r = self.tick()
        self.assertIn("feeds: ok", r.stdout)
        f = open(os.path.join(self.d, "st", "planner-feed.md")).read()
        self.assertIn("card #2300", f)
        self.assertIn('"key": "card-77"', f)
        self.assertNotIn(rows, f)   # rows, not the path
        self.assertIn("c49", f)
        self.assertNotIn("\nc9\n", f)   # only the newest 40 stay
        self.assertNotIn("holds the feed file", self.posted())  # #3360

    def feed(self):
        return open(os.path.join(self.d, "st", "planner-feed.md")).read()

    def test_setup_env_alone_gives_fixed_feed_and_input_key(self):
        """#3577: only the setUp stubs: same marker row, comment, key."""
        self.tick()
        self.tick()
        f = self.feed()
        self.assertIn('"key": "stub-marker"', f)
        self.assertIn("stub-comment", f)
        keys = [r.get("input") for r in self.rows()]
        self.assertEqual(len(keys), 2)
        self.assertTrue(keys[0])
        self.assertEqual(keys[0], keys[1])

    def test_feed_lists_only_open_queued_or_now_cards(self):
        # Card NR (#3357, #1728)
        self.write("cards.json", json.dumps(STARVED + [
            {"number": 2400, "state": "OPEN", "status": "Verify",
             "labels": [], "title": "v"},
            {"number": 2401, "state": "CLOSED", "status": "Queued",
             "labels": [], "title": "c"}]))
        self.tick()
        f = self.feed()
        self.assertIn("card #2300 [OPEN/Queued]", f)
        self.assertNotIn("card #2400", f)
        self.assertNotIn("card #2401", f)

    def test_long_comment_is_cut_to_2000_chars(self):
        big = self.write("big.txt", "\n[comment by x]\n" + "a" * 5000)
        self.env["PLANNER_COMMENTS_CMD"] = "cat " + big
        self.tick()
        f = self.feed()
        self.assertIn("a" * 1980 + " [cut", f)
        self.assertNotIn("a" * 2001, f)

    def test_feed_stays_under_cap_and_keeps_newest(self):
        mod = SourceFileLoader("spr7", START).load_module()
        cm = "".join(f"\n[comment by x]\nc{i:02d} " + "b" * 4000
                     for i in range(60))
        big = self.write("big.txt", cm)
        self.env["PLANNER_COMMENTS_CMD"] = "cat " + big
        self.env["PLANNER_FEEDS_CMD"] = "/nonexistent/feeds"
        mod.COMMENTS_KEPT = 60
        mod.FEED_MAX_BYTES = 50000
        path = os.path.join(self.d, "f.md")
        with mock.patch.dict(os.environ, self.env):
            mod.write_feed(path, STARVED, 1728, 0)
        f = open(path).read()
        self.assertLessEqual(len(f.encode()), 50000)
        self.assertIn("c59 ", f)
        self.assertNotIn("c00 ", f)
        r = self.tick()
        self.assertRegex(r.stdout, r"feed: [0-9]+ bytes")
        self.assertLessEqual(len(self.feed().encode()), 150000)

    def test_feed_cuts_delegate_rows_over_cap(self):
        """#4476: 300 kB of delegate rows end under the cap; every key
        stays, a priority user row stays whole, cut rows are on file."""
        mod = SourceFileLoader("spr4476", START).load_module()
        rows = [{"key": f"dl-{i:03d}", "kind": "delegate", "source": "d",
                 "fact": f"t{i:03d} " + "x" * 3000} for i in range(100)]
        rows[5]["priority"] = "user"
        self.set_feed(rows)
        self.env["PLANNER_COMMENTS_CMD"] = "true"
        path = os.path.join(self.d, "f.md")
        out = io.StringIO()
        with mock.patch.dict(os.environ, self.env), \
                contextlib.redirect_stdout(out):
            mod.write_feed(path, STARVED, 1728, 0)
        f = open(path).read()
        self.assertLessEqual(len(f.encode()), mod.FEED_MAX_BYTES)
        for r in rows:
            self.assertIn(f'"key": "{r["key"]}"', f)
        self.assertIn(json.dumps(rows[5], sort_keys=True), f)
        self.assertIn("dl-000", open(path + ".cut.jsonl").read())
        self.assertRegex(out.getvalue(),
                         r"cut [0-9]+ delegate rows, [0-9]+ -> [0-9]+")

    def test_missing_feeds_cmd_logs_none_and_goes_on(self):
        self.env["PLANNER_FEEDS_CMD"] = "/nonexistent/collect-planner-feeds"
        r = self.tick()
        self.assertIn("feeds: none", r.stdout)
        self.assertIn("posted", r.stdout)

    def chain_env(self):
        """#3507: the board stays starved after the post; the draft
        prints list 1 on its first call, list 2 on its second."""
        a = self.write("a.json", json.dumps(ITEMS[:2]))
        b = self.write("b.json", json.dumps(
            [ITEMS[1], dict(ITEMS[5], step="B30", title="thirty")]))
        n = os.path.join(self.d, "n")
        sh = self.write("draft", "#!/bin/sh\n"
                        f"if [ -e {n} ]; then cat {b}; else touch {n};"
                        f" cat {a}; fi\n")
        os.chmod(sh, 0o755)
        self.env.update(PLANNER_CHAIN="1", PLANNER_DRAFT_CMD=sh)

    def test_second_draft_starts_after_post_and_skips_posted_keys(self):
        self.chain_env()
        r = self.tick()
        self.assertEqual(r.returncode, 0, r.stderr)
        rows = self.rows()
        self.assertEqual([x["result"] for x in rows], ["posted", "posted"])
        self.assertEqual(rows[0]["keys"], ["B21", "B20"])
        self.assertEqual(rows[1]["keys"], ["B30"])  # B21 not twice
        p = self.posted()
        self.assertEqual(p.count("B21"), 1)
        self.assertEqual(p.count("B30"), 1)
        self.assertEqual(p.count("Files: tools/b"), 1)  # no line twice
        self.assertIn("second draft", r.stdout)

    def test_draft_timeout_leaves_headroom_under_runtime_max(self):
        mod = SourceFileLoader("spr6", START).load_module()
        job = open(os.path.join(REPO, "modules", "clock", "user-jobs-fast.d",
                                "planner-run")).read()
        import re
        mx = int(re.search(r"RuntimeMaxSec=(\d+)", job).group(1))
        self.assertGreaterEqual(mx - mod.DRAFT_TIMEOUT_S, 60)


if __name__ == "__main__":
    unittest.main()
