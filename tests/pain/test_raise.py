#!/usr/bin/env python3
"""tools/pain-raise and the spool on the hub stub (#1775).
usage: python3 -I tests/pain/test_raise.py

Starts modules/hub/stub/hub-stub.py on a temp socket per test. "Hub down" is
the stub killed (or not started); "hub back" is a new stub on the same socket.
"""
import json, os, shutil, socket, subprocess, sys, tempfile, threading, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
TOOL = os.path.join(ROOT, "tools", "pain-raise")
STUB = os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py")
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import hubclient, spool  # noqa: E402


class Raise(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.sock = os.path.join(self.tmp, "hub.sock")
        self.spool = os.path.join(self.tmp, "spool")
        self.proc = None

    def tearDown(self):
        self.stop()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def start(self):
        if os.path.exists(self.sock):
            os.unlink(self.sock)
        env = {k: v for k, v in os.environ.items() if k != "HUB_CLOCK_FILE"}
        self.proc = subprocess.Popen([sys.executable, "-I", STUB, "--socket", self.sock, "--test-mode"], env=env)
        for _ in range(100):
            s = socket.socket(socket.AF_UNIX)
            try:
                s.connect(self.sock)
                return
            except OSError:
                threading.Event().wait(0.1)
            finally:
                s.close()
        self.fail("stub did not start")

    def stop(self):
        if self.proc:
            self.proc.kill()
            self.proc.wait()
            self.proc = None

    def run_tool(self, *args):
        env = dict(os.environ, PAIN_SPOOL_DIR=self.spool, HUB_SOCKET=self.sock, HUB_AGENT_TOKEN="pain-raise")
        return subprocess.run([sys.executable, "-I", TOOL, "--retry-s", "0"] + list(args),
                              env=env, capture_output=True, text=True, timeout=60)

    def cases(self):
        st, out = hubclient.call(self.sock, "GET", "/cases")
        self.assertEqual(st, 200)
        return out["cases"]

    def test_repeat_with_key_stores_once(self):
        self.start()
        for _ in range(2):
            r = self.run_tool("--kind", "stuck_pr", "--source", "merger", "--subject", "PR 7", "--key", "k1")
            self.assertEqual(r.returncode, 0, r.stderr)
        cs = self.cases()
        self.assertEqual(len(cs), 1)
        self.assertEqual(cs[0]["signal_count"], 1)  # the key, not the fingerprint merge, kept it at 1

    def test_digits_and_hashes_merge_on_hub(self):
        self.start()
        self.run_tool("--kind", "verdict_stale", "--source", "merger", "--subject", "PR 7 head 3f2a9c1")
        self.run_tool("--kind", "verdict_stale", "--source", "merger", "--subject", "PR 8 head be04dfa")
        cs = self.cases()
        self.assertEqual(len(cs), 1)
        self.assertEqual(cs[0]["signal_count"], 2)
        self.assertEqual(len(cs[0]["subjects"]), 2)

    def test_spool_drains_when_stub_returns(self):
        r = self.run_tool("--kind", "tool_crash", "--source", "dispatcher", "--subject", "x", "--key", "s1")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("spooled", r.stdout)
        self.assertEqual(len(spool._read(os.path.join(self.spool, "spool.jsonl"))), 1)
        self.start()
        r = self.run_tool("--drain")
        self.assertIn("sent 1", r.stdout)
        self.run_tool("--drain")  # nothing left; a second drain stores nothing more
        cs = self.cases()
        self.assertEqual(len(cs), 1)
        self.assertEqual(cs[0]["kind"], "tool_crash")
        self.assertEqual(spool._read(os.path.join(self.spool, "spool.jsonl")), [])

    def test_raise_drains_spool_and_replay_stores_once(self):
        self.run_tool("--kind", "tool_crash", "--source", "dispatcher", "--key", "s2")
        self.start()
        # the same signal raised again by hand with the same key, then the spool replays it: one store
        self.run_tool("--kind", "tool_crash", "--source", "dispatcher", "--key", "s2")
        cs = self.cases()
        self.assertEqual(len(cs), 1)
        self.assertEqual(cs[0]["signal_count"], 1)

    def test_drain_while_down_keeps_all(self):
        self.run_tool("--kind", "a", "--source", "s", "--key", "d1")
        self.run_tool("--kind", "b", "--source", "s", "--key", "d2")
        r = self.run_tool("--drain")
        self.assertIn("kept 2", r.stdout)
        self.assertEqual([e["key"] for e in spool._read(os.path.join(self.spool, "spool.jsonl"))], ["d1", "d2"])

    def test_old_entries_dropped(self):
        spool.append("old", {"kind": "k", "text": "t"}, d=self.spool, now=time.time() - 25 * 3600)
        self.start()
        r = self.run_tool("--drain")
        self.assertIn("dropped 1", r.stdout)
        self.assertEqual(self.cases(), [])

    def test_self_pain_goes_to_own_file(self):
        self.run_tool("--kind", "tool_crash", "--source", "pain.responder")
        self.assertTrue(os.path.exists(os.path.join(self.spool, "self-pain.jsonl")))
        self.assertFalse(os.path.exists(os.path.join(self.spool, "spool.jsonl")))

    def test_default_text_and_bad_args(self):
        self.start()
        r = self.run_tool("--kind", "k", "--source", "s", "--severity", "2", "--text", "")
        self.assertEqual(r.returncode, 0, r.stderr)  # empty text falls back to the default
        env = dict(os.environ, PAIN_SPOOL_DIR=self.spool, HUB_SOCKET=self.sock, HUB_AGENT_TOKEN="pain-raise")
        r = subprocess.run([sys.executable, "-I", TOOL, "--kind", "k"], env=env, capture_output=True, text=True)
        self.assertEqual(r.returncode, 2)

    def test_evidence_capped(self):
        self.start()
        self.run_tool("--kind", "k", "--source", "s", "--evidence", "x" * 5000)
        st, out = hubclient.call(self.sock, "GET", "/events?after=0")
        ev = [e for e in out["events"] if e["type"] == "case.opened"][0]
        self.assertEqual(len(json.dumps(ev)) < 3000, True)


if __name__ == "__main__":
    unittest.main(verbosity=1)
