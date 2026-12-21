#!/usr/bin/env python3
"""pain-raise and spool tests (#1775), against the hub stub.
usage: python3 -I tests/pain/test_raise.py
"""
import json, os, shutil, subprocess, sys, tempfile, time, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
STUB = os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py")
RAISE = os.path.join(ROOT, "tools", "pain-raise")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import spool  # noqa: E402


class Env(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp(prefix="pain-raise-test-")
        self.sock = os.path.join(self.d, "hub.sock")
        self.spool = os.path.join(self.d, "spool")
        self.clock = os.path.join(self.d, "clock")
        self.set_clock(1000000)
        self.proc = None

    def tearDown(self):
        self.stop()
        shutil.rmtree(self.d, ignore_errors=True)

    def set_clock(self, n):
        with open(self.clock, "w") as f:
            f.write("%d\n" % n)

    def env(self):
        e = dict(os.environ, HUB_SOCKET=self.sock, PAIN_SPOOL=self.spool, HUB_CLOCK_FILE=self.clock)
        return e

    def start(self):
        self.proc = subprocess.Popen([sys.executable, STUB, "--socket", self.sock, "--test-mode"],
                                     env=self.env(), stderr=subprocess.DEVNULL)
        for _ in range(100):
            if os.path.exists(self.sock):
                return
            time.sleep(0.05)
        self.fail("stub did not start")

    def stop(self):
        if self.proc:
            self.proc.terminate()
            self.proc.wait()
            self.proc = None
        if os.path.exists(self.sock):
            os.remove(self.sock)

    def run_raise(self, *args):
        return subprocess.run([sys.executable, RAISE, "--retry-s", "0", *args], env=self.env(),
                              capture_output=True, text=True)

    def cases(self):
        r = subprocess.run([sys.executable, "-c", (
            "import http.client,socket,json,sys\n"
            "class C(http.client.HTTPConnection):\n"
            "  def connect(s):\n    s.sock=socket.socket(socket.AF_UNIX); s.sock.connect(sys.argv[1])\n"
            "c=C('x'); c.request('GET','/cases',headers={'X-Agent-Token':'t'})\n"
            "print(c.getresponse().read().decode())\n"), self.sock], capture_output=True, text=True)
        return json.loads(r.stdout)["cases"]

    def sig(self, subject, *extra):
        return self.run_raise("--source", "sensor.merge", "--kind", "past_due", "--subject", subject, *extra)


class Raise(Env):
    def test_digits_and_hashes_merge_into_one_case(self):
        self.start()
        for s in ("PR 1057 head a1b2c3d4e5f6", "PR 1058 head 9f8e7d6c5b4a", "PR 7 head 0123456789ab"):
            r = self.sig(s)
            self.assertEqual((r.returncode, r.stdout.strip()), (0, "sent"), r.stderr)
        cs = self.cases()
        self.assertEqual(len(cs), 1)
        self.assertEqual(cs[0]["signal_count"], 3)

    def test_different_subject_is_a_new_case(self):
        self.start()
        self.sig("unit foo")
        self.sig("unit bar")
        self.assertEqual(len(self.cases()), 2)

    def test_same_key_stores_once(self):
        self.start()
        for _ in range(3):
            self.assertEqual(self.sig("PR 1", "--key", "k1").returncode, 0)
        cs = self.cases()
        self.assertEqual((len(cs), cs[0]["signal_count"]), (1, 1))

    def test_bad_input_refused(self):
        self.start()
        self.assertEqual(self.run_raise("--kind", "x").returncode, 1)
        self.assertEqual(self.sig("x", "--key", "../evil").returncode, 1)
        self.assertEqual(self.sig("x", "--severity", "9").returncode, 2)  # argparse choices

    def test_evidence_truncated(self):
        self.start()
        self.assertEqual(self.sig("x", "--evidence", "e" * 5000).returncode, 0)  # hub would not 400

    def test_hub_down_spools_then_drain_sends_once(self):
        r = self.sig("PR 5", "--key", "k-down")
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "spooled"))
        self.assertEqual(len(spool.pending(self.spool)), 1)
        self.sig("PR 5", "--key", "k-down")  # same key again: still one file
        self.assertEqual(len(spool.pending(self.spool)), 1)
        self.start()
        r = self.run_raise("--drain")
        self.assertIn("sent 1", r.stdout)
        self.assertEqual(spool.pending(self.spool), [])
        cs = self.cases()
        self.assertEqual((len(cs), cs[0]["signal_count"]), (1, 1))
        # a replay of the same key (spool copied back) must not open a second case
        spool.add(self.spool, "k-down", {"kind": "past_due", "text": "t", "fingerprint": "zz"}, 1000000)
        self.run_raise("--drain")
        self.assertEqual(len(self.cases()), 1)

    def test_drain_keeps_spool_while_hub_down(self):
        self.sig("PR 5", "--key", "k1")
        r = self.run_raise("--drain")
        self.assertIn("left 1", r.stdout)
        self.assertEqual(len(spool.pending(self.spool)), 1)

    def test_old_entry_dropped_with_log(self):
        self.sig("PR 5", "--key", "old")
        self.set_clock(1000000 + 24 * 3600 + 1)
        self.start()
        r = self.run_raise("--drain")
        self.assertIn("older than 24 h", r.stderr)
        self.assertEqual((spool.pending(self.spool), self.cases()), ([], []))

    def test_rejected_entry_does_not_block_the_rest(self):
        spool.add(self.spool, "a-bad", {"kind": "x", "text": "t", "bogus": 1}, 1000000)
        spool.add(self.spool, "b-good", {"kind": "x", "text": "t"}, 1000001)
        self.start()
        r = self.run_raise("--drain")
        self.assertIn("sent 1", r.stdout)
        self.assertTrue(os.path.exists(os.path.join(self.spool, "a-bad.json.rejected")))


if __name__ == "__main__":
    unittest.main()
