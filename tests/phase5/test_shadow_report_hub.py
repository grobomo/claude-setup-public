"""tools/shadow-report reads the hub when no --journal and stdin is a tty (#2555)."""
import json, os, pty, socket, subprocess, sys, tempfile, threading, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TOOL = os.path.join(ROOT, "tools", "shadow-report")
NOW = 2000000
MSG = "shadow-report: no journal JSON (use --journal FILE or pipe GET /journal?task=shadow-PAIR)"


def journal_rows(n):
    sys.path.insert(0, os.path.join(ROOT, "modules", "phase5"))
    import ledger
    return [ledger.to_journal({"pair": "replies", "key": "k%d" % i, "class": "match", "at": NOW - 100000 - i})
            for i in range(n)]


class FakeHub:
    def __init__(self, path, answer):
        self.path, self.answer, self.seen = path, answer, []
        self.srv = socket.socket(socket.AF_UNIX)
        self.srv.bind(path)
        self.srv.listen(1)
        self.t = threading.Thread(target=self.serve, daemon=True)
        self.t.start()

    def serve(self):
        c, _ = self.srv.accept()
        data = b""
        while b"\r\n\r\n" not in data:
            data += c.recv(4096)
        self.seen.append(data.decode())
        body = json.dumps(self.answer).encode()
        c.sendall(b"HTTP/1.0 200 OK\r\nContent-Length: %d\r\n\r\n" % len(body) + body)
        c.close()


class HubRead(unittest.TestCase):
    def run_tty(self, *args, env=None):
        m, s = pty.openpty()
        e = dict(os.environ, **(env or {}))
        p = subprocess.run([sys.executable, "-I", TOOL] + list(args), stdin=s,
                           capture_output=True, text=True, env=e)
        os.close(m); os.close(s)
        return p

    def test_empty_stdin_exit_2(self):
        p = subprocess.run([sys.executable, "-I", TOOL, "replies"], input="",
                           capture_output=True, text=True)
        self.assertEqual(p.returncode, 2)
        self.assertEqual(p.stderr.strip(), MSG)

    def test_bad_json_exit_2(self):
        p = subprocess.run([sys.executable, "-I", TOOL, "replies"], input="{nope",
                           capture_output=True, text=True)
        self.assertEqual(p.returncode, 2)
        self.assertEqual(p.stderr.strip(), MSG)

    def test_tty_reads_hub(self):
        with tempfile.TemporaryDirectory() as d:
            hub = FakeHub(os.path.join(d, "h.sock"), {"entries": journal_rows(20)})
            p = self.run_tty("replies", "--now", str(NOW),
                             env={"HUB_SOCKET": hub.path, "HUB_AGENT_TOKEN": "abc123"})
            hub.t.join(5)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("shadow replies: 20 items", p.stdout)
        self.assertEqual(len(hub.seen), 1)
        self.assertTrue(hub.seen[0].startswith("GET /journal?task=shadow-replies "), hub.seen)
        self.assertIn("X-Agent-Token: abc123", hub.seen[0])

    def test_tty_hub_down_exit_2(self):
        with tempfile.TemporaryDirectory() as d:
            p = self.run_tty("replies", env={"HUB_SOCKET": os.path.join(d, "none"),
                                             "HUB_AGENT_TOKEN": "abc123"})
        self.assertEqual(p.returncode, 2)
        self.assertIn("no journal JSON", p.stderr)
        self.assertNotIn("Traceback", p.stderr)
        self.assertNotIn("abc123", p.stderr)


if __name__ == "__main__":
    unittest.main()
