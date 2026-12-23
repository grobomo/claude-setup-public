#!/usr/bin/env python3
"""Hub-only tests (#1766): what the shared contract test cannot see.

Token file auth (token -> agent, unknown token 401), no test routes outside
--test-mode, data survives a restart (SQLite, not memory), and the hub refuses to
start without --tokens outside test mode. The contract itself: test_contract.py --target hub.
"""
import http.client, json, os, shutil, socket, subprocess, sys, tempfile, threading, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
HUB = os.path.join(HERE, "..", "..", "modules", "hub", "hub.py")


class Conn(http.client.HTTPConnection):
    def __init__(self, sock):
        super().__init__("localhost")
        self.path_ = sock

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(10)
        self.sock.connect(self.path_)


class T(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="hub-test-")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.sock = os.path.join(self.dir, "hub.sock")
        self.tokens = os.path.join(self.dir, "tokens.json")
        with open(self.tokens, "w") as f:
            json.dump({"tok-w1": {"agent": "worker-1", "role": "worker"}}, f)
        self.proc = None

    def start(self, *extra):
        self.stop()
        self.proc = subprocess.Popen([sys.executable, HUB, "--socket", self.sock,
                                      "--db", os.path.join(self.dir, "hub.db")] + list(extra))
        for _ in range(100):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(self.sock)
                s.close()
                return
            except OSError:
                threading.Event().wait(0.05)
        self.fail("hub did not start")

    def stop(self):
        if self.proc:
            self.proc.kill()
            self.proc.wait()
            self.proc = None

    def tearDown(self):
        self.stop()

    def call(self, method, path, body=None, token="tok-w1"):
        c = Conn(self.sock)
        c.request(method, path, body=None if body is None else json.dumps(body),
                  headers={"X-Agent-Token": token} if token else {})
        r = c.getresponse()
        out = json.loads(r.read() or b"null")
        c.close()
        return r.status, out

    def test_token_file_maps_token_to_agent(self):
        self.start("--tokens", self.tokens)
        st, m = self.call("POST", "/messages", {"to": "x", "type": "note", "body": "hi"})
        self.assertEqual((st, m["from"]), (201, "worker-1"))
        self.assertEqual(self.call("GET", "/tasks", token="worker-1"), (401, {"error": "unauthorized"}))
        self.assertEqual(self.call("GET", "/tasks", token=None)[0], 401)

    def test_no_test_routes_outside_test_mode(self):
        self.start("--tokens", self.tokens)
        self.assertEqual(self.call("POST", "/_test/reset", {})[0], 404)
        self.assertEqual(self.call("POST", "/_test/advance", {"seconds": 5})[0], 404)

    def test_socket_is_owner_only(self):
        self.start("--tokens", self.tokens)
        self.assertEqual(os.stat(self.sock).st_mode & 0o077, 0)

    def test_data_survives_restart(self):
        self.start("--tokens", self.tokens)
        t = self.call("POST", "/tasks", {"title": "keep"})[1]
        ls = self.call("POST", "/tasks/%s/claim" % t["id"], {"ttl": 600})[1]
        self.start("--tokens", self.tokens)
        self.assertEqual(self.call("GET", "/tasks/" + t["id"])[1]["lease_id"], ls["id"])
        self.assertEqual(self.call("POST", "/tasks/%s/claim" % t["id"], {"ttl": 600})[0], 409)
        self.assertEqual(len(self.call("GET", "/events?after=0")[1]["events"]), 2)

    def test_events_limit_on_10000_events(self):
        """#2352: one answer holds at most the limit; limit=0 gives only the newest id."""
        import sqlite3
        self.start("--tokens", self.tokens)
        self.stop()
        db = sqlite3.connect(os.path.join(self.dir, "hub.db"))
        db.executemany("INSERT INTO event(type, at, agent, data, epoch) VALUES ('x.y', 1, 'a', '{}', 1)",
                       [()] * 10000)
        db.commit()
        db.close()
        self.start("--tokens", self.tokens)
        doc = self.call("GET", "/events?after=0")[1]
        self.assertEqual((len(doc["events"]), doc["last_id"]), (100, 10000))
        self.assertEqual(len(self.call("GET", "/events?after=0&limit=99999")[1]["events"]), 1000)
        self.assertEqual(self.call("GET", "/events?after=0&limit=0&wait=30")[1], {"events": [], "last_id": 10000})
        tail = self.call("GET", "/events?after=9990")[1]["events"]
        self.assertEqual([e["id"] for e in tail], list(range(9991, 10001)))

    def test_refuses_to_start_without_tokens(self):
        r = subprocess.run([sys.executable, HUB, "--socket", self.sock, "--db", os.path.join(self.dir, "x.db")],
                           capture_output=True, text=True, timeout=20)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("--tokens", r.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=1)
