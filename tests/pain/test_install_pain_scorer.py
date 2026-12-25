#!/usr/bin/env python3
"""Pain scorer install drafts (#3107). Never runs the installer as root.
usage: python3 -I tests/pain/test_install_pain_scorer.py"""
import os, subprocess, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
M = os.path.join(HERE, "..", "..", "modules", "pain")
S = os.path.join(M, "scorer")
INST = os.path.join(M, "install-pain-scorer.sh")


def rd(n):
    with open(os.path.join(S, n)) as f:
        return [l.strip() for l in f if l.strip() and not l.startswith("#")]


class T(unittest.TestCase):
    def test_sysusers(self):
        (l,) = rd("pain-scorer.sysusers.conf")
        w = l.split()
        self.assertEqual(w[:2], ["u", "pain-scorer"])
        self.assertTrue(l.endswith("/usr/sbin/nologin"))

    def test_tmpfiles(self):
        (l,) = rd("pain-scorer.tmpfiles.conf")
        w = l.split()
        self.assertEqual(w[0], "d")
        self.assertEqual(w[2], "0750")
        self.assertEqual(w[3:5], ["pain-scorer", "pain-scorer"])

    def test_unit(self):
        u = rd("pain-scorer.service")
        self.assertIn("User=pain-scorer", u)
        self.assertIn("NoNewPrivileges=yes", u)
        ex = [x for x in u if x.startswith("ExecStart=")]
        self.assertEqual(len(ex), 1)
        self.assertIn("/modules/pain/scorer/", ex[0])

    def test_installer_refuses_non_root(self):
        if os.getuid() == 0:
            self.skipTest("never run the installer as root")
        r = subprocess.run(["sh", INST], capture_output=True, text=True,
                           env={"PATH": os.environ["PATH"]})
        self.assertEqual(r.returncode, 1)
        self.assertIn("Run as root", r.stderr)

    def test_installer_copies_to_prefix(self):
        if os.getuid() == 0:
            self.skipTest("never run the installer as root")
        with tempfile.TemporaryDirectory() as d:
            r = subprocess.run(["sh", INST], capture_output=True, text=True,
                               env={"PATH": os.environ["PATH"], "ROOT": d})
            self.assertEqual(r.returncode, 0, r.stderr)
            for p in ("etc/sysusers.d/pain-scorer.conf",
                      "etc/tmpfiles.d/pain-scorer.conf",
                      "etc/systemd/system/pain-scorer.service"):
                self.assertTrue(os.path.isfile(os.path.join(d, p)), p)


if __name__ == "__main__":
    unittest.main()
