#!/bin/bash
# deadman-real-alert.sh (#1910, plan rebuild-phase-2 step 7): the manager runs it after the
# install. Stops the pings and expects the REAL alert on every channel (a GitHub issue, an
# ntfy message) within 37 min; then repeats with one channel blocked: the others must still
# alert, the blocked one must not, and after the unblock it must catch up (the check retries
# a pending channel). The pings are always started again (trap). Exit 0 / 1 miss / 64 bad setup.
#
# Every action is a command in a variable, run with eval (the dry run uses fakes):
#   DM_STOP_CMD    "sudo systemctl stop clock.timer"   stop the pings (a sudo step)
#   DM_START_CMD   "sudo systemctl start clock.timer"  start them again (the trap)
#   DM_LAST_PING_CMD   prints the epoch seconds of the last good ping
#   DM_CHANNELS    newline separated NAME=CMD. CMD exits 0 once the alert of this outage is
#                  visible on that channel; it gets DM_SINCE (epoch seconds of the stop) in the
#                  environment so it ignores older alerts. First line is the channel that is
#                  blocked in round 2 (examples: "ntfy=curl -s ...", "github=gh issue list ...").
#   DM_BLOCK_CMD / DM_UNBLOCK_CMD   make the first channel fail / work again
#   DM_RESET_CMD   after each round: clear the outage so the next round starts clean
# Optional: DM_NOW_CMD, DM_SLEEP_CMD (sleep 60), DM_TICK_CMD (run once per poll), DM_ALERT_MAX_S
# (2220: 37 min), DM_TIMEOUT_S (2700), DM_CATCHUP_S (300: after the unblock, one check run),
# DM_WALL_MAX_S (real seconds for the whole run, default 2 x (TIMEOUT + CATCHUP) + 600): the
# poll loops stop there even if DM_NOW_CMD never moves (#3428). DM_NOW_CMD must print a number.

NOW_CMD=${DM_NOW_CMD:-date +%s}
SLEEP_CMD=${DM_SLEEP_CMD:-sleep 60}
ALERT_MAX=${DM_ALERT_MAX_S:-2220}
TIMEOUT=${DM_TIMEOUT_S:-2700}
CATCHUP=${DM_CATCHUP_S:-300}
WALL_MAX=${DM_WALL_MAX_S:-$((2 * (TIMEOUT + CATCHUP) + 600))}

for v in DM_STOP_CMD DM_START_CMD DM_LAST_PING_CMD DM_CHANNELS DM_BLOCK_CMD DM_UNBLOCK_CMD DM_RESET_CMD; do
    if [ -z "${!v}" ]; then
        echo "deadman-real-alert: $v is not set (see the header)" >&2
        exit 64
    fi
done
# now: sets NOW from DM_NOW_CMD; not a number is a bad setup (exit 64), not a hang (#3428)
now() {
    NOW=$(eval "$NOW_CMD")
    case $NOW in *[!0-9]* | "") echo "deadman-real-alert: DM_NOW_CMD printed '$NOW', not epoch seconds" >&2; exit 64 ;; esac
}
# over_wall: true once the run used more than WALL_MAX real seconds (bash SECONDS, not the fake clock)
over_wall() { [ "$SECONDS" -gt "$WALL_MAX" ]; }

names=() cmds=()
while IFS= read -r line; do
    [ -z "$line" ] && continue
    names+=("${line%%=*}") cmds+=("${line#*=}")
done <<< "$DM_CHANNELS"
[ "${#names[@]}" -ge 2 ] || { echo "deadman-real-alert: DM_CHANNELS needs at least 2 channels" >&2; exit 64; }

stopped=0 started=0 blocked=0 sleeper=""
# shellcheck disable=SC2317  # called through trap
cleanup() {
    if [ "$blocked" = 1 ]; then
        blocked=0
        echo "trap: unblocking the channel"
        eval "$DM_UNBLOCK_CMD" || echo "trap: UNBLOCK FAILED, undo it by hand" >&2
    fi
    if [ "$stopped" = 1 ] && [ "$started" = 0 ]; then
        started=1
        echo "trap: starting the pings again"
        eval "$DM_START_CMD" || echo "trap: START FAILED, start the units by hand" >&2
    fi
}
# shellcheck disable=SC2317  # called through trap
on_signal() {
    [ -n "$sleeper" ] && kill "$sleeper" 2>/dev/null
    echo "deadman-real-alert: interrupted" >&2
    exit 130
}
trap cleanup EXIT
trap on_signal INT TERM HUP
nap() { eval "$SLEEP_CMD" & sleeper=$!; wait "$sleeper"; sleeper=""; }

