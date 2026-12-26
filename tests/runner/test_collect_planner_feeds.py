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
PAIN = "would raise ci-failing (exit 1)\nopen case disk-full\nok foo\n"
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
        self.env = dict(os.environ, STATE_DIR=self.state)
        for name, text in (("PLAN", PLAN), ("CARDS", json.dumps(CARDS)),
                           ("UNITS", UNITS), ("PAIN", PAIN),
                           ("CI", json.dumps(CI))):
            self.env["PLANNER_FEED_%s_CMD" % name] = "cat " + self.write(name, text)
        self.env["PLANNER_FEED_CASES_CMD"] = "cat " + self.write(
            "CASES", json.dumps({"cases": []}))
        self.titles([])

    def write(self, name, text):
        p = os.path.join(self.d, name)
        with open(p, "w") as f:
            f.write(text)
        return p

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
            self.assertEqual(set(r), {"key", "kind", "fact", "source", "card"})
        return rows

    def keys(self):
        return sorted(r["key"] for r in self.feed())

    def test_stable_keys_each_source(self):
        subprocess.run([DELEGATE, "look at backups"], env=self.env, check=True,
                       capture_output=True)
        subprocess.run([DELEGATE, "look at backups"], env=self.env, check=True,
                       capture_output=True)
        want = sorted(["plan-6.1", "plan-6.4", "card-10", "card-19",
                       "unit-backup.service", "unit-clock-x.service",
                       "pain-ci-failing", "case-disk-full", "ci-tests",
                       "dl-4282a8a2"])
        self.assertEqual(self.keys(), want)
        self.assertEqual(self.keys(), want)  # same input, same keys
        facts = {r["key"]: r["fact"] for r in self.feed()}
        self.assertIn("2 times", facts["unit-backup.service"])

    def test_drops_held_cards(self):
        cards = [k for k in self.keys() if k.startswith("card-")]
        self.assertEqual(cards, ["card-10", "card-19"])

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

    def test_usage(self):
        p = subprocess.run([FEEDS, "--help"], capture_output=True, text=True)
        self.assertIn("--state-dir", p.stdout)
        with open(FEEDS) as f:
            head = f.read(400)
        self.assertIn("card NJ", head)
        self.assertIn("#1728", head)


if __name__ == "__main__":
    unittest.main()
