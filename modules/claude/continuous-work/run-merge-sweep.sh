#!/bin/sh
# Merge sweep in its own timer (#1553, P0 #1420): retarget stacked PRs
# (#516), then merge green worker PRs (#324). It used to run inside
# each wake tick and took ~265 s of it, so free workers waited for
# their next card. Run by claude-merge-sweep.timer; off unless
# MERGE_SWEEP_ENABLED=1 (same env file as claude-wake).
# A review the router writes is picked up by the next run (~2 min).
# Lock: route-merge-green-prs takes merge.lock (shared with
# hand-merge-pr, #1363), never routes.db.lock, so router runs are not
# blocked by it. Env: STATE_DIR, PROJECT_DIR, RETARGET_CMD, MERGE_CMD,
# MAIN_RED_CMD (#1592: tools/check-main-red after the sweep).
# #2813 (retire-list-phase5-pair3.md, "Wake jobs: new homes"): seven more
# steps, copied from wake-idle-claude.sh, each off unless its own flag is 1
# (same env file) and each cut by its own timeout, so a hung one never
# blocks the next. The wake copies stay until the flags are live.
#   QUEUE_CHECK_ENABLED    QUEUE_CMD      tools/check-queued-cards
#   REAP_ORPHANS_ENABLED   REAP_CMD       tools/reap-worker-orphans
#   LINT_ENV_ENABLED       LINT_ENV_CMD   tools/lint-env-files
#   BOARD_SNAPSHOT_ENABLED BOARD_CMD      board-snapshot.txt, SNAP_MAX_MIN (15)
#   BOARD_LINT_ENABLED     BOARD_CMD      board-lint.txt once a day
#   FLOW_ALARMS_ENABLED    FLOW_CMD       secretary alert, FLOW_WAKE_REPEAT_MIN (60)
#   WATCHDOG_ALERT_ENABLED SYSTEMCTL_CMD, SECRETARY_CMD, WATCHDOG_MAX_MIN (15)
set -u
[ "${MERGE_SWEEP_ENABLED:-}" = 1 ] || exit 0
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
P=${PROJECT_DIR:-$HOME/claude-setup}
LOG=$ST/claude-work.log
mkdir -p "$ST"
[ -x "$P/tools/gh-shim/gh" ] && PATH=$P/tools/gh-shim:$PATH && export PATH
log() { echo "$(date '+%F %T') merge-sweep: $*" >> "$LOG" 2>/dev/null; }
step() {
  _n=$1; shift; _t=$(date +%s)
  "$@" >> "$LOG" 2>&1; _rc=$?
  log "step $_n: $(( $(date +%s) - _t ))s rc $_rc"
  return $_rc
}
B=${BOARD_CMD-$P/tools/board}
# One job per self-call: `timeout` cuts the whole job, shell code included.
job_env() {
  LE=${LINT_ENV_CMD-$P/tools/lint-env-files}
  if [ -n "$LE" ] && [ -x "$LE" ]; then
    "$LE" 2>/dev/null | while IFS= read -r _l; do log "env lint: $_l"; done
  fi
}
job_watchdog() {
  "${SYSTEMCTL_CMD:-systemctl}" --user is-enabled -q office-watchdog.timer >/dev/null 2>&1 || return 0
  WJ=$ST/watchdog.json WS=$ST/watchdog-stale.alerted
  WM=${WATCHDOG_MAX_MIN:-15}
  [ -z "$(find "$WJ" -mmin "-$WM" 2>/dev/null)" ] || return 0
  [ -z "$(find "$WS" -mmin -360 2>/dev/null)" ] || return 0
  if [ -f "$WJ" ]; then wa="last run $(( ($(date +%s) - $(date -r "$WJ" +%s)) / 60 )) min ago"
  else wa="no watchdog.json"; fi
  touch "$WS"
  log "ALERT watchdog stopped ($wa, limit $WM min); check office-watchdog.timer"
  WSEC=${SECRETARY_CMD-$P/tools/secretary}
  [ -z "$WSEC" ] || timeout -k 5 20 "$WSEC" add-local alert "watchdog stopped ($wa)" \
    "office-watchdog.timer is enabled but watchdog.json is stale ($wa, limit $WM min). Check: systemctl --user status office-watchdog.timer office-watchdog.service" >/dev/null 2>&1 \
    || log "watchdog alert: secretary add-local failed"
}
# #4746: sync-now only when its inputs changed (sync_now_gate.py); SYNC_GATE=0 = always (tests)
sync_now() {
  if [ "${SYNC_GATE:-1}" = 0 ]; then timeout -k 5 20 "$B" sync-now >/dev/null 2>&1
  else python3 -I "$P/modules/claude/continuous-work/sync_now_gate.py" "$B" 20 >/dev/null 2>&1; fi
}
job_snapshot() {
  [ -n "$B" ] && [ -x "$B" ] || return 0
  M=${SNAP_MAX_MIN:-15}; SF=$ST/board-snapshot.full
  if [ -s "$ST/board-snapshot.txt" ] && [ -n "$(find "$SF" -mmin "-$M" 2>/dev/null)" ]; then return 0; fi
  if sync_now &&
     timeout -k 5 20 "$B" list Now Next "Waiting on user" "Pending approval" > "$ST/board-snapshot.txt.tmp" 2>/dev/null; then
    TAG=' \{[^{} ]+\}$'
    if grep -Eq "$TAG" "$ST/board-snapshot.txt" 2>/dev/null &&
       ! grep -Eq "$TAG" "$ST/board-snapshot.txt.tmp" &&
       [ -n "$(find "$SF" -mmin "-$((M * 4))" 2>/dev/null)" ]; then
      rm -f "$ST/board-snapshot.txt.tmp"
      log "board list had no tags; kept the tagged snapshot (#390)"
    else
      [ -s "$ST/board-snapshot.txt" ] && python3 -I -c '
import sys
sys.path.insert(0, sys.argv[1])
import pending_moves as p
r = lambda f: open(f, encoding="utf-8", errors="replace").read()
p.log_moves(r(sys.argv[2]), r(sys.argv[3]), sys.argv[4])' \
        "$(dirname "$0")/../../phase5" "$ST/board-snapshot.txt" \
        "$ST/board-snapshot.txt.tmp" "$ST/pending-moves.jsonl" 2>/dev/null
      mv -f "$ST/board-snapshot.txt.tmp" "$ST/board-snapshot.txt"
      touch "$SF"
    fi
  else
    rm -f "$ST/board-snapshot.txt.tmp"
  fi
}
job_lint() {
  [ -n "$B" ] && [ -x "$B" ] || return 0
  DAY=$(date +%F); LT=$ST/board-lint.try
  [ "$(cat "$ST/board-lint.day" 2>/dev/null)" != "$DAY" ] || return 0
  [ -z "$(find "$LT" -mmin "-${LINT_RETRY_MIN:-60}" 2>/dev/null)" ] || return 0
  touch "$LT"
  if timeout -k 5 20 "$B" lint > "$ST/board-lint.txt.tmp" 2>/dev/null; then
    echo "$DAY" > "$ST/board-lint.day"
    if [ -s "$ST/board-lint.txt.tmp" ]; then mv -f "$ST/board-lint.txt.tmp" "$ST/board-lint.txt"
    else rm -f "$ST/board-lint.txt.tmp"; fi
  else
    rm -f "$ST/board-lint.txt.tmp"
  fi
}
# Flow alarms: a secretary alert (not a typed wake line), own stamp so it
# repeats only when the set changes or after FLOW_WAKE_REPEAT_MIN.
job_flow() {
  FC=${FLOW_CMD-$P/tools/flow-line}
  [ -n "$FC" ] && [ -x "$FC" ] || return 0
  fb=$(timeout -k 5 20 "$FC" alarms 2>/dev/null | sed -n 's/^ALARM \([a-z0-9_]*\): \(.*\) target \([^;]*\);.*/\1 (\2, target \3)/p' | paste -sd'|' | sed 's/|/, /g')
  [ -n "$fb" ] || return 0
  FS=$ST/flow-alerted
  if [ "$(sed -n 1p "$FS" 2>/dev/null)" = "$fb" ] &&
     [ -n "$(find "$FS" -mmin "-${FLOW_WAKE_REPEAT_MIN:-60}" 2>/dev/null)" ]; then return 0; fi
  FSEC=${SECRETARY_CMD-$P/tools/secretary}
  [ -z "$FSEC" ] || timeout -k 5 20 "$FSEC" add-local alert "flow target broken" \
    "flow target broken: $fb; run tools/flow-line facts and fix the cause" >/dev/null 2>&1 \
    || { log "flow alert: secretary add-local failed"; return 0; }
  printf '%s\n' "$fb" > "$FS"
}
if [ "${1:-}" = --job ]; then
  case ${2:-} in
    env) job_env ;; watchdog) job_watchdog ;; snapshot) job_snapshot ;;
    lint) job_lint ;; flow) job_flow ;;
  esac
  exit 0
