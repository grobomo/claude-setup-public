#!/bin/bash
# Test for the clock user job master-log-baseline (#2930): daily,
# runs the real tool under a temp state dir, exits 0 on an empty
# master log, builds a baseline, then writes shadow.jsonl for a new
# kind, never touches the master log, and is listed by jobs.py.
D=$(cd "$(dirname "$0")/.." && pwd)
J="$D/modules/clock/user-jobs.d"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
S="$T/state/claude-setup/master-log"
run() { HOME="$T/home" XDG_STATE_HOME="$T/state" "$J/master-log-baseline" >"$T/out" 2>&1; }
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: daily at 04:00" \
  "python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"at\"]==\"04:00\" else 1)' '$J/master-log-baseline.json'"
chk "job is executable" "[ -x '$J/master-log-baseline' ]"
chk "job keeps the flock -n lock" "grep -q 'flock -n 9' '$J/master-log-baseline'"
chk "empty master log: exit 0, no shadow.jsonl" "run && [ ! -e '$S/shadow.jsonl' ]"
now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
old=$(date -u -d '-1 day' +%Y-%m-%dT%H:%M:%SZ)
printf '{"ts":"%s","part":"p1","kind":"k1","level":0}\n' "$old" >"$S/master.jsonl"
chk "first real run builds the baseline" "run && [ -f '$S/baseline/p1.json' ]"
printf '{"ts":"%s","part":"p1","kind":"newkind","level":0}\n' "$now" >>"$S/master.jsonl"
cp "$S/master.jsonl" "$T/before"
chk "new kind: shadow.jsonl written" "run && grep -q newkind '$S/shadow.jsonl'"
chk "shadow line says mode shadow" "grep -q '\"mode\": \"shadow\"' '$S/shadow.jsonl'"
chk "master log untouched" "cmp -s '$S/master.jsonl' '$T/before'"
chk "second run while locked exits 0, adds nothing" \
  "n=\$(wc -l <'$S/shadow.jsonl'); (flock -n 9 || exit 1; run) 9>'$T/home/.cache/master-log-baseline-run.lock' && [ \"\$(wc -l <'$S/shadow.jsonl')\" = \"\$n\" ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^master-log-baseline'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
