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
    "ReadWritePaths": "/run/pain-rewards /var/lib/pain-scorer",
    "LoadCredential": "pain-scorer-github:/etc/credstore/pain-scorer-github",
    "EnvironmentFile": "-/etc/pain-scorer/env",
    "ExecStart": "/usr/bin/python3 -I /opt/claude-setup/modules/pain/scorer/tick.py",
    "User": "pain-scorer", "Group": "pain-scorer",
    "ProtectSystem": "strict", "NoNewPrivileges": "yes",
    "PrivateTmp": "yes",
}


def keys():
    d = {}
    with open(UNIT) as f:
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

    def test_verify(self):
        exe = shutil.which("systemd-analyze")
        if not exe:
            self.skipTest("systemd-analyze missing")
        with tempfile.TemporaryDirectory() as t:
            p = os.path.join(t, "pain-scorer.service")
            shutil.copy(UNIT, p)
            r = subprocess.run([exe, "verify", p], capture_output=True,
                               text=True, timeout=50)
        self.assertNotIn("Unknown key name", r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
