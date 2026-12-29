"""tools/shadow-report gates by each pair's runbook bar and floor with no flags (#3856)."""
import json, os, subprocess, sys, tempfile, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TOOL = os.path.join(ROOT, "tools", "shadow-report")
sys.path.insert(0, os.path.join(ROOT, "modules", "phase5"))
import ledger  # noqa: E402

NOW = 2000000
H = 3600


def rows(pair, n, n_match, span_h=48):
    """n rows of PAIR, n_match of them match, spread over span_h hours."""
    step = span_h * H // max(n - 1, 1)
    return [{"pair": pair, "key": "k%d" % i, "old": "a", "new": "a",
             "class": "match" if i < n_match else "differs",
             "at": NOW - span_h * H + i * step} for i in range(n)]


def run(pair, rs, *extra):
    with tempfile.NamedTemporaryFile("w", suffix=".json") as f:
        json.dump({"entries": [ledger.to_journal(r) for r in rs]}, f)
        f.flush()
        p = subprocess.run([sys.executable, "-I", TOOL, pair, "--journal", f.name,
                            "--now", str(NOW)] + list(extra),
                           capture_output=True, text=True,
                           env=dict(os.environ, PHASE5_SAMPLE_PCT="100"))
    return p.returncode, p.stdout


class RunbookBar(unittest.TestCase):
    def test_replies_71_fails_on_runbook_bar(self):
        rc, out = run("replies", rows("replies", 100, 71))
        self.assertEqual(rc, 1, out)
        self.assertIn("gate: FAIL (match 71% under 90%, bar from the runbook)", out)

    def test_replies_95_passes(self):
        rc, out = run("replies", rows("replies", 100, 95))
        self.assertEqual(rc, 0, out)
        self.assertIn("gate: PASS", out)

    def test_flag_overrides_bar(self):
        rc, out = run("replies", rows("replies", 100, 71), "--min-match", "0.5")
        self.assertEqual(rc, 0, out)
        self.assertIn("gate: PASS", out)

    def test_review_80_names_85(self):
        rc, out = run("review", rows("review", 100, 80, span_h=100))
        self.assertEqual(rc, 1, out)
        self.assertIn("match 80% under 85%, bar from the runbook", out)

    def test_review_30h_names_72h_floor(self):
        rc, out = run("review", rows("review", 30, 30, span_h=30))
        self.assertEqual(rc, 1, out)
        self.assertIn("less than 72 h of shadow, floor from the runbook", out)

    def test_floor_flag_overrides(self):
        rc, out = run("review", rows("review", 30, 30, span_h=30), "--floor-hours", "24")
        self.assertEqual(rc, 0, out)

    def test_builds_no_match_bar(self):
        rc, out = run("builds", rows("builds", 100, 10))
        self.assertEqual(rc, 0, out)
        self.assertIn("gate: PASS", out)
        self.assertNotIn("under", out)


if __name__ == "__main__":
    unittest.main()
