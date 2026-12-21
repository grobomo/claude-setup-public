#!/usr/bin/env python3
"""Tests for modules/deadman/third-watcher-ping (#1812). Fake URL = local http server."""
import http.server, os, subprocess, sys, tempfile, threading, time, unittest

P = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "deadman", "third-watcher-ping")


class Srv:
    def __init__(self, delay=0, code=200):
        got = self.got = []

        class H(http.server.BaseHTTPRequestHandler):
            def do_GET(s):
                got.append(s.path)
                time.sleep(delay)
                try:
                    s.send_response(code); s.send_header("Content-Length", "0"); s.end_headers()
                except OSError:
                    pass
            def log_message(s, *a): pass
        self.s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.url = "http://127.0.0.1:%d/uuid" % self.s.server_address[1]
        threading.Thread(target=self.s.serve_forever, daemon=True).start()

    def close(self):
        self.s.shutdown(); self.s.server_close()


class T(unittest.TestCase):
    def run_p(self, f, args=(), **env):
        e = dict(os.environ, THIRD_WATCHER_URL_FILE=f, **env)
        t = time.time()
        r = subprocess.run([P, *args], env=e, capture_output=True, text=True, timeout=60)
        return r, time.time() - t

    def urlfile(self, url):
        d = tempfile.TemporaryDirectory(); self.addCleanup(d.cleanup)
        f = os.path.join(d.name, "u"); open(f, "w").write(url + "\n")
        return f

    def test_sends_ok_and_fail(self):
        s = Srv(); self.addCleanup(s.close)
        f = self.urlfile(s.url)
        self.assertEqual(self.run_p(f)[0].returncode, 0)
        self.assertEqual(self.run_p(f, ["fail"])[0].returncode, 0)
        self.assertEqual(s.got, ["/uuid", "/uuid/fail"])

    def test_off_without_file(self):
        r, _ = self.run_p("/nonexistent/url-file")
        self.assertEqual((r.returncode, r.stdout, r.stderr), (0, "", ""))

    def test_timeout_honoured_and_exit_0(self):
        s = Srv(delay=5); self.addCleanup(s.close)
        r, dt = self.run_p(self.urlfile(s.url), THIRD_WATCHER_MAX_TIME="1")
        self.assertEqual(r.returncode, 0)
        self.assertIn("send failed", r.stderr)
        self.assertLess(dt, 12)  # 4 tries x 1s + retry waits, not 4 x 5s

    def test_default_timeout_is_10(self):
        src = open(P).read()
        self.assertIn('THIRD_WATCHER_MAX_TIME:-10', src)

    def test_failure_exits_0_server_error_and_no_url_leak(self):
        s = Srv(code=500); self.addCleanup(s.close)
        r, _ = self.run_p(self.urlfile(s.url))
        self.assertEqual(r.returncode, 0)
        self.assertNotIn("uuid", r.stderr)

    def test_dead_port_exits_0(self):
        r, _ = self.run_p(self.urlfile("http://127.0.0.1:1/x"), THIRD_WATCHER_MAX_TIME="1")
        self.assertEqual(r.returncode, 0)


if __name__ == "__main__":
    unittest.main()
