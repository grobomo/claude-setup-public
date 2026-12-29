#!/usr/bin/env python3
"""require-memory-enforcer.py - Claude Code PreToolUse hook (Write|Edit).

Global rule 3 ("Enforce principles"): every principle the user gives
gets an automatic check where one is possible, and the memory file
names it. This hook checks writes to a Claude memory file
(.claude/projects/*/memory/*.md, not MEMORY.md). If its frontmatter
says `type: feedback`, the body must keep a line

    Enforced by: REPO/PATH | dl-KEY | none: WHY (3+ words)

For an Edit the file is checked as it would read after the edit.
Card #4004 (part of #1728), decision 0277.

Input: hook JSON on stdin. Exit 2 = deny; stderr is shown to Claude.
Exit 0 = allow. Any parse or read error allows (fail open, like every
hook here; lesson 602: a slow hook fails open anyway, so keep it fast).
"""
import json
import re
import sys

MEMORY = re.compile(r"/\.claude/projects/[^/]+/memory/[^/]+\.md$")
FRONT = re.compile(r"\A---\n(.*?)\n---\n?(.*)\Z", re.S)
FEEDBACK = re.compile(r"^\s*type:\s*['\"]?feedback['\"]?\s*$", re.M)
LINE = re.compile(r"^[\s>*_-]*Enforced by:[*_]*\s*(.*)$", re.M)
PATH = re.compile(r"[\w.-]+/[\w./-]*[\w-]")
DL = re.compile(r"\bdl-[0-9a-f]{4,}\b")
NONE = re.compile(r"^none:\s*(\S+\s+){2,}\S")

MSG = ("DENIED: a feedback memory must name its enforcer (rule 3). "
       "Add a body line 'Enforced by: REPO/PATH', 'Enforced by: "
       "dl-KEY' or 'Enforced by: none: WHY (3+ words)' (#4004).")


def is_memory(path):
    return bool(MEMORY.search(path or "")) and \
        not path.endswith("/MEMORY.md")


def ok(text):
    """True if text is not a feedback memory, or names its enforcer."""
    m = FRONT.match(text.replace("\r\n", "\n"))
    if not m or not FEEDBACK.search(m.group(1)):
        return True
    for v in LINE.findall(m.group(2)):
        v = v.strip()
        if NONE.match(v) or DL.search(v) or PATH.search(v):
            return True
    return False


def after(tool, ti):
    """File text after the tool runs, or None if unknown."""
    if tool == "Write":
        return ti.get("content")
    if tool == "Edit":
        with open(ti["file_path"], encoding="utf-8") as f:
            old = f.read()
        a, b = ti.get("old_string", ""), ti.get("new_string", "")
        if a not in old:
            return None  # the Edit itself will fail
        return old.replace(a, b) if ti.get("replace_all") \
            else old.replace(a, b, 1)
    return None


def main():
    try:
        d = json.load(sys.stdin)
        ti = d.get("tool_input") or {}
        if not is_memory(ti.get("file_path", "")):
            return 0
        text = after(d.get("tool_name", ""), ti)
    except Exception:  # fail open: never break normal work
        return 0
    if text is None or ok(text):
        return 0
    print(MSG, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
