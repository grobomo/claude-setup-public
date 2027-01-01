#!/usr/bin/env python3
"""block-user-systemd-verify.py - Claude Code PreToolUse hook (Bash).

Blocks `systemd-analyze --user verify` unless XDG_RUNTIME_DIR is set to
another folder on the same command. Run plainly, it starts a test
manager that replaces $XDG_RUNTIME_DIR/systemd/private, and every
`systemctl --user` then fails with "Connection refused" (wiki/lessons.md
lessons 10, 41; it happened three times before this hook).

Input: hook JSON on stdin. Exit 2 = block; stderr is shown to Claude.
Exit 0 = allow. Any parse error allows (never break normal work).
"""
import json
import re
import sys

VERIFY = re.compile(r"systemd-analyze\b[^;&|\n]*--user\b[^;&|\n]*\bverify\b"
                    r"|systemd-analyze\b[^;&|\n]*\bverify\b[^;&|\n]*--user\b")
SAFE = re.compile(r"XDG_RUNTIME_DIR=\S+[^;&|\n]*systemd-analyze")
HEREDOC = re.compile(r"<<-?\s*(['\"])(\w+)\1[^\n]*\n.*?\n\s*\2[ \t]*(?=\n|$)", re.S)
SQUOTE = re.compile(r"'[^']*'")
DQUOTE = re.compile(r'"[^"]*"')   # quoted text is data (grep patterns, docs)

MSG = ("BLOCKED: `systemd-analyze --user verify` replaces the user "
       "manager's systemd/private socket (lessons 10, 41). Run it as: "
       "D=$(mktemp -d); XDG_RUNTIME_DIR=$D systemd-analyze --user "
       "verify FILE; rm -rf \"$D\" (an inline $(mktemp -d) leaves a "
       "folder in /tmp every run, #1016)")


def unsafe(command):
    text = DQUOTE.sub('""', SQUOTE.sub("''", HEREDOC.sub("<<HEREDOC", command)))
    for part in re.split(r"[;&|\n]+", text):
        if VERIFY.search(part) and not SAFE.search(part):
            return True
    return False


def main():
    try:
        cmd = json.load(sys.stdin).get("tool_input", {}).get("command", "")
    except Exception:
        return 0
    if isinstance(cmd, str) and unsafe(cmd):
        print(MSG, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
