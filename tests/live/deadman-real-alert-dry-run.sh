#!/bin/bash
# deadman-real-alert-dry-run.sh (#1910): runs tests/live/deadman-real-alert.sh against fakes:
# a fake clock, the real deadman-record and deadman-check, two file channels standing in for
# GitHub and ntfy, "block" = the channel directory replaced by a plain file. No host, no sudo.
# Cases: 1 pass, 2 the second channel never gets the alert (must fail), 3 no catch-up after
# the unblock (must fail), 4 the block blocks nothing (must fail), 5 kill mid-wait (the pings must start again).
R=$(cd "$(dirname "$0")/../.." && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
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
    exec env DM_STOP_CMD="$W/stop" DM_START_CMD="$W/start" DM_LAST_PING_CMD="$W/lastping" \
    DM_CHANNELS="$(printf 'github=%s/seenA\nntfy=%s/seenB' "$W" "$W")" \
    DM_BLOCK_CMD="$W/block" DM_UNBLOCK_CMD="$W/unblock" DM_RESET_CMD="$W/reset" \
    DM_ALERT_MAX_S=2400 DM_TIMEOUT_S=2400 DM_NOW_CMD="$W/now" DM_SLEEP_CMD="$W/nap" DM_TICK_CMD="$W/tick" "$@" bash "$R/tests/live/deadman-real-alert.sh"
}

echo "== case 1: both rounds pass"
setup_case
out=$(run 2>&1); rc=$?
echo "$out"
[ $rc = 0 ] || bad "case 1: exit $rc, wanted 0"
case $out in *"DEADMAN ALERT TEST PASSED"*) ;; *) bad "case 1: no PASSED line" ;; esac
[ "$(tr '\n' ' ' < "$W/log")" = "stop start block stop unblock start " ] || bad "case 1: wrong action order: $(tr '\n' ' ' < "$W/log")"

echo "== case 2: a channel never shows the alert must fail"
setup_case
out=$(run DM_CHANNELS="$(printf 'github=%s/seenA\nntfy=%s/never' "$W" "$W")" DM_TIMEOUT_S=2400 2>&1); rc=$?
echo "$out" | tail -n 3
[ $rc = 1 ] || bad "case 2: exit $rc, wanted 1"
case $out in *"MISS: round 1: no alert on ntfy"*) ;; *) bad "case 2: no MISS line" ;; esac

echo "== case 3: blocked channel does not catch up must fail"
setup_case
out=$(run DM_UNBLOCK_CMD="true" 2>&1); rc=$?
echo "$out" | tail -n 3
[ $rc = 1 ] || bad "case 3: exit $rc, wanted 1"
case $out in *"did not catch up"*) ;; *) bad "case 3: no catch-up MISS" ;; esac
rm -rf "$W/chA"

echo "== case 4: a block that blocks nothing must fail"
setup_case
out=$(run DM_BLOCK_CMD="true" 2>&1); rc=$?
echo "$out" | tail -n 3
[ $rc = 1 ] || bad "case 4: exit $rc, wanted 1"
case $out in *"blocked channel github shows an alert"*) ;; *) bad "case 4: no MISS line" ;; esac

echo "== case 5: kill while waiting, the pings must start again"
setup_case
printf '#!/bin/bash\nsleep 30\n' > "$W/slow"; chmod +x "$W/slow"
run DM_SLEEP_CMD="$W/slow" DM_TICK_CMD= > "$W/out4" 2>&1 &
pid=$!
for _ in $(seq 50); do grep -q stop "$W/log" 2>/dev/null && break; sleep 0.1; done
sleep 0.5
kill -TERM "$pid" 2>/dev/null
wait "$pid"; rc=$?
[ "$(tr '\n' ' ' < "$W/log")" = "stop start " ] || bad "case 5: pings not started after the kill: $(tr '\n' ' ' < "$W/log")"
[ $rc != 0 ] || bad "case 5: exit 0 after a kill"

[ $fails = 0 ] && echo "ok: deadman real alert dry run" || echo "FAIL: $fails"
exit $((fails > 0))
