#!/usr/bin/env python3
"""Tests for the group watch in modules/deadman/deadman-check (#2793).

Three nodes a, b, c plus the main host, each node a temp dir. A fake "ssh" is a
function that writes group/NAME.json (what deadman-record --from does, #2791) into the
other nodes' dirs. Time moves only through --at. Channels are file channels.
"""
import json, os, subprocess, sys, tempfile, unittest, glob

CHECK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "deadman", "deadman-check")
T0 = 1700000000
MIN = 60


class Group:
    def __init__(self, names=("a", "b", "c"), peers=None, grace=5):
        self.tmp = tempfile.TemporaryDirectory()
        self.names = list(names)
        self.root = self.tmp.name
        self.peers = os.path.join(self.root, "peers")
        lines = peers or ["%s ssh-%s %d" % (n, n, grace) for n in names]
        open(self.peers, "w").write("\n".join(lines) + "\n")
        self.t = T0

    def dir(self, n):
        return os.path.join(self.root, n)

    def beat(self, src, to=None):
        """src beats to every other node (or `to`): the fake ssh + deadman-record."""
        for n in (to or [x for x in self.names if x != src]):
            os.makedirs(os.path.join(self.dir(n), "group"), exist_ok=True)
            json.dump({"from_at": self.t, "at": self.t}, open(os.path.join(self.dir(n), "group", src + ".json"), "w"))

    def ping(self, n, failed=False):
        os.makedirs(self.dir(n), exist_ok=True)
        json.dump({"at": self.t, "state": "fail" if failed else "ok", "failed": failed}, open(os.path.join(self.dir(n), "ping.json"), "w"))

    def run(self, n, *args, **env):
        e = dict(os.environ, DEADMAN_DIR=self.dir(n), GROUP_PEERS=self.peers, GROUP_SELF=n, DEADMAN_CHANNELS="file:" + os.path.join(self.root, "out-" + n), HUB_CLOCK_FILE="", DEADMAN_CLOCK_FILE="", PYTHONPATH="", **dict({"GROUP_BEAT": "/nonexistent"}, **env))
        return subprocess.run(["python3", "-I", CHECK, "--at", str(self.t)] + list(args), env=e, capture_output=True, text=True, timeout=60)

    def out(self, n, kind):
        return sorted(os.path.basename(f) for f in glob.glob(os.path.join(self.root, "out-" + n, kind + "-*.txt")))

    def all_out(self, kind):
        return {n: self.out(n, kind) for n in self.names if self.out(n, kind)}

    def minute(self, count=1, alive=(), check=None, step=1):
        """Advance count steps of `step` minutes; `alive` nodes beat and every node in `check` runs its check each minute."""
        for _ in range(count):
            self.t += MIN * step
            for n in alive:
                self.beat(n)
            for n in (check or alive):
                r = self.run(n)
                assert r.returncode == 0, (n, r.stderr)


