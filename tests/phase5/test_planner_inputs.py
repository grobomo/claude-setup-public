"""Tests for modules/phase5/planner_inputs.py (#2177).
Run: python3 -I tests/phase5/test_planner_inputs.py"""
import importlib.util
import io
import json
import os
import tempfile
import unittest
from contextlib import redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))
D = os.environ.get("INPUTS_DIR", os.path.join(HERE, "..", "..", "modules", "phase5"))
spec = importlib.util.spec_from_file_location("planner_inputs", os.path.join(D, "planner_inputs.py"))
pi = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pi)

NOW = 1800000000
ISO = "2027-01-15T08:00:00Z"  # epoch 1800000000 - 0 below is computed, not assumed
T0 = pi._epoch(ISO)


def iso(ago_s):
    import datetime
    return datetime.datetime.fromtimestamp(T0 - ago_s, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def issue(title, body, labels, ago=60):
    return {"title": title, "body": body, "labels": [{"name": l} for l in labels], "createdAt": iso(ago)}


class FakeHub:
    def __init__(self, st=201):
        self.posts, self.st = [], st

    def post(self, path, body, key=None):
        self.posts.append((path, body, key))
        return self.st, {}


class Filed(unittest.TestCase):
    def test_hand_filed_card_is_left_out(self):
        issues = [issue("planner one", "Plan: Phase 2 of wiki/plans/x.md", ["P4"]),
                  issue("hand filed", "Fix the thing", ["P4"]),
                  issue("hand P3", "Plan: do it", ["P3"]),
                  issue("[L4] router card", "[L4] Plan: x", ["P4"]),
                  issue("empty body", None, ["P4"])]
        out = pi.filed_cards(issues, T0)
        self.assertEqual([c["title"] for c in out], ["planner one"])
        self.assertEqual(out[0]["created"], T0 - 60)

    def test_window_is_24h(self):
        issues = [issue("old", "Plan: a", ["P4"], ago=25 * 3600), issue("new", "Plan: a", ["P4"], ago=23 * 3600)]
        self.assertEqual([c["title"] for c in pi.filed_cards(issues, T0)], ["new"])

    def test_cli_prints_json_from_fixture(self):
        with tempfile.TemporaryDirectory() as t:
            fx = os.path.join(t, "i.json")
            json.dump([issue("p", "Plan: x", ["P4"]), issue("h", "x", [])], open(fx, "w"))
            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = pi.main(["filed"], env={"PLANNER_ISSUES_JSON": fx}, now=T0)
            self.assertEqual(rc, 0)
            self.assertEqual([c["title"] for c in json.loads(buf.getvalue())], ["p"])


class Would(unittest.TestCase):
    def test_titles_from_fixture_dry_run(self):
        with tempfile.TemporaryDirectory() as t:
            os.mkdir(t + "/plans")
            open(t + "/plans/fa.md", "w").write(
                "# Plan: fixture fa (#500)\n\nStatus: planned 2026-12-17.\n\n## Phases\n"
                "1. First step. (built: #10)\n2. Second step.\n\n## Out of scope\n")
            open(t + "/board", "w").write("#!/bin/bash\nexit 0\n")
            os.chmod(t + "/board", 0o755)
            open(t + "/backlog.md", "w").write("# backlog\n")
            open(t + "/pb.md", "w").write("# old\n## plan-zz-1\n- title: already there (#1 phase 1)\nPlan: x\n")
            env = dict(os.environ, PLANS_DIR=t + "/plans", BACKLOG_LIST=t + "/backlog.md",
                       PLANNER_BACKLOG=t + "/pb.md", STANDING_STATE=t + "/filed.json",
                       STANDING_LIST="/dev/null", ROUTE_BOARD_CMD=t + "/board",
                       PLANNER_WORKERS="3", PLANNER_NOW="1000000", STATE_DIR=t + "/st")
            before = open(t + "/pb.md").read()
            out = t + "/would.json"
            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = pi.main(["would", out], env=env, now=T0)
            self.assertEqual(rc, 0)
            with open(out) as f:
                titles = json.load(f)
            self.assertIn("fixture fa (#500 phase 2)", titles)
            # the standing-card dry run names the entry already in the backlog
            self.assertEqual(titles, ["fixture fa (#500 phase 2)", "already there (#1 phase 1)"])
            self.assertEqual(open(t + "/pb.md").read(), before)  # real backlog untouched
            self.assertFalse(os.path.exists(t + "/st"))  # real state dir untouched


class Skip(unittest.TestCase):
    def test_unset_input_writes_one_invalid_row(self):
        hub = FakeHub()
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = pi.main(["check"], env={"HUB_SOCKET": "x", "PLANNER_FILED_CMD": "c"}, hub=hub, now=T0)
        self.assertEqual(rc, 0)
        self.assertIn("no input", buf.getvalue())
        self.assertEqual(len(hub.posts), 1)
        path, body, key = hub.posts[0]
        self.assertEqual(body["body"]["class"], "invalid")
        self.assertIn("PLANNER_WOULD_FILE", body["body"]["key"])
        self.assertTrue(key.startswith("shadow-planner-skip-2027"))

    def test_both_set_is_silent(self):
        hub = FakeHub()
        self.assertEqual(pi.main(["check"], env={"PLANNER_FILED_CMD": "c", "PLANNER_WOULD_FILE": "w"}, hub=hub), 0)
        self.assertEqual(hub.posts, [])

    def test_hub_refusal_raises(self):
        with self.assertRaises(RuntimeError):
            pi.main(["check"], env={"HUB_SOCKET": "x"}, hub=FakeHub(500), now=T0)


if __name__ == "__main__":
    unittest.main()
