#!/usr/bin/env python3
"""dispatch.py - one Claude Code hook for every role (#1758).

Reads the hook JSON on stdin and CLAUDE_ROLE from the environment,
looks the role up in policy.json (HOOK_POLICY overrides the path)
and answers: allow (exit 0), deny (exit 2, reason on stderr),
context (reason on stdout, exit 0), count (log only).
Unset role = operator; unknown role = the safe default in
lib/policy.py. Any crash (bad JSON, bad table, bug) follows
"onFailure" of the policy (default "block": exit 2); "allow" only
if the file says so. Deny hits and errors append a line to
HOOK_SPOOL_DIR/hooks.log (no hub call). Not wired into any live
settings yet (Phase 5).
HOOK_MODE=shadow (shadow.py): log "would deny: ROW", allow (#1772).
"""
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
from lib import policy as P  # noqa: E402
import shadow  # noqa: E402

DEFAULT_POLICY = os.path.join(HERE, "policy.json")


def spool(line):
    d = os.environ.get("HOOK_SPOOL_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup/pain-spool")
    try:
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "hooks.log"), "a",
                  encoding="ascii", errors="replace") as f:
            f.write("%d %s\n" % (time.time(), line))
    except OSError:
        pass  # a full disk must not change the decision


def load_policy():
    path = os.environ.get("HOOK_POLICY") or DEFAULT_POLICY
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return {}  # no table yet: safe default and operator-default
    # any other error (bad JSON, unreadable) raises -> onFailure


def main():
    on_failure = "block"
    try:
        pol = load_policy()
        on_failure = pol.get("onFailure", "block")
        data = json.load(sys.stdin)
        if not isinstance(data, dict):
            raise ValueError("hook input is not an object")
        action, row, reason, role = P.decide(pol, os.environ, data)
        spool("%s %s %s %s %s" % (role, data.get("hook_event_name"),
                                  data.get("tool_name"), action, row))
        if action == "deny" and shadow.is_shadow(os.environ):
            spool(shadow.would_deny(row))  # #1772: log, then allow
            return 0
        if action == "deny":
            print(reason or "denied by " + row, file=sys.stderr)
            return 2
        if action == "context" and reason:
            print(reason)
        return 0
    except Exception as e:  # noqa: BLE001 - the point is to catch all
        spool("ERROR %s: %s" % (type(e).__name__, e))
        if shadow.is_shadow(os.environ):
            spool(shadow.would_block(type(e).__name__))
            return 0
        if on_failure == "allow":
            return 0
        print("hook dispatcher failed (%s): blocked" %
              type(e).__name__, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
