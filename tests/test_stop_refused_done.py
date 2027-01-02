#!/usr/bin/env python3
"""#2076: the Stop hook shows a done flag row only when the router saved a
claim-gate refusal in it, and shows it once."""
import importlib.util, json, os, shutil, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "modules", "claude", "continuous-work", "keep-working-on-stop.py")


def load():
    spec = importlib.util.spec_from_file_location("kwos", SRC)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        os.environ["STATE_DIR"] = self.d
        os.environ["ROUTE_FLAGS"] = os.path.join(self.d, "flags.jsonl")
        self.m = load()

    def put(self, *rows):
        with open(os.environ["ROUTE_FLAGS"], "w") as f:
            for r in rows:
                f.write(json.dumps(r) + "\n")

    def row(self, card, kind="done", **kw):
        return dict({"t": int(time.time()), "card": card, "worker": "claude6",
                     "kind": kind, "text": "DONE ALREADY: x", "full": "DONE ALREADY: x"}, **kw)

    def test_refused_done_shown_once(self):
        self.put(self.row(7, refused="no evidence"))
        self.assertEqual([r["card"] for r in self.m.new_flags()], [7])
        self.assertEqual(self.m.new_flags(), [])

    def test_passed_done_hidden(self):
        self.put(self.row(8))
        self.assertEqual(self.m.new_flags(), [])

    def test_plain_flag_still_shown(self):
        self.put(self.row(9, kind="flag"), self.row(10), self.row(11, refused="bad"))
        self.assertEqual([r["card"] for r in self.m.new_flags()], [9, 11])

    def test_answer_row_marked_seen_not_shown(self):
        self.put(self.row(12, kind="answer"), self.row(13, kind="flag"))
        self.assertEqual([r["card"] for r in self.m.new_flags()], [13])
        self.assertEqual(self.m.new_flags(), [])

    def test_answer_settles_earlier_flag_same_card(self):
        # #3464: flag 7 then answer 7 -> hidden; flag 8 (no answer) shown;
        # answer 9 then flag 9 -> the later flag is new, shown
        self.put(self.row(7, kind="flag"), self.row(8, kind="flag"),
                 self.row(9, kind="answer"), self.row(7, kind="answer"),
                 self.row(9, kind="flag"))
        self.assertEqual([r["card"] for r in self.m.new_flags()], [8, 9])

    def test_answer_settles_refused_done_same_card(self):
        # #4584: refused done 7 (int) then answer "7" (str) -> hidden;
        # answer 8 then refused done 8 -> the later row is new, shown
        self.put(self.row(7, refused="no evidence"),
                 self.row("7", kind="answer"),
                 self.row(8, kind="answer"),
                 self.row(8, refused="bad"))
        self.assertEqual([r["card"] for r in self.m.new_flags()], [8])

    def test_stale_refused_done_listed_again(self):
        # #4685: an old refused done with no answer is listed even after the
        # one-time view; a settled one and a young one are not
        old = int(time.time()) - 3600
        self.put(self.row(1, refused="bad", t=old), self.row(2, refused="bad", t=old),
                 self.row(2, kind="rechecked", t=old + 5),
                 self.row(3, refused="bad"), self.row(4, refused="bad", t=old),
                 self.row(4, kind="answer", t=old + 5))
        self.m.new_flags()  # shown once
        self.assertEqual([r["card"] for r in self.m.stale_refused_done(None)], [1])
        self.assertEqual([r["card"] for r in self.m.stale_refused_done("s1")], [1])
        self.assertEqual(self.m.stale_refused_done("s1"), [])  # once per session
        self.assertEqual([r["card"] for r in self.m.stale_refused_done("s2")], [1])


if __name__ == "__main__":
    unittest.main()
