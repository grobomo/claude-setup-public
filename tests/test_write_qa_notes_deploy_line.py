"""QA note Deploy line names PR, hash and files (#4328).

Loads tools/write-qa-notes as a module, swaps gh_json for a fake
(a gh files list) and points DEPLOY_LOG at a fake deploy-main.log.
Stdlib only, no network.
Run: python3 -I tests/test_write_qa_notes_deploy_line.py
"""
import importlib.machinery
import importlib.util
import os
import shutil
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "tools", "write-qa-notes")


def load(state):
    os.environ["WQN_STATE"] = state
    ld = importlib.machinery.SourceFileLoader("wqn", TOOL)
    spec = importlib.util.spec_from_loader("wqn", ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


class DeployLine(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp(prefix="wqn-dl-")
        self.addCleanup(shutil.rmtree, self.d, True)
        self.m = load(self.d)
        self.m.DEPLOY_LOG = os.path.join(self.d, "deploy-main.log")
        merged = time.time() - 3600
        self.merged = time.strftime("%Y-%m-%dT%H:%M:%SZ",
                                    time.gmtime(merged))
        dep = time.strftime("%Y-%m-%d %H:%M:%S",
                            time.localtime(merged + 120))
        with open(self.m.DEPLOY_LOG, "w") as f:
            f.write(f"{dep} deployed abc1234\n")
        self.files = []
        self.calls = []

        def fake(*a, slim=False):
            self.calls.append(a[:2])
            if a[:2] == ("pr", "list"):
                return [{"number": 57, "title": "#70 fix",
                         "mergedAt": self.merged,
                         "mergeCommit": {"oid": "abc1234def567"}}]
            if a[:2] == ("pr", "view"):
                return self.files
            raise AssertionError(a)
        self.m.gh_json = fake

    def text(self):
        return self.m.deploy_time("o/code", 70)[1]

    def test_docs_only_pr_deployed_nothing(self):
        self.files = ["wiki/rca/0001-x.md", "tests/test_x.py",
                      "README.md", "tools/local-tests.d/x.conf"]
        self.assertEqual(self.text(),
                         "docs only, nothing deployed (PR 57)")

    def test_tools_pr_names_pr_hash_and_files(self):
        self.files = ["tools/x", "wiki/a.md"]
        t = self.text()
        self.assertTrue(t.startswith("PR 57 (abc1234) live since "), t)
        self.assertTrue(t.endswith(": tools/x, wiki/a.md; behaviour changed"), t)

    def test_gh_down_says_files_unknown(self):
        self.files = None
        t = self.text()
        self.assertIn("PR 57 (abc1234) live since", t)
        self.assertTrue(t.endswith(": files unknown"), t)

    def test_empty_file_list_has_no_bare_behaviour_changed(self):
        self.files = []
        t = self.text()
        self.assertTrue(t.endswith(": no files listed"), t)
        self.assertNotIn("; behaviour changed", t)

    def test_files_cached(self):
        self.files = ["tools/x"]
        self.text()
        self.files = None  # gh down now: the cache still answers
        self.assertIn("tools/x", self.text())
        self.assertEqual(self.calls.count(("pr", "view")), 1)

    def test_no_merged_pr(self):
        self.m.gh_json = lambda *a, slim=False: []
        self.assertEqual(self.m.deploy_time("o/code", 70),
                         (None, "no merged PR found"))


if __name__ == "__main__":
    unittest.main()
