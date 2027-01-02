#!/usr/bin/env python3
"""nudge-manager-hand-work.py - PreToolUse hook (Bash), manager (#4683).

The user, 2026-12-31: "is there any way to automate that task or delegate
it to a worker? can we add a hook that reminds you to look for ways to
automate and delegate?" The deny guard (#4380) blocks clear hand work.
This hook never blocks: for gray-zone chores it adds context (hook JSON
hookSpecificOutput.additionalContext, exit 0) once per chore kind per
session:
  ci-log       gh run view ... --log / --log-failed, gh run download
  code-search  grep / rg / sed -n over tools/ modules/ tests/ (find a fix)
  pr-text      gh pr review / gh pr comment (writing review text)
Not nudged: tools/delegate, tools/secretary, tools/board and the rest.
Each nudge appends "ISO-time kind" to NUDGE_LOG (tools/count-hand-chores
counts them per day). State: NUDGE_DIR (default ~/.local/state/
manager-nudge), file SESSION_ID.seen. Fails open and silent on bad input.
Installed only in the manager's settings (install-manager-hand-work-guard.sh).
"""
import datetime
import json
import os
import re
import sys

SEGMENT = re.compile(r"&&|\|\||[;|&\n]")
KINDS = [
    ("ci-log", re.compile(
        r"^\s*gh\s+run\s+(?:view\b.*--log|download\b)")),
    ("pr-text", re.compile(r"^\s*gh\s+pr\s+(?:review|comment)\b")),
    ("code-search", re.compile(
        r"^\s*(?:grep|rg|egrep|sed\s+-n)\b.*\b(?:tools|modules|tests)/")),
]
TEXT = {
    "ci-log": "reading a CI log",
    "code-search": "searching repo code to find a fix",
    "pr-text": "writing PR review text",
}


def state_dir():
    return os.environ.get("NUDGE_DIR") or os.path.expanduser(
        "~/.local/state/manager-nudge")


def kind_of(command):
    for seg in SEGMENT.split(command):
        for kind, rx in KINDS:
            if rx.match(seg):
                return kind
    return None


def first_time(session, kind):
    d = state_dir()
    os.makedirs(d, exist_ok=True)
    safe = re.sub(r"[^A-Za-z0-9_.-]", "_", session or "none")
    path = os.path.join(d, safe + ".seen")
    try:
        with open(path, encoding="utf-8") as f:
            if kind in f.read().split():
                return False
    except OSError:
        pass
    with open(path, "a", encoding="utf-8") as f:
        f.write(kind + "\n")
    with open(os.path.join(d, "nudges.log"), "a", encoding="utf-8") as f:
        f.write(datetime.datetime.now(datetime.timezone.utc).isoformat()
                + " " + kind + "\n")
    return True


def main():
    try:
        data = json.load(sys.stdin)
        if data.get("tool_name") != "Bash":
            return 0
        cmd = (data.get("tool_input") or {}).get("command", "")
        kind = kind_of(cmd) if isinstance(cmd, str) else None
        if kind and first_time(data.get("session_id"), kind):
            msg = (f"This looks like hand work ({TEXT[kind]}): can a tool or "
                   f"a worker do it? File it with tools/delegate "
                   "(shown once per kind per session).")
            print(json.dumps({"hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "additionalContext": msg}}))
    except Exception:  # fail open and silent
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
