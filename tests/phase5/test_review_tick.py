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

    def test_main_without_repo_exits_nonzero(self):
        os.environ.pop("PHASE5_PR_REPO", None)
        self.assertEqual(rt.main(), 2)


if __name__ == "__main__":
    unittest.main()
