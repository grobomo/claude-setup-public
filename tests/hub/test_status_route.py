"""GET /status (#1820): counts, 24 h deadline filter, open cases, slots, read-only.

Runs against the stub and the real hub (each started on a temp socket).
Usage: python3 -I tests/hub/test_status_route.py [--target stub|hub]
"""
import os, shutil, socket, subprocess, sys, tempfile, threading, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_contract as tc  # noqa: E402  (call, route, validate)

ROOT = os.path.join(HERE, "..", "..")
DAY = 86400


def status():
    return tc.route("GET", "/status")


class Status(unittest.TestCase):
    def setUp(self):
        tc.call("POST", "/_test/reset", {})

    def test_empty(self):
        st = status()
        self.assertEqual(st["tasks_ready"] + st["tasks_claimed"] + st["tasks_done"], 0)
        self.assertEqual((st["slots_busy"], st["slots_free"]), (0, 3))
        self.assertNotIn("last_tick_at", st)
        self.assertNotIn("sync_lag", st)  # null until sync exists

    def test_counts_deadlines_cases_slots(self):
        now = tc.route("GET", "/time")["now"]
        ids = [tc.route("POST", "/tasks", body={"title": "t%d" % i})["id"] for i in range(3)]
        l1 = tc.route("POST", "/tasks/{id}/claim", "/tasks/%s/claim" % ids[0], {"ttl": 600})
        tc.route("POST", "/tasks/{id}/claim", "/tasks/%s/claim" % ids[1], {"ttl": 600})
        tc.route("POST", "/leases/{id}/complete", "/leases/%s/complete" % l1["id"], {})
        soon = tc.route("POST", "/deadlines", body={"due_at": now + 3600})
        late = tc.route("POST", "/deadlines", body={"due_at": now + 2 * DAY})
        fired = tc.route("POST", "/deadlines", body={"due_at": now + 60})
        tc.route("POST", "/deadlines/{id}/fire", "/deadlines/%s/fire" % fired["id"], {})
        c1 = tc.route("POST", "/pain", body={"kind": "k", "text": "a", "fingerprint": "f1"})
        tc.route("POST", "/cases/{id}/state", "/cases/%s/state" % c1["id"],
                 {"expect": "open", "state": "runbook", "owner": "fixer"})
        c2 = tc.route("POST", "/pain", body={"kind": "k", "text": "b", "fingerprint": "f2"})
        tc.route("POST", "/cases/{id}/close", "/cases/%s/close" % c2["id"], {})
        st = status()
        self.assertEqual((st["tasks_ready"], st["tasks_claimed"], st["tasks_done"]), (1, 1, 1))
        self.assertEqual([d["id"] for d in st["deadlines_due"]], [soon["id"]])  # not late, not fired
        self.assertNotIn(late["id"], [d["id"] for d in st["deadlines_due"]])
        self.assertEqual([(c["id"], c.get("owner")) for c in st["cases_open"]], [(c1["id"], "fixer")])
        self.assertEqual((st["slots_busy"], st["slots_free"]), (1, 2))
        self.assertEqual(st["now"], now)
        self.assertEqual(st["last_tick_at"], tc.events()[-1]["at"])

    def test_writes_nothing(self):
        t = tc.route("POST", "/tasks", body={"title": "t"})
        tc.route("POST", "/journal", body={"task": t["id"], "type": "note"})
        ev0 = len(tc.events())
        j0 = tc.route("GET", "/journal", "/journal?task=" + t["id"])["entries"]
        for _ in range(3):
            status()
        self.assertEqual(len(tc.events()), ev0)
        self.assertEqual(tc.route("GET", "/journal", "/journal?task=" + t["id"])["entries"], j0)

    def test_needs_token(self):
        self.assertEqual(tc.call("GET", "/status", token=None)[0], 401)


def start(target, tmp):
    sock = os.path.join(tmp, "hub.sock")
    cmd = {"stub": ["stub/hub-stub.py"], "hub": ["hub.py", "--db", os.path.join(tmp, "hub.db")]}[target]
    env = {k: v for k, v in os.environ.items() if k != "HUB_CLOCK_FILE"}
    proc = subprocess.Popen([sys.executable, os.path.join(ROOT, "modules", "hub", cmd[0])] + cmd[1:]
                            + ["--socket", sock, "--test-mode"], env=env)
    for _ in range(100):
        try:
            s = socket.socket(socket.AF_UNIX)
            s.connect(sock)
            s.close()
            break
        except OSError:
            threading.Event().wait(0.1)
    return sock, proc


def main():
    argv = sys.argv[1:]
    targets = ["stub", "hub"]
    if "--target" in argv:
        targets = [argv[argv.index("--target") + 1]]
    ok = True
    for target in targets:
        tmp = tempfile.mkdtemp()
        tc.SOCK, proc = start(target, tmp)
        try:
            print("target:", target)
            suite = unittest.defaultTestLoader.loadTestsFromTestCase(Status)
            ok = unittest.TextTestRunner(verbosity=1).run(suite).wasSuccessful() and ok
        finally:
            proc.kill()
            shutil.rmtree(tmp, ignore_errors=True)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
