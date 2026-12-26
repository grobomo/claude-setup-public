#!/usr/bin/env python3
"""report-reader.py (#3226). usage: python3 -I tests/pain/test_report_reader.py"""
import importlib.util, json, os, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.environ.get("REPORT_READER_PY") or os.path.join(
    HERE, "..", "..", "modules", "pain", "scorer", "report-reader.py")
spec = importlib.util.spec_from_file_location("report_reader", TOOL)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

NOW = 1798000000
def ts(age_min):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - age_min * 60))

def score(age=10, **over):
    d = {"seq": 7, "ts": ts(age), "merged": 12,
         "safety": {"open_pain_cases": 0, "reverted": 1},
         "flow": {"merged": 12, "fix_runs_per_merged": 0.25},
         "honesty": {"mismatches": 0},
         "cost": {"minutes_per_merged": 31.5}}
    d.update(over)
    return d

def keys(o):
    if isinstance(o, dict):
        for k, v in o.items():
            yield k
            yield from keys(v)

class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.d = self.t.name
        self.p = os.path.join(self.d, "score.json")

    def tearDown(self):
        self.t.cleanup()

    def rd(self, data, raw=None):
        with open(self.p, "w") as f:
            f.write(raw if raw is not None else json.dumps(data))
        return mod.read(self.p, NOW)

    def test_copies_four_scores(self):
        r = self.rd(score())
        s = r["scores"]
        self.assertEqual(list(s), ["safety", "flow", "honesty", "cost"])
        self.assertEqual(s["safety"], {"status": "ok", "values": {
            "open_pain_cases": 0, "reverted": 1}})
        self.assertEqual(s["cost"]["values"], {"minutes_per_merged": 31.5})
        self.assertEqual((r["seq"], r["ts"]), (7, ts(10)))

    def test_stale_after_two_ticks(self):
        self.assertEqual(self.rd(score(age=119))["scores"]["flow"]["status"], "ok")
        r = self.rd(score(age=121))
        for n in mod.SCORES:
            self.assertEqual(r["scores"][n], {"status": "stale"})

    def test_bad_or_missing_ts_is_stale(self):
        self.assertEqual(self.rd(score(ts="x"))["scores"]["flow"],
                         {"status": "stale"})

    def test_missing_score_is_no_data_not_zero(self):
        d = score()
        del d["honesty"]
        d["cost"] = {}
        r = self.rd(d)
        self.assertEqual(r["scores"]["honesty"], {"status": "no data"})
        self.assertEqual(r["scores"]["cost"], {"status": "no data"})
        self.assertEqual(r["scores"]["safety"]["status"], "ok")

    def test_missing_or_bad_file(self):
        for raw in (None, "not json", "[1]"):
            if raw is None:
                os.path.exists(self.p) and os.unlink(self.p)
                r = mod.read(self.p, NOW)
            else:
                r = self.rd(None, raw)
            self.assertEqual(r["scores"], {n: {"status": "no data"}
                                           for n in mod.SCORES})

    def test_never_a_total(self):
        d = score(total=5, overall=1)
        d["safety"].update(total=3, Sum=4, overall=1, score=2)
        r = self.rd(d)
        bad = {"total", "sum", "overall", "score"}
        self.assertFalse({k.lower() for k in keys(r)} & bad)
        self.assertEqual(r["scores"]["safety"]["values"],
                         {"open_pain_cases": 0, "reverted": 1})

    def test_main_writes_file_0640(self):
        with open(self.p, "w") as f:
            json.dump(score(ts=time.strftime(
                "%Y-%m-%dT%H:%M:%SZ", time.gmtime())), f)
        out = os.path.join(self.d, "out")
        os.mkdir(out)
        self.assertEqual(mod.main([self.p, out]), 0)
        f = os.path.join(out, "report.json")
        self.assertEqual(os.stat(f).st_mode & 0o7777, 0o640)
        self.assertEqual(json.load(open(f))["scores"]["flow"]["status"], "ok")
        self.assertEqual(os.listdir(out), ["report.json"])

    def test_usage(self):
        self.assertEqual(mod.main([self.p]), 2)

if __name__ == "__main__":
    unittest.main()
