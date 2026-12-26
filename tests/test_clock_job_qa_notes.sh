#!/bin/bash
# Test (#2605): the 24 h QA notes run as a clock user job (every=1, 15 min)
# with --hourly, flock and a budget under the job timeout; the old unit
# files are gone, retired, and the installer no longer installs them.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
C=$D/modules/claude/continuous-work
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "job executable, syntax ok" "[ -x '$J/qa-notes' ] && bash -n '$J/qa-notes'"
chk "line 2 header" "sed -n 2p '$J/qa-notes' | grep -q '^# Clock user job (#'"
chk "manifest: every 1, timeout 300, no at" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m[\"every\"]==1 and m[\"timeout\"]==300 and \"at\" not in m else 1)' '$J/qa-notes.json'"
chk "job keeps --hourly and flock -n" "grep -q 'flock -n' '$J/qa-notes' && grep -q 'write-qa-notes\" --hourly' '$J/qa-notes'"
chk "budget under the job timeout" \
  "b=\$(sed -n 's/^export WQN_BUDGET=//p' '$J/qa-notes'); [ -n \"\$b\" ] && [ \"\$b\" -lt 300 ]"
chk "old service and timer deleted" "[ ! -e '$C/qa-notes.service' ] && [ ! -e '$C/qa-notes.timer' ]"
chk "retired-units.d line" "grep -qx 'qa-notes cleanups.timer 2605' '$C/retired-units.d/qa-notes'"
chk "installer loops no longer install the qa-notes unit" "! grep '^ *for n in ' '$C/install-continuous-work.sh' | grep -q 'qa-notes'"
chk "job listed by jobs.py" "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^qa-notes'"
# run in a temp tree with a stub tool
mkdir -p "$T/modules/clock/user-jobs.d" "$T/tools" "$T/home"
cp "$J/qa-notes" "$T/modules/clock/user-jobs.d/"
printf 'import os,sys\nopen("%s/calls","a").write(" ".join(sys.argv[1:])+os.environ["WQN_BUDGET"]+"\\n")\n' "$T" >"$T/tools/write-qa-notes"
chk "job runs the tool with --hourly and the budget" \
  "HOME='$T/home' '$T/modules/clock/user-jobs.d/qa-notes' && [ \"\$(cat '$T/calls')\" = '--hourly240' ]"
chk "run while locked does not run the tool" \
  "(flock -n 9 || exit 1; HOME='$T/home' '$T/modules/clock/user-jobs.d/qa-notes'; true) 9>'$T/home/.cache/qa-notes.lock' && [ \"\$(wc -l <'$T/calls')\" = 1 ]"
# replies switch (#3297): stub cutover; new skips, old/shadow/none run
# shellcheck disable=SC2016
printf '#!/bin/bash\n[ "$1 $2" = "is-new replies" ] && [ "$(cat "%s/sw" 2>/dev/null)" = new ]\n' "$T" >"$T/cut"; chmod +x "$T/cut"
run() { : >"$T/calls"; CUTOVER_CMD="$T/cut" HOME="$T/home" "$T/modules/clock/user-jobs.d/qa-notes" >"$T/out"; }
echo new >"$T/sw"
chk "switch new: exit 0, logs skip, no tool run" \
  "run && grep -q 'replies switch new: skipped' '$T/out' && [ ! -s '$T/calls' ]"
for m in old shadow; do echo $m >"$T/sw"
  chk "switch $m: tool runs" "run && [ -s '$T/calls' ]"; done
rm -f "$T/sw"
chk "no switch file: tool runs" "run && [ -s '$T/calls' ]"
chk "no switch tool: tool runs" "CUTOVER_CMD='$T/none' HOME='$T/home' '$T/modules/clock/user-jobs.d/qa-notes' >/dev/null && [ -s '$T/calls' ]"
echo "passed $P, failed $F"
[ "$F" = 0 ]
