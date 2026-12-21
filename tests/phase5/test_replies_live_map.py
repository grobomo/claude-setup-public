"""Every file report-tasks.json names must select test_replies_live
in the local-tests map (#1913): PR 1656 renamed a timer in
modules/claude/continuous-work/, the map did not list that dir, so
the test never ran and main broke.
Run: python3 -I tests/phase5/test_replies_live_map.py
Env LOCAL_TESTS_CONF: a map file or dir to check instead (mutation)."""
import importlib.machinery
import importlib.util
import json
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, "..", ".."))
CMD = "python3 -I tests/phase5/test_replies_live.py"


def load_runner():
    p = os.path.join(ROOT, "tools", "run-local-tests")
    ld = importlib.machinery.SourceFileLoader("run_local_tests", p)
    spec = importlib.util.spec_from_loader(ld.name, ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


def targets():
    """Repo paths of every script and timer the reports name."""
    with open(os.path.join(ROOT, "modules", "phase5", "report-tasks.json")) as f:
        reports = json.load(f)["reports"]
    out = []
    for r in reports:
        if r.get("ref"):
            out.append(r["ref"])
        if r.get("timer"):
            for d, _, fs in os.walk(os.path.join(ROOT, "modules")):
                if r["timer"] in fs:
                    out.append(os.path.relpath(os.path.join(d, r["timer"]), ROOT))
    return out


class Map(unittest.TestCase):
    def test_every_target_runs_replies_live(self):
        rlt = load_runner()
        ts = targets()
        self.assertGreater(len(ts), 10)
        for t in ts:
            with self.subTest(target=t):
                self.assertTrue(CMD in rlt.commands([t]), t)
                # A sibling (a renamed or new timer) must match too.
                sib = os.path.join(os.path.dirname(t), "zz-renamed.timer")
                if not t.startswith("tools/"):
                    self.assertTrue(CMD in rlt.commands([sib]), sib)


if __name__ == "__main__":
    unittest.main()
