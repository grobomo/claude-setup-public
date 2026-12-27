#!/usr/bin/env python3
"""Tests for modules/ingest/verify.py and follow.py (#1803). Run: python3 -I tests/ingest/test_verify_follow.py
Uses the hub stub and an in-process board reader (no gh). Env INGEST_DIR: a mutated copy."""
import atexit
import contextlib
import io
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
ING = os.environ.get("INGEST_DIR") or os.path.join(ROOT, "modules", "ingest")
sys.path.insert(0, ING)
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
import follow  # noqa: E402
import hubclient  # noqa: E402
import verify  # noqa: E402

os.environ["HUB_AGENT_TOKEN"] = "0a0b0c"  # the account token the clients send (#2686)
T0 = "2026-12-21T10:00:00Z"
# the switch is read from a temp state dir, never the live one (#3028); absent = old
STATE_DIR = tempfile.mkdtemp()
os.environ["CUTOVER_STATE"] = STATE_DIR
atexit.register(shutil.rmtree, STATE_DIR, True)


def card(n, labels=("P1",), u="2026-12-21T09:00:00Z", state="open", title=None):
    return follow.card_of({"number": n, "title": title or "card %d" % n, "state": state,
                           "labels": [{"name": x} for x in labels], "updated_at": u,
                           "created_at": "2026-12-20T00:00:00Z", "column": "Queued", "pr": None})


