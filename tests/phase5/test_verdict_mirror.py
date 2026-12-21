"""Tests for modules/phase5/verdict_mirror.py (#1875).
Run: python3 -I tests/phase5/test_verdict_mirror.py
Env VERDICT_MIRROR_PATH points at a mutant copy (tools/run-mutation)."""
import importlib.util
import os
import shutil
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


vm = load("verdict_mirror", os.environ.get(
    "VERDICT_MIRROR_PATH", os.path.join(ROOT, "modules", "phase5", "verdict_mirror.py")))
guard = load("guard", os.path.join(ROOT, "modules", "claude", "continuous-work",
                                   "guard-protected-merge.py"))
HEAD = "a" * 40
OLD = "b" * 40
OKV = {"sha": HEAD, "verdict": "ok", "reason": "tests pass"}


class Mirror(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.out = os.path.join(self.d, "outbox")
        self.posted = []
        self.word("new")

    def tearDown(self):
        shutil.rmtree(self.d)

    def word(self, w):
        os.makedirs(os.path.join(self.d, "cutover"), exist_ok=True)
        with open(os.path.join(self.d, "cutover", "review"), "w") as f:
            f.write(w + "\n")

    def mirror(self, v=OKV, head=HEAD):
        return vm.mirror_verdict(self.out, 7, v, head, self.posted.append,
                                 lambda b: False, state=self.d)

    def test_guard_accepts_the_comment(self):
        self.assertEqual(self.mirror(), "posted")
        body = self.posted[0]
        self.assertTrue(body.startswith("Manager: OK on " + HEAD))
        review = {"body": body, "commit_id": HEAD, "user": {"login": "boss"},
                  "submitted_at": "2026-12-18T10:00:00Z"}

        def fake_gh(args, cwd):
            if args[:2] == ["pr", "view"]:
                return {"number": 7, "headRefOid": HEAD,
                        "url": "https://github.com/o/r/pull/7"}
            if args[-1].endswith("/files"):
                return [[{"filename": ".github/CODEOWNERS"}]]
            if args[-1].endswith("/reviews"):
                return [[review]]
            return [[]]
        guard.gh, guard.manager_login = fake_gh, lambda: "boss"
        guard._deadline[0] = time.monotonic() + 30
        self.assertEqual(guard.check("7", None, ROOT), (7, True))
        # control: without the review the guard denies
        review["body"] = "looks fine"
        with self.assertRaises(guard.Deny):
            guard.check("7", None, ROOT)

    def test_stale_sha_posts_nothing(self):
        self.assertEqual(self.mirror(head=OLD), "stale")
        self.assertEqual(self.posted, [])

    def test_changes_posts_nothing(self):
        self.assertEqual(self.mirror(dict(OKV, verdict="changes")), "changes")
        self.assertEqual(self.posted, [])

    def test_switch_old_and_shadow_post_nothing(self):
        for w in ("old", "shadow"):
            self.word(w)
            self.assertEqual(self.mirror(), "skipped")
        self.assertEqual(self.posted, [])
        self.assertFalse(os.path.exists(self.out))

    def test_replay_posts_once(self):
        self.assertEqual(self.mirror(), "posted")
        self.assertEqual(self.mirror(), "already")
        self.assertEqual(len(self.posted), 1)

    def test_bad_sha_is_stale(self):
        self.assertEqual(self.mirror(dict(OKV, sha="abc"), head="abc"), "stale")


if __name__ == "__main__":
    unittest.main()
