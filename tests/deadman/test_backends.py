#!/usr/bin/env python3
"""Tests for the ntfy and GitHub deadman backends (#1993). Local fake HTTP server, no network."""
import io, json, os, sys, tempfile, threading, unittest, contextlib
from http.server import BaseHTTPRequestHandler, HTTPServer

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "deadman"))
import channels  # noqa: E402

SECRET = "s3cr3t-TOKEN-value"
ISSUES = []   # fake open issues
LOG = []      # (method, path, headers, body)


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _do(self):
        n = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(n).decode()
        LOG.append((self.command, self.path, dict(self.headers), body))
        out = {}
        if self.path.startswith("/fail"):
            self.send_response(500); self.end_headers(); return
        if self.command == "GET":
            out = [i for i in ISSUES if i["state"] == "open"]
        elif self.command == "POST" and self.path.endswith("/issues"):
            d = json.loads(body); d.update(number=len(ISSUES) + 1, state="open"); ISSUES.append(d); out = d
        elif self.command == "PATCH":
            num = int(self.path.rsplit("/", 1)[1]); ISSUES[num - 1]["state"] = json.loads(body)["state"]
        data = json.dumps(out).encode()
        self.send_response(200); self.send_header("Content-Length", str(len(data))); self.end_headers()
        self.wfile.write(data)
    do_GET = do_POST = do_PATCH = _do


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
        ISSUES.clear(); LOG.clear()
        self.t = tempfile.TemporaryDirectory(); self.addCleanup(self.t.cleanup)
        self.f = self.secret("tok", SECRET)
        os.environ["DEADMAN_NTFY_URL"] = self.url
        os.environ["DEADMAN_GITHUB_API"] = self.url

    def secret(self, name, val, mode=0o600):
        p = os.path.join(self.t.name, name)
        with open(p, "w") as f: f.write(val + "\n")
        os.chmod(p, mode)
        return p

    def gh(self):
        return channels.parse_channels("github:%s:o/r" % self.f)[0]

    def test_parse(self):
        c = channels.parse_channels("file:/x,ntfy:/n,github:/t:o/r")
        self.assertEqual([type(x).__name__ for x in c], ["FileChannel", "NtfyChannel", "GithubChannel"])
        for bad in ("github:/t", "github:/t:norepo", "ntfy:", "github::o/r"):
            with self.assertRaises(ValueError): channels.parse_channels(bad)

    def test_ntfy_shape(self):
        ch = channels.parse_channels("ntfy:" + self.secret("topic", "my-topic"))[0]
        ch.send("alert", "clock stopped", "k1"); ch.send("recovered", "back", "k1")
        (m, p, h, b), (_, _, h2, b2) = LOG
        self.assertEqual((m, p, b, h["Title"], h["Priority"]), ("POST", "/my-topic", "clock stopped", "deadman alert", "high"))
        self.assertEqual((b2, h2["Priority"]), ("back", "default"))

    def test_github_alert_dedupe_recover(self):
        ch = self.gh()
        ch.send("alert", "clock stopped\nmore", "k1"); ch.send("alert", "clock stopped\nmore", "k1")
        self.assertEqual(len(ISSUES), 1)
        self.assertEqual(ISSUES[0]["title"], "clock stopped")
        self.assertIn("<!-- deadman-key:k1 -->", ISSUES[0]["body"])
        post = [x for x in LOG if x[0] == "POST"][0]
        self.assertEqual(post[1], "/repos/o/r/issues")
        self.assertEqual(post[2]["Authorization"], "Bearer " + SECRET)
        ch.send("alert", "other", "k2"); self.assertEqual(len(ISSUES), 2)
        ch.send("recovered", "ok again", "k1")
        self.assertEqual([i["state"] for i in ISSUES], ["closed", "open"])
        self.assertTrue(any(x[0] == "POST" and x[1].endswith("/1/comments") for x in LOG))
        n = len(LOG); ch.send("recovered", "ok again", "k1")   # nothing open: no comment
        self.assertEqual([x[0] for x in LOG[n:]], ["GET"])

    def test_bad_files_refused(self):
        real = self.secret("real", SECRET)
        link = os.path.join(self.t.name, "link"); os.symlink(real, link)
        loose = self.secret("loose", SECRET, 0o640)
        for p in (link, loose, os.path.join(self.t.name, "missing")):
            for spec in ("ntfy:" + p, "github:%s:o/r" % p):
                with self.assertRaises(RuntimeError) as cm: channels.parse_channels(spec)[0].send("alert", "x", "k")
                self.assertNotIn(SECRET, str(cm.exception))
        self.assertEqual(LOG, [])

    def test_secret_not_in_errors_or_output(self):
        os.environ["DEADMAN_NTFY_URL"] = self.url + "/fail"
        os.environ["DEADMAN_GITHUB_API"] = "http://127.0.0.1:1"
        topic = self.secret("topic", SECRET)
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            r = channels.deliver(channels.parse_channels("ntfy:%s,github:%s:o/r" % (topic, self.f)), "alert", "x", "k")
        self.assertTrue(all(r.values()))
        self.assertNotIn(SECRET, json.dumps(r) + out.getvalue())

    def test_one_failure_leaves_other(self):
        os.environ["DEADMAN_GITHUB_API"] = "http://127.0.0.1:1"
        loose = self.secret("loose", "t", 0o644)
        d = os.path.join(self.t.name, "out")
        r = channels.deliver(channels.parse_channels("github:%s:o/r,file:%s" % (loose, d)), "alert", "x", "k")
        self.assertIsNotNone(r["github:%s:o/r" % loose]); self.assertIsNone(r["file:" + d])
        self.assertTrue(os.path.exists(os.path.join(d, "alert-k.txt")))


if __name__ == "__main__":
    unittest.main()
