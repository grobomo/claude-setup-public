"""Tests for modules/phase5/review_tick.py (#2163).
Run: python3 -I tests/phase5/test_review_tick.py
Env REVIEW_TICK_PATH points at a mutant copy (tools/run-mutation)."""
import importlib.util
import json
import os
import shutil
import stat
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
P = os.environ.get("REVIEW_TICK_PATH", os.path.join(ROOT, "modules", "phase5", "review_tick.py"))
spec = importlib.util.spec_from_file_location("review_tick", P)
rt = importlib.util.module_from_spec(spec)
# a mutant copy lives elsewhere: its sibling modules and checker come from the repo
rt.__dict__["__file__"] = os.path.join(ROOT, "modules", "phase5", "review_tick.py")
spec.loader.exec_module(rt)

NOW = int(time.time())
S_FILE, PLAIN_FILE = "tools/self-merge-pr", "wiki/README.md"


def iso(t):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(t))


FAKE_GH = """#!/bin/sh
# fake gh: GET-like reads only (pr list, pr view); anything else is logged and fails
echo "$*" >> "$FAKE_GH_DIR/calls"
if [ "$3" != "-R" ] || [ "$4" != "o/r" ]; then echo "no -R: $*" >&2; exit 98; fi
if [ "$1 $2" = "pr list" ]; then cat "$FAKE_GH_DIR/list.json"; exit 0; fi
if [ "$1 $2" = "pr view" ]; then cat "$FAKE_GH_DIR/view-$5.json"; exit 0; fi
echo "WRITE $*" >> "$FAKE_GH_DIR/writes"
exit 99
"""


class FakeHub:
    """get/post like HubClient. /verdicts ignores the sha query on purpose:
    it serves every verdict of the PR, so only the code's own sha check
    keeps a stale verdict out."""
    def __init__(self, verdicts):
        self.verdicts, self.by_key, self.posts, self.gets = verdicts, {}, [], []

    def get(self, path):
        self.gets.append(path)
        sha = path.split("sha=")[1]
        return 200, {"verdicts": self.verdicts.get(sha, self.verdicts.get("*" + sha[0], []))}

    def post(self, path, body, key=None):
        self.posts.append(path)
        if key in self.by_key:
            return 200, self.by_key[key]
        self.by_key[key] = {"path": path, "body": body}
        return 201, self.by_key[key]


def review(state, sha, t=NOW - 600):
    return {"state": state, "commit": {"oid": sha}, "submittedAt": iso(t),
            "author": {"login": "mgr"}}


def view(sha, reviews, green=NOW - 7200, files=(S_FILE,)):
    return {"headRefOid": sha, "files": [{"path": f} for f in files], "reviews": reviews,
            "statusCheckRollup": [{"conclusion": "SUCCESS", "completedAt": iso(green)}]}


def vd(sha, v):
    return {"sha": sha, "verdict": v, "at": NOW - 300}


