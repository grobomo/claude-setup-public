#!/usr/bin/env python3
"""context-size.py - PostToolUse hook: stop the run for a handoff (#1777).

Spike (wiki/reports/rebuild-spike-1728.md, item 3): no hook input carries a
token count, so read the transcript (transcript_path), take the LAST
assistant message's usage (input + cache read + cache creation tokens) and,
at CONTEXT_LIMIT (default 70000) or more, print
{"continue": false, "stopReason": ...}. The run then ends with
terminal_reason "hook_stopped" and exit 0; the runner starts a fresh run
from the handoff. Needs session persistence ON (no_session_persistence
false in the role file). A missing or unreadable transcript is logged to
RUN_DIR/context-size.log and never stops the run (spike caveat 1); the
run caps are the backstop. Not wired into live settings yet (Phase 5).
"""
import json
import os
import sys

LIMIT = 70000


def last_usage_tokens(path):
    """Tokens in the last assistant message, or None if there is none."""
    last = None
    with open(path, encoding="utf-8") as f:
        for ln in f:
            try:
                e = json.loads(ln)
            except ValueError:
                continue
            u = e.get("message", {}).get("usage") if isinstance(e, dict) and \
                isinstance(e.get("message"), dict) else None
            if e.get("type") == "assistant" and isinstance(u, dict):
                last = sum(int(u.get(k) or 0) for k in (
                    "input_tokens", "cache_read_input_tokens",
                    "cache_creation_input_tokens"))
    return last


def note(msg):
    d = os.environ.get("RUN_DIR")
    if d:
        try:
            with open(os.path.join(d, "context-size.log"), "a") as f:  # plain-write: append-only log
                f.write(msg + "\n")
        except OSError:
            pass


def main():
    limit = int(os.environ.get("CONTEXT_LIMIT") or LIMIT)
    data = json.load(sys.stdin)
    path = data.get("transcript_path") if isinstance(data, dict) else None
    try:
        n = last_usage_tokens(path)
    except (OSError, TypeError):
        n = None
    if n is None:
        note("no usable transcript: %r" % (path,))
        return 0
    if n < limit:
        return 0
    note("context %d >= %d: stop for handoff" % (n, limit))
    print(json.dumps({"continue": False, "stopReason":
                      "handoff: context is %d tokens (limit %d)" % (n, limit)}))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:  # noqa: BLE001 - a hook error must not stop the run
        note("error %s: %s" % (type(e).__name__, e))
        sys.exit(0)
