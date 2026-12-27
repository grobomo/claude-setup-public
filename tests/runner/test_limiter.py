"""Tests for modules/runner/limiter.py and slots.json (#1786).
Run: python3 -I tests/runner/test_limiter.py
The table is the master 6.12 fail-open / fail-closed table, one row each."""
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
RUNNER = os.path.join(REPO, "modules", "runner")
sys.path.insert(0, RUNNER)
import limiter  # noqa: E402

CFG = {"ram_floor_mb": 1000, "gh_floor": 100, "usage_unknown_wait_s": 3600,
       "slots": [{"slot": 1}, {"slot": 2}]}
NOW = 1700000000.0


def st(**kw):
    s = {"slots": CFG, "live": 0, "mem_kb": 4000 * 1024, "gh_remaining": "off",
         "usage_wait_until": None, "now": NOW}
    s.update(kw)
    return s


def _t(name, prio="unset"):
    p = {} if prio == "unset" else {"priority": prio}
    return {"id": name, "payload": p, "created_at": 1}


class OrderPriority(unittest.TestCase):  # #3483
    def test_bad_priorities_sort(self):
        ts = [_t("none", None), _t("missing"), _t("p1", "P1"), _t("x", "x")]
        ids = [t["id"] for t in limiter.order(ts)]
        self.assertEqual(sorted(ids), ["missing", "none", "p1", "x"])
        self.assertEqual(ids[0], "p1")

    def test_p0_before_p3(self):
        ids = [t["id"] for t in limiter.order([_t("p3", "P3"), _t("p0", "P0")])]
        self.assertEqual(ids, ["p0", "p3"])

    def test_int_9_before_5(self):
        ids = [t["id"] for t in limiter.order([_t("5", 5), _t("9", 9)])]
        self.assertEqual(ids, ["9", "5"])


class Table(unittest.TestCase):
    def test_rows(self):
        rows = [  # name, state, verdict, pain kinds
            ("all clear", st(), "admit", []),
            ("slots file unreadable: fail-closed", st(slots=None), "refuse", ["limiter.refused"]),
            ("slots file with no slot: fail-closed", st(slots={"slots": []}), "refuse", ["limiter.refused"]),
            ("refused while usage waits: no pain (quota is not left)",
             st(slots=None, usage_wait_until=NOW + 60), "refuse", []),
            ("slots all busy: wait, no pain", st(live=2), "wait", []),
            ("one slot free", st(live=1), "admit", []),
            ("RAM unreadable: fail-open with pain", st(mem_kb=None), "admit", ["limiter.ram_unreadable"]),
            ("RAM under the floor", st(mem_kb=500 * 1024), "wait", []),
            ("gh rate limit unreadable: fail-open with pain", st(gh_remaining=None), "admit", ["limiter.gh_unreadable"]),
            ("gh rate limit low", st(gh_remaining=10), "wait", []),
            ("gh rate limit fine", st(gh_remaining=4000), "admit", []),
            ("usage wait active", st(usage_wait_until=NOW + 600), "wait", []),
            ("usage wait over", st(usage_wait_until=NOW - 1), "admit", []),
        ]
        for name, state, verdict, pains in rows:
            v, why, p = limiter.decide({}, state)
            self.assertEqual((v, [k for k, _ in p]), (verdict, pains), name)
            if v != "admit":
                self.assertTrue(why, name + ": a refusal or wait says why")

    def test_usage_wait_says_when(self):
        v, why, _ = limiter.decide({}, st(usage_wait_until=NOW + 600))
        self.assertIn("out of usage until", why)
        self.assertRegex(why, r"\d\d:\d\d UTC")

    def test_admit_shape(self):
        self.assertEqual(limiter.admit({}, st()), ("admit", ""))


class Order(unittest.TestCase):
    def test_replies_first_then_priority_then_deadline(self):
        ts = [{"id": "plain-old", "created_at": 1},
              {"id": "high", "created_at": 2, "payload": {"priority": 9}},
              {"id": "reply", "created_at": 3, "payload": {"kind": "reply"}},
              {"id": "late", "created_at": 4, "deadline": 900},
              {"id": "soon", "created_at": 5, "deadline": 100}]
        self.assertEqual([t["id"] for t in limiter.order(ts)],
                         ["reply", "high", "soon", "late", "plain-old"])

    def test_secretary_without_kind_sorts_before_priority_5(self):  # LY #3278
        ts = [{"id": "p5", "created_at": 1, "payload": {"priority": 5}},
              {"id": "sec", "created_at": 2, "payload": {"role": "secretary"}}]
        self.assertEqual([t["id"] for t in limiter.order(ts)], ["sec", "p5"])


class Usage(unittest.TestCase):
    def test_notice_once_per_reset(self):
        w, text, key = limiter.usage_hit(NOW + 7200, None, CFG, NOW)
        self.assertEqual(w, NOW + 7200)
        self.assertRegex(text, r"^Out of usage until \d\d:\d\d UTC$")
        self.assertIsNone(limiter.usage_hit(NOW + 7200, key, CFG, NOW + 5)[1])  # same reset: silent
        self.assertIsNotNone(limiter.usage_hit(NOW + 7200 + 5 * 3600, key, CFG, NOW + 9000)[1])  # next reset

    def test_reset_time_unknown(self):
        w, text, key = limiter.usage_hit(None, None, CFG, NOW)
        self.assertEqual(text, "Out of usage, reset time unknown")
        self.assertEqual(w, NOW + 3600)
        self.assertIsNone(limiter.usage_hit(None, key, CFG, NOW)[1])


