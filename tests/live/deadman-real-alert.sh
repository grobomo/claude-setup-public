#!/bin/bash
# deadman-real-alert.sh (#1910, plan rebuild-phase-2 section 4, E4 live): the manager runs it ONCE after
# the install. Round 1 stops the pings and expects one real alert on the GitHub channel and one on the
# second channel (ntfy). Round 2 blocks the second channel first: the GitHub alert must still come and,
# once the block is lifted, the blocked channel must catch up on the next check (a failed channel is
# retried, a failing channel never stops the others). The trap always starts the units again and
# lifts the block. Exit 0 all met, 1 a target missed, 64 bad setup. It takes about 1.5 hours.
# Every action is a command in a variable, run with eval (the dry run uses fakes). Placeholders only:
#   DA_STOP_CMD / DA_START_CMD   stop / start the main host's clock timer (this stops the pings)
#   DA_LAST_PING_CMD             prints the epoch seconds of the last good ping
#   DA_GITHUB_CMD / DA_NTFY_CMD  print how many messages of kind $DA_KIND (alert or recovered) the
#                                channel got since $DA_SINCE (epoch), e.g. by listing issues or the topic
#   DA_BLOCK_CMD / DA_UNBLOCK_CMD  make the second channel fail / work again (e.g. remove / restore its secret)
# Optional: DA_NOW_CMD (date +%s), DA_SLEEP_CMD (sleep 60), DA_ALERT_MAX_S (2220: alert at most 37 min
# after the last ping), DA_TIMEOUT_S (2700), DA_RETRY_MAX_S (300: catch-up after the unblock).
NOW_CMD=${DA_NOW_CMD:-date +%s}
SLEEP_CMD=${DA_SLEEP_CMD:-sleep 60}
ALERT_MAX=${DA_ALERT_MAX_S:-2220}
TIMEOUT=${DA_TIMEOUT_S:-2700}
RETRY_MAX=${DA_RETRY_MAX_S:-300}
for v in DA_STOP_CMD DA_START_CMD DA_LAST_PING_CMD DA_GITHUB_CMD DA_NTFY_CMD DA_BLOCK_CMD DA_UNBLOCK_CMD; do
    [ -n "${!v}" ] || { echo "deadman-real-alert: $v is not set (see the header)" >&2; exit 64; }
done
now() { eval "$NOW_CMD"; }
count() { DA_KIND=$2 DA_SINCE=$3 bash -c "${!1}" 2>/dev/null; }   # count CMDVAR KIND SINCE

# sleep in the background and wait, so a signal is handled at once (lesson 1846)
sleeper=""
nap() { eval "$SLEEP_CMD" & sleeper=$!; wait "$sleeper"; sleeper=""; }

fails=0 stopped=0 blocked=0
miss() { echo "MISS: $1"; fails=$((fails + 1)); }
# shellcheck disable=SC2317  # called through trap
cleanup() {
    [ "$blocked" = 1 ] && { echo "trap: lifting the channel block"; eval "$DA_UNBLOCK_CMD" || echo "trap: UNBLOCK FAILED, restore the secret by hand" >&2; }
    [ "$stopped" = 1 ] && { echo "trap: starting the clock again"; eval "$DA_START_CMD" || echo "trap: START FAILED, start the units by hand" >&2; }
}
# shellcheck disable=SC2317
on_signal() { [ -n "$sleeper" ] && kill "$sleeper" 2>/dev/null; echo "deadman-real-alert: interrupted" >&2; exit 130; }
trap cleanup EXIT
trap on_signal INT TERM HUP

# wait_for CMDVAR KIND SINCE LIMIT_S: poll until the channel has >= 1 message; sets w to the seconds waited (or -1); no $(...): a signal must reach the wait at once
wait_for() {
    local t0 t
    t0=$(now)
    while :; do
        n=$(count "$1" "$2" "$3"); [ "${n:-0}" -ge 1 ] && { w=$(($(now) - t0)); return; }
        t=$(( $(now) - t0 )); [ "$t" -lt "$4" ] || { w=-1; return; }
        nap
    done
}

# round NAME BLOCK(0|1)
round() {
    local name=$1 block=$2 since last
    echo "== round $name"
    since=$(now)
    [ "$block" = 1 ] && { echo "step: block the second channel"; eval "$DA_BLOCK_CMD" || { miss "block command failed"; return; }; blocked=1; }
    last=$(eval "$DA_LAST_PING_CMD"); case $last in *[!0-9]* | "") miss "last ping is not a number"; return ;; esac
    echo "step: stop the pings"
    eval "$DA_STOP_CMD" || { miss "stop command failed"; return; }; stopped=1
    wait_for DA_GITHUB_CMD alert "$since" "$TIMEOUT"
    if [ "$w" = -1 ]; then miss "$name: no GitHub alert within ${TIMEOUT}s"
    else
        age=$(( $(now) - last )); echo "result: GitHub alert $age s after the last ping"
        [ "$age" -le "$ALERT_MAX" ] || miss "$name: GitHub alert after $age s, limit $ALERT_MAX"
    fi
    if [ "$block" = 1 ]; then
        [ "$(count DA_NTFY_CMD alert "$since")" -eq 0 ] 2>/dev/null || miss "$name: blocked channel got an alert anyway"
        echo "step: lift the block; the next check must catch up"
        if eval "$DA_UNBLOCK_CMD"; then blocked=0; else miss "unblock command failed"; fi
        wait_for DA_NTFY_CMD alert "$since" "$RETRY_MAX"
        [ "$w" != -1 ] || miss "$name: blocked channel did not catch up within ${RETRY_MAX}s"
    else
        wait_for DA_NTFY_CMD alert "$since" 120
        [ "$w" != -1 ] || miss "$name: no ntfy alert"
    fi
    echo "step: start the clock again; wait for the recovered note on both channels"
    if eval "$DA_START_CMD"; then stopped=0; else miss "start command failed"; fi
    for c in DA_GITHUB_CMD DA_NTFY_CMD; do
        wait_for "$c" recovered "$since" "$TIMEOUT"
        [ "$w" != -1 ] || miss "$name: no recovered note on ${c%_CMD}"
    done
}

round "1 both channels" 0
round "2 second channel blocked" 1
[ $fails = 0 ] && echo "ok: deadman real alert" || echo "FAIL: $fails target(s) missed"
exit $((fails > 0))
