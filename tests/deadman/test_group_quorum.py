#!/usr/bin/env python3
"""Tests for the group quorum in modules/deadman/deadman-check (#2816).

Nodes are temp dirs. A fake beat runs the real deadman-record --from NAME
with the line group-beat builds (its own group-view.json). Time moves via --at.
"""
import json, os, subprocess, sys, tempfile, unittest, glob

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.join(HERE, "..", "..", "modules", "deadman")
CHECK, RECORD = os.path.join(MOD, "deadman-check"), os.path.join(MOD, "deadman-record")
T0 = 1700000000


class Group:
    def __init__(self, names, quorum):
        self.tmp = tempfile.TemporaryDirectory()
        self.root, self.names, self.quorum, self.t = self.tmp.name, list(names), quorum, T0
        self.peers = os.path.join(self.root, "peers")
        open(self.peers, "w").write("".join("%s ssh-%s 5\n" % (n, n) for n in names))

    def dir(self, n):
        return os.path.join(self.root, n)

    def beat(self, src, to):
        """What group-beat + deadman-record do; the receive time is set to now (--at)."""
        try:
            late = json.load(open(os.path.join(self.dir(src), "group-view.json")))["late"]
        except OSError:
            late = []
        line = "beat %d late=%s\n" % (self.t, ",".join(late)) if self.quorum else "beat %d\n" % self.t
        for n in to:
            e = dict(os.environ, DEADMAN_DIR=self.dir(n))
            r = subprocess.run(["python3", "-I", RECORD, "--from", src], input=line, env=e, capture_output=True, text=True)
            assert r.returncode == 0, r.stderr
            f = os.path.join(self.dir(n), "group", src + ".json")
            v = json.load(open(f)); v["at"] = self.t; json.dump(v, open(f, "w"))

    def run(self, n):
        e = dict(os.environ, DEADMAN_DIR=self.dir(n), GROUP_PEERS=self.peers, GROUP_SELF=n,
                 DEADMAN_CHANNELS="file:" + os.path.join(self.root, "out-" + n), HUB_CLOCK_FILE="",
                 DEADMAN_CLOCK_FILE="", GROUP_BEAT="/nonexistent", GROUP_QUORUM="1" if self.quorum else "")
        r = subprocess.run(["python3", "-I", CHECK, "--at", str(self.t)], env=e, capture_output=True, text=True, timeout=60)
        assert r.returncode == 0, r.stderr

    def alerts(self):
        out = {}
        for n in self.names:
            got = sorted(os.path.basename(f) for f in glob.glob(os.path.join(self.root, "out-" + n, "alert-*.txt")))
            if got:
                out[n] = got
        return out

    def step(self, links, check, mins=3):
        """Advance; links = {src: [dst...]} beats that get through; then each node in check runs."""
        self.t += mins * 60
        for src, to in links.items():
            self.beat(src, to)
        for n in check:
            self.run(n)


def full(names, alive):
    return {s: [d for d in names if d != s] for s in alive}


class T(unittest.TestCase):
    def group(self, names="abc", quorum=True):
        p = Group(names, quorum); self.addCleanup(p.tmp.cleanup)
        for _ in range(2):
            p.step(full(names, names), names)
        return p

    def broken_a(self, p):
        """a's network is down: nothing reaches a, a reaches nobody; b and c are fine."""
        for _ in range(4):
            p.step({"b": ["c"], "c": ["b"]}, "abc")

    def test_one_node_broken_network_raises_no_false_alert(self):
        p = self.group()
        self.broken_a(p)
        # a sees b and c late but nobody agrees: a sends nothing. b and c agree a is
        # unreachable: one true alert, from b (first live node in file order).
        self.assertEqual(p.alerts(), {"b": ["alert-group-down-a.txt"]})

    def test_two_nodes_agree_one_alert(self):
        p = self.group()
        for _ in range(4):
            p.step(full("abc", "ac"), "ac")  # b is down
        self.assertEqual(p.alerts(), {"a": ["alert-group-down-b.txt"]})

    def test_quorum_off_behaves_as_before(self):
        p = self.group(quorum=False)
        self.broken_a(p)  # the old false alarms: a alerts on b and c, b alerts on a
        self.assertEqual(p.alerts(), {"a": ["alert-group-down-b.txt", "alert-group-down-c.txt"], "b": ["alert-group-down-a.txt"]})

    def test_two_nodes_ignore_quorum(self):
        p = self.group(names="ab")
        for _ in range(4):
            p.step({}, "a")  # b is quiet; a alone decides, as today
        self.assertEqual(p.alerts(), {"a": ["alert-group-down-b.txt"]})

    def test_record_refuses_bad_late_list(self):
        d = tempfile.mkdtemp(dir=tempfile.gettempdir()); self.addCleanup(__import__("shutil").rmtree, d)
        e = dict(os.environ, DEADMAN_DIR=d)
        for line, rc in (("beat 5 late=b,c", 0), ("beat 5 late=", 0), ("beat 5 late=B", 2), ("beat 5 x=b", 2), ("beat 5 late=b,", 2)):
            r = subprocess.run(["python3", "-I", RECORD, "--from", "a"], input=line + "\n", env=e, capture_output=True, text=True)
            self.assertEqual(r.returncode, rc, line)
        self.assertEqual(json.load(open(os.path.join(d, "group", "a.json")))["late"], [])


if __name__ == "__main__":
    unittest.main()
