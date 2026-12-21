#!/usr/bin/env python3
"""dispatch.py - role hook dispatcher (#1758, rebuild Phase 4 step 5).

One script for every hook event. Reads the event JSON on stdin and the
role from CLAUDE_ROLE: unset = operator, a role with no rows = the safe
default (see lib/roles.py, lib/policy.py). Exit 2 + reason on stderr
denies (the Claude Code hook protocol); exit 0 allows.

Fails closed on PreToolUse: bad input or any crash denies (exit 2), as
the settings snippet's onFailure "block" does for a crash or timeout of
the process itself. Other events fail open (a Stop hook that blocks on a
bug would trap a run). Sensors: deny hits and errors append one JSON
line to STATE_DIR/pain-spool/hooks.jsonl; no hub call. Nothing is wired
into live settings here (Phase 5).
"""
import json
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from lib import policy, roles  # noqa: E402


def spool(env, kind, role, detail):
    d = os.path.join(env.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup"), "pain-spool")
    try:
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "hooks.jsonl"), "a", encoding="utf-8") as f:
            f.write(json.dumps({"t": int(time.time()), "kind": kind,
                                "role": role, "detail": detail[:200]}) + "\n")
    except OSError:
        pass  # a full disk must not change the decision


def run(stdin, stderr, env):
    """Returns the exit code."""
    event = ""
    try:
        data = json.load(stdin)
        event = data.get("hook_event_name", "")
        role, pol = roles.effective_role(env)
        verdict, reason = policy.decide(pol, event, data, env)
    except Exception as e:  # noqa: BLE001 - fail closed below
        spool(env, "hook.error", env.get("CLAUDE_ROLE", ""), repr(e))
        if event in ("", "PreToolUse"):
            print("hook error, call blocked: %s" % type(e).__name__,
                  file=stderr)
            return 2
        return 0
    if verdict == "deny":
        spool(env, "hook.deny", role, reason)
        print(reason, file=stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(run(sys.stdin, sys.stderr, os.environ))
