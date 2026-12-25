#!/usr/bin/env python3
"""Pain responder core on the hub stub (#1779).
usage: python3 -I tests/pain/test_responder.py

Each test starts modules/hub/stub/hub-stub.py on a temp socket (--test-mode,
so /_test/advance moves the hub clock) and a fake runbook dir whose script
logs "start CASE" and "end CASE" to a file.
"""
import json, os, shutil, signal, socket, subprocess, sys, tempfile, threading, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
STUB = os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py")
RESP = os.path.join(ROOT, "modules", "pain", "responder.py")
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import hubclient, responder  # noqa: E402
os.environ["HUB_AGENT_TOKEN"] = "pain.responder"  # in-process calls; subprocesses inherit it (#1992)
# #3091: a sensor close writes a master-log line; keep it out of the real log
os.environ["MASTER_LOG_DIR"] = tempfile.mkdtemp(prefix="pain-ml-")
import atexit  # noqa: E402
atexit.register(shutil.rmtree, os.environ["MASTER_LOG_DIR"], True)
os.environ["MASTER_LOG_JOURNAL"] = "0"

CAT = json.load(open(os.path.join(ROOT, "modules", "pain", "catalog.json")))
# state_mismatch has a sensor (#2292); with no live input it is not
# cleared, so verify moves the case on to diagnosing.
# spelled out, not read back from the catalog: a catalog edit shows as a red test
SIG = {"kind": "state_mismatch", "text": "x", "source": "sync.check", "subject": "card 12", "fingerprint": "fp1"}
WANT_OWNER, WANT_RUNBOOK = "sync", "resync-from-hub"
# first run sleeps when SLOW exists (the kill -9 test), so the kill lands mid-runbook
FAKE = """#!/bin/sh
echo "start $1" >> "%(log)s"
if [ -e "%(slow)s" ]; then rm -f "%(slow)s"; sleep 30; fi
echo "end $1" >> "%(log)s"
"""


