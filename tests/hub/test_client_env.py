#!/usr/bin/env python3
"""Tests for modules/hub/client_env.py and its clients (#1992).

Temp dirs only: never reads the real /run or /etc paths.
"""
import os, shutil, subprocess, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "hub"))
import client_env  # noqa: E402

SECRET = "0123abcdef0123abcdef"
RAISE = os.path.join(ROOT, "tools", "pain-raise")

def _tmp(case):
    d = tempfile.mkdtemp()
    case.addCleanup(shutil.rmtree, d, True)
    return d


CLEAN = {k: v for k, v in os.environ.items()
         if k not in ("HUB_SOCKET", "HUB_AGENT_TOKEN", "HUB_TOKEN_FILE")}


class Resolver(unittest.TestCase):
    def setUp(self):
        self.old = dict(os.environ)
        os.environ.clear()
        os.environ.update(CLEAN)
        self.tmp = _tmp(self)

    def tearDown(self):
        os.environ.clear()
        os.environ.update(self.old)

    def tokfile(self, text):
        p = os.path.join(self.tmp, "tok")
        with open(p, "w") as f:
            f.write(text)
        os.environ["HUB_TOKEN_FILE"] = p
        return p

    def test_socket_default_and_env(self):
        self.assertEqual(client_env.socket_path(), "/run/claude-hub/hub.sock")
        os.environ["HUB_SOCKET"] = "/x/y.sock"
        self.assertEqual(client_env.socket_path(), "/x/y.sock")

    def test_default_token_file_is_per_account(self):
        import pwd
        me = pwd.getpwuid(os.getuid()).pw_name
        self.assertEqual(client_env.token_file(), "/etc/claude-hub/tokens.d/" + me)

    def test_file_beats_default_and_strips(self):
        self.tokfile("  %s\n" % SECRET)
        self.assertEqual(client_env.token(), SECRET)

    def test_env_token_wins_over_file(self):
        self.tokfile(SECRET)
        os.environ["HUB_AGENT_TOKEN"] = "from-env"
        self.assertEqual(client_env.token(), "from-env")

    def test_missing_and_non_hex_file(self):
        os.environ["HUB_TOKEN_FILE"] = os.path.join(self.tmp, "none")
        with self.assertRaisesRegex(client_env.ClientEnvError, "No such file"):
            client_env.token()
        for bad in ("", "zz" + SECRET, SECRET + " extra"):
            self.tokfile(bad)
            with self.assertRaises(client_env.ClientEnvError) as cm:
                client_env.token()
            self.assertIn("not a hex token", str(cm.exception))
            self.assertNotIn(SECRET, str(cm.exception))


class PainRaise(unittest.TestCase):
    def run_raise(self, **env):
        tmp = _tmp(self)
        e = dict(CLEAN, PAIN_SPOOL_DIR=os.path.join(tmp, "spool"), **env)
        r = subprocess.run([sys.executable, "-I", RAISE, "--retry-s", "0", "--kind", "k",
                            "--source", "t"], env=e, capture_output=True, text=True, timeout=60)
        return r, os.path.join(tmp, "spool")

    def test_no_socket_file_spools_exit_0(self):
        tmp = _tmp(self)
        tok = os.path.join(tmp, "tok")
        with open(tok, "w") as f:
            f.write(SECRET + "\n")
        r, sp = self.run_raise(HUB_SOCKET=os.path.join(tmp, "absent.sock"), HUB_TOKEN_FILE=tok)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("hub down, spooled", r.stdout)
        self.assertTrue(os.listdir(sp))
        self.assertNotIn(SECRET, r.stdout + r.stderr)

    def test_bad_token_file_one_line_no_traceback(self):
        tmp = _tmp(self)
        tok = os.path.join(tmp, "tok")
        with open(tok, "w") as f:
            f.write("not-hex-" + SECRET)
        r, _ = self.run_raise(HUB_SOCKET=os.path.join(tmp, "absent.sock"), HUB_TOKEN_FILE=tok)
        self.assertEqual(r.returncode, 2)
        self.assertEqual(r.stderr.strip().count("\n"), 0, r.stderr)
        self.assertIn("not a hex token", r.stderr)
        self.assertNotIn("Traceback", r.stderr)
        self.assertNotIn(SECRET, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
