#!/usr/bin/env python3
"""Tests for modules/clock/jobs.d (#2094): the repo's
clock jobs ship-backup and third-watcher-ping."""
import json
import os
import re, shutil, sqlite3, subprocess, sys, tempfile
import time, unittest

ROOT = os.path.abspath(os.path.join(
    os.path.dirname(__file__), "..", ".."))
JD = os.path.join(ROOT, "modules", "clock", "jobs.d")
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import jobs  # noqa: E402


class Hub:
    def __init__(self):
        self.pains = []

    def call(self, method, path, body, key=None):
        self.pains.append(body["text"])


def make_hub_db(path):
    c = sqlite3.connect(path)
    c.execute("CREATE TABLE schema_version"
              " (version INTEGER PRIMARY KEY)")
    c.execute("INSERT INTO schema_version VALUES (1)")
    c.execute("CREATE TABLE event"
              " (id INTEGER PRIMARY KEY, body TEXT)")
    c.execute("INSERT INTO event (body) VALUES ('x')")
    c.commit()
    c.close()


class JobsDir(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.sends = os.path.join(self.t, "sends")
        send = os.path.join(self.t, "send")
        with open(send, "w") as f:
            f.write("#!/bin/sh\ncat >/dev/null\n"
                    "echo sent >> %s\necho ok\n" % self.sends)
        os.chmod(send, 0o755)
        self.db = os.path.join(self.t, "hub.db")
        make_hub_db(self.db)
        open(os.path.join(self.t, "rem.conf"), "w").close()
        self.env = {
            "HUB_DB": self.db, "SHIP_SEND_CMD": send,
            "SHIP_DIR": os.path.join(self.t, "ship"),
            "THIRD_WATCHER_URL_FILE":
                os.path.join(self.t, "no-url"),
            "REMINDERS_CONF": os.path.join(self.t, "rem.conf"),
            "REMINDERS_STATE": os.path.join(self.t, "rem.json"),
            "REMINDERS_LOG": os.path.join(self.t, "rem.log"),
        }
        self.old = dict(os.environ)
        os.environ.update(self.env)

    def tearDown(self):
        os.environ.clear()
        os.environ.update(self.old)

    def test_list_jobs_lists_both(self):
        r = subprocess.run(
            [sys.executable, "-I",
             os.path.join(ROOT, "modules/clock/jobs.py"),
             "--list-jobs"],
            env=dict(os.environ, CLOCK_JOBS_DIR=JD),
            capture_output=True, text=True)
        self.assertEqual(r.returncode, 0)
        names = [ln.split("\t")[0]
                 for ln in r.stdout.splitlines()]
        self.assertEqual(names,
                         ["manager-reminders", "send-push-subs",
                          "ship-backup", "sweep-needs-you",
                          "third-watcher-ping"])
        self.assertNotIn("ERROR", r.stdout)

    def test_one_tick_ships_once_ping_silent(self):
        hub = Hub()
        res = jobs.run_due(hub, JD,
                           os.path.join(self.t, "state"))
        self.assertEqual(res, {"manager-reminders": "ok",
                               "ship-backup": "ok",
                               "third-watcher-ping": "ok"})
        self.assertEqual(hub.pains, [])
        for _ in range(200):
            if os.path.exists(self.sends):
                break
            time.sleep(0.1)
        time.sleep(0.5)  # a second send would show now
        with open(self.sends) as f:
            self.assertEqual(f.read(), "sent\n")

    def test_ping_silent_without_url_file(self):
        r = subprocess.run(
            [os.path.join(JD, "third-watcher-ping")],
            capture_output=True, text=True, timeout=30)
        self.assertEqual((r.returncode, r.stdout,
                          r.stderr), (0, "", ""))

    def test_no_job_backgrounds_work(self):
        import re
        bad = re.compile(
            r"--detach|setsid|nohup|&\s*$|"
            r"start_new_session|\bdisown\b", re.M)
        for n in os.listdir(JD):
            if n.endswith(".json"):
                continue
            with open(os.path.join(JD, n)) as f:
                body = [ln for ln in f
                        if not ln.lstrip().startswith("#")]
            self.assertIsNone(bad.search("".join(body)), n)

    def test_timeouts_fit_unit(self):
        d = os.path.join(ROOT, "modules", "clock",
                         "clock.service.d", "jobs.conf")
        with open(d) as f:
            s = f.read()
        unit = int(re.search(
            r"^TimeoutStartSec=(\d+)", s, re.M).group(1))
        tot = 0
        for n in os.listdir(JD):
            if n.endswith(".json"):
                with open(os.path.join(JD, n)) as f:
                    tot += json.load(f)["timeout"]
        self.assertLess(tot + 30, unit + 1)
        self.assertIn("SHIP_TIMEOUT=50", s)

    def test_dropin_points_at_jobs_d(self):
        p = os.path.join(ROOT, "modules", "clock",
                         "clock.service.d", "jobs.conf")
        with open(p) as f:
            s = f.read()
        self.assertIn("Environment=CLOCK_JOBS_DIR=/opt/"
                      "claude-setup/modules/clock/jobs.d", s)
        self.assertIn("EnvironmentFile=-/etc/clock/"
                      "jobs.env", s)


if __name__ == "__main__":
    unittest.main()
