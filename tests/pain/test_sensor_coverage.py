#!/usr/bin/env python3
"""Sensor coverage (#1976). usage: python3 -I tests/pain/test_sensor_coverage.py

For each RCA in tests/pain/rca-signals.json, which file under tools/ or
modules/ calls pain-raise with that signal's source and kind? An RCA with no
such file is "uncovered": no sensor emits it yet. Prints the report. Each
uncovered RCA has an empty file tests/pain/uncovered.d/NNNN (#1995; one file
per RCA, so parallel sensor PRs never conflict). Fails when an RCA is
uncovered without a file (coverage dropped) or has a file but is covered
(stale: delete it).
A call is a line (after joining backslash continuations) that names pain-raise
or PAIN_CMD and has --kind K and --source S. Test files and tests/ are skipped.
"""
import json, os, re, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SIG_PATH = os.path.join(ROOT, "tests", "pain", "rca-signals.json")
UNC_DIR = os.path.join("tests", "pain", "uncovered.d")
CALL = re.compile(r"pain-raise|PAIN_CMD")
KIND = re.compile(r"--kind[\"',\s=]+([\w.-]+)")
SOURCE = re.compile(r"--source[\"',\s=]+([\w.-]+)")


DOC = re.compile(r'^\s*[rRbBuUfF]{0,2}("""|\'\'\')')


def code_lines(text, py):
    """Lines that are code: no whole-line comments; for Python also no docstring lines (#2321)."""
    delim = None
    for line in re.sub(r"\\\n", " ", text).splitlines():
        if delim:
            if delim in line:
                delim = None
            continue
        m = DOC.match(line) if py else None
        if m:
            if line.count(m.group(1)) % 2:
                delim = m.group(1)
            continue
        if line.lstrip().startswith("#"):
            continue
        yield line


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
                for line in code_lines(text, f.endswith(".py")):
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


def problems(root, cov):
    """Failure messages: uncovered RCA without a file, or a file for a covered RCA."""
    d = os.path.join(root, UNC_DIR)
    have = set(os.listdir(d)) if os.path.isdir(d) else set()
    out = []
    for n, files in cov.items():
        if not files and n not in have:
            out.append("coverage dropped: %s is uncovered and has no file %s/%s" % (n, UNC_DIR, n))
        if files and n in have:
            out.append("stale entry: delete %s/%s" % (UNC_DIR, n))
    return out


SIG = json.load(open(SIG_PATH))["rcas"]


class Coverage(unittest.TestCase):
    def test_real_tree_matches_uncovered_d(self):
        cov = coverage(ROOT, SIG)
        print(report(cov))
        self.assertEqual(problems(ROOT, cov), [])

    def _tree(self, body, name="sensor"):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        t = td.name
        os.makedirs(os.path.join(t, "tools"))
        with open(os.path.join(t, "tools", name), "w") as f:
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

    def test_comment_or_docstring_call_does_not_count(self):
        one = {"0001": SIG["0001"]}
        s = SIG["0001"]["signal"]
        c = "pain-raise --kind %s --source %s" % (s["kind"], s["source"])
        sh = self._tree("#!/bin/sh\n# %s\n  # %s\ntrue\n" % (c, c))
        self.assertEqual(coverage(sh, one), {"0001": []})
        for body in ('"""\n%s\n"""\nx = 1\n' % c, '\'\'\'%s\n more\n\'\'\'\n' % c, '"""one line %s"""\n' % c):
            r = self._tree(body, "sensor.py")
            self.assertEqual(coverage(r, one), {"0001": []}, body)
        # a real call after a closed docstring still counts
        r = self._tree('"""doc"""\nrun("%s")\n' % c, "sensor.py")
        self.assertEqual(coverage(r, one), {"0001": ["tools/sensor.py"]})

    def test_uncovered_without_file_fails(self):
        r = self._tree("true\n")
        self.assertEqual(problems(r, {"0001": []}), ["coverage dropped: 0001 is uncovered and has no file %s/0001" % UNC_DIR])

    def test_covered_with_file_is_stale_only(self):
        r = self._tree("true\n")
        os.makedirs(os.path.join(r, UNC_DIR))
        open(os.path.join(r, UNC_DIR, "0001"), "w").close()
        self.assertEqual(problems(r, {"0001": ["tools/sensor"]}), ["stale entry: delete %s/0001" % UNC_DIR])
        self.assertEqual(problems(r, {"0001": []}), [])


if __name__ == "__main__":
    unittest.main()
