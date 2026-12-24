"""run-task passes --max-turns from the role file (#2787).
Run: python3 -I tests/runner/test_run_task_max_turns.py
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


def argv_for(role, worker=None):
    return rt.build_argv(role, "brief", "/tmp/s.json", worker=worker)


class MaxTurns(unittest.TestCase):
    def test_set_gives_flag(self):
        for path in ROLES:
            role = json.load(open(path))
            self.assertTrue(role.get("max_turns"), path)
            for w in (None, ("acct", "step")):
                a = argv_for(role, w)
                self.assertEqual(a.count("--max-turns"), 1)
                self.assertEqual(a[a.index("--max-turns") + 1], str(role["max_turns"]))

    def test_unset_gives_no_flag(self):
        role = json.load(open(ROLES[0]))
        role.pop("max_turns", None)
        self.assertNotIn("--max-turns", argv_for(role))

    def test_max_turns_is_blocked_handoff(self):
        for out in ({"is_error": True, "subtype": "error_max_turns"},
                    {"is_error": True, "result": "Error: Reached max turns (1)"}):
            h, why = rt.parse_handoff(json.dumps(out))
            self.assertIsNone(why)
            self.assertEqual(h["status"], "blocked")

    def test_other_error_still_fails(self):
        h, why = rt.parse_handoff(json.dumps({"is_error": True, "subtype": "x"}))
        self.assertIsNone(h)


if __name__ == "__main__":
    unittest.main()
