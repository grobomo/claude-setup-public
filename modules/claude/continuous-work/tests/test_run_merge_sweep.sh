#!/usr/bin/env bash
# Tests for run-merge-sweep.sh (#1553): fake retarget and merge tools.
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/run-merge-sweep.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export SYNC_GATE=0 STATE_DIR=$T/state PROJECT_DIR=$T/proj
export RETARGET_CMD=$T/retarget MERGE_CMD=$T/merge
L=$STATE_DIR/claude-work.log
printf '#!/bin/sh\necho retarget >> "%s/wo"\nexit "${RX:-0}"\n' "$T" > "$T/retarget"
printf '#!/bin/sh\necho merge >> "%s/wo"\nexit "${MX:-0}"\n' "$T" > "$T/merge"
chmod +x "$T/retarget" "$T/merge"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
sh "$S"; rc=$?
check "1 MERGE_SWEEP_ENABLED unset: nothing runs, exit 0" '[ $rc -eq 0 ] && [ ! -e "$T/wo" ]'
MERGE_SWEEP_ENABLED=1 sh "$S"; rc=$?
check "2 enabled: retarget, then sweep, exit 0" '[ $rc -eq 0 ] && [ "$(tr "\n" " " < "$T/wo")" = "retarget merge " ]'
check "3 each step logs its time (not as a wake step)" 'grep -Eq "merge-sweep: step retarget: [0-9]+s rc 0$" "$L" && grep -Eq "merge-sweep: step sweep: [0-9]+s rc 0$" "$L" && ! grep -q "wake: step" "$L"'
rm -f "$T/wo"; RX=6 MERGE_SWEEP_ENABLED=1 sh "$S"; rc=$?
check "4 retarget fails: logged, sweep still runs" '[ $rc -eq 0 ] && grep -q "retarget failed (rc 6)" "$L" && grep -q merge "$T/wo"'
MX=5 MERGE_SWEEP_ENABLED=1 sh "$S"; rc=$?
check "5 sweep fails: logged with rc, exit 0" '[ $rc -eq 0 ] && grep -Eq "step sweep: [0-9]+s rc 5$" "$L" && grep -q "merge sweep failed (rc 5)" "$L"'
# --- #2813: seven optional steps, each behind its own flag ---
mk() { printf '#!/bin/sh\n%s\n' "$2" > "$T/$1"; chmod +x "$T/$1"; }
mk queue 'echo queue >> "'"$T"'/wo"; [ -z "${HANG:-}" ] || sleep 30'
mk reap 'echo reap >> "'"$T"'/wo"'
mk lintenv 'echo "bad.env:3 inline comment"; echo lintenv >> "'"$T"'/wo"'
mk board 'echo "board $1" >> "'"$T"'/wo"; case $1 in list) echo "Now card {worker-ok}";; lint) echo "stale card";; esac'
mk flow 'echo "ALARM merged_per_day: 0 target 5; x"; echo flow >> "'"$T"'/wo"'
mk secretary 'echo "sec $*" >> "'"$T"'/wo"'
mk sysctl 'exit 0'
export QUEUE_CMD=$T/queue REAP_CMD=$T/reap LINT_ENV_CMD=$T/lintenv BOARD_CMD=$T/board FLOW_CMD=$T/flow SECRETARY_CMD=$T/secretary SYSTEMCTL_CMD=$T/sysctl
FLAGS="QUEUE_CHECK_ENABLED REAP_ORPHANS_ENABLED LINT_ENV_ENABLED BOARD_SNAPSHOT_ENABLED BOARD_LINT_ENABLED FLOW_ALARMS_ENABLED WATCHDOG_ALERT_ENABLED"
rm -f "$T/wo"; : > "$L"; rm -rf "$STATE_DIR"/*.txt "$STATE_DIR"/board-* "$STATE_DIR"/flow-*
MERGE_SWEEP_ENABLED=1 sh "$S"
check "6 all new flags off: only retarget and merge run" '[ "$(tr "\n" " " < "$T/wo")" = "retarget merge " ] && ! grep -Eq "step (queue|reap|env-lint|watchdog|board-snapshot|board-lint|flow-alarms)" "$L"'
one() { rm -f "$T/wo"; rm -rf "$STATE_DIR"/board-* "$STATE_DIR"/flow-* "$STATE_DIR"/watchdog*; : > "$L"; env "$1=1" MERGE_SWEEP_ENABLED=1 sh "$S"; }
for f in $FLAGS; do
  one "$f"; n=$(grep -c "merge-sweep: step " "$L")
  check "7 $f=1 alone: exactly one extra step runs" '[ "$n" -eq 4 ]'
done
one QUEUE_CHECK_ENABLED;  check "8a queue runs the tool" 'grep -qx queue "$T/wo"'
one REAP_ORPHANS_ENABLED; check "8b reap runs the tool" 'grep -qx reap "$T/wo"'
one LINT_ENV_ENABLED;     check "8c env lint lines reach the log" 'grep -q "merge-sweep: env lint: bad.env:3" "$L"'
one BOARD_SNAPSHOT_ENABLED; check "8d snapshot written and stamped" 'grep -q "worker-ok" "$STATE_DIR/board-snapshot.txt" && [ -f "$STATE_DIR/board-snapshot.full" ]'
rm -f "$T/wo"; BOARD_SNAPSHOT_ENABLED=1 MERGE_SWEEP_ENABLED=1 sh "$S"
check "8e snapshot fresh: no second list within SNAP_MAX_MIN" '! grep -q "^board list" "$T/wo"'
one BOARD_LINT_ENABLED;   check "8f lint written once a day" 'grep -q "stale card" "$STATE_DIR/board-lint.txt" && [ -s "$STATE_DIR/board-lint.day" ]'
one FLOW_ALARMS_ENABLED;  check "8g flow alarm files a secretary alert" 'grep -q "^sec add-local alert flow target broken" "$T/wo"'
FLOW_ALARMS_ENABLED=1 MERGE_SWEEP_ENABLED=1 sh "$S"
check "8h same flow alarm is not filed again within the repeat time" '[ "$(grep -c "^sec " "$T/wo")" -eq 1 ]'
one WATCHDOG_ALERT_ENABLED; check "8i stale watchdog files one alert" 'grep -q "^sec add-local alert watchdog stopped" "$T/wo" && grep -q "ALERT watchdog stopped" "$L"'
# a job that hangs is cut by its timeout and the next one still runs
rm -f "$T/wo"; : > "$L"
HANG=1 OPT_TIMEOUT_SECS=1 QUEUE_CHECK_ENABLED=1 REAP_ORPHANS_ENABLED=1 MERGE_SWEEP_ENABLED=1 sh "$S"; rc=$?
check "9 hung queue step is cut (rc 124), reap still runs, exit 0" '[ $rc -eq 0 ] && grep -Eq "step queue: [0-9]+s rc 124$" "$L" && grep -q "queue failed (rc 124)" "$L" && grep -qx reap "$T/wo"'
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
