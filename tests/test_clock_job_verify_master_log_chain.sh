#!/bin/bash
# Test for the clock user job verify-master-log-chain (#2940): a clean
# chain writes no line; an edited line writes one guard.chain_broken
# line naming the first broken seq; the job is listed by jobs.py.
D=$(cd "$(dirname "$0")/.." && pwd)
J="$D/modules/clock/user-jobs.d"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
S="$T/state/claude-setup/master-log"
L="$S/master.jsonl"
export HOME="$T/home" XDG_STATE_HOME="$T/state" MASTER_LOG_JOURNAL=0
mkdir -p "$HOME"
run() { "$J/verify-master-log-chain" >"$T/out" 2>&1; }
ML="$D/tools/master-log"
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "job is executable" "[ -x '$J/verify-master-log-chain' ]"
chk "job keeps the flock -n lock" "grep -q 'flock -n 9' '$J/verify-master-log-chain'"
for i in 1 2 3; do python3 -I "$ML" add t k$i 2 s "m$i" >/dev/null; done
n0=$(wc -l <"$L")
chk "clean log: exit 0, no new line" "run && [ \"\$(wc -l <'$L')\" = $n0 ]"
sed -i '2s/"m2"/"EDITED"/;2s/m2/EDITED/' "$L"
chk "edit applied" "grep -q EDITED '$L'"
chk "edited log: exit 0" "run"
chk "one chain_broken line, level 3" \
  "[ \"\$(grep -c guard.chain_broken '$L')\" = 1 ] && grep -q '\"level\":3' <(grep guard.chain_broken '$L')"
chk "line names first broken seq" "grep guard.chain_broken '$L' | grep -q 'first broken seq [0-9]'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^verify-master-log-chain'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
