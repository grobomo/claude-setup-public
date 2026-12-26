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
        l, g = rd("pain-scorer.sysusers.conf")
        w = l.split()
        self.assertEqual(w[:2], ["u", "pain-scorer"])
        self.assertTrue(l.endswith("/usr/sbin/nologin"))
        self.assertEqual(g.split(), ["g", "pain-rewards", "-"])

    def test_tmpfiles(self):
        a, b, c = [l.split() for l in rd("pain-scorer.tmpfiles.conf")]
        self.assertEqual(a[:3], ["d", "/var/lib/pain-scorer", "0700"])
        self.assertEqual(a[3:5], ["pain-scorer", "pain-scorer"])
        self.assertEqual(b[:5], ["d", "/run/pain-rewards", "2750",
                                 "pain-scorer", "pain-rewards"])
        self.assertEqual(c[:5], ["d", "/run/pain-canary", "0755",
                                 "pain-scorer", "pain-scorer"])

    def test_report_drafts(self):
        l, g = rd("pain-report.sysusers.conf")
        self.assertEqual(l.split()[:2], ["u", "pain-report"])
        self.assertTrue(l.endswith("/usr/sbin/nologin"))
        self.assertEqual(g.split(), ["g", "pain-view", "-"])
        u = rd("pain-report-reader.service")
        for x in ("User=pain-report", "SupplementaryGroups=pain-rewards",
                  "PrivateNetwork=yes", "NoNewPrivileges=yes",
                  "StandardOutput=null"):
            self.assertIn(x, u)
        self.assertEqual(len([x for x in u if x.startswith("ExecStart=")]), 1)

    def test_report_drafts_copied(self):
        if os.getuid() == 0:
            self.skipTest("never run the installer as root")
        with tempfile.TemporaryDirectory() as d:
            r = self.run_inst(d)
            self.assertEqual(r.returncode, 0, r.stderr)
            for src, dst in (("pain-report.sysusers.conf",
                              "etc/sysusers.d/pain-report.conf"),
                             ("pain-report-reader.service",
                              "etc/systemd/system/pain-report-reader.service")):
                t = os.path.join(d, dst)
                self.assertEqual(os.stat(t).st_mode & 0o7777, 0o644)
                with open(t, "rb") as a, open(os.path.join(S, src), "rb") as b:
                    self.assertEqual(a.read(), b.read())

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
                               env={"PATH": os.environ["PATH"], "ROOT": d, "SKIP_APPLY": "1"})
            self.assertEqual(r.returncode, 0, r.stderr)
            for p in ("etc/sysusers.d/pain-scorer.conf",
                      "etc/tmpfiles.d/pain-scorer.conf",
                      "etc/systemd/system/pain-scorer.service"):
                self.assertTrue(os.path.isfile(os.path.join(d, p)), p)
            self.assertIn("g pain-rewards -", open(
                os.path.join(d, "etc/sysusers.d/pain-scorer.conf")).read())
            t = open(os.path.join(d, "etc/tmpfiles.d/pain-scorer.conf")).read()
            self.assertIn("/var/lib/pain-scorer 0700", t)
            self.assertIn("/run/pain-rewards 2750 pain-scorer pain-rewards", t)

    def run_inst(self, d, extra=None, inst=INST):
        env = {"PATH": os.environ["PATH"], "ROOT": d, "SKIP_APPLY": "1"}
        env.update(extra or {})
        return subprocess.run(["sh", inst], capture_output=True, text=True,
                              env=env)

    def check_refused(self, d, r, word):
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertEqual(len(r.stderr.strip().splitlines()), 1, r.stderr)
        self.assertIn(word, r.stderr)
        for p in ("etc/sysusers.d", "etc/tmpfiles.d", "etc/systemd/system"):
            q = os.path.join(d, p)
            if os.path.isdir(q) and not os.path.islink(q):
                self.assertEqual(os.listdir(q), [], p)

    def test_refuses_symlinks_in_target(self):
        if os.getuid() == 0:
            self.skipTest("never run the installer as root")
        for kind in ("target", "tmp", "dir"):
            with tempfile.TemporaryDirectory() as d, \
                    tempfile.TemporaryDirectory() as o:
                os.makedirs(os.path.join(d, "etc/tmpfiles.d"))
                os.makedirs(os.path.join(d, "etc/sysusers.d"))
                if kind == "dir":
                    os.rmdir(os.path.join(d, "etc/sysusers.d"))
                    os.symlink(o, os.path.join(d, "etc/sysusers.d"))
                else:
                    n = "pain-scorer.conf" + (".tmp" if kind == "tmp" else "")
                    os.symlink(o, os.path.join(d, "etc/sysusers.d", n))
                r = self.run_inst(d)
                self.assertEqual(r.returncode, 1, kind)
                self.assertEqual(len(r.stderr.strip().splitlines()), 1)
                self.assertIn("symlink", r.stderr)
                self.assertEqual(os.listdir(o), [], kind)
                self.assertFalse(os.path.exists(
                    os.path.join(d, "etc/tmpfiles.d/pain-scorer.conf")))

    def test_refuses_symlink_source(self):
        if os.getuid() == 0:
            self.skipTest("never run the installer as root")
        with tempfile.TemporaryDirectory() as d, \
                tempfile.TemporaryDirectory() as c:
            sc = os.path.join(c, "scorer")
            os.makedirs(sc)
            for n in os.listdir(S):
                os.symlink(os.path.join(S, n), os.path.join(sc, n))
            inst = os.path.join(c, "install-pain-scorer.sh")
            with open(INST) as f, open(inst, "w") as g:
                g.write(f.read())
            r = self.run_inst(d, inst=inst)
            self.check_refused(d, r, "symlink")

    def test_timer_copied_exact_mode(self):
        if os.getuid() == 0:
            self.skipTest("never run the installer as root")
        with tempfile.TemporaryDirectory() as d:
            r = self.run_inst(d)
            self.assertEqual(r.returncode, 0, r.stderr)
            t = os.path.join(d, "etc/systemd/system/pain-scorer.timer")
            self.assertEqual(os.stat(t).st_mode & 0o7777, 0o644)
            with open(t, "rb") as a, open(os.path.join(
                    S, "pain-scorer.timer"), "rb") as b:
                self.assertEqual(a.read(), b.read())

    def test_refuses_timer_symlinks(self):
        if os.getuid() == 0:
            self.skipTest("never run the installer as root")
        for n in ("pain-scorer.timer", "pain-scorer.timer.tmp"):
            with tempfile.TemporaryDirectory() as d, \
                    tempfile.TemporaryDirectory() as o:
                sd = os.path.join(d, "etc/systemd/system")
                os.makedirs(sd)
                os.symlink(o, os.path.join(sd, n))
                r = self.run_inst(d)
                self.assertEqual(r.returncode, 1, n)
                self.assertEqual(len(r.stderr.strip().splitlines()), 1)
                self.assertIn("symlink", r.stderr)
                self.assertEqual(os.listdir(o), [], n)
                self.assertFalse(os.path.exists(os.path.join(
                    d, "etc/tmpfiles.d/pain-scorer.conf")))

    def test_installer_never_enables(self):
        with open(INST) as f:
            t = f.read()
        self.assertNotRegex(t, r"systemctl\s+(enable|start)")

    def test_owner_check_fails_on_wrong_stat(self):
        if os.getuid() == 0:
            self.skipTest("never run the installer as root")
        with tempfile.TemporaryDirectory() as d, \
                tempfile.TemporaryDirectory() as b:
            fake = os.path.join(b, "stat")
            with open(fake, "w") as f:
                f.write("#!/bin/sh\necho claude:claude 755\n")
            os.chmod(fake, 0o755)
            env = {"PATH": b + ":" + os.environ["PATH"]}
            r = self.run_inst(d, env)
            env_run = subprocess.run(
                ["sh", INST], capture_output=True, text=True,
                env={"PATH": env["PATH"], "ROOT": d})
            self.assertEqual(env_run.returncode, 1)
            self.assertEqual(len(env_run.stderr.strip().splitlines()), 1)
            self.assertIn("claude:claude 755", env_run.stderr)
            self.assertEqual(r.returncode, 0)


if __name__ == "__main__":
    unittest.main()
