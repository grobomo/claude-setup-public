#!/usr/bin/env python3
"""receive-answer.py (#3225). usage: python3 -I tests/pain/test_receive_answer.py"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SC = os.path.join(HERE, "..", "..", "modules", "pain", "scorer")
sys.path.insert(0, SC)
import pain_chain as C  # noqa: E402
RA = os.path.join(SC, "receive-answer.py")
KEY = b"test-key"


def sig(m, key=KEY):
    import hashlib, hmac
    b = json.dumps({k: m[k] for k in ("week", "card", "answer", "nonce")},
                   sort_keys=True, separators=(",", ":")).encode()
    return hmac.new(key, b, hashlib.sha256).hexdigest()


def msg(**kw):
    m = {"week": "2026-W52", "card": 3101, "answer": "ok", "nonce": "n1"}
    m.update(kw)
    m["sig"] = sig(m)
    return m


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        d = td.name
        self.chain = os.path.join(d, "chain.log")
        self.spot = os.path.join(d, "spotcheck.json")
        self.key = os.path.join(d, "key")
        open(self.key, "wb").write(KEY + b"\n")
        json.dump({"week": "2026-W52", "cards": [3101, 3102]},
                  open(self.spot, "w"))

    def run_ra(self, m, raw=None):
        text = raw if raw is not None else json.dumps(m)
        return subprocess.run([RA, self.chain, self.spot, self.key],
                              input=text.encode(), capture_output=True)

    def lines(self):
        return C._lines(self.chain)

    def refused(self, m, raw=None):
        before = self.lines()
        self.assertEqual(self.run_ra(m, raw).returncode, 1)
        self.assertEqual(self.lines(), before)

    def test_good_answer_appends_one_line(self):
        self.assertEqual(self.run_ra(msg()).returncode, 0)
        ls = self.lines()
        self.assertEqual(len(ls), 1)
        d = json.loads(ls[0])["data"]
        self.assertEqual((d["card"], d["answer"], d["nonce"]),
                         (3101, "ok", "n1"))
        self.assertTrue(C.verify(self.chain)[0])

    def test_forged_signature(self):
        m = msg()
        m["sig"] = sig(m, b"other")
        self.refused(m)
        m = msg()
        m["answer"] = "problem"  # changed after signing
        self.refused(m)

    def test_card_not_in_week(self):
        self.refused(msg(card=9999))

    def test_old_week(self):
        self.refused(msg(week="2026-W51"))

    def test_replayed_nonce(self):
        self.assertEqual(self.run_ra(msg()).returncode, 0)
        self.refused(msg(card=3102))  # same nonce, other card
        self.assertEqual(len(self.lines()), 1)

    def test_bad_answer_and_shape(self):
        self.refused(msg(answer="maybe"))
        self.refused(None, raw="not json")
        m = msg()
        m["extra"] = 1
        self.refused(m)
        self.refused(msg(card=True))

    def test_unreadable_inputs_exit_2(self):
        os.unlink(self.spot)
        self.assertEqual(self.run_ra(msg()).returncode, 2)

    def test_two_answers_chain(self):
        self.assertEqual(self.run_ra(msg()).returncode, 0)
        self.assertEqual(self.run_ra(msg(nonce="n2", answer="problem")
                                     ).returncode, 0)
        self.assertEqual(len(self.lines()), 2)
        self.assertTrue(C.verify(self.chain)[0])


if __name__ == "__main__":
    unittest.main()
