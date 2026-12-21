"""Replay of the old deny hooks' own test cases (#1772). Run: python3 -I FILE

Cases are read from the old test files (lines "bash_ WANT 'CMD'").
Each goes to the OLD hooks (deny-raw-gh-comment.py, deny-pipeline-actions.py;
exit 2 = deny) and to the NEW dispatcher in shadow mode as role manager.
Shadow mode must exit 0 and log "would deny: ROW" exactly when the old
hooks deny. A difference must be listed, with a reason, in
accepted-diffs.json; a listed diff that no longer happens also fails.
Not replayed: guard-protected-merge (needs a fake gh and PR state; the
table denies every gh pr merge, see accepted-diffs.json "notes"), and
multi-line (heredoc) cases.
"""
import atexit
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OLDDIR = os.path.join(ROOT, "modules", "claude", "continuous-work")
DISPATCH = os.path.join(ROOT, "modules", "hooks", "dispatch.py")
HERE = os.path.dirname(os.path.abspath(__file__))
OLD_HOOKS = ["deny-raw-gh-comment.py", "deny-pipeline-actions.py"]
OLD_TESTS = ["test_deny_raw_gh_comment.sh", "test_deny_pipeline_actions.sh"]
CASE = re.compile(r"""^bash_ ([02]) (?:'([^']*)'|"([^"]*)")\s*$""")
STOP = "== valid flag"  # later cases need a break-glass flag file

TMP = tempfile.mkdtemp()
atexit.register(shutil.rmtree, TMP, True)


def cases():
    out = []
    for name in OLD_TESTS:
        with open(os.path.join(OLDDIR, "tests", name)) as f:
            for line in f:
                if STOP in line:
                    break
                m = CASE.match(line.rstrip("\n"))
                if m:
                    out.append((m.group(2) if m.group(2) is not None
                                else m.group(3)))
    return sorted(set(out))


def payload(cmd):
    return json.dumps({"hook_event_name": "PreToolUse",
                       "tool_name": "Bash",
                       "tool_input": {"command": cmd}})


def old_denies(cmd):
    env = {"PATH": os.environ["PATH"], "STATE_DIR": os.path.join(TMP, "st")}
    for h in OLD_HOOKS:
        p = subprocess.run([sys.executable, "-I", os.path.join(OLDDIR, h)],
                           input=payload(cmd), env=env,
                           capture_output=True, text=True)
        if p.returncode == 2:
            return True
    return False


def new_shadow(cmd, mode="shadow"):
    """-> (exit code, 'would deny' row or None)."""
    spool = tempfile.mkdtemp(dir=TMP)
    env = {"PATH": os.environ["PATH"], "CLAUDE_ROLE": "manager",
           "HOOK_MODE": mode, "HOOK_SPOOL_DIR": spool}
    p = subprocess.run([sys.executable, "-I", DISPATCH], input=payload(cmd),
                       env=env, capture_output=True, text=True)
    with open(os.path.join(spool, "hooks.log")) as f:
        m = re.search(r"would deny: (\S+)", f.read())
    return p.returncode, (m.group(1) if m else None)


with open(os.path.join(HERE, "accepted-diffs.json")) as _f:
    ACCEPTED = json.load(_f)


class Replay(unittest.TestCase):
    def test_corpus_is_not_empty(self):
        self.assertGreater(len(cases()), 60)

    def test_replay_matches_old_hooks_or_is_accepted(self):
        seen = set()
        for cmd in cases():
            old = old_denies(cmd)
            code, row = new_shadow(cmd)
            self.assertEqual(code, 0, "shadow mode must allow: " + cmd)
            new = row is not None
            if old == new:
                continue
            seen.add(cmd)
            with self.subTest(cmd=cmd):
                e = ACCEPTED["diffs"].get(cmd)
                self.assertIsNotNone(e, "unlisted diff (old deny=%s, new "
                                     "would-deny=%s): %s" % (old, new, cmd))
                self.assertEqual(e["old"], "deny" if old else "allow")
                self.assertTrue(e["reason"].strip())
        stale = set(ACCEPTED["diffs"]) - seen
        self.assertFalse(stale, "listed diffs that no longer differ: %s"
                         % sorted(stale))

    def test_accepted_diffs_are_old_cases(self):
        corpus = set(cases())
        for cmd in ACCEPTED["diffs"]:
            self.assertIn(cmd, corpus)

    def test_known_gaps_are_all_listed(self):
        with open(os.path.join(HERE, "fixtures", "known-gaps.json")) as f:
            gaps = json.load(f)["gaps"]
        for cmd in gaps:
            self.assertIn(cmd, ACCEPTED["diffs"])


class Shadow(unittest.TestCase):
    DENY = "gh pr comment 7 -b x"

    def test_shadow_allows_and_logs(self):
        self.assertEqual(new_shadow(self.DENY), (0, "raw-gh-comment"))

    def test_shadow_counts_would_deny_lines(self):
        spool = tempfile.mkdtemp(dir=TMP)
        env = {"PATH": os.environ["PATH"], "CLAUDE_ROLE": "manager",
               "HOOK_MODE": "shadow", "HOOK_SPOOL_DIR": spool}
        for c in [self.DENY, "gh pr view 1", "gh pr merge 3", "gh pr list"]:
            subprocess.run([sys.executable, "-I", DISPATCH], input=payload(c),
                           env=env, capture_output=True, text=True)
        with open(os.path.join(spool, "hooks.log")) as f:
            n = f.read().count("would deny:")
        self.assertEqual(n, 2)

    def test_enforce_still_blocks(self):
        self.assertEqual(new_shadow(self.DENY, mode="")[0], 2)
        self.assertEqual(new_shadow(self.DENY, mode="Shadow")[0], 2)

    def test_crash_blocks_in_enforce_and_allows_in_shadow(self):
        def run(mode):
            bad = os.path.join(TMP, "bad.json")
            with open(bad, "w") as f:
                f.write("{not json")
            env = {"PATH": os.environ["PATH"], "HOOK_POLICY": bad,
                   "HOOK_MODE": mode,
                   "HOOK_SPOOL_DIR": tempfile.mkdtemp(dir=TMP)}
            p = subprocess.run([sys.executable, "-I", DISPATCH],
                               input=payload("ls"), env=env,
                               capture_output=True, text=True)
            return p.returncode
        self.assertEqual(run(""), 2)
        self.assertEqual(run("shadow"), 0)


if __name__ == "__main__":
    unittest.main()
