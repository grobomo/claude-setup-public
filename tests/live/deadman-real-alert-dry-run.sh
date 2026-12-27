#!/bin/bash
# deadman-real-alert-dry-run.sh (#1910): runs tests/live/deadman-real-alert.sh against fakes:
# a fake clock, the real deadman-record and deadman-check, two file channels standing in for
# GitHub and ntfy, "block" = the channel directory replaced by a plain file. No host, no sudo.
# Cases: 1 pass, 2 the second channel never gets the alert (must fail), 3 no catch-up after
# the unblock (must fail), 4 the block blocks nothing (must fail), 5 kill mid-wait (the pings must start again),
# 6 a frozen clock stops on DM_WALL_MAX_S, 7 an empty DM_NOW_CMD is exit 64, 8 a TERM to this dry run
# during case 5 leaves no deadman-real-alert.sh behind (#3428).
# DRY_CASES="5" runs only those cases; DRY_PIDFILE gets each case's pid (both for case 8).
R=$(cd "$(dirname "$0")/../.." && pwd)
W=$(mktemp -d)
cur=""
trap 'rm -rf "$W"' EXIT
# each case runs in its own process group (setsid in run); a TERM here kills that group (#3428)
# shellcheck disable=SC2317  # called through trap
on_term() {
    if [ -n "$cur" ]; then kill -TERM -- "-$cur" 2>/dev/null; wait "$cur" 2>/dev/null; fi
    exit 143
}
trap on_term INT TERM HUP
want() { [ -z "${DRY_CASES:-}" ] || [[ " $DRY_CASES " == *" $1 "* ]]; }
fails=0
bad() { echo "FAIL: $1"; fails=$((fails + 1)); }

echo 100000 > "$W/clock"
printf '#!/bin/bash\ncat %s/clock\n' "$W" > "$W/now"
# shellcheck disable=SC2016  # the $ must reach the file unexpanded
printf '#!/bin/bash\necho $(( $(cat %s/clock) + ${1:-60} )) > %s/clock\n' "$W" "$W" > "$W/adv"
printf '#!/bin/bash\n%s/adv 120\n' "$W" > "$W/nap"
printf '#!/bin/bash\necho stop >> %s/log\n' "$W" > "$W/stop"
printf '#!/bin/bash\necho start >> %s/log\n' "$W" > "$W/start"
printf '#!/bin/bash\necho block >> %s/log; rm -rf %s/chA; touch %s/chA\n' "$W" "$W" "$W" > "$W/block"
printf '#!/bin/bash\necho unblock >> %s/log; rm -rf %s/chA\n' "$W" "$W" > "$W/unblock"
printf '#!/bin/bash\ncd %s/dm && python3 -I -c "import json;print(json.load(open(\\"ping.json\\"))[\\"at\\"])"\n' "$W" > "$W/lastping"
cat > "$W/reset" <<RESET
#!/bin/bash
rm -rf $W/chA $W/chB $W/dm
DEADMAN_DIR=$W/dm python3 -I $R/modules/deadman/deadman-record <<< "ping ok \$(cat $W/clock)"
RESET
cat > "$W/tick" <<TICK
#!/bin/bash
DEADMAN_DIR=$W/dm DEADMAN_CLOCK_FILE=$W/clock DEADMAN_CHANNELS=file:$W/chA,file:$W/chB \
  python3 -I $R/modules/deadman/deadman-check
