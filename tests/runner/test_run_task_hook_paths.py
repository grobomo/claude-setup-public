"""run-task pins $CLAUDE_PROJECT_DIR in RUN_DIR/settings.json hooks to its repo root (#3026).
Run: python3 -I tests/runner/test_run_task_hook_paths.py
Fake claude, run started from cwd /tmp: the hook script path must exist
and a fake failure payload must exit 0. RUN_TASK_PATH: mutated copy."""
import json
import os
import shlex
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, "..", ".."))
RUN_TASK = os.environ.get("RUN_TASK_PATH", os.path.join(ROOT, "modules", "runner", "run-task"))


class HookPaths(unittest.TestCase):
    def test_settings_hook_resolves(self):
        t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, t, True)
        os.mkdir(os.path.join(t, "bin"))
        c = os.path.join(t, "bin", "claude")
        with open(c, "w") as f:
            f.write('#!/bin/bash\nif [ "$1" = --version ]; then echo 2.1.300; fi\nexit 0\n')
        os.chmod(c, 0o755)
        env = dict(os.environ, PATH=os.path.join(t, "bin") + os.pathsep + os.environ["PATH"],
                   FAILURE_COUNTER_DIR=t, PAIN_RAISE="/bin/false")
        env.pop("CLAUDE_PROJECT_DIR", None)
        run_dir = os.path.join(t, "run")
        subprocess.run([sys.executable, RUN_TASK, "--task", "x", "--lease", "x",
                        "--role", "builder", "--sock", os.path.join(t, "none"),
                        "--run-dir", run_dir, "--token", "t"],
                       env=env, cwd="/tmp", capture_output=True, text=True, timeout=60)
        with open(os.path.join(run_dir, "settings.json")) as f:
            st = json.load(f)
        cmd = st["hooks"]["PostToolUseFailure"][0]["hooks"][0]["command"]
        self.assertNotIn("CLAUDE_PROJECT_DIR", cmd)
        words = shlex.split(cmd)
        self.assertTrue(os.path.isfile(words[-1]), words)
        # claude would set CLAUDE_PROJECT_DIR to the home dir: must not matter
        env["CLAUDE_PROJECT_DIR"] = t
        payload = json.dumps({"session_id": "s", "tool_name": "Bash", "error": "boom"})
        r = subprocess.run(cmd, shell=True, input=payload, env=env, cwd="/tmp",
                           capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_quoting(self):
        import importlib.machinery
        import importlib.util
        ld = importlib.machinery.SourceFileLoader("rt", RUN_TASK)
        rt = importlib.util.module_from_spec(importlib.util.spec_from_loader("rt", ld))
        ld.exec_module(rt)
        out = rt.pin_project_dir({"a": [{"command": 'x "$CLAUDE_PROJECT_DIR/m n/h.py"'}]}, "/r o")
        self.assertEqual(shlex.split(out["a"][0]["command"]), ["x", "/r o/m n/h.py"])


if __name__ == "__main__":
    unittest.main()
