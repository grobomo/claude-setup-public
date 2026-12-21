#!/usr/bin/env python3
"""Tests for tools/audit-board-writers (#1822).
Run: python3 -I tests/sync/test_audit.py
Env AUDIT_TOOL: path of a mutated copy of the tool."""
import importlib.machinery
import importlib.util
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.environ.get("AUDIT_TOOL") or os.path.join(HERE, "..", "..", "tools", "audit-board-writers")
ld = importlib.machinery.SourceFileLoader("audit", TOOL)
audit = importlib.util.module_from_spec(importlib.util.spec_from_loader("audit", ld))
ld.exec_module(audit)


def run(root, *a):
    return subprocess.run([sys.executable, "-I", TOOL, "--root", root, *a],
                          capture_output=True, text=True)


class T(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.root, True)

    def put(self, rel, text):
        p = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as f:
            f.write(text)

    def test_clean_tree_passes(self):
        self.put("tools/a", "echo hi\n# gh issue edit 3 --add-label x\n")
        self.put("modules/sync/sync.py", 'gh("issue","edit","--add-label","x")\n')
        r = run(self.root)
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_planted_writer_fails(self):
        self.put("tools/rogue", "gh issue edit 3 --add-label blocked\n")
        r = run(self.root)
        self.assertEqual(r.returncode, 1)
        self.assertIn("tools/rogue:1 rogue label", r.stdout)

    def test_each_pattern(self):
        for line in ['gh project item-edit --id 1',
                     'run(["tools/board", "move", n, "Done"])',
                     'self.act("move", card, "Queued")',
                     '"$board" move 5 Done',
                     'gh issue edit 1 --remove-label x']:
            with self.subTest(line=line):
                self.put("tools/x", line + "\n")
                self.assertEqual(run(self.root).returncode, 1)

    def test_report_exits_0_and_lists(self):
        self.put("tools/rogue", "gh issue edit 3 --add-label b\n")
        r = run(self.root, "--report")
        self.assertEqual(r.returncode, 0)
        self.assertIn("rogue", r.stdout)

    def test_docs_ignored(self):
        self.put("tools/README.md", "gh issue edit 1 --add-label x\n")
        self.assertEqual(run(self.root).returncode, 0)

    def test_real_tree_lists_writers(self):
        r = run(os.path.join(HERE, "..", ".."), "--report")
        self.assertEqual(r.returncode, 0)
        self.assertIn("tools/board:", r.stdout)

    def test_runtime_rogue(self):
        log = [{"card": 1, "field": "column", "time": 1000}]
        ch = [{"card": 1, "field": "column", "time": 1030, "actor": "sync"},
              {"card": 1, "field": "label", "time": 1030, "actor": "x"},
              {"card": 2, "field": "column", "time": 1000, "actor": "y"},
              {"card": 1, "field": "column", "time": 5000, "actor": "z"}]
        bad = audit.rogue_writes(log, ch)
        self.assertEqual([c["actor"] for c in bad], ["x", "y", "z"])
        self.assertEqual(audit.rogue_writes(log, ch[:1]), [])


if __name__ == "__main__":
    unittest.main()
