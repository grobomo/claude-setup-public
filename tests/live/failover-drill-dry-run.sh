#!/bin/bash
# failover-drill-dry-run.sh (#2072): runs tests/live/failover-drill.sh against fakes: a fake
# clock, the real deadman-check with file channels, the real epoch-authority on a temp file,
# a fake promote that costs fake time and bumps the epoch. Touches no host, uses no sudo.
# Cases: 1 pass, 2 slow promotion (must fail), 3 kill mid-wait (units must restart),
# 4 promote that does not bump the epoch (must fail).
R=$(cd "$(dirname "$0")/.." && cd .. && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
fails=0
bad() { echo "FAIL: $1"; fails=$((fails + 1)); }

echo 100000 > "$W/clock"
printf '#!/bin/bash\ncat %s/clock\n' "$W" > "$W/now"
# shellcheck disable=SC2016  # the $ must reach the file unexpanded
printf '#!/bin/bash\necho $(( $(cat %s/clock) + ${1:-60} )) > %s/clock\n' "$W" "$W" > "$W/adv"
printf '#!/bin/bash\n%s/adv 60\n' "$W" > "$W/nap"
printf '#!/bin/bash\necho stop >> %s/log\n' "$W" > "$W/stop"
printf '#!/bin/bash\necho start >> %s/log\n' "$W" > "$W/start"
printf '#!/bin/bash\ncd %s/dm && python3 -I -c "import json;print(json.load(open(\\"ping.json\\"))[\\"at\\"])"\n' "$W" > "$W/lastping"
printf '#!/bin/bash\nEPOCH_FILE=%s/epoch.txt python3 -I %s/modules/failover/epoch-authority get\n' "$W" "$R" > "$W/epoch"
cat > "$W/tick" <<TICK
#!/bin/bash
DEADMAN_DIR=$W/dm DEADMAN_CLOCK_FILE=$W/clock DEADMAN_CHANNELS=file:$W/chA,file:$W/chB \
  python3 -I $R/modules/deadman/deadman-check
TICK
cat > "$W/promote" <<PROMOTE
#!/bin/bash
$W/adv \${PROMOTE_COST:-900}
[ "\${PROMOTE_NO_BUMP:-0}" = 1 ] && exit 0
n=\$($W/epoch) || exit 4
EPOCH_FILE=$W/epoch.txt python3 -I $R/modules/failover/epoch-authority bump --from "\$n"
PROMOTE
printf '#!/bin/bash\nexit 0\n' > "$W/stale"
chmod +x "$W"/*

setup_case() {   # fresh clock, epoch 7, ping at clock, no alerts
    echo 100000 > "$W/clock"; rm -rf "$W/chA" "$W/chB" "$W/log" "$W/dm" "$W/epoch.txt"
    EPOCH_FILE=$W/epoch.txt python3 -I "$R/modules/failover/epoch-authority" init 7 >/dev/null
    DEADMAN_DIR=$W/dm python3 -I "$R/modules/deadman/deadman-record" <<< "ping ok 100000"
    "$W/adv" 60   # the units stop a minute after the last ping
}
drill() {
    exec env DRILL_STOP_CMD="$W/stop" DRILL_START_CMD="$W/start" DRILL_LAST_PING_CMD="$W/lastping" \
    DRILL_EPOCH_CMD="$W/epoch" DRILL_PROMOTE_CMD="$W/promote" DRILL_STALE_CMD="$W/stale" \
    DRILL_ALERT_DIRS="$W/chA $W/chB" DRILL_NOW_CMD="$W/now" DRILL_SLEEP_CMD="$W/nap" \
    DRILL_TICK_CMD="$W/tick" "$@" bash "$R/tests/live/failover-drill.sh"
}

echo "== case 1: all targets met"
setup_case
out=$(drill 2>&1); rc=$?
echo "$out"
[ $rc = 0 ] || bad "case 1: drill exit $rc, wanted 0"
case $out in *"DRILL PASSED"*) ;; *) bad "case 1: no DRILL PASSED" ;; esac
case $out in *"epoch: before 7, after 8"*) ;; *) bad "case 1: epoch line missing" ;; esac
[ "$(cat "$W/log")" = "$(printf 'stop\nstart')" ] || bad "case 1: units not stopped then started"

echo "== case 2: slow promotion (4000 s) must fail"
setup_case
out=$(drill PROMOTE_COST=4000 2>&1); rc=$?
echo "$out" | tail -n 4
[ $rc = 1 ] || bad "case 2: exit $rc, wanted 1"
case $out in *"MISS: promotion took"*) ;; *) bad "case 2: no MISS line" ;; esac

echo "== case 3: kill while waiting, units must restart"
setup_case
printf '#!/bin/bash\nsleep 30\n' > "$W/slow"; chmod +x "$W/slow"
drill DRILL_SLEEP_CMD="$W/slow" DRILL_TICK_CMD= > "$W/out3" 2>&1 &
pid=$!
for _ in $(seq 50); do grep -q stop "$W/log" 2>/dev/null && break; sleep 0.1; done
sleep 0.5
kill -TERM "$pid" 2>/dev/null
wait "$pid"; rc=$?
cat "$W/out3"
[ "$(cat "$W/log")" = "$(printf 'stop\nstart')" ] || bad "case 3: units not restarted after the kill: $(tr '\n' ' ' < "$W/log")"
[ $rc != 0 ] || bad "case 3: exit 0 after a kill"

echo "== case 4: promote exits 0 but the epoch did not move (must fail)"
setup_case
out=$(drill PROMOTE_NO_BUMP=1 2>&1); rc=$?
echo "$out" | tail -n 3
[ $rc = 1 ] || bad "case 4: exit $rc, wanted 1"
case $out in *"MISS: epoch is"*) ;; *) bad "case 4: no epoch MISS line" ;; esac

[ $fails = 0 ] && echo "ok: failover drill dry run" || echo "FAIL: $fails"
exit $((fails > 0))
