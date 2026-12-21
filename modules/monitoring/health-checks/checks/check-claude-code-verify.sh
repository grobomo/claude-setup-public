#!/bin/sh
# check-claude-code-verify.sh (#1870, folded from the daily timer):
# runs check-claude-code-daily.sh (verifies the Claude binary against
# the signed manifest), then fails (exit 1) when it left the ALERT file
# $STATE_DIR/ALERT-claude-binary. A download failure only logs.
# Env: DAILY (script path), STATE_DIR (tests).
here=$(cd "$(dirname "$0")" && pwd)
d=${DAILY:-$here/../../../claude/install/check-claude-code-daily.sh}
st=${STATE_DIR:-$HOME/.local/state/claude-setup}
sh "$d" || { echo "daily check script failed"; exit 1; }
if [ -f "$st/ALERT-claude-binary" ]; then
  head -c 300 "$st/ALERT-claude-binary"; echo; exit 1
fi
echo "ok"
