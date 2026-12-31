"""Tests for tools/write-qa-notes (#1076).

Runs the tool as a process with a fake gh, a fake secretary and a fake
systemctl; the real tools/board does `qa-note` (so "refused -> not
marked" is board's real #491 path). Stdlib only, no network.
Run: python3 -I tests/test_write_qa_notes.py
"""
import json
import os
import shutil
import sys
import subprocess
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "tools", "write-qa-notes")
LIMIT_MB = 30  # #1624: new 19 MB, old 47 MB on the fixture

# Fake gh: answers from $T/fix.json, logs each call (one line) to $T/gh.log.
FAKE_GH = r"""#!/usr/bin/env python3
import json, os, sys
T = os.path.dirname(os.path.abspath(__file__))
a = sys.argv[1:]
if os.environ.get("FAKE_GH_SLEEP"):  # #3741
    import time; time.sleep(float(os.environ["FAKE_GH_SLEEP"]))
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
if a[:2] == ["pr", "view"]:  # #4328: the PR's files
    for f in fix.get("pr_files", ["tools/x"]):
        print(json.dumps(f))
    sys.exit(0)
path = [x for x in a if x.startswith("repos/")][0].split("?")[0]
n = path.split("/")[4]
if n in fix.get("fail_cards", []):  # #3049: a card gh cannot read
    sys.exit("fake gh: card down")
if "--silent" in a:  # the evidence gate's existence check (#1652)
    sys.exit(0 if path.split("/")[2] == "code" and
             int(n) in [p["number"] for p in fix.get("prs", [])] else 1)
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
  say) shift; v=
       [ "$1" = --as ] && { v=$2; shift 2; }  # #2013: the voice
       set -- say "$@"
       [ -n "$FAKE_SAY_FAIL" ] && { echo "refused: fake" >&2; exit 2; }
       [ -n "$FAKE_SAY_SLEEP" ] && sleep "$FAKE_SAY_SLEEP"
       n=${2##*#}; cat "$4" > "$T/said.$n"; printf '%s' "$v" > "$T/voice.$n"; echo "reply queued" ;;
  add-local) [ -n "$FAKE_ADD_SLEEP" ] && sleep "$FAKE_ADD_SLEEP"  # #3741
       [ -n "$FAKE_TRACEBACK" ] && { echo 'Traceback (most recent call last):' >&2
       i=0; while [ $i -lt 28 ]; do echo "  File \"/x/tools/secretary\", line $i, in m" >&2; i=$((i+1)); done
       echo 'sqlite3.OperationalError: database is locked' >&2; exit 1; }
       printf '%s\n%s\n' "$3" "$4" >> "$T/alerts.log"; echo "alert queued: item 7" ;;
esac
"""

