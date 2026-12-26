#!/usr/bin/env python3
"""write-spotcheck.py (#3211). usage: python3 -I tests/pain/test_write_spotcheck.py"""
import importlib.util, io, json, os, random, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.environ.get("WRITE_SPOTCHECK_PY") or os.path.join(
    HERE, "..", "..", "modules", "pain", "scorer", "write-spotcheck.py")
spec = importlib.util.spec_from_file_location("write_spotcheck", TOOL)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

CARDS = [{"number": i, "size": i,
          "merged_at": "2026-12-%02dT12:00:00Z" % (14 + i % 6)}
         for i in range(1, 11)]
CARDS.append({"number": 99, "size": 5, "merged_at": "2026-12-22T01:00:00Z"})


def week(cards=CARDS):
    return {"week": "2026-W51", "week_end": "2026-12-21T00:00:00Z",
            "cards": cards}


def run(d, data, rng=None):
    return mod.main([d], io.StringIO(json.dumps(data)), rng)


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.d = self.t.name
        self.f = os.path.join(self.d, "spotcheck.json")

    def tearDown(self):
        self.t.cleanup()

    def test_stratified_file(self):
        self.assertEqual(run(self.d, week(), random.Random(1)), 0)
        out = json.load(open(self.f))
        self.assertEqual(out["week"], "2026-W51")
        c = out["cards"]
        self.assertEqual(len(c), 5)
        self.assertNotIn(99, c)
        self.assertEqual(sum(1 for x in c if x <= 5), 2)
        self.assertEqual(sum(1 for x in c if x > 5), 3)

    def test_rerun_same_path(self):
        run(self.d, week(), random.Random(1))
        run(self.d, week(), random.Random(2))
        self.assertEqual(os.listdir(self.d), ["spotcheck.json"])
        self.assertEqual(json.load(open(self.f))["week"], "2026-W51")

    def test_empty_week_no_file(self):
        self.assertEqual(run(self.d, week([CARDS[-1]])), 1)
        self.assertEqual(run(self.d, week([])), 1)
        self.assertEqual(os.listdir(self.d), [])

    def test_empty_keeps_old_file(self):
        run(self.d, week(), random.Random(1))
        before = open(self.f).read()
        self.assertEqual(run(self.d, week([])), 1)
        self.assertEqual(open(self.f).read(), before)

    def test_bad_input(self):
        self.assertEqual(mod.main([self.d], io.StringIO("nope")), 2)
        self.assertEqual(run(self.d, {"week": "x"}), 2)
        self.assertEqual(mod.main([]), 2)
        self.assertEqual(mod.main([os.path.join(self.d, "no")]), 2)
        self.assertEqual(os.listdir(self.d), [])

    def test_file_arg(self):
        p = os.path.join(self.d, "w.json")
        json.dump(week(), open(p, "w"))
        o = os.path.join(self.d, "out")
        os.mkdir(o)
        self.assertEqual(mod.main([o, p]), 0)
        self.assertTrue(os.path.exists(os.path.join(o, "spotcheck.json")))

    def test_written_by_rename(self):
        # the final path must only ever appear via os.replace
        calls = []
        real = os.replace

        def spy(a, b):
            calls.append((a, b))
            self.assertFalse(os.path.exists(b))
            self.assertNotEqual(a, b)
            return real(a, b)
        os.replace = spy
        try:
            run(self.d, week(), random.Random(1))
        finally:
            os.replace = real
        self.assertEqual([b for _, b in calls], [self.f])

    def test_crash_mid_write_keeps_old(self):
        run(self.d, week(), random.Random(1))
        before = open(self.f).read()
        real = os.fsync

        def boom(fd):
            raise OSError("disk")
        os.fsync = boom
        try:
            with self.assertRaises(OSError):
                run(self.d, week(), random.Random(2))
        finally:
            os.fsync = real
        self.assertEqual(open(self.f).read(), before)
        self.assertEqual(os.listdir(self.d), ["spotcheck.json"])


if __name__ == "__main__":
    unittest.main()
