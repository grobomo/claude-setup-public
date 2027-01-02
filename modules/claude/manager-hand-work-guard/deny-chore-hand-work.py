#!/usr/bin/env python3
"""deny-chore-hand-work.py - PreToolUse hook (Bash), manager (#5403, part of #4734).

The gate in wiki/plans/scheduled-chore-agents.md ("Gate: refuse manager hand
work on a chore", RCA 0174). `secretary next` marks an item `given`. This hook
reads the given items' kinds from the secretary DB (read only), maps each to a
chore kind (MAP below), and refuses (exit 2) a Bash call that is that chore's
own work when the chore kind has an agent (tools/chore-agent --list):
  "a chore agent owns this: run tools/chore-agent KIND"
A kind with no agent is never refused here: nudge-manager-hand-work.py only
nudges, so the manager always has a path. No given item: allowed. Not refused:
tools/chore-agent, tools/secretary, tools/delegate, tools/board, anything else.
Fails open and silent on bad input, a missing DB or a failing agent list.
Env (tests): SECRETARY_DB, CHORE_AGENT (command printing the kinds).
"""
import json
import os
import re
import sqlite3
import subprocess
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
AGENT = os.environ.get("CHORE_AGENT") or os.path.join(
    HERE, "..", "..", "..", "tools", "chore-agent")
DB = os.environ.get("SECRETARY_DB") or os.path.expanduser(
    "~/.local/state/claude-setup/secretary.db")
SEGMENT = re.compile(r"&&|\|\||[;|&\n]")
# secretary item kind -> (chore kind, regex of the chore's own work)
MAP = {
    "review": ("deep-github-review", re.compile(
        r"^[(\s]*(?:gh\s+(?:pr|issue|run|api|search)\b|(?:\S*/)?(?:tools/)?github-review-report\b)")),
}


def agent_kinds():
    out = subprocess.run(AGENT.split() if os.environ.get("CHORE_AGENT")
                         else ["python3", "-I", AGENT, "--list"],
                         capture_output=True, text=True, timeout=10).stdout
    return set(out.split())


def given_kinds():
    c = sqlite3.connect("file:%s?mode=ro" % DB, uri=True, timeout=5)
    try:
        return {r[0] for r in c.execute(
            "SELECT DISTINCT kind FROM items WHERE status='given'")}
    finally:
        c.close()


def main():
    try:
        data = json.load(sys.stdin)
        if data.get("tool_name") != "Bash":
            return 0
        cmd = (data.get("tool_input") or {}).get("command", "")
        if not isinstance(cmd, str):
            return 0
        kinds = given_kinds() & set(MAP)
        if not kinds:
            return 0
        have = agent_kinds()
        for k in sorted(kinds):
            chore, rx = MAP[k]
            if chore in have and any(rx.match(s) for s in SEGMENT.split(cmd)):
                print("a chore agent owns this: run tools/chore-agent "
                      + chore, file=sys.stderr)
                return 2
    except Exception:  # fail open and silent
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
