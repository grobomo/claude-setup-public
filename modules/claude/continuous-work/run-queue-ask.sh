#!/bin/sh
# run-queue-ask.sh: run `approval-queue queue-ask` (#683) so a card
# moved to Pending approval gets its gsu plan staged and ONE ask on
# the "Approval queue" issue without anyone calling it by hand
# (#671: queue-ask had no caller; the user typed gsu, "No sudo plan").
# Run by the clock user job queue-ask (#2528), each cleanups run. queue-ask itself compares the
# card-set hash with the last ask: same set -> no new comment.
# Logs one line per run to $STATE_DIR/queue-ask.log. A failure gets
# ONE secretary alert (local item); the next alert only when the
# error text changes or after a good run (state: queue-ask-failing).
# Env: REPO (default: REPO= line of board.env), BOARD_CONFIG,
# APPROVAL_QUEUE_CMD, SECRETARY, STATE_DIR.
HERE=$(cd "$(dirname "$0")" && pwd)
AQ=${APPROVAL_QUEUE_CMD:-$HERE/../../../tools/approval-queue}
SEC=${SECRETARY:-$HERE/../../../tools/secretary}
CONF=${BOARD_CONFIG:-$HOME/.config/claude-setup/board.env}
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
LOG=$ST/queue-ask.log
FAILING=$ST/queue-ask-failing
mkdir -p "$ST"
log() { echo "$(date '+%F %T') queue-ask: $*" >> "$LOG"; }
if [ -z "${REPO:-}" ]; then
  REPO=$(sed -n 's/^REPO=//p' "$CONF" 2>/dev/null | tail -n 1)
fi
if [ -n "$REPO" ]; then
  export REPO
  out=$(timeout 300 python3 -I "$AQ" queue-ask 2>&1); rc=$?
else
  out="no REPO= in $CONF"; rc=2
fi
# one line: the last line of the output (the result or the error)
line=$(printf '%s\n' "$out" | tail -n 1 | cut -c1-200)
if [ $rc -eq 0 ]; then
  log "ok: $line"
  rm -f "$FAILING"
  exit 0
fi
# #1823: keep the whole refused output; the log line names the file
KEPT=$ST/kept-output; mkdir -p "$KEPT"
kf=$(mktemp "$KEPT/queue-ask-XXXXXX.txt" 2>/dev/null) && printf '%s\n' "$out" > "$kf"
log "FAILED (exit $rc): $line (full output: ${kf:-not kept})"
if [ "$(cat "$FAILING" 2>/dev/null)" != "$line" ]; then
  body=$(printf 'approval-queue queue-ask exit %s.\n\n%s\n\nPending approval cards get no staged plan and no ask until this is fixed (log: %s).' "$rc" "$(printf '%s\n' "$out" | tail -n 15)" "$LOG")
  if python3 -I "$SEC" add-local alert "queue-ask failed: $line" "$body" >/dev/null 2>&1; then
    printf '%s\n' "$line" > "$FAILING"
  else
    log "alert not queued (secretary add-local failed): retry next run"
  fi
fi
exit 1
