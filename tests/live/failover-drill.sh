#!/bin/bash
# failover-drill.sh (#2072, plan rebuild-phase-8 sections 3, 5, 8): the real failover drill (X-F6).
# Stop the main host's hub and clock, wait for the alert on every channel, run the promotion on
# the VPS, check the epoch and the fence, always start the main host's units again (trap).
# Prints a timeline. Exit 0 all targets met, 1 a target missed, 64 bad setup.
# Targets: alert at most 37 min after the last ping, promoted hub at most 60 min after the alert,
# the epoch exactly one higher, a stale write refused.
# After a real promotion the main hub is fenced: run takeback before it takes writes again.
#
# Every action is a command in a variable, run with eval (as in restore-drill.sh), so the dry
# run (failover-drill-dry-run.sh) sets them to fakes. The manager sets them for the real drill
# (placeholders below):
#   DRILL_STOP_CMD     "sudo systemctl stop UNIT1 UNIT2"   stop the main hub and clock
#   DRILL_START_CMD    "sudo systemctl start UNIT1 UNIT2"  start them again (the trap)
#   DRILL_LAST_PING_CMD    prints the epoch seconds of the last good ping
#   DRILL_EPOCH_CMD    "ssh USER@VPS get"   prints the epoch (run before and after)
#   DRILL_PROMOTE_CMD  "ssh USER@VPS promote --go --old-host-off WHO"; exit 0 = promoted
#   DRILL_STALE_CMD    sends one write with the old epoch to the VPS hub; exit 0 = refused
#   DRILL_ALERT_DIRS   space separated dirs of the file channels to watch
# Optional: DRILL_NOW_CMD (date +%s), DRILL_SLEEP_CMD (sleep 60), DRILL_TICK_CMD (run once per
# poll), DRILL_ALERT_MAX_S (2220), DRILL_PROMOTE_MAX_S (3600), DRILL_ALERT_TIMEOUT_S (2700).

NOW_CMD=${DRILL_NOW_CMD:-date +%s}
SLEEP_CMD=${DRILL_SLEEP_CMD:-sleep 60}
ALERT_MAX=${DRILL_ALERT_MAX_S:-2220}
PROMOTE_MAX=${DRILL_PROMOTE_MAX_S:-3600}
ALERT_TIMEOUT=${DRILL_ALERT_TIMEOUT_S:-2700}

for v in DRILL_STOP_CMD DRILL_START_CMD DRILL_LAST_PING_CMD DRILL_EPOCH_CMD DRILL_PROMOTE_CMD DRILL_STALE_CMD DRILL_ALERT_DIRS; do
    if [ -z "${!v}" ]; then
        echo "failover-drill: $v is not set (see the header)" >&2
        exit 64
    fi
done

now() { eval "$NOW_CMD"; }

started=0 restarted=0 sleeper=""
# shellcheck disable=SC2317  # called through trap
restart_units() {
    [ "$started" = 1 ] && [ "$restarted" = 0 ] || return 0
    restarted=1
    echo "trap: starting the main host's units again"
    eval "$DRILL_START_CMD" || echo "trap: START FAILED, start the units by hand" >&2
}
# shellcheck disable=SC2317  # called through trap
on_signal() {
    [ -n "$sleeper" ] && kill "$sleeper" 2>/dev/null
    echo "failover-drill: interrupted" >&2
    exit 130
}
trap restart_units EXIT
trap on_signal INT TERM HUP

nap() { eval "$SLEEP_CMD" & sleeper=$!; wait "$sleeper"; sleeper=""; }

fails=0
miss() { echo "MISS: $1"; fails=$((fails + 1)); }

t_ping=$(eval "$DRILL_LAST_PING_CMD")
epoch_before=$(eval "$DRILL_EPOCH_CMD")
case $t_ping$epoch_before in *[!0-9]* | "") echo "failover-drill: ping or epoch is not a number" >&2; exit 64 ;; esac

started=1                     # from here the trap restarts the units
t_stop=$(now)
echo "step: stop the main host's units"
eval "$DRILL_STOP_CMD" || { echo "failover-drill: stop command failed" >&2; exit 64; }

echo "step: wait for the alert on every channel"
declare -A seen
t_alert=""
while :; do
    [ -n "$DRILL_TICK_CMD" ] && eval "$DRILL_TICK_CMD" >/dev/null 2>&1
    t=$(now)
    for d in $DRILL_ALERT_DIRS; do
        if [ -z "${seen[$d]}" ] && compgen -G "$d/alert-*.txt" >/dev/null; then seen[$d]=$t; fi
    done
    # shellcheck disable=SC2086  # the dirs are a space separated list
    n_dirs=$(set -- $DRILL_ALERT_DIRS; echo $#)
    [ "${#seen[@]}" -ge "$n_dirs" ] && { t_alert=$t; break; }
    if [ $((t - t_ping)) -gt "$ALERT_TIMEOUT" ]; then
        miss "no alert on every channel within $((ALERT_TIMEOUT / 60)) min of the last ping"
        break
    fi
    nap
done

t_start="" t_done="" promoted=0
if [ -n "$t_alert" ]; then
    t_start=$(now)
    echo "step: promote the VPS"
    out=$(eval "$DRILL_PROMOTE_CMD" 2>&1); rc=$?
    t_done=$(now)
    echo "$out" | tail -n 5
    if [ "$rc" = 0 ]; then promoted=1; else miss "promote failed (exit $rc)"; fi
fi

if [ "$promoted" = 1 ]; then
    epoch_after=$(eval "$DRILL_EPOCH_CMD")
    echo "epoch: before $epoch_before, after $epoch_after"
    [ "$epoch_after" = $((epoch_before + 1)) ] 2>/dev/null || miss "epoch is $epoch_after, wanted $((epoch_before + 1))"
    echo "step: send one write with the old epoch"
    eval "$DRILL_STALE_CMD" >/dev/null 2>&1 || miss "the stale write was not refused"
fi

echo "timeline (seconds after the last good ping):"
echo "  last good ping      +0     epoch $t_ping"
echo "  main units stopped  +$((t_stop - t_ping))"
for d in $DRILL_ALERT_DIRS; do
    [ -n "${seen[$d]}" ] && echo "  alert on $d  +$((seen[$d] - t_ping))" || echo "  alert on $d  NONE"
done
[ -n "$t_start" ] && echo "  promote started     +$((t_start - t_ping))"
[ -n "$t_done" ] && echo "  promote finished    +$((t_done - t_ping))"

if [ -n "$t_alert" ]; then
    delay=$((t_alert - t_ping))
    echo "alert delay ${delay}s"
    [ "$delay" -le "$ALERT_MAX" ] || miss "alert came ${delay}s after the last ping (max $ALERT_MAX)"
    took=$((t_done - t_alert))
    echo "promotion took ${took}s after the alert"
    [ "$took" -le "$PROMOTE_MAX" ] || miss "promotion took ${took}s after the alert (max $PROMOTE_MAX)"
fi

[ "$fails" = 0 ] && echo "DRILL PASSED" || echo "DRILL FAILED: $fails missed target(s)"
exit $((fails > 0))
