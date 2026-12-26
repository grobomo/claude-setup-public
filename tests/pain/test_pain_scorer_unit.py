#!/usr/bin/env python3
"""Pain scorer unit hardening (#3129). Never starts the unit.
usage: python3 -I tests/pain/test_pain_scorer_unit.py"""
import os, shutil, subprocess, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
UNIT = os.path.join(HERE, "..", "..", "modules", "pain", "scorer",
                    "pain-scorer.service")
WANT = {
    "ProtectHome": "yes", "ProtectProc": "invisible",
    "ProcSubset": "pid", "StandardOutput": "null", "UMask": "0027",
    "CapabilityBoundingSet": "",
    "SystemCallFilter": "@system-service",
    "RestrictAddressFamilies": "AF_INET AF_INET6",
    "ReadWritePaths": "/run/pain-rewards /run/pain-canary /var/lib/pain-scorer",
    "EnvironmentFile": "-/etc/pain-scorer/env",
    "ExecStart": "/usr/bin/python3 -I /opt/claude-setup/modules/pain/scorer/tick.py"
                 " --rewards /run/pain-rewards --canary /run/pain-canary",
    "User": "pain-scorer", "Group": "pain-scorer",
    "ProtectSystem": "strict", "NoNewPrivileges": "yes",
    "PrivateTmp": "yes",
}
TIMER = os.path.join(os.path.dirname(UNIT), "pain-scorer.timer")
WANT_TIMER = {
    "OnCalendar": "hourly", "Persistent": "true",
    "RandomizedDelaySec": "300", "Unit": "pain-scorer.service",
    "WantedBy": "timers.target",
}


# keys() keeps only the last value of a key, so the two
# LoadCredential lines are checked as a list (#3207).
WANT_CREDS = [
    "pain-scorer-github:/etc/credstore/pain-scorer-github",
    "pain-scorer-canary",
]


def creds(path=UNIT):
    with open(path) as f:
        return [l.strip().split("=", 1)[1] for l in f
                if l.startswith("LoadCredential=")]


def keys(path=UNIT):
    d = {}
    with open(path) as f:
        for l in f:
            l = l.strip()
            if l and l[0] not in "#[" and "=" in l:
                k, v = l.split("=", 1)
                d[k] = v
    return d


class T(unittest.TestCase):
    def test_directives(self):
        d = keys()
        for k, v in WANT.items():
            self.assertEqual(d.get(k), v, k)
        self.assertEqual(creds(), WANT_CREDS)

    def test_timer_values(self):
        d = keys(TIMER)
        for k, v in WANT_TIMER.items():
            self.assertEqual(d.get(k), v, k)

    def test_verify(self):
        exe = shutil.which("systemd-analyze")
        if not exe:
            self.skipTest("systemd-analyze missing")
        with tempfile.TemporaryDirectory() as t:
            p = os.path.join(t, "pain-scorer.service")
            shutil.copy(UNIT, p)
            shutil.copy(TIMER, os.path.join(t, "pain-scorer.timer"))
            r = subprocess.run([exe, "verify", p,
                                os.path.join(t, "pain-scorer.timer")], capture_output=True,
                               text=True, timeout=50)
        self.assertNotIn("Unknown key name", r.stdout + r.stderr)

    def test_plan_names_exec_folder(self):
        # #3143: the plan names the folder ExecStart runs from.
        words = keys()["ExecStart"].split()
        exe = words[words.index("-I") + 1]
        self.assertTrue(exe.endswith("/tick.py"), exe)
        plan = os.path.join(HERE, "..", "..", "wiki", "plans",
                            "pain-outside-scorer.md")
        text = open(plan).read()
        self.assertIn(os.path.dirname(exe) + "/", text)
        self.assertNotIn("/usr/local/lib/pain-scorer", text)


if __name__ == "__main__":
    unittest.main()
