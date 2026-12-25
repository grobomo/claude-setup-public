"""Tests for modules/phase5/planner_tick.py (#2166).
Run: python3 -I tests/phase5/test_planner_tick.py
Env PLANNER_TICK_PATH / PLANNER_SHADOW_PATH point at mutant copies (tools/run-mutation)."""
import importlib.util
import os
import shutil
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
PH = os.path.join(ROOT, "modules", "phase5")
P = os.environ.get("PLANNER_TICK_PATH", os.path.join(PH, "planner_tick.py"))
spec = importlib.util.spec_from_file_location("planner_tick", P)
pt = importlib.util.module_from_spec(spec)
pt.__dict__["__file__"] = os.path.join(PH, "planner_tick.py")  # mutant copy: siblings from the repo
spec.loader.exec_module(pt)
if os.environ.get("PLANNER_SHADOW_PATH"):  # mutant of planner_shadow
    s2 = importlib.util.spec_from_file_location("planner_shadow", os.environ["PLANNER_SHADOW_PATH"])
    m2 = importlib.util.module_from_spec(s2)
    m2.__dict__["__file__"] = os.path.join(PH, "planner_shadow.py")
    s2.loader.exec_module(m2)
    pt.shadow = m2

NOW = int(time.time())


class FakeHub:
    def __init__(self):
        self.by_key, self.writes = {}, []

    def post(self, path, body, key=None):
        self.writes.append(path)
        if key in self.by_key:
            return 200, self.by_key[key]
        self.by_key[key] = {"path": path, "body": body}
        return 201, self.by_key[key]


class FakeBoard:
    """Read-only: filed() works, any other attribute (a write) fails the test."""
    def __init__(self, cards):
        self.cards = cards

    def filed(self):
        return self.cards

    def __getattr__(self, name):
        raise AssertionError("board write attempted: " + name)


def card(title, age=60):
    return {"title": title, "created": NOW - age}


class Tick(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        os.makedirs(os.path.join(self.d, "cutover"))
        self.hub = FakeHub()

    def switch(self, word):
        with open(os.path.join(self.d, "cutover", "builds"), "w") as f:
            f.write(word + "\n")

    def run_tick(self, board, would):
        return pt.tick(self.hub, board, would, NOW, self.d)

    def test_old_switch_no_writes(self):
        self.switch("old")
        self.assertEqual(self.run_tick(FakeBoard([card("A")]), ["B"]), [])
        self.assertEqual(self.hub.writes, [])

    def test_unset_switch_is_old(self):
        self.assertEqual(self.run_tick(FakeBoard([card("A")]), ["B"]), [])
        self.assertEqual(self.hub.writes, [])

    def test_extra_missing_match(self):
        self.switch("shadow")
        rows = self.run_tick(FakeBoard([card("#101 Fix the thing"), card("Old only")]),
                             ["fix  THE thing", "New only"])
        cls = {r["key"]: r["class"] for r in rows}
        self.assertEqual(cls["plan:fix the thing"], "match")
        self.assertEqual(cls["plan:old only"], "missing")
        self.assertEqual(cls["plan:new only"], "extra")
        self.assertEqual(len(self.hub.by_key), 3)
        self.assertTrue(all(k.startswith("shadow-planner-") for k in self.hub.by_key))

    def test_number_does_not_matter(self):
        self.switch("shadow")
        rows = self.run_tick(FakeBoard([card("#5 Same title")]), ["#9 Same title"])
        self.assertEqual([r["class"] for r in rows], ["match"])

    def test_repeat_adds_no_duplicates(self):
        self.switch("shadow")
        b = FakeBoard([card("A")])
        self.run_tick(b, ["B"])
        n = len(self.hub.by_key)
        self.run_tick(b, ["B"])
        self.assertEqual(len(self.hub.by_key), n)
        self.assertEqual(n, 2)

    def test_old_cards_outside_window_ignored(self):
        self.switch("shadow")
        rows = self.run_tick(FakeBoard([card("Ancient", age=3 * 86400)]), [])
        self.assertEqual(rows, [])

    def test_only_journal_writes(self):
        self.switch("shadow")
        self.run_tick(FakeBoard([card("A")]), ["B"])
        self.assertEqual(set(self.hub.writes), {"/journal"})

    def test_bad_brief_is_noop(self):
        self.switch("shadow")
        bad = os.path.join(self.d, "r.json")
        with open(bad, "w") as f:
            f.write('{"role": "builder"}')
        self.assertEqual(pt.tick(self.hub, FakeBoard([]), ["B"], NOW, self.d, role=bad), [])
        self.assertEqual(self.hub.writes, [])

    def test_real_brief_ok(self):
        self.assertTrue(pt.brief_ok())

    def test_hub_refusal_raises(self):
        self.switch("shadow")
        self.hub.post = lambda *a, **k: (500, {})
        with self.assertRaises(RuntimeError):
            self.run_tick(FakeBoard([]), ["B"])


class MainSkips(unittest.TestCase):
    """main(): a missing, stale or unreadable would-file is one invalid row a day (#3075)."""
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        os.makedirs(os.path.join(self.d, "cutover"))
        with open(os.path.join(self.d, "cutover", "builds"), "w") as f:
            f.write("shadow\n")
        self.hub = FakeHub()
        self.wf = os.path.join(self.d, "would.json")
        self.env = {"PLANNER_FILED_CMD": "/bin/true", "PLANNER_WOULD_FILE": self.wf,
                    "HUB_SOCKET": "x", "CUTOVER_STATE_DIR": self.d}
        self.saved = dict(os.environ)
        os.environ.update(self.env)
        self.addCleanup(lambda: (os.environ.clear(), os.environ.update(self.saved)))
        self.orig = pt._load
        pt._load = self.fake_load
        self.addCleanup(setattr, pt, "_load", self.orig)
        pt.cutover.state_dir = lambda: self.d

    def fake_load(self, name, *parts):
        m = self.orig(name, *parts)
        if name == "replies_live":
            m.HubClient = lambda sock: self.hub
        return m

    def call(self):
        import contextlib
        import io
        err = io.StringIO()
        with contextlib.redirect_stderr(err), contextlib.redirect_stdout(io.StringIO()):
            rc = pt.main()
        return rc, err.getvalue()

    def test_no_file_one_row_a_day(self):
        rc, err = self.call()
        self.assertEqual(rc, 0)
        self.assertIn("would-file missing", err)
        self.assertEqual(len(self.hub.by_key), 1)
        row = list(self.hub.by_key.values())[0]
        self.assertEqual(list(self.hub.by_key)[0], "shadow-planner-skip-" + time.strftime("%Y%m%d", time.gmtime()))
        self.assertEqual(row["path"], "/journal")
        self.assertIn("plan-input-missing:would-file", str(row["body"]))
        self.call()
        self.assertEqual(len(self.hub.by_key), 1)

    def test_old_file_invalid_row(self):
        with open(self.wf, "w") as f:
            f.write("[]")
        old = time.time() - 3 * 3600
        os.utime(self.wf, (old, old))
        rc, err = self.call()
        self.assertIn("old", err)
        self.assertEqual(len(self.hub.by_key), 1)

    def test_fresh_file_normal(self):
        with open(self.wf, "w") as f:
            f.write('["B"]')
        pt.CmdBoard = lambda cmd: FakeBoard([card("A")])
        rc, err = self.call()
        self.assertEqual(rc, 0)
        self.assertEqual(err, "")
        self.assertEqual(len(self.hub.by_key), 2)
        self.assertFalse(any(k.startswith("shadow-planner-skip") for k in self.hub.by_key))


if __name__ == "__main__":
    unittest.main()
