#!/usr/bin/env python3
"""bell.py - PostToolUse hook: tell the model about a new bell (#1777).

The runner's heartbeat thread writes RUN_DIR/bell.json (heartbeat.py:
{"bell": last bell event id, "messages": count, "task": id}). This hook
compares it with RUN_DIR/bell.seen (what it already printed) and, only
when something is new, prints ONE line the model sees as extra context
(hookSpecificOutput.additionalContext, spike: wiki/reports/rebuild-spike-1728.md).
Nothing new = no output. The seen file is written BEFORE printing, so a
bell is never shown twice. Any problem = silent exit 0: a bell must never
block a tool call. Not wired into live settings yet (Phase 5).
"""
import json
import os
import sys


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            d = json.load(f)
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def bell_line(bell, seen):
    """The one line for what is new, or None."""
    parts = []
    if bell.get("bell", 0) > seen.get("bell", 0):
        parts.append("a bell rang (event %d)" % bell["bell"])
    new_msgs = bell.get("messages", 0) - seen.get("messages", 0)
    if new_msgs > 0:
        parts.append("%d new message(s)" % new_msgs)
    if not parts:
        return None
    return "BELL: " + ", ".join(parts) + ". Check the hub and the time banner."


def main():
    run_dir = os.environ.get("RUN_DIR")
    if not run_dir:
        return 0
    bell = read_json(os.path.join(run_dir, "bell.json"))
    seen_path = os.path.join(run_dir, "bell.seen")
    line = bell_line(bell, read_json(seen_path))
    if line is None:
        return 0
    try:
        tmp = seen_path + ".tmp"
        with open(tmp, "w") as f:  # plain-write: temp file, os.replace below
            json.dump({"bell": bell.get("bell", 0), "messages": bell.get("messages", 0)}, f)
        os.replace(tmp, seen_path)
    except OSError:
        return 0  # cannot remember it: stay silent rather than repeat it
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PostToolUse", "additionalContext": line}}))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:  # noqa: BLE001 - never block a tool call
        sys.exit(0)
