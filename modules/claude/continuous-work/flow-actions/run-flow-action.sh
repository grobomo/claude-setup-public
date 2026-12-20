#!/bin/bash
# run-flow-action.sh ACTION [ALARM]: the alarm actions of tools/flow-line
# (#1654). flow-line runs $FLOW_ACTIONS_DIR/ACTION ALARM when an alarm
# fires; each ACTION file there is a one-line call to this script.
# Every action: starts its stage without waiting, does nothing if the
# stage already runs, exits 0, logs one line to
# $XDG_STATE_HOME/claude-setup/flow-actions.log (and stdout).
# Test hooks: FLOW_ACTION_SYSTEMCTL, FLOW_ACTION_SYSTEMD_RUN,
# FLOW_ACTION_BUSY (commands), FLOW_ACTION_ENV (claude-wake.env).
ACT=${1:?usage: run-flow-action.sh ACTION [ALARM]}
ALARM=${2:--}
ROOT=$(cd "$(dirname "$0")/../../../.." && pwd)
ST=${XDG_STATE_HOME:-$HOME/.local/state}/claude-setup
LOG=$ST/flow-actions.log
SC=${FLOW_ACTION_SYSTEMCTL:-systemctl}
SR=${FLOW_ACTION_SYSTEMD_RUN:-systemd-run}
WENV=${FLOW_ACTION_ENV:-$HOME/.config/claude-setup/claude-wake.env}
mkdir -p "$ST"
say() {
  echo "$(date -u +%FT%TZ) $ACT ($ALARM): $*" | tee -a "$LOG"
  exit 0
}
on() { grep -qx "$1=1" "$WENV" 2>/dev/null; }
case $ACT in
  card-writer-tick|card-writer-p0)
    # The card writer is a step of the router (#1593): one pass now.
    # Its own unit name is the lock; the router's flock on routes.db
    # keeps it off a claude-wake pass that runs at the same time.
    on ROUTE_ENABLED || say "skipped: ROUTE_ENABLED is not 1"
    U=flow-card-writer
    "$SC" --user is-active --quiet "$U" && say "skipped: $U already runs"
    "$SR" --user --no-block --collect --unit="$U" \
      -p "EnvironmentFile=-$WENV" \
      timeout -k 10 960 "$ROOT/tools/route-cards-to-workers" \
      >/dev/null 2>&1 || say "failed: systemd-run $U"
    say "started router pass ($U)" ;;
  merger-run-now)
    # start on an active oneshot unit is a no-op (systemctl(1)).
    U=claude-merge-sweep.service
    "$SC" --user is-active --quiet "$U" && say "skipped: $U already runs"
    "$SC" --user start --no-block "$U" >/dev/null 2>&1 \
      || say "failed: start $U"
    say "started $U" ;;
  error-tick-report)
    # Which router step makes the error ticks (#1595), into the log.
    B=${FLOW_ACTION_BUSY:-$ROOT/tools/measure-worker-busy}
    R=$(timeout 60 "$B" --hours 1 --causes 2>&1 | grep -i error \
      | tr -s ' \n' ' ' | cut -c1-300)
    say "error causes last 1 h: ${R:-none}" ;;
  shrink-batch)
    say "no-op: batch ratio has no source yet (A2 merger log)" ;;
  manager-action-card)
    say "no-op: manager actions have no source yet (B6 hooks)" ;;
  *) say "unknown action" ;;
esac
