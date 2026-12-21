#!/usr/bin/env python3
"""deny-raw-gh-comment.py - Claude Code PreToolUse hook (Bash), manager (#605).

The manager must not post with `gh issue comment`, `gh pr comment`, `gh pr review` or
`gh api .../comments` (a POST): such a comment has no [L4 claude] tag,
so the secretary queues it back as a user item (items 1626, 1694,
1700, 1701). Use tools/secretary say '#N' -F FILE instead; for a
send-back put the marker line '<!-- manager: changes -->' in the file.

Reads (gh pr view, gh api GET) and `tools/secretary say` are allowed.
Quoted strings and heredoc bodies are not run text (shell_text from
block-sudo-probes.py), so `echo "gh pr comment"` is allowed.
Workers do not run install-continuous-work.sh: they never get this.

Fails open: bad input or any error -> allow (exit 0). Exit 2 = deny,
stderr to Claude.
"""
import importlib.util
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
MSG = ("#605: raw gh comments carry no [L4 claude] tag, so the secretary "
       "queues them back as user items. Use: tools/secretary say '#N' "
       "-F FILE (a send-back: put the line '<!-- manager: changes -->' "
       "in the file).")
SEGMENT = re.compile(r"&&|\|\||[;|&\n]")
# gh in command position: optional ( and VAR=value prefixes
GH = r"^[(]*\s*(?:\w+=\S*\s+)*(?:\S*/)?gh\s+"
COMMENT = re.compile(GH + r"(?:(?:issue|pr)\s+comment|pr\s+review)(?:\s|$)")
API = re.compile(GH + r"api(?:\s|$)")
API_PATH = re.compile(r"\S*/comments(?:/\d+)?(?:[?\s]|$)")
# a body field (-f -F --field --raw-field --input) or -X POST/--method
# POST makes gh api a POST
API_POST = re.compile(
    r"(?:^|\s)(?:-[fF]\b|--(?:raw-)?field\b|--input\b"
    r"|(?:-X|--method)[=\s]*(?:POST|PATCH|PUT)\b)", re.I)


def load(name):
    spec = importlib.util.spec_from_file_location(
        name.replace("-", "_").removesuffix(".py"),
        os.path.join(HERE, name))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def is_raw_comment(command):
    text = load("block-sudo-probes.py").shell_text(command)
    text = text.replace("$(", ";").replace("`", ";")  # these run too
    for seg in SEGMENT.split(text):
        seg = seg.strip()
        if COMMENT.match(seg):
            return True
        if API.match(seg) and API_PATH.search(seg) and API_POST.search(seg):
            return True
    return False


def main():
    try:
        data = json.load(sys.stdin)
        cmd = (data.get("tool_input") or {}).get("command", "")
        if isinstance(cmd, str) and is_raw_comment(cmd):
            print(MSG, file=sys.stderr)
            return 2
    except Exception:  # fail open: never stop the manager by a bug
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
