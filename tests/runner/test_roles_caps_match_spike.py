#!/usr/bin/env python3
"""Role caps match the claude -p caps spike (#2722, #2717).

Fails if a role lists as unmeasured a cap the howto measured
(time_limit_s: timeout enforced; max_budget_usd: logged-in spike), or
if the howto goes back to saying the caps are not in --help or not proven
(#2732).
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__))))
ROLES = os.path.join(ROOT, "modules", "runner", "roles")
HOWTO = os.path.join(ROOT, "wiki", "howto", "claude-p-run-caps.md")
MEASURED = {
    "time_limit_s": "timeout: enforced",
    "max_budget_usd": "Error: Exceeded USD budget (0.0001)",
}
# max-turns is proven too, but no turn counts are measured: no role field.
PROVEN_LINES = [
    "Error: Reached max turns (1)",
    "Limit the number of agentic turns (print mode only)",
]
STALE = ["not in --help", "Do not rely on it", "Enforcement NOT proven"]


def main():
    fails = []
    howto = open(HOWTO).read()
    for field, line in MEASURED.items():
        if line not in howto:
            fails.append("howto lost line %r for %s" % (line, field))
    for line in PROVEN_LINES:
        if line not in howto:
            fails.append("howto lost line %r" % line)
    for text in STALE:
        if text in howto:
            fails.append("howto still says %r" % text)
    names = sorted(n for n in os.listdir(ROLES) if n.endswith(".json"))
    if not names:
        fails.append("no role files")
    for name in names:
        role = json.load(open(os.path.join(ROLES, name)))
        for field in MEASURED:
            if field in role.get("unmeasured", []):
                fails.append("%s: %s measured by spike" % (name, field))
            if field not in role:
                fails.append("%s: missing %s" % (name, field))
    for f in fails:
        print("FAIL", f)
    print("ok %d roles" % len(names) if not fails else "%d fails" % len(fails))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
