#!/usr/bin/env python3
"""receive-chain-line (#3149). usage: python3 -I tests/pain/test_receive_chain_line.py"""
import fcntl, json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain", "scorer"))
import pain_chain as C  # noqa: E402
RECV = os.path.join(ROOT, "modules", "pain", "scorer", "receive-chain-line")
VERIFY = os.path.join(ROOT, "tools", "verify-pain-chain")


def recv(p, text):
    return subprocess.run([RECV, p], input=text.encode(),
                          capture_output=True).returncode


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.src = os.path.join(td.name, "src.log")
        self.copy = os.path.join(td.name, "copy.log")
        for i in range(3):
            C.append(self.src, {"i": i})
        self.lines = open(self.src).read().splitlines()
        with open(self.copy, "w") as f:
            f.write("\n".join(self.lines[:2]) + "\n")

    def body(self):
        return open(self.copy, "rb").read()

    def refused(self, text):
        before = self.body()
        self.assertEqual(recv(self.copy, text), 1)
        self.assertEqual(self.body(), before)

    def test_good_line_appended(self):
        self.assertEqual(recv(self.copy, self.lines[2] + "\n"), 0)
        self.assertEqual(self.body().decode(), "\n".join(self.lines) + "\n")
        self.assertEqual(subprocess.run([VERIFY, self.copy]).returncode, 0)

    def heads(self):
        p = self.copy + ".heads"
        return open(p).read().splitlines() if os.path.exists(p) else []

    def test_accepted_line_adds_one_head(self):
        self.assertEqual(recv(self.copy, self.lines[2] + "\n"), 0)
        h = self.heads()
        self.assertEqual(len(h), 1)
        r = json.loads(h[0])
        self.assertEqual(sorted(r), ["hash", "received_at", "seq"])
        self.assertEqual(r["seq"], 3)
        self.assertEqual(r["hash"], C._hash(self.lines[2]))
        self.assertRegex(r["received_at"], r"^\d{4}-\d\d-\d\dT[\d:]{8}Z$")

    def test_refused_line_adds_no_head(self):
        self.refused(self.lines[0] + "\n")
        self.refused("hello\n")
        self.assertEqual(self.heads(), [])

    def test_heads_ignores_clock_in_line(self):
        recv(self.copy, self.lines[2])
        self.assertEqual(self.body().decode(), "\n".join(self.lines) + "\n")

    def test_empty_copy_takes_genesis(self):
        os.remove(self.copy)
        self.assertEqual(recv(self.copy, self.lines[0]), 0)
        self.assertEqual(subprocess.run([VERIFY, self.copy]).returncode, 0)

    def test_wrong_prev(self):
        self.refused(self.lines[0] + "\n")

    def test_repeat(self):
        self.assertEqual(recv(self.copy, self.lines[2]), 0)
        self.refused(self.lines[2] + "\n")

    def test_not_json(self):
        self.refused("hello\n")
        self.refused("[1]\n")
        self.refused("")

    def test_two_lines(self):
        self.refused(self.lines[2] + "\n" + self.lines[2] + "\n")

    def test_broken_copy(self):
        with open(self.copy, "w") as f:
            f.write("junk\n")
        self.refused(self.lines[2])

    def test_locked_copy(self):
        fd = os.open(self.copy + ".lock", os.O_RDWR | os.O_CREAT, 0o600)
        fcntl.flock(fd, fcntl.LOCK_EX)
        self.addCleanup(os.close, fd)
        before = self.body()
        r = subprocess.run([RECV, self.copy], input=self.lines[2].encode(),
                           capture_output=True,
                           env=dict(os.environ, RECEIVE_LOCK_WAIT="1"))
        self.assertEqual(r.returncode, 1)
        self.assertIn(b"receive-chain-line: copy is locked", r.stderr)
        self.assertEqual(self.body(), before)

    def test_symlinked_lock(self):
        os.symlink(self.src, self.copy + ".lock")
        before = self.body()
        self.assertEqual(recv(self.copy, self.lines[2]), 2)
        self.assertEqual(self.body(), before)

    def test_bad_wait_value_uses_default(self):
        r = subprocess.run([RECV, self.copy], input=self.lines[2].encode(),
                           env=dict(os.environ, RECEIVE_LOCK_WAIT="x"))
        self.assertEqual(r.returncode, 0)

    def test_concurrent_same_line(self):
        for n in range(50):
            c = self.copy + str(n)
            with open(c, "w") as f:
                f.write("\n".join(self.lines[:2]) + "\n")
            ps = [subprocess.Popen([RECV, c], stdin=subprocess.PIPE,
                                   stderr=subprocess.DEVNULL)
                  for _ in range(2)]
            for p in ps:
                p.stdin.write(self.lines[2].encode())
                p.stdin.close()
            codes = sorted(p.wait() for p in ps)
            self.assertEqual(codes, [0, 1], n)
            self.assertTrue(C.verify(c)[0], n)
            self.assertEqual(len(open(c).read().splitlines()), 3, n)

    def test_usage(self):
        self.assertEqual(subprocess.run([RECV]).returncode, 2)


if __name__ == "__main__":
    unittest.main()
