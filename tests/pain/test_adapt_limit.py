#!/usr/bin/env python3
"""adapt_limit.py (#3150). usage: python3 -I tests/pain/test_adapt_limit.py"""
import json, os, shutil, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
TOOL = os.environ.get("ADAPT_PY") or os.path.join(ROOT, "modules", "pain", "adapt_limit.py")
REAL = json.load(open(os.path.join(ROOT, "modules", "pain", "catalog.json")))


class Adapt(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.out = os.path.join(self.t, "calls")
        stub = os.path.join(self.t, "ml")
        with open(stub, "w") as f:
            f.write('#!/bin/sh\nprintf "%%s|" "$@" >> %s\necho >> %s\n' % (self.out, self.out))
        os.chmod(stub, 0o755)
        self.stub = stub

    def run_(self, kind, old, new, cat=None):
        env = dict(os.environ, MASTER_LOG_CMD=self.stub)
        if cat is not None:
            p = os.path.join(self.t, "cat.json")
            json.dump(cat, open(p, "w"))
            env["PAIN_CATALOG"] = p
        return subprocess.run([sys.executable, "-I", TOOL, "--kind", kind, "--from", str(old),
                               "--to", str(new)], env=env, capture_output=True, text=True)

    def lines(self):
        return open(self.out).read().splitlines() if os.path.exists(self.out) else []

    def test_move_inside_bounds_logs_one_line(self):
        r = self.run_("ci_failing", 2, 4)
        self.assertEqual(r.returncode, 0, r.stderr)
        l = self.lines()
        self.assertEqual(len(l), 1)
        self.assertIn("adapt.limit|1|ci_failing|from=2 to=4 min=1 max=5", l[0])

    def test_edges_allowed(self):
        self.assertEqual(self.run_("ci_failing", 2, 1).returncode, 0)
        self.assertEqual(self.run_("ci_failing", 1, 5).returncode, 0)
        self.assertEqual(len(self.lines()), 2)

    def test_past_a_bound_refused(self):
        for v in (0.9, 5.1):
            self.assertEqual(self.run_("ci_failing", 2, v).returncode, 2)
        self.assertEqual(self.lines(), [])

    def test_from_outside_bounds_refused(self):
        for v in (0.5, 6):
            r = self.run_("ci_failing", v, 3)
            self.assertEqual(r.returncode, 2)
            self.assertIn("from %g outside" % v, r.stderr)
        self.assertEqual(self.lines(), [])

    def test_from_equal_to_refused(self):
        r = self.run_("ci_failing", 3, 3)
        self.assertEqual(r.returncode, 2)
        self.assertIn("from equals to", r.stderr)
        self.assertEqual(self.lines(), [])

    def test_safety_kind_refused_even_with_bounds(self):
        cat = json.loads(json.dumps(REAL))
        cat["limit_bounds"]["main_red"] = {"min": 1, "max": 9}
        r = self.run_("main_red", 2, 3, cat)
        self.assertEqual(r.returncode, 2)
        self.assertIn("not a noise", r.stderr)
        self.assertEqual(self.lines(), [])

    def test_no_bounds_or_unknown_refused(self):
        self.assertEqual(self.run_("scenario_red", 1, 2).returncode, 2)
        self.assertEqual(self.run_("nope", 1, 2).returncode, 2)
        self.assertEqual(self.lines(), [])

    def test_catalog_bounds_only_on_noise_kinds(self):
        for k, b in REAL["limit_bounds"].items():
            self.assertEqual(REAL["kinds"][k]["tag"], "noise", k)
            self.assertLessEqual(b["min"], b["max"], k)

    def test_check_needs_old_value(self):
        import importlib.util
        sp = importlib.util.spec_from_file_location("adapt_mod", TOOL)
        m = importlib.util.module_from_spec(sp)
        sp.loader.exec_module(m)
        k = next(iter(REAL["limit_bounds"]))
        with self.assertRaises(TypeError):
            m.check(REAL, k, REAL["limit_bounds"][k]["min"])


if __name__ == "__main__":
    unittest.main()
