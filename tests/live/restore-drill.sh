#!/bin/bash
# restore-drill.sh (#1846, plan rebuild-phase-7 section 3): the real restore drill.
# Stop the main host's hub and clock, wait for the alert on every channel, run the
# restore on the VPS, check the targets, always start the main host's units again.
# Prints a timeline. Exit 0 all targets met, 1 a target missed, 64 bad setup.
# Targets: alert at most 37 min after the last ping (deadman timer is 1 min, limit
# 35), restored hub at most 60 min after the alert, event id within the lag allowed.
#
# Nothing here is hard-wired to a host or to sudo: every action is a command in a
# variable, run with eval. The dry run (restore-drill-dry-run.sh) sets them to fakes.
# For the real drill the manager sets them (examples use placeholders):
#   DRILL_STOP_CMD   "sudo systemctl stop UNIT1 UNIT2"   stop the main hub and clock
#   DRILL_START_CMD  "sudo systemctl start UNIT1 UNIT2"  start them again (the trap)
#   DRILL_LAST_PING_CMD   prints the epoch seconds of the last good ping
#   DRILL_MAIN_EVENT_CMD  prints the main hub's last event id (run before the stop)
#   DRILL_RESTORE_CMD     "ssh USER@VPS modules/restore/restore-hub"; must print
#                         the final line "restored event=N age=SEC"
#   DRILL_ALERT_DIRS      space separated dirs of the file channels to watch
# Optional: DRILL_NOW_CMD (date +%s), DRILL_SLEEP_CMD (sleep 60), DRILL_TICK_CMD
# (run once per poll, e.g. a deadman-check run in the harness), DRILL_ALERT_MAX_S
# (2220), DRILL_RESTORE_MAX_S (3600), DRILL_ALERT_TIMEOUT_S (2700),
# DRILL_EVENT_LAG_MAX (0: events the restored hub may be behind the main hub).

NOW_CMD=${DRILL_NOW_CMD:-date +%s}
SLEEP_CMD=${DRILL_SLEEP_CMD:-sleep 60}
ALERT_MAX=${DRILL_ALERT_MAX_S:-2220}
RESTORE_MAX=${DRILL_RESTORE_MAX_S:-3600}
ALERT_TIMEOUT=${DRILL_ALERT_TIMEOUT_S:-2700}
LAG_MAX=${DRILL_EVENT_LAG_MAX:-0}

for v in DRILL_STOP_CMD DRILL_START_CMD DRILL_LAST_PING_CMD DRILL_MAIN_EVENT_CMD DRILL_RESTORE_CMD DRILL_ALERT_DIRS; do
    if [ -z "${!v}" ]; then
        echo "restore-drill: $v is not set (see the header)" >&2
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
    echo "restore-drill: interrupted" >&2
    exit 130
}
trap restart_units EXIT
trap on_signal INT TERM HUP

# sleep in the background and wait, so a signal is handled at once
nap() { eval "$SLEEP_CMD" & sleeper=$!; wait "$sleeper"; sleeper=""; }

fails=0
miss() { echo "MISS: $1"; fails=$((fails + 1)); }

t_ping=$(eval "$DRILL_LAST_PING_CMD")
main_event=$(eval "$DRILL_MAIN_EVENT_CMD")
case $t_ping$main_event in *[!0-9]* | "") echo "restore-drill: ping or event id is not a number" >&2; exit 64 ;; esac

started=1                     # from here the trap restarts the units
t_stop=$(now)
echo "step: stop the main host's units"
eval "$DRILL_STOP_CMD" || { echo "restore-drill: stop command failed" >&2; exit 64; }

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

restored_line="" t_start="" t_done=""
if [ -n "$t_alert" ]; then
    t_start=$(now)
    echo "step: start the restore"
    out=$(eval "$DRILL_RESTORE_CMD" 2>&1); rc=$?
    t_done=$(now)
    echo "$out" | tail -n 5
    restored_line=$(echo "$out" | grep -E '^restored event=[0-9]+ age=[0-9]+$' | tail -n 1)
    if [ "$rc" != 0 ] || [ -z "$restored_line" ]; then
        miss "restore-hub failed (exit $rc, no 'restored event=' line)"
    fi
fi

echo "timeline (seconds after the last good ping):"
echo "  last good ping      +0     epoch $t_ping"
echo "  main units stopped  +$((t_stop - t_ping))"
for d in $DRILL_ALERT_DIRS; do
    [ -n "${seen[$d]}" ] && echo "  alert on $d  +$((seen[$d] - t_ping))" || echo "  alert on $d  NONE"
done
[ -n "$t_start" ] && echo "  restore-hub started +$((t_start - t_ping))"
[ -n "$t_done" ] && echo "  restored hub answers +$((t_done - t_ping))"

if [ -n "$t_alert" ]; then
    delay=$((t_alert - t_ping))
    side=over; [ "$delay" -le "$ALERT_MAX" ] && side=under
    echo "alert delay ${delay}s ($side the $((ALERT_MAX / 60)) min limit)"
    [ "$delay" -le "$ALERT_MAX" ] || miss "alert came ${delay}s after the last ping (max $ALERT_MAX)"
    took=$((t_done - t_alert))
    echo "restore took ${took}s after the alert"
    [ "$took" -le "$RESTORE_MAX" ] || miss "restore took ${took}s after the alert (max $RESTORE_MAX)"
    ev=${restored_line#restored event=}; ev=${ev%% *}
    if [ -n "$ev" ]; then
        echo "event ids: main $main_event, restored $ev"
        [ $((main_event - ev)) -le "$LAG_MAX" ] || miss "restored event $ev is behind main $main_event by more than $LAG_MAX"
    fi
fi

[ "$fails" = 0 ] && echo "DRILL PASSED" || echo "DRILL FAILED: $fails missed target(s)"
exit $((fails > 0))