class T(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp()
        cls.sock = os.path.join(cls.tmp, "hub.sock")
        cls.proc = subprocess.Popen([sys.executable, os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py"),
                                     "--socket", cls.sock, "--test-mode"])
        for _ in range(100):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(cls.sock)
                s.close()
                break
            except OSError:
                threading.Event().wait(0.1)

    @classmethod
    def tearDownClass(cls):
        cls.proc.kill()
        cls.proc.wait()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def setUp(self):
        hubclient.call(self.sock, "POST", "/_test/reset", {})
        self.lines = []

    def verify(self, board, since=None):
        return verify.verify(self.sock, "R", since, reader=lambda r: board, log=self.lines.append)

    def test_clean_import_has_zero_mismatches(self):
        b = [card(1), card(2, ("P0", "manager")), card(3, state="closed")]
        follow.apply(self.sock, b)
        self.assertEqual(self.verify(b), [])
        self.assertIn("board_open=2 hub_open=2 mismatches=0", self.lines)

    def test_seeded_label_drift_is_reported_with_its_field(self):
        follow.apply(self.sock, [card(1, ("P1",))])
        found = self.verify([card(1, ("P1", "blocked"))])
        self.assertEqual(found, [(1, "labels", ["P1", "blocked"], ["P1"])])
        self.assertIn("MISMATCH #1 labels: board=['P1', 'blocked'] hub=['P1']", self.lines)

    def test_missing_either_way_and_title_priority(self):
        follow.apply(self.sock, [card(1), card(2)])
        found = self.verify([card(1, ("P0",), title="new"), card(3)])
        self.assertEqual(sorted((n, k) for n, k, _, _ in found),
                         [(1, "labels"), (1, "priority"), (1, "title"), (2, "present"), (3, "present")])

    def test_changed_since_is_listed_and_reread(self):
        follow.apply(self.sock, [card(1)])
        self.verify([card(1, ("P2",), u="2026-12-21T10:01:00Z")], since=T0)
        self.assertTrue(any(x.startswith("CHANGED-SINCE #1") for x in self.lines), self.lines)

    def test_catchup_uses_updated_at_and_closes(self):
        follow.apply(self.sock, [card(1), card(2)])
        board = [card(1, ("P1", "blocked"), u="2026-12-21T10:02:00Z"), card(2, state="closed", u="2026-12-21T10:03:00Z")]
        self.assertEqual(follow.catchup(self.sock, "R", T0, reader=lambda r, s: board, log=self.lines.append), 2)
        self.assertEqual(self.verify([board[0]]), [])

    def test_catchup_stops_at_five_passes_and_fails_loudly(self):
        tick = iter(range(100))
        churn = lambda r, s: [card(1, ("P1", "x%d" % next(tick)), u="2026-12-21T10:05:00Z")]
        with self.assertRaises(follow.Churn) as e:
            follow.catchup(self.sock, "R", T0, reader=churn, log=self.lines.append)
        self.assertIn("after 5 catch-up passes", str(e.exception))
        self.assertEqual(len(self.lines), 5)

    def test_follow_tick_advances_watermark(self):
        st = os.path.join(self.tmp, "follow.state")
        with open(st, "w") as f:
            f.write(T0 + "\n")
        follow.follow(self.sock, "R", st, reader=lambda r, s: [card(7, u="2026-12-21T11:00:00Z")])
        self.assertEqual(open(st).read().strip(), "2026-12-21T11:00:00Z")
        self.assertEqual(self.verify([card(7, u="2026-12-21T11:00:00Z")]), [])

    # --- #2687: the one reader gives the real column (fake gh + fake board on PATH) ---
    def fake_tools(self, issues, cols):
        d = tempfile.mkdtemp(dir=self.tmp)
        iss, brd = os.path.join(d, "issues.json"), os.path.join(d, "cards.json")
        with open(iss, "w") as f:
            json.dump(issues, f)
        with open(brd, "w") as f:
            json.dump([{"number": n, "status": c} for n, c in cols.items()], f)
        gh = os.path.join(d, "gh")
        with open(gh, "w") as f:
            f.write("#!/bin/sh\ncat %s\n" % iss)
        os.chmod(gh, 0o755)
        bd = os.path.join(d, "board")
        with open(bd, "w") as f:
            f.write("#!/bin/sh\ncat %s\n" % brd)
        os.chmod(bd, 0o755)
        old = os.environ["PATH"]
        os.environ["PATH"] = d + ":" + old
        self.addCleanup(os.environ.__setitem__, "PATH", old)
        return bd

    def raw(self, n, u, labels=("P1",)):
        return {"number": n, "title": "card %d" % n, "state": "open", "updated_at": u,
                "created_at": "2026-12-20T00:00:00Z", "labels": [{"name": x} for x in labels]}

    def hub_col(self, n):
        return follow.hub_view(self.sock)[n]["column"]

    def test_read_board_has_column_and_none_when_absent(self):
        bd = self.fake_tools([self.raw(1, "2026-12-21T09:00:00Z"), self.raw(2, "2026-12-21T09:00:00Z")], {1: "Now"})
        got = {c["number"]: c["column"] for c in follow.read_board("R", None, bd)}
        self.assertEqual(got, {1: "Now", 2: None})

    def tick(self, bd, st):
        follow.follow(self.sock, "R", st, board_cmd=bd)

    def test_changed_card_still_in_now_keeps_now_after_tick(self):
        bd = self.fake_tools([self.raw(1, "2026-12-21T09:00:00Z")], {1: "Now"})
        follow.apply(self.sock, follow.read_board("R", None, bd))
        bd = self.fake_tools([self.raw(1, "2026-12-21T11:00:00Z", ("P0",))], {1: "Now"})
        st = os.path.join(self.tmp, "st1")
        with open(st, "w") as f:
            f.write(T0 + "\n")
        self.tick(bd, st)
        v = follow.hub_view(self.sock)[1]
        self.assertEqual((v["column"], v["priority"]), ("Now", "P0"))

    def test_card_moved_now_to_verify_journals_verify(self):
        bd = self.fake_tools([self.raw(1, "2026-12-21T09:00:00Z")], {1: "Now"})
        follow.apply(self.sock, follow.read_board("R", None, bd))
        bd = self.fake_tools([self.raw(1, "2026-12-21T11:00:00Z")], {1: "Verify"})
        st = os.path.join(self.tmp, "st2")
        with open(st, "w") as f:
            f.write(T0 + "\n")
        self.tick(bd, st)
        self.assertEqual(self.hub_col(1), "Verify")

    def test_verify_no_diff_right_after_clean_import(self):
        bd = self.fake_tools([self.raw(1, "2026-12-21T09:00:00Z"), self.raw(2, "2026-12-21T09:00:00Z")], {1: "Now", 2: "Queued"})
        follow.apply(self.sock, follow.read_board("R", None, bd))
        self.assertEqual(verify.verify(self.sock, "R", T0, reader=lambda r: follow.read_board(r, None, bd),
                                       log=self.lines.append), [])

    # --- #3028: builds new: the hub owns column and labels ---
    def set_builds(self, v):
        d = os.path.join(os.environ["CUTOVER_STATE"], "cutover")
        os.makedirs(d, exist_ok=True)
        p = os.path.join(d, "builds")
        with open(p, "w") as f:
            f.write(v + "\n")
        self.addCleanup(lambda: os.path.exists(p) and os.remove(p))

    def moved_tick(self, builds):
        bd = self.fake_tools([self.raw(1, "2026-12-21T09:00:00Z")], {1: "Now"})
        follow.apply(self.sock, follow.read_board("R", None, bd))
        self.set_builds(builds)
        bd = self.fake_tools([self.raw(1, "2026-12-21T11:00:00Z", ("P1", "extra"))], {1: "Verify"})
        st = os.path.join(self.tmp, "st3028-" + builds)
        with open(st, "w") as f:
            f.write(T0 + "\n")
        self.tick(bd, st)
        return follow.hub_view(self.sock)[1]

    def test_builds_old_follower_records_column_and_labels(self):
        v = self.moved_tick("old")
        self.assertEqual((v["column"], v["labels"]), ("Verify", ["P1", "extra"]))

    def test_builds_new_follower_skips_column_and_labels(self):
        v = self.moved_tick("new")
        self.assertEqual((v["column"], v["labels"]), ("Now", ["P1"]))

    def test_builds_new_still_imports_a_new_card_whole_and_takes_title(self):
        self.set_builds("new")
        bd = self.fake_tools([self.raw(5, "2026-12-21T09:00:00Z")], {5: "Queued"})
        follow.apply(self.sock, follow.read_board("R", None, bd))
        self.assertEqual(self.hub_col(5), "Queued")
        c = self.raw(5, "2026-12-21T11:00:00Z")
        c["title"] = "renamed"
        follow.apply(self.sock, [follow.card_of(dict(c, column="Done"))])
        v = follow.hub_view(self.sock)[5]
        self.assertEqual((v["title"], v["column"]), ("renamed", "Queued"))

    def test_new_card_hold_follows_builds(self):
        for n, b in ((7, "old"), (8, "shadow"), (9, "new")):
            self.set_builds(b)
            follow.apply(self.sock, [card(n)])
            os.remove(os.path.join(STATE_DIR, "cutover", "builds"))
        h = {t["payload"]["board_card"]: t.get("hold")
             for t in follow.call(self.sock, "GET", "/tasks")["tasks"]}
        self.assertEqual((h[7], h[8], h[9]), ("imported", "imported", None))

    # --- #3477: a slow read times out instead of hanging the follower ---
    def slow_tool(self, name):
        d = tempfile.mkdtemp(dir=self.tmp)
        p = os.path.join(d, name)
        with open(p, "w") as f:
            f.write("#!/bin/sh\nsleep 30\n")
        os.chmod(p, 0o755)
        return d, p

    def state(self, name):
        st = os.path.join(self.tmp, name)
        with open(st, "w") as f:
            f.write(T0 + "\n")
        return st

    def test_default_read_timeout_is_at_most_45(self):
        self.assertLessEqual(follow.READ_TIMEOUT_S, 45)

    def test_slow_cards_json_skips_column_keeps_title_and_state(self):
        bd = self.fake_tools([self.raw(1, "2026-12-21T09:00:00Z")], {1: "Now"})
        follow.apply(self.sock, follow.read_board("R", None, bd))
        c = self.raw(1, "2026-12-21T11:00:00Z")
        c["title"] = "renamed"
        d = os.path.dirname(bd)
        with open(os.path.join(d, "issues.json"), "w") as f:
            json.dump([c], f)
        _, slow = self.slow_tool("board")
        st = self.state("st3477")
        old = follow.READ_TIMEOUT_S
        follow.READ_TIMEOUT_S = 2
        self.addCleanup(setattr, follow, "READ_TIMEOUT_S", old)
        out = io.StringIO()
        t = time.time()
        with contextlib.redirect_stdout(out):
            follow.follow(self.sock, "R", st, board_cmd=slow)
        self.assertLess(time.time() - t, 10)
        v = follow.hub_view(self.sock)[1]
        self.assertEqual((v["title"], v["column"]), ("renamed", "Now"))
        self.assertIn("cards-json timed out", out.getvalue())
        self.assertEqual(open(st).read().strip(), T0)

    def test_slow_gh_exits_1_naming_page_1_and_keeps_state(self):
        d, _ = self.slow_tool("gh")
        st = self.state("st3477b")
        env = dict(os.environ, PATH=d + ":" + os.environ["PATH"], FOLLOW_READ_TIMEOUT_S="2")
        t = time.time()
        r = subprocess.run([sys.executable, "-I", os.path.join(ING, "follow.py"), "follow", "--socket", self.sock,
                            "--repo", "R", "--state-file", st], env=env, capture_output=True, text=True, timeout=20)
        self.assertLess(time.time() - t, 10)
        self.assertEqual(r.returncode, 1)
        self.assertIn("gh api page 1: timed out", r.stderr)
        self.assertEqual(open(st).read().strip(), T0)

    def paged_gh(self, sleep_s, log=None):
        """A fake gh that sleeps sleep_s per page and serves full pages (100 issues) for ever."""
        d = tempfile.mkdtemp(dir=self.tmp)
        items = json.dumps([{"number": i, "title": "t", "state": "open", "labels": [],
                             "updated_at": "2026-12-21T09:00:00Z"} for i in range(1, 101)])
        with open(os.path.join(d, "items.json"), "w") as f:
            f.write(items)
        with open(os.path.join(d, "gh"), "w") as f:
            f.write("#!/bin/sh\necho \"$@\" >> %s\nsleep %s\ncat %s\n"
                    % (log or "/dev/null", sleep_s, os.path.join(d, "items.json")))
        os.chmod(os.path.join(d, "gh"), 0o755)
        return d

    def test_pass_budget_ends_a_slow_paged_follow_with_exit_1(self):
        d = self.paged_gh(2)
        st = self.state("st3500")
        env = dict(os.environ, PATH=d + ":" + os.environ["PATH"], FOLLOW_PASS_MAX_S="3")
        t = time.time()
        r = subprocess.run([sys.executable, "-I", os.path.join(ING, "follow.py"), "follow", "--socket", self.sock,
                            "--repo", "R", "--state-file", st], env=env, capture_output=True, text=True, timeout=30)
        self.assertLess(time.time() - t, 8)
        self.assertEqual(r.returncode, 1)
        self.assertIn("FOLLOW_PASS_MAX_S=3", r.stderr)
        self.assertEqual(open(st).read().strip(), T0)

    def test_each_read_gets_at_most_the_time_left(self):
        seen = []
        real = subprocess.run

        def spy(cmd, **kw):
            seen.append((os.path.basename(cmd[0]), kw.get("timeout")))
            return real(cmd, **kw)
        bd = self.fake_tools([], {})
        d = os.path.dirname(bd)
        old = (follow.PASS_MAX_S, follow.READ_TIMEOUT_S, os.environ["PATH"])
        self.addCleanup(lambda: (setattr(follow, "PASS_MAX_S", old[0]), setattr(follow, "READ_TIMEOUT_S", old[1]),
                                 os.environ.__setitem__("PATH", old[2])))
        follow.PASS_MAX_S, follow.READ_TIMEOUT_S = 5, 45
        os.environ["PATH"] = d + ":" + old[2]
        follow.subprocess.run = spy
        self.addCleanup(setattr, follow.subprocess, "run", real)
        follow.follow(self.sock, "R", self.state("st3500b"), board_cmd=bd)
        names = [n for n, _ in seen]
        self.assertEqual(names, ["gh", "board"])
        self.assertTrue(all(t is not None and t <= 5 for _, t in seen), seen)

    # --- #3583: read the journal only for the cards a pass changes ---
    def spy_hub(self, delay=0):
        seen = []
        real = follow.call

        def spy(sock, method, path, body=None, token=None):
            seen.append((method, path.split("?")[0]))
            time.sleep(delay)
            return real(sock, method, path, body)
        follow.call = spy
        self.addCleanup(setattr, follow, "call", real)
        return seen

    def test_catchup_reads_journal_only_for_changed_cards(self):
        board = [card(i) for i in range(1, 51)]
        follow.apply(self.sock, board)
        board[4] = card(5, ("P1", "blocked"), u="2026-12-21T10:02:00Z")
        board[9] = card(10, ("P0",), u="2026-12-21T10:03:00Z")
        seen, per_pass = self.spy_hub(), []
        follow.catchup(self.sock, "R", T0, reader=lambda r, s: board,
                       log=lambda m: (per_pass.append(list(seen)), seen.clear()))
        self.assertEqual(len(per_pass), 2)
        for calls in per_pass:
            self.assertEqual(calls.count(("GET", "/tasks")), 1)
            self.assertEqual(calls.count(("GET", "/journal")), 2)  # never 50
        self.assertEqual(per_pass[0].count(("POST", "/journal")), 2)  # same writes as a full read
        self.assertEqual(per_pass[1].count(("POST", "/journal")), 0)
        self.assertEqual(self.verify(board), [])

    def test_hub_view_without_only_still_reads_every_journal(self):
        follow.apply(self.sock, [card(1), card(2), card(3)])
        seen = self.spy_hub()
        self.assertEqual(sorted(follow.hub_view(self.sock)), [1, 2, 3])
        self.assertEqual(seen.count(("GET", "/journal")), 3)

    def test_slow_hub_uses_up_the_pass_budget_and_keeps_state(self):
        follow.apply(self.sock, [card(1)])
        st = self.state("st3583")
        self.spy_hub(delay=1.2)
        old = follow.PASS_MAX_S
        follow.PASS_MAX_S = 2
        self.addCleanup(setattr, follow, "PASS_MAX_S", old)
        with self.assertRaises(follow.HubError) as e:
            follow.follow(self.sock, "R", st, reader=lambda r, s: [card(1, ("P2",), u="2026-12-21T11:00:00Z")])
        self.assertIn("FOLLOW_PASS_MAX_S=2", str(e.exception))
        self.assertEqual(open(st).read().strip(), T0)


if __name__ == "__main__":
    unittest.main()
