"""Tests for tools/write-qa-notes (#1076).

Runs the tool as a process with a fake gh, a fake secretary and a fake
systemctl; the real tools/board does `qa-note` (so "refused -> not
marked" is board's real #491 path). Stdlib only, no network.
Run: python3 -I tests/test_write_qa_notes.py
"""
import json
import os
import shutil
import subprocess
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "tools", "write-qa-notes")

# Fake gh: answers from $T/fix.json, logs each call (one line) to $T/gh.log.
FAKE_GH = r"""#!/usr/bin/env python3
import json, os, sys
T = os.path.dirname(os.path.abspath(__file__))
a = sys.argv[1:]
open(os.path.join(T, "gh.log"), "a").write(" ".join(a) + "\n")
fix = json.load(open(os.path.join(T, "fix.json")))
if a[:2] == ["issue", "list"]:
    if fix.get("list_fail"):
        sys.exit("fake gh: list down")
    for i in fix["issues"]:
        print(json.dumps(i))
    sys.exit(0)
if a[:2] == ["pr", "list"]:
    if a[a.index("-R") + 1] != fix.get("pr_repo", "o/code"):
        sys.exit(0)  # #1308: PRs live only in the code repo
    for i in fix.get("prs", []):
        print(json.dumps(i))
    sys.exit(0)
if a[:2] == ["api", "graphql"]:  # board items_light (#1402)
    if fix.get("board_fail"):
        sys.exit("fake gh: graphql down")
    nodes = [{"id": "I%s" % k, "content": {"number": int(k), "state": "OPEN"},
              "fieldValueByName": {"name": v}} for k, v in fix.get("board", {}).items()]
    print(json.dumps({"data": {"viewer": {"projectV2": {"items": {
        "pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": nodes}}}}}))
    sys.exit(0)
path = [x for x in a if x.startswith("repos/")][0].split("?")[0]
n = path.split("/")[4]
jq = a[a.index("--jq") + 1]
if path.endswith("/reactions"):
    for c in fix.get("reactions", {}).get(n, []):
        print(json.dumps(c))
    sys.exit(0)
if path.endswith("/comments"):
    for c in fix["comments"].get(n, []):
        print(json.dumps(c if "{id" in jq else c["body"]))
else:
    print(json.dumps(fix["cards"][n]))
"""

# Fake secretary: say copies the note to $T/said.N; add-local logs.
FAKE_SEC = r"""#!/bin/sh
T=$(dirname "$0")
case "$1" in
  say) [ -n "$FAKE_SAY_FAIL" ] && { echo "refused: fake" >&2; exit 2; }
       n=${2##*#}; cat "$4" > "$T/said.$n"; echo "reply queued" ;;
  add-local) printf '%s\n%s\n' "$3" "$4" >> "$T/alerts.log"; echo "alert queued: item 7" ;;
esac
"""

# Fake systemctl: unit states from $T/units.json (missing = not-found).
FAKE_SYSTEMCTL = r"""#!/usr/bin/env python3
import json, os, sys
T = os.path.dirname(os.path.abspath(__file__))
a = [x for x in sys.argv[1:] if x != "--user"]
u = json.load(open(os.path.join(T, "units.json"))).get(a[1])
if not u:
    print("LoadState=not-found\nActiveState=inactive\nType=simple"); sys.exit(0)
print("LoadState=loaded\nActiveState=%s\nType=%s" % (u[0], u[1]))
"""


# Fake journalctl: lines for the unit after "-u" from $T/journal.json.
FAKE_JOURNALCTL = r"""#!/usr/bin/env python3
import json, os, sys
T = os.path.dirname(os.path.abspath(__file__))
a = sys.argv[1:]
open(os.path.join(T, "journal.log"), "a").write(" ".join(a) + "\\n")
for l in json.load(open(os.path.join(T, "journal.json"))).get(a[a.index("-u") + 1], []):
    print(l)
"""


def read(path):
    with open(path) as f:
        return f.read()


def ts(epoch):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(epoch))


