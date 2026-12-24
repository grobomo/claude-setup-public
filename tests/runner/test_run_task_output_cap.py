"""run-task caps Bash output in the claude -p child env (#2785).
Run: python3 -I tests/runner/test_run_task_output_cap.py
Setting: BASH_MAX_OUTPUT_LENGTH (code.claude.com/docs/en/env-vars).
RUN_TASK_PATH points at a mutated copy for a mutation check."""
import importlib.machinery
import importlib.util
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
RUNNER = os.path.join(HERE, "..", "..", "modules", "runner")
RUN_TASK = os.environ.get("RUN_TASK_PATH", os.path.join(RUNNER, "run-task"))
ld = importlib.machinery.SourceFileLoader("run_task", RUN_TASK)
rt = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("run_task", ld))
ld.exec_module(rt)
KEY = "BASH_MAX_OUTPUT_LENGTH"


def env(environ, worker=False):
    return rt.child_env(environ, "dev", "T1", "R1", "/s", "/d",
                        worker=worker)


class OutputCap(unittest.TestCase):
    def test_default_set(self):
        got = env({})[KEY]
        self.assertTrue(got.isdigit())
        self.assertLess(int(got), 30000)  # below the built-in default

    def test_override(self):
        e = env({"RUN_TASK_BASH_MAX_OUTPUT": "5000"})
        self.assertEqual(e[KEY], "5000")

    def test_parent_value_ignored(self):
        # an inherited cap must not loosen the runner's own
        e = env({KEY: "150000"})
        self.assertEqual(e[KEY], rt.BASH_OUTPUT_CAP_DEFAULT)

    def test_worker_gets_cap_as_argument(self):
        e = env({}, worker=True)
        self.assertNotIn("HUB_SOCKET", e)
        role = {"diet": {"tools": ["Read"], "setting_sources": ""},
                "permission_mode": "default", "kill_after_s": 5,
                "time_limit_s": 60, "memory_max": "1G"}
        argv = rt.build_argv(role, "b", "/s.json", ("acct", "st"), e)
        self.assertIn("%s=%s" % (KEY, e[KEY]), argv)


if __name__ == "__main__":
    unittest.main()
