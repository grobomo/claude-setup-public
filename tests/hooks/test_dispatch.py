"""Tests for modules/hooks/dispatch.py (#1758). Run: python3 -I FILE"""
import atexit
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
DISPATCH = os.path.join(ROOT, "modules", "hooks", "dispatch.py")
OLD = os.path.join(ROOT, "modules", "claude", "continuous-work")
sys.path.insert(0, os.path.join(ROOT, "modules", "hooks"))
from lib import splitter  # noqa: E402

TMP = tempfile.mkdtemp()
atexit.register(shutil.rmtree, TMP, True)
BASH_DENY = {"id": "no-rm", "event": "PreToolUse", "tool": "Bash",
             "command": r"^rm\b", "action": "deny", "reason": "no rm"}
POLICY = {"onFailure": "block", "roles": {
    "operator": [],
    "builder": [BASH_DENY,
                {"id": "ctx", "event": "SessionStart",
                 "action": "context", "reason": "hello"}]}}


def run(data, role=None, policy=POLICY, raw=None, extra=None):
    pf = os.path.join(TMP, "p.json")
    with open(pf, "w") as f:
        f.write(policy if isinstance(policy, str) else json.dumps(policy))
    env = {"PATH": os.environ["PATH"], "HOOK_POLICY": pf,
           "HOOK_SPOOL_DIR": os.path.join(TMP, "spool")}
    if role is not None:
        env["CLAUDE_ROLE"] = role
    env.update(extra or {})
    p = subprocess.run([sys.executable, "-I", DISPATCH], env=env,
                       input=raw if raw is not None else json.dumps(data),
                       capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr


def bash(cmd):
    return {"hook_event_name": "PreToolUse", "tool_name": "Bash",
            "tool_input": {"command": cmd}, "cwd": TMP}


def write(path):
    return {"hook_event_name": "PreToolUse", "tool_name": "Write",
            "tool_input": {"file_path": path}, "cwd": TMP}


class Roles(unittest.TestCase):
    def test_unset_role_is_operator(self):
        self.assertEqual(run(bash("rm -rf x"))[0], 0)
        self.assertEqual(run(write("/etc/x"))[0], 0)

    def test_empty_role_is_operator(self):
        self.assertEqual(run(write("/etc/x"), role="")[0], 0)

    def test_operator_default_without_table(self):
        self.assertEqual(run(write("/etc/x"), policy={})[0], 0)

    def test_known_role_row_denies_and_allows(self):
        rc, _, err = run(bash("ls; rm x"), role="builder")
        self.assertEqual((rc, err.strip()), (2, "no rm"))
        self.assertEqual(run(bash("ls"), role="builder")[0], 0)
        # quoted text is not a command
        self.assertEqual(run(bash("echo 'rm x'"), role="builder")[0], 0)

    def test_context_action_prints(self):
        d = {"hook_event_name": "SessionStart"}
        self.assertEqual(run(d, role="builder")[:2], (0, "hello\n"))

    def test_unknown_role_denies_writes_outside_task_dir(self):
        for r in ("nosuch", "Builder", "../x"):
            self.assertEqual(run(write("/etc/x"), role=r)[0], 2, r)
            self.assertEqual(run(write(TMP + "/../x"), role=r)[0], 2, r)

    def test_unknown_role_allows_inside_and_reads(self):
        self.assertEqual(run(write(TMP + "/a/b"), role="nosuch")[0], 0)
        self.assertEqual(run(write("rel.txt"), role="nosuch")[0], 0)
        rd = {"hook_event_name": "PreToolUse", "tool_name": "Read",
              "tool_input": {"file_path": "/etc/passwd"}, "cwd": TMP}
        self.assertEqual(run(rd, role="nosuch")[0], 0)

    def test_unknown_role_task_dir_env_wins(self):
        other = os.path.join(TMP, "task")
        self.assertEqual(run(write(other + "/f"), role="nosuch",
                             extra={"TASK_DIR": other})[0], 0)
        self.assertEqual(run(write(TMP + "/f"), role="nosuch",
                             extra={"TASK_DIR": other})[0], 2)

    def test_unknown_role_no_base_denies(self):
        d = write("/x")
        del d["cwd"]
        self.assertEqual(run(d, role="nosuch")[0], 2)

    def test_empty_table_does_not_open_unknown_role(self):
        self.assertEqual(run(write("/etc/x"), role="nosuch", policy={})[0], 2)


class Failure(unittest.TestCase):
    BAD = {"onFailure": "block", "roles": {"builder": [
        {"id": "x", "event": "PreToolUse", "tool": "(",
         "action": "deny"}]}}

    def test_crashing_table_blocks(self):
        self.assertEqual(run(bash("ls"), role="builder", policy=self.BAD)[0], 2)

    def test_bad_json_policy_blocks(self):
        self.assertEqual(run(bash("ls"), policy="{nope")[0], 2)

    def test_bad_stdin_blocks(self):
        self.assertEqual(run(None, raw="not json")[0], 2)
        self.assertEqual(run(None, raw="[1]")[0], 2)

    def test_bad_action_blocks(self):
        p = {"roles": {"builder": [{"event": "PreToolUse",
                                    "tool": "Bash", "action": "alow"}]}}
        self.assertEqual(run(bash("ls"), role="builder", policy=p)[0], 2)

    def test_default_on_failure_is_block(self):
        bad = {"roles": self.BAD["roles"]}
        self.assertEqual(run(bash("ls"), role="builder", policy=bad)[0], 2)

    def test_on_failure_allow_is_honoured(self):
        bad = dict(self.BAD, onFailure="allow")
        self.assertEqual(run(bash("ls"), role="builder", policy=bad)[0], 0)

    def test_error_is_spooled(self):
        run(bash("ls"), role="builder", policy=self.BAD)
        with open(os.path.join(TMP, "spool", "hooks.log")) as f:
            self.assertIn("ERROR", f.read())


class Splitter(unittest.TestCase):
    def test_imported_not_copied(self):
        with open(os.path.join(ROOT, "modules", "hooks", "lib",
                               "splitter.py")) as f:
            self.assertNotIn("SEGMENT = re.compile", f.read())
        self.assertIs(splitter.allowed_command,
                      splitter._rtl.allowed_command)

    def test_segments(self):
        self.assertEqual(splitter.segments("a | b; c && d || e\nf"),
                         list("abcdef"))
        # text inside quotes is not split
        self.assertEqual(len(splitter.segments("echo 'a; b'")), 1)

    def test_old_cases(self):
        ok = ['tools/doing "#5 x"', "cd ~/r; tools/board cards-json",
              "gh issue view 5 --repo o/r", "git status | head",
              'tools/doing "x" 2>&1']
        bad = ["ls /", "git push", "tools/board x; rm y",
               "gh issue view 5 && gh pr merge 1"]
        for c in ok:
            self.assertTrue(splitter.allowed_command(c), c)
        for c in bad:
            self.assertFalse(splitter.allowed_command(c), c)

    def test_old_hook_test_still_passes(self):
        t = os.path.join(OLD, "tests", "test_require_task_line.sh")
        p = subprocess.run(["bash", t], capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stdout[-500:])


if __name__ == "__main__":
    unittest.main()
