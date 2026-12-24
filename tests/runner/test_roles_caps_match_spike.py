#!/usr/bin/env python3
"""Role caps match the claude -p caps spike (#2722, #2717).

Fails if a role lists as unmeasured a cap the howto measured
(time_limit_s: timeout enforced), or uses a cap the howto says
does not work (max_turns: --max-turns not in claude --help).
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__))))
ROLES = os.path.join(ROOT, "modules", "runner", "roles")
HOWTO = os.path.join(ROOT, "wiki", "howto", "claude-p-run-caps.md")
MEASURED = {"time_limit_s": "timeout: enforced"}
BROKEN = {"max_turns": "max-turns: not in --help"}


def main():
    fails = []
    howto = open(HOWTO).read()
    for field, line in list(MEASURED.items()) + list(BROKEN.items()):
        if line not in howto:
            fails.append("howto lost line %r for %s" % (line, field))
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
        for field in BROKEN:
            if field in role:
                fails.append("%s: %s does not work" % (name, field))
    for f in fails:
        print("FAIL", f)
    print("ok %d roles" % len(names) if not fails else "%d fails" % len(fails))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
