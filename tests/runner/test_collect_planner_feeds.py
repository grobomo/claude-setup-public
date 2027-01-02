"""Tests for modules/runner/collect-planner-feeds (#3346, card NJ of
#1728). Run: python3 -I tests/runner/test_collect_planner_feeds.py
Each source is a fake command set by env (cat of a fixture file)."""
import datetime
import json
import os
import shutil
import subprocess
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
FEEDS = os.path.join(REPO, "modules", "runner", "collect-planner-feeds")
DELEGATE = os.path.join(REPO, "tools", "delegate")


def iso(ago_h):
    t = datetime.datetime.now(datetime.timezone.utc) \
        - datetime.timedelta(hours=ago_h)
    return t.strftime("%Y-%m-%dT%H:%M:%SZ")


def card(n, status="Queued", labels=(), state="OPEN"):
    return {"number": n, "state": state, "status": status,
            "labels": list(labels), "title": "card %d" % n}


CARDS = [card(10), card(11, labels=["p0-of-1728"]),
         card(12, labels=["blocked"]), card(13, labels=["manager"]),
         card(14, status="Waiting on user"), card(15, status="Pending approval"),
         card(16, status="Verify"), card(17, state="CLOSED"), card(18, "Now"),
         card(19, labels=["manager", "role:ux"]),
         card(20, labels=["manager", "role:ux", "blocked"])]
PLAN = "# Master\n### 6.1 Hub (R3)\ntext\n### 6.4 Pain (R6)\n"
UNITS = ("backup.service: Failed with result 'exit-code'.\n"
         "other line\n"
         "backup.service: Failed with result 'exit-code'.\n"
         "clock-x.service: Failed with result 'timeout'.\n")
