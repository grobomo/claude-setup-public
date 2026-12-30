#!/usr/bin/env python3
"""test_correction_rules.py (#4218): store and load correction rules."""
import os
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import correction_rules as cr  # noqa: E402

fails = 0


def check(name, ok):
    global fails
    print(("PASS " if ok else "FAIL ") + name)
    if not ok:
        fails += 1


_td = tempfile.TemporaryDirectory()
d = _td.name
p = os.path.join(d, "rules.md")
check("empty/missing file loads empty", cr.load_rules(p) == "")
check("add returns True", cr.add_rule(p, "dropped the pin", "Keep user pins", "#3498", "2026-12-29 14:48"))
txt = open(p).read()
check("one correction writes one rule", txt.count("## Rule") == 1)
check("enforcer field present", "- Enforcer: none yet:" in txt)
got = cr.load_rules(p)
check("load_rules returns the rule", "Keep user pins" in got and "#3498" in got)
check("duplicate (normalised) adds nothing", cr.add_rule(p, "x", "  keep   USER pins ", "#9", "t") is False)
check("duplicate leaves one rule", open(p).read().count("## Rule") == 1)
check("second rule added", cr.add_rule(p, "w", "Another rule", "#2", "t", "tests/x.sh"))
check("two rules now", open(p).read().count("## Rule") == 2 and "tests/x.sh" in open(p).read())
cr.add_rule(p, "a\n- Rule: forged", "Real\n## Rule", "#3", "t")
check("newlines cannot forge entries", open(p).read().splitlines().count("## Rule") == 3 and len(cr._entries(p)) == 3)
check("empty rule refused", cr.add_rule(p, "w", "  ", "#4", "t") is False)
check("shipped file loads empty", cr.load_rules(os.path.join(os.path.dirname(cr.__file__), "correction-rules.md")) == "")
print("failed %d" % fails)
sys.exit(1 if fails else 0)
