#!/usr/bin/env python3
"""open-spotcheck-card.py (#3238).
usage: python3 -I tests/pain/test_open_spotcheck_card.py"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SC = os.path.join(HERE, "..", "..", "modules", "pain", "scorer")
sys.path.insert(0, SC)
import pain_chain as C  # noqa: E402
OSC = os.path.join(SC, "open-spotcheck-card.py")

STUB = """#!/bin/sh
echo "$1" >> "%s"
cat > /dev/null
[ -f "%s" ] && exit 1
echo 4000
"""


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        d = td.name
        self.chain = os.path.join(d, "chain.log")
        self.calls = os.path.join(d, "calls")
        self.fail = os.path.join(d, "fail")
        self.stub = os.path.join(d, "board")
        open(self.stub, "w").write(STUB % (self.calls, self.fail))
        os.chmod(self.stub, 0o755)
        # a well-rated card: merged and counted, then answered
        C.append(self.chain, {"merged": 10, "reverted": 0})

    def answer(self, ans, nonce, card=3101):
        C.append(self.chain, {"kind": "spot-answer", "week": "2026-W52",
                              "card": card, "answer": ans,
                              "nonce": nonce})

    def run_it(self, board=True):
        env = {"PATH": os.environ["PATH"]}
        if board:
            env["PAIN_SPOTCHECK_BOARD_CMD"] = self.stub
        return subprocess.run([OSC, self.chain], env=env,
                              capture_output=True)

    def calls_n(self):
        if not os.path.exists(self.calls):
            return 0
        return len(open(self.calls).read().splitlines())

    def downs(self):
        return [json.loads(l)["data"] for l in C._lines(self.chain)
                if json.loads(l)["data"].get("kind") == "trust-down"]

    def test_problem_gives_one_card_and_one_line(self):
        self.answer("problem", "n1")
        self.assertEqual(self.run_it().returncode, 0)
        self.assertEqual(self.calls_n(), 1)
        ds = self.downs()
        self.assertEqual(len(ds), 1)
        self.assertEqual((ds[0]["card"], ds[0]["manager_card"]),
                         (3101, 4000))
        self.assertTrue(C.verify(self.chain)[0])

    def test_same_answer_twice_one_card(self):
        self.answer("problem", "n1")
        self.answer("problem", "n2")
        self.assertEqual(self.run_it().returncode, 0)
        self.assertEqual(self.run_it().returncode, 0)
        self.assertEqual(self.calls_n(), 1)
        self.assertEqual(len(self.downs()), 1)

    def test_ok_gives_no_card(self):
        self.answer("ok", "n1")
        self.assertEqual(self.run_it().returncode, 0)
        self.assertEqual(self.calls_n(), 0)
        self.assertEqual(self.downs(), [])

    def test_two_cards_two_cards(self):
        self.answer("problem", "n1")
        self.answer("problem", "n2", card=3102)
        self.run_it()
        self.assertEqual(self.calls_n(), 2)

    def test_board_fail_no_line_then_retry(self):
        self.answer("problem", "n1")
        open(self.fail, "w").close()
        self.assertEqual(self.run_it().returncode, 1)
        self.assertEqual(self.downs(), [])
        os.unlink(self.fail)
        self.assertEqual(self.run_it().returncode, 0)
        self.assertEqual(len(self.downs()), 1)

    def test_dry_run_writes_nothing(self):
        self.answer("problem", "n1")
        before = C._lines(self.chain)
        p = self.run_it(board=False)
        self.assertEqual(p.returncode, 0)
        self.assertIn(b"would open", p.stdout)
        self.assertEqual(C._lines(self.chain), before)

    def test_broken_chain_exit_2(self):
        self.answer("problem", "n1")
        ls = C._lines(self.chain)
        ls[0] = ls[0].replace("10", "11")
        open(self.chain, "w").write("\n".join(ls) + "\n")
        self.assertEqual(self.run_it().returncode, 2)
        self.assertEqual(self.calls_n(), 0)


if __name__ == "__main__":
    unittest.main()