PAIN = "would raise ci-failing (exit 1)\nok foo\n"
CI = [{"headSha": "aaaa1111", "conclusion": "failure", "workflowName": "tests",
       "databaseId": 1, "createdAt": iso(1)},
      {"headSha": "aaaa1111", "conclusion": "success", "workflowName": "lint",
       "databaseId": 2, "createdAt": iso(1)},
      {"headSha": "bbbb2222", "conclusion": "failure", "workflowName": "lint",
       "databaseId": 3, "createdAt": iso(5)}]


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.state = os.path.join(self.d, "s")
        self.pstate = os.path.join(self.d, "p")
        self.env = dict(os.environ, STATE_DIR=self.state,
                        PLANNER_STATE_DIR=self.pstate,
                        HOME=os.path.join(self.d, "home"))
        for name, text in (("PLAN", PLAN), ("CARDS", json.dumps(CARDS)),
                           ("UNITS", UNITS), ("PAIN", PAIN),
                           ("CI", json.dumps(CI))):
            self.env["PLANNER_FEED_%s_CMD" % name] = "cat " + self.write(name, text)
        self.env["PLANNER_FEED_CASES_CMD"] = "cat " + self.write(
            "CASES", json.dumps({"cases": []}))
        self.titles([])
        self.mainlog("")
        # Never the real journal (#3958); tests set their own lookup.
        self.env["PLANNER_FEED_UNITFAIL_CMD"] = "true"
        self.env["PLANNER_FEED_SPLITLOG_CMD"] = "true"  # not the journal
        self.env["PLANNER_FEED_COUNT_FROM"] = "0"  # #4687: no re-offer cut
        # Never the real master log (#3597).
        self.mlog = os.path.join(self.d, "mlog")
        self.env["MASTER_LOG_DIR"] = self.mlog

    def write(self, name, text):
        p = os.path.join(self.d, name)
        with open(p, "w") as f:
            f.write(text)
        return p

    def mainlog(self, text):
        self.env["PLANNER_FEED_MAINLOG_CMD"] = "cat " + self.write(
            "MAINLOG", text)

    def titles(self, rows):
        self.env["PLANNER_FEED_TITLES_CMD"] = "cat " + self.write(
            "TITLES", json.dumps(rows))

    def feed(self):
        p = subprocess.run([FEEDS, "--state-dir", self.state], env=self.env,
                           capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, p.stderr)
        path = p.stdout.strip()
        with open(os.path.join(self.state, "planner-feed.path")) as f:
            self.assertEqual(f.read().strip(), path)
        self.assertEqual(os.path.dirname(path),
                         os.path.join(self.state, "kept-output"))
        with open(path) as f:
            rows = [json.loads(l) for l in f]
        for r in rows:
            self.assertEqual(set(r) - {"priority", "t"},
                             {"key", "kind", "fact", "source", "card"})
        return rows

    def keys(self):
        return sorted(r["key"] for r in self.feed())

    def dl_rows(self, *rows):
        os.makedirs(self.state, exist_ok=True)
        with open(os.path.join(self.state, "delegate.jsonl"), "w") as f:
            for r in rows:
                f.write(json.dumps(r) + "\n")

    def test_delegate_priority_user_carried_3868(self):
        self.dl_rows({"key": "dl-aaaaaaaa", "text": "do a thing",
                      "priority": "user"},
                     {"key": "dl-bbbbbbbb", "text": "do b thing"})
        got = {r["key"]: r.get("priority") for r in self.feed()}
        self.assertEqual(got.get("dl-aaaaaaaa"), "user")
        self.assertIsNone(got.get("dl-bbbbbbbb"))

    def test_delegate_row_carries_t_4797(self):
        self.dl_rows({"key": "dl-aaaaaaaa", "text": "a", "t": 1234,
                      "priority": "user"},
                     {"key": "dl-bbbbbbbb", "text": "b"})
        got = {r["key"]: r.get("t") for r in self.feed()}
        self.assertEqual(got.get("dl-aaaaaaaa"), 1234)
        self.assertIsNone(got.get("dl-bbbbbbbb"))

    def test_delegate_done_row_drops_key(self):
        self.dl_rows({"key": "dl-aaaaaaaa", "text": "do a thing"},
                     {"key": "dl-aaaaaaaa", "done": True})
        self.assertNotIn("dl-aaaaaaaa", self.keys())

    def test_delegate_text_after_done_returns(self):
        self.dl_rows({"key": "dl-aaaaaaaa", "text": "do a thing"},
                     {"key": "dl-aaaaaaaa", "done": True},
                     {"key": "dl-aaaaaaaa", "text": "do a thing"})
        self.assertIn("dl-aaaaaaaa", self.keys())

    def test_delegate_key_in_card_title(self):
        self.dl_rows({"key": "dl-bbbbbbbb", "text": "do b"},
                     {"key": "dl-cccccccc", "text": "do c"})
        cards = CARDS + [dict(card(30, "Verify"), title="dl-bbbbbbbb: x")]
        self.env["PLANNER_FEED_CARDS_CMD"] = "cat " + self.write(
            "C2", json.dumps(cards))
        k = self.keys()
        self.assertNotIn("dl-bbbbbbbb", k)
        self.assertIn("dl-cccccccc", k)

    def why_cards(self, body):
        cards = CARDS + [dict(card(32, state="CLOSED"), body=body)]
        self.env["PLANNER_FEED_CARDS_CMD"] = "cat " + self.write(
            "CW", json.dumps(cards))

    def test_why_line_in_closed_card_body_drops_key(self):
        self.dl_rows({"key": "dl-0000abcd", "text": "x"})
        self.ticks({"result": "posted", "keys": ["dl-0000abcd"]},
                   {"result": "posted", "keys": ["dl-0000abcd"]})
        self.why_cards("Plan.\nWhy: planner draft dl-0000abcd")
        self.assertEqual([k for k in self.keys() if "0000abcd" in k], [])

    def nobody(self, bodies):
        """Real cards-json shape (no body field) plus a fake per-card
        read: BODIES maps card number -> text (#4031)."""
        cards = CARDS + [card(n, state="CLOSED") for n in bodies]
        self.env["PLANNER_FEED_CARDS_CMD"] = "cat " + self.write(
            "CN", json.dumps(cards))
        self.write("why.json", json.dumps({str(n): t for n, t in
                                           bodies.items()}))
        sh = self.write("why.py", "import json,sys\n"
            "d=json.load(open(sys.argv[1]))\n"
            "n=sys.argv[2]\n"
            "sys.exit(1) if n not in d else print(d[n])\n")
        self.env["PLANNER_FEED_WHY_CMD"] = "python3 %s %s" % (
            sh, os.path.join(self.d, "why.json"))
        self.dl_rows({"key": "dl-58c6f9fc", "text": "x"},
                     {"key": "dl-544e6924", "text": "y"})
        self.ticks({"result": "posted", "keys": ["dl-58c6f9fc", "dl-544e6924"]},
                   {"result": "posted", "keys": ["dl-58c6f9fc", "dl-544e6924"]})

    def test_why_lookup_plain_form_when_no_body_4031(self):
        self.nobody({40: "Plan\nWhy: planner draft dl-58c6f9fc"})
        k = self.keys()
        self.assertFalse([x for x in k if "58c6f9fc" in x], k)

    def test_why_lookup_step_form_when_no_body_4031(self):
        self.nobody({41: "Plan\nWhy: planner draft STEP 2 (dl-544e6924)"})
        k = self.keys()
        self.assertFalse([x for x in k if "544e6924" in x], k)

    def test_old_empty_cache_entry_read_once_more_4768(self):
        self.nobody({40: "x. Why: planner draft dl-58c6f9fc. Undo: y"})
        os.makedirs(self.state, exist_ok=True)
        cp = os.path.join(self.state, "why-cache.json")
        with open(cp, "w") as f:
            json.dump({"40": []}, f)  # written by the old parser
        k = self.keys()
        self.assertFalse([x for x in k if "58c6f9fc" in x], k)
        with open(cp) as f:
            self.assertEqual(json.load(f)["40"], ["dl-58c6f9fc"])

    def test_new_empty_cache_entry_not_read_again_4768(self):
        self.nobody({40: "no why here"})
        self.keys()
        log = os.path.join(self.d, "reads.txt")
        sh = self.write("log.py", "import sys\n"
                        "open(sys.argv[1],'a').write(sys.argv[2]+'\\n')\n")
        self.env["PLANNER_FEED_WHY_CMD"] = "python3 %s %s" % (sh, log)
        self.keys()
        with open(log) as f:
            self.assertNotIn("40", f.read().split())

    def test_why_lookup_failure_logs_and_goes_on_4031(self):
        self.nobody({})
        self.env["PLANNER_FEED_WHY_CMD"] = "false"
        self.env["PLANNER_FEED_CARDS_CMD"] = "cat " + self.write(
            "CN2", json.dumps(CARDS))
        p = subprocess.run([FEEDS, "--state-dir", self.state],
                           capture_output=True, text=True, env=self.env)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("cards: why lookup skipped", p.stderr)

    def test_key_in_other_body_text_keeps_row(self):
        self.dl_rows({"key": "dl-0000abcd", "text": "x"})
        self.why_cards("see dl-0000abcd for more")
        self.assertIn("dl-0000abcd", self.keys())

    def test_delegate_key_in_main_subject_dropped(self):
        self.dl_rows({"key": "dl-aaaa1111", "text": "a"},
                     {"key": "dl-bbbb2222", "text": "b"})
        self.mainlog("dl-aaaa1111: Router split: log left-out items"
                     " (#9001)\n")
        k = self.keys()
        self.assertNotIn("dl-aaaa1111", k)
        self.assertIn("dl-bbbb2222", k)

    def test_main_built_key_stays_out_next_run_4113(self):
        self.dl_rows({"key": "dl-aaaa1111", "text": "a"},
                     {"key": "dl-bbbb2222", "text": "b"})
        self.mainlog("dl-aaaa1111: built (#9001)\n")
        self.assertNotIn("dl-aaaa1111", self.keys())
        with open(os.path.join(self.pstate, "built-keys.txt")) as f:
            self.assertEqual(f.read(), "dl-aaaa1111 main\n")
        self.mainlog("")  # the commit fell out of the 300 window
        k = self.keys()
        self.assertNotIn("dl-aaaa1111", k)
        self.assertIn("dl-bbbb2222", k)

    def pains(self, *rows):
        os.makedirs(self.pstate, exist_ok=True)
        with open(os.path.join(self.pstate, "planner-pains.jsonl"), "w") as f:
            f.write("not json\n")
            for r in rows:
                f.write(json.dumps(r) + "\n")

    def test_pains_row_on_main_with_file_line_is_built_4379(self):
        self.two_dl()
        self.pains({"t": 1, "key": "dl-aaaa1111",
                    "pain": "already on main at tools/x.py:12"},
                   {"t": 2, "key": "dl-bbbb2222",
                    "pain": "no code yet, see tools/y.py"})
        k = self.keys()
        self.assertNotIn("dl-aaaa1111", k)
        self.assertIn("dl-bbbb2222", k)
        with open(os.path.join(self.pstate, "built-keys.txt")) as f:
            self.assertEqual(f.read(), "dl-aaaa1111 pains\n")
        self.pains()  # row gone: the built file keeps it out
        self.assertNotIn("dl-aaaa1111", self.keys())

    def test_why_line_trailing_period_drops_key_4113(self):
        self.dl_rows({"key": "dl-0000abcd", "text": "x"})
        self.why_cards("Plan.\nWhy: planner draft dl-0000abcd.")
        self.assertNotIn("dl-0000abcd", self.keys())
        with open(os.path.join(self.pstate, "built-keys.txt")) as f:
            self.assertEqual(f.read(), "dl-0000abcd why\n")

    def ticks(self, *rows):
        self.ticks_in(self.pstate, *rows)

    def ticks_in(self, folder, *rows):
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, "planner-ticks.jsonl"), "w") as f:
            f.write("not json\n")
            for r in rows:
                f.write(json.dumps(r) + "\n")
        # #4790: a split read every post and logged an outcome per key
        # (self.unread: no split read them)
        self.outcomes = "" if getattr(self, "unread", False) else "".join(
            "%s h u[1]: split #5 claude3: plan item %s not filed: x\n" % (
                time.strftime("%Y-%m-%dT%H:%M:%S%z", time.localtime(
                    (r.get("t") or time.time()) + 60)), k)
            for r in rows if r.get("result") == "posted"
            for k in r.get("keys", ()))
        self.splitlog()

    def splitlog(self, extra=""):
        """Journal lookup: the outcome lines of the ticks, then EXTRA."""
        self.env["PLANNER_FEED_SPLITLOG_CMD"] = "cat " + self.write(
            "OUTLOG", getattr(self, "outcomes", "") + extra)

    def two_dl(self):
        self.dl_rows({"key": "dl-aaaa1111", "text": "a"},
                     {"key": "dl-bbbb2222", "text": "b"})

    def two_posts(self):
        self.dl_rows({"key": "dl-aaaa1111", "text": "a"})
        self.ticks({"result": "posted", "keys": ["dl-aaaa1111"]},
                   {"result": "posted", "keys": ["dl-aaaa1111"]})

    def test_fd_named_by_title_no_rows(self):
        self.two_posts()
        cards = CARDS + [dict(card(30, "Verify"), title="dl-aaaa1111: x")]
        self.env["PLANNER_FEED_CARDS_CMD"] = "cat " + self.write(
            "C2", json.dumps(cards))
        k = self.keys()
        self.assertNotIn("dl-aaaa1111", k)
        self.assertNotIn("feed-dropped-dl-aaaa1111", k)

    def test_fd_named_by_main_subject_no_rows(self):
        self.two_posts()
        self.mainlog("dl-aaaa1111: built it (#9001)\n")
        k = self.keys()
        self.assertNotIn("dl-aaaa1111", k)
        self.assertNotIn("feed-dropped-dl-aaaa1111", k)

    def test_fd_unnamed_keeps_feed_dropped(self):
        self.two_posts()
        self.assertEqual([k for k in self.keys() if "aaaa1111" in k],
                         ["feed-dropped-dl-aaaa1111"])

    def test_delegate_posted_key_left_out(self):
        self.two_dl()
        self.ticks({"result": "posted", "keys": ["dl-aaaa1111"]})
        k = self.keys()
        self.assertNotIn("dl-aaaa1111", k)
        self.assertIn("dl-bbbb2222", k)

    def test_split_skipped_key_returns_when_pr_closes_3979(self):
        self.dl_rows({"key": "dl-aaaa0009", "text": "x"})
        old = int(time.time() - 7200)
        self.ticks(*({"t": old, "result": "posted",
                      "keys": ["dl-aaaa0009"]},) * 2)
        self.splitlog("split #5: overlap with an open PR, skipped: "
                      "dl-aaaa0009: Plan x: a.py (PR 77)\n")
        for state, want in (("OPEN", False), ("MERGED", True)):
            self.env["PLANNER_FEED_PRSTATE_CMD"] = "sh " + self.write(
                "ST", "echo '%s'\n" % json.dumps({"state": state}))
            rows = self.feed()
            self.assertEqual("dl-aaaa0009" in [r["key"] for r in rows],
                             want, state)
            self.assertEqual([r for r in rows
                              if r["kind"] == "feed-dropped"], [])

    def test_split_skip_reader_takes_short_iso_lines_4687(self):
        # journalctl -o short-iso puts a timestamp and host before the
        # message; the overlap reader must still see key and PR number.
        self.dl_rows({"key": "dl-aaaa0012", "text": "x"})
        old = int(time.time() - 7200)
        self.ticks(*({"t": old, "result": "posted",
                      "keys": ["dl-aaaa0012"]},) * 2)
        self.splitlog("2026-12-31T10:00:00+0000 host u[1]: split #5 "
                      "claude3: overlap with an open PR, skipped: "
                      "Title x: a.py (PR 78) [draft dl-aaaa0012]\n")
        self.env["PLANNER_FEED_PRSTATE_CMD"] = "sh " + self.write(
            "ST2", "echo '%s'\n" % json.dumps({"state": "OPEN"}))
        rows = self.feed()
        self.assertNotIn("dl-aaaa0012", [r["key"] for r in rows])
        self.assertEqual([r for r in rows
                          if r["kind"] == "feed-dropped"], [])

    def test_post_no_split_read_does_not_count_4790(self):
        # two posts; a split logged an outcome only between them (read the first)
        now = time.time()
        self.dl_rows({"key": "dl-aaaa0010", "text": "x"})
        self.unread = True
        self.ticks(*({"t": int(now - a), "result": "posted",
                      "keys": ["dl-aaaa0010"]} for a in (9000, 8000)))
        self.splitlog("%s h u[1]: split #5 claude3: plan item dl-aaaa0010 "
                      "not filed: left out by the split run\n"
                      % time.strftime("%Y-%m-%dT%H:%M:%S%z",
                                      time.localtime(now - 8500)))
        rows = self.feed()
        self.assertEqual([r for r in rows if r["kind"] == "feed-dropped"
                          ], [], "one post read, one not: 1x")
        self.assertIn("dl-aaaa0010", [r["key"] for r in rows])

    def test_two_plans_before_one_split_not_dropped_4790(self):
        # the split read only the newer Plan: the key of the older Plan
        # has two posts and no outcome line, so it is not dropped
        now = time.time()
        self.dl_rows({"key": "dl-aaaa0013", "text": "x"},
                     {"key": "dl-aaaa0014", "text": "y"})
        self.unread = True
        self.ticks({"t": int(now - 9000), "result": "posted",
                    "keys": ["dl-aaaa0013"]},
                   {"t": int(now - 8000), "result": "posted",
                    "keys": ["dl-aaaa0013", "dl-aaaa0014"]},
                   {"t": int(now - 7000), "result": "posted",
                    "keys": ["dl-aaaa0014"]})
        self.splitlog("%s h u[1]: split #5 claude3: plan item dl-aaaa0014 "
                      "filed #99\n" % time.strftime(
                          "%Y-%m-%dT%H:%M:%S%z", time.localtime(now - 6900)))
        rows = self.feed()
        self.assertEqual([r["key"] for r in rows
                          if r["kind"] == "feed-dropped"],
                         ["feed-dropped-dl-aaaa0014"], "read twice: dropped")
        self.assertIn("dl-aaaa0013", [r["key"] for r in rows])

    def test_posts_before_reoffer_cut_do_not_count_4687(self):
        self.two_posts()
        self.env["PLANNER_FEED_COUNT_FROM"] = str(time.time() + 3600)
        k = self.keys()
        self.assertIn("dl-aaaa1111", k)
        self.assertNotIn("feed-dropped-dl-aaaa1111", k)

    def test_posted_hold_3751(self):
        now = time.time()
        self.dl_rows(*({"key": k, "text": k} for k in
                       ("dl-aaaa0001", "dl-aaaa0002", "dl-aaaa0003",
                        "dl-aaaa0004")))
        cards = CARDS + [dict(card(31, "Verify"), title="dl-aaaa0003: x")]
        self.env["PLANNER_FEED_CARDS_CMD"] = "cat " + self.write(
            "C3", json.dumps(cards))
        self.ticks(*({"t": int(now - a), "result": "posted", "keys": [k]}
                     for k, a in (("dl-aaaa0001", 600),
                                  ("dl-aaaa0002", 3660),
                                  ("dl-aaaa0003", 3660),
                                  ("dl-aaaa0004", 3660),
                                  ("dl-aaaa0004", 3700))))
        rows = self.feed()
        k = [r["key"] for r in rows]
        self.assertNotIn("dl-aaaa0001", k)
        self.assertIn("dl-aaaa0002", k)
        self.assertNotIn("dl-aaaa0003", k)
        self.assertNotIn("dl-aaaa0004", k)
        dropped = [r["fact"] for r in rows if r["kind"] == "feed-dropped"]
        self.assertEqual(dropped,
                         ["feed-dropped dl-aaaa0004: posted 2x, no card"])
        self.env["PLANNER_POSTED_HOLD_S"] = "7200"
        self.assertNotIn("dl-aaaa0002", self.keys())
        with open(FEEDS) as f:
            self.assertIn("PLANNER_POSTED_HOLD_S", f.read().split('"""')[1])

    def stub(self):
        log = os.path.join(self.d, "sec.log")
        sec = self.write("sec", "#!/bin/sh\nprintf '%s\\n' \"$*\" >> "
                         + log + "\n")
        os.chmod(sec, 0o755)
        self.env["SECRETARY"] = sec
        return lambda: ([c for c in open(log).read().split("add-local")[1:]]
                        if os.path.exists(log) else [])

    def test_dropped_key_tells_secretary_once_3947(self):
        calls = self.stub()
        self.dl_rows({"key": "dl-aaaa1111", "text": "full text here"},
                     {"key": "dl-bbbb2222", "text": "one post"},
                     {"key": "dl-cccc3333", "text": "named"})
        cards = CARDS + [dict(card(32, "Verify"), title="dl-cccc3333: x")]
        self.env["PLANNER_FEED_CARDS_CMD"] = "cat " + self.write(
            "C4", json.dumps(cards))
        two = lambda k: {"result": "posted", "keys": [k]}
        self.ticks(two("dl-aaaa1111"), two("dl-aaaa1111"), two("dl-bbbb2222"),
                   two("dl-cccc3333"), two("dl-cccc3333"))
        self.feed()
        c = calls()
        self.assertEqual(len(c), 1, c)
        self.assertIn("dl-aaaa1111", c[0])
        self.assertIn("full text here", c[0])
        self.feed()
        self.assertEqual(len(calls()), 1)

    def test_ticks_only_in_state_dir_do_not_count(self):
        self.two_dl()
        self.ticks_in(self.state, {"result": "posted",
                                   "keys": ["dl-aaaa1111"]})
        self.assertIn("dl-aaaa1111", self.keys())

    def test_planner_state_dir_separate_from_state_dir(self):
        self.two_dl()
        self.ticks_in(self.pstate, {"result": "posted",
                                    "keys": ["dl-aaaa1111"]})
        self.assertFalse(os.path.exists(
            os.path.join(self.state, "planner-ticks.jsonl")))
        k = self.keys()
        self.assertNotIn("dl-aaaa1111", k)
        self.assertIn("dl-bbbb2222", k)

    def test_planner_state_dir_unset_uses_home_default(self):
        self.two_dl()
        del self.env["PLANNER_STATE_DIR"]
        self.ticks_in(os.path.join(self.d, "home", ".local", "state",
                                   "planner-run"),
                      {"result": "posted", "keys": ["dl-aaaa1111"]})
        k = self.keys()
        self.assertNotIn("dl-aaaa1111", k)
        self.assertIn("dl-bbbb2222", k)

    def test_delegate_error_tick_keeps_both(self):
        self.two_dl()
        self.ticks({"result": "error", "keys": ["dl-aaaa1111"]})
        k = self.keys()
        self.assertIn("dl-aaaa1111", k)
        self.assertIn("dl-bbbb2222", k)

    def test_delegate_no_ticks_file_keeps_both(self):
        self.two_dl()
        k = self.keys()
        self.assertIn("dl-aaaa1111", k)
        self.assertIn("dl-bbbb2222", k)

    def test_usage_names_posted_rule(self):
        with open(FEEDS) as f:
            doc = f.read().split('"""')[1]
        self.assertIn("planner-ticks.jsonl", doc)
        self.assertIn("PLANNER_STATE_DIR", doc)
        self.assertIn('result "posted"', doc)

    def test_delegate_longer_key_in_main_subject_keeps_row(self):
        self.dl_rows({"key": "dl-aaaa1111", "text": "a"})
        self.mainlog("dl-aaaa11112: other (#9002)\n")
        self.assertIn("dl-aaaa1111", self.keys())

    def test_mainlog_failure_keeps_rows_one_error(self):
        self.dl_rows({"key": "dl-aaaa1111", "text": "a"},
                     {"key": "dl-bbbb2222", "text": "b"})
        self.env["PLANNER_FEED_MAINLOG_CMD"] = "false"
        rows = self.feed()
        k = [r["key"] for r in rows]
        self.assertIn("dl-aaaa1111", k)
        self.assertIn("dl-bbbb2222", k)
        errs = [r for r in rows if r["kind"] == "feed-error"
                and "main log" in r["fact"]]
        self.assertEqual(len(errs), 1)

    def test_mainlog_default_command(self):
        src = open(FEEDS).read()
        self.assertIn('"git log origin/main -n 300 --format=%s"', src)

    def test_delegate_longer_key_in_title_keeps_row(self):
        self.dl_rows({"key": "dl-bbbbbbbb", "text": "do b"})
        cards = CARDS + [dict(card(30), title="dl-bbbbbbbb-a: x")]
        self.env["PLANNER_FEED_CARDS_CMD"] = "cat " + self.write(
            "C2", json.dumps(cards))
        self.assertIn("dl-bbbbbbbb", self.keys())

    def test_stable_keys_each_source(self):
        subprocess.run([DELEGATE, "look at backups", "--draft"], env=self.env, check=True,
                       capture_output=True)
        subprocess.run([DELEGATE, "look at backups", "--draft"], env=self.env, check=True,
                       capture_output=True)
        want = sorted(["plan-6.1", "plan-6.4", "card-10", "card-19",
                       "unit-backup.service", "unit-clock-x.service",
                       "pain-ci-failing", "ci-tests",
                       "dl-4282a8a2"])
        self.assertEqual(self.keys(), want)
        self.assertEqual(self.keys(), want)  # same input, same keys
        facts = {r["key"]: r["fact"] for r in self.feed()}
        self.assertIn("2 times", facts["unit-backup.service"])

    def unitlog(self, body):
        """Fake journal: a shell script, the unit name is its $1."""
        sh = self.write("unitlog.sh", body)
        self.env["PLANNER_FEED_UNITLOG_CMD"] = "sh " + sh

    def facts(self):
        return {r["key"]: r["fact"] for r in self.feed()}

    def mlog_lines(self, name, *recs):
        os.makedirs(self.mlog, exist_ok=True)
        with open(os.path.join(self.mlog, name), "w") as f:
            for r in recs:
                f.write(json.dumps(dict({"ts": "t", "part": "jobs",
                                         "kind": "job.failed", "level": 2},
                                        **r)) + "\n")

    def mlog_units(self, unit, log):
        self.env["PLANNER_FEED_UNITS_CMD"] = "cat " + self.write(
            "UNITS", "%s: Failed with result 'exit-code'.\n" % unit)
        self.unitlog(log)
        return self.facts()["unit-" + unit]

    INFO_ONLY = "echo 'started step'\necho 'SKIP hook-denials: no source'\n"

    def test_master_log_reason_when_no_failed_run(self):
        new = "pain-restarts: " + "y" * 300
        self.mlog_lines("master.jsonl",
                        {"subject": "pain-restarts", "msg": "old reason"},
                        {"subject": "other", "msg": "not this"},
                        {"subject": "pain-restarts", "msg": new},
                        {"subject": "pain-restarts", "level": 1,
                         "msg": "level 1 is not a failure"})
        fact = self.mlog_units("pain-restarts-pass.service", self.INFO_ONLY)
        self.assertTrue(fact.endswith("; last: " + new[:200]), fact)
        self.assertNotIn("SKIP", fact)

    def test_master_log_subject_clock_run(self):
        self.mlog_lines("master.jsonl",
                        {"subject": "board-follow", "msg": "gh 502"})
        fact = self.mlog_units("clock-board-follow-run.service",
                               self.INFO_ONLY)
        self.assertTrue(fact.endswith("; last: gh 502"), fact)

    def test_master_log_rotated_file_and_newest_wins(self):
        self.mlog_lines("master.jsonl.1",
                        {"subject": "pain-restarts", "msg": "rotated"})
        fact = self.mlog_units("pain-restarts-pass.service", self.INFO_ONLY)
        self.assertTrue(fact.endswith("; last: rotated"), fact)
        self.mlog_lines("master.jsonl",
                        {"subject": "pain-restarts", "msg": "current"})
        fact = self.mlog_units("pain-restarts-pass.service", self.INFO_ONLY)
        self.assertTrue(fact.endswith("; last: current"), fact)

    def test_journal_failed_run_beats_master_log(self):
        self.mlog_lines("master.jsonl",
                        {"subject": "pain-restarts", "msg": "mlog"})
        fact = self.mlog_units(
            "pain-restarts-pass.service",
            "echo 'pain-restarts: step failed: X'\n"
            "echo \"$1: Failed with result 'exit-code'.\"\n")
        self.assertIn("; last: pain-restarts: step failed: X", fact)
        self.assertNotIn("mlog", fact)

    def test_no_master_log_row_as_before(self):
        fact = self.mlog_units("pain-restarts-pass.service", self.INFO_ONLY)
        self.assertTrue(fact.endswith("; last: SKIP hook-denials: no source"),
                        fact)

    def test_unit_last_error_line(self):
        self.unitlog('case "$1" in\n backup.service) printf "old err\\n'
                     'newest err\\nbackup.service: Failed with result '
                     'x\\n";;\n clock-x.service) echo "' + "z" * 300
                     + '";;\nesac\n')
        f = self.facts()
        self.assertTrue(f["unit-backup.service"].partition("; result:")[0].endswith("2 times in 24 h; last: newest err"), f)
        self.assertEqual(f["unit-clock-x.service"].split("last: ")[1],
                         "z" * 200)

    def argv_fact(self, tail):
        argv = ("Command '['claude', '-p', 'PROMPTMARK " + "x" * 600
                + "']' ")
        txt = self.write("argv.txt", "start-planner-run: " + argv
                         + tail + "\n")
        self.unitlog("cat " + txt + "\n")
        return self.facts()["unit-backup.service"]

    def test_argv_cut_timeout(self):
        """#3591: the prompt argv never reaches the feed."""
        fact = self.argv_fact("timed out after 1500 seconds")
        self.assertIn("timed out after 1500 seconds", fact)
        self.assertNotIn("PROMPTMARK", fact)

    def test_argv_cut_exit_status(self):
        fact = self.argv_fact("returned non-zero exit status 3.")
        self.assertIn("returned non-zero exit status 3", fact)
        self.assertNotIn("PROMPTMARK", fact)

    def test_default_unitlog_reads_job_error_not_p_err(self):
        """#3400: no -p err; the job's own newest line wins."""
        bindir = os.path.join(self.d, "bin")
        os.mkdir(bindir)
        fake = os.path.join(bindir, "journalctl")
        with open(fake, "w") as f:
            f.write("#!/bin/sh\n"
                    'case " $* " in *" -p err "*) exit 0;; esac\n'
                    'case "$*" in *u.service) '
                    "echo 'pain-restarts: step failed: X'\n"
                    "echo 'would raise y (exit 1)'\n"
                    "echo 'u.service: Main process exited, code=exited,"
                    " status=1/FAILURE'\n"
                    "echo 'u.service: Failed with result x';;\n"
                    "*lone.service) echo 'Failed to start u.service - d';;\n"
                    "esac\n")
        os.chmod(fake, 0o755)
        self.env["PATH"] = bindir + os.pathsep + self.env["PATH"]
        self.env.pop("PLANNER_FEED_UNITLOG_CMD", None)
        self.env["PLANNER_FEED_UNITS_CMD"] = "cat " + self.write(
            "U2", "u.service: Failed with result 'x'.\n"
                  "lone.service: Failed with result 'x'.\n")
        f = self.facts()
        self.assertTrue(f["unit-u.service"].partition("; result:")[0].endswith("; last: pain-restarts: step failed: X"), f)
        self.assertTrue(f["unit-lone.service"].partition("; result:")[0].endswith("; last: Failed to start u.service - d"), f)

    def test_failure_line_beats_newer_info_line(self):
        """#3418: an info echo after the failure does not hide it."""
        self.unitlog("echo 'pain-restarts: step failed: X'\n"
                     "echo 'fresh unread-attachment'\n")
        f = self.facts()
        self.assertTrue(f["unit-backup.service"].partition("; result:")[0].endswith("; last: pain-restarts: step failed: X"), f)

    def test_last_line_from_failed_run_not_newer_run(self):
        """#3429: a newer run's line is not the failure's."""
        self.unitlog("echo 'pain-restarts: step failed: X'\n"
                     "echo 'u.service: Failed with result exit-code'\n"
                     "echo 'fresh ci-failing'\n")
        f = self.facts()
        self.assertTrue(f["unit-backup.service"].partition("; result:")[0].endswith("; last: pain-restarts: step failed: X"), f)

    def fake_journalctl(self, body):
        """Fake journalctl first on PATH, default UNITLOG cmd; it
        keeps only the last N lines for '-n N' (#3455)."""
        bindir = os.path.join(self.d, "bin")
        os.makedirs(bindir, exist_ok=True)
        log = self.write("u.log", body)
        fake = os.path.join(bindir, "journalctl")
        with open(fake, "w") as f:
            f.write("#!/bin/sh\nn=100000\n"
                    'while [ $# -gt 0 ]; do [ "$1" = -n ] && n=$2;'
                    " shift; done\n"
                    "tail -n \"$n\" " + log + "\n")
        os.chmod(fake, 0o755)
        self.env["PATH"] = bindir + os.pathsep + self.env["PATH"]
        self.env.pop("PLANNER_FEED_UNITLOG_CMD", None)
        self.env["PLANNER_FEED_UNITS_CMD"] = "cat " + self.write(
            "U3", "u.service: Failed with result 'x'.\n")
        return self.facts()["unit-u.service"]

    def test_default_journal_failed_run_then_60_newer_lines(self):
        """#3455: 60 newer-run lines do not hide the failure."""
        newer = "".join("newer run line %d\n" % i for i in range(59))
        fact = self.fake_journalctl(
            "pain-restarts: step failed: X\n"
            "u.service: Failed with result exit-code\n"
            + newer + "fresh ci-failing\n")
        self.assertTrue(fact.partition("; result:")[0].endswith("; last: pain-restarts: step failed: X"), fact)

    def argv_fact(self, tail):
        line = ("start-planner-run: Command '['claude', '-p', 'PROMPTMARK "
                + "x" * 600 + "']' " + tail)
        return self.fake_journalctl(
            line + "\nu.service: Failed with result exit-code\n")

    def test_argv_cut_timed_out(self):
        """#3590: the prompt in a subprocess argv stays out of the fact."""
        fact = self.argv_fact("timed out after 1500 seconds")
        self.assertIn("timed out after 1500 seconds", fact)
        self.assertNotIn("PROMPTMARK", fact)

    def test_argv_cut_non_zero_exit(self):
        fact = self.argv_fact("returned non-zero exit status 3.")
        self.assertIn("returned non-zero exit status 3", fact)
        self.assertNotIn("PROMPTMARK", fact)

    def test_timed_out_line_beats_older_fresh_echo(self):
        """#3455: a detector timeout is the failure, not the echo."""
        to = "run-pain-detectors: session-overrun timed out after 10s"
        fact = self.fake_journalctl(
            "fresh ci-failing\n" + to + "\n"
            "u.service: Failed with result exit-code\n")
        self.assertTrue(fact.partition("; result:")[0].endswith("; last: " + to), fact)

    def test_runtime_limit_beats_filled_line(self):
        """#3502: 'filled NAME' is info; the time limit is the failure."""
        tl = "x.service: Service reached runtime time limit. Stopping."
        self.unitlog("echo 'filled ci-failing'\n"
                     "echo '%s'\n" % tl)
        f = self.facts()
        self.assertTrue(f["unit-backup.service"].partition("; result:")[0].endswith("; last: " + tl), f)

    def test_fresh_line_is_not_the_failure(self):
        """#3515: 'fresh NAME' matches 'fail' but is info."""
        f1 = "pain-restarts: step failed: X"
        self.unitlog("echo '%s'\necho 'fresh ci-failing'\n" % f1)
        self.assertTrue(self.facts()["unit-backup.service"].partition("; result:")[0].endswith("; last: " + f1))
        f2 = "run-pain-detectors: unknown tool-crash: no input yet (x)"
        self.unitlog("echo 'fresh ci-failing'\necho '%s'\n" % f2)
        self.assertTrue(self.facts()["unit-backup.service"].partition("; result:")[0].endswith("; last: " + f2))

    def test_quoted_line_is_not_the_failure(self):
        """#3502: a '>' quoted line is skipped."""
        self.unitlog("echo 'route: gh timed out'\n"
                     "echo '> - **Mutation:** y was caught, "
                     "with FAIL - z'\n")
        f = self.facts()
        self.assertTrue(f["unit-backup.service"].partition("; result:")[0].endswith("; last: route: gh timed out"), f)

    def test_two_failed_runs_use_the_newest(self):
        self.unitlog("echo 'err old'\n"
                     "echo 'u.service: Failed with result a'\n"
                     "echo 'err new'\n"
                     "echo 'u.service: Failed with result b'\n")
        self.assertTrue(self.facts()["unit-backup.service"].partition("; result:")[0].endswith("; last: err new"))

    def test_only_info_lines_keeps_newest(self):
        self.unitlog("echo 'older info'\necho 'fresh unread-attachment'\n")
        f = self.facts()
        self.assertTrue(f["unit-backup.service"].partition("; result:")[0].endswith("; last: fresh unread-attachment"), f)

    def test_result_word_after_info_lines(self):
        """#3541 (1): only info lines, then the result line."""
        self.unitlog("echo 'info a'\n"
                     "echo 'x.service: Failed with result signal'\n")
        f = self.facts()["unit-backup.service"]
        self.assertTrue(f.endswith("; result: signal"), f)

    def test_result_word_with_error_line(self):
        """#3541 (2): error line and result word both in the fact."""
        self.unitlog("echo 'pain-restarts: step failed: X'\n"
                     "echo \"u.service: Failed with result "
                     "'exit-code'.\"\n")
        f = self.facts()["unit-backup.service"]
        self.assertTrue(f.endswith(
            "; last: pain-restarts: step failed: X"
            "; result: exit-code"), f)

    def test_no_result_line_no_result_part(self):
        """#3541 (3): no 'Failed with result' line, no result part."""
        self.unitlog("echo 'pain-restarts: step failed: X'\n")
        self.assertNotIn("result:", self.facts()["unit-backup.service"])

    NEWER_OK = ("echo 'Started x.service - X.'\n"
                "echo 'Finished x.service - X.'\n")

    def unitfail(self, body):
        self.env["PLANNER_FEED_UNITFAIL_CMD"] = "sh " + self.write(
            "unitfail.sh", body)

    def test_lookup_reads_newest_failed_run_3958(self):
        """Window has only newer ok runs: the lookup gives the reason."""
        self.unitlog(self.NEWER_OK)
        self.unitfail("echo 'ERROR: boom'\n"
                      "echo \"x.service: Failed with result "
                      "'exit-code'.\"\n")
        f = self.facts()["unit-backup.service"]
        self.assertTrue(f.endswith("; last: ERROR: boom; result: "
                                   "exit-code"), f)

    def test_lookup_finds_nothing_keeps_count_3958(self):
        self.unitlog(self.NEWER_OK)
        self.unitfail("exit 0\n")
        self.assertEqual(self.facts()["unit-backup.service"],
                         "backup.service failed 2 times in 24 h")

    def test_systemd_lines_never_last_3958(self):
        self.unitlog("echo 'Finished x.service - X.'\n"
                     "echo 'x.service: Deactivated successfully.'\n")
        self.unitfail("exit 1\n")
        self.assertNotIn("last:", self.facts()["unit-backup.service"])

    def test_unit_without_error_line_keeps_fact(self):
        self.unitlog('echo "u: Failed with result y"\n')
        f = self.facts()
        self.assertEqual(f["unit-backup.service"],
                         "backup.service failed 2 times in 24 h"
                         "; result: y")
        self.unitlog("exit 1\n")
        self.assertNotIn("last:", self.facts()["unit-backup.service"])

    def test_slow_journal_stays_in_deadline(self):
        self.unitlog("sleep 30\n")
        t0 = time.monotonic()
        f = self.facts()
        self.assertLess(time.monotonic() - t0, 50)
        self.assertEqual(f["unit-backup.service"],
                         "backup.service failed 2 times in 24 h")

    def test_slow_units_and_pain_leave_time_for_ci_titles(self):
        """#3381: 12 failed units, a 30 s journal and a 30 s pain pass
        still leave time for ci and titles under the 50 s deadline."""
        units = "".join("u%02d.service: Failed with result 'x'.\n" % i
                        for i in range(12))
        self.env["PLANNER_FEED_UNITS_CMD"] = "cat " + self.write("U12", units)
        self.unitlog("sleep 30\n")
        self.env["PLANNER_FEED_PAIN_CMD"] = "sleep 30"
        self.titles([{"title": "Fix unit-u03.service", "createdAt": iso(2)}])
        t0 = time.monotonic()
        rows = self.feed()
        self.assertLess(time.monotonic() - t0, 50)
        keys = [r["key"] for r in rows]
        pain = [r["fact"] for r in rows if r["key"] == "feed-error-pain"]
        self.assertIn("Timeout", "".join(pain))  # cut at PAIN_S, not 30 s
        self.assertIn("ci-tests", keys)
        self.assertNotIn("unit-u03.service", keys)
        self.assertIn("unit-u04.service", keys)
        self.assertNotIn("feed-error-ci", keys)
        self.assertNotIn("feed-error-titles", keys)

    def test_drops_held_cards(self):
        cards = [k for k in self.keys() if k.startswith("card-")]
        self.assertEqual(cards, ["card-10", "card-19"])

    def test_manager_step_card_row(self):
        step = "Manager step from PR 9: x"
        cs = [dict(card(9, labels=["manager"]), title=step, body="b" * 500),
              dict(card(30, labels=["manager"]), title="Other", body="z"),
              dict(card(31, labels=["manager", "blocked"]), title=step)]
        self.env["PLANNER_FEED_CARDS_CMD"] = "cat " + self.write(
            "CARDS2", json.dumps(cs))
        rows = [r for r in self.feed() if r["card"] in (9, 30, 31)]
        self.assertEqual([r["key"] for r in rows], ["manager-step-9"])
        self.assertEqual(rows[0]["kind"], "manager-step")
        self.assertEqual(rows[0]["fact"], step + " | " + "b" * 300)

    def test_cooldown_2h_dropped_25h_back(self):
        self.titles([{"title": "Fix unit-backup.service flaps",
                      "createdAt": iso(2)}])
        self.assertNotIn("unit-backup.service", self.keys())
        self.assertIn("unit-clock-x.service", self.keys())
        self.titles([{"title": "Fix unit-backup.service flaps",
                      "createdAt": iso(25)}])
        self.assertIn("unit-backup.service", self.keys())

    def test_cooldown_whole_key(self):
        self.titles([{"title": "plan-6.10 work", "createdAt": iso(1)}])
        self.assertIn("plan-6.1", self.keys())

    def test_failing_source_gives_error_row_rc0(self):
        self.env["PLANNER_FEED_CI_CMD"] = "false"
        rows = self.feed()
        err = [r for r in rows if r["kind"] == "feed-error"]
        self.assertEqual([r["key"] for r in err], ["feed-error-ci"])
        self.assertIn("plan-6.1", [r["key"] for r in rows])

    def pain_cmd(self, rc, out, err=""):
        sh = self.write("pain.sh", "echo '%s'\necho '%s' >&2\nexit %d\n"
                        % (out, err, rc))
        self.env["PLANNER_FEED_PAIN_CMD"] = "sh " + sh

    def test_pain_exit1_keeps_would_raise_rows(self):
        self.pain_cmd(1, "would raise idle-with-work (exit 2)",
                      "run-pain-detectors: skip session-overrun: "
                      "session-overrun stale (older than 120s)")
        rows = self.feed()
        self.assertIn("pain-idle-with-work", [r["key"] for r in rows])
        err = [r for r in rows if r["key"] == "feed-error-pain"]
        self.assertEqual(len(err), 1)
        self.assertIn("session-overrun", err[0]["fact"])

    def test_pain_exit2_gives_only_error_row(self):
        self.pain_cmd(2, "would raise idle-with-work (exit 2)", "boom")
        keys = self.keys()
        self.assertIn("feed-error-pain", keys)
        self.assertNotIn("pain-idle-with-work", keys)

    def test_bad_json_is_feed_error(self):
        self.env["PLANNER_FEED_CARDS_CMD"] = "cat " + self.write("x", "{not")
        self.assertIn("feed-error-cards", self.keys())

    def test_open_case_only(self):
        cases = {"cases": [
            {"id": "c-1", "kind": "disk", "state": "open", "text": "x"},
            {"id": "c-2", "kind": "disk", "state": "closed", "text": "y"}]}
        self.env["PLANNER_FEED_CASES_CMD"] = "cat " + self.write(
            "CASES2", json.dumps(cases))
        rows = [r for r in self.feed() if r["key"].startswith("case-c-")]
        self.assertEqual([r["key"] for r in rows], ["case-c-1"])
        self.assertIn("disk", rows[0]["fact"])
        self.assertIn("open", rows[0]["fact"])

    def test_malformed_case_is_skipped_not_fatal(self):
        cs = [{"id": "g-1", "kind": "disk", "state": "open", "text": "x",
               "opened_at": 5},
              {"kind": "disk", "state": "open", "text": "no id"},
              {"id": "n-1", "kind": "disk", "state": "open", "text": "n",
               "opened_at": None}]
        self.env["PLANNER_FEED_CASES_CMD"] = "cat " + self.write(
            "CASES5", json.dumps({"cases": cs}))
        p = subprocess.run([FEEDS, "--state-dir", self.state], env=self.env,
                           capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("cases: skipped case (", p.stderr)
        keys = self.keys()
        self.assertEqual(sorted(k for k in keys if k.startswith("case-g-")
                                or k.startswith("case-n-")
                                or k == "case-None"),
                         ["case-g-1", "case-n-1"])
        self.assertIn("plan-6.1", keys)

    def test_case_cap_per_kind(self):
        cs = [{"id": "j%02d" % i, "kind": "job.failed", "state": "open",
               "text": "t", "opened_at": i} for i in range(30)]
        cs += [{"id": "b%d" % i, "kind": "bad_post", "state": "open",
                "text": "t", "opened_at": i} for i in range(2)]
        cs.append({"id": "z", "kind": "job.failed", "state": "closed",
                   "text": "t", "opened_at": 99})
        self.env["PLANNER_FEED_CASES_CMD"] = "cat " + self.write(
            "CASES4", json.dumps({"cases": cs}))
        rows = {r["key"]: r for r in self.feed()
                if r["key"].startswith("case-")
                }
        self.assertEqual(sorted(rows), sorted(
            ["case-j29", "case-j28", "case-j27", "case-kind-job.failed",
             "case-b0", "case-b1"]))
        fact = rows["case-kind-job.failed"]["fact"]
        self.assertIn("27", fact)
        for i in range(27):
            self.assertIn("j%02d" % i, fact)

    def test_card_row_fact_is_empty(self):
        rows = {r["key"]: r for r in self.feed()}
        self.assertEqual(rows["card-10"]["fact"], "")
        self.assertEqual(rows["card-10"]["card"], 10)

    def test_cases_failure_is_skipped_not_error(self):
        self.env["PLANNER_FEED_CASES_CMD"] = "false"
        p = subprocess.run([FEEDS, "--state-dir", self.state], env=self.env,
                           capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("cases: skipped", p.stderr)
        keys = self.keys()
        self.assertIn("plan-6.1", keys)
        self.assertNotIn("feed-error-cases", keys)

    def test_no_hub_is_skipped(self):
        del self.env["PLANNER_FEED_CASES_CMD"]
        self.env.update(HUB_SOCKET=os.path.join(self.d, "none.sock"),
                        HUB_AGENT_TOKEN="ab")
        p = subprocess.run([FEEDS, "--state-dir", self.state], env=self.env,
                           capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("cases: skipped", p.stderr)

    def test_planner_unit_defaults(self):
        """#3364: cwd /, default ci, titles and pain commands, a gh that
        fails outside a git repo: no feed-error rows."""
        bin_ = os.path.join(self.d, "bin")
        os.mkdir(bin_)
        log = os.path.join(self.d, "gh.log")
        gh = os.path.join(bin_, "gh")
        with open(gh, "w") as f:
            f.write("#!/bin/sh\necho \"$*\" >> %s\n"
                    "git rev-parse --git-dir >/dev/null 2>&1 || exit 1\n"
                    "echo '[]'\n" % log)
        os.chmod(gh, 0o755)
        sensors = os.path.join(self.d, "sensors")
        os.mkdir(sensors)
        for k in ("CI", "TITLES", "PAIN"):
            del self.env["PLANNER_FEED_%s_CMD" % k]
        self.env.pop("PAIN_INPUTS_DIR", None)
        self.env.update(PATH=bin_ + os.pathsep + self.env["PATH"],
                        PAIN_SENSOR_DIR=sensors, REPO="owner/board",
                        BOARD_CONFIG=os.path.join(self.d, "none.env"))
        t0 = time.monotonic()
        p = subprocess.run([FEEDS, "--state-dir", self.state], env=self.env,
                           cwd="/", capture_output=True, text=True,
                           timeout=60)
        self.assertLess(time.monotonic() - t0, 60)
        self.assertEqual(p.returncode, 0, p.stderr)
        with open(p.stdout.strip()) as f:
            rows = [json.loads(l) for l in f]
        errs = [r for r in rows if r["kind"] == "feed-error"]
        self.assertEqual(errs, [])
        with open(log) as f:
            calls = f.read()
        self.assertIn("run list", calls)
        self.assertIn("issue list", calls)
        self.assertIn("-R owner/board", calls)

    def test_case_fact_keeps_200_chars(self):
        text = "x" * 150 + "TAIL" + "y" * 100
        self.env["PLANNER_FEED_CASES_CMD"] = "cat " + self.write(
            "CASES3", json.dumps({"cases": [
                {"id": "c-9", "kind": "k", "state": "open", "text": text}]}))
        fact = [r for r in self.feed() if r["key"] == "case-c-9"][0]["fact"]
        self.assertIn("TAIL", fact)
        self.assertNotIn("y" * 100, fact)

    def test_usage(self):
        p = subprocess.run([FEEDS, "--help"], capture_output=True, text=True)
        self.assertIn("--state-dir", p.stdout)
        with open(FEEDS) as f:
            head = f.read(400)
        self.assertIn("card NJ", head)
        self.assertIn("#1728", head)


if __name__ == "__main__":
    unittest.main()
