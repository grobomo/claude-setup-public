#!/usr/bin/env python3
"""One harness scenario per RCA, checked against the pain catalog (#1911).
usage: python3 -I tests/pain/test_rca_cases.py
PAIN_E2E=1 also runs every scenario (about a minute); PAIN_E2E_TARGET=hub runs
them on the real hub; PAIN_E2E_CONTAINER=1 runs them in podman.
Default: the generated directories are current, plus one scenario and a mutation.
"""
import glob, json, os, re, shutil, subprocess, sys, tempfile, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import rcas_loader
RUN = os.path.join(ROOT, "tests", "harness", "run-scenario")
ALL = os.path.join(ROOT, "tests", "harness", "run-all-scenarios")
E2E = os.environ.get("PAIN_E2E") == "1"
ENV = dict(os.environ, HARNESS_NO_SLOT="1")


def scenario(n):
    return os.path.basename(glob.glob(os.path.join(ROOT, "tests", "harness", "scenarios", "pain-%s-*" % n))[0])


def run(name, env=ENV, *opts):
    return subprocess.run([RUN, *opts, name], env=env, capture_output=True, text=True, timeout=300)


class RcaCases(unittest.TestCase):
    def test_one_scenario_per_rca(self):
        nums = sorted(re.match(r"(\d{4})-", os.path.basename(p)).group(1)
                      for p in glob.glob(os.path.join(ROOT, "wiki", "rca", "[0-9][0-9][0-9][0-9]-*.md")))
        dirs = sorted(os.path.basename(p) for p in glob.glob(os.path.join(ROOT, "tests", "harness", "scenarios", "pain-*")))
        self.assertEqual([d.split("-")[1] for d in dirs], nums)

    def test_generated_dirs_are_current(self):
        r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tests", "pain", "gen_scenarios.py"), "--check"],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout)

    def mutated_copy(self, kind, owner):
        tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, tmp, True)
        pain = os.path.join(tmp, "pain")
        shutil.copytree(os.path.join(ROOT, "modules", "pain"), pain, ignore=shutil.ignore_patterns("__pycache__"))
        os.mkdir(os.path.join(tmp, "hub"))  # responder imports ../hub/client_env.py (#1992)
        shutil.copy(os.path.join(ROOT, "modules", "hub", "client_env.py"), os.path.join(tmp, "hub"))
        p = os.path.join(pain, "catalog.json")
        cat = json.load(open(p))
        cat["kinds"][kind]["owner"] = owner
        json.dump(cat, open(p, "w"))
        return dict(ENV, PAIN_MODULE_DIR=pain)

    def test_one_scenario_passes(self):
        r = run(scenario("0009"))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_wrong_owner_fails_that_rca_only(self):
        # wrong owner for handoff_missing: exactly the RCAs of that kind go red (0009, 0175, ...)
        sigs = rcas_loader.signals()
        want = [scenario(n) for n in sorted(sigs) if sigs[n]["signal"]["kind"] == "handoff_missing"]
        self.assertIn(scenario("0009"), want)
        env = self.mutated_copy("handoff_missing", "nobody")
        names = [scenario(n) for n in sorted(sigs)]
        if not E2E:
            names = [scenario("0009"), scenario("0014")]
            want = [scenario("0009")]
        red = [n for n in names if run(n, env).returncode != 0]
        self.assertEqual(red, want)

    @unittest.skipUnless(E2E, "set PAIN_E2E=1 to run all")
    def test_all_pass(self):
        opts = []
        if os.environ.get("PAIN_E2E_TARGET"):
            opts += ["--target", os.environ["PAIN_E2E_TARGET"]]
        if os.environ.get("PAIN_E2E_CONTAINER") == "1":
            opts += ["--container"]
        r = subprocess.run([ALL, "--only", "pain-*", *opts], env=ENV, capture_output=True, text=True, timeout=600)
        self.assertEqual(r.returncode, 0, r.stdout[-2000:])
        # count from the RCA list, not by hand (PR 3644 missed a copy)
        n = len(rcas_loader.signals())
        self.assertIn(f"{n} scenarios: {n} pass", r.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=1)
