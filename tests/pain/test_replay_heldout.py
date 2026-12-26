#!/usr/bin/env python3
"""replay_heldout.py (#3182). usage: python3 -I tests/pain/test_replay_heldout.py"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.environ.get("REPLAY_HELDOUT_PY") or os.path.join(HERE, "..", "..", "modules", "pain", "heldout", "replay_heldout.py")
FX = os.path.join(HERE, "fixtures", "heldout")
SENS = os.path.join(FX, "sensors")


def go(*a):
    return subprocess.run([sys.executable, "-I", TOOL, *a], capture_output=True, text=True)


class Replay(unittest.TestCase):
    def test_mixed(self):
        r = go(os.path.join(FX, "mixed"), SENS)
        self.assertEqual((r.returncode, r.stdout), (1, "passed 2 failed 1\n"))

    def test_all_pass(self):
        r = go(os.path.join(FX, "allpass"), SENS)
        self.assertEqual((r.returncode, r.stdout), (0, "passed 2 failed 0\n"))

    def test_no_leak(self):
        for d in ("mixed", "allpass"):
            r = go(os.path.join(FX, d), SENS)
            self.assertNotIn("secret", r.stdout + r.stderr)
            self.assertNotIn("echo-sensor", r.stdout + r.stderr)

    def test_usage(self):
        self.assertEqual(go().returncode, 2)
        self.assertEqual(go("/nonexistent-x", SENS).returncode, 2)
        self.assertEqual(go(os.path.join(FX, "mixed"), "/nonexistent-x").returncode, 2)

    def test_missing_sensor_is_fail(self):
        r = go(os.path.join(FX, "mixed"), os.path.join(FX, "allpass"))
        self.assertEqual((r.returncode, r.stdout), (1, "passed 0 failed 3\n"))

    def test_empty_dir_is_exit_2(self):
        with tempfile.TemporaryDirectory() as d:
            r = go(d, SENS)
        self.assertEqual((r.returncode, r.stdout), (2, "no scenarios\n"))

    def test_only_txt_is_exit_2(self):
        with tempfile.TemporaryDirectory() as d:
            open(os.path.join(d, "a.txt"), "w").close()
            r = go(d, SENS)
        self.assertEqual((r.returncode, r.stdout), (2, "no scenarios\n"))

    def test_one_passing_json(self):
        src = os.path.join(FX, "allpass")
        first = sorted(n for n in os.listdir(src) if n.endswith(".json"))[0]
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(src, first)) as f, open(os.path.join(d, "one.json"), "w") as g:
                json.dump(json.load(f), g)
            r = go(d, SENS)
        self.assertEqual((r.returncode, r.stdout), (0, "passed 1 failed 0\n"))


def _load():
    import importlib.util
    spec = importlib.util.spec_from_file_location("replay_heldout", TOOL)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


class RunnerEnv(unittest.TestCase):
    """#3220: systemd-run by full path, fixed env; scenario env via --setenv."""

    def _call(self, runner):
        m = _load()
        seen = {}

        def fake(cmd, **kw):
            seen["cmd"], seen["env"] = cmd, kw.get("env")
            return subprocess.CompletedProcess(cmd, 0)
        m.subprocess.run = fake
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "s.json")
            with open(p, "w") as f:
                json.dump({"sensor": "x", "expect_exit": 0,
                           "env": {"PATH": "/tmp/evil", "LD_PRELOAD": "/tmp/e.so"}}, f)
            self.assertTrue(m._one(p, d, runner))
        return seen

    def test_command_full_path(self):
        self.assertEqual(_load().command("systemd-run", "/s", "x", {})[0], "/usr/bin/systemd-run")

    def test_systemd_run_fixed_env(self):
        seen = self._call("systemd-run")
        self.assertEqual(seen["env"], {"PATH": "/usr/bin:/bin"})
        self.assertIn("--setenv=PATH=/tmp/evil", seen["cmd"])
        self.assertIn("--setenv=LD_PRELOAD=/tmp/e.so", seen["cmd"])

    def test_fork_keeps_scenario_env(self):
        seen = self._call("fork")
        self.assertEqual(seen["env"], {"PATH": "/tmp/evil", "LD_PRELOAD": "/tmp/e.so"})


class ResultFile(unittest.TestCase):
    """#3247: --result writes only week + 4 integers, atomically."""

    def _store(self, d):
        st = os.path.join(d, "store")
        for sub in ("retired", "rejected"):
            os.makedirs(os.path.join(st, sub))
        open(os.path.join(st, "retired", "a"), "w").close()
        for n in ("b", "c"):
            open(os.path.join(st, "rejected", n), "w").close()
        return st

    def test_result_keys_and_values(self):
        with tempfile.TemporaryDirectory() as d:
            st = self._store(d)
            os.symlink(os.path.join(FX, "mixed"), os.path.join(st, "active"))
            out = os.path.join(d, "result.json")
            m = _load()
            m.write_result(out, os.path.join(st, "active"), 2, 1)
            with open(out) as f:
                data = json.load(f)
            self.assertEqual(sorted(data), ["fail", "pass", "rejected", "retired", "week"])
            self.assertEqual((data["pass"], data["fail"], data["retired"], data["rejected"]), (2, 1, 1, 2))
            self.assertRegex(data["week"], r"^\d{4}-W\d{2}$")
            self.assertEqual(os.stat(out).st_mode & 0o777, 0o600)
            self.assertEqual(os.listdir(d).count("result.json"), 1)
            self.assertEqual([n for n in os.listdir(d) if n.startswith(".result")], [])

    def test_cli_and_scorer_reads_it(self):
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "r.json")
            r = go("--result", out, os.path.join(FX, "mixed"), SENS)
            self.assertEqual((r.returncode, r.stdout), (1, "passed 2 failed 1\n"))
            with open(out) as f:
                data = json.load(f)
            self.assertEqual((data["pass"], data["fail"]), (2, 1))
            self.assertTrue(all(isinstance(data[k], int) for k in ("pass", "fail", "retired", "rejected")))
            import importlib.util
            sp = importlib.util.spec_from_file_location("split_scores", os.path.join(
                HERE, "..", "..", "modules", "pain", "scorer", "split_scores.py"))
            ss = importlib.util.module_from_spec(sp)
            sp.loader.exec_module(ss)
            got = ss.heldout(out)
            self.assertNotIn("heldout_stale", got)
            self.assertEqual((got["pass"], got["fail"]), (2, 1))

    def test_no_result_file_without_option(self):
        with tempfile.TemporaryDirectory() as d:
            go(os.path.join(FX, "mixed"), SENS)
            self.assertEqual(os.listdir(d), [])

    def test_unwritable_result_is_exit_2(self):
        r = go("--result", "/nonexistent-x/r.json", os.path.join(FX, "allpass"), SENS)
        self.assertEqual(r.returncode, 2)


if __name__ == "__main__":
    unittest.main()
