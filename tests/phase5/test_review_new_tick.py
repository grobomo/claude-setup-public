"""Tests for modules/phase5/review_new_tick.py (card 3338, part of #1728).
Run: python3 -I tests/phase5/test_review_new_tick.py
Env REVIEW_NEW_TICK_PATH points at a mutant copy (tools/run-mutation)."""
import atexit
import importlib.util
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
P = os.environ.get("REVIEW_NEW_TICK_PATH",
                   os.path.join(ROOT, "modules", "phase5", "review_new_tick.py"))
spec = importlib.util.spec_from_file_location("review_new_tick", P)
rt = importlib.util.module_from_spec(spec)
# a mutant copy lives elsewhere: its sibling modules come from the repo
rt.__dict__["__file__"] = os.path.join(ROOT, "modules", "phase5", "review_new_tick.py")
spec.loader.exec_module(rt)

NOW = 1800000000
CI = [{"conclusion": "", "state": "PENDING"}]


def state(word):
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    os.makedirs(os.path.join(d, "cutover"))
    with open(os.path.join(d, "cutover", "review"), "w") as f:
        f.write(word + "\n")
    return d


class FakeHub:
    """post() replays by Idempotency-Key (200), else makes the task (201)."""
    def __init__(self):
        self.tasks, self.keys, self.calls = [], {}, []

    def get(self, path):
        self.calls.append(("GET", path))
        return 200, {}

    def post(self, path, body, key=None):
        self.calls.append(("POST", path))
        if key in self.keys:
            return 200, self.keys[key]
        t = dict(body, id="t%d" % (len(self.tasks) + 1), key=key)
        self.tasks.append(t)
        self.keys[key] = t
        return 201, t


def fake_gh(prs):
    """prs: {number: {"headRefOid", "headRefName", "statusCheckRollup"}}; logs calls."""
    calls = []

    def gh(args, repo):
        calls.append(list(args))
        assert repo == "o/r"
        if args[:2] == ["pr", "list"]:
            return [{"number": n} for n in prs]
        return prs[int(args[2])]
    gh.calls = calls
    return gh


def pr(sha, branch="claude6/1-x", ci=CI):
    return {"headRefOid": sha, "headRefName": branch, "statusCheckRollup": ci}


class Tick(unittest.TestCase):
    def run_tick(self, hub, prs, word="new", now=NOW):
        gh = fake_gh(prs)
        return rt.tick(hub, now, "o/r", state(word), gh), gh

    def test_one_task_per_worker_head(self):
        hub = FakeHub()
        n, _ = self.run_tick(hub, {7: pr("a" * 40), 8: pr("b" * 40, "claude2/9-y")})
        self.assertEqual(n, 2)
        t = hub.tasks[0]
        self.assertEqual(t["key"], "review-7-" + "a" * 40)
        self.assertEqual(t["payload"], {"role": "reviewer", "pr": 7, "head": "a" * 40,
                                        "start_by": NOW, "due_at": NOW + 3600})
        self.assertEqual(hub.tasks[1]["payload"]["pr"], 8)

    def test_rerun_adds_none(self):
        hub = FakeHub()
        self.run_tick(hub, {7: pr("a" * 40)})
        n, _ = self.run_tick(hub, {7: pr("a" * 40)}, now=NOW + 300)
        self.assertEqual((n, len(hub.tasks)), (0, 1))

    def test_new_head_is_a_new_task(self):
        hub = FakeHub()
        self.run_tick(hub, {7: pr("a" * 40)})
        n, _ = self.run_tick(hub, {7: pr("b" * 40)})
        self.assertEqual((n, len(hub.tasks)), (1, 2))

    def test_old_and_shadow_do_nothing(self):
        for word in ("old", "shadow"):
            hub = FakeHub()
            n, gh = self.run_tick(hub, {7: pr("a" * 40)}, word)
            self.assertEqual((n, hub.calls, gh.calls), (0, [], []), word)

    def test_retired_counts_as_new(self):
        hub = FakeHub()
        n, _ = self.run_tick(hub, {7: pr("a" * 40)}, "retired")
        self.assertEqual(n, 1)

    def test_not_a_worker_branch_skipped(self):
        hub = FakeHub()
        n, _ = self.run_tick(hub, {7: pr("a" * 40, "claude1/x"), 8: pr("b" * 40, "feature/x"),
                                   9: pr("c" * 40, "xclaude6/y")})
        self.assertEqual((n, hub.tasks), (0, []))

    def test_ci_not_started_skipped(self):
        hub = FakeHub()
        n, _ = self.run_tick(hub, {7: pr("a" * 40, ci=[]), 8: pr("b" * 40, ci=None)})
        self.assertEqual((n, hub.tasks), (0, []))

    def test_gh_is_read_only(self):
        _, gh = self.run_tick(FakeHub(), {7: pr("a" * 40)})
        self.assertTrue(all(a[:2] in (["pr", "list"], ["pr", "view"]) for a in gh.calls))

    def test_hub_refusal_raises(self):
        class Refuse(FakeHub):
            def post(self, path, body, key=None):
                return 403, {}
        with self.assertRaises(RuntimeError):
            self.run_tick(Refuse(), {7: pr("a" * 40)})


class Wrapper(unittest.TestCase):
    def run_wrapper(self, word, repo=None):
        s = state(word)
        env = {k: v for k, v in os.environ.items() if k not in ("HUB_SOCKET", "PHASE5_PR_REPO")}
        env.update(STATE=s, CUTOVER_STATE=s)
        if repo:
            env["PHASE5_PR_REPO"] = repo
        return subprocess.run([os.path.join(ROOT, "tools", "run-phase5-review-new-tick")],
                              env=env, capture_output=True, text=True, timeout=30)

    def test_old_and_shadow_exit_0_silently(self):
        for word in ("old", "shadow"):
            r = self.run_wrapper(word)
            self.assertEqual((r.returncode, r.stdout), (0, ""), word + r.stderr)

    def test_new_without_repo_says_so(self):
        r = self.run_wrapper("new")
        self.assertEqual(r.returncode, 2)
        self.assertIn("PHASE5_PR_REPO", r.stderr)


if __name__ == "__main__":
    unittest.main()
