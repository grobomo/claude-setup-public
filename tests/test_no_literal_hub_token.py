#!/usr/bin/env python3
"""No .py under modules/ sends X-Agent-Token with a string literal (#2686).
A fixed token is refused by the real hub (HTTP 401, only account tokens work);
use client_env.token(). Run: python3 -I tests/test_no_literal_hub_token.py
Env NOLIT_ROOT: scan that dir instead of modules/ (for the self-test)."""
import ast
import os
import sys
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SCAN = os.environ.get("NOLIT_ROOT") or os.path.join(ROOT, "modules")
# path relative to the scan root -> why a literal fallback is still allowed
ALLOWED = {
    "comms-app/hub_wake.py": "wake is best effort and never raises; comms-app ships without modules/hub (#670)",
    "sync/shim.py": "env HUB_AGENT_TOKEN wins; the literal is only the stub-hub name for its own tests",
}


def literal_uses(path):
    """Line numbers where an X-Agent-Token value holds a string literal or a module-level string constant."""
    with open(path, encoding="utf-8") as f:
        tree = ast.parse(f.read(), path)
    consts = {t.id for n in tree.body if isinstance(n, ast.Assign) and isinstance(n.value, ast.Constant)
              and isinstance(n.value.value, str) for t in n.targets if isinstance(t, ast.Name)}
    bad = []

    def holds_literal(v):
        return any((isinstance(x, ast.Constant) and isinstance(x.value, str)) or
                   (isinstance(x, ast.Name) and x.id in consts) for x in ast.walk(v))

    def is_key(k):
        return isinstance(k, ast.Constant) and k.value == "X-Agent-Token"

    for n in ast.walk(tree):
        if isinstance(n, ast.Dict):
            for k, v in zip(n.keys, n.values):
                if is_key(k) and holds_literal(v):
                    bad.append(n.lineno)
                    break
        elif isinstance(n, ast.Assign) and holds_literal(n.value):
            # h["X-Agent-Token"] = "lit"
            if any(isinstance(t, ast.Subscript) and is_key(t.slice) for t in n.targets):
                bad.append(n.lineno)
        elif isinstance(n, ast.Call) and isinstance(n.func, ast.Name) and n.func.id == "dict":
            # dict(**{"X-Agent-Token": "lit"}) is caught as a Dict; dict([("X-Agent-Token", "lit")])
            for x in ast.walk(n):
                if isinstance(x, ast.Tuple) and len(x.elts) == 2 and is_key(x.elts[0]) and holds_literal(x.elts[1]):
                    bad.append(n.lineno)
                    break
    return sorted(set(bad))


class T(unittest.TestCase):
    def test_no_literal_token(self):
        found = []
        for d, _, fs in os.walk(SCAN):
            for f in fs:
                p = os.path.join(d, f)
                if f.endswith(".py") and os.path.relpath(p, SCAN).replace(os.sep, "/") not in ALLOWED:
                    found += ["%s:%d" % (os.path.relpath(p, SCAN), ln) for ln in literal_uses(p)]
        self.assertEqual(found, [], "literal X-Agent-Token; use client_env.token() (#2686)")

    def test_detects_old_literal(self):
        import tempfile
        with tempfile.TemporaryDirectory() as t:
            p = os.path.join(t, "x.py")
            with open(p, "w") as f:
                f.write('TOKEN = "a"\nh = {"X-Agent-Token": TOKEN}\ng = {"X-Agent-Token": "b"}\n'
                               'k = {"X-Agent-Token": os.environ.get("E", "c")}\nok = {"X-Agent-Token": tok()}\n')
            self.assertEqual(literal_uses(p), [2, 3, 4])

    def test_detects_subscript_and_dict_call(self):
        import tempfile
        with tempfile.TemporaryDirectory() as t:
            p = os.path.join(t, "x.py")
            with open(p, "w") as f:
                f.write('h = {}\nh["X-Agent-Token"] = "a"\ng = dict([("X-Agent-Token", "b")])\n'
                        'k = dict(**{"X-Agent-Token": "c"})\nh["X-Agent-Token"] = tok()\nh["Other"] = "z"\n')
            self.assertEqual(literal_uses(p), [2, 3, 4])

    def test_allowed_match_is_exact_path(self):
        import subprocess
        import tempfile
        with tempfile.TemporaryDirectory() as t:
            for rel in ("other/sync/shim.py", "sync/shim.py"):
                os.makedirs(os.path.join(t, os.path.dirname(rel)), exist_ok=True)
                with open(os.path.join(t, rel), "w") as f:
                    f.write('h = {"X-Agent-Token": "a"}\n')
            r = subprocess.run([sys.executable, "-I", os.path.abspath(__file__), "T.test_no_literal_token"],
                               env={"NOLIT_ROOT": t}, capture_output=True, text=True)
            self.assertNotEqual(r.returncode, 0)
            self.assertIn("other/sync/shim.py:1", r.stderr)
            self.assertNotIn("\nsync/shim.py", r.stderr.replace("other/sync/shim.py", ""))

    def test_allowed_files_exist(self):
        for a in ALLOWED:
            self.assertTrue(os.path.isfile(os.path.join(ROOT, "modules", a)), a)


if __name__ == "__main__":
    unittest.main()