class Tick(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.state = os.path.join(self.d, "state")
        os.makedirs(os.path.join(self.state, "cutover"))
        self.gd = os.path.join(self.d, "gh")
        os.makedirs(self.gd)
        g = os.path.join(self.gd, "gh")
        with open(g, "w") as f:
            f.write(FAKE_GH)
        os.chmod(g, os.stat(g).st_mode | stat.S_IXUSR)
        self.old_env = dict(os.environ)
        os.environ["PATH"] = self.gd + ":" + os.environ["PATH"]
        os.environ["FAKE_GH_DIR"] = self.gd
        self.addCleanup(lambda: (os.environ.clear(), os.environ.update(self.old_env)))
        self.rd = os.path.join(self.d, "reviews")
        os.makedirs(self.rd)
        os.environ["REVIEW_DIR"] = self.rd
        os.environ.pop("STATE_DIR", None)
        A, B, C, D, E = ("a" * 40, "b" * 40, "c" * 40, "d" * 40, "e" * 40)
        self.sha = dict(zip("ABCDE", (A, B, C, D, E)))
        views = {
            1: view(A, [review("CHANGES_REQUESTED", A)]),
            2: view(B, [review("APPROVED", B)]),
            3: view(C, [review("APPROVED", C)]),
            4: view(D, [review("APPROVED", D)]),
            5: view(E, [review("APPROVED", E)]),           # new head after a push
            6: view("f" * 40, [review("APPROVED", "f" * 40)], files=(PLAIN_FILE,)),  # not tier S
        }
        with open(os.path.join(self.gd, "list.json"), "w") as f:
            json.dump([{"number": n} for n in views], f)
        for n, v in views.items():
            with open(os.path.join(self.gd, "view-%d.json" % n), "w") as f:
                json.dump(v, f)
        old_e = "0" * 40
        self.hub = FakeHub({A: [vd(A, "approve")], B: [vd(B, "reject")], D: [vd(D, "approve")],
                            "*e": [vd(old_e, "approve")]})  # PR5: only an OLD sha has a verdict

    def switch(self, word):
        with open(os.path.join(self.state, "cutover", "review"), "w") as f:
            f.write(word + "\n")

    def tick(self):
        return rt.tick(self.hub, NOW, self.state, repo="o/r")

    def writes(self):
        return os.path.exists(os.path.join(self.gd, "writes"))

    def test_old_gives_no_reads_no_writes(self):
        for w in ("old", "new"):
            self.switch(w)
            self.assertEqual(self.tick(), [])
        self.assertEqual((self.hub.gets, self.hub.posts), ([], []))
        self.assertFalse(os.path.exists(os.path.join(self.gd, "calls")))

    def test_classes_exact(self):
        self.switch("shadow")
        rows = self.tick()
        got = {r["key"]: r["class"] for r in rows}
        s = self.sha
        self.assertEqual(got, {"1@" + s["A"]: "unsafe", "2@" + s["B"]: "differs",
                               "3@" + s["C"]: "missing", "4@" + s["D"]: "match",
                               "5@" + s["E"]: "missing"})
        self.assertEqual(len(self.hub.by_key), 5)
        self.assertEqual(set(self.hub.posts), {"/journal"})

    def test_second_tick_writes_no_duplicates(self):
        self.switch("shadow")
        self.assertEqual(len(self.tick()), 5)
        self.assertEqual(self.tick(), [])
        self.assertEqual(len(self.hub.by_key), 5)

    def test_no_gh_write(self):
        self.switch("shadow")
        self.tick()
        self.assertFalse(self.writes())
        with open(os.path.join(self.gd, "calls")) as f:
            for line in f:
                self.assertTrue(line.startswith(("pr list", "pr view")), line)
        for bad in (["pr", "review", "1"], ["api", "-X", "POST", "x"], ["pr", "merge", "1"]):
            with self.assertRaises(ValueError):
                rt.gh_json(bad, "o/r")
        self.assertFalse(self.writes())  # refused before gh ran

    def test_every_gh_call_has_repo(self):
        self.switch("shadow")
        self.tick()
        with open(os.path.join(self.gd, "calls")) as f:
            lines = f.read().splitlines()
        self.assertTrue(lines)
        for line in lines:
            self.assertEqual(line.split()[2:4], ["-R", "o/r"], line)
        with self.assertRaises(ValueError):
            rt.gh_json(["pr", "list"], None)

    # --- #3074: .ok files, send-back comments, merged PRs, capped heads
    def put(self, n, v):
        with open(os.path.join(self.gd, "view-%d.json" % n), "w") as f:
            json.dump(v, f)
        with open(os.path.join(self.gd, "list.json")) as f:
            lst = json.load(f)
        lst = [x for x in lst if x["number"] != n]
        lst.append({"number": n, "state": v.pop("_state", "OPEN"),
                    "closedAt": v.pop("_closed", None)})
        with open(os.path.join(self.gd, "list.json"), "w") as f:
            json.dump(lst, f)

    def only(self, *keep):
        with open(os.path.join(self.gd, "list.json"), "w") as f:
            json.dump([], f)

    def run_one(self, n, v, login="mgr"):
        self.only()
        self.put(n, v)
        self.switch("shadow")
        prs, rev = rt.read_github(login, rt.gh_json, "o/r", NOW, self.state)
        return prs, rev

    def ok_file(self, n, sha, t=NOW - 600):
        f = os.path.join(self.rd, "pr-%d-%s.ok" % (n, sha[:12]))
        open(f, "w").close()
        os.utime(f, (t, t))

    def cview(self, sha, comments, **kw):
        v = view(sha, [], **kw)
        v["comments"] = comments
        v["commits"] = [{"oid": sha, "committedDate": iso(NOW - 3000)}]
        return v

    def test_ok_file_for_head_is_ok(self):
        sha = "1" * 40
        self.ok_file(7, sha)
        _, rev = self.run_one(7, self.cview(sha, []))
        self.assertEqual([(r["verdict"], r["sha"], r["at"]) for r in rev], [("ok", sha, NOW - 600)])

    def test_ok_file_for_other_head_is_nothing(self):
        self.ok_file(7, "2" * 40)
        _, rev = self.run_one(7, self.cview("1" * 40, []))
        self.assertEqual(rev, [])

    def test_send_back_after_head_commit_is_changes(self):
        sha = "1" * 40
        c = [{"author": {"login": "mgr"}, "createdAt": iso(NOW - 1000),
              "body": "[claude] review: changes\nfix x"}]
        _, rev = self.run_one(7, self.cview(sha, c))
        self.assertEqual([(r["verdict"], r["sha"]) for r in rev], [("changes", sha)])

    def test_send_back_picks_commit_before_comment(self):
        a, b = "1" * 40, "2" * 40
        v = self.cview(b, [{"author": {"login": "mgr"}, "createdAt": iso(NOW - 2000),
                            "body": "<!-- manager: changes -->"}])
        v["commits"] = [{"oid": a, "committedDate": iso(NOW - 3000)},
                        {"oid": b, "committedDate": iso(NOW - 1000)}]
        _, rev = self.run_one(7, v)
        self.assertEqual([(r["verdict"], r["sha"]) for r in rev], [("changes", a)])

    def test_fixed_comment_and_other_author_are_nothing(self):
        sha = "1" * 40
        c = [{"author": {"login": "mgr"}, "createdAt": iso(NOW - 1000),
              "body": "Fixed [claude] review: changes"},
             {"author": {"login": "worker"}, "createdAt": iso(NOW - 900),
              "body": "[claude] review: changes"}]
        _, rev = self.run_one(7, self.cview(sha, c))
        self.assertEqual(rev, [])

    def test_commented_review_alone_is_nothing(self):
        sha = "1" * 40
        v = self.cview(sha, [])
        v["reviews"] = [review("COMMENTED", sha)]
        _, rev = self.run_one(7, v)
        self.assertEqual(rev, [])

    def test_merged_1h_ago_with_ok_is_compared(self):
        sha = "1" * 40
        self.ok_file(7, sha)
        v = self.cview(sha, [])
        v["_state"], v["_closed"] = "MERGED", iso(NOW - 3600)
        self.only()
        self.put(7, v)
        self.switch("shadow")
        rows = self.tick()
        self.assertEqual({r["key"]: r["class"] for r in rows}, {"7@" + sha: "missing"})

    def test_merged_long_ago_is_skipped(self):
        sha = "1" * 40
        self.ok_file(7, sha)
        v = self.cview(sha, [])
        v["_state"], v["_closed"] = "MERGED", iso(NOW - 4 * 3600)
        prs, _ = self.run_one(7, v)
        self.assertEqual(prs, [])

    def test_capped_head_gives_no_row(self):
        sha = "1" * 40
        self.ok_file(7, sha)
        os.makedirs(os.path.join(self.state, "review-agent"))
        with open(os.path.join(self.state, "review-agent", "capped.jsonl"), "w") as f:
            f.write(json.dumps({"sha": sha}) + "\nnot json\n")
        self.only()
        self.put(7, self.cview(sha, []))
        self.switch("shadow")
        self.assertEqual(self.tick(), [])

    def test_no_capped_file_is_none_capped(self):
        self.assertEqual(rt.capped_heads(self.state), set())

    def test_capped_default_dir_is_xdg_state(self):
        # #3088: STATE_DIR and state both empty -> XDG_STATE_HOME/claude-setup
        x = os.path.join(self.d, "xdg")
        os.makedirs(os.path.join(x, "claude-setup", "review-agent"))
        with open(os.path.join(x, "claude-setup", "review-agent", "capped.jsonl"), "w") as f:
            f.write(json.dumps({"sha": "9" * 40}) + "\n")
        os.environ["XDG_STATE_HOME"] = x
        self.assertEqual(rt.capped_heads(), {"9" * 40})
        os.environ["STATE_DIR"] = self.state  # set: unchanged, wins
        self.assertEqual(rt.capped_heads(), set())

    def test_main_without_login_exits_2_one_line(self):
        import contextlib, io
        os.environ["PHASE5_PR_REPO"] = "o/r"
        os.environ.pop("PHASE5_MANAGER_LOGIN", None)
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(rt.main(), 2)
        self.assertEqual(len(err.getvalue().splitlines()), 1)
        self.assertIn("PHASE5_MANAGER_LOGIN", err.getvalue())

    def test_send_back_rule_matches_route_prs(self):
        with open(os.path.join(ROOT, "tools", "route-prs")) as f:
            src = f.read()
        self.assertIn('MARKER = "%s"' % rt.MARKER, src)
        for p in rt.PREFIXES:
            self.assertIn('"%s"' % p, src)
        self.assertIn("PREFIXES = (" + ", ".join('"%s"' % p for p in rt.PREFIXES) + ")", src)

    def test_main_without_repo_exits_nonzero(self):
        os.environ.pop("PHASE5_PR_REPO", None)
        self.assertEqual(rt.main(), 2)


if __name__ == "__main__":
    unittest.main()
