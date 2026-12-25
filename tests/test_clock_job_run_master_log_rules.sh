#!/bin/bash
# Test for the clock job run-master-log-rules (#2946): manifest, flock,
# and a run on a copy of modules/pain with a stub tools/pain-raise:
# a level 2 line raises once, a rerun raises nothing, MASTER_LOG_OFF=1
# raises nothing, a held lock exits 0.
D=$(cd "$(dirname "$0")/.." && pwd)
J="$D/modules/clock/user-jobs-fast.d"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 5, timeout 10 (lane budget)" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(every=5,timeout=10) else 1)' '$J/run-master-log-rules.json'"
chk "job is executable" "[ -x '$J/run-master-log-rules' ]"
# Copy the tree the job reaches, with a stub pain-raise.
C="$T/repo"; mkdir -p "$C/modules/clock/user-jobs-fast.d" "$C/tools"
cp "$J/run-master-log-rules" "$C/modules/clock/user-jobs-fast.d/"
cp -r "$D/modules/pain" "$C/modules/pain"
printf '#!/usr/bin/python3\nopen("%s/raised","a").write("x\\n")\n' "$T" >"$C/tools/pain-raise"
chmod +x "$C/tools/pain-raise"
L="$T/state/claude-setup/master-log"; mkdir -p "$L" "$T/home"
add() { printf '{"seq":%s,"ts":"2026-12-25T00:00:00Z","part":"jobs","kind":"job.late","level":2,"subject":"x","msg":"m"}\n' "$1" >>"$L/master.jsonl"; }
run() { env -u MASTER_LOG_DIR HOME="$T/home" XDG_STATE_HOME="$T/state" "$@" "$C/modules/clock/user-jobs-fast.d/run-master-log-rules" --pass; }
n() { [ -f "$T/raised" ] && wc -l <"$T/raised" || echo 0; }
add 1
chk "level 2 line raises once" "run && [ \$(n) = 1 ]"
chk "second run raises nothing" "run && [ \$(n) = 1 ]"
add 2
chk "MASTER_LOG_OFF=1 raises nothing" "run MASTER_LOG_OFF=1 && [ \$(n) = 1 ]"
exec 8>"$T/home/.cache/run-master-log-rules.lock"; flock -n 8
chk "held lock exits 0, raises nothing" "add 3 && run && [ \$(n) = 1 ]"
exec 8>&-
chk "failing pain-raise still exits 0" \
  "printf 'raise SystemExit(1)\n' >'$C/tools/pain-raise' && add 4 && run"
# #3081: the launcher (no --pass) uses fake systemd binaries.
printf '#!/bin/sh\necho "$@" >>"%s/sr.log"\n' "$T" >"$T/fake-sr"
printf '#!/bin/sh\n[ -f "%s/active" ]\n' "$T" >"$T/fake-ctl"
chmod +x "$T/fake-sr" "$T/fake-ctl"
launch() { SYSTEMD_RUN="$T/fake-sr" SYSTEMCTL="$T/fake-ctl" "$C/modules/clock/user-jobs-fast.d/run-master-log-rules"; }
chk "(a) launch calls systemd-run with --pass" \
  "launch && grep -q -- '--pass' '$T/sr.log' && grep -q 'run-master-log-rules-pass' '$T/sr.log'"
touch "$T/active"; rm -f "$T/sr.log"
chk "(b) active unit: skipped, exit 0, no launch" \
  "[ \"\$(launch)\" = 'run-master-log-rules: skipped, still running' ] && [ ! -f '$T/sr.log' ]"
rm -f "$T/active"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^run-master-log-rules'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
