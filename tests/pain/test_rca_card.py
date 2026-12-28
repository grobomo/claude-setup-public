#!/usr/bin/env python3
"""RCA card request on the hub stub (#1794).
usage: python3 -I tests/pain/test_rca_card.py
"""
import json, os, sys, unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _stub  # noqa: E402
import rca_card  # noqa: E402

DAY = 86400


class Rca(_stub.StubCase):
    def case_for(self, fp="fp1", signals=1, kind="ci_failing"):
        for _ in range(signals):
            st, c = self.call("POST", "/pain", {"kind": kind, "text": "x", "fingerprint": fp})
        self.call("POST", "/cases/%s/close" % c["id"], {})

    def msgs(self):
        return self.call("GET", "/messages?to=" + rca_card.TO)[1]["messages"]

    def check(self, **kw):
        self.ghs = getattr(self, "ghs", [])
        return rca_card.check(self.call, "fp1", gh=lambda t, b: self.ghs.append((t, b)), **kw)

    def test_three_cases_in_7_days_make_one_dry_run_request(self):
        for _ in range(3):
            self.case_for()
            self.advance(DAY)
        self.assertEqual(self.check(enabled=False), "requested")
        self.assertEqual(self.check(enabled=False), "exists")  # once per fingerprint
        body = json.loads(self.msgs()[0]["body"])
        self.assertEqual((len(self.msgs()), len(body["cases"]), body["dry_run"]), (1, 3, True))
        self.assertEqual(self.ghs, [])  # dry run: no gh call

    def test_two_cases_or_merged_signals_do_not_count(self):
        self.case_for(signals=9)  # 9 signals in one case count once
        self.case_for()
        self.assertEqual(self.check(enabled=False), "none")
        self.assertEqual(self.msgs(), [])

    def test_cases_older_than_7_days_do_not_count(self):
        self.case_for()
        self.advance(5 * DAY)
        self.case_for()
        self.advance(5 * DAY)  # the first case is now 10 days old
        self.case_for()
        self.assertEqual(self.check(enabled=False), "none")

    def test_flag_calls_gh_once_and_dry_run_record_does_not_block_it(self):
        for _ in range(3):
            self.case_for()
        self.assertEqual(self.check(enabled=False), "requested")
        self.assertEqual(self.check(enabled=True), "requested")
        self.assertEqual(self.check(enabled=True), "exists")
        self.assertEqual(len(self.ghs), 1)
        self.assertNotIn("http", self.ghs[0][1])

    def open_case(self, kind="idle_with_work", state="diagnosing", age_min=121, close=False):
        st, c = self.call("POST", "/pain", {"kind": kind, "text": "x", "fingerprint": "fp1"})
        self.assertIn(st, (200, 201), c)  # #3623: the case must exist
        self.assertIn("id", c)
        path = ["open", "runbook", "verifying", "diagnosing"]
        for a, b in zip(path, path[1:]):
            if path.index(b) <= path.index(state):
                self.call("POST", "/cases/%s/state" % c["id"], {"expect": a, "to": b})
        if close:
            self.call("POST", "/cases/%s/close" % c["id"], {})
        self.advance(age_min * 60)
        return c

    def test_open_case_over_twice_deadline_requests_once(self):
        self.open_case(age_min=121)
        self.assertEqual(self.check(enabled=False), "requested")
        self.assertEqual(len(self.msgs()), 1)
        self.assertEqual(self.check(enabled=False), "exists")
        self.assertEqual(len(self.msgs()), 1)

    def test_open_case_under_twice_deadline_gets_none(self):
        self.open_case(age_min=119)
        self.assertEqual(self.check(enabled=False), "none")
        self.assertEqual(self.msgs(), [])

    def test_closed_old_case_gets_none(self):
        self.open_case(age_min=121, close=True)
        self.assertEqual(self.check(enabled=False), "none")
        self.assertEqual(self.msgs(), [])

    def test_kind_without_deadline_keeps_only_three_cases_rule(self):
        c = self.open_case(kind="no_such_kind", age_min=5000)
        ids = [x["id"] for x in self.call("GET", "/cases")[1]["cases"]]
        self.assertIn(c["id"], ids)  # #3623: the case was really created
        self.assertEqual(self.check(enabled=False), "none")

    def test_case_open_over_7_days_still_requests(self):
        """#3623: long_open looks at all cases, not only the last 7 days."""
        c = self.open_case(age_min=8 * 24 * 60)
        self.assertEqual(self.check(enabled=False), "requested")
        body = json.loads(self.msgs()[0]["body"])
        self.assertEqual(body["cases"], [c["id"]])

    def test_default_flag_is_off(self):
        for _ in range(3):
            self.case_for()
        os.environ.pop("PAIN_RCA_CARD", None)
        self.assertEqual(rca_card.check(self.call, "fp1", gh=lambda t, b: self.fail("gh called")), "requested")

    def env(self, **kw):
        for k, v in kw.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
            self.addCleanup(os.environ.pop, k, None)

    def run_default(self):
        self.ghs = []
        return rca_card.check(self.call, "fp1", gh=lambda t, b: self.ghs.append((t, b)))

    def dry_runs(self):
        return [json.loads(m["body"])["dry_run"] for m in self.msgs()]

    def test_idle_with_work_is_live_by_default(self):
        """#3675 case 1."""
        self.env(PAIN_RCA_CARD=None, PAIN_RCA_LIVE_KINDS=None)
        self.open_case(age_min=121)
        self.assertEqual(self.run_default(), "requested")
        self.assertEqual((self.dry_runs(), len(self.ghs)), ([False], 1))

    def test_other_kind_stays_dry_run_by_default(self):
        """#3675 case 2."""
        self.env(PAIN_RCA_CARD=None, PAIN_RCA_LIVE_KINDS=None)
        for _ in range(3):
            self.case_for(kind="state_mismatch")
        self.assertEqual(self.run_default(), "requested")
        self.assertEqual((self.dry_runs(), self.ghs), ([True], []))

    def test_empty_live_kinds_makes_idle_dry_run(self):
        """#3675 case 3."""
        self.env(PAIN_RCA_CARD=None, PAIN_RCA_LIVE_KINDS="")
        self.open_case(age_min=121)
        self.assertEqual(self.run_default(), "requested")
        self.assertEqual((self.dry_runs(), self.ghs), ([True], []))

    def test_flag_one_makes_every_kind_live(self):
        """#3675 case 4."""
        self.env(PAIN_RCA_CARD="1", PAIN_RCA_LIVE_KINDS=None)
        self.open_case(age_min=121)
        self.assertEqual(self.run_default(), "requested")
        self.assertEqual(len(self.ghs), 1)

    def test_flag_one_makes_other_kind_live_too(self):
        self.env(PAIN_RCA_CARD="1", PAIN_RCA_LIVE_KINDS=None)
        for _ in range(3):
            self.case_for(kind="state_mismatch")
        self.assertEqual(self.run_default(), "requested")
        self.assertEqual(len(self.ghs), 1)

    def test_dry_run_record_does_not_block_live_idle_request(self):
        """#3675 case 5."""
        self.env(PAIN_RCA_CARD=None, PAIN_RCA_LIVE_KINDS="")
        self.open_case(age_min=121)
        self.assertEqual(self.run_default(), "requested")
        self.env(PAIN_RCA_LIVE_KINDS=None)
        self.assertEqual(self.run_default(), "requested")
        self.assertEqual((self.dry_runs(), len(self.ghs)), ([True, False], 1))
        self.assertEqual(self.run_default(), "exists")

    def test_default_gh_is_board_add_queued(self):
        """#1854: the live card goes through board add, not raw gh."""
        import tempfile
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        d = td.name
        fake = os.path.join(d, "board")
        with open(fake, "w") as f:
            f.write('#!/bin/sh\nprintf "%%s|" "$@" > %s/out\n' % d)
        os.chmod(fake, 0o755)
        os.environ["BOARD"] = fake
        try:
            rca_card.default_gh("T", "B")
        finally:
            del os.environ["BOARD"]
        self.assertEqual(open(d + "/out").read(), "add|Queued|T|B|")


if __name__ == "__main__":
    unittest.main()
