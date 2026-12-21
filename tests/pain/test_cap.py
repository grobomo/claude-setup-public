#!/usr/bin/env python3
"""Pain diagnosis and the 3-a-day cap on the hub stub (#1789, E3).
usage: python3 -I tests/pain/test_cap.py
Fake time: the stub's /_test/advance. Fake claude and say: small scripts/lists.
"""
import json, os, shutil, socket, subprocess, sys, tempfile, threading, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
STUB = os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py")
PAIN = os.path.join(ROOT, "modules", "pain")
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
sys.path.insert(0, PAIN)
import hubclient, diagnose, notify_gate  # noqa: E402

CAT = json.load(open(os.path.join(PAIN, "catalog.json")))
DAY = 86400


class Cap(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.sock = os.path.join(self.tmp, "hub.sock")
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
        self.said = []
        self.n = 0

    def tearDown(self):
        self.stub.kill()
        self.stub.wait()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def call(self, method, path, body=None):
        return hubclient.call(self.sock, method, path, body, token="pain.responder")

    def advance(self, s):
        self.call("POST", "/_test/advance", {"seconds": s})

    def notify(self, label=None):
        self.n += 1
        return notify_gate.notify(self.call, label or "c-%d" % self.n, "case %d" % self.n, self.said.append, "UTC")

    def midnight(self):  # move the fake clock to just after the next UTC midnight
        now = self.call("GET", "/time")[1]["now"]
        self.advance(DAY - now % DAY + 60)

    def test_three_sent_rest_held_digest_first_next_day_never_a_4th(self):
        self.midnight()
        got = [self.notify() for _ in range(5)]
        self.assertEqual(got, ["sent"] * 3 + ["held"] * 2)
        self.assertEqual(len(self.said), 3)
        self.midnight()
        self.assertEqual(self.notify(), "sent")
        self.assertIn("Held pain alerts", self.said[3])
        self.assertIn("c-4, c-5", self.said[3])  # oldest first, digest before the new case
        self.assertEqual(self.said[4], "case 6")
        self.assertEqual(self.notify(), "sent")  # digest, c-6, c-7 = 3
        self.assertEqual(self.notify(), "held")  # never a 4th
        self.assertEqual(len(self.said), 6)
        self.midnight()
        self.notify()  # digest lists only the new held case, not the old ones again
        self.assertEqual(self.said[6].count("c-"), 1)
        self.assertIn("c-8", self.said[6])

    def test_count_survives_a_restart(self):
        self.midnight()
        [self.notify() for _ in range(2)]
        code = ("import sys,json;sys.path.insert(0,%r);sys.path.insert(0,%r);import hubclient,notify_gate as g;"
                "c=lambda m,p,b=None:hubclient.call(%r,m,p,b,token='pain.responder');"
                "print(g.notify(c,'c-x','t',lambda t:None,'UTC'),g.notify(c,'c-y','t',lambda t:None,'UTC'))"
                % (os.path.join(ROOT, "tests", "harness"), PAIN, self.sock))
        out = subprocess.run([sys.executable, "-I", "-c", code], capture_output=True, text=True).stdout.split()
        self.assertEqual(out, ["sent", "held"])  # a fresh process still sees the 2 earlier sends

    def test_time_zone_decides_the_day(self):
        self.midnight()  # just after UTC midnight
        z = "Pacific/Kiritimati"  # UTC+14: its midnight is 10:00 UTC
        now = self.call("GET", "/time")[1]["now"]
        a, b = notify_gate.day_start(now, "UTC"), notify_gate.day_start(now, z)
        self.assertEqual(now - a, 60)
        self.assertNotEqual(a, b)

    def nextfp(self):
        self.n += 1
        return self.n

    def case(self):
        st, c = self.call("POST", "/pain", {"kind": "state_mismatch", "text": "x", "source": "sync.check",
                                            "subject": "card 1", "fingerprint": "fp-%d" % self.nextfp()})
        for s, e in (("runbook", "open"), ("verifying", "runbook"), ("diagnosing", "verifying")):
            st, c = self.call("POST", "/cases/%s/state" % c["id"], {"state": s, "expect": e, "owner": "sync"})
        return c

    def fake(self, body):
        p = os.path.join(self.tmp, "claude")
        with open(p, "w") as f:
            f.write("#!/bin/sh\n" + body + "\n")
        os.chmod(p, 0o755)
        return [p]

    def test_diagnosis_stops_at_30_min_on_the_fake_clock(self):
        c = self.case()
        done = {}

        def go():
            done["r"] = diagnose.run_claude(self.call, c, self.fake("sleep 600"), poll=0.05)
        t = threading.Thread(target=go)
        t.start()
        t.join(1)
        self.assertTrue(t.is_alive())  # fake clock has not moved: still running
        self.advance(diagnose.LIMIT_S - 60)
        t.join(1)
        self.assertTrue(t.is_alive())  # 29:00
        self.advance(120)
        t.join(10)
        self.assertEqual(done.get("r"), "timeout")

    def test_no_fix_escalates_once_and_a_cleared_sensor_closes(self):
        sd = os.path.join(self.tmp, "sensors")
        os.mkdir(sd)
        cat = {"kinds": {"state_mismatch": {"sensor": "chk"}}}
        c = self.case()
        r = diagnose.process(self.call, c, cat, sd, self.fake("cat >/dev/null"), self.said.append, "UTC", 0.05)
        self.assertEqual(r, "escalated-sent")  # no sensor script: not cleared
        self.assertEqual(len(self.said), 1)
        self.assertEqual([x["state"] for x in self.call("GET", "/cases")[1]["cases"]], ["escalated"])
        for name, code in (("chk", 0),):
            with open(os.path.join(sd, name), "w") as f:
                f.write("#!/bin/sh\nexit %d\n" % code)
            os.chmod(os.path.join(sd, name), 0o755)
        c2 = dict(self.case())
        self.assertEqual(diagnose.process(self.call, c2, cat, sd, self.fake("exit 1"), self.said.append, "UTC", 0.05),
                         "closed")
        self.assertEqual(len(self.said), 1)


if __name__ == "__main__":
    unittest.main()
