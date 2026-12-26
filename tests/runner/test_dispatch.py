"""Tests for modules/runner/dispatch.py and pain-standin (#1780).
Run: python3 -I tests/runner/test_dispatch.py
Real hub stub on a temp socket; run-task is replaced by a tiny script that
only records its start, so nothing needs claude."""
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest
os.environ["HUB_AGENT_TOKEN"] = "runner"  # test-mode hub: the token names the agent (#2649)

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
RUNNER = os.path.join(REPO, "modules", "runner")
STUB = os.path.join(REPO, "modules", "hub", "stub", "hub-stub.py")
sys.path.insert(0, RUNNER)
import dispatch  # noqa: E402
import heartbeat  # noqa: E402

FAKE_RUN_TASK = "import os\nopen(os.environ['RT_LOG'], 'a').write('started\\n')\n"


def E(typ, body=None):
    return {"type": typ, "body": body or {}}


class Attempts(unittest.TestCase):
    def test_table(self):
        d, h = E("dispatch"), E("handoff")
        rows = [
            ([], 0, 0),
            ([d], 1, 1),                    # started, no handoff: failed
            ([d, h], 0, 1),                 # ended with a handoff: fine
            ([d, h, d, h, d, h], 0, 3),     # three runs of one task: attempt stays 1
            ([d, d], 2, 2),                 # killed, retried, killed again
            ([d, d, d], 3, 3),              # the limit
            ([d, d, h, d], 2, 3),           # a handoff does not erase earlier failures
        ]
        for entries, failed, runs in rows:
            f, _, _, n = dispatch.attempts(entries)
            self.assertEqual((f, n), (failed, runs), entries)

    def test_reason_and_gave_up(self):
        f, why, gave, _ = dispatch.attempts([E("dispatch"), E("run_event", {"outcome": "failed", "reason": "exit 143"}), E("dispatch")])
        self.assertEqual((f, why), (2, "exit 143"))
        self.assertFalse(gave)
        self.assertTrue(dispatch.attempts([E("run_event", {"outcome": "gave_up"})])[2])

    def test_limit_is_three(self):
        self.assertEqual(dispatch.MAX_ATTEMPTS, 3)

    def test_order_priority_then_age(self):
        ts = [{"id": "a", "created_at": 1}, {"id": "b", "created_at": 2, "payload": {"priority": 5}},
              {"id": "c", "created_at": 0}]
        self.assertEqual([t["id"] for t in dispatch.order(ts)], ["b", "c", "a"])

    def test_dispatch_uses_the_limiter(self):  # the admit-all stub is gone (#1786)
        self.assertFalse(hasattr(dispatch, "admit"))
        self.assertIs(dispatch.order, dispatch.limiter.order)


