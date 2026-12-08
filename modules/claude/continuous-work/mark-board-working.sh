#!/bin/sh
# UserPromptSubmit hook: the user sent a message, so Claude is working.
# Removes the idle flag (wake timer) and keeps the user's last 5
# messages (state/user-messages.txt) for the Stop judge. Prints nothing
# (stdout would go into Claude's context).
# Source: https://code.claude.com/docs/en/hooks (UserPromptSubmit).
# Env (tests): STATE_DIR.
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
mkdir -p "$ST"
# a turn starts: Claude is no longer idle (see wake-idle-claude.sh)
rm -f "$ST/claude-idle"
# keep the user's last 5 messages, one line each, for the Stop judge
python3 -I -c '
import json, sys, time
p = sys.argv[1]
try:
    msg = json.load(sys.stdin).get("prompt") or ""
except ValueError:
    sys.exit(0)
if not msg.strip():
    sys.exit(0)
line = time.strftime("%H:%M ") + " / ".join(l.strip() for l in msg.splitlines() if l.strip())[:600]
try:
    old = open(p, encoding="utf-8").read().splitlines()
except OSError:
    old = []
open(p, "w", encoding="utf-8").write("\n".join((old + [line])[-5:]) + "\n")
' "$ST/user-messages.txt" 2>/dev/null || true
exit 0
