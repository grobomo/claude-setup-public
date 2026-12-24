#!/usr/bin/env python3
"""A hub that accepts only the account token: import_board, follow and Hub (#2686).
Run: python3 -I tests/ingest/test_account_token.py. Env INGEST_DIR: a mutated copy.
A proxy answers 401 unless X-Agent-Token is the account token, else passes the call to the hub stub."""
import os
import shutil
import socket
import socketserver
import http.server
import subprocess
import sys
import tempfile
import threading
import unittest
import warnings

warnings.simplefilter("ignore")
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
ING = os.environ.get("INGEST_DIR") or os.path.join(ROOT, "modules", "ingest")
ACCT = "5e5e5e"
os.environ["HUB_AGENT_TOKEN"] = ACCT
sys.path.insert(0, ING)
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
import hubclient  # noqa: E402
import import_board  # noqa: E402
import follow  # noqa: E402
import ingest  # noqa: E402

CARDS = [{"number": 7, "title": "T", "state": "open", "priority": "high", "deadline": "2026-12-31", "links": []}]


class Proxy(http.server.BaseHTTPRequestHandler):
    stub = None
    seen = []

    def _do(self):
        n = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(n)
        tok = self.headers.get("X-Agent-Token")
        Proxy.seen.append(tok)
        if tok != ACCT:
            out, st = b'{"error":"unauthorized"}', 401
        else:
            c = hubclient._Conn(Proxy.stub)
            c.request(self.command, self.path, body=body or None,
                      headers={"X-Agent-Token": "harness", "Content-Type": "application/json"})
            r = c.getresponse()
            out, st = r.read(), r.status
            c.close()
        self.send_response(st)
        self.send_header("Content-Length", str(len(out)))
        self.end_headers()
        self.wfile.write(out)

    do_GET = do_POST = _do

    def log_message(self, *a):
        pass

    def address_string(self):
        return "unix"


class UServer(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True


class T(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp()
        cls.stub = os.path.join(cls.tmp, "stub.sock")
        cls.sock = os.path.join(cls.tmp, "hub.sock")
        cls.proc = subprocess.Popen([sys.executable, os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py"),
                                     "--socket", cls.stub, "--test-mode"])
        for _ in range(100):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(cls.stub)
                s.close()
                break
            except OSError:
                threading.Event().wait(0.1)
        Proxy.stub = cls.stub
        cls.srv = UServer(cls.sock, Proxy)
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()
        cls.proc.kill()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def setUp(self):
        hubclient.call(self.stub, "POST", "/_test/reset", {})
        Proxy.seen.clear()

    def test_import_cards_with_account_token(self):
        import_board.import_cards(self.sock, CARDS)
        self.assertTrue(Proxy.seen and set(Proxy.seen) == {ACCT}, Proxy.seen)
        self.assertEqual(len(hubclient.call(self.stub, "GET", "/tasks")[1]["tasks"]), 1)

    def test_follow_apply_with_account_token(self):
        cards = [dict(CARDS[0], updated_at=1, column="Queued", labels=[], pr=None)]
        self.assertEqual(follow.apply(self.sock, cards), [7])
        self.assertEqual(set(Proxy.seen), {ACCT})

    def test_hub_client_with_account_token(self):
        out = ingest.Hub(self.sock).call("GET", "/tasks")
        self.assertIn("tasks", out)
        self.assertEqual(set(Proxy.seen), {ACCT})

    def test_token_is_read_per_call(self):
        os.environ["HUB_AGENT_TOKEN"] = "bad"
        try:
            with self.assertRaises(import_board.HubError):
                import_board.call(self.sock, "GET", "/tasks")
        finally:
            os.environ["HUB_AGENT_TOKEN"] = ACCT
        import_board.call(self.sock, "GET", "/tasks")

    def test_explicit_token_argument_wins(self):
        with self.assertRaises(import_board.HubError):
            import_board.call(self.sock, "GET", "/tasks", token="x")
        with self.assertRaises(ingest.HubError):
            ingest.Hub(self.sock, token="x").call("GET", "/tasks")

    def test_missing_token_is_a_hub_error_not_a_crash(self):
        os.environ["HUB_AGENT_TOKEN"] = ""
        os.environ["HUB_TOKEN_FILE"] = os.path.join(self.tmp, "none")
        try:
            with self.assertRaises(import_board.HubError):
                import_board.call(self.sock, "GET", "/tasks")
        finally:
            os.environ["HUB_AGENT_TOKEN"] = ACCT
            del os.environ["HUB_TOKEN_FILE"]


if __name__ == "__main__":
    unittest.main()
