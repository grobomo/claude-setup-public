#!/bin/bash
# Test for the clock fast-lane job forward-browser-log (#2588): manifest every 1,
# job runs the copy once and maps tamper (exit 1) to 0, installer writes no
# units, old unit names are in retired-units.d, jobs.py lists it.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs-fast.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 1, short timeout" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m[\"every\"]==1 and m[\"timeout\"]<=60 and \"at\" not in m else 1)' '$J/forward-browser-log.json'"
chk "job is executable" "[ -x '$J/forward-browser-log' ]"
chk "line 2 names the card" "sed -n 2p '$J/forward-browser-log' | grep -q '^# Clock user job (#[0-9]*): '"
chk "no loop in the job" "! grep -Eq '^[[:space:]]*(while|for|sleep)' '$J/forward-browser-log'"
chk "target exists" "[ -f '$D/modules/browsing/forward-browser-log.sh' ]"
chk "old units gone" "[ ! -e '$D/modules/browsing/forward-browser-log.timer' ] && [ ! -e '$D/modules/browsing/forward-browser-log.service' ]"
chk "old unit in retired-units.d" "grep -q '^forward-browser-log forward-browser-log.timer ' '$D/modules/claude/continuous-work/retired-units.d/forward-browser-log'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^forward-browser-log'"
mkdir -p "$T/u"; echo x >"$T/u/forward-browser-log.timer"; echo x >"$T/u/forward-browser-log.service"
UNIT_DIR=$T/u NO_SYSTEMCTL=1 sh "$D/modules/browsing/install-forward-browser-log.sh" >/dev/null 2>&1
chk "installer removes old units, writes none" "[ -z \"\$(ls -A '$T/u')\" ]"
# Run the job against a copy of the tree whose copier only records its call.
R=$T/r; mkdir -p "$R/modules/clock/user-jobs-fast.d" "$R/modules/browsing"
cp "$J/forward-browser-log" "$R/modules/clock/user-jobs-fast.d/"
fake() { printf 'echo ran >>"%s/calls"\nexit %s\n' "$T" "$1" > "$R/modules/browsing/forward-browser-log.sh"; }
K=$R/modules/clock/user-jobs-fast.d/forward-browser-log
fake 0
chk "job runs the copy once" "'$K' && [ \"\$(cat '$T/calls')\" = ran ]"
fake 1
chk "tamper (exit 1) -> job exits 0" "'$K'"
fake 3
chk "cannot-read (exit 3) passes through" "'$K'; [ \$? = 3 ]"
echo "$P passed, $F failed"; [ "$F" = 0 ]
