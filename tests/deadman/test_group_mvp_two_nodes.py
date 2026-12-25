#!/usr/bin/env python3
"""Group watch MVP end to end (#2806, plan wiki/plans/watch-group.md, Two-node MVP).

Two temp dirs are the nodes main and vps. The real group-beat sends over a fake
ssh that plays sshd: it runs the forced command deadman-record --from SENDER
with the target node's DEADMAN_DIR. The real deadman-check runs on main with
the file: channel. deadman-record stamps beats with the real clock, so the
check moves time with --at (real now + offset). main's own tick ping is
recorded fresh before each check, so only the group latch can fire (and a
broken STALE shows up as an extra ping alert).
"""
import glob, os, shutil, subprocess, sys, tempfile, time, unittest

DM = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "deadman")
BEAT, REC, CHECK = (os.path.join(DM, n) for n in ("group-beat", "deadman-record", "deadman-check"))
MIN = 60


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.ssh = os.path.join(self.d, "ssh")
        open(self.ssh, "w").write(
            "#!/bin/sh\nfor a; do t=$a; done\n"
            'DEADMAN_DIR=%s/$t exec python3 -I %s --from "$GROUP_SELF"\n' % (self.d, REC))
        os.chmod(self.ssh, 0o755)
        self.peers = os.path.join(self.d, "peers")
        open(self.peers, "w").write("main main 35\nvps vps 35\n")
        self.out = os.path.join(self.d, "out")

    def env(self, node, **kw):
        return dict(os.environ, GROUP_PEERS=self.peers, GROUP_SELF=node, GROUP_MAIN="main",
                    GROUP_SSH=self.ssh, GROUP_BEAT="/nonexistent", DEADMAN_DIR=os.path.join(self.d, node),
                    DEADMAN_CHANNELS="file:" + self.out, HUB_CLOCK_FILE="", DEADMAN_CLOCK_FILE="",
                    DEADMAN_PUSH_CMD="", PYTHONPATH="", **kw)

    def beat(self, node):
        r = subprocess.run([sys.executable, "-I", BEAT], env=self.env(node), capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)

    def check(self, offset_min):
        at = int(time.time()) + offset_min * MIN
        # main's own tick ping, 1 min old: fresh unless STALE is broken.
        r = subprocess.run([sys.executable, "-I", REC], input="ping ok %d\n" % (at - MIN),
                           env=self.env("main"), capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        r = subprocess.run([sys.executable, "-I", CHECK, "--at", str(at)], env=self.env("main"),
                           capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)

    def files(self, kind):
        return sorted(os.path.basename(f) for f in glob.glob(os.path.join(self.out, kind + "-*.txt")))

    def test_vps_quiet_36_min_one_alert_one_recovered(self):
        self.beat("main")
        self.beat("vps")
        self.assertTrue(os.path.exists(os.path.join(self.d, "main", "group", "vps.json")))
        self.assertTrue(os.path.exists(os.path.join(self.d, "vps", "group", "main.json")))
        self.check(1)
        self.assertEqual((self.files("alert"), self.files("recovered")), ([], []))
        self.check(36)  # vps sent nothing for 36 min
        self.assertEqual(self.files("alert"), ["alert-group-down-vps.txt"])
        self.check(37)  # still quiet: latched, no second alert
        self.assertEqual(self.files("alert"), ["alert-group-down-vps.txt"])
        self.assertEqual(len(glob.glob(os.path.join(self.out, "*"))), 1)
        self.beat("vps")
        self.check(0)
        self.check(1)
        self.assertEqual(self.files("recovered"), ["recovered-group-down-vps.txt"])
        self.assertEqual(self.files("alert"), ["alert-group-down-vps.txt"])


if __name__ == "__main__":
    unittest.main()
