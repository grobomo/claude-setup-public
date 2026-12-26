#!/usr/bin/env python3
"""Every literal raised kind is a catalog kind (#3025).
usage: python3 -I tests/pain/test_raised_kinds_in_catalog.py

Scans tools/ and modules/ (not *.md docs) for `--kind X` (shell) and
`"--kind", "X"` (Python). Each literal X must be a key of
modules/pain/catalog.json "kinds"; an unknown kind goes to the manager as
"unknown" (responder.plan). A non-literal kind (a variable) cannot be
checked here: each such file is listed in SKIPS with a reason, and a stale
or missing entry fails.
"""
import json, os, re, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
CAT = os.path.join(ROOT, "modules", "pain", "catalog.json")
ANY = re.compile(r"--kind\b")
PY_LIT = re.compile(r"""["']--kind["']\s*,\s*["']([A-Za-z0-9_]+)["']""")
SH_LIT = re.compile(r"""(?<!["'])--kind[ =]([a-z][A-Za-z0-9_]*)\b""")
# files whose --kind is the CLI itself, not a raise
NOT_A_CALL = {
    "tools/pain-raise": "defines --kind (argparse and usage)",
    "modules/pain/adapt_limit.py": "defines --kind (argparse); moves a limit",
}
SKIPS = {
    "tools/count-transcript-friction": "kind comes from the friction rule table",
    "modules/pain/master_log_rules.py": "kind comes from each master-log rule",
    "modules/pain/sensors/session-overrun": "kind read from the sensor's RAISE table",
    "modules/pain/sensors/idle-with-work": "kind read from the sensor's RAISE table",
    "modules/pain/sensors/main-red": "kind read from the sensor's RAISE table",
    "modules/pain/sensors/past-due": "kind read from the sensor's RAISE table",
}


def scan(root=ROOT):
    """-> ({kind: [file:line]}, {file with a non-literal --kind})"""
    lits, nonlit = {}, set()
    for top in ("tools", "modules"):
        for d, dirs, files in os.walk(os.path.join(root, top)):
            dirs[:] = [x for x in dirs if x not in ("__pycache__", "node_modules", ".git")]
            for f in files:
                if f.endswith(".md"):
                    continue
                p = os.path.join(d, f)
                rel = os.path.relpath(p, root)
                if rel in NOT_A_CALL:
                    continue
                try:
                    lines = open(p, encoding="utf-8").read().splitlines()
                except (UnicodeDecodeError, OSError):
                    continue
                for i, line in enumerate(lines, 1):
                    if line.lstrip().startswith("#"):
                        continue  # a comment, not a call
                    n_any = len(ANY.findall(line))
                    found = PY_LIT.findall(line) + SH_LIT.findall(line)
                    for k in found:
                        lits.setdefault(k, []).append("%s:%d" % (rel, i))
                    if n_any > len(found):
                        nonlit.add(rel)
    return lits, nonlit


def problems(kinds, lits, nonlit, skips=SKIPS):
    out = ["%s: kind %s is not in the catalog" % (", ".join(w), k)
           for k, w in sorted(lits.items()) if k not in kinds]
    out += ["%s: non-literal --kind; add it to SKIPS with a reason" % f
            for f in sorted(nonlit - set(skips))]
    out += ["%s: stale SKIPS entry, drop it" % f for f in sorted(set(skips) - nonlit)]
    return out


class RaisedKinds(unittest.TestCase):
    def test_every_literal_kind_is_in_the_catalog(self):
        kinds = json.load(open(CAT))["kinds"]
        lits, nonlit = scan()
        for f, why in SKIPS.items():
            print("skip %s: %s" % (f, why))
        self.assertIn("tool_failure_repeat", lits)  # the scan sees the hook
        self.assertEqual(problems(kinds, lits, nonlit), [])

    def test_problems_catches_unknown_and_stale(self):
        got = problems({"a": {}}, {"a": ["x:1"], "b": ["y:2"]}, {"z"}, {"old": "r"})
        self.assertEqual(got, ["y:2: kind b is not in the catalog",
                               "z: non-literal --kind; add it to SKIPS with a reason",
                               "old: stale SKIPS entry, drop it"])

    def test_patterns(self):
        self.assertEqual(PY_LIT.findall('[c, "--kind", "main_red", "--source"]'), ["main_red"])
        self.assertEqual(SH_LIT.findall('"$P" --kind tool_crash --source x'), ["tool_crash"])
        self.assertEqual(PY_LIT.findall('[c, "--kind", kind]') + SH_LIT.findall('--kind "$K"'), [])


if __name__ == "__main__":
    unittest.main()
