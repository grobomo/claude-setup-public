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
[ $rc -eq 0 ] && cok=1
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
# #172: L2 (quarantined Sonnet) triages each new user issue; its
# reply goes out on the next relay. Runs after relay so a slow L2
# never delays Claude's replies; needs only a good collect.
# Off: L1= (empty).
L1=${L1-$HERE/../../l1-support/triage-issue-with-l1}
# Stop all (#250): keep collecting and relaying, but start no Claude.
if [ -e "${STATE_DIR:-$HOME/.local/state/claude-setup}/STOP-ALL" ] && [ -n "$L1" ]; then
  log "STOP-ALL set; L2 skipped"; L1=
fi
# #461: daily cap or usage pause: check once, log one line a day
# (marker holds the date), skip both loops. Was ~1 line per issue
# per tick. Exit 3 (skipped, e.g. cap hit mid-loop) is not logged.
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
if [ -n "$L1" ] && [ "$cok" = 1 ] && why=$(timeout 60 python3 -I "$L1" capped 2>/dev/null); then
  [ "$(cat "$ST/l2-capped-day" 2>/dev/null)" = "$(date +%F)" ] || { log "L2 skipped today: $why"; date +%F > "$ST/l2-capped-day"; }
  L1=
fi
l2() { t=$(timeout 330 python3 -I "$L1" "$1" 2>&1) || { [ $? -eq 3 ] || log "L2 $1: $(echo "$t" | tail -n 1 | cut -c1-200)"; }; }
if [ -n "$L1" ] && [ "$cok" = 1 ]; then
  for ref in $(printf '%s\n' "$c" | tr ';' '\n' | awk '
    { p = ""; if ($1 ~ /^[^ ]+\/[^ ]+:$/) p = substr($1, 1, length($1) - 1)
      n = split($0, a, "#")
      for (i = 2; i <= n; i++) if (a[i] ~ /^[0-9]+ new issue/) { split(a[i], b, " "); print p "#" b[1] } }'); do
    l2 "$ref"
  done
fi
# #421: issues Claude itself opened (collect skips them) get the same
# triage. "pending" lists only untriaged ones; the daily cap still holds.
if [ -n "$L1" ] && [ "$cok" = 1 ]; then
  for ref in $(timeout 120 python3 -I "$L1" pending 2>/dev/null); do
    l2 "$ref"
  done
fi
[ $rc -eq 0 ] && date +%s > "${STATE_DIR:-$HOME/.local/state/claude-setup}/secretary-last-ok"
exit $rc
