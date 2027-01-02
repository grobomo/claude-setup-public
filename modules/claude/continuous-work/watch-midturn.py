#!/usr/bin/env python3
"""watch-midturn.py - Claude Code PostToolUse hook (#4988, part of #4747).

The manager saw due watch notes only at a stop or at session start, so a
long turn never showed them (RCA 0238). After any tool call this hook adds
one line to the context when a watch note is due:
  WATCH: N due: ID OWNER QUOTE(60); ...
At most once per WATCH_MIDTURN_EVERY_MIN (10). Manager only: a headless
`claude -p` run (workers) prints nothing. Fails open and silent.
Env (tests): STATE_DIR, MANAGER_WATCH_DIR, WATCH_MIDTURN_EVERY_MIN,
REMIND_HEADLESS (1 = headless, 0 = interactive).
"""
import importlib.util
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.realpath(__file__))


def load(name, fn):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, fn))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main():
    try:
        json.load(sys.stdin)
        forced = os.environ.get("REMIND_HEADLESS")
        if (forced == "1") if forced in ("0", "1") else load("k", "keep-working-on-stop.py").headless():
            return 0
        text = load("w", "watch_notes.py").midturn_text()
        if not text:
            return 0
        st = os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")
        mark = os.path.join(st, "watch-midturn-last")
        try:
            every = int(os.environ.get("WATCH_MIDTURN_EVERY_MIN", "10"))
        except ValueError:
            every = 10
        try:
            if time.time() - os.path.getmtime(mark) < every * 60:
                return 0
        except OSError:
            pass
        os.makedirs(st, exist_ok=True)
        with open(mark, "w", encoding="utf-8") as f:  # plain-write: rate-limit stamp, mtime is the state
            f.write(time.strftime("%Y-%m-%dT%H:%M:%S\n"))
        print(json.dumps({"hookSpecificOutput": {"hookEventName": "PostToolUse",
                                                  "additionalContext": text}}))
    except Exception:  # fail open and silent
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
