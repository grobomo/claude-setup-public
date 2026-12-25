#!/usr/bin/env python3
"""Master log rules layer checks (#2893). usage: python3 -I modules/pain/tests/test_master_log_rules.py"""
import glob, json, os, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import master_log_rules as M  # noqa: E402

T0 = 1790000000


def ts(n):
    import time
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(T0 + n))


def ev(part, kind, subject="x", n=0, **kw):
    d = {"ts": ts(n), "part": part, "kind": kind, "level": 1, "subject": subject, "msg": "m"}
    d.update(kw)
    return d


class Rec:
    def __init__(self):
        self.calls = []

    def __call__(self, e, level):
        self.calls.append((e["part"], e["kind"], level))


class T(unittest.TestCase):
    def setUp(self):
        self.r = Rec()
        self.f = M.Filter(raiser=self.r)

    def act(self, e):
        return self.f.process(e)["action"]

    def test_shipped_files_load(self):
        for p in ("jobs", "cards", "resources", "alarms", "hub", "guard"):
            self.assertTrue(M.load_rules(p), p)

    def test_each_part_level_and_action(self):
        cases = [
            (ev("jobs", "job.started"), 0, "drop"),
            (ev("jobs", "job.done"), 1, "note"),
            (ev("jobs", "job.failed"), 2, "pain-low"),
            (ev("cards", "card.moved"), 0, "drop"),
            (ev("cards", "card.merged"), 1, "note"),
            (ev("cards", "good.card.merged"), 1, "note"),
            (ev("cards", "good.pr.clean"), 1, "note"),
            (ev("cards", "card.blocked"), 1, "note"),
            (ev("cards", "card.stuck"), 2, "pain-low"),
            (ev("resources", "resource.oom"), 2, "pain-low"),
            (ev("resources", "resource.disk_full"), 4, "pain-critical"),
            (ev("alarms", "alarm.cleared"), 1, "note"),
            (ev("alarms", "alarm.fired"), 2, "pain-low"),
            (ev("hub", "hub.lease"), 0, "drop"),
            (ev("hub", "hub.down"), 4, "pain-critical"),
            (ev("guard", "guard.finding"), 2, "pain-low"),
            (ev("guard", "guard.chain_broken"), 3, "pain-high"),
        ]
        for e, lvl, act in cases:
            r = M.Filter(raiser=Rec()).process(e)
            self.assertEqual((r["level"], r["action"]), (lvl, act), e["kind"])

    def test_threshold_goes_to_level_3_pain_high(self):
        self.assertEqual(self.act(ev("jobs", "job.failed", n=0)), "pain-low")
        self.assertEqual(self.act(ev("jobs", "job.failed", n=60)), "pain-high")
        self.assertEqual([c[2] for c in self.r.calls], [2, 3])

    def test_threshold_window_expires(self):
        self.act(ev("jobs", "job.failed", n=0))
        self.assertEqual(self.act(ev("jobs", "job.failed", n=7200)), "pain-low")

    def test_100_stuck_cards_escalate_once(self):
        acts = [self.act(ev("cards", "card.stuck", subject="PR 5", n=i)) for i in range(100)]
        self.assertEqual(acts[0], "pain-low")
        # threshold 3 in a day: one raise at 2, one escalation to 3, the rest collapse
        self.assertEqual(acts.count("repeat"), 98)
        self.assertEqual([c[2] for c in self.r.calls], [2, 3])
        lines = self.f.flush()
        self.assertEqual(len(lines), 1)
        self.assertEqual(lines[0]["count"], 100)

    def test_100_identical_late_jobs_one_repeat_one_raise(self):
        for i in range(100):
            self.act(ev("jobs", "job.late", n=i))
        self.assertEqual(len(self.r.calls), 1)
        lines = self.f.flush()
        self.assertEqual([l["count"] for l in lines], [100])

    def test_window_end_emits_repeat_and_raises_again(self):
        for i in range(3):
            self.act(ev("jobs", "job.late", n=i))
        r = self.f.process(ev("jobs", "job.late", n=700))
        self.assertEqual(r["action"], "pain-low")
        self.assertEqual([l["count"] for l in r["repeat_lines"]], [3])
        self.assertEqual(len(self.r.calls), 2)

    def test_origin_masterlog_never_raises(self):
        for kind, part in (("job.failed", "jobs"), ("hub.down", "hub"), ("alarm.fired", "alarms")):
            for i in range(5):
                r = self.f.process(ev(part, kind, n=i * 1000, origin="masterlog"))
                self.assertLessEqual(r["level"], 1)
        self.assertEqual(self.r.calls, [])

    def test_unknown_kind_and_forged_level_capped(self):
        r = self.f.process(ev("jobs", "job.invented", level=4))
        self.assertEqual((r["level"], r["action"]), (1, "note"))
        r = self.f.process(ev("nopart", "x.y", level=4))
        self.assertEqual(r["level"], 1)
        self.assertEqual(self.r.calls, [])

    def test_only_rules_set_level_3_4(self):
        for p in glob.glob(os.path.join(M.RULES_DIR, "*.json")):
            # One name per line: parallel cards add names, so a shared line conflicts.
            self.assertIn(os.path.basename(p)[:-5], (
                "jobs",
                "cards",
                "resources",
                "alarms",
                "hub",
                "guard",
                "leak",
                "tokens",
                "security-digest",
                "review-agent",
                "maintenance",
                "hardening",
                "cloud-cert",
                "repo-fingerprints",
                "social-secretary",
                "l1-support",
                "ingest",
                "totp",
                "private-ca",
                "agent-firewall",
                "vps-builder",
                "wiki-viewer",
                "pain",
            ))

    def test_bad_rules_refused(self):
        bad = [{"kind": "a", "level": 5}, {"kind": "a", "level": 1, "expected": "yes"},
               {"kind": "a", "level": 2, "threshold": {"count": 1, "window_s": 5, "level": 3}},
               {"kind": "a", "level": 3, "threshold": {"count": 2, "window_s": 5, "level": 3}}]
        with tempfile.TemporaryDirectory() as d:
            for r in bad:
                with open(os.path.join(d, "p.json"), "w") as fh:
                    json.dump({"part": "p", "rules": [r]}, fh)
                with self.assertRaises(ValueError):
                    M.load_rules("p", d)

    def test_part_name_cannot_escape_dir(self):
        self.assertEqual(M.load_rules("../jobs"), [])

    def test_pain_raise_command_maps_severity(self):
        calls = []
        old = M.subprocess.call
        M.subprocess.call = lambda cmd: calls.append(cmd) or 0
        try:
            M.pain_raise(ev("hub", "hub.down"), 4)
            M.pain_raise(ev("jobs", "job.failed"), 2)
        finally:
            M.subprocess.call = old
        self.assertEqual([c[c.index("--severity") + 1] for c in calls], ["3", "1"])
        self.assertTrue(all(c[c.index("--source") + 1] for c in calls))


if __name__ == "__main__":
    unittest.main()
