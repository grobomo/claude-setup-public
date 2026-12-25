#!/bin/bash
# check-memory-pressure.py writes resource.oom master-log lines
# (#2941, part of #1728): fake /sys and master log in a temp dir.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
R=$(cd "$D/../../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
export MEMINFO="$T/meminfo" PSI_MEMORY="$T/psi" VMSTAT="$T/vmstat"
export CGROUP_ROOT="$T/cg" MEMPRESS_STATE="$T/s.json"
export ROUTER_HISTORY="$T/h.jsonl" MEMPRESS_NOW=1000
export MASTER_LOG_DIR="$T/ml" MASTER_LOG_JOURNAL=0
L="$T/ml/master.jsonl"
W=$T/cg/user.slice/user-1002.slice; mkdir -p "$W"
: > "$T/cg/cgroup.controllers"
printf 'MemAvailable: 2048000 kB\n' > "$T/meminfo"
printf 'pswpin 1\n' > "$T/vmstat"
printf 'full avg10=0 avg60=0 avg300=0 total=0\n' > "$T/psi"
printf '#!/bin/sh\nexit 3\n' > "$T/bad"; chmod +x "$T/bad"
ev() { printf 'oom_kill %s\noom_group_kill %s\n' "$1" "$2" > "$W/memory.events"; }
n() { [ -f "$L" ] && grep -c '"resource.oom"' "$L" || echo 0; }
run() { python3 -I "$D/checks/check-memory-pressure.py"; }
ev 5 0; run >/dev/null
chk "first run baseline: 0 lines" '[ "$(n)" = 0 ]'
run >/dev/null
chk "no rise: 0 lines" '[ "$(n)" = 0 ]'
ev 7 1; run >/dev/null; rc=$?
chk "rise: exit 1" '[ $rc = 1 ]'
chk "rise: exactly 1 line" '[ "$(n)" = 1 ]'
chk "line has part, level, subject, text" "python3 -I -c '
import json,sys
r=[json.loads(x) for x in open(sys.argv[1])][-1]
ok=r[\"part\"]==\"resources\" and r[\"level\"]==2
ok=ok and r[\"subject\"]==\"user-1002.slice\"
ok=ok and \"oom_kill 7 (+2)\" in r[\"msg\"]
ok=ok and \"oom_group_kill 1 (+1)\" in r[\"msg\"]
sys.exit(0 if ok else 1)' \"\$L\" >/dev/null"
for m in "$T/missing" "$T/bad"; do
  ev $((RANDOM % 50 + 10)) 1
  export MASTER_LOG_CMD=$m
  cp "$T/s.json" "$T/s2.json"
  out=$(run); rc=$?
  cp "$T/s2.json" "$T/s.json"; unset MASTER_LOG_CMD
  out2=$(MASTER_LOG_CMD=true run); rc2=$?
  chk "$(basename "$m") writer: same exit and output" '[ $rc = 1 ] && [ $rc = $rc2 ] && [ "$out" = "$out2" ]'
done
chk "broken writers added no line" '[ "$(n)" = 1 ]'
exit $fail