class WithHub(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.tmp.name
        self.sock = os.path.join(t, "hub.sock")
        self.clock = os.path.join(t, "clock")
        with open(self.clock, "w") as f:
            f.write("1700000000\n")
        self.stub = subprocess.Popen([sys.executable, STUB, "--socket", self.sock],
                                     env=dict(os.environ, HUB_CLOCK_FILE=self.clock),
                                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        ev = threading.Event()
        for _ in range(100):
            if os.path.exists(self.sock):
                break
            ev.wait(0.1)
        self.rt = os.path.join(t, "run-task")
        with open(self.rt, "w") as f:
            f.write(FAKE_RUN_TASK)
        os.chmod(self.rt, 0o755)
        self.log = os.path.join(t, "rt.log")
        os.environ["RT_LOG"] = self.log
        self.cut = os.path.join(t, "cut")  # LY (#3278): every pair new unless a test says else
        os.environ["CUTOVER_STATE"] = self.cut
        self.set_pairs(replies="new", review="new", builds="new", board="new")

    def set_pairs(self, **words):
        os.makedirs(os.path.join(self.cut, "cutover"), exist_ok=True)
        for k, v in words.items():
            with open(os.path.join(self.cut, "cutover", k), "w") as f:
                f.write(v + "\n")

    def tearDown(self):
        self.stub.kill()
        self.stub.wait()
        self.tmp.cleanup()

    def hub(self, m, p, b=None):
        return heartbeat.call(self.sock, m, p, b, "test")

    def args(self, state):
        return ["--sock", self.sock, "--state-dir", os.path.join(self.tmp.name, state),
                "--run-task", self.rt, "--roles-dir", self.tmp.name]

    def run_dispatch(self, state):
        return subprocess.Popen([sys.executable, "-I", os.path.join(RUNNER, "dispatch.py")] + self.args(state),
                                stdout=subprocess.PIPE, text=True)

    def started(self):
        time.sleep(0.5)  # the fake run-task is detached; give it a moment
        if not os.path.exists(self.log):
            return 0
        with open(self.log) as f:
            return len(f.read().splitlines())


class Held(WithHub):
    def test_held_task_is_never_started(self):  # #2267
        for h in ("imported", "other"):
            self.hub("POST", "/tasks", {"title": "held " + h, "hold": h})
        _, free = self.hub("POST", "/tasks", {"title": "free", "payload": {"role": "builder"}})
        p = self.run_dispatch("h")
        out = p.communicate()[0]
        self.assertEqual(self.started(), 1, out)
        self.assertEqual(out.count("held:"), 2, out)
        _, j = self.hub("GET", "/journal?task=" + free["id"])
        self.assertEqual(len([e for e in j["entries"] if e["type"] == "dispatch"]), 1)


class PairGate(WithHub):  # LY (#3278)
    def test_pair_new_claims_and_no_role_does_not(self):
        self.set_pairs(replies="new", builds="old")
        self.hub("POST", "/tasks", {"title": "s", "payload": {"role": "secretary"}})
        self.hub("POST", "/tasks", {"title": "norole"})
        self.hub("POST", "/tasks", {"title": "b", "payload": {"role": "builder"}})
        out = self.run_dispatch("g").communicate()[0]
        self.assertEqual(self.started(), 1, out)
        self.assertIn("pair not new: builds", out)
        self.assertIn("pair not new: no role", out)

    def test_every_pair_old_claims_nothing(self):
        self.set_pairs(replies="old", review="old", builds="old")
        for r in ("secretary", "reviewer", "planner"):
            self.hub("POST", "/tasks", {"title": r, "payload": {"role": r}})
        out = self.run_dispatch("o").communicate()[0]
        self.assertEqual(self.started(), 0, out)
        self.assertEqual(out.count("pair not new"), 3, out)


class Claims(WithHub):
    def test_two_dispatchers_at_once_claim_once(self):
        _, t = self.hub("POST", "/tasks", {"title": "one task", "payload": {"role": "builder"}})
        # different state dirs: no shared lock, only the hub's atomic claim decides
        ps = [self.run_dispatch("a"), self.run_dispatch("b")]
        outs = [p.communicate()[0] for p in ps]
        self.assertEqual(self.started(), 1, outs)
        _, j = self.hub("GET", "/journal?task=" + t["id"])
        self.assertEqual(len([e for e in j["entries"] if e["type"] == "dispatch"]), 1)

    def test_second_pass_in_same_state_dir_is_refused_by_the_lock(self):
        import fcntl
        os.makedirs(os.path.join(self.tmp.name, "s"))
        with open(os.path.join(self.tmp.name, "s", "dispatch.lock"), "w") as lk:
            fcntl.flock(lk, fcntl.LOCK_EX)
            self.hub("POST", "/tasks", {"title": "x", "payload": {"role": "builder"}})
            out = self.run_dispatch("s").communicate()[0]
        self.assertIn("another pass", out)
        self.assertEqual(self.started(), 0)

    def test_hub_down_changes_nothing(self):
        self.stub.kill()
        self.stub.wait()
        p = subprocess.run([sys.executable, "-I", os.path.join(RUNNER, "dispatch.py")] + self.args("h"),
                           capture_output=True, text=True)
        self.assertEqual(p.returncode, 1)
        self.assertEqual(self.started(), 0)


class GivingUp(WithHub):
    def test_third_failure_raises_pain_once_and_stops(self):
        _, t = self.hub("POST", "/tasks", {"title": "dies", "payload": {"role": "builder"}})
        for _ in range(3):  # three dispatches with no handoff = three failed runs
            self.hub("POST", "/journal", {"task": t["id"], "type": "dispatch", "body": {}})
        for _ in range(2):
            out = self.run_dispatch("g").communicate()[0]
        self.assertEqual(self.started(), 0)
        _, c = self.hub("GET", "/cases")
        died = [x for x in c["cases"] if x["kind"] == "run.died"]
        self.assertEqual(len(died), 1, out)
        self.assertEqual(died[0]["signal_count"], 1)

    def test_two_failures_still_retry(self):
        _, t = self.hub("POST", "/tasks", {"title": "dies twice", "payload": {"role": "builder"}})
        for _ in range(2):
            self.hub("POST", "/journal", {"task": t["id"], "type": "dispatch", "body": {}})
        self.run_dispatch("g").communicate()
        self.assertEqual(self.started(), 1)


class Standin(WithHub):
    def spool_lines(self, after=0):
        sp = os.path.join(self.tmp.name, "spool")
        subprocess.run([sys.executable, "-I", os.path.join(RUNNER, "pain-standin"),
                        "--sock", self.sock, "--spool", sp, "--once", "--after", str(after)], check=True)
        return open(sp).read().splitlines() if os.path.exists(sp) else []

    def test_one_line_per_new_case_not_per_repeat(self):
        for _ in range(2):  # the second signal merges into the first case
            self.hub("POST", "/pain", {"kind": "run.died", "text": "t1 died", "fingerprint": "f1"})
        self.hub("POST", "/pain", {"kind": "other", "text": "something else", "fingerprint": "f2"})
        lines = self.spool_lines()
        self.assertEqual(len(lines), 2, lines)
        self.assertIn("run.died", lines[0])


if __name__ == "__main__":
    unittest.main()
