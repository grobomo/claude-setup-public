#!/bin/bash
# seed-fault-repair-dry-run.sh (#1910): runs tests/live/seed-fault-repair.sh against fakes: a fake
# clock, the REAL watchdog.py, seed-fault check, start-repair and repair-run, the harness fake
# claude, a start wrapper in place of systemctl. No host, no sudo, no systemd.
# Cases: 1 pass, 2 wrong memory limit (must fail), 3 the watchdog never sees the fault (must
# fail, marker still removed), 4 two runs start (must fail), 5 kill mid-wait (marker removed).
R=$(cd "$(dirname "$0")/../.." && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
fails=0
bad() { echo "FAIL: $1"; fails=$((fails + 1)); }

mkdir -p "$W/state" "$W/spool" "$W/checks"
cp "$R/modules/watchdog/checks.d/seed-fault" "$W/checks/"
echo '[{"say": "removed the marker. STATUS: fixed"}]' > "$W/claude.json"
echo 100000 > "$W/clock"
printf '#!/bin/bash\ncat %s/clock\n' "$W" > "$W/now"
# shellcheck disable=SC2016  # the $ must reach the file unexpanded
printf '#!/bin/bash\necho $(( $(cat %s/clock) + ${1:-60} )) > %s/clock\n' "$W" "$W" > "$W/adv"
printf '#!/bin/bash\nsleep 1\n' > "$W/nap"
printf '#!/bin/bash\ntouch %s/state/seed-fault\n' "$W" > "$W/create"
printf '#!/bin/bash\nrm -f %s/state/seed-fault\n' "$W" > "$W/remove"
printf '#!/bin/bash\nwc -l < %s/startlog\n' "$W" > "$W/starts"
printf '#!/bin/bash\necho 2147483648\n' > "$W/memmax"
printf '#!/bin/bash\nexit 0\n' > "$W/ping"
# the fake `systemctl start --no-block`: count it, return at once, run repair-run a moment later
cat > "$W/startrun" <<START
#!/bin/bash
echo x >> $W/startlog
[ -n "\$FAKE_SECOND_START" ] && echo x >> $W/startlog
( sleep 0.3; WATCHDOG_STATE=$W/state REPAIR_SPOOL=$W/spool REPAIR_CLAUDE=$R/tests/harness/fake-claude \
  FAKE_CLAUDE_SCRIPT=$W/claude.json DEADMAN_PING=$W/ping HUB_CLOCK_FILE=$W/clock REPAIR_EVIDENCE_CMDS="true" \
  python3 -I $R/modules/watchdog/repair-run ) >/dev/null 2>&1 &
START
# one watchdog run, then five fake minutes
cat > "$W/tick" <<TICK
#!/bin/bash
SEED_FAULT_MARKER=$W/state/seed-fault WATCHDOG_CHECKS=\${CHECKS_DIR:-$W/checks} WATCHDOG_STATE=$W/state \
START_REPAIR=$R/modules/watchdog/start-repair REPAIR_START_CMD=$W/startrun DEADMAN_PING=$W/ping \
HUB_CLOCK_FILE=$W/clock python3 -I $R/modules/watchdog/watchdog.py
$W/adv 300
TICK
chmod +x "$W"/*

setup_case() { rm -rf "$W/state" "$W/spool"; mkdir -p "$W/state" "$W/spool" "$W/empty"; : > "$W/startlog"; echo 100000 > "$W/clock"; }
run() {
    exec env SEED_CREATE_CMD="$W/create" SEED_REMOVE_CMD="$W/remove" SEED_STARTS_CMD="$W/starts" \
    SEED_MEMMAX_CMD="$W/memmax" SEED_MEM_EXPECT=2147483648 SEED_HANDOFF_DIR="$W/spool" \
    SEED_ALLOWLIST="$R/modules/watchdog/repair-allowlist.txt" SEED_NOW_CMD="$W/now" \
    SEED_SLEEP_CMD="$W/nap" SEED_TICK_CMD="$W/tick" SEED_WAIT_S=3000 "$@" bash "$R/tests/live/seed-fault-repair.sh"
}

echo "== case 1: one run, memory limit, handoff all fine"
setup_case
out=$(run 2>&1); rc=$?
echo "$out"
[ $rc = 0 ] || bad "case 1: exit $rc, wanted 0"
case $out in *"SEED TEST PASSED"*) ;; *) bad "case 1: no PASSED line" ;; esac
[ -e "$W/state/seed-fault" ] && bad "case 1: marker left behind"

echo "== case 2: wrong memory limit must fail"
setup_case
printf '#!/bin/bash\necho infinity\n' > "$W/memmax"
out=$(run 2>&1); rc=$?
echo "$out" | tail -n 3
[ $rc = 1 ] || bad "case 2: exit $rc, wanted 1"
case $out in *"MISS: memory limit"*) ;; *) bad "case 2: no MISS line" ;; esac
printf '#!/bin/bash\necho 2147483648\n' > "$W/memmax"

echo "== case 3: the watchdog never sees the fault must fail, marker removed"
setup_case
out=$(run CHECKS_DIR="$W/empty" 2>&1); rc=$?
echo "$out" | tail -n 4
[ $rc = 1 ] || bad "case 3: exit $rc, wanted 1"
case $out in *"MISS: no handoff"*) ;; *) bad "case 3: no MISS line" ;; esac
[ -e "$W/state/seed-fault" ] && bad "case 3: marker left behind"

echo "== case 4: two runs start must fail"
setup_case
out=$(run FAKE_SECOND_START=1 2>&1); rc=$?
echo "$out" | tail -n 4
[ $rc = 1 ] || bad "case 4: exit $rc, wanted 1"
case $out in *"MISS: 2 repair runs started"*) ;; *) bad "case 4: no MISS line" ;; esac

echo "== case 5: kill while waiting, marker must be removed"
setup_case
printf '#!/bin/bash\nsleep 30\n' > "$W/slow"; chmod +x "$W/slow"
run SEED_SLEEP_CMD="$W/slow" SEED_TICK_CMD= > "$W/out5" 2>&1 &
pid=$!
for _ in $(seq 50); do [ -e "$W/state/seed-fault" ] && break; sleep 0.1; done
sleep 0.5
kill -TERM "$pid" 2>/dev/null
wait "$pid"; rc=$?
[ -e "$W/state/seed-fault" ] && bad "case 5: marker left after the kill"
[ $rc != 0 ] || bad "case 5: exit 0 after a kill"

[ $fails = 0 ] && echo "ok: seed fault dry run" || echo "FAIL: $fails"
exit $((fails > 0))
