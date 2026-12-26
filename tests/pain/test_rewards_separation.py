#!/usr/bin/env python3
"""Rewards separation (#3068, plan pain-positive-signals step 5).
Rule (decision 0212, 0221): the responder, sensors, merge and
guard tools never read the rewards store or predict.* lines.
usage: python3 -I tests/pain/test_rewards_separation.py
"""
import glob, os, re, sys, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
PATTERN = re.compile(r"import rewards|PAIN_REWARDS_DIR|pain-rewards|predict\.")

# Allowlist: (path, exact stripped line or None = whole file), why.
ALLOW = {
    # The rewards store itself: it owns the path and the format.
    ("modules/pain/rewards.py", None),
    # The one writer of readings; runs as its own step, not the responder.
    ("tools/write-pain-readings", None),
    # Root installer creates /run/pain-rewards and checks its owner;
    # it never reads the store. Exact lines, so a new read still fails.
    ("modules/pain/install-pain-scorer.sh",
     "# the owner check of /run/pain-rewards runs too)."),
    ("modules/pain/install-pain-scorer.sh",
     "got=$(stat -c '%U:%G %a' \"$R/run/pain-rewards\" 2>&1) || got=\"stat failed: $got\""),
    ("modules/pain/install-pain-scorer.sh",
     "[ \"$got\" = \"pain-scorer:pain-rewards 2750\" ] || {"),
    ("modules/pain/install-pain-scorer.sh",
     "echo \"bad $R/run/pain-rewards: $got (want pain-scorer:pain-rewards 2750)\" >&2"),
    # Docs, not code: describes the store for readers.
    ("modules/pain/README.md", None),
}
WHOLE = {p for p, line in ALLOW if line is None}
LINES = {(p, line) for p, line in ALLOW if line is not None}
# The writer of predict.* lines (#3102, #3127): only its predict.
# hits are skipped; a store name there still fails.
# below_floor.py reads the catalog floor (predict section) for the
# report (#3154); a store name there still fails.
PREDICT_ONLY = {"modules/pain/predict.py", "modules/pain/below_floor.py"}
STORE = re.compile(r"import rewards|PAIN_REWARDS_DIR|pain-rewards")

SCAN_GLOBS = [
    "modules/pain/*",            # responder.py, *.py, scripts, drafts
    "modules/pain/sensors/**",   # every sensor
    "modules/pain/producers/**",
    "modules/monitoring/security-guard/**",  # guard
    "modules/clock/user-jobs-fast.d/pain-restarts",  # clock job
    "tools/*merge*",             # merge tools
    "tools/route-merge-green-prs",
]


def scanned_files(root=ROOT):
    out = set()
    for g in SCAN_GLOBS:
        for p in glob.glob(os.path.join(root, g), recursive=True):
            if os.path.isfile(p) and "__pycache__" not in p:
                out.add(os.path.relpath(p, root))
    return sorted(out)


def violations(root=ROOT):
    bad = []
    for rel in scanned_files(root):
        if rel in WHOLE:
            continue
        try:
            text = open(os.path.join(root, rel), encoding="utf-8").read()
        except (UnicodeDecodeError, OSError):
            continue
        pat = STORE if rel in PREDICT_ONLY else PATTERN
        for n, line in enumerate(text.splitlines(), 1):
            if pat.search(line) and (rel, line.strip()) not in LINES:
                bad.append("%s:%d: %s" % (rel, n, line.strip()))
    return bad


class Separation(unittest.TestCase):
    def test_scope_not_empty(self):
        files = scanned_files()
        for must in ("modules/pain/responder.py",
                     "tools/self-merge-pr"):
            self.assertIn(must, files)
        self.assertTrue(any(f.startswith("modules/pain/sensors/")
                            for f in files))

    def test_no_reader_outside_allowlist(self):
        bad = violations()
        self.assertEqual(bad, [], "rewards read outside allowlist:\n"
                         + "\n".join(bad))

    def test_allowlist_entries_exist(self):
        for p, _ in ALLOW:
            self.assertTrue(os.path.isfile(os.path.join(ROOT, p)), p)
        for p in PREDICT_ONLY:
            self.assertTrue(os.path.isfile(os.path.join(ROOT, p)), p)

    def test_predict_py_store_name_fails(self):
        # #3127: a temp copy where predict.py gains a store name fails.
        import shutil, tempfile
        rel = "modules/pain/predict.py"
        for bad in ("import rewards", "X = 'PAIN_REWARDS_DIR'",
                    "D = '/run/pain-rewards'"):
            with tempfile.TemporaryDirectory() as tmp:
                dst = os.path.join(tmp, rel)
                os.makedirs(os.path.dirname(dst))
                shutil.copy(os.path.join(ROOT, rel), dst)
                with open(dst, "a") as f:
                    f.write(bad + "\n")
                hits = [b for b in violations(tmp) if b.startswith(rel)]
                self.assertEqual(len(hits), 1, (bad, hits))

    def test_predictor_drift_reads_no_predict_line(self):
        # #3135: the drift sensor reads score lines only; a copy that
        # reads predict.* lines is caught.
        import shutil, tempfile
        rel = "modules/pain/sensors/predictor-drift"
        self.assertIn(rel, scanned_files())
        with tempfile.TemporaryDirectory() as tmp:
            dst = os.path.join(tmp, rel)
            os.makedirs(os.path.dirname(dst))
            shutil.copy(os.path.join(ROOT, rel), dst)
            with open(dst, "a") as f:
                f.write("K = 'predict.merged_prs'\n")
            hits = [b for b in violations(tmp) if b.startswith(rel)]
            self.assertEqual(len(hits), 1, hits)


if __name__ == "__main__":
    unittest.main()
