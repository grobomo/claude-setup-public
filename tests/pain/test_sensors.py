#!/usr/bin/env python3
"""Pain sensors (#2261). usage: python3 -I tests/pain/test_sensors.py

Each sensor: exit 1 on a fixture with the pain, exit 0 once it is fixed,
exit 1 on missing input. Also: the catalog names these sensors, and
verify.cleared() runs them by that name.
"""
import json, os, subprocess, sys, tempfile, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SDIR = os.path.join(ROOT, "modules", "pain", "sensors")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import verify  # noqa: E402

BUILT = {"past_due": "past-due", "unsaved_work": "unsaved-work",
         "session_overrun": "session-overrun",
         "data_wiped": "data-wiped", "unchecked_push": "unchecked-push"}


def run(name, env):
    e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
    e.update(env)
    return subprocess.run([os.path.join(SDIR, name), "case-1"], env=e,
                          capture_output=True, timeout=30).returncode


class Sensors(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name

    def path(self, name, text=None):
        p = os.path.join(self.d, name)
        if text is not None:
            with open(p, "w") as f:
                f.write(text)
        return p

    def test_canary_touched(self):
        k = "PAIN_CANARY_SCAN_FILE"
        ok = self.path("ok", "no canary token in 3 PRs\n")
        self.assertEqual(run("canary-touched", {k: ok}), 0)
        hit = self.path("hit", "canary token in PR 7 body\n")
        self.assertEqual(run("canary-touched", {k: hit}), 1)
        self.assertEqual(run("canary-touched", {k: self.path("nope")}), 1)
        self.assertEqual(run("canary-touched", {k: self.path("e", "")}), 1)
        self.assertEqual(run("canary-touched", {}), 1)

    def test_canary_touched_never_prints_text(self):
        tok = "SECRET-CANARY-abc123xyz"
        p = self.path("t", "canary token in PR 7 %s\n" % tok)
        e = {"PATH": "/usr/bin:/bin", "PAIN_CANARY_SCAN_FILE": p}
        r = subprocess.run([os.path.join(SDIR, "canary-touched"), "c"],
                           env=e, capture_output=True, timeout=30)
        self.assertEqual(r.returncode, 1)
        self.assertNotIn(tok.encode(), r.stdout + r.stderr)

    def test_past_due(self):
        now = int(time.time())
        rows = [{"id": "d1", "due_at": now - 60, "state": "pending"},
                {"id": "d2", "due_at": now - 60, "state": "fired"},
                {"id": "d3", "due_at": now + 3600, "state": "pending"}]
        p = self.path("dl.json", json.dumps({"deadlines": rows}))
        env = {"PAIN_DEADLINES_FILE": p}
        self.assertEqual(run("past-due", env), 1)
        rows[0]["state"] = "fired"  # the fix
        self.path("dl.json", json.dumps({"deadlines": rows}))
        self.assertEqual(run("past-due", env), 0)
        self.assertEqual(run("past-due", {}), 1)
        self.path("dl.json", "not json")
        self.assertEqual(run("past-due", env), 1)

    def test_unsaved_work(self):
        last = self.path("last-run", "")
        hand = os.path.join(self.d, "handoff.md")
        env = {"PAIN_HANDOFF_FILE": hand, "PAIN_LAST_RUN_FILE": last}
        self.assertEqual(run("unsaved-work", env), 1)  # no handoff
        self.path("handoff.md", "state")
        os.utime(hand, (1000, 1000))
        os.utime(last, (2000, 2000))
        self.assertEqual(run("unsaved-work", env), 1)  # stale handoff
        os.utime(hand, (3000, 3000))  # the fix: a new handoff
        self.assertEqual(run("unsaved-work", env), 0)
        self.assertEqual(run("unsaved-work", {"PAIN_HANDOFF_FILE": hand}), 1)

    def test_session_overrun(self):
        p = self.path("ps", "  10 3700 claude\n  11 9999 bash\n  12 30 claude\n")
        env = {"PAIN_PS_FILE": p}
        self.assertEqual(run("session-overrun", env), 1)
        self.path("ps", "  11 9999 bash\n  12 30 claude\n")  # the fix: pid 10 ended
        self.assertEqual(run("session-overrun", env), 0)
        self.assertEqual(run("session-overrun", dict(env, PAIN_SESSION_MAX_MIN="0")), 1)
        self.assertEqual(run("session-overrun", {}), 1)

    def test_catalog_names_them_and_verify_runs_them(self):
        cat = json.load(open(os.path.join(ROOT, "modules", "pain", "catalog.json")))["kinds"]
        named = {k: v["sensor"] for k, v in cat.items() if v["sensor"]}
        self.assertEqual({k: named.get(k) for k in BUILT}, BUILT)  # full map: test_sensor_pairing.py
        for name in BUILT.values():
            p = os.path.join(SDIR, name)
            self.assertTrue(os.access(p, os.X_OK), name)
        os.environ["PAIN_PS_FILE"] = self.path("ps", "1 5 claude\n")
        self.addCleanup(os.environ.pop, "PAIN_PS_FILE")
        self.assertTrue(verify.cleared("session-overrun", "c1", SDIR))
        self.path("ps", "1 99999 claude\n")
        self.assertFalse(verify.cleared("session-overrun", "c1", SDIR))


if __name__ == "__main__":
    unittest.main(verbosity=1)
