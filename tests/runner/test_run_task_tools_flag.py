"""run-task limits tools with --tools, never --allowedTools (#2783).
Run: python3 -I tests/runner/test_run_task_tools_flag.py
--allowedTools only pre-approves: in the #2760 spike the model ran Bash
though only Read and Write were pre-approved.
RUN_TASK_PATH points at a mutated copy for a mutation check."""
import glob
import importlib.machinery
import importlib.util
import json
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
RUNNER = os.path.join(HERE, "..", "..", "modules", "runner")
RUN_TASK = os.environ.get("RUN_TASK_PATH", os.path.join(RUNNER, "run-task"))
ld = importlib.machinery.SourceFileLoader("run_task", RUN_TASK)
rt = importlib.util.module_from_spec(importlib.util.spec_from_loader("run_task", ld))
ld.exec_module(rt)

ROLES = sorted(glob.glob(os.path.join(RUNNER, "roles", "*.json")))


class ToolsFlag(unittest.TestCase):
    def test_roles_found(self):
        self.assertGreaterEqual(len(ROLES), 5)

    def test_each_role(self):
        for path in ROLES:
            with open(path) as f:
                role = json.load(f)
            for worker in (None, ("acct", "step")):
                argv = rt.build_argv(role, "brief", "/tmp/s.json", worker=worker)
                name = os.path.basename(path)
                self.assertEqual(argv.count("--tools"), 1, name)
                got = argv[argv.index("--tools") + 1]
                self.assertEqual(got, ",".join(role["diet"]["tools"]), name)
                for bad in ("--allowedTools", "--allowed-tools"):
                    self.assertNotIn(bad, argv, name)


if __name__ == "__main__":
    unittest.main()