# Fake systemctl: unit states from $T/units.json (missing = not-found).
FAKE_SYSTEMCTL = r"""#!/usr/bin/env python3
import json, os, sys
T = os.path.dirname(os.path.abspath(__file__))
if "--user" in sys.argv and os.environ.get("FAKE_BUS_DOWN"):  # #1841
    sys.stderr.write("Failed to connect to bus: No medium found\\n"); sys.exit(1)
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
if os.environ.get("FAKE_JOURNAL_SLEEP"):  # #3741
    import time; time.sleep(float(os.environ["FAKE_JOURNAL_SLEEP"]))
open(os.path.join(T, "journal.log"), "a").write(" ".join(a) + "\\n")
since = float(a[a.index("--since") + 1].lstrip("@")) if "--since" in a else 0
for l in json.load(open(os.path.join(T, "journal.json"))).get(a[a.index("-u") + 1], []):
    if isinstance(l, list):  # [epoch, text]: honour --since (#2220)
        if l[0] < since:
            continue
        l = l[1]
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
            f.write("REPO=o/r\nPUBLIC_REPO=o/code\n")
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
        with open(self.p("board.json"), "w") as f:  # fake `board cards-json`
            json.dump([{"number": int(k), "status": v}
                       for k, v in self.fix.get("board", {}).items()], f)
        e = {"PATH": os.environ["PATH"], "HOME": self.t,
             "WQN_CARDS_CMD": "cat " + self.p("board.json"),
             "GH": self.p("gh"), "SECRETARY": self.p("secretary"),
             "WQN_SECRETARY": self.p("secretary"), "WQN_SYSTEMCTL": self.p("systemctl"),
             "WQN_MODULES": self.p("modules"),
             "WQN_JOURNALCTL": self.p("journalctl"), "WQN_DEPLOY_LOG": self.p("deploy.log"), "WQN_STATE": self.p("state"),
             "BOARD_CONFIG": self.p("board.env"), "BOARD_QA": self.p("qa.tsv"),
             "SECRETARY_DB": self.p("none.db"), "CLAUDE_AGENT": "manager"}
        wrap = env.pop("WRAP", None)
        outer = env.pop("OUTER", None)  # #3741: the job limit, scaled down
        e.update(env)
        cmd = [sys.executable, "-I", "-c", wrap, TOOL, *args] if wrap else [TOOL, *args]
        return subprocess.run(cmd, capture_output=True, text=True, env=e,
                              timeout=float(outer) if outer else None)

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

    def retired_card(self):  # #2050: card names a unit #1874 retired
        p = os.path.join(self.t, "modules", "disk", "check-disk-usage.timer")
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "w").close()
        self.fix["cards"]["70"]["body"] = "fix check-disk-usage.timer"

    def test_retired_unit_ok_when_cleanups_active(self):  # #2050 (a)
        self.retired_card()
        self.units["cleanups.timer"] = ["active", ""]
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        note = read(self.p("said.70"))
        self.assertIn("runs inside cleanups.timer (#1874)", note)
        self.assertEqual(self.alerts(), "")

    def test_retired_unit_flagged_when_cleanups_missing(self):  # (b)
        self.retired_card()
        self.run_tool()
        self.assertFalse(os.path.exists(self.p("said.70")))
        self.assertIn("runs inside cleanups.timer (#1874): not installed here",
                      self.alerts())

    def test_unknown_unit_still_not_installed(self):  # #2050 (c)
        p = os.path.join(self.t, "modules", "x", "nobody.timer")
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "w").close()
        self.fix["cards"]["70"]["body"] = "nobody.timer"
        self.run_tool()
        self.assertIn("nobody.timer is not installed here", self.alerts())

    def off_card(self, state="OPEN", listed=True):  # #2410
        p = os.path.join(self.t, "modules", "watchdog", "watchdog.timer")
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "w").close()
        with open(self.p("off.txt"), "w") as f:
            f.write("# header\n" + ("watchdog.timer 1970 no key yet\n" if listed else ""))
        self.fix["cards"]["70"]["body"] = "watchdog.timer"
        self.fix["cards"]["1970"] = {"state": state}  # read by api: not in list
        self.units["watchdog.timer"] = ["inactive", ""]

    def test_off_until_gate_open_no_finding(self):  # #2410 (a)
        self.off_card()
        r = self.run_tool(WQN_OFF_UNTIL=self.p("off.txt"))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("off on purpose until #1970 (no key yet)", read(self.p("said.70")))
        self.assertEqual(self.alerts(), "")

    def test_off_until_gate_closed_is_finding(self):  # #2410 (b)
        self.off_card("CLOSED")
        self.fix["issues"] = [{"number": 1970, "title": "k", "body": "",
                               "createdAt": ts(self.now), "state": "CLOSED"}]
        self.run_tool(WQN_OFF_UNTIL=self.p("off.txt"))
        self.assertIn("watchdog.timer is inactive", self.alerts())

    def test_off_until_unlisted_is_finding(self):  # #2410 (c)
        self.off_card(listed=False)
        self.run_tool(WQN_OFF_UNTIL=self.p("off.txt"))
        self.assertIn("watchdog.timer is inactive", self.alerts())

    def test_off_until_failed_is_finding(self):  # #2410 (d)
        self.off_card()
        self.units["watchdog.timer"] = ["failed", ""]
        self.run_tool(WQN_OFF_UNTIL=self.p("off.txt"))
        self.assertIn("watchdog.timer is failed", self.alerts())

    def ni_card(self, state="OPEN", listed=True):  # #2469
        p = os.path.join(self.t, "modules", "dev", "dev-app.service")
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "w").close()
        with open(self.p("ni.txt"), "w") as f:
            f.write("# h\n" + ("dev-app.service 1300 waits on split\n" if listed else ""))
        self.fix["cards"]["70"]["body"] = "dev-app.service"
        self.fix["cards"]["1300"] = {"state": state}

    def test_not_installed_listed_open_ok(self):  # #2469 (a)
        self.ni_card()
        r = self.run_tool(WQN_NOT_INSTALLED=self.p("ni.txt"))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("not installed on purpose (waits on #1300)", read(self.p("said.70")))
        self.assertEqual(self.alerts(), "")

    def test_not_installed_listed_closed_flagged(self):  # (b)
        self.ni_card("CLOSED")
        self.fix["issues"] = [{"number": 1300, "title": "k", "body": "",
                               "createdAt": ts(self.now), "state": "CLOSED"}]
        self.run_tool(WQN_NOT_INSTALLED=self.p("ni.txt"))
        self.assertIn("which is closed", self.alerts())

    def test_phase5_tick_units_listed(self):  # #2484
        real = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                            "modules", "claude", "continuous-work",
                            "not-installed-units.txt")
        self.ni_card()
        mod = os.path.join(self.t, "modules", "dev", "phase5-builds-tick.service")
        open(mod, "w").close()
        self.fix["cards"]["70"]["body"] = "phase5-builds-tick.service"
        self.fix["cards"]["2148"] = {"state": "OPEN"}
        # #2658: retired into "clock" (a user-jobs-fast.d job), so judged
        # by cleanups.timer, the lane's runner, not by a unit named clock.
        self.lane_job("user-jobs-fast.d", "phase5-builds-tick")
        self.units["cleanups.timer"] = ["active", ""]
        r = self.run_tool(WQN_NOT_INSTALLED=real)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        note = read(self.p("said.70"))
        self.assertIn("phase5-builds-tick.service", note)
        self.assertIn("runs inside cleanups.timer via clock job phase5-builds-tick", note)
        self.assertEqual(self.alerts(), "")

    def lane_job(self, lane, job):  # #2658: a job file in a fake clock lane
        p = os.path.join(self.t, "modules", "clock", lane, job)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "w").close()

    def folded_card(self, old):  # #2658: card names a unit retired into a lane
        p = os.path.join(self.t, "modules", "x", old + ".timer")
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "w").close()
        self.fix["cards"]["70"]["body"] = old + ".timer"

    def test_fast_lane_job_ok_via_cleanups(self):  # #2658 (a)
        self.folded_card("board-follow")
        self.lane_job("user-jobs-fast.d", "board-follow")
        self.units["cleanups.timer"] = ["active", ""]
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("runs inside cleanups.timer via clock job board-follow (#1728)",
                      read(self.p("said.70")))
        self.assertEqual(self.alerts(), "")

    def test_fast_lane_job_cleanups_inactive_finding(self):  # #2658 (b)
        self.folded_card("board-follow")
        self.lane_job("user-jobs-fast.d", "board-follow")
        self.units["cleanups.timer"] = ["inactive", ""]
        self.run_tool()
        self.assertFalse(os.path.exists(self.p("said.70")))
        self.assertIn("runs inside cleanups.timer via clock job board-follow (#1728): inactive",
                      self.alerts())

    def test_root_lane_job_judged_by_clock_timer(self):  # #2658 (c)
        self.folded_card("send-push-subs")
        self.lane_job("jobs.d", "send-push-subs")
        self.units["clock.timer"] = ["active", ""]
        self.run_tool()
        self.assertIn("runs inside clock.timer via clock job send-push-subs",
                      read(self.p("said.70")))

    def test_health_checks_unit_ok(self):  # #2658 (d): health-checks
        self.folded_card("check-app-from-other-host")
        self.lane_job("user-jobs-fast.d", "run-health-checks")
        self.units["cleanups.timer"] = ["active", ""]
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("runs inside cleanups.timer via clock job run-health-checks (#1728)",
                      read(self.p("said.70")))
        self.assertEqual(self.alerts(), "")

    def test_checks_conf_unit_ok(self):  # #2658 (e): checks.conf
        self.folded_card("claude-code-verify")
        self.lane_job("user-jobs-fast.d", "run-health-checks")
        self.units["cleanups.timer"] = ["active", ""]
        self.run_tool()
        self.assertIn("runs inside cleanups.timer via clock job run-health-checks (#1870)",
                      read(self.p("said.70")))
        self.assertEqual(self.alerts(), "")

    def test_job_in_no_lane_is_finding(self):  # #2658 (f)
        self.folded_card("board-follow")
        self.units["clock"] = ["active", "simple"]
        self.run_tool()
        self.assertIn("clock job board-follow is in no lane", self.alerts())

    def test_not_installed_unlisted_flagged(self):  # (c)
        self.ni_card(listed=False)
        self.run_tool(WQN_NOT_INSTALLED=self.p("ni.txt"))
        self.assertIn("dev-app.service is not installed here", self.alerts())

    def test_not_installed_unreadable_keeps_flag(self):  # (d)
        self.ni_card()
        del self.fix["cards"]["1300"]
        self.run_tool(WQN_NOT_INSTALLED=self.p("ni.txt"))
        self.assertIn("dev-app.service is not installed here", self.alerts())

    def test_vps_unit_ok_main_unit_flagged(self):  # #2535
        for u in ("vps-chk.timer", "vps-chk.service", "main-chk.timer"):
            p = os.path.join(self.t, "modules", "dev", u)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, "w").close()
        with open(self.p("timers.tsv"), "w") as f:
            f.write("# h\nvps-chk.timer\tkeep\tx\tvps\nmain-chk.timer\tkeep\ty\n")
        self.fix["cards"]["70"]["body"] = "vps-chk.timer vps-chk.service main-chk.timer"
        self.run_tool(WQN_TIMERS=self.p("timers.tsv"))
        self.assertIn("main-chk.timer is not installed here", self.alerts())
        self.assertNotIn("vps-chk", self.alerts())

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

    def test_note_posts_with_service_voice(self):  # #2013
        self.run_tool()
        self.assertEqual(read(self.p("voice.70")), "L4 service")

    def test_note_passes_evidence_gate(self):  # #1652
        sys.path.insert(0, os.path.dirname(TOOL))
        import claim_gate
        open(self.p("deploy.log"), "w").close()  # note says "merged ..": a claim
        self.run_tool()
        note = read(self.p("said.70"))
        self.assertIn("merged", note)
        self.assertIn("\nEvidence: ", note)
        self.assertIn(" o/code#5", note)  # the merged PR
        keys = ("HOME", "GH", "STATE_DIR", "CLAIM_GATE_HOOK")
        old = {k: os.environ.get(k) for k in keys}
        os.environ.update({"HOME": self.t, "GH": self.p("gh"),
                           "CLAIM_GATE_HOOK": self.p("no-model-hook")})  # entries only
        os.environ.pop("STATE_DIR", None)
        try:
            self.assertEqual(claim_gate.check(note, "write-qa-notes"), [])
            bare = "\n".join(l for l in note.splitlines() if not l.startswith("Evidence:"))
            self.assertTrue(claim_gate.check(bare, "write-qa-notes"))
        finally:
            for k, v in old.items():
                if v is None:
                    os.environ.pop(k, None)
                else:
                    os.environ[k] = v

    def test_note_has_deploy_time_and_is_short(self):
        self.fix["reactions"]["70"] = [{"content": "+1", "type": "User",
                                        "created_at": ts(self.now - 3600)}]
        self.run_tool()
        note = read(self.p("said.70"))
        self.assertIn("Deploy: PR ", note)
        self.assertIn(" live since ", note)  # first deploy AFTER the merge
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
        self.assertIn("Deploy: PR ", read(self.p("said.70")))
        log = open(self.p("gh.log")).read().splitlines()
        prl = [l for l in log if l.startswith("pr list")]
        self.assertTrue(prl)
        self.assertFalse([l for l in prl if "-R o/r " in l + " "])

    def test_cards_read_in_worker_repo_with_split(self):
        # B9b (#1692): QA-note cards are worker cards; MANAGER_REPO set
        # must not move the card reads to the manager repo.
        with open(self.p("board.env"), "a") as f:
            f.write("MANAGER_REPO=o/mgr\n")
        self.run_tool()
        log = open(self.p("gh.log")).read()
        self.assertIn("repos/o/r/issues/70", log)
        self.assertNotIn("o/mgr", log)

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

    def noted(self, age_h):
        with open(self.p("qa.tsv.notes"), "w") as f:
            f.write(f"70\t{int(self.now - age_h * 3600)}\n")

    def test_error_before_last_note_does_not_block(self):  # #2220
        self.noted(12)  # last note 12 h ago, after the deploy (19 h)
        self.journal = {"comms-app.service": [[self.now - 15 * 3600, "old boom"]]}
        r = self.run_tool(QA_NOTE_HOURS="10")
        note = read(self.p("said.70"))
        self.assertIn("Journal errors since the last note: comms-app.service 0", note)
        self.assertEqual(self.alerts(), "", r.stdout)

    def test_error_after_last_note_still_alerts(self):  # #2220
        self.noted(12)
        self.journal = {"comms-app.service": [[self.now - 2 * 3600, "new boom"]]}
        self.run_tool(QA_NOTE_HOURS="10")
        self.assertIn("1 journal error(s) in comms-app.service since the last note",
                      self.alerts())
        self.assertFalse(os.path.exists(self.p("said.70")))

    def test_no_last_note_counts_since_deploy(self):  # #2220: old behaviour
        self.journal = {"comms-app.service": [[self.now - 18 * 3600, "boom"]]}
        self.run_tool()
        self.assertIn("1 journal error(s) in comms-app.service since deploy",
                      self.alerts())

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

    def bug(self, n=90):
        return {"number": n, "title": "broke after #70", "body": "", "state": "OPEN",
                "labels": [{"name": "bug"}], "createdAt": ts(self.now - 3600)}

    def flagged(self, title, body=""):
        b = self.bug()
        b["title"], b["body"] = title, body
        self.fix["issues"] = [b]
        self.run_tool()
        return "#70: open bug #90" in self.alerts()

    def test_passing_mentions_do_not_flag(self):  # #1547: the 4 real false flags
        for title, body in (
                ("fix-run ignores stat after PR #70 rebase", ""),
                ("batch PR gate", "Batch PR members:\n- #68 #69 #70 #71"),
                ("watchdog alarm repeats", "Past alarm fixes: #70, #66, #67"),
                ("alarm streak", "see PR 70 and the earlier one"),
                ("alarm streak", "we looked at #70 once")):
            with self.subTest(title=title, body=body):
                self.assertFalse(self.flagged(title, body))

    def test_real_references_still_flag(self):  # #1547
        for title, body in (("X broke again (#70)", ""),
                            ("X broke", "text\nfrom #70\nmore"),
                            ("X broke", "Card: #70"),
                            ("X broke", "- Verify card #70"),
                            ("X broke", "regression of #70")):
            with self.subTest(title=title, body=body):
                self.assertTrue(self.flagged(title, body))

    def test_bug_in_verify_is_fixed_not_a_finding(self):  # #1341
        self.fix["issues"] = [self.bug()]
        self.fix["board"] = {"90": "Verify"}
        self.run_tool()
        self.assertEqual(self.alerts(), "")
        self.assertIn("- Bugs naming this card: #90 fixed (in Verify).", read(self.p("said.70")))
        self.assertEqual(len(read(self.p("said.70")).splitlines()), 9)

    def test_bug_in_now_still_alerts(self):  # #1341
        self.fix["issues"] = [self.bug()]
        self.fix["board"] = {"90": "Now"}
        self.run_tool()
        self.assertIn("#70: open bug #90", self.alerts())
        self.assertFalse(os.path.exists(self.p("said.70")))

    def test_bug_unreadable_board_still_alerts(self):  # #1341: fail closed
        self.fix["issues"] = [self.bug()]
        self.run_tool(WQN_CARDS_CMD="false")
        self.assertIn("#70: open bug #90", self.alerts())

    def test_kept_file_holds_every_note_claim(self):  # #1676
        self.fix["issues"] = [self.bug(), {
            "number": 95, "title": "more", "body": "(from #70)", "state": "OPEN",
            "labels": [], "createdAt": ts(self.now - 3600)}]
        self.fix["board"] = {"90": "Verify", "95": "Done"}
        self.run_tool()
        note = read(self.p("said.70"))
        ev = [l for l in note.splitlines() if l.startswith("Evidence: ")][0]
        kept = [w for w in ev.split() if w.endswith(".txt")][0]
        text = read(kept)
        bullets = [l for l in note.splitlines() if l.startswith("- ")]
        self.assertEqual(len(bullets), 6)
        for b in bullets:
            self.assertIn(b + "\n", text)
        self.assertIn("#90 fixed (in Verify)", text)
        self.assertIn("#95 fixed (in Done)", text)
        self.assertRegex(text, r"\d+ h into the watch")
        self.assertIn("user comments since: 0", text)  # raw counts stay

    def test_followup_in_done_is_not_a_finding(self):  # #1341
        self.fix["issues"] = [{"number": 95, "title": "more", "body": "(from #70)",
                               "state": "OPEN", "labels": [],
                               "createdAt": ts(self.now - 3600)}]
        self.fix["board"] = {"95": "Done"}
        self.run_tool()
        self.assertEqual(self.alerts(), "")
        self.assertIn("#95 fixed (in Done)", read(self.p("said.70")))

    def test_qa_note_traceback_keeps_cause(self):  # #3100
        fake = self.p("tb-board")
        with open(fake, "w") as f:
            f.write("#!/bin/sh\n[ \"$1\" = qa-note ] || exit 0\n"
                    "echo 'Traceback (most recent call last):' >&2\n"
                    "i=0; while [ $i -lt 28 ]; do echo \"  File \\\"/x/tools/board\\\", "
                    "line $i, in m\" >&2; i=$((i+1)); done\n"
                    "echo 'RuntimeError: qa-note cause 3100' >&2; exit 1\n")
        os.chmod(fake, 0o755)
        r = self.run_tool(WQN_BOARD=fake)
        line = [l for l in r.stderr.splitlines() if "note refused" in l]
        self.assertEqual(len(line), 1, r.stderr)
        self.assertIn("RuntimeError: qa-note cause 3100", line[0])

    def test_qa_note_failure_no_mark(self):
        r = self.run_tool(FAKE_SAY_FAIL="1")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)  # #1752: not a failed run
        self.assertIn("gate refused the note", self.alerts())  # #1752
        self.assertIn("#70: note refused, still due", r.stderr)  # #3049
        self.assertNotIn("note refused", r.stdout)
        self.assertNotIn("cards failed", r.stderr)  # one card: no count line
        self.assertFalse(self.marked("70"))

    def test_negative_finding_quotes_kept_search_output(self):  # #1752
        self.run_tool()
        note = read(self.p("said.70"))
        self.assertIn("Follow-up cards", note)
        q = [l for l in note.splitlines() if "command output in evidence 1 says" in l]
        self.assertEqual(len(q), 2, note)  # follow-ups and bugs
        for l in q:
            quote = l.split('says "', 1)[1].rsplit('"', 1)[0]
            ev = note.rsplit("Evidence: ", 1)[1].split()[0]
            self.assertIn(quote, read(ev))  # the kept file holds the quoted output
            self.assertIn("$ search", read(ev))  # and the search itself

    def test_unreadable_card_named_on_stderr(self):  # #3049
        self.fix["fail_cards"] = ["70"]
        r = self.run_tool()
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("#70: could not read the card", r.stderr)
        self.assertNotIn("could not read", r.stdout)

    def test_two_failed_cards_end_with_a_count(self):  # #3049
        self.set_qa(["70", "71"])
        self.fix["fail_cards"] = ["70", "71"]
        r = self.run_tool()
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        last = r.stderr.strip().splitlines()[-1]
        self.assertEqual(last, "write-qa-notes: 2 cards failed: #70 #71")

    def test_good_run_leaves_stderr_empty(self):  # #3049
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(r.stderr, "")

    def test_failing_alert_goes_to_stderr(self):  # #3049
        self.comment("70", "hello?")
        r = self.run_tool(FAKE_TRACEBACK="1")
        self.assertIn("alert not queued", r.stderr)
        self.assertNotIn("alert not queued", r.stdout)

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

    def test_dead_user_bus_is_not_not_installed(self):  # #1841
        self.units = {}  # system scope answers not-found
        r = self.run_tool(FAKE_BUS_DOWN="1")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertNotIn("not installed here", self.alerts())
        self.assertNotIn("something new", self.alerts())
        self.assertIn("unknown (systemctl --user rc 1: Failed to connect",
                      r.stdout)
        self.assertFalse(os.path.exists(self.p("said.70")))
        self.assertEqual(self.alerts().count("cannot read units"), 1)
        self.assertFalse(self.marked("70"))

    def test_failed_secretary_logs_traceback_last_line(self):  # #2068
        self.comment("70", "hello?")
        r = self.run_tool(FAKE_TRACEBACK="1")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("alert not queued", r.stderr)
        self.assertIn("sqlite3.OperationalError: database is locked", r.stderr)
        self.assertNotIn("alert queued", r.stdout)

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

    def three_due(self):
        self.set_qa(["70", "71", "72"])
        self.fix["cards"]["72"] = {"title": "c card", "body": "text"}

    def test_budget_zero_posts_nothing_and_reruns(self):
        self.three_due()
        r = self.run_tool("--hourly", WQN_BUDGET="0")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        for n in ("70", "71", "72"):
            self.assertIn(f"#{n}: left for next run (budget)", r.stdout)
            self.assertFalse(self.marked(n))
        # .last = now - 55 min + 2 min: the tick 2 min on runs again
        os.remove(self.p("gh.log"))
        r = self.run_tool("--hourly", WQN_NOW=str(self.now + 130), WQN_BUDGET="0")
        self.assertIn("left for next run", r.stdout)
        r = self.run_tool("--hourly", WQN_NOW=str(self.now + 130), WQN_BUDGET="0")
        self.assertEqual(r.stdout, "")  # 2nd tick in the same instant: gated

    def test_budget_hit_after_first_card(self):
        self.three_due()
        r = self.run_tool(WQN_BUDGET="1", FAKE_SAY_SLEEP="2")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue(self.marked("70"))  # begun: finished, marked
        self.assertIn("#71: left for next run (budget)", r.stdout)
        self.assertIn("#72: left for next run (budget)", r.stdout)
        self.assertFalse(self.marked("71") or self.marked("72"))
        self.assertFalse(os.path.exists(self.p("said.71")))

    def test_hung_journalctl_budget_leaves_late_cards(self):  # #3741
        # each card costs 2 s (two journalctl scopes, 1 s timeout each);
        # the 3 s budget ends the run long before 5 cards are done
        self.set_qa(["70", "71", "72", "73", "74"])
        for n in ("72", "73", "74"):
            self.fix["cards"][n] = {"title": "c card", "body": "text"}
        t0 = time.monotonic()
        r = self.run_tool("--hourly", WQN_BUDGET="3", WQN_CALL_TIMEOUT="1",
                          FAKE_JOURNAL_SLEEP="60", OUTER="40")
        self.assertLess(time.monotonic() - t0, 12)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("#74: left for next run (budget)", r.stdout)
        self.assertNotIn("#70: left for next run", r.stdout)
        # .last = now - 55 min + 2 min: the next tick runs again
        last = int(read(self.p("state/write-qa-notes.last")))
        self.assertLess(abs(last - (time.time() - 55 * 60 + 120)), 60)

    def test_hung_gh_ends_run(self):  # #3741
        t0 = time.monotonic()
        r = self.run_tool(WQN_CALL_TIMEOUT="1", FAKE_GH_SLEEP="60", OUTER="40")
        self.assertLess(time.monotonic() - t0, 12)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("timed out", r.stderr)

    def test_hung_qa_note_names_card(self):  # #3741
        fake = self.p("hang-board")
        with open(fake, "w") as f:
            f.write("#!/bin/sh\n[ \"$1\" = qa-note ] || exit 0\nsleep 60\n")
        os.chmod(fake, 0o755)
        t0 = time.monotonic()
        r = self.run_tool(WQN_BOARD=fake, WQN_CALL_TIMEOUT="1", OUTER="40")
        self.assertLess(time.monotonic() - t0, 12)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        line = [l for l in r.stderr.splitlines() if l.startswith("#70: note refused")]
        self.assertEqual(len(line), 1, r.stderr)
        self.assertIn("timed out", line[0])
        self.assertFalse(self.marked("70"))

    def test_hung_add_local_ends_run(self):  # #3741
        self.comment("70", "hello?")
        t0 = time.monotonic()
        r = self.run_tool(WQN_CALL_TIMEOUT="1", FAKE_ADD_SLEEP="60", OUTER="40")
        self.assertLess(time.monotonic() - t0, 12)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("alert not queued", r.stderr)
        self.assertIn("timed out", r.stderr)

    def test_not_due_does_nothing(self):
        self.since = self.now - 3600  # 1 h in: no note due
        self.set_qa(["70"])
        r = self.run_tool()
        self.assertEqual((r.returncode, r.stdout), (0, ""))
        self.assertFalse(os.path.exists(self.p("gh.log")))


    def test_memory_peak_with_big_issue_list(self):
        """#1624: 500 issues with 20 kB bodies (10 MB of gh output) must
        not push the tool's peak far above its bare start. The fake gh
        for `issue list` is a plain `cat` so its own memory is tiny."""
        rows = [{"number": 100 + i, "title": "t%d" % i, "body": "x" * 20000 + " (from #70)",
                 "createdAt": ts(self.now - 3600), "state": "OPEN", "labels": []}
                for i in range(500)]
        with open(self.p("issues.txt"), "w") as f:
            f.write("".join(json.dumps(r) + "\n" for r in rows))
        os.rename(self.p("gh"), self.p("gh.py"))
        with open(self.p("gh"), "w") as f:
            f.write('#!/bin/sh\nD=$(dirname "$0")\n'
                    'if [ "$1 $2" = "issue list" ]; then cat "$D/issues.txt"; exit 0; fi\n'
                    'exec python3 "$D/gh.py" "$@"\n')
        os.chmod(self.p("gh"), 0o755)
        # a fresh process, so RUSAGE_CHILDREN is this run alone (it is a
        # running maximum over everything the process ever waited for)
        wrap = ("import resource,subprocess,sys;"
                "r=subprocess.run(sys.argv[1:],capture_output=True,text=True);"
                "sys.stdout.write(r.stdout);"
                "sys.stderr.write('PEAK_KB=%d'%resource.getrusage("
                "resource.RUSAGE_CHILDREN).ru_maxrss)")
        r = self.run_tool("--dry-run", GH=self.p("gh"), WRAP=wrap)
        self.assertIn("follow-up card #100", r.stdout)  # the slimmed body still matches
        peak_mb = int(r.stderr.rsplit("PEAK_KB=", 1)[1]) / 1024
        self.assertLess(peak_mb, LIMIT_MB, "peak %.0f MB" % peak_mb)


REPO = os.path.join(HERE, "..")
RETIRED_DIR = os.path.join(REPO, "modules", "claude", "continuous-work",
                           "retired-units.d")
# #3436, #3451: every line must resolve to a runner (no exemptions).
NO_RUNNER = set()


def unresolved(folder):
    """#3436: retired-units.d lines whose NEW gives no runner: neither a
    .timer/.service unit nor a clock-lane job (lane_runner finds none)."""
    import importlib.machinery, importlib.util
    ld = importlib.machinery.SourceFileLoader("wqn3436", TOOL)
    w = importlib.util.module_from_spec(importlib.util.spec_from_loader("wqn3436", ld))
    ld.exec_module(w)
    bad = []
    for name in sorted(os.listdir(folder)):
        for line in open(os.path.join(folder, name)):
            p = line.split()
            if len(p) < 3 or p[0].startswith("#"):
                continue
            runner, _ = w.lane_runner(p[0], p[1])
            if not runner:
                bad.append(p[0])
    return bad


class RetiredLinesResolve(unittest.TestCase):  # #3436
    def test_real_folder_every_line_has_a_runner(self):
        self.assertEqual(sorted(set(unresolved(RETIRED_DIR)) - NO_RUNNER), [])
        self.assertEqual(unresolved(RETIRED_DIR), sorted(NO_RUNNER))

    def test_temp_copy_with_bad_new_fails(self):
        t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, t)
        d = os.path.join(t, "r")
        shutil.copytree(RETIRED_DIR, d)
        with open(os.path.join(d, "pain-spotcheck"), "w") as f:
            f.write("pain-spotcheck pain-scorer 3211\n")
        with open(os.path.join(d, "zz-bogus"), "w") as f:
            f.write("zz-bogus no-such-job 3436\n")
        self.assertIn("pain-spotcheck", unresolved(d))
        self.assertIn("zz-bogus", unresolved(d))


if __name__ == "__main__":
    unittest.main()
