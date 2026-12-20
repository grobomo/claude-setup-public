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
RC=${RETARGET_CMD-$P/tools/retarget-stacked-prs}
step retarget timeout -k 10 300 "$RC" || log "retarget failed (rc $?)"
MC=${MERGE_CMD-$P/tools/route-merge-green-prs}
step sweep timeout -k 10 300 "$MC" || log "merge sweep failed (rc $?)"
# #1592: a red main after a PR merge files one revert card (best effort)
step main-red timeout -k 10 120 "${MAIN_RED_CMD-$P/tools/check-main-red}" || log "main-red check failed (rc $?)"
exit 0
