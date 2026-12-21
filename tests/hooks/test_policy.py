"""Tests for modules/hooks/policy.json (#1765). Run: python3 -I FILE

Each old deny rule is one row; fixtures/ROW.json holds its deny and
allow commands (cases from the old hooks' own tests). Checks: every
row has both, every deny fixture ends on its own row (so no row is
unreachable), every allow fixture is allowed, and the deny fixtures
really come from the old test file.
"""
import glob
import json
import os
import sys
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "hooks"))
from lib import policy as P  # noqa: E402

with open(os.path.join(ROOT, "modules", "hooks", "policy.json")) as f:
    POLICY = json.load(f)
FIX = os.path.join(ROOT, "tests", "hooks", "fixtures")
OLD = os.path.join(ROOT, "modules", "claude", "continuous-work", "tests")
ROWS = POLICY["roles"]["manager"]


def decide(cmd, role="manager"):
    data = {"hook_event_name": "PreToolUse", "tool_name": "Bash",
            "tool_input": {"command": cmd}}
    return P.decide(POLICY, {"CLAUDE_ROLE": role}, data)[:2]


def fixtures():
    out = {}
    for p in sorted(glob.glob(os.path.join(FIX, "*.json"))):
        with open(p) as f:
            d = json.load(f)
        if "row" in d:
            out[d["row"]] = d
    return out


class Table(unittest.TestCase):
    def test_policy_fails_closed(self):
        self.assertEqual(POLICY["onFailure"], "block")

    def test_ids_unique_and_all_deny(self):
        ids = [r["id"] for r in ROWS]
        self.assertEqual(len(ids), len(set(ids)))
        self.assertEqual({r["action"] for r in ROWS}, {"deny"})
        self.assertTrue(all(r["reason"] for r in ROWS))

    def test_three_old_hooks_covered(self):
        srcs = {d["source"] for d in fixtures().values()}
        self.assertEqual(srcs, {"test_deny_raw_gh_comment.sh",
                                "test_deny_pipeline_actions.sh"})
        self.assertIn("guard-protected-merge", fixtures())

    def test_every_row_has_both_fixtures(self):
        fx = fixtures()
        self.assertEqual(sorted(fx), sorted(r["id"] for r in ROWS))
        for k, d in fx.items():
            self.assertTrue(d["deny"] and d["allow"], k)

    def test_deny_fixtures_hit_their_own_row(self):
        for k, d in fixtures().items():
            for cmd in d["deny"]:
                with self.subTest(row=k, cmd=cmd):
                    self.assertEqual(decide(cmd), ("deny", k))

    def test_allow_fixtures_are_allowed(self):
        for k, d in fixtures().items():
            for cmd in d["allow"]:
                with self.subTest(row=k, cmd=cmd):
                    self.assertEqual(decide(cmd)[0], "allow")

    def test_fixtures_come_from_the_old_tests(self):
        for k, d in fixtures().items():
            with open(os.path.join(OLD, d["source"])) as f:
                text = f.read()
            hits = [c for c in d["deny"] if c in text]
            self.assertTrue(hits, "%s: no fixture is an old case" % k)

    def test_known_gaps_are_old_cases_and_still_allowed(self):
        with open(os.path.join(FIX, "known-gaps.json")) as f:
            g = json.load(f)
        with open(os.path.join(OLD, g["source"])) as f:
            text = f.read()
        for cmd in g["gaps"]:
            with self.subTest(cmd=cmd):
                self.assertIn(cmd, text)
                self.assertEqual(decide(cmd)[0], "allow")

    def test_other_roles_untouched(self):
        self.assertEqual(decide("gh pr merge 1", "operator")[0], "allow")
        self.assertEqual(decide("gh pr merge 1", "worker")[1],
                         "safe-default-count")


if __name__ == "__main__":
    unittest.main()