class WriteQaNotes(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp(prefix="wqn-")
        self.addCleanup(shutil.rmtree, self.t)
        for name, text in (("gh", FAKE_GH), ("secretary", FAKE_SEC),
                           ("systemctl", FAKE_SYSTEMCTL),
                           ("journalctl", FAKE_JOURNALCTL)):
            p = os.path.join(self.t, name)
            with open(p, "w") as f:
                f.write(text)
            os.chmod(p, 0o755)
        for unit in ("comms-app/comms-app.service", "foo/foo-watch.service",
                     "foo/foo-run.service"):
            p = os.path.join(self.t, "modules", unit)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, "w").close()
        with open(self.p("board.env"), "w") as f:
            f.write("REPO=o/r\nPUBLIC_REPO=o/code\n"
                    "PROJECT_OWNER=@me\nPROJECT=1\n")
        self.now = time.time()
        # watch started 25 h ago (48 h watch): a note is due, none posted yet
        self.since = self.now - 25 * 3600
        self.set_qa(["70"])
        self.fix = {"issues": [], "comments": {},
                    "cards": {"70": {"title": "a card", "body": "text"},
                              "71": {"title": "b card", "body": "text"}}}
        self.units = {"comms-app.service": ["active", "simple"]}
        self.journal = {}
        # merged 20 h ago; deployed 19 h ago (log time is local)
        self.fix["prs"] = [{"number": 5, "title": "#70 a change",
                            "mergedAt": ts(self.now - 20 * 3600)}]
        self.fix["reactions"] = {}
        with open(self.p("deploy.log"), "w") as f:
            f.write(time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(self.now - 30 * 3600))
                    + " deployed a -> b\n"
                    + time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(self.now - 19 * 3600))
                    + " deployed b -> c\n")

    def p(self, name):
        return os.path.join(self.t, name)

    def set_qa(self, cards):
        with open(self.p("qa.tsv"), "w") as f:
            for n in cards:
                f.write(f"{n}\t{int(self.since + 48 * 3600)}\tshipped\n")

    def run_tool(self, *args, **env):
        with open(self.p("fix.json"), "w") as f:
            json.dump(self.fix, f)
        with open(self.p("journal.json"), "w") as f:
            json.dump(self.journal, f)
        with open(self.p("units.json"), "w") as f:
            json.dump(self.units, f)
        e = {"PATH": os.environ["PATH"], "HOME": self.t,
             "GH": self.p("gh"), "SECRETARY": self.p("secretary"),
             "WQN_SECRETARY": self.p("secretary"), "WQN_SYSTEMCTL": self.p("systemctl"),
             "WQN_MODULES": self.p("modules"),
             "WQN_JOURNALCTL": self.p("journalctl"), "WQN_DEPLOY_LOG": self.p("deploy.log"), "WQN_STATE": self.p("state"),
             "BOARD_CONFIG": self.p("board.env"), "BOARD_QA": self.p("qa.tsv"),
             "SECRETARY_DB": self.p("none.db"), "CLAUDE_AGENT": "manager"}
        e.update(env)
        return subprocess.run([TOOL, *args], capture_output=True, text=True, env=e)

    def marked(self, n):
        try:
            return any(l.split("\t")[0] == n for l in read(self.p("qa.tsv.notes")).splitlines())
        except OSError:
            return False

    def alerts(self):
        try:
            return read(self.p("alerts.log"))
        except OSError:
            return ""

    def comment(self, n, body, age_h=1, login="owner", typ="User", cid=1):
        self.fix["comments"].setdefault(n, []).append(
            {"id": cid, "created_at": ts(self.now - age_h * 3600), "body": body,
             "login": login, "type": typ})

    def test_clean_card_gets_note(self):
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        note = read(self.p("said.70"))
        self.assertIn("QA watch status note", note)
        self.assertIn("CST", note)
        self.assertIn("Services: comms-app.service active", note)
        self.assertIn('"(from #70)" or "part of #70"): none', note)
        self.assertTrue(self.marked("70"))
        self.assertEqual(self.alerts(), "")

    def test_user_reply_alerts_no_note(self):
        self.comment("70", "this broke again on my phone")
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertFalse(os.path.exists(self.p("said.70")))
        self.assertFalse(self.marked("70"))
        self.assertIn("#70: comment", self.alerts())
        self.assertIn("this broke again", self.alerts())

    def test_bot_comments_ignored(self):
        self.comment("70", "[L4 claude] status note", cid=1)
        self.comment("70", "[L4] bare tag", cid=6)
        self.comment("70", "[router] merged", cid=2)
        self.comment("70", "[L3 claude2] done", cid=3)
        self.comment("70", "CI passed", login="github-actions[bot]", typ="Bot", cid=4)
        self.comment("70", "old user words", age_h=30, cid=5)  # before the watch
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue(os.path.exists(self.p("said.70")))
        self.assertEqual(self.alerts(), "")

    def test_followup_card_alerts(self):
        self.fix["issues"] = [
            {"number": 80, "title": "fix the gap", "body": "[L4] gap (from #70)",
             "createdAt": ts(self.now - 3600)},
            {"number": 81, "title": "older split", "body": "part of #70",
             "createdAt": ts(self.now - 30 * 3600)},  # before the watch: seen already
            {"number": 82, "title": "other", "body": "part of #700",
             "createdAt": ts(self.now - 3600)}]
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertFalse(os.path.exists(self.p("said.70")))
        self.assertIn("#70: follow-up card #80", self.alerts())
        self.assertNotIn("#81", self.alerts())
        self.assertNotIn("#82", self.alerts())

    def test_note_has_deploy_time_and_is_short(self):
        self.fix["reactions"]["70"] = [{"content": "+1", "type": "User",
                                        "created_at": ts(self.now - 3600)}]
        self.run_tool()
        note = read(self.p("said.70"))
        self.assertIn("Deploy: live since", note)  # first deploy AFTER the merge
        self.assertIn("+1 x1", note)
        self.assertIn("comms-app.service 0", note)
        self.assertLess(len(note.splitlines()), 10)

    def test_no_merged_pr_says_so(self):
        self.fix["prs"] = [{"number": 6, "title": "#700 other", "mergedAt": ts(self.now)}]
        self.run_tool()
        self.assertIn("Deploy: no merged PR found", read(self.p("said.70")))

    def test_prs_searched_in_code_repo_not_board_repo(self):
        # #1308: board.env PUBLIC_REPO; the board repo never gets pr list
        self.run_tool()
        self.assertIn("Deploy: live since", read(self.p("said.70")))
        log = open(self.p("gh.log")).read().splitlines()
        prl = [l for l in log if l.startswith("pr list")]
        self.assertTrue(prl)
        self.assertFalse([l for l in prl if "-R o/r " in l + " "])

    def test_pr_repo_env_wins(self):
        self.fix["pr_repo"] = "o/env"
        self.fix["prs"][0]["mergedAt"] = ts(self.now - 1 * 3600)
        self.run_tool(PR_REPO="o/env")
        self.assertIn("no deploy logged yet", read(self.p("said.70")))

    def test_merge_not_deployed_yet(self):
        self.fix["prs"][0]["mergedAt"] = ts(self.now - 1 * 3600)
        self.run_tool()
        self.assertIn("no deploy logged yet", read(self.p("said.70")))

    def test_journal_error_alerts_and_reads_since_deploy(self):
        self.journal = {"comms-app.service": ["Dec 1 x boom"]}
        self.run_tool()
        self.assertIn("#70: 1 journal error(s) in comms-app.service", self.alerts())
        self.assertFalse(os.path.exists(self.p("said.70")))
        self.assertIn("-p err", read(self.p("journal.log")))
        self.assertIn("--since @", read(self.p("journal.log")))

    def test_open_bug_naming_card_alerts(self):
        self.fix["issues"] = [
            {"number": 90, "title": "broke after #70", "body": "", "state": "OPEN",
             "labels": [{"name": "bug"}], "createdAt": ts(self.now - 3600)},
            {"number": 91, "title": "closed one #70", "body": "", "state": "CLOSED",
             "labels": [{"name": "bug"}], "createdAt": ts(self.now - 3600)},
            {"number": 92, "title": "not a bug #70", "body": "", "state": "OPEN",
             "labels": [], "createdAt": ts(self.now - 3600)}]
        self.run_tool()
        self.assertIn("#70: open bug #90", self.alerts())
        self.assertNotIn("#91", self.alerts())
        self.assertNotIn("#92", self.alerts())

    def bug_on_board(self, column, **fix):
        self.fix["issues"] = [
            {"number": 90, "title": "follow-up of #70", "body": "", "state": "OPEN",
             "labels": [{"name": "bug"}], "createdAt": ts(self.now - 3600)}]
        self.fix["board"] = {"90": column}
        self.fix.update(fix)
        return self.run_tool()

    def test_bug_in_verify_is_not_a_finding(self):
        # #1402: #1165 shipped and sat in Verify; #1115's note was held
        r = self.bug_on_board("Verify")
        self.assertIn("#70: note posted", r.stdout, r.stdout + r.stderr)
        self.assertEqual(self.alerts(), "")

    def test_bug_in_done_is_not_a_finding(self):
        r = self.bug_on_board("Done")
        self.assertIn("#70: note posted", r.stdout, r.stdout + r.stderr)

    def test_bug_in_queued_alerts(self):
        r = self.bug_on_board("Queued")
        self.assertIn("#70: no note", r.stdout, r.stdout + r.stderr)
        self.assertIn("#70: open bug #90", self.alerts())

    def test_board_read_failure_keeps_bug(self):
        r = self.bug_on_board("Verify", board_fail=True)
        self.assertIn("#70: no note", r.stdout, r.stdout + r.stderr)
        self.assertIn("#70: open bug #90", self.alerts())

    def test_one_board_read_for_many_bugs(self):
        self.set_qa(["70", "71"])
        self.fix["issues"] = [
            {"number": n, "title": f"bug for #{c}", "body": "", "state": "OPEN",
             "labels": [{"name": "bug"}], "createdAt": ts(self.now - 3600)}
            for n, c in ((90, 70), (91, 71))]
        self.fix["board"] = {"90": "Verify", "91": "Verify"}
        self.run_tool()
        log = read(self.p("gh.log"))
        self.assertEqual(log.count("api graphql"), 1, log)

    def test_no_bug_no_board_read(self):
        self.run_tool()
        self.assertNotIn("graphql", read(self.p("gh.log")))

    def test_qa_note_failure_no_mark(self):
        r = self.run_tool(FAKE_SAY_FAIL="1")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("#70: note refused, still due", r.stdout)
        self.assertFalse(self.marked("70"))

    def test_named_service_down_alerts(self):
        self.fix["cards"]["70"]["body"] = "touches foo-watch.service and x.service"
        self.units["foo-watch.service"] = ["failed", "simple"]
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("#70: foo-watch.service is failed", self.alerts())
        self.assertNotIn("x.service", self.alerts())  # not a unit in modules/
        self.assertNotIn("comms-app", self.alerts())

    def test_oneshot_inactive_is_fine(self):
        self.fix["cards"]["70"]["body"] = "the foo-run.service timer job"
        self.units["foo-run.service"] = ["inactive", "oneshot"]
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("Services: foo-run.service inactive", read(self.p("said.70")))

    def test_default_service_down_alerts(self):
        self.units = {}
        self.run_tool()
        self.assertIn("#70: comms-app.service is not installed here", self.alerts())

    def test_alert_once_per_finding(self):
        self.comment("70", "hello?")
        self.run_tool()
        self.run_tool()
        self.assertEqual(self.alerts().count("#70: comment"), 1)
        self.comment("70", "anyone?", cid=2)
        self.run_tool()
        self.assertEqual(self.alerts().count("#70: comment"), 2)

    def test_one_list_call_for_many_cards(self):
        self.set_qa(["70", "71"])
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        log = open(self.p("gh.log")).read()
        self.assertEqual(log.count("issue list"), 1)
        self.assertTrue(self.marked("70") and self.marked("71"))

    def test_list_failure_posts_nothing(self):
        self.fix["list_fail"] = True
        r = self.run_tool()
        self.assertEqual(r.returncode, 1)
        self.assertFalse(os.path.exists(self.p("said.70")))

    def test_hourly_runs_once_an_hour(self):
        # a refused note leaves the card due, so an ungated run calls gh
        self.run_tool("--hourly", FAKE_SAY_FAIL="1")
        os.remove(self.p("gh.log"))
        self.run_tool("--hourly", FAKE_SAY_FAIL="1")
        self.assertFalse(os.path.exists(self.p("gh.log")))
        later = str(self.now + 3600)
        self.run_tool("--hourly", WQN_NOW=later, FAKE_SAY_FAIL="1")
        self.assertTrue(os.path.exists(self.p("gh.log")))

    def test_not_due_does_nothing(self):
        self.since = self.now - 3600  # 1 h in: no note due
        self.set_qa(["70"])
        r = self.run_tool()
        self.assertEqual((r.returncode, r.stdout), (0, ""))
        self.assertFalse(os.path.exists(self.p("gh.log")))


if __name__ == "__main__":
    unittest.main()
