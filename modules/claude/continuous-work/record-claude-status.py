#!/usr/bin/env python3
"""record-claude-status.py - Claude Code PreToolUse hook (all tools).

Saves what Claude is doing right now, for the status line in the
todo app (#132, wiki/plans/claude-status-line.md). No model call:
a Bash call's own `description` is already a plain status line.

Writes STATE_DIR/status/NAME.json: {"name", "time", "text"}.
NAME = $CLAUDE_STATUS_NAME or the login name. Keeps only short text
(80 chars) and file BASE names: never commands or full paths.

Input: hook JSON on stdin. Always exits 0 and prints nothing
(never blocks or slows work). Source:
https://code.claude.com/docs/en/hooks (PreToolUse input).
Env (tests): STATE_DIR, CLAUDE_STATUS_NAME.
"""
import getpass
import json
import os
import sys
import time

VERBS = {"Edit": "Editing", "Write": "Writing", "Read": "Reading",
         "NotebookEdit": "Editing"}


def status_text(tool, inp):
    """One short line for this tool call, or None to keep the old one."""
    if tool == "Bash":
        # no description: generic line, so an old one never lingers
        return inp.get("description") or "Running a command"
    if tool in VERBS:
        name = os.path.basename(str(inp.get("file_path") or ""))
        return f"{VERBS[tool]} {name}" if name else None
    if tool == "Agent":
        return "Helper: " + str(inp.get("description") or "task")
    if tool in ("WebSearch", "WebFetch"):
        return "Searching the web"
    return None  # small tools (ToolSearch...) keep the last line


def main():
    try:
        data = json.load(sys.stdin)
        text = status_text(data.get("tool_name") or "",
                           data.get("tool_input") or {})
    except (ValueError, AttributeError):
        return
    if not text:
        return
    text = " ".join(str(text).split())[:80]
    name = os.environ.get("CLAUDE_STATUS_NAME") or getpass.getuser()
    d = os.path.join(os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup"), "status")
    os.makedirs(d, mode=0o700, exist_ok=True)
    p = os.path.join(d, name + ".json")
    tmp = p + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump({"name": name, "time": int(time.time()),
                   "text": text}, f)
    os.replace(tmp, p)


if __name__ == "__main__":
    try:
        main()
    except OSError:
        pass
    sys.exit(0)