TICK
printf '#!/bin/bash\ncompgen -G "%s/chA/alert-*.txt"\n' "$W" > "$W/seenA"
printf '#!/bin/bash\ncompgen -G "%s/chB/alert-*.txt"\n' "$W" > "$W/seenB"
printf '#!/bin/bash\nexit 1\n' > "$W/never"
chmod +x "$W"/*

setup_case() { : > "$W/log"; echo 100000 > "$W/clock"; "$W/reset"; "$W/adv" 60; }
run() {   # run [VAR=VALUE...]: the script under test, exec'ed with the fakes
    # shellcheck disable=SC2086  # CASE_LIMIT: optional "timeout -s TERM N", word split on purpose
    exec setsid ${CASE_LIMIT:-} env DM_STOP_CMD="$W/stop" DM_START_CMD="$W/start" DM_LAST_PING_CMD="$W/lastping" \
    DM_CHANNELS="$(printf 'github=%s/seenA\nntfy=%s/seenB' "$W" "$W")" \
    DM_BLOCK_CMD="$W/block" DM_UNBLOCK_CMD="$W/unblock" DM_RESET_CMD="$W/reset" \
    DM_ALERT_MAX_S=2400 DM_TIMEOUT_S=2400 DM_NOW_CMD="$W/now" DM_SLEEP_CMD="$W/nap" DM_TICK_CMD="$W/tick" "$@" bash "$R/tests/live/deadman-real-alert.sh"
}
# case_run [VAR=VALUE...]: run in the background (so a TERM here is handled), sets out and rc
case_run() {
    run "$@" > "$W/out" 2>&1 &
    cur=$!
    [ -n "${DRY_PIDFILE:-}" ] && echo "$cur" > "$DRY_PIDFILE"
    wait "$cur"; rc=$?; cur=""
    out=$(cat "$W/out")
}

if want 1; then
echo "== case 1: both rounds pass"
setup_case
case_run
echo "$out"
[ $rc = 0 ] || bad "case 1: exit $rc, wanted 0"
case $out in *"DEADMAN ALERT TEST PASSED"*) ;; *) bad "case 1: no PASSED line" ;; esac
[ "$(tr '\n' ' ' < "$W/log")" = "stop start block stop unblock start " ] || bad "case 1: wrong action order: $(tr '\n' ' ' < "$W/log")"

fi
if want 2; then
echo "== case 2: a channel never shows the alert must fail"
setup_case
case_run DM_CHANNELS="$(printf 'github=%s/seenA\nntfy=%s/never' "$W" "$W")" DM_TIMEOUT_S=2400
echo "$out" | tail -n 3
[ $rc = 1 ] || bad "case 2: exit $rc, wanted 1"
case $out in *"MISS: round 1: no alert on ntfy"*) ;; *) bad "case 2: no MISS line" ;; esac

fi
if want 3; then
echo "== case 3: blocked channel does not catch up must fail"
setup_case
case_run DM_UNBLOCK_CMD="true"
echo "$out" | tail -n 3
[ $rc = 1 ] || bad "case 3: exit $rc, wanted 1"
case $out in *"did not catch up"*) ;; *) bad "case 3: no catch-up MISS" ;; esac
rm -rf "$W/chA"

fi
if want 4; then
echo "== case 4: a block that blocks nothing must fail"
setup_case
case_run DM_BLOCK_CMD="true"
echo "$out" | tail -n 3
[ $rc = 1 ] || bad "case 4: exit $rc, wanted 1"
case $out in *"blocked channel github shows an alert"*) ;; *) bad "case 4: no MISS line" ;; esac

fi
if want 5; then
echo "== case 5: kill while waiting, the pings must start again"
setup_case
printf '#!/bin/bash\nsleep 30\n' > "$W/slow"; chmod +x "$W/slow"
run DM_SLEEP_CMD="$W/slow" DM_TICK_CMD= > "$W/out4" 2>&1 &
cur=$!
[ -n "${DRY_PIDFILE:-}" ] && echo "$cur" > "$DRY_PIDFILE"
for _ in $(seq 50); do grep -q stop "$W/log" 2>/dev/null && break; sleep 0.1; done
sleep 0.5
kill -TERM "$cur" 2>/dev/null
wait "$cur"; rc=$?; cur=""
[ "$(tr '\n' ' ' < "$W/log")" = "stop start " ] || bad "case 5: pings not started after the kill: $(tr '\n' ' ' < "$W/log")"
[ $rc != 0 ] || bad "case 5: exit 0 after a kill"
fi

if want 6; then
echo "== case 6: a clock that never moves stops on the wall-clock cap"
setup_case
t0=$SECONDS
# 40 s outer limit: without the cap this case would spin forever; the limit turns it into a FAIL
CASE_LIMIT="timeout -s TERM 40" case_run DM_NOW_CMD="echo 100060" DM_WALL_MAX_S=5 DM_SLEEP_CMD="sleep 0.2" DM_TICK_CMD= \
    DM_CHANNELS="$(printf 'github=%s/never\nntfy=%s/never' "$W" "$W")"
echo "$out" | tail -n 3
[ $rc = 1 ] || bad "case 6: exit $rc, wanted 1"
case $out in *"MISS: wall-clock cap: 5s (DM_WALL_MAX_S)"*) ;; *) bad "case 6: no wall-clock MISS line" ;; esac
[ $((SECONDS - t0)) -lt 30 ] || bad "case 6: took $((SECONDS - t0))s, wanted under 30"
[ "$(tr '\n' ' ' < "$W/log")" = "stop start block stop unblock start " ] || bad "case 6: wrong actions: $(tr '\n' ' ' < "$W/log")"
fi

if want 7; then
echo "== case 7: DM_NOW_CMD that prints nothing is a bad setup"
setup_case
case_run DM_NOW_CMD="true"
echo "$out" | tail -n 2
[ $rc = 64 ] || bad "case 7: exit $rc, wanted 64"
fi

if want 8 && [ -z "${DRY_CASES:-}" ]; then
echo "== case 8: TERM to the dry run during case 5 leaves no process behind"
DRY_CASES=5 DRY_PIDFILE="$W/pid8" bash "$0" > "$W/out8" 2>&1 &
dry=$!
for _ in $(seq 100); do [ -s "$W/pid8" ] && break; sleep 0.1; done
sleep 0.3
kill -TERM "$dry"
for _ in $(seq 100); do kill -0 "$dry" 2>/dev/null || break; sleep 0.1; done
if kill -0 "$dry" 2>/dev/null; then bad "case 8: dry run still running 10s after the TERM"; kill -KILL "$dry"; fi
wait "$dry"; rc=$?
p8=$(cat "$W/pid8" 2>/dev/null)
[ -n "$p8" ] || bad "case 8: the case pid was never written"
sleep 0.5
left=$(pgrep -g "$p8" -a 2>/dev/null)
[ -z "$left" ] || { bad "case 8: left behind: $left"; pkill -KILL -g "$p8"; }
[ $rc != 0 ] || bad "case 8: dry run exit 0 after a TERM"
fi

[ $fails = 0 ] && echo "ok: deadman real alert dry run" || echo "FAIL: $fails"
exit $((fails > 0))
