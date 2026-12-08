#!/usr/bin/env python3
"""block-sudo-probes.py - Claude Code PreToolUse hook (Bash).

Blocks sudo calls that run no real command: `sudo true`, `sudo -n true`,
`sudo -v`, `sudo -l`, `sudo -nv`. Claude used these to check whether a
sudo window was open. They are not in the sudo plan, so the window
audit flags them and raises an alert (wiki/lessons.md, lesson 18).
Check the window without sudo instead: test -e /run/claude-sudo-window

Input: hook JSON on stdin. Exit 2 = block; stderr is shown to Claude.
Exit 0 = allow. Any parse error allows (never break normal work).
"""
import json
import re
import sys

# sudo, then only option flags, then nothing, or a no-op command.
PROBE = re.compile(
    r"(?:^|[;&|(`\n]|\s)sudo"            # sudo as a word
    r"(?:\s+-[A-Za-z]+)*"                # flags only (-n, -v, -l, -nv)
    r"(?:\s+(?:/usr)?(?:/bin/)?(?:true|:))?"  # optional no-op command
    r"(?:\s*[0-9&]?>>?&?\s*[^\s;&|)`]+)*"  # optional redirects
    r"\s*(?=$|[;&|)`\n])"                # then end of this command
)

MSG = ("BLOCKED: sudo probe (runs no real command). The sudo window "
       "audit flags every unplanned sudo call. Check the window without "
       "sudo: test -e /run/claude-sudo-window && echo open. "
       "See wiki/lessons.md lesson 18.")


# Text the shell never runs: quoted heredoc bodies (<<'EOF' ... EOF)
# and single-quoted strings. Docs often quote `sudo -n true`.
HEREDOC = re.compile(r"<<-?\s*(['\"])(\w+)\1[^\n]*\n.*?\n\s*\2[ \t]*(?=\n|$)",
                     re.S)
SQUOTE = re.compile(r"'[^']*'")


def is_probe(command):
    text = HEREDOC.sub("<<HEREDOC", command)
    text = SQUOTE.sub("''", text)
    return bool(PROBE.search(text))


def main():
    try:
        data = json.load(sys.stdin)
        cmd = data.get("tool_input", {}).get("command", "")
    except Exception:
        return 0
    if isinstance(cmd, str) and is_probe(cmd):
        print(MSG, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
