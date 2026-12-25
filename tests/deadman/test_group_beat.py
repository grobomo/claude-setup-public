#!/usr/bin/env python3
"""group-beat + deadman-record beat (#1728, card #2791). A fake ssh plays sshd:
it runs deadman-record --from SELF with that target's own DEADMAN_DIR."""
import json, os, shutil, stat, subprocess, sys, tempfile, unittest

DM = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "deadman")
BEAT, REC = os.path.join(DM, "group-beat"), os.path.join(DM, "deadman-record")

class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.ssh = os.path.join(self.d, "ssh")
        open(self.ssh, "w").write(
            "#!/bin/sh\nfor a; do t=$a; done\ncase $t in dead*) exit 255;; esac\n"
            'DEADMAN_DIR=%s/$t exec python3 -I %s --from "$GROUP_SELF"\n' % (self.d, REC))
        os.chmod(self.ssh, 0o755)
        self.peers = os.path.join(self.d, "peers")
        open(self.peers, "w").write("# c\na t-a 20\nb t-b 20\nc t-c 20\n")

    def beat(self, **kw):
        env = dict(os.environ, GROUP_PEERS=self.peers, GROUP_SELF="a", GROUP_SSH=self.ssh, **kw)
        return subprocess.run([sys.executable, "-I", BEAT], env=env, capture_output=True, text=True)

    def f(self, t, n):
        return os.path.join(self.d, t, "group", n + ".json")

    def test_two_peers_land(self):
        r = self.beat()
        self.assertEqual(r.returncode, 0, r.stderr)
        for t in ("t-b", "t-c"):
            j = json.load(open(self.f(t, "a")))
            self.assertTrue(j["from_at"] > 0 and j["at"] > 0)
        self.assertFalse(os.path.exists(os.path.join(self.d, "t-a")))

    def test_failed_peer_does_not_stop_other(self):
        open(self.peers, "w").write("a t-a 1\nb dead-b 1\nc t-c 1\n")
        r = self.beat()
        self.assertEqual(r.returncode, 1)
        self.assertEqual(r.stderr.count("\n"), 1)
        self.assertTrue(os.path.exists(self.f("t-c", "a")))

    def test_no_peers_file(self):
        os.unlink(self.peers)
        self.assertEqual(self.beat().returncode, 0)

    def rec(self, line, *args):
        env = dict(os.environ, DEADMAN_DIR=self.d)
        return subprocess.run([sys.executable, "-I", REC, *args], input=line, env=env, capture_output=True, text=True)

    def test_bad_input_writes_nothing(self):
        for line, a in (("beat x\n", ("--from", "a")), ("beat 5 6\n", ("--from", "a")),
                        ("beat 5\n", ()), ("beat 5\n", ("--from", "../x")), ("beat 5\n", ("--from", "A")),
                        ("junk\n", ("--from", "a"))):
            r = self.rec(line, *a)
            self.assertEqual(r.returncode, 2, (line, a))
        self.assertFalse(os.path.exists(os.path.join(self.d, "group")))

    def test_from_not_on_stdin_and_vps_ok(self):
        self.assertEqual(self.rec("vps-ok 7\n").returncode, 0)
        self.assertEqual(self.rec("beat 5 from=b\n", "--from", "a").returncode, 2)


if __name__ == "__main__":
    unittest.main()
