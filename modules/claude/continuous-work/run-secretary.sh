#!/bin/sh
# run-secretary.sh: collect new user issues/comments into the queue and
# relay Claude's queued replies to GitHub. Run by secretary.timer every
# 2 min; needs no running Claude. Plan: wiki/plans/github-secretary.md.
# Logs one line per run to the shared work log only when something
# happened or failed (quiet otherwise).
HERE=$(cd "$(dirname "$0")" && pwd)
SEC=${SECRETARY:-$HERE/../../../tools/secretary}
LOG=${LOG:-${STATE_DIR:-$HOME/.local/state/claude-setup}/claude-work.log}
mkdir -p "$(dirname "$LOG")"
log() { echo "$(date '+%F %T') secretary: $*" >> "$LOG"; }
rc=0
c=$(timeout 60 python3 -I "$SEC" collect 2>&1) || { rc=1; log "collect FAILED: $(echo "$c" | tail -n 1 | cut -c1-200)"; }
# one line per repo now ("OWNER/NAME: queued N"); keep only news
c=$(printf '%s\n' "$c" | grep -vE '(^|: )queued 0$|^repo discovery: 0 new$' | paste -sd ';' -)
[ -n "$c" ] && [ $rc -eq 0 ] && log "$c"
# #167: close Verify cards whose 48 h watch passed with no reply. Only
# after a good collect, so a reply that just arrived is seen first.
BOARD=${BOARD-$HERE/../../../tools/board}
if [ -n "$BOARD" ] && [ $rc -eq 0 ]; then
  q=$(timeout 60 python3 -I "$BOARD" qa-close 2>&1) || { rc=1; log "qa-close FAILED: $(echo "$q" | tail -n 1 | cut -c1-200)"; }
  [ -n "$q" ] && [ $rc -eq 0 ] && log "qa-close: $(printf '%s\n' "$q" | paste -sd ';' -)"
fi
r=$(timeout 60 python3 -I "$SEC" relay 2>&1) || { rc=1; log "relay FAILED: $(echo "$r" | tail -n 1 | cut -c1-200)"; }
case "$r" in "relay: sent 0, failed 0") ;; *) [ $rc -eq 0 ] && log "$r" ;; esac
[ $rc -eq 0 ] && date +%s > "${STATE_DIR:-$HOME/.local/state/claude-setup}/secretary-last-ok"
exit $rc