fi
# opt NAME FLAG SECS CMD...: run one optional step if FLAG is 1 (OPT_TIMEOUT_SECS
# replaces SECS, for tests); its timeout
# or failure is logged and never stops the next step.
opt() {
  _n=$1; _f=$2; _s=$3; shift 3
  eval "[ \"\${$_f:-}\" = 1 ]" || return 0
  step "$_n" timeout -k 2 "${OPT_TIMEOUT_SECS:-$_s}" "$@" || log "$_n failed (rc $?)"
}
RC=${RETARGET_CMD-$P/tools/retarget-stacked-prs}
step retarget timeout -k 10 300 "$RC" || log "retarget failed (rc $?)"
MC=${MERGE_CMD-$P/tools/route-merge-green-prs}
step sweep timeout -k 10 300 "$MC" || log "merge sweep failed (rc $?)"
# #1592: a red main after a PR merge files one revert card (best effort)
step main-red timeout -k 10 120 "${MAIN_RED_CMD-$P/tools/check-main-red}" || log "main-red check failed (rc $?)"
# #2813: jobs moved over from the wake tick, each behind its own flag.
opt env-lint LINT_ENV_ENABLED 30 sh "$0" --job env
opt watchdog WATCHDOG_ALERT_ENABLED 40 sh "$0" --job watchdog
opt board-snapshot BOARD_SNAPSHOT_ENABLED 90 sh "$0" --job snapshot
opt board-lint BOARD_LINT_ENABLED 40 sh "$0" --job lint
opt queue QUEUE_CHECK_ENABLED 300 "${QUEUE_CMD-$P/tools/check-queued-cards}"
opt reap REAP_ORPHANS_ENABLED 60 "${REAP_CMD-$P/tools/reap-worker-orphans}"
opt flow-alarms FLOW_ALARMS_ENABLED 60 sh "$0" --job flow
exit 0
