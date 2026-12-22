#!/usr/bin/env python3
"""Pain flood: grouping, storm, inhibition on the hub stub (#1794, E2).
usage: python3 -I tests/pain/test_flood.py
"""
import json, os, sys, unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _stub  # noqa: E402
import diagnose, responder, storm  # noqa: E402
os.environ.setdefault("HUB_AGENT_TOKEN", "pain.responder")  # test hub token (#1992)

CAT = json.load(open(os.path.join(_stub.PAIN, "catalog.json")))
# spelled out, not read back from the catalog
GROUPABLE, GROUP_OWNER = "state_mismatch", "sync"


class Flood(_stub.StubCase):
    def sig(self, i, kind=GROUPABLE, fp=None, source="sync.check"):
        return {"kind": kind, "text": "x", "source": source, "subject": "card %d" % i, "fingerprint": fp or "fp-%d" % i}

    def post(self, s):
        st, case, how = storm.post(self.call, s, CAT)
        self.assertEqual(st, 201)
        return how

    def to_diagnosing(self, c):
        path = ["open", "runbook", "verifying", "diagnosing"]
        for was, now in zip(path[path.index(c["state"]):], path[path.index(c["state"]) + 1:]):
            self.call("POST", "/cases/%s/state" % c["id"], {"state": now, "expect": was})

    def escalate_all(self, say):
        mute = storm.mute_fn(self.call, CAT)
        got = []
        for c in self.cases():
            self.to_diagnosing(c)
            c = [x for x in self.cases() if x["id"] == c["id"]][0]
            got.append(diagnose.process(self.call, c, CAT, sensor_dir=self.tmp, cmd=["false"], say=say, tz="UTC",
                                        poll=0.01, mute=mute))
        return got

    def test_shape_1_same_fingerprint_100_signals_one_case(self):
        hows = [self.post(self.sig(i, fp="same")) for i in range(100)]
        self.assertEqual(hows.count("new"), 1)
        cs = self.cases()
        self.assertEqual((len(cs), cs[0]["signal_count"]), (1, 100))

    def test_shape_2_100_subjects_one_groupable_kind_one_case(self):
        hows = [self.post(self.sig(i)) for i in range(100)]
        self.assertEqual(hows[1:], ["group"] * 99)
        cs = self.cases()
        self.assertEqual(len(cs), 1)
        self.assertEqual((cs[0]["signal_count"], len(cs[0]["subjects"])), (100, 100))

    def test_group_needs_same_owner_family_and_a_groupable_kind(self):
        self.post(self.sig(1))
        c = self.cases()[0]
        self.call("POST", "/cases/%s/state" % c["id"], {"state": "open", "expect": "open", "owner": "manager"})
        self.assertEqual(self.post(self.sig(2)), "new")  # owner differs from the kind's owner
        self.assertEqual(self.post(self.sig(3, source="other.check")), "new")  # other source family
        self.assertEqual(self.post(self.sig(4, kind="cursor_stuck")), "new")  # kind not groupable
        self.assertEqual(self.post(self.sig(5, kind="cursor_stuck")), "new")
        self.assertEqual(len(self.cases()), 5)

    def test_shape_3_storm_attaches_after_threshold_and_ends_with_one_message(self):
        n = CAT["storm"]["threshold"]
        hows = [self.post(self.sig(i, kind="k%d" % i)) for i in range(n + 7)]
        self.assertEqual(hows, ["new"] * (n + 1) + ["storm"] * 6)  # more than 5 cases, then the 7th goes to the storm
        cs = self.cases()
        self.assertEqual(len(cs), n + 2)  # 6 cases + 1 storm case
        s = [c for c in cs if c["kind"] == "storm"][0]
        self.assertEqual(s["signal_count"], 6)
        # each case ran its runbook once
        rb, log = os.path.join(self.tmp, "rb"), os.path.join(self.tmp, "runs.log")
        os.mkdir(rb)
        for name in CAT["runbooks"]:
            with open(os.path.join(rb, name), "w") as f:
                f.write('#!/bin/sh\necho "$1" >> "%s"\n' % log)
            os.chmod(os.path.join(rb, name), 0o755)
        responder.Responder(self.sock, runbook_dir=rb).scan()
        with open(log) as f:
            runs = f.read().split()
        self.assertEqual(sorted(runs), sorted(c["id"] for c in cs))
        said = []
        got = self.escalate_all(said.append)
        self.assertEqual(sorted(got), ["escalated-sent"] + ["muted"] * (n + 1))
        self.assertEqual(len(said), 1)  # the parent only

    def test_inhibition_hub_down_mutes_escalation_only(self):
        rb_dir = self.tmp
        self.post(self.sig(1, kind="k1"))
        self.post(self.sig(2, kind="hub_down", source="hub.deadman"))
        cs = self.cases()
        self.assertEqual(len(cs), 2)  # cases still open
        said = []
        got = dict(zip([c["kind"] for c in cs], self.escalate_all(said.append)))
        self.assertEqual((got["k1"], got["hub_down"]), ("muted", "escalated-sent"))  # hub_down itself is told
        self.assertEqual(len(said), 1)
        self.assertEqual([c["state"] for c in self.cases() if c["kind"] == "k1"], ["diagnosing"])  # checked, not lost
        hd = [c for c in self.cases() if c["kind"] == "hub_down"][0]
        self.call("POST", "/cases/%s/close" % hd["id"], {})
        k1 = [c for c in self.cases() if c["kind"] == "k1"][0]
        r = diagnose.process(self.call, k1, CAT, sensor_dir=rb_dir, cmd=["false"], say=said.append, tz="UTC",
                             poll=0.01, mute=storm.mute_fn(self.call, CAT))
        self.assertEqual(r, "escalated-sent")  # unmuted when hub_down closes


if __name__ == "__main__":
    unittest.main()
