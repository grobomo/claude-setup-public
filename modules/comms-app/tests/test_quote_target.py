#!/usr/bin/env python3
"""#4524 (RCA 0144): a change request on a quoted update goes to the
update writer, not the receptionist. Replays the 2026-12-30 18:00:51
CST chat; the old answer must be flagged, a routed one must not."""
import os, sys, unittest
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, D)
import chat_threads, quote_target as q

UPD = (chat_threads.quote_tag("update", "17:57 CST") +
       "Case #4407 is with the planner (it writes the plan)")
ASK = "> " + UPD + "\nstop explaining who the planner is every time"
BAD = ("Got it, I'll leave out who the planner is. My promise only lasts "
       "in this chat, so I'm sending the change to Claude to put in my "
       "standing instructions.\nTitle: Receptionist: don't re-explain "
       "planner\nDetails: ...\nPriority: P3")
GOOD = ("Passing it on: that line comes from the automated updates, not "
        "from me.\nTitle: Updates: stop explaining the planner\nDetails: "
        "the update writer (relay_line.py) adds the gloss\nPriority: P3")
OWN = "> " + chat_threads.quote_tag("claude") + "the planner writes plans\n" \
      "stop explaining who the planner is"


class T(unittest.TestCase):
    def test_author(self):
        self.assertEqual(q.author(ASK), "update")
        self.assertEqual(q.author(OWN), "receptionist")
        self.assertEqual(q.author("no quote here"), "")

    def test_replay_bad_answer_flagged(self):
        self.assertEqual(q.misdirected(ASK, BAD), "update")

    def test_replay_routed_answer_ok(self):
        self.assertEqual(q.misdirected(ASK, GOOD), "")

    def test_own_message_may_take_it(self):
        # quoting the receptionist itself: changing its replies is right
        self.assertEqual(q.misdirected(OWN, BAD), "")

    def test_worker_quote(self):
        w = "> [claude4, 09:10 CST] done\nstop saying done so early"
        self.assertEqual(q.misdirected(w, "OK, I won't say that."), "claude4")

    def test_ask_names_author(self):
        self.assertIn("written by update", q.QUOTE_ASK.format(who="update"))

    def test_wired_into_chat(self):
        s = open(os.path.join(D, "serve-comms-app.py"), encoding="utf-8").read()
        self.assertIn("quote_target.misdirected(text, answer)", s)
        self.assertIn("quote_target.QUOTE_ASK.format(who=qwho)", s)


if __name__ == "__main__":
    unittest.main()
