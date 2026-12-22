#!/usr/bin/env python3
"""Tests for the hc: (Healthchecks) deadman backend (#2024). Local fake HTTP server, no network."""
import contextlib, io, json, os, subprocess, sys, tempfile, threading, unittest
from http.server import BaseHTTPRequestHandler, HTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.join(HERE, "..", "..", "modules", "deadman")
sys.path.insert(0, MOD)
import channels  # noqa: E402

KEY = "PINGKEY0000"
LOG = []        # (method, path, body)
STATUS = [200]  # reply code


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        LOG.append((self.command, self.path, self.rfile.read(n).decode()))
        self.send_response(STATUS[0]); self.send_header("Content-Length", "0"); self.end_headers()


class T(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.srv = HTTPServer(("127.0.0.1", 0), H)
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()
        cls.url = "http://127.0.0.1:%d" % cls.srv.server_port

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()

    def setUp(self):
        LOG.clear(); STATUS[0] = 200
        self.t = tempfile.TemporaryDirectory(); self.addCleanup(self.t.cleanup)
        self.f = os.path.join(self.t.name, "hc-url")
        with open(self.f, "w") as f: f.write("https://hc-ping.com/%s\n" % KEY)
        os.chmod(self.f, 0o600)
        os.environ["DEADMAN_HC_URL"] = self.url
        os.environ["DEADMAN_DIR"] = os.path.join(self.t.name, "dm")
        self.ch = channels.parse_channels("hc:" + self.f)[0]

    def test_parse(self):
        self.assertEqual(type(self.ch).__name__, "HcChannel")
        with self.assertRaises(ValueError): channels.parse_channels("hc:")

    def test_alert_and_recovered(self):
        self.ch.send("alert", "clock stopped", "1734")
        self.ch.send("recovered", "back", "1734")
        self.assertEqual(LOG, [("POST", "/%s/1734/fail?create=1" % KEY, "clock stopped"),
                               ("POST", "/%s/1734?create=1" % KEY, "back")])

    def test_slug(self):
        self.assertEqual(channels.hc_slug("b1734_X.y/Z"), "b1734-x-y-z")
        self.ch.send("alert", "x", "B 9!")
        self.assertEqual(LOG[0][1], "/%s/b-9-/fail?create=1" % KEY)

    def test_body_cut(self):
        self.ch.send("alert", "a" * 100005, "k")
        self.assertEqual(len(LOG[0][2]), 100000)

    def test_two_keys_apart(self):
        self.ch.send("alert", "one", "k1"); self.ch.send("alert", "two", "k2")
        self.ch.send("recovered", "ok", "k1")
        self.assertEqual([p for _, p, _ in LOG], ["/%s/k1/fail?create=1" % KEY, "/%s/k2/fail?create=1" % KEY,
                                                  "/%s/k1?create=1" % KEY])

    def test_tick_keeps_closed_checks_fresh(self):
        self.ch.send("alert", "one", "k1"); self.ch.send("recovered", "ok", "k1")
        self.ch.send("alert", "two", "k2")
        LOG.clear()
        self.assertEqual(channels.tick([self.ch], ["k2"]), {self.ch.name: None})
        self.assertEqual([p for _, p, _ in LOG], ["/%s/k1?create=1" % KEY])  # k1 pinged, open k2 untouched

    def test_check_loop_ticks(self):
        """End to end: deadman-check with no outage pings the closed key, never the open one."""
        d = os.environ["DEADMAN_DIR"]
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "hc-slugs.json"), "w") as f: json.dump({"old": "closed"}, f)
        env = dict(os.environ, DEADMAN_CHANNELS="hc:" + self.f)
        env.pop("DEADMAN_PUSH_CMD", None)
        r = subprocess.run([sys.executable, "-I", os.path.join(MOD, "deadman-check")], env=env,
                           capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual([p for _, p, _ in LOG], ["/%s/old?create=1" % KEY])

    def test_secret_never_in_output(self):
        STATUS[0] = 500
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            r = channels.deliver([self.ch], "alert", "x", "k")
            os.environ["DEADMAN_HC_URL"] = "http://127.0.0.1:1"
            r2 = channels.deliver([self.ch], "alert", "x", "k")
            os.makedirs(os.environ["DEADMAN_DIR"], exist_ok=True)
            with open(os.path.join(os.environ["DEADMAN_DIR"], "hc-slugs.json"), "w") as f: f.write('{"z":"closed"}')
            r3 = channels.tick([self.ch], [])
        errs = json.dumps([r, r2, r3]) + out.getvalue()
        self.assertTrue(r[self.ch.name] and r2[self.ch.name] and r3[self.ch.name])
        self.assertNotIn(KEY, errs)
        self.assertNotIn("hc-ping.com", errs)


if __name__ == "__main__":
    unittest.main()