fails=0
miss() { echo "MISS: $1"; fails=$((fails + 1)); }
seen() { ( export DM_SINCE=$since; eval "${cmds[$1]}" >/dev/null 2>&1 ); }

# wait until channels listed in $1 (indexes) all show the alert; prints the time each was seen
wait_alerts() {
    local want=$1 i t
    declare -gA at=()
    while :; do
        [ -n "$DM_TICK_CMD" ] && eval "$DM_TICK_CMD" >/dev/null 2>&1
        now; t=$NOW
        for i in $want; do
            [ -z "${at[$i]}" ] && seen "$i" && at[$i]=$t
        done
        local n=0; for i in $want; do [ -n "${at[$i]}" ] && n=$((n + 1)); done
        # shellcheck disable=SC2086  # $want is a space separated list
        [ "$n" -eq "$(set -- $want; echo $#)" ] && return 0
        [ $((t - t_ping)) -gt "$TIMEOUT" ] && return 1
        if over_wall; then miss "wall-clock cap: ${WALL_MAX}s (DM_WALL_MAX_S) passed while waiting for alerts"; return 1; fi
        nap
    done
}

round() {   # round NUMBER BLOCKED(0|1)
    local r=$1 blk=$2 i all=""
    for i in "${!names[@]}"; do all="$all $i"; done
    echo "== round $r: stop the pings$([ "$blk" = 1 ] && echo ", channel ${names[0]} blocked")"
    now; since=$NOW
    t_ping=$(eval "$DM_LAST_PING_CMD")
    case $t_ping in *[!0-9]* | "") echo "deadman-real-alert: last ping is not a number" >&2; exit 64 ;; esac
    if [ "$blk" = 1 ]; then eval "$DM_BLOCK_CMD" || { echo "block command failed" >&2; exit 64; }; blocked=1; fi
    stopped=1 started=0
    eval "$DM_STOP_CMD" || { echo "deadman-real-alert: stop command failed" >&2; exit 64; }
    local others=""
    for i in "${!names[@]}"; do [ "$blk" = 1 ] && [ "$i" = 0 ] && continue; others="$others $i"; done
    if wait_alerts "$others"; then
        for i in $others; do
            d=$((at[$i] - t_ping))
            echo "  alert on ${names[$i]} +${d}s after the last ping"
            [ "$d" -le "$ALERT_MAX" ] || miss "round $r: ${names[$i]} alerted after ${d}s (max $ALERT_MAX)"
        done
    else
        for i in $others; do [ -z "${at[$i]}" ] && miss "round $r: no alert on ${names[$i]} within $((TIMEOUT / 60)) min"; done
    fi
    if [ "$blk" = 1 ]; then
        seen 0 && miss "round $r: blocked channel ${names[0]} shows an alert"
        eval "$DM_UNBLOCK_CMD"; blocked=0
        echo "  channel ${names[0]} unblocked, waiting for the retry"
        now; t_un=$NOW
        while ! seen 0; do
            [ -n "$DM_TICK_CMD" ] && eval "$DM_TICK_CMD" >/dev/null 2>&1
            if over_wall; then miss "wall-clock cap: ${WALL_MAX}s (DM_WALL_MAX_S) passed while waiting for the catch-up"; break; fi
            now
            if [ $((NOW - t_un)) -gt "$CATCHUP" ]; then miss "round $r: ${names[0]} did not catch up within ${CATCHUP}s of the unblock"; break; fi
            nap
        done
    fi
    started=1
    eval "$DM_START_CMD" || echo "start command failed" >&2
    eval "$DM_RESET_CMD" || miss "round $r: reset command failed"
}

round 1 0
round 2 1

[ "$fails" = 0 ] && echo "DEADMAN ALERT TEST PASSED" || echo "DEADMAN ALERT TEST FAILED: $fails missed check(s)"
exit $((fails > 0))
