#!/usr/bin/env python3
"""require-task-line.py - Claude Code PreToolUse hook, manager (#571).

The manager must work on a card: before Bash, Edit, Write,
NotebookEdit or Agent, the task line (tools/doing, written to
STATE_DIR/status/NAME.task by record-claude-status.py) must be set.
With no task line, only the commands that pick or read a card run:
tools/doing, tools/board, tools/secretary, gh issue view/list,
git status/log (and head, tail, grep as pipe filters).

Skipped: headless `claude -p` runs (keep-working-on-stop.py
headless()). Workers do not run install-continuous-work.sh, so they
never get this hook.

Fails open: unreadable hook input or any error -> allow (exit 0), so
a bug here never stops the manager. Exit 2 = deny, stderr to Claude.
Env (tests): STATE_DIR, CLAUDE_STATUS_NAME, TASK_LINE_HEADLESS
(1 = act as headless, 0 = act as interactive).
"""
import getpass
import importlib.util
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
MSG = ('#571: no task line. Set a card first: tools/doing "#N phrase" '
       '(a phrase with no #N opens or reuses its card).')
# Commands that may run with no task line (each segment must match).
ALLOWED = re.compile(
    r"^(?:\S*/)?(?:tools/(?:doing|board|secretary)(?:\s|$)"
    r"|gh\s+issue\s+(?:view|list)(?:\s|$)"
    r"|git\s+(?:-C\s+\S+\s+)?(?:status|log)(?:\s|$)"
    r"|(?:head|tail|grep)(?:\s|$))")  # read-only pipe filters
SEGMENT = re.compile(r"&&|\|\||[;|\n]")
CD = re.compile(r"^cd(?:\s|$)")


def load(name):
    p = os.path.join(HERE, name)
    spec = importlib.util.spec_from_file_location(
        name.replace("-", "_").removesuffix(".py"), p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def headless():
    forced = os.environ.get("TASK_LINE_HEADLESS")
    if forced in ("0", "1"):
        return forced == "1"
    return load("keep-working-on-stop.py").headless()


def task_set():
    name = os.environ.get("CLAUDE_STATUS_NAME") or getpass.getuser()
    st = os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")
    try:
        with open(os.path.join(st, "status", name + ".task"),
                  encoding="utf-8") as f:
            return bool(str(json.load(f).get("task") or "").strip())
    except (OSError, ValueError, AttributeError):
        return False


def allowed_command(command):
    """True when every run segment is cd or an allowed command."""
    text = load("block-sudo-probes.py").shell_text(command)
    # shell_text puts a quoted string's ends on lines of their own
    segs = [s.strip() for s in SEGMENT.split(text)
            if s.strip().strip("\"'")]
    return bool(segs) and all(
        CD.match(s) or ALLOWED.match(s) for s in segs)


def main():
    try:
        data = json.load(sys.stdin)
    except (ValueError, OSError):
        return 0
    try:
        if task_set() or headless():
            return 0
        tool = data.get("tool_name", "")
        if tool == "Bash" and allowed_command(
                (data.get("tool_input") or {}).get("command", "")):
            return 0
        print(MSG, file=sys.stderr)
        return 2
    except Exception:  # fail open: never stop the manager by a bug
        return 0


if __name__ == "__main__":
    sys.exit(main())
