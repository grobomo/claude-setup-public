#!/usr/bin/env python3
"""Sensor coverage (#1976). usage: python3 -I tests/pain/test_sensor_coverage.py

For each RCA in tests/pain/rca-signals.json, which file under tools/ or
modules/ calls pain-raise with that signal's source and kind? An RCA with no
such file is "uncovered": no sensor emits it yet. Prints the report. Fails only
if the uncovered count is above tests/pain/sensor-coverage-baseline.txt (one
integer). When the count falls, lower the baseline in the same change.
A call is a line (after joining backslash continuations) that names pain-raise
or PAIN_CMD and has --kind K and --source S. Test files and tests/ are skipped.
"""
import json, os, re, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SIG_PATH = os.path.join(ROOT, "tests", "pain", "rca-signals.json")
BASE_PATH = os.path.join(ROOT, "tests", "pain", "sensor-coverage-baseline.txt")
CALL = re.compile(r"pain-raise|PAIN_CMD")
KIND = re.compile(r"--kind[\"',\s=]+([\w.-]+)")
SOURCE = re.compile(r"--source[\"',\s=]+([\w.-]+)")


def calls(root):
    """Yield (relpath, source, kind) for each pain-raise call under tools/ and modules/."""
    for top in ("tools", "modules"):
        for d, dirs, files in os.walk(os.path.join(root, top)):
            dirs[:] = sorted(x for x in dirs if x not in ("tests", "__pycache__", "node_modules"))
            for f in sorted(files):
                p = os.path.join(d, f)
                if f.startswith("test_") or os.path.islink(p):
                    continue
                try:
                    text = open(p, encoding="utf-8").read()
                except (UnicodeDecodeError, OSError):
                    continue
                for line in re.sub(r"\\\n", " ", text).splitlines():
                    k, s = KIND.search(line), SOURCE.search(line)
                    if CALL.search(line) and k and s:
                        yield os.path.relpath(p, root), s.group(1), k.group(1)


def coverage(root, sig):
    """{rca number: sorted files} for every RCA in sig."""
    seen = {}
    for rel, s, k in calls(root):
        seen.setdefault((s, k), set()).add(rel)
    return {n: sorted(seen.get((v["signal"]["source"], v["signal"]["kind"]), ())) for n, v in sorted(sig.items())}


def report(cov):
    out = []
    for n, files in cov.items():
        out.append("%s %s" % (n, ("covered by " + ", ".join(files)) if files else "UNCOVERED"))
    out.append("uncovered %d of %d" % (sum(1 for f in cov.values() if not f), len(cov)))
    return "\n".join(out)


def over_baseline(cov, base):
    return uncovered(cov) > base


def uncovered(cov):
    return sum(1 for f in cov.values() if not f)


SIG = json.load(open(SIG_PATH))["rcas"]


class Coverage(unittest.TestCase):
    def test_real_tree_not_below_baseline(self):
        cov = coverage(ROOT, SIG)
        print(report(cov))
        base = int(open(BASE_PATH).read().split()[0])
        self.assertFalse(over_baseline(cov, base),
                         "coverage dropped: %d uncovered, baseline %d" % (uncovered(cov), base))
        if uncovered(cov) < base:
            print("NOTE: coverage improved; lower %s to %d" % (os.path.relpath(BASE_PATH, ROOT), uncovered(cov)))

    def _tree(self, body):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        t = td.name
        os.makedirs(os.path.join(t, "tools"))
        with open(os.path.join(t, "tools", "sensor"), "w") as f:
            f.write(body)
        return t

    def test_fixture_call_covers_then_removal_uncovers(self):
        one = {"0001": SIG["0001"]}
        s = SIG["0001"]["signal"]
        call = '#!/bin/sh\n"$PAIN_CMD" --kind %s \\\n  --source %s --text x\n' % (s["kind"], s["source"])
        self.assertEqual(coverage(self._tree(call), one), {"0001": ["tools/sensor"]})
        # the mutation: the call is removed from the fixture copy
        self.assertEqual(coverage(self._tree("#!/bin/sh\ntrue\n"), one), {"0001": []})
        # wrong kind or wrong source does not count
        self.assertEqual(coverage(self._tree(call.replace(s["kind"], "other")), one), {"0001": []})
        self.assertEqual(coverage(self._tree(call.replace(s["source"], "other")), one), {"0001": []})

    def test_baseline_check_catches_a_drop(self):
        self.assertTrue(over_baseline({"0001": [], "0002": []}, 1))
        self.assertFalse(over_baseline({"0001": [], "0002": ["x"]}, 1))


if __name__ == "__main__":
    unittest.main()
