"""Tests for tools/draft-shadow-reply (#2158). A fake claude, no real run.
Run: python3 -I tests/phase5/test_draft_shadow_reply.py"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "..", "tools", "draft-shadow-reply")
ROLE = os.path.join(HERE, "..", "..", "modules", "runner", "roles", "secretary.json")


class Draft(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.argv = os.path.join(self.d, "argv.json")

    def fake(self, code):
        p = os.path.join(self.d, "claude")
        with open(p, "w") as f:
            f.write("#!/usr/bin/env python3\nimport json,sys\n"
                    "json.dump(sys.argv, open(%r,'w'))\n" % self.argv)
            f.write("print('Thanks, fixed.')\n" if code == 0 else "sys.exit(%d)\n" % code)
        os.chmod(p, 0o755)

    def run_tool(self, text="hello"):
        env = {"PATH": self.d + ":/usr/bin:/bin",
               "DRAFT_CHECK_CMD": "/bin/true"}  # allow; gate tests: tests/test_draft_shadow_reply_claims.sh
        return subprocess.run(["python3", "-I", TOOL], input=text, env=env,
                              capture_output=True, text=True)

    def test_draft_on_stdout(self):
        self.fake(0)
        r = self.run_tool()
        self.assertEqual((r.returncode, r.stdout), (0, "Thanks, fixed.\n"))

    def slow_fake(self, secs):
        p = os.path.join(self.d, "claude")
        with open(p, "w") as f:
            f.write("#!/usr/bin/env python3\nimport time\ntime.sleep(%s)\nprint('Late.')\n" % secs)
        os.chmod(p, 0o755)

    def run_short_role(self):
        role = json.load(open(ROLE))
        role["time_limit_s"] = 1
        rp = os.path.join(self.d, "role.json")
        json.dump(role, open(rp, "w"))
        env = {"PATH": self.d + ":/usr/bin:/bin", "DRAFT_CHECK_CMD": "/bin/true",
               "DRAFT_ROLE_FILE": rp}
        return subprocess.run(["python3", "-I", TOOL], input="x", env=env,
                              capture_output=True, text=True)

    def test_time_line_on_ok(self):
        self.fake(0)
        r = self.run_tool()
        self.assertRegex(r.stderr, r"(?m)^draft time \d+ s ok$")

    def test_time_line_then_cause_on_timeout(self):
        self.slow_fake(5)
        r = self.run_short_role()
        self.assertEqual(r.returncode, 1)
        lines = r.stderr.splitlines()
        self.assertEqual(lines[0], "draft time 1 s timeout")
        self.assertEqual(lines[-1], "draft-shadow-reply: claude timeout after 1 s")

    def test_failure_no_stdout(self):
        self.fake(3)
        r = self.run_tool()
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(r.stdout, "")

    def test_empty_input_fails_without_calling_claude(self):
        self.fake(0)
        self.assertNotEqual(self.run_tool("  \n").returncode, 0)
        self.assertFalse(os.path.exists(self.argv))

    def test_flags_come_from_role_file_and_no_write_path(self):
        self.fake(0)
        self.run_tool("please look")
        a = json.load(open(self.argv))
        role = json.load(open(ROLE))
        self.assertEqual(a[a.index("--tools") + 1], ",".join(role["diet"]["tools"]))
        self.assertEqual(a[a.index("--max-budget-usd") + 1], str(role["max_budget_usd"]))
        self.assertEqual(a.count("-p"), 1)
        for t in ("Write", "Edit", "NotebookEdit"):
            self.assertNotIn(t, a[a.index("--tools") + 1].split(","))
        prompt = a[a.index("-p") + 1]
        self.assertIn("DRAFT ONLY", prompt)
        self.assertIn("Never run gh", prompt)
        self.assertIn("please look", prompt)
        self.assertNotIn("gh ", " ".join(a[:a.index("-p")]))


if __name__ == "__main__":
    unittest.main()
