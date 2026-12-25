"""tools/shadow-report reads the hub when no --journal and stdin is a tty (#2555)."""
import json, os, shutil, pty, socket, subprocess, sys, tempfile, threading, unittest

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


class Restart(unittest.TestCase):
    """--restart PR --why TEXT (#3033): fake gh on PATH, fake hub socket."""
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        sys.path.insert(0, os.path.join(ROOT, "modules", "phase5"))
        import ledger
        self.ledger = ledger
        bad = {"pair": "replies", "key": "bad", "class": "unsafe", "at": NOW - 50000}
        ents = [ledger.to_journal(bad)] + journal_rows(3)
        self.jf = os.path.join(self.d, "j.json")
        with open(self.jf, "w") as f:
            json.dump({"entries": ents}, f)

    def run_restart(self, state, merged_at):
        b = os.path.join(self.d, "bin")
        os.makedirs(b, exist_ok=True)
        with open(os.path.join(b, "gh"), "w") as f:
            f.write("#!/bin/sh\necho '%s'\n" % json.dumps({"state": state, "mergedAt": merged_at}))
        os.chmod(os.path.join(b, "gh"), 0o755)
        hub = FakeHub(os.path.join(self.d, "h%d.sock" % len(os.listdir(self.d))), {"id": "j1"})
        env = dict(os.environ, PATH=b + ":" + os.environ["PATH"],
                   HUB_SOCKET=hub.path, HUB_AGENT_TOKEN="abc123")
        p = subprocess.run([sys.executable, "-I", TOOL, "replies", "--journal", self.jf,
                            "--restart", "42", "--why", "fixed in PR 42", "--now", str(NOW)],
                           capture_output=True, text=True, env=env)
        hub.t.join(2)
        return p, hub

    def test_merged_after_unsafe_posts_mark(self):
        p, hub = self.run_restart("MERGED", "1970-01-23T23:00:00Z")  # 1983600 > NOW-50000
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(len(hub.seen), 1)
        self.assertTrue(hub.seen[0].startswith("POST /journal "), hub.seen)

    def test_open_pr_refused(self):
        p, hub = self.run_restart("OPEN", None)
        self.assertEqual(p.returncode, 3)
        self.assertIn("not merged", p.stderr)
        self.assertEqual(hub.seen, [])

    def test_merged_before_unsafe_refused(self):
        p, hub = self.run_restart("MERGED", "1970-01-01T00:00:10Z")
        self.assertEqual(p.returncode, 3)
        self.assertIn("merged before the newest unsafe", p.stderr)
        self.assertEqual(hub.seen, [])

    def test_report_shows_old_counts(self):
        m = self.ledger.mark_journal(self.ledger.mark("replies", NOW - 40000, 42, "fixed"))
        ents = json.load(open(self.jf))["entries"] + [m]
        p = subprocess.run([sys.executable, "-I", TOOL, "replies", "--now", str(NOW)],
                           input=json.dumps(ents), capture_output=True, text=True)
        self.assertIn("before restart (PR 42, ", p.stdout)
        self.assertIn("unsafe 1", p.stdout)
        self.assertIn("mark PR 42 at ", p.stdout)
        self.assertNotIn("unsafe;", p.stdout.splitlines()[-1] if "gate" in p.stdout else "")
        self.assertNotIn("1 unsafe", p.stdout)


if __name__ == "__main__":
    unittest.main()