class Readers(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.d = self.tmp.name

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, name, text):
        p = os.path.join(self.d, name)
        with open(p, "w") as f:
            f.write(text)
        return p

    def test_slots_missing_or_garbage(self):
        self.assertIsNone(limiter.read_slots(os.path.join(self.d, "nope.json")))
        self.assertIsNone(limiter.read_slots(self.write("bad.json", "{")))
        self.assertIsNone(limiter.read_slots(self.write("list.json", "[]")))

    def test_meminfo(self):
        self.assertEqual(limiter.read_mem_kb(self.write("m", "MemTotal: 9 kB\nMemAvailable:    1234 kB\n")), 1234)
        self.assertIsNone(limiter.read_mem_kb(self.write("m2", "MemTotal: 9 kB\n")))
        self.assertIsNone(limiter.read_mem_kb(os.path.join(self.d, "none")))

    def test_gh_cached_60s(self):
        calls = []

        def run():
            calls.append(1)
            return json.dumps({"resources": {"core": {"remaining": 77}}})
        cache = {}
        self.assertEqual(limiter.read_gh_remaining(run, cache, 100), 77)
        self.assertEqual(limiter.read_gh_remaining(run, cache, 150), 77)
        self.assertEqual(len(calls), 1)
        limiter.read_gh_remaining(run, cache, 161)
        self.assertEqual(len(calls), 2)

    def test_gh_missing(self):
        def boom():
            raise OSError("no gh")
        self.assertIsNone(limiter.read_gh_remaining(boom, {}, 1))
        self.assertIsNone(limiter.read_gh_remaining(lambda: "not json", {}, 1))

    def test_live_runs_counts_only_live_pids(self):
        for sub, pid in (("running", os.getpid()), ("slots", os.getpid()), ("running", 2 ** 22 + 99)):
            os.makedirs(os.path.join(self.d, sub), exist_ok=True)
            self.write(os.path.join(sub, "t%d.pid" % pid), "%d\n" % pid)
        self.assertEqual(limiter.live_runs(self.d), 2)

    def test_usage_file(self):
        self.assertIsNone(limiter.read_usage_wait(self.d))
        self.write("usage.json", json.dumps({"wait_until": 5}))
        self.assertEqual(limiter.read_usage_wait(self.d), 5.0)
        self.write("usage.json", "garbage")
        self.assertIsNone(limiter.read_usage_wait(self.d))


class SlotsFile(unittest.TestCase):
    def test_defaults_marked_unmeasured(self):
        with open(os.path.join(RUNNER, "slots.json")) as f:
            cfg = json.load(f)
        numbers = [k for k, v in cfg.items() if k != "unmeasured" and isinstance(v, (int, list)) and not isinstance(v, bool)]
        self.assertTrue(numbers)
        for k in numbers:
            self.assertIn(k, cfg["unmeasured"], k + " is a default and must be marked unmeasured")
        for row in cfg["slots"]:
            self.assertEqual(set(row), {"slot", "account", "home", "host"})
        self.assertEqual(len({r["slot"] for r in cfg["slots"]}), len(cfg["slots"]))

    def test_shipped_file_admits_on_a_free_machine(self):
        with tempfile.TemporaryDirectory() as d:
            s = limiter.gather(d)
        s["mem_kb"] = 64 * 1024 * 1024
        self.assertEqual(limiter.decide({}, s)[0], "admit")


class Cli(unittest.TestCase):
    def test_check_takes_and_frees_a_slot(self):
        with tempfile.TemporaryDirectory() as d:
            p = subprocess.run([sys.executable, "-I", os.path.join(RUNNER, "limiter.py"), "check",
                                "--state-dir", d, "--pid", str(os.getpid())], capture_output=True, text=True)
            self.assertEqual((p.returncode, p.stdout.strip()), (0, "admit"))
            self.assertEqual(limiter.live_runs(d), 1)

    def test_check_waits_when_full(self):
        with tempfile.TemporaryDirectory() as d:
            n = len(limiter.read_slots()["slots"])
            os.makedirs(os.path.join(d, "slots"))
            for i in range(n):
                with open(os.path.join(d, "slots", "s%d.pid" % i), "w") as f:
                    f.write("%d\n" % os.getpid())
            p = subprocess.run([sys.executable, "-I", os.path.join(RUNNER, "limiter.py"), "check",
                                "--state-dir", d], capture_output=True, text=True)
            self.assertEqual(p.returncode, 75)
            self.assertIn("no free slot", p.stdout)

    def test_run_scenario_asks_the_limiter(self):
        # a full slot table must stop a scenario before it runs (needs the stub file for the check order)
        with tempfile.TemporaryDirectory() as d:
            n = len(limiter.read_slots()["slots"])
            os.makedirs(os.path.join(d, "slots"))
            for i in range(n):
                with open(os.path.join(d, "slots", "s%d.pid" % i), "w") as f:
                    f.write("%d\n" % os.getpid())
            p = subprocess.run([os.path.join(REPO, "tests", "harness", "run-scenario"), "runner-three-runs"],
                               env=dict(os.environ, LIMITER_STATE_DIR=d, HARNESS_SLOT_WAIT="0"),
                               capture_output=True, text=True)
            if p.returncode == 77:
                self.skipTest("no hub stub here")
            self.assertEqual(p.returncode, 1)
            self.assertIn("no slot for runner-three-runs", p.stdout)


if __name__ == "__main__":
    unittest.main()
