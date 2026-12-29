#!/usr/bin/env python3
"""require-task-line.py - Claude Code PreToolUse hook, manager (#571).

The manager must work on a card: before Bash, Edit, Write,
NotebookEdit or Agent, the task line (tools/doing, written to
STATE_DIR/status/NAME.task by record-claude-status.py) must be set.
With no task line, only the commands that pick or read a card run:
tools/doing, tools/board, tools/secretary, gh issue view/list,
git status/log (and head, tail, grep as pipe filters).
#626: the task line's card must also be in Now (or Queued, which
the next sync-now pulls in), read from the local board snapshot
(board-snapshot.txt, `#N [Status] title`). Else (Verify, Parked,
Done, a PR: not in the snapshot) the same commands only. A
secretary hand-off line is exempt. Fails open when the snapshot is
missing or older than SNAP_MAX_S (a stale board must not block).

#1925: once the board switch is new (tools/cutover is-new board) the
task-line files are no longer written (#1858), so a missing task line
cannot deny: exit 0. old, or a switch that cannot be read, keeps the
rules above. Env (tests): CUTOVER_STATE.

Skipped: headless `claude -p` runs (keep-working-on-stop.py
headless()). Workers do not run install-continuous-work.sh, so they
never get this hook.

Fails open: unreadable hook input or any error -> allow (exit 0), so
a bug here never stops the manager. Exit 2 = deny, stderr to Claude.
Env (tests): STATE_DIR, CLAUDE_STATUS_NAME, TASK_LINE_HEADLESS
(1 = act as headless, 0 = act as interactive), BOARD_SNAPSHOT.
"""
import getpass
import importlib.util
import json
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.realpath(__file__))
MSG = ('#571: no task line. Set a card first: tools/doing "#N phrase" '
       '(a phrase with no #N opens or reuses its card).')
OFF_NOW = ('#626: your task card #{n} is not in Now (board: {col}). '
           'Run tools/doing "#N phrase" on a Now card.')
TAKEN = ('#626: card #{n} is {who}\'s (their task line leads with '
         'it). Run tools/doing on your own Now card.')
# #626: the wake timer rewrites the snapshot every 15 min (full list)
# and tools/board on every move; 20 min = one missed refresh allowed.
SNAP_MAX_S = 1200
PULLABLE = ("Now", "Queued")  # Queued: the next sync-now makes it Now
HAND_TAIL = "reading your comment"  # record-claude-status.py hand-off
# Commands that may run with no task line (each segment must match).
ALLOWED = re.compile(
    r"^(?:\S*/)?(?:tools/(?:doing|board|secretary)(?:\s|$)"
    r"|gh\s+issue\s+(?:view|list)(?:\s|$)"
    r"|git\s+(?:-C\s+\S+\s+)?(?:status|log)(?:\s|$)"
    r"|(?:head|tail|grep)(?:\s|$))")  # read-only pipe filters
SEGMENT = re.compile(r"&&|\|\||[;|\n]")
CD = re.compile(r"^cd(?:\s|$)")
# #718: what follows a closing quote: only harmless redirects (fd
# copies like 2>&1, or output to /dev/null), no file writes.
REDIRECTS = re.compile(
    r"(?:\d*>&\d+|\d*>>?\s*/dev/null)(?:\s+(?:\d*>&\d+|\d*>>?\s*/dev/null))*")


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


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")


def task_line():
    """The task line text, "" if none or unreadable."""
    name = os.environ.get("CLAUDE_STATUS_NAME") or getpass.getuser()
    try:
        with open(os.path.join(state_dir(), "status", name + ".task"),
                  encoding="utf-8") as f:
            return str(json.load(f).get("task") or "").strip()
    except (OSError, ValueError, AttributeError):
        return ""


def card_column(n, now=None):
    """#626: #N's column in the board snapshot: "Now", "Queued", ...;
    "" = not listed (Verify, Parked, Done, a PR, not on the board);
    None = unknown (no snapshot, or older than SNAP_MAX_S)."""
    p = os.environ.get("BOARD_SNAPSHOT") or os.path.join(
        state_dir(), "board-snapshot.txt")
    try:
        if (now or time.time()) - os.path.getmtime(p) > SNAP_MAX_S:
            return None
        with open(p, encoding="utf-8") as f:
            lines = f.read().splitlines()
    except OSError:
        return None
    m = next((re.match(r"#(\d+) \[([^\]]*)\]", x) for x in lines
              if x.split(" ", 1)[0] == f"#{n}"), None)
    return m.group(2) if m else ""


def owner(n, now=None):
    """#626: the other agent whose fresh task line leads with #n."""
    return load("record-claude-status.py").owner(n, now)


def off_now(task):
    """#626: deny text when the task card is known not to be in Now
    or Queued, else None (no #N, hand-off, unknown board: allow)."""
    m = re.match(r"#(\d+)", task)
    if not m or task.endswith(HAND_TAIL) or \
            load("record-claude-status.py").load_by() == "hand":
        return None
    who = owner(m.group(1))
    if who:
        return TAKEN.format(n=m.group(1), who=who)
    col = card_column(m.group(1))
    if col is None or col in PULLABLE:
        return None
    return OFF_NOW.format(n=m.group(1),
                          col=col or "Verify, Parked, Done or a PR")


def allowed_command(command):
    """True when every run segment is cd or an allowed command."""
    text = load("block-sudo-probes.py").shell_text(command)
    # shell_text puts a quoted string's ends on lines of their own,
    # so `tools/doing "x" 2>&1` leaves a tail segment `" 2>&1` (#718)
    segs = [s.strip() for s in SEGMENT.split(text)
            if s.strip().strip("\"'")]
    return bool(segs) and all(
        CD.match(s) or ALLOWED.match(s)
        or REDIRECTS.fullmatch(s.lstrip("\"'").strip())
        for s in segs)


def switched_off():
    """#1925: board switch new or retired -> no task line is written,
    so none is required. Unreadable switch reads old (cutover.get)."""
    sys.path.insert(0, os.path.join(HERE, "..", "..", "cutover"))
    import cutover
    return cutover.is_new("board")


def main():
    try:
        data = json.load(sys.stdin)
    except (ValueError, OSError):
        return 0
    try:
        if switched_off():
            return 0
        task = task_line()
        why = off_now(task) if task else MSG
        if why is None or headless():
            return 0
        tool = data.get("tool_name", "")
        if tool == "Bash" and allowed_command(
                (data.get("tool_input") or {}).get("command", "")):
            return 0
        print(why, file=sys.stderr)
        return 2
    except Exception:  # fail open: never stop the manager by a bug
        return 0


if __name__ == "__main__":
    sys.exit(main())