class T(unittest.TestCase):
    def group(self, **kw):
        p = Group(**kw); self.addCleanup(p.tmp.cleanup)
        return p

    def test_all_beat_nothing_alerts(self):
        p = self.group()
        p.minute(6, alive="abc", step=5)
        self.assertEqual((p.all_out("alert"), p.all_out("recovered")), ({}, {}))

    def test_b_stops_only_a_alerts_once_then_one_recovered(self):
        p = self.group()
        p.minute(2, alive="abc", step=5)
        p.minute(1, alive="ac", step=4)      # b quiet 4 min: inside the 5 min grace
        self.assertEqual(p.all_out("alert"), {})
        p.minute(3, alive="ac", step=3)     # past the grace
        self.assertEqual(p.all_out("alert"), {"a": ["alert-group-down-b.txt"]})
        p.minute(1, alive="abc")
        self.assertEqual(p.all_out("recovered"), {"a": ["recovered-group-down-b.txt"]})
        p.minute(1, alive="abc", step=5)
        self.assertEqual((len(p.out("a", "alert")), len(p.out("a", "recovered"))), (1, 1))
        self.assertEqual(p.all_out("alert").keys(), {"a"})

    def test_a_stops_b_alerts(self):
        p = self.group()
        p.minute(2, alive="abc", step=5)
        p.minute(3, alive="bc", step=3)
        self.assertEqual(p.all_out("alert"), {"b": ["alert-group-down-a.txt"]})

    def test_never_beaten_peer_is_no_outage_and_not_alerter(self):
        p = self.group()
        p.minute(6, alive="ab", step=5)     # c never beats
        self.assertEqual(p.all_out("alert"), {})
        p.minute(3, alive="b", step=3)      # a stops; c is silent: b alerts (c never counts as alive)
        self.assertEqual(p.all_out("alert"), {"b": ["alert-group-down-a.txt"]})

    def test_each_peer_has_own_key_and_latch(self):
        p = self.group(names=("a", "b", "c", "d"))
        p.minute(2, alive="abcd", step=5)
        p.minute(3, alive="ad", step=3)     # b and c stop
        self.assertEqual(sorted(p.out("a", "alert")), ["alert-group-down-b.txt", "alert-group-down-c.txt"])
        p.minute(1, alive="abd")     # only b returns
        self.assertEqual(p.out("a", "recovered"), ["recovered-group-down-b.txt"])

    def test_main_down_gives_one_alert(self):
        # file order: a b c main. The ping lands on a (the VPS node) only.
        p = self.group(peers=["a ssh-a 5", "b ssh-b 5", "c ssh-c 5", "main ssh-m 35"])
        for _ in range(3):
            p.t += 5 * MIN
            p.ping("a"); p.beat("a"); p.beat("b"); p.beat("c")
            for n in "abc":
                p.run(n)
        for _ in range(8):          # main stops pinging
            p.t += 10 * MIN
            p.beat("a"); p.beat("b"); p.beat("c")
            for n in "abc":
                p.run(n)
        got = p.all_out("alert")
        self.assertEqual(len(got), 1, got)
        self.assertEqual(sum(len(v) for v in got.values()), 1)

    def test_main_never_takes_alerter_role_first_in_file(self):
        p = self.group(peers=["main ssh-m 35", "a ssh-a 5", "b ssh-b 5"], names=("a", "b"))
        for _ in range(3):
            p.t += 5 * MIN; p.ping("a"); p.beat("b"); p.run("a")
        for _ in range(3):
            p.t += 5 * MIN; p.ping("a"); p.run("a")
        self.assertEqual(p.out("a", "alert"), ["alert-group-down-b.txt"])

    def test_status_lines(self):
        p = self.group()
        p.beat("b"); p.t += 7 * MIN; p.beat("a", to=["c"])
        r = p.run("c", "--status")
        self.assertEqual(r.returncode, 0)
        self.assertEqual(r.stdout.split("\n")[:3], ["a 0 ok", "b 7 late", "c - never"])
        self.assertEqual(p.all_out("alert"), {})  # --status sends and records nothing

    def test_group_beat_missing_is_skipped_and_present_is_run(self):
        p = self.group()
        self.assertEqual(p.run("a").returncode, 0)  # GROUP_BEAT=/nonexistent
        mark = os.path.join(p.root, "ran")
        exe = os.path.join(p.root, "fake-beat")
        open(exe, "w").write("#!/bin/sh\ntouch %s\nexit 1\n" % mark); os.chmod(exe, 0o755)
        self.assertEqual(p.run("a", GROUP_BEAT=exe).returncode, 0)  # a failing group-beat never fails the check
        self.assertTrue(os.path.exists(mark))

    def test_no_peers_file_changes_nothing(self):
        p = self.group()
        os.remove(p.peers)
        r = p.run("a")
        self.assertEqual((r.returncode, p.all_out("alert")), (0, {}))
        self.assertFalse(os.path.exists(os.path.join(p.dir("a"), "group-state")))


if __name__ == "__main__":
    unittest.main()
