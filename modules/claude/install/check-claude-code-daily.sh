#!/bin/sh
# Daily: verify the Claude Code binary that ~/.local/bin/claude points
# to (auto-updates swap it). Mismatch -> ALERT file (shown at every
# session start until a human or Claude clears it after checking).
# Download failure -> log only (retried tomorrow).
# Env: VERIFY (script path), CLAUDE_LINK, STATE_DIR.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
V=${VERIFY:-$HERE/verify-claude-code-install.sh}
L=${CLAUDE_LINK:-$HOME/.local/bin/claude}
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
mkdir -p "$ST"
log() { echo "$(date '+%F %T') claude-code-verify: $*" >> "$ST/claude-work.log"; }
B=$(readlink -f "$L")
[ -f "$B" ] || { log "no binary at $L"; exit 0; }
out=$(sh "$V" "$B" 2>&1); rc=$?
case $rc in
  0) echo "$(date '+%F %T') $out" > "$ST/claude-code-verified" ;;
  3) log "$out" ;;
  *) log "ALERT: $out"
     printf '%s: the Claude Code binary failed verification: %s Do not restart Claude until checked; see modules/claude/install/README.md.\n' \
       "$(date '+%F %T %Z')" "$out" > "$ST/ALERT-claude-binary" ;;
esac
exit 0