class Responder(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.sock = os.path.join(self.tmp, "hub.sock")
        self.log = os.path.join(self.tmp, "runs.log")
        self.slow = os.path.join(self.tmp, "slow")
        self.rb = os.path.join(self.tmp, "runbooks")
        os.mkdir(self.rb)
        for name in CAT["runbooks"]:
            p = os.path.join(self.rb, name)
            with open(p, "w") as f:
                f.write(FAKE % {"log": self.log, "slow": self.slow})
            os.chmod(p, 0o755)
        env = {k: v for k, v in os.environ.items() if k != "HUB_CLOCK_FILE"}
        self.stub = subprocess.Popen([sys.executable, "-I", STUB, "--socket", self.sock, "--test-mode"], env=env)
        for _ in range(100):
            s = socket.socket(socket.AF_UNIX)
            try:
                s.connect(self.sock)
                break
            except OSError:
                threading.Event().wait(0.1)
            finally:
                s.close()
        self.procs = []

    def tearDown(self):
        for p in self.procs + [self.stub]:
            if p.poll() is None:
                p.kill()
            p.wait()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def raise_(self, **kw):
        st, c = hubclient.call(self.sock, "POST", "/pain", dict(SIG, **kw), token="sync.check")
        self.assertEqual(st, 201)
        return c

    def cases(self):
        return hubclient.call(self.sock, "GET", "/cases")[1]["cases"]

    def runs(self):
        if not os.path.exists(self.log):
            return []
        with open(self.log) as f:
            return f.read().split()[0::2]

    def spawn(self, name, once=True):
        env = dict(os.environ, PAIN_RUNBOOK_DIR=self.rb, HUB_AGENT_TOKEN="pain.responder")
        p = subprocess.Popen([sys.executable, "-I", RESP, "--socket", self.sock, "--name", name]
                             + (["--once"] if once else []), env=env, stderr=subprocess.DEVNULL, start_new_session=True)
        self.procs.append(p)
        return p

    def advance(self, s):
        hubclient.call(self.sock, "POST", "/_test/advance", {"seconds": s})

    def test_signal_opens_one_case_with_owner_and_deadline(self):
        c = self.raise_()
        self.assertEqual(responder.Responder(self.sock, runbook_dir=self.rb).scan(), {c["id"]: "done"})
        [got] = self.cases()
        self.assertEqual((got["owner"], got["runbook"], got["state"], got["attempts"]),
                         (WANT_OWNER, WANT_RUNBOOK, "diagnosing", 1))
        self.assertEqual(got["deadline"], got["opened_at"] + 60 * CAT["kinds"]["state_mismatch"]["deadline_min"])
        self.assertEqual(self.runs(), ["start", "end"])

    def test_repeat_merges(self):
        r = responder.Responder(self.sock, runbook_dir=self.rb)
        self.raise_()
        r.scan()
        self.raise_(subject="card 13")
        self.assertEqual(list(r.scan().values()), ["skip"])
        [c] = self.cases()
        self.assertEqual((c["signal_count"], c["subjects"]), (2, ["card 12", "card 13"]))
        self.assertEqual(self.runs(), ["start", "end"])  # the runbook ran once

    def test_two_responders_open_one_case(self):
        for _ in range(5):
            self.raise_()
        ps = [self.spawn("r1"), self.spawn("r2")]
        [p.wait(30) for p in ps]
        [c] = self.cases()
        self.assertEqual((c["signal_count"], c["state"], c["attempts"]), (5, "diagnosing", 1))
        self.assertEqual(self.runs(), ["start", "end"])

    def test_unknown_kind_goes_to_manager(self):
        self.raise_(kind="no_such_kind", fingerprint="fp9")
        responder.Responder(self.sock, runbook_dir=self.rb).scan()
        [c] = self.cases()
        self.assertEqual((c["owner"], c["runbook"]), ("manager", "diagnose-only"))

    def test_tool_failure_repeat_goes_to_runner(self):  # #3025
        self.raise_(kind="tool_failure_repeat", fingerprint="fp3025")
        responder.Responder(self.sock, runbook_dir=self.rb).scan()
        [c] = self.cases()
        self.assertEqual((c["owner"], c["runbook"]), ("runner", "retry-task"))

    def test_self_pain_opens_no_work(self):
        self.raise_(source="pain.responder", fingerprint="fp8")
        self.assertEqual(list(responder.Responder(self.sock, runbook_dir=self.rb).scan().values()), ["self"])
        self.assertEqual(self.cases()[0]["state"], "open")

    def test_kill_9_mid_runbook_resumes_without_a_second_case(self):
        open(self.slow, "w").close()
        self.raise_()
        p = self.spawn("r1", once=False)
        for _ in range(100):
            if self.runs():
                break
            time.sleep(0.1)
        os.killpg(p.pid, signal.SIGKILL)  # responder and its runbook child
        p.wait()
        [c] = self.cases()
        self.assertEqual(c["state"], "runbook")
        self.assertEqual(self.spawn("r1").wait(30), 0)  # lease still held: no takeover yet
        self.assertEqual(self.cases()[0]["state"], "runbook")
        self.advance(responder.CASE_TTL + 1)
        self.assertEqual(self.spawn("r1").wait(30), 0)
        [c] = self.cases()
        self.assertEqual((c["state"], c["attempts"]), ("diagnosing", 1))
        with open(self.log) as f:
            self.assertEqual(f.read().split("\n").count("end %s" % c["id"]), 1)  # finished once

    def test_stale_heartbeat_is_seen(self):
        self.assertEqual(self.spawn("r7").wait(30), 0)
        self.assertEqual(responder.stale_responders(self.sock), [])
        self.advance(responder.HB_TTL + 1)
        self.assertEqual(responder.stale_responders(self.sock), ["r7"])
        self.assertEqual(self.spawn("r7").wait(30), 0)  # it comes back: fresh again
        self.assertEqual(responder.stale_responders(self.sock), [])

    def test_loop_renews_heartbeat_only_when_due(self):
        self.spawn("r8", once=False)
        threading.Event().wait(10)
        evs = hubclient.call(self.sock, "GET", "/events?after=0")[1]["events"]
        n = len([e for e in evs if e.get("type", e.get("kind")) == "lease.heartbeat"])
        self.assertLessEqual(n, 2, "heartbeat renewed %d times in 10 s" % n)

    def test_start_at_newest_event_not_zero(self):
        """A fresh loop asks for no old events, then gets new ones (#2357)."""
        evs = [{"id": i} for i in range(1, 1001)]
        asked = []

        def fake(sock, method, path, body=None, key=None):
            asked.append(path)
            if path == "/events?limit=0":
                return 200, {"events": [], "last_id": 1000}
            after = int(path.split("after=")[1].split("&")[0])
            if after >= 1001:
                raise KeyboardInterrupt
            return 200, {"events": [e for e in evs if e["id"] > after], "last_id": evs[-1]["id"]}
        r = responder.Responder(self.sock, "r9")
        r.heartbeat = r.scan = lambda: None
        evs.append({"id": 1001})  # the one new event
        real, responder.call = responder.call, fake
        try:
            with self.assertRaises(KeyboardInterrupt):
                r.run()
        finally:
            responder.call = real
        polls = [p for p in asked if "after=" in p]
        self.assertIn("after=1000", polls[0])
        self.assertIn("after=1001", polls[1])
        self.assertNotIn("after=0", " ".join(polls))


if __name__ == "__main__":
    unittest.main(verbosity=1)
