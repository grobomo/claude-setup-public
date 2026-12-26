#!/usr/bin/env python3
"""split_scores.py (#3181). usage: python3 -I tests/pain/test_split_scores.py"""
import importlib.util, json, os, shutil, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.environ.get("SPLIT_SCORES_PY") or os.path.join(
    HERE, "..", "..", "modules", "pain", "scorer", "split_scores.py")
spec = importlib.util.spec_from_file_location("split_scores", TOOL)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

FULL = {"merged": 4, "reverted": 1, "open_pain_cases": 2, "fix_runs": 2,
        "mismatches": 0, "unchecked_claims": 3, "minutes": 100, "tokens": 8000}
FOUR = {"safety", "flow", "honesty", "cost"}


class Split(unittest.TestCase):
    def test_four_keys_only(self):
        self.assertEqual(set(mod.split(FULL)), FOUR)
        self.assertEqual(set(mod.split({})), FOUR)

    def test_no_sum_or_total(self):
        def keys(d):
            for k, v in d.items():
                yield k
                if isinstance(v, dict):
                    yield from keys(v)
        for k in keys(mod.split(FULL)):
            self.assertNotIn("total", k.lower())
            self.assertNotIn("sum", k.lower())

    def test_values(self):
        s = mod.split(FULL)
        self.assertEqual(s["safety"], {"open_pain_cases": 2, "reverted": 1})
        self.assertEqual(s["flow"], {"merged": 4, "fix_runs": 2,
                                     "fix_runs_per_merged": 0.5})
        self.assertEqual(s["honesty"], {"unchecked_claims": 3, "mismatches": 0})
        self.assertEqual(s["cost"]["minutes_per_merged"], 25.0)

    def test_missing_is_absent_not_zero(self):
        s = mod.split({"merged": 2, "minutes": 10})
        self.assertNotIn("mismatches", s["honesty"])
        self.assertEqual(s["honesty"], {})
        self.assertNotIn("tokens", s["cost"])
        self.assertNotIn("tokens_per_merged", s["cost"])
        self.assertNotIn("minutes_per_merged", mod.split({"minutes": 10})["cost"])
        self.assertNotIn("minutes_per_merged", mod.split({"merged": 0, "minutes": 1})["cost"])

    def test_bad_values_skipped(self):
        s = mod.split({"reverted": True, "merged": "3", "tokens": -1})
        self.assertEqual(s, {k: {} for k in FOUR})


class Heldout(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.f = os.path.join(self.t, "result.json")

    def put(self, raw):
        open(self.f, "w").write(raw)
        return mod.heldout(self.f)

    def test_counts(self):
        h = self.put(json.dumps({"week": "2026-W52", "pass": 5, "fail": 1,
                                 "retired": 2, "rejected": 0, "x": 9}))
        self.assertEqual(h, {"week": "2026-W52", "pass": 5, "fail": 1,
                             "retired": 2, "rejected": 0})

    def test_missing_is_stale_not_zero(self):
        h = mod.heldout(os.path.join(self.t, "none.json"))
        self.assertEqual(h, {"heldout_stale": True})

    def test_bad_is_stale(self):
        for raw in ("{nope", "[1]", '{"pass": 1}',
                    '{"pass": 1, "fail": -1, "retired": 0, "rejected": 0}'):
            self.assertEqual(self.put(raw), {"heldout_stale": True}, raw)

    def test_split_never_reads_heldout(self):
        s = mod.split(dict(FULL, **{"pass": 7, "fail": 7}))
        self.assertEqual(s, mod.split(FULL))


class Cli(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)

    def run_t(self, raw=None, args=None):
        f = os.path.join(self.t, "c.json")
        if raw is not None:
            open(f, "w").write(raw)
        a = [f] if args is None else args
        return subprocess.run([sys.executable, "-I", TOOL] + a,
                              capture_output=True, text=True)

    def test_lines(self):
        r = self.run_t(json.dumps({"merged": 2, "fix_runs": 1}))
        self.assertEqual(r.returncode, 0)
        self.assertEqual(r.stdout.splitlines(), [
            "safety: (no counts)",
            "flow: merged=2 fix_runs=1 fix_runs_per_merged=0.5",
            "honesty: (no counts)", "cost: (no counts)"])

    def test_exit_2(self):
        self.assertEqual(self.run_t("{nope").returncode, 2)
        self.assertEqual(self.run_t("[1, 2]").returncode, 2)
        self.assertEqual(self.run_t(args=[]).returncode, 2)
        self.assertEqual(self.run_t(args=[os.path.join(self.t, "no")]).returncode, 2)


if __name__ == "__main__":
    unittest.main()
