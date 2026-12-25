#!/usr/bin/env python3
"""Group watch drill: a dead checker is seen through its missing beat (#2821, choke-points entry 9).

Four temp dirs: main (listed first, beats with its tick ping, never checks) and the
nodes a, b, c, each with its own deadman dir and its own file: channel. The real
deadman-check runs as node a, b or c with --at (fake minutes). deadman-record stamps
a beat with the real clock, so a beat that "arrived" at fake minute M is written
straight into the receiver's group/NAME.json with at = fake time (same file shape as
deadman-record writes). The send path itself is tested in test_group_mvp_two_nodes.py.
"""
import glob, json, os, shutil, subprocess, sys, tempfile, time, unittest

DM = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "deadman")
REC, CHECK = (os.path.join(DM, n) for n in ("deadman-record", "deadman-check"))
MIN = 60
NODES = ("a", "b", "c")


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.peers = os.path.join(self.d, "peers")
        open(self.peers, "w").write("main main 35\na a 35\nb b 35\nc c 35\n")
        self.t0 = int(time.time())

    def env(self, node):
        return dict(os.environ, GROUP_PEERS=self.peers, GROUP_SELF=node, GROUP_MAIN="main",
                    GROUP_BEAT="/nonexistent", DEADMAN_DIR=os.path.join(self.d, node),
                    DEADMAN_CHANNELS="file:" + os.path.join(self.d, node, "out"),
                    HUB_CLOCK_FILE="", DEADMAN_CLOCK_FILE="", DEADMAN_PUSH_CMD="", PYTHONPATH="")

    def beat(self, sender, minute):
        """sender's beat reaches every other node at fake minute `minute`."""
        at = self.t0 + minute * MIN
        for n in NODES:
            if n == sender:
                continue
            p = os.path.join(self.d, n, "group")
            os.makedirs(p, exist_ok=True)
            with open(os.path.join(p, sender + ".json"), "w") as f:
                json.dump({"from_at": at, "at": at}, f)

    def check(self, node, minute):
        at = self.t0 + minute * MIN
        # main's tick ping, 1 min old: fresh, so only the group latch can fire.
        r = subprocess.run([sys.executable, "-I", REC], input="ping ok %d\n" % (at - MIN),
                           env=self.env(node), capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        r = subprocess.run([sys.executable, "-I", CHECK, "--at", str(at)], env=self.env(node),
                           capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)

    def files(self, kind=""):
        """{node: [file names]} of sent messages, only nodes that sent something."""
        out = {}
        for n in NODES:
            f = sorted(os.path.basename(x) for x in glob.glob(os.path.join(self.d, n, "out", kind + "*.txt")))
            if f:
                out[n] = f
        return out

    def tick(self, live, checkers, minute):
        for n in live:
            self.beat(n, minute)
        for n in checkers:
            self.check(n, minute)

    def test_dead_beat_seen_by_one_peer_then_dead_checker_seen_by_none(self):
        # Everyone beats at minute 0; c then goes quiet while a and b keep beating and checking.
        self.tick(NODES, ("a", "b"), 0)
        for m in (10, 20, 30, 34):
            self.tick(("a", "b"), ("a", "b"), m)
        self.assertEqual(self.files(), {})
        self.tick(("a", "b"), ("a", "b"), 36)  # c silent for 36 min
        self.assertEqual(self.files("alert"), {"a": ["alert-group-down-c.txt"]})
        self.tick(("a", "b"), ("a", "b"), 37)  # latched: no second alert, b stays silent
        self.assertEqual(self.files(), {"a": ["alert-group-down-c.txt"]})
        # c beats again: one recovered, from the same node that alerted.
        self.tick(("a", "b", "c"), ("a", "b"), 38)
        self.tick(("a", "b", "c"), ("a", "b"), 39)
        self.assertEqual(self.files("recovered"), {"a": ["recovered-group-down-c.txt"]})
        self.assertEqual(self.files("alert"), {"a": ["alert-group-down-c.txt"]})
        self.assertEqual(len(glob.glob(os.path.join(self.d, "*", "out", "*"))), 2)
        # a's checker stops (a still beats, b and c check): nobody alerts about b or a.
        before = self.files()
        for m in range(45, 100, 10):
            self.tick(NODES, ("b", "c"), m)
        self.assertEqual(self.files(), before)
        self.assertFalse(glob.glob(os.path.join(self.d, "*", "out", "*group-down-b*")))


if __name__ == "__main__":
    unittest.main()
