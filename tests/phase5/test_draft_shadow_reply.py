"""Tests for tools/draft-shadow-reply (#2158). A fake claude, no real run.
Run: python3 -I tests/phase5/test_draft_shadow_reply.py"""
import hashlib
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
            f.write("print('ACTION: reply')\nprint('Thanks, fixed.')\n" if code == 0 else "sys.exit(%d)\n" % code)
        os.chmod(p, 0o755)

    def run_tool(self, text="hello"):
        env = {"PATH": self.d + ":/usr/bin:/bin",
               "DRAFT_CHECK_CMD": "/bin/true"}  # allow; gate tests: tests/test_draft_shadow_reply_claims.sh
        return subprocess.run(["python3", "-I", TOOL], input=text, env=env,
                              capture_output=True, text=True)

    def test_draft_on_stdout(self):
        self.fake(0)
        r = self.run_tool()
        self.assertEqual((r.returncode, r.stdout), (0, "ACTION: reply\nThanks, fixed.\n"))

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

    def run_checked(self, check):
        v = os.path.join(self.d, "verdicts.json")
        env = {"PATH": self.d + ":/usr/bin:/bin", "DRAFT_CHECK_CMD": check,
               "CHECK_TIMEOUT_S": "0.5", "REPLIES_SHADOW_VERDICTS": v}
        r = subprocess.run(["python3", "-I", TOOL], input="hello", env=env,
                           capture_output=True, text=True)
        return r, v

    def test_allowed_reply_keeps_allow_verdict(self):  # #3022
        self.fake(0)
        r, v = self.run_checked("/bin/true")
        self.assertEqual(r.returncode, 0)
        key = hashlib.sha256(b"Thanks, fixed.").hexdigest()
        self.assertEqual(json.load(open(v)), {key: "allow"})

    def test_check_timeout_keeps_no_verdict(self):  # #3022
        self.fake(0)
        p = os.path.join(self.d, "slow-check")
        with open(p, "w") as f:
            f.write("#!/bin/sh\nsleep 3\n")
        os.chmod(p, 0o755)
        r, v = self.run_checked(p)
        self.assertEqual(r.returncode, 0)
        self.assertIn("check timeout", r.stderr)
        self.assertFalse(os.path.exists(v))

    def test_unchecked_pass_keeps_no_verdict(self):  # #3031
        self.fake(0)
        p = os.path.join(self.d, "unchecked-check")
        with open(p, "w") as f:
            f.write("#!/bin/sh\necho 'unchecked: model down' >&2\nexit 0\n")
        os.chmod(p, 0o755)
        r, v = self.run_checked(p)
        self.assertEqual((r.returncode, r.stdout), (0, "ACTION: reply\nThanks, fixed.\n"))
        self.assertFalse(os.path.exists(v))

    def test_time_line_on_ok(self):
        self.fake(0)
        r = self.run_tool()
        self.assertRegex(r.stderr, r"(?m)^draft time \d+ s ok, prompt \d+ chars$")

    def test_time_line_then_cause_on_timeout(self):
        self.slow_fake(5)
        r = self.run_short_role()
        self.assertEqual(r.returncode, 1)
        lines = r.stderr.splitlines()
        self.assertRegex(lines[0], r"^draft time 1 s timeout, prompt \d+ chars$")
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

    def fake_out(self, body):
        p = os.path.join(self.d, "claude")
        with open(p, "w") as f:
            f.write("#!/bin/bash\ncat <<'EOT'\n%s\nEOT\n" % body)
        os.chmod(p, 0o755)

    def check_cmd(self, body):
        p = os.path.join(self.d, "fake-check")
        with open(p, "w") as f:
            f.write("#!/bin/sh\n" + body + "\n")
        os.chmod(p, 0o755)
        return p

    def test_unchecked_line_says_no_verdict(self):  # #3131
        self.fake(0)
        r, v = self.run_checked(self.check_cmd("echo 'unchecked: model down' >&2; exit 0"))
        self.assertIn("check unchecked, verdict not kept: unchecked: model down", r.stderr)
        self.assertEqual(r.stdout, "ACTION: reply\nThanks, fixed.\n")
        self.assertFalse(os.path.exists(v))

    def test_crashed_check_says_exit_code(self):  # #3131
        self.fake(0)
        r, v = self.run_checked(self.check_cmd("exit 2"))
        self.assertIn("check crashed exit 2, verdict not kept", r.stderr)
        self.assertEqual((r.returncode, r.stdout), (0, "ACTION: reply\nThanks, fixed.\n"))
        self.assertFalse(os.path.exists(v))

    def test_clean_pass_has_no_note(self):  # #3131
        self.fake(0)
        r, v = self.run_checked(self.check_cmd("exit 0"))
        self.assertNotIn("verdict not kept", r.stderr)
        self.assertTrue(os.path.exists(v))

    def test_rules_no_double_quote_in_quote(self):  # #3131
        import importlib.machinery as m, importlib.util as u
        ld = m.SourceFileLoader("dsr", TOOL)
        mod = u.module_from_spec(u.spec_from_loader("dsr", ld))
        ld.exec_module(mod)
        self.assertIn("A quote holds no double quote character", mod.RULES)

    def test_rules_defer_means_close_no_reply(self):  # #3071
        import importlib.machinery as m, importlib.util as u
        ld = m.SourceFileLoader("dsr", TOOL)
        mod = u.module_from_spec(u.spec_from_loader("dsr", ld))
        ld.exec_module(mod)
        src = mod.RULES
        self.assertNotIn("leave it for later", src)
        for w in ("close it with no reply", "an emoji only, no text",
                  "Reply only when the item asks a question"):
            self.assertIn(w, src)

    def test_defer_kind_printed_first_unchecked(self):
        self.fake_out("ACTION: defer\nlater")
        r = self.run_tool()  # check cmd is /bin/true; a defer is not checked
        self.assertEqual((r.returncode, r.stdout), (0, "ACTION: defer\nlater\n"))

    def test_bad_action_word_fails_with_one_line(self):
        self.fake_out("ACTION: shout\nhi")
        r = self.run_tool()
        self.assertEqual((r.returncode, r.stdout), (1, ""))
        errs = [x for x in r.stderr.splitlines() if not x.startswith("draft time")]
        self.assertEqual(errs, ["draft-shadow-reply: bad ACTION word (shout)"])

    def test_missing_action_line_fails(self):
        self.fake_out("just text")
        r = self.run_tool()
        self.assertEqual((r.returncode, r.stdout), (1, ""))
        self.assertIn("first line is not ACTION: KIND", r.stderr)


if __name__ == "__main__":
    unittest.main()
