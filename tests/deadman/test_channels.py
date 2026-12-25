#!/usr/bin/env python3
"""Unit tests for modules/deadman (#1784, plan rebuild-phase-2 step 3). Fake clock files, file backend only."""
import json, os, subprocess, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
D = os.path.join(ROOT, "modules", "deadman")
sys.path.insert(0, D)
import channels  # noqa: E402


class Boom(channels.Channel):
    name = "boom"

    def send(self, kind, text, key):
        raise OSError("down")


class Base(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.addCleanup(self.t.cleanup)
        self.d = os.path.join(self.t.name, "vps")
        self.clock = os.path.join(self.t.name, "clock")
        self.set_clock(1000000)
        self.env = dict(os.environ, DEADMAN_DIR=self.d, DEADMAN_CLOCK_FILE=self.clock, PYTHONPATH="",
                        DEADMAN_CHANNELS="file:%s,file:%s" % (self.ch("a"), self.ch("b")),
                        DEADMAN_SEND_CMD=os.path.join(D, "deadman-record"))

    def ch(self, n):
        return os.path.join(self.t.name, n)

    def set_clock(self, v):
        open(self.clock, "w").write("%d\n" % v)

    def run_tool(self, name, *args, env=None, stdin=""):
        return subprocess.run(["python3", "-I", os.path.join(D, name)] + list(args), env=env or self.env,
                              input=stdin, capture_output=True, text=True)

    def ping(self, state):
        return self.run_tool("deadman-ping", state)

    def n(self, ch, kind):
        p = self.ch(ch)
        return len([f for f in (os.listdir(p) if os.path.isdir(p) else []) if f.startswith(kind + "-")])


class TestChannels(Base):
    def test_failing_channel_does_not_stop_the_other(self):
        good = channels.FileChannel(self.ch("a"))
        res = channels.deliver([Boom(), good], "alert", "x", "k1")
        self.assertIn("OSError", res["boom"])
        self.assertIsNone(res[good.name])
        self.assertEqual(self.n("a", "alert"), 1)

    def test_parse(self):
        self.assertEqual(len(channels.parse_channels("file:/x, file:/y")), 2)
        self.assertEqual(channels.parse_channels(""), [])
        with self.assertRaises(ValueError):
            channels.parse_channels("telnet:x")

    def test_check_retries_only_the_failed_channel(self):
        # channel b's directory is a plain file, so it fails; a works
        open(self.ch("b"), "w").close()
        self.ping("ok")
        self.set_clock(1000000 + 40 * 60)
        r = self.run_tool("deadman-check")
        self.assertEqual(r.returncode, 1)
        self.assertEqual((self.n("a", "alert"), r.stderr.count("failed")), (1, 1))
        os.remove(self.ch("b"))
        r = self.run_tool("deadman-check")
        self.assertEqual(r.returncode, 0)
        self.assertEqual((self.n("a", "alert"), self.n("b", "alert")), (1, 1))
        self.run_tool("deadman-check")
        self.assertEqual((self.n("a", "alert"), self.n("b", "alert")), (1, 1))


class TestCheck(Base):
    def alerts(self):
        return self.n("a", "alert"), self.n("b", "alert")

    def test_fail_ping_alerts_when_fresh_and_ok_does_not_clear(self):
        self.ping("ok")
        self.ping("fail")
        self.run_tool("deadman-check")
        self.assertEqual(self.alerts(), (1, 1))
        self.set_clock(1000000 + 60)
        self.ping("ok")  # a good tick ping must not clear a repair-failed state (E8)
        self.run_tool("deadman-check")
        self.assertEqual((self.alerts(), self.n("a", "recovered")), ((1, 1), 0))
        self.ping("repair-ok")
        self.run_tool("deadman-check")
        self.assertEqual((self.n("a", "recovered"), self.n("b", "recovered")), (1, 1))

    def test_reset_file_clears_fail(self):
        self.ping("fail")
        self.run_tool("deadman-check")
        open(os.path.join(self.d, "reset"), "w").close()
        self.run_tool("deadman-check")
        self.assertEqual(self.n("a", "recovered"), 1)
        self.assertFalse(os.path.exists(os.path.join(self.d, "reset")))

    def test_never_pinged_is_not_an_outage(self):
        self.run_tool("deadman-check")
        self.assertEqual(self.alerts(), (0, 0))

    def test_boundary_35_min(self):
        self.ping("ok")
        self.set_clock(1000000 + 35 * 60)
        self.run_tool("deadman-check")
        self.assertEqual(self.alerts(), (0, 0))
        self.set_clock(1000000 + 35 * 60 + 1)
        self.run_tool("deadman-check")
        self.assertEqual(self.alerts(), (1, 1))


class TestRecord(Base):
    def test_ignores_any_other_command(self):
        marker = os.path.join(self.t.name, "pwned")
        env = dict(self.env, SSH_ORIGINAL_COMMAND="touch %s; cat /etc/passwd" % marker)
        r = self.run_tool("deadman-record", env=env, stdin="ping ok 5\n")
        self.assertEqual(r.returncode, 0)
        self.assertFalse(os.path.exists(marker))
        self.assertEqual(json.load(open(os.path.join(self.d, "ping.json")))["at"], 5)
        for line in ("touch %s\n" % marker, "ping bogus 5\n", "ping ok 5; touch %s\n" % marker, "ping ok -5\n", "", "vps-ok x\n"):
            r = self.run_tool("deadman-record", env=env, stdin=line)
            self.assertEqual(r.returncode, 2, line)
        self.assertFalse(os.path.exists(marker))
        self.assertEqual(sorted(os.listdir(self.d)), ["ping.json"])

    def test_ping_send_failure_is_quiet_exit_1(self):
        env = dict(self.env, DEADMAN_SEND_CMD="false")
        r = self.run_tool("deadman-ping", "ok", env=env)
        self.assertEqual((r.returncode, r.stdout, r.stderr.count("\n")), (1, "", 1))
        self.assertEqual(self.run_tool("deadman-ping", "nonsense").returncode, 2)

    def test_readme_documents_the_key_line(self):
        text = open(os.path.join(D, "README.md")).read()
        self.assertIn('command="', text)
        self.assertIn("restrict", text)


class TestHttpAuthHint(unittest.TestCase):
    """401/403 say 'check the token'; other codes do not; secret masked (#2822)."""
    SECRET = "s3cr3tTOKEN"

    def call(self, code):
        import io, urllib.error, urllib.request
        url = "https://api.example.invalid/bot%s/send" % self.SECRET

        def fake(req, timeout=None):
            raise urllib.error.HTTPError(url, code, "x", {}, io.BytesIO(b""))
        orig = urllib.request.urlopen
        urllib.request.urlopen = fake
        try:
            with self.assertRaises(RuntimeError) as cm:
                channels.http("POST", url, {}, b"{}", self.SECRET)
        finally:
            urllib.request.urlopen = orig
        msg = str(cm.exception)
        self.assertNotIn(self.SECRET, msg)
        return msg

    def test_401_and_403_hint(self):
        for code in (401, 403):
            msg = self.call(code)
            self.assertIn("HTTP %d (auth refused: check the token" % code, msg)
            self.assertIn("***", msg)

    def test_500_no_hint(self):
        msg = self.call(500)
        self.assertTrue(msg.endswith("HTTP 500"), msg)


if __name__ == "__main__":
    unittest.main()
