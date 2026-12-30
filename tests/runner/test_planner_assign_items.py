"""Test (#3439, part of #1728): a worker assigned on card N with no
startable assign-of-N card gets one planner item tagged assign-of-N.
Run: python3 -I tests/runner/test_planner_assign_items.py"""
import contextlib
import importlib.machinery
import importlib.util
import io
import json
import os
import shutil
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "..", "modules", "runner",
                   "start-planner-run")


def load():
    ld = importlib.machinery.SourceFileLoader("spr", SRC)
    spec = importlib.util.spec_from_loader("spr", ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


def wj(path, obj):
    with open(path, "w") as f:
        json.dump(obj, f)


def card(n, labels, status="Queued"):
    return {"number": n, "state": "OPEN", "status": status,
            "labels": labels, "title": f"c{n}"}


ITEMS = [{"step": "S1", "title": "first thing", "files": ["a"],
          "problem": "p", "found": "f", "approach": "a", "accept": "x"},
         {"step": "S2", "title": "second thing", "files": ["b"],
          "problem": "p", "found": "f", "approach": "a", "accept": "y"}]


def tagged(n, k=2):
    """#3656: the draft items, the first k tagged assign_of n."""
    return [dict(it, assign_of=n) if i < k else dict(it)
            for i, it in enumerate(ITEMS)]


class PinItems(unittest.TestCase):
    def tick(self, cards, assigned=20, items=ITEMS, standby=0, routes=(),
             pinfile=None, busy=None, calls=None, post=None):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        cf = os.path.join(d, "cards.json")
        wj(cf, cards)
        itf = os.path.join(d, "items.json")
        wj(itf, items)
        w = {"claude2": {"state": "assigned", "assign": assigned}} if assigned else {}
        if busy:  # #3576: the assigned worker is busy, not in state assigned
            w = {busy: {"state": "busy"}}
        if pinfile:
            os.makedirs(os.path.join(d, "PIN"))
            for k, v in pinfile.items():
                with open(os.path.join(d, "PIN", k), "w") as f:
                    f.write(f"{v}\n")
        for i in range(standby):
            w[f"s{i}"] = {"state": "p0-standby"}
        hb = os.path.join(d, "hb.json")
        wj(hb, {"time": time.time(), "routes": [{"card": r} for r in routes], "workers": w})
        os.environ.update(
            PLANNER_CARDS_CMD="cat " + cf, PLANNER_ROUTER_STATE=hb,
            PLANNER_FEEDS_CMD="true", PLANNER_COMMENTS_CMD="true",
            PLANNER_DRAFT_CMD="cat " + itf, PLANNER_MAIN_LOG_CMD="true",
            PLANNER_SCAN_CMD="true", STATE_DIR=d)
        m = load()
        m.WINDOW_S = 0
        if calls is not None:  # #3576: record the draft prompt
            os.environ.pop("PLANNER_DRAFT_CMD")
            real = m.default_draft

            def rec(*a):
                calls.append(real(*a))
                return "cat " + itf
            m.default_draft = rec
        buf = io.StringIO()
        if post:  # #3576: not dry, a fake gate refuses every post
            sh = os.path.join(d, "post.sh")
            with open(sh, "w") as f:
                f.write("#!/bin/bash\necho 'refused by the evidence gate'"
                        " >&2\nexit 2\n")
            os.chmod(sh, 0o755)
            os.environ.update(PLANNER_POST_CMD=sh, PLANNER_CHAIN="0",
                              PLANNER_REVISE_CMD="sed '1,/^Post:/d'")
        with contextlib.redirect_stdout(buf):
            m.tick(1728, d, not post)
            if post:
                m.tick(1728, d, False, now=time.time() + 9999)
        return buf.getvalue()

    def test_assignned_no_startable_gets_one_tagged_item(self):
        out = self.tick([card(20, ["worker-ok"], "Now")],
                        items=tagged(20))
        self.assertEqual(out.count("(assign-of-20)"), 2, out)  # #3576

    def test_startable_assign_card_gives_no_item(self):
        out = self.tick([card(20, ["worker-ok"], "Now"),
                         card(30, ["worker-ok", "assign-of-20"]),
                         card(36, ["worker-ok", "assign-of-20"]),
                         card(31, ["p0-of-1728"]), card(32, ["p0-of-1728"]),
                         card(33, ["p0-of-1728"]), card(34, ["p0-of-1728"]),
                         card(35, ["p0-of-1728"])])
        self.assertNotIn("assign-of-20)", out)
        self.assertIn("not starved", out)

    def test_one_startable_assign_card_still_missing(self):  # #3530
        out = self.tick([card(20, ["worker-ok"], "Now"),
                         card(30, ["worker-ok", "assign-of-20"])],
                        items=tagged(20))
        self.assertEqual(out.count("(assign-of-20)"), 1, out)

    def test_two_startable_assign_cards_not_missing(self):  # #3530
        out = self.tick([card(20, ["worker-ok"], "Now"),
                         card(30, ["worker-ok", "assign-of-20"]),
                         card(36, ["worker-ok", "assign-of-20"])])
        self.assertNotIn("(assign-of-20)", out)

    def test_routed_assign_card_does_not_count(self):  # #3530
        out = self.tick([card(20, ["worker-ok"], "Now"),
                         card(30, ["worker-ok", "assign-of-20"]),
                         card(36, ["worker-ok", "assign-of-20"])],
                        routes=[36], items=tagged(20))
        self.assertEqual(out.count("(assign-of-20)"), 1, out)

    def test_not_starved_posts_only_the_assign_item(self):
        out = self.tick([card(20, ["worker-ok"], "Now"),
                         card(31, ["p0-of-1728"]), card(32, ["p0-of-1728"]),
                         card(33, ["p0-of-1728"]), card(34, ["p0-of-1728"]),
                         card(35, ["p0-of-1728"])], items=tagged(20))
        self.assertEqual(out.count("(assign-of-20)"), 2, out)  # #3576

    def test_model_tag_for_other_card_is_dropped(self):
        items = [dict(ITEMS[0], assign_of=99), dict(ITEMS[1], assign_of=20)]
        out = self.tick([card(20, ["worker-ok"], "Now")], items=items)
        self.assertNotIn("assign-of-99", out)
        self.assertEqual(out.count("(assign-of-20)"), 1, out)  # #3656

    def test_no_assignned_worker_no_tag(self):
        out = self.tick([card(5, [])], assigned=None, standby=1)
        self.assertNotIn("pin-of", out.replace("assigned with no assign-of-N", ""))

    def test_assign_line_ends_in_round_bracket_tag(self):
        # #3469: the router labels a title ending '(assign-of-N)'
        out = self.tick([card(5, [])], standby=1, items=tagged(20))
        lines = [ln for ln in out.splitlines() if "assign-of-20" in ln
                 and not ln.startswith(("Files:", "Acceptance:"))]
        self.assertTrue(lines, out)
        for ln in lines:
            self.assertTrue(ln.rstrip().endswith("(assign-of-20)"), ln)
        self.assertNotIn("[assign-of-", out)

    def test_assign_file_busy_worker_asks_for_two(self):  # #3576
        calls = []
        out = self.tick([card(1199, ["worker-ok"], "Now")], assigned=None,
                        busy="claude6", pinfile={"claude6": 1199},
                        calls=calls, items=tagged(1199))
        self.assertIn("2 item(s) for #1199", calls[0])
        self.assertEqual(out.count("(assign-of-1199)"), 2, out)

    def test_assign_file_one_startable_asks_for_one(self):  # #3576
        calls = []
        out = self.tick([card(1199, ["worker-ok"], "Now"),
                         card(30, ["worker-ok", "assign-of-1199"])],
                        assigned=None, busy="claude6",
                        pinfile={"claude6": 1199}, calls=calls,
                        items=tagged(1199))
        self.assertIn("1 item(s) for #1199", calls[0])
        self.assertEqual(out.count("(assign-of-1199)"), 1, out)

    def test_heartbeat_assignned_without_file_asks_for_two(self):  # #3576
        calls = []
        self.tick([card(1199, ["worker-ok"], "Now")], assigned=1199,
                  calls=calls)
        self.assertIn("2 item(s) for #1199", calls[0])

    def test_refused_assign_item_asked_again(self):  # #3576
        calls = []
        self.tick([card(1199, ["worker-ok"], "Now")], assigned=None,
                  busy="claude6", pinfile={"claude6": 1199}, calls=calls,
                  post=True)
        self.assertEqual(len(calls), 2, calls)
        for c in calls:
            self.assertIn("2 item(s) for #1199", c)

    def assign_lines(self, out, n=20):
        return [ln for ln in out.splitlines()
                if ln.rstrip().endswith(f"(assign-of-{n})")]

    def test_untagged_items_never_take_the_tag(self):  # #3656
        out = self.tick([card(20, ["worker-ok"], "Now")])
        self.assertEqual(self.assign_lines(out), [], out)

    def test_one_model_tag_only_that_item(self):  # #3656
        out = self.tick([card(20, ["worker-ok"], "Now")],
                        items=tagged(20, 1))
        lines = self.assign_lines(out)
        self.assertEqual(len(lines), 1, out)
        self.assertIn("first thing", lines[0])

    def test_three_tags_two_missing_two_keep(self):  # #3656
        items = tagged(20) + [{"step": "S3", "title": "third thing",
                               "files": ["c"], "problem": "p", "found": "f", "approach": "a", "accept": "z",
                               "assign_of": 20}]
        out = self.tick([card(20, ["worker-ok"], "Now")], items=items)
        self.assertEqual(len(self.assign_lines(out)), 2, out)

    def test_not_starved_posts_only_model_tagged(self):  # #3656
        out = self.tick([card(20, ["worker-ok"], "Now"),
                         card(31, ["p0-of-1728"]), card(32, ["p0-of-1728"]),
                         card(33, ["p0-of-1728"]), card(34, ["p0-of-1728"]),
                         card(35, ["p0-of-1728"])], items=tagged(20, 1))
        self.assertEqual(len(self.assign_lines(out)), 1, out)
        self.assertIn("first thing", out)
        self.assertNotIn("second thing", out)


if __name__ == "__main__":
    unittest.main()
