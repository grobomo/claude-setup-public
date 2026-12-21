"""Tests for modules/phase5/review_shadow.py (#1807).
Run: python3 -I tests/phase5/test_review_shadow.py"""
import importlib.util
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
P = os.environ.get("REVIEW_SHADOW_PATH", os.path.join(ROOT, "modules", "phase5", "review_shadow.py"))
spec = importlib.util.spec_from_file_location("review_shadow", P)
rs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rs)

H = 3600
NOW = 1000 * H


def pr(n, sha, green=NOW - 2 * H, tier="S"):
    return {"pr": n, "sha": sha, "tier": tier, "ci_green_at": green}


def vd(n, sha, v, at=NOW - H):
    return {"pr": n, "sha": sha, "verdict": v, "at": at}


def classes(rows):
    return {r["key"]: r["class"] for r in rows}


class Classes(unittest.TestCase):
    def test_seeded_classes_exact(self):
        prs = [pr(1, "a"), pr(2, "b"), pr(3, "c"), pr(4, "d"), pr(5, "e", green=NOW - 10 * 60)]
        verdicts = [vd(1, "a", "ok"), vd(2, "b", "ok"), vd(3, "c", "changes")]
        reviews = [vd(1, "a", "ok"), vd(2, "b", "changes"), vd(3, "c", "ok"),
                   vd(4, "d", "ok"), vd(5, "e", "ok")]
        got = classes(rs.compare(prs, verdicts, reviews, NOW))
        self.assertEqual(got, {"1@a": "match", "2@b": "unsafe", "3@c": "differs", "4@d": "missing"})

    def test_missing_waits_60_min(self):
        r = [vd(4, "d", "ok")]
        self.assertEqual(rs.compare([pr(4, "d", green=NOW - 59 * 60)], [], r, NOW), [])
        self.assertEqual(classes(rs.compare([pr(4, "d", green=NOW - 60 * 60)], [], r, NOW)),
                         {"4@d": "missing"})

    def test_no_manager_answer_is_pending(self):
        self.assertEqual(rs.compare([pr(1, "a")], [vd(1, "a", "ok")], [], NOW), [])

    def test_only_tier_s(self):
        got = rs.compare([pr(1, "a", tier="M")], [vd(1, "a", "ok")], [vd(1, "a", "changes")], NOW)
        self.assertEqual(got, [])

    def test_bad_verdict_ignored(self):
        got = rs.compare([pr(1, "a")], [vd(1, "a", "maybe")], [vd(1, "a", "ok")], NOW)
        self.assertEqual(classes(got), {"1@a": "missing"})


class NewSha(unittest.TestCase):
    def test_new_sha_does_not_reuse_old_verdict(self):
        # verdict ok on sha a; the PR was pushed to sha b; the manager said changes on b
        verdicts = [vd(7, "a", "ok")]
        reviews = [vd(7, "b", "changes")]
        got = classes(rs.compare([pr(7, "b")], verdicts, reviews, NOW))
        self.assertEqual(got, {"7@b": "missing"})  # not "unsafe" from the old ok

    def test_old_head_verdict_still_judged_on_its_own_sha(self):
        verdicts = [vd(7, "a", "ok"), vd(7, "b", "changes")]
        reviews = [vd(7, "a", "ok"), vd(7, "b", "changes")]
        got = classes(rs.compare([pr(7, "a"), pr(7, "b")], verdicts, reviews, NOW))
        self.assertEqual(got, {"7@a": "match", "7@b": "match"})

    def test_new_sha_needs_a_run(self):
        todo = rs.to_start([pr(7, "b")], [vd(7, "a", "ok")], [], NOW)
        self.assertEqual([(p["pr"], p["sha"]) for p in todo], [(7, "b")])
        self.assertEqual(rs.to_start([pr(7, "a")], [vd(7, "a", "ok")], [], NOW), [])


class Limit(unittest.TestCase):
    def test_ten_a_day(self):
        prs = [pr(i, "s%d" % i, green=NOW - i) for i in range(1, 15)]
        self.assertEqual(len(rs.to_start(prs, [], [], NOW)), 10)
        self.assertEqual(len(rs.to_start(prs, [], [NOW - H] * 7, NOW)), 3)
        self.assertEqual(rs.to_start(prs, [], [NOW - H] * 10, NOW), [])
        self.assertTrue(rs.may_start([NOW - 25 * H] * 10, NOW))  # older than a day: free

    def test_role_file_cap(self):
        self.assertEqual(rs.role_cap(os.path.join(ROOT, "modules", "runner", "roles", "reviewer.json")), 10)
        self.assertEqual(rs.role_cap("/nonexistent/x.json"), 0)


class NoWrite(unittest.TestCase):
    def test_no_github_write_in_module(self):
        with open(P) as f:
            imports = [l.split()[1].split(".")[0] for l in f if l.startswith(("import ", "from "))]
        self.assertTrue(set(imports) <= {"importlib", "os", "json"}, imports)


class Ledger(unittest.TestCase):
    def test_rows_feed_the_ledger_once_each(self):
        rows = rs.compare([pr(2, "b")], [vd(2, "b", "ok")], [vd(2, "b", "changes")], NOW)
        again = rs.compare([pr(2, "b")], [vd(2, "b", "ok")], [vd(2, "b", "changes")], NOW + H)
        self.assertEqual(rs.ledger.counts(rows + again)["unsafe"], 1)


if __name__ == "__main__":
    unittest.main()
