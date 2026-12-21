"""Tests for modules/hooks/dispatch.py (#1758).
Run: python3 -I tests/hooks/test_dispatch.py
"""
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
HOOKS = os.path.join(HERE, "..", "..", "modules", "hooks")
DISPATCH = os.path.join(HOOKS, "dispatch.py")
sys.path.insert(0, HOOKS)
import dispatch  # noqa: E402
from lib import policy, roles, settings, splitter  # noqa: E402


def ev(tool, event="PreToolUse", **inp):
    return {"hook_event_name": event, "tool_name": tool, "tool_input": inp}


class Base(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.task = os.path.join(self.d.name, "task")
        os.mkdir(self.task)
        self.env = {"STATE_DIR": os.path.join(self.d.name, "state"),
                    "TASK_DIR": self.task}

    def tearDown(self):
        self.d.cleanup()

    def run_hook(self, data, **env):
        e = dict(self.env, **env)
        err = io.StringIO()
        raw = data if isinstance(data, str) else json.dumps(data)
        return dispatch.run(io.StringIO(raw), err, e), err.getvalue()

    def spool(self):
        p = os.path.join(self.env["STATE_DIR"], "pain-spool", "hooks.jsonl")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            return [json.loads(x) for x in f]


class Roles(Base):
    def test_unset_is_operator(self):
        self.assertEqual(roles.effective_role({}), ("operator", "operator"))
        self.assertEqual(roles.effective_role({"CLAUDE_ROLE": " "}),
                         ("operator", "operator"))

    def test_unknown_is_safe_default(self):
        self.assertEqual(roles.effective_role({"CLAUDE_ROLE": "nope"}),
                         ("nope", "safe-default"))

    def test_operator_allows_a_write_anywhere(self):
        rc, _ = self.run_hook(ev("Write", file_path="/etc/x"))
        self.assertEqual(rc, 0)

    def test_unknown_role_denies_write_outside_task(self):
        rc, err = self.run_hook(ev("Write", file_path="/etc/x"),
                                CLAUDE_ROLE="nope")
        self.assertEqual(rc, 2)
        self.assertIn("task directory", err)
        self.assertEqual(self.spool()[0]["kind"], "hook.deny")

    def test_unknown_role_write_inside_task(self):
        f = os.path.join(self.task, "a.txt")
        self.assertEqual(self.run_hook(ev("Write", file_path=f),
                                       CLAUDE_ROLE="nope")[0], 0)

    def test_dotdot_escape_denied(self):
        f = os.path.join(self.task, "..", "x")
        self.assertEqual(self.run_hook(ev("Edit", file_path=f),
                                       CLAUDE_ROLE="nope")[0], 2)

    def test_symlink_escape_denied(self):
        link = os.path.join(self.task, "l")
        os.symlink("/etc", link)
        self.assertEqual(self.run_hook(
            ev("Write", file_path=link + "/x"), CLAUDE_ROLE="nope")[0], 2)

    def test_no_task_dir_denies_all_writes(self):
        env = dict(self.env)
        del env["TASK_DIR"]
        self.env = env
        f = os.path.join(self.task, "a")
        self.assertEqual(self.run_hook(ev("Write", file_path=f),
                                       CLAUDE_ROLE="nope")[0], 2)

    def test_unknown_role_reads_allowed(self):
        self.assertEqual(self.run_hook(ev("Read", file_path="/etc/hosts"),
                                       CLAUDE_ROLE="nope")[0], 0)

    def test_unknown_tool_denied(self):
        self.assertEqual(self.run_hook(ev("Agent"), CLAUDE_ROLE="nope")[0], 2)

    def test_non_pretooluse_allowed(self):
        self.assertEqual(self.run_hook(
            ev("Write", event="PostToolUse", file_path="/etc/x"),
            CLAUDE_ROLE="nope")[0], 0)


class Splitter(Base):
    """Cases from test_require_task_line.sh, through the imported splitter
    and the dispatcher's Bash rule."""
    ALLOW = ['tools/doing "#5 x"', 'cd ~/r; tools/board cards-json',
             'gh issue view 5 --repo o/r',
             'git status && git log --oneline -3', 'git -C /r log -1',
             'tools/secretary next 2>&1 | head -30',
             'tools/doing "#700 x" >/dev/null 2>&1', 'tools/doing "a; rm y"']
    DENY = ['ls /', 'tools/doing "#5 x"; rm -rf /tmp/y',
            'tools/board cards-json | python3 -c "x"',
            'echo "tools/doing x"', 'cd x; rm -f y',
            'tools/doing "x" 2>&1; rm -f y', 'tools/doing "x" > /etc/y',
            'tools/doing "x" 2>&1 | rm y', 'tools/doing "$(rm y)" 2>&1',
            'tools/doing "x" 2>&1 rm y']

    def test_imported_not_copied(self):
        self.assertTrue(splitter.read_only.__module__ == "lib.splitter")
        self.assertTrue(splitter.SEGMENT.search("a && b"))
        with open(os.path.join(HOOKS, "lib", "splitter.py")) as f:
            src = f.read()
        self.assertNotIn("def allowed_command", src)

    def test_cases(self):
        for c in self.ALLOW:
            self.assertEqual(self.run_hook(ev("Bash", command=c),
                                           CLAUDE_ROLE="nope")[0], 0, c)
        for c in self.DENY:
            self.assertEqual(self.run_hook(ev("Bash", command=c),
                                           CLAUDE_ROLE="nope")[0], 2, c)


class FailClosed(Base):
    def test_garbage_input_blocks(self):
        rc, err = self.run_hook("not json", CLAUDE_ROLE="nope")
        self.assertEqual(rc, 2)
        self.assertEqual(self.spool()[0]["kind"], "hook.error")

    def test_crash_in_policy_blocks_pretooluse(self):
        orig = policy.decide
        policy.decide = lambda *a: 1 / 0
        try:
            rc, _ = self.run_hook(ev("Bash", command="ls"))
        finally:
            policy.decide = orig
        self.assertEqual(rc, 2)

    def test_crash_on_other_event_fails_open(self):
        orig = policy.decide
        policy.decide = lambda *a: 1 / 0
        try:
            rc, _ = self.run_hook(ev("Bash", event="Stop"))
        finally:
            policy.decide = orig
        self.assertEqual(rc, 0)

    def test_process_level_exit_codes(self):
        env = dict(os.environ, **self.env, CLAUDE_ROLE="nope")
        for inp, want in (("{", 2), (json.dumps(ev("Read", file_path="/x")), 0),
                          (json.dumps(ev("Write", file_path="/etc/x")), 2)):
            p = subprocess.run([sys.executable, "-I", DISPATCH], input=inp,
                               text=True, capture_output=True, env=env)
            self.assertEqual(p.returncode, want, inp)

    def test_settings_snippet_blocks_on_failure(self):
        blk = settings.hooks_block(DISPATCH)["hooks"]
        self.assertEqual(set(blk), set(settings.EVENTS))
        for e in blk.values():
            h = e[0]["hooks"][0]
            self.assertEqual(h["onFailure"], "block")
            self.assertEqual(h["args"], ["-I", DISPATCH])


if __name__ == "__main__":
    unittest.main()
