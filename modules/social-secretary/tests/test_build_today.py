"""Tests for build-today-list.py and its unit files (#191 phase 3).
Run: python3 -I modules/social-secretary/tests/test_build_today.py"""
import configparser
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
MOD = HERE.parent
SCRIPT = MOD / "build-today-list.py"


def run(env):
    e = {"PATH": os.environ["PATH"], **env}
    return subprocess.run([sys.executable, "-I", str(SCRIPT)], env=e,
                          capture_output=True, text=True)


def units():
    out = {}
    for n in ("social-secretary-today.service", "social-secretary-today.timer"):
        c = configparser.ConfigParser(strict=True, interpolation=None)
        c.optionxform = str
        c.read(MOD / n)
        out[n] = c
    return out


class Script(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.notes = os.path.join(self.t.name, "notes")
        self.state = os.path.join(self.t.name, "state")
        os.mkdir(self.notes)
        os.mkdir(self.state)
        # every 14 days, last talk 2026-12-01
        Path(self.notes, "ann-example.md").write_text(
            "name: Ann Example\nevery_days: 14\nbirthday: 12-24\n\n## 2026-12-01\nhi\n")
        Path(self.notes, "bo-example.md").write_text("name: Bo Example\n")
        self.env = {"NOTES_DIR": self.notes, "STATE_DIR": self.state}

    def tearDown(self):
        self.t.cleanup()

    def day(self, d):
        r = run({**self.env, "TODAY": d})
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(Path(self.state, "today.json").read_text())

    def test_due_on_day_15_not_14(self):
        self.assertEqual(self.day("2026-12-14")["due"], [])
        j = self.day("2026-12-15")
        self.assertEqual(j["date"], "2026-12-15")
        self.assertEqual(j["due"], [{"id": "ann-example", "name": "Ann Example", "overdue": 0}])

    def test_birthday_until_the_day_then_gone(self):
        j = self.day("2026-12-17")
        self.assertEqual([(x["id"], x["away"]) for x in j["dates"]], [("ann-example", 7)])
        self.assertEqual(self.day("2026-12-24")["dates"][0]["away"], 0)
        self.assertEqual(self.day("2026-12-25")["dates"], [])

    def test_no_temp_left_and_overwrites(self):
        self.day("2026-12-15")
        self.day("2026-12-16")
        self.assertEqual(sorted(os.listdir(self.state)), ["today.json"])

    def test_bad_setup_exits_2_writes_nothing(self):
        r = run({"NOTES_DIR": os.path.join(self.t.name, "nope"), "STATE_DIR": self.state})
        self.assertEqual(r.returncode, 2)
        self.assertIn("must be folders", r.stderr)
        self.assertEqual(os.listdir(self.state), [])

    def test_page_only_no_network_or_push(self):
        src = SCRIPT.read_text()
        for bad in ("urllib", "http", "socket", "smtplib", "ntfy", "push"):
            self.assertNotIn("import " + bad, src)


class Units(unittest.TestCase):
    def test_service_lint(self):
        s = units()["social-secretary-today.service"]
        self.assertEqual(s["Service"]["Type"], "oneshot")
        self.assertTrue(s["Service"]["ExecStart"].endswith("/build-today-list.py"))
        exe = s["Service"]["ExecStart"].split()[-1]
        self.assertEqual(Path(exe).name, SCRIPT.name)
        self.assertIn("EnvironmentFile", s["Service"])
        self.assertNotIn("User", s["Service"])  # user unit: no User=

    def test_timer_lint(self):
        t = units()["social-secretary-today.timer"]
        self.assertIn("OnCalendar", t["Timer"])
        self.assertEqual(t["Timer"]["Persistent"], "true")
        self.assertEqual(t["Install"]["WantedBy"], "timers.target")

    @unittest.skipUnless(shutil.which("systemd-analyze"), "no systemd-analyze")
    def test_systemd_analyze_calendar(self):
        cal = units()["social-secretary-today.timer"]["Timer"]["OnCalendar"]
        r = subprocess.run(["systemd-analyze", "calendar", cal], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)


if __name__ == "__main__":
    unittest.main()
