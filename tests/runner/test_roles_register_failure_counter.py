"""Every runner role registers the failure-counter hook (#3018).
Run: python3 -I tests/runner/test_roles_register_failure_counter.py
Each role JSON has exactly one PostToolUseFailure command hook; it runs
python3 -I on modules/hooks/failure-counter.py via $CLAUDE_PROJECT_DIR
(code.claude.com/docs/en/hooks), the file exists, and enabledPlugins
stays. ROLES_DIR points at a mutated copy for a mutation check."""
import glob
import json
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
ROLES_DIR = os.environ.get("ROLES_DIR",
                           os.path.join(REPO, "modules", "runner", "roles"))
ROLES = sorted(glob.glob(os.path.join(ROLES_DIR, "*.json")))
REL = "modules/hooks/failure-counter.py"
PREFIX = '$CLAUDE_PROJECT_DIR/'


def failure_hooks(settings):
    out = []
    for group in settings.get("hooks", {}).get("PostToolUseFailure", []):
        for h in group.get("hooks", []):
            if h.get("type") == "command":
                out.append(h.get("command", ""))
    return out


class RolesRegisterFailureCounter(unittest.TestCase):
    def test_five_roles(self):
        self.assertEqual(len(ROLES), 5, ROLES)

    def test_each_role(self):
        for path in ROLES:
            with self.subTest(role=os.path.basename(path)):
                with open(path) as f:
                    s = json.load(f)["settings"]
                self.assertEqual(s.get("enabledPlugins"), {})
                cmds = failure_hooks(s)
                self.assertEqual(len(cmds), 1, cmds)
                cmd = cmds[0]
                self.assertTrue(cmd.startswith("python3 -I "), cmd)
                self.assertIn(PREFIX + REL, cmd)
                # path placeholder double-quoted (hooks docs, shell form)
                self.assertIn('"' + PREFIX + REL + '"', cmd)
                self.assertTrue(os.path.isfile(os.path.join(REPO, REL)))


if __name__ == "__main__":
    unittest.main()
