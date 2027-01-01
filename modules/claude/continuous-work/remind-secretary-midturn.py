#!/usr/bin/env python3
"""remind-secretary-midturn.py - Claude Code PostToolUse hook (#580).

Items reach the manager only at a stop (keep-working-on-stop.py) or
when it is idle (wake-idle-claude.sh). In a long busy turn neither
fires (item 1211 waited 114 min against a 60 min limit). After any
tool call this hook reads the local secretary DB (read-only, no model
call, no gh) and, when the oldest open item is older than
SECRETARY_REMIND_AFTER_MIN (30) and no reminder went out in the last
SECRETARY_REMIND_EVERY_MIN (10), adds one short note to the context:
only a count and an age, never GitHub text (same wording rule as
wake-idle-claude.sh).

"Open" and "oldest" are the same as `tools/secretary status`: status
'given' or ready 'waiting' (a reminder ages from its due time).

Adds context only; blocks nothing. Fails open and silent: no DB, no
table, unreadable input, a headless `claude -p` run -> prints nothing,
exit 0.
Env (tests): SECRETARY_DB, STATE_DIR, SECRETARY_REMIND_AFTER_MIN,
SECRETARY_REMIND_EVERY_MIN, SECRETARY_LIMIT_MIN,
REMIND_HEADLESS (1 = act as headless, 0 = interactive).
"""
import datetime
import importlib.util
import json
import os
import sqlite3
import sys
import time

HERE = os.path.dirname(os.path.realpath(__file__))
DEFAULT_DB = os.path.expanduser("~/.local/state/claude-setup/secretary.db")
UTC = datetime.timezone.utc
FMT = "%Y-%m-%dT%H:%M:%SZ"


def env_int(name, default):
    try:
        return int(os.environ.get(name, default))
    except ValueError:
        return default


def headless():
    forced = os.environ.get("REMIND_HEADLESS")
    if forced in ("0", "1"):
        return forced == "1"
    spec = importlib.util.spec_from_file_location(
        "keep_working_on_stop", os.path.join(HERE, "keep-working-on-stop.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.headless()


def open_items(db, now):
    """(count, age in minutes of the oldest), or (0, 0). Read-only."""
    if not os.path.exists(db):
        return 0, 0
    c = sqlite3.connect(f"file:{db}?mode=ro", uri=True, timeout=1)
    try:
        n, old = c.execute(
            "SELECT count(*), min(COALESCE(due, created)) FROM items "
            "WHERE status='given' OR (status='waiting' AND "
            "(due IS NULL OR due <= ?))", (now.strftime(FMT),)).fetchone()
    finally:
        c.close()
    if not n or not old:
        return 0, 0
    t = datetime.datetime.strptime(old, FMT).replace(tzinfo=UTC)
    return n, max(0, int((now - t).total_seconds() // 60))


def message(n, age, limit):
    return (f"Secretary: {n} item(s) from the user, oldest {age} min "
            f"(limit {limit}). Finish this step, then run "
            "tools/secretary next.")


def main():
    try:
        json.load(sys.stdin)
    except (ValueError, OSError):
        return 0
    try:
        if headless():
            return 0
        now = datetime.datetime.now(UTC)
        n, age = open_items(os.environ.get("SECRETARY_DB") or DEFAULT_DB, now)
        if not n or age <= env_int("SECRETARY_REMIND_AFTER_MIN", 30):
            return 0
        st = os.environ.get("STATE_DIR") or os.path.expanduser(
            "~/.local/state/claude-setup")
        mark = os.path.join(st, "secretary-midturn-last")
        try:
            if time.time() - os.path.getmtime(mark) < \
                    env_int("SECRETARY_REMIND_EVERY_MIN", 10) * 60:
                return 0
        except OSError:
            pass
        os.makedirs(st, exist_ok=True)
        with open(mark, "w", encoding="utf-8") as f:
            f.write(now.strftime(FMT) + "\n")
        print(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PostToolUse",
            "additionalContext": message(
                n, age, env_int("SECRETARY_LIMIT_MIN", 60))}}))
    except Exception:  # fail open and silent
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
