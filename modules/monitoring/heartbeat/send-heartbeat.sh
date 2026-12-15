#!/bin/sh
# send-heartbeat.sh: proves the server is alive. Rewrites the body of
# one GitHub issue with the current time; check-heartbeat.py (run on
# GitHub every 3 h) alerts when that time gets old. Plan:
# wiki/plans/heartbeat.md (card #46).
# Env (from ~/.config/claude-setup/heartbeat.env): HEARTBEAT_REPO
# (OWNER/REPO), HEARTBEAT_ISSUE (number), HEARTBEAT_WORKFLOW (optional,
# e.g. check-heartbeat.yml: re-enabled if GitHub turned it off for
# inactivity). GH (default gh).
# Body has no hostname, IP or username (rule 8). One REST call (+1 with
# HEARTBEAT_WORKFLOW).
set -eu
: "${HEARTBEAT_REPO:?set HEARTBEAT_REPO=OWNER/REPO}"
: "${HEARTBEAT_ISSUE:?set HEARTBEAT_ISSUE=number}"
GH=${GH:-gh}
now=$(date +%s)
# Age of the oldest GitHub item Claude has not closed (secretary), or none.
qoldest() {
  sec=${SECRETARY_CMD-$(cd "$(dirname "$0")/../../.." && pwd)/tools/secretary}
  st=$(timeout 10 "$sec" status 2>/dev/null) || { echo none; return; }
  echo "$st" | sed -n 's/.*oldest \([0-9][0-9]*\) min.*/\1/p' | grep . || echo none
}

# Claude login state (#99). Only loggedIn + loginExpiresAt are kept:
# the JSON also holds email and org, which must never leave the server.
login() {
  cb=${CLAUDE_BIN:-$(command -v claude || echo /usr/bin/claude)}
  [ -x "$cb" ] || { printf 'unknown none'; return; }
  timeout 20 "$cb" auth status 2>/dev/null | python3 -Ic '
import json, sys
from datetime import datetime
try: j = json.load(sys.stdin)
except Exception: print("unknown none"); sys.exit()
e = j.get("loginExpiresAt")
try: e = str(int(datetime.fromisoformat(e.replace("Z", "+00:00")).timestamp()))
except Exception: e = "none"
print("yes" if j.get("loggedIn") is True else "no", e)'
}

lg=$(login); [ -n "$lg" ] || lg="unknown none"
pct() { df -P "$1" 2>/dev/null | awk 'NR==2{print $5}'; }
body="Updated by the server every 15 minutes (send-heartbeat.sh).
If this time gets old, check-heartbeat opens a server-down issue.

last-seen-epoch: $now
last-seen-utc: $(date -u -d "@$now" '+%Y-%m-%dT%H:%M:%SZ')
disk-root-used: $(pct /)
disk-home-used: $(pct "$HOME")
queue-last-ok-epoch: $(cat "${STATE_DIR:-$HOME/.local/state/claude-setup}/secretary-last-ok" 2>/dev/null || echo none)
queue-oldest-min: $(qoldest)
health-last-run: $(cat "${STATE_DIR:-$HOME/.local/state/claude-setup}/health-last-run" 2>/dev/null || echo none)
claude-login: ${lg% *}
claude-login-expires-epoch: ${lg#* }"
"$GH" api -X PATCH "repos/$HEARTBEAT_REPO/issues/$HEARTBEAT_ISSUE" \
  -f body="$body" >/dev/null
echo "heartbeat sent: $now"
# Keep the watcher on: in a public repo GitHub disables scheduled
# workflows after 60 days without activity (GitHub docs,
# disabling-and-enabling-a-workflow). Only that state is undone; a
# manual disable is the user's choice. Never fails the heartbeat.
if [ -n "${HEARTBEAT_WORKFLOW:-}" ]; then
  wf=$("$GH" api "repos/$HEARTBEAT_REPO/actions/workflows/$HEARTBEAT_WORKFLOW" --jq .state 2>/dev/null) || wf=unknown
  case "$wf" in
    active) ;;
    disabled_inactivity)
      if "$GH" workflow enable "$HEARTBEAT_WORKFLOW" -R "$HEARTBEAT_REPO" >/dev/null 2>&1; then
        echo "watcher $HEARTBEAT_WORKFLOW re-enabled (GitHub turned it off after 60 days without activity)"
      else echo "watcher $HEARTBEAT_WORKFLOW is off (inactivity) and could not be re-enabled" >&2; fi ;;
    *) echo "watcher $HEARTBEAT_WORKFLOW state: $wf (not changed)" >&2 ;;
  esac
fi
