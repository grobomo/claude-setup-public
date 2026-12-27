#!/bin/bash
# #2932: watchdog and repair-run write master-log lines (stub writer).
# Usage: bash modules/watchdog/tests/test_watchdog_master_log.sh
cd "$(dirname "$0")/../../.." || exit 1
W=modules/watchdog
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
fail=0
t() { if [ "$2" = "$3" ]; then echo "ok   $1"; else
  echo "FAIL $1 (got $3, want $2)"; fail=1; fi; }
mkdir -p "$T/c" "$T/s"
printf '#!/bin/sh\n[ -f %s/bad ] && { echo boom; exit 1; }\necho fine\n' "$T" > "$T/c/fake"
chmod +x "$T/c/fake"
printf '#!/bin/sh\necho "$@" >> %s/ml\n' "$T" > "$T/w"
chmod +x "$T/w"
export WATCHDOG_CHECKS="$T/c" WATCHDOG_STATE="$T/s" START_REPAIR=true MASTER_LOG_CMD="$T/w"
wd() { python3 -I $W/watchdog.py >/dev/null 2>&1; echo $?; }
touch "$T/bad"
t "fail exit 0" 0 "$(wd)"
t "fired line level 2" 1 "$(grep -c '^add alarms alarm.fired 2 fake boom' "$T/ml")"
wd >/dev/null
t "still failing: no second fired" 1 "$(grep -c alarm.fired "$T/ml")"
rm "$T/bad"
t "ok exit 0" 0 "$(wd)"
t "cleared line" 1 "$(grep -c '^add alarms alarm.cleared 1 fake' "$T/ml")"
wd >/dev/null
t "ok again: no second cleared" 1 "$(grep -c alarm.cleared "$T/ml")"
# unwritable / missing writer: exit unchanged
touch "$T/bad"; rm -f "$T/s/state.json" "$T/s/open.json"
MASTER_LOG_CMD=/nonexistent t "missing writer exit 0" 0 "$(MASTER_LOG_CMD=/nonexistent wd)"
# real writer into an unwritable dir
rm -f "$T/s/state.json" "$T/s/open.json"
t "unwritable log exit 0" 0 "$(MASTER_LOG_CMD=$PWD/tools/master-log MASTER_LOG_DIR=/proc/nope wd)"
# real writer, temp log: fired then cleared in the file
rm -f "$T/s/state.json" "$T/s/open.json"; rm "$T/bad"; touch "$T/bad"
export MASTER_LOG_CMD=$PWD/tools/master-log MASTER_LOG_DIR="$T/log" MASTER_LOG_JOURNAL=0
wd >/dev/null; rm "$T/bad"; wd >/dev/null
t "real log fired" 1 "$(grep -c alarm.fired "$T/log/master.jsonl")"
t "real log cleared" 1 "$(grep -c alarm.cleared "$T/log/master.jsonl")"
# repair-run: failed run -> level 2 jobs line
echo fake > "$T/s/repair-checks"
printf 'Bash(true)\n' > "$T/al"
printf '#!/bin/sh\nexit 5\n' > "$T/cl"; chmod +x "$T/cl"
rr() { REPAIR_CLAUDE="$T/cl" REPAIR_ALLOWLIST="$T/al" REPAIR_SPOOL="$T/sp" DEADMAN_PING=true \
  REPAIR_EVIDENCE_CMDS=true MASTER_LOG_CMD="$1" python3 -I $W/repair-run >/dev/null 2>&1; echo $?; }
t "failed repair exit 5" 5 "$(rr "$T/w")"
t "job.failed level 2" 1 "$(grep -c '^add jobs job.failed 2 repair-run' "$T/ml")"
t "failed repair, bad writer, exit 5" 5 "$(rr /nonexistent)"
printf '#!/bin/sh\necho "{\\"result\\":\\"ok\\\\nSTATUS: fixed\\"}"\n' > "$T/cl"
: > "$T/ml"
t "fixed repair exit 0" 0 "$(rr "$T/w")"
t "fixed repair: no line" 0 "$(wc -c < "$T/ml")"
# every kind written has a rule (#3370)
rk() { python3 -I -c 'import sys; sys.path.insert(0,"modules/pain"); import master_log_rules as m
r=m.load_rules(sys.argv[1]); print(1 if m.rule_for(r,sys.argv[2]) else 0)' "$1" "$2"; }
t "rule for alarm.fired" 1 "$(rk alarms alarm.fired)"
t "rule for alarm.cleared" 1 "$(rk alarms alarm.cleared)"
t "rule for job.failed" 1 "$(rk jobs job.failed)"
exit $fail
