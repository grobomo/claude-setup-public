#!/bin/bash
# Test for the clock user job claude-watch-gsu-runs (#2570): manifest every tick,
# the job runs watch-gsu-runs.py isolated (a fake in a temp copy), the installer
# writes no units, the old unit names are in retired-units.d, jobs.py lists it.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 1, timeout 120" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(every=1,timeout=120) else 1)' '$J/claude-watch-gsu-runs.json'"
chk "job is executable" "[ -x '$J/claude-watch-gsu-runs' ]"
chk "line 2 names the card" "sed -n 2p '$J/claude-watch-gsu-runs' | grep -q '^# Clock user job (#[0-9]*): '"
chk "target exists" "[ -f '$D/modules/claude/gsu-run/watch-gsu-runs.py' ]"
chk "old units in retired-units.d" "grep -q '^claude-watch-gsu-runs cleanups.timer ' '$D/modules/claude/continuous-work/retired-units.d/claude-watch-gsu-runs'"
chk "decision records the slower cadence" "grep -qi '15 min' '$D'/wiki/decisions/0194-*.md"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^claude-watch-gsu-runs'"
# Installer: leaves no unit, removes old ones, and is not a unit installer any more.
mkdir -p "$T/u"; echo x >"$T/u/claude-watch-gsu-runs.timer"; echo x >"$T/u/claude-watch-gsu-runs.service"
UNIT_DIR=$T/u NO_SYSTEMCTL=1 sh "$D/modules/claude/gsu-run/install-watch-gsu-runs.sh" >/dev/null 2>&1
chk "installer removes old units, writes none" "[ -z \"\$(ls -A '$T/u')\" ]"
chk "not in unit-installers.list" "! grep -q watch-gsu-runs '$D/modules/claude/gsu-run/unit-installers.list'"
# Run the job against a copy of the tree whose watcher only records its call.
mkdir -p "$T/r/modules/clock/user-jobs.d" "$T/r/modules/claude/gsu-run"
cp "$J/claude-watch-gsu-runs" "$T/r/modules/clock/user-jobs.d/"
printf 'import sys\nopen("%s/calls","a").write("ran\\n")\nsys.exit(0)\n' "$T" > "$T/r/modules/claude/gsu-run/watch-gsu-runs.py"
chk "job runs the watcher once" "'$T/r/modules/clock/user-jobs.d/claude-watch-gsu-runs' && [ \"\$(cat '$T/calls')\" = ran ]"
printf 'import sys\nsys.exit(3)\n' > "$T/r/modules/claude/gsu-run/watch-gsu-runs.py"
chk "job passes the watcher's exit code" "'$T/r/modules/clock/user-jobs.d/claude-watch-gsu-runs'; [ \$? = 3 ]"
echo "$P passed, $F failed"; [ "$F" = 0 ]
