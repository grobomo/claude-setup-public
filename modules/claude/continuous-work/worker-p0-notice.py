#!/usr/bin/env python3
"""worker-p0-notice.py - worker PreToolUse hook: deliver a P0 notice once.

The router (tools/route-cards-to-workers, plan p0-all-hands.md "P0 v2"
step 1, #544) writes ~/.local/state/claude-setup/p0-notice, JSON
{"card", "p0", "text"}, into a worker's home when a P0 asks it to save
its work. A `claude -p` worker has no way to receive a message, so this
hook denies ONE tool call and gives the text as the reason; Claude
reads it and acts.

Once per notice: the file is renamed to p0-notice.shown (rename is
atomic, so two parallel tool calls cannot both deliver). No file, a
file that is not JSON with a text, or a lost rename race: print
nothing, exit 0, the tool call goes on. Never raises, never slows work.
Source: https://code.claude.com/docs/en/hooks (PreToolUse decision
control: permissionDecision "deny" + permissionDecisionReason).
Env (tests): STATE_DIR (default ~/.local/state/claude-setup).
"""
import json
import os
import sys


def main():
    state = os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")
    p = os.path.join(state, "p0-notice")
    try:
        with open(p) as f:
            text = str(json.load(f)["text"])[:1000]
        os.rename(p, p + ".shown")  # the claim: only one caller wins
    except (OSError, ValueError, KeyError, TypeError):
        return
    json.dump({"hookSpecificOutput": {"hookEventName": "PreToolUse",
                                      "permissionDecision": "deny",
                                      "permissionDecisionReason": text}}, sys.stdout)


if __name__ == "__main__":
    try:
        main()
    except Exception:  # noqa: BLE001 - a hook must never break a worker
        pass
    sys.exit(0)
