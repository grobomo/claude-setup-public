#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test (#4420, part of #1728): tools/check-org-chart-live and its clock job.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
S=$D/tools/check-org-chart-live
J=$D/modules/clock/user-jobs.d
mkdir -p "$T/live" "$T/home"
printf 'claude-hub.service loaded active running x\ncomms-app.service loaded active running x\nmystery.service loaded active running x\nmystery.timer loaded active waiting x\nrun-r1.service loaded active running x\n' > "$T/live/units.txt"
printf '# c\nMAILTO=a\n0 1 * * * %s/tools/board now x\n5 5 * * * /opt/rogue-job --go\n' "$D" > "$T/live/crontab.txt"
printf '11 1 claude5 ? claude -p x\n12 1 bob pts/0 claude\n13 1 bob ? claude -p stray\n' > "$T/live/ps.txt"
printf '### claude-hub.service (unit)\n### comms-app.service (unit)\n### board (part)\n' > "$T/chart.md"
run() { ORG_LIVE_DIR="$T/live" ORG_CHART="$T/chart.md" ROUTE_ROSTER="$T/none" "$S" "$@"; }
chk "lists the unknown unit and timer" "run | grep -q 'unit: mystery.service' && run | grep -q 'unit: mystery.timer'"
chk "skips charted and system units" "! run | grep -E 'claude-hub|comms-app|run-r1'"
chk "lists the unknown cron line only" "run | grep -q 'rogue-job' && ! run | grep -q 'board now'"
chk "lists the stray claude process only" "run | grep -q 'claude process: 13 ' && ! run | grep -qE 'process: (11|12) '"
chk "counts 4 unknown" "run | grep -q ': 4 unknown'"
printf '#!/bin/sh\necho "$@" >> %s/raised\n' "$T" > "$T/pr"; chmod +x "$T/pr"
chk "--raise sends one pain signal per part" "PAIN_RAISE_CMD='$T/pr' run --raise >/dev/null && [ \"\$(wc -l < '$T/raised')\" = 4 ]"
chk "--named has the receptionist and the default workers" "ROUTE_ROSTER='$T/none' '$S' --named | grep -qx receptionist && ROUTE_ROSTER='$T/none' '$S' --named | grep -qx claude6"
printf 'h u1 2\nh u2 1\n' > "$T/roster"
chk "--named takes workers from the roster" "ROUTE_ROSTER='$T/roster' '$S' --named | grep -qx u2 && ! ROUTE_ROSTER='$T/roster' '$S' --named | grep -qx claude2"
chk "job is executable and keeps flock -n" "[ -x '$J/check-org-chart-live' ] && grep -q 'flock -n 9' '$J/check-org-chart-live'"
chk "job manifest is valid" "python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' '$J/check-org-chart-live.json'"
chk "job listed by jobs.py" "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^check-org-chart-live'"
# done-when: the chart test fails without the receptionist entry
mkdir -p "$T/r/tests/lib" "$T/r/wiki/howto"
cp -r "$D/modules" "$D/tools" "$T/r/"; cp "$D/tests/test_agent_org_chart.sh" "$T/r/tests/"
awk '/^### receptionist \(part\)/{s=1;next} /^## /{s=0} s{next} {print}' "$D/wiki/howto/agent-org-chart.md" > "$T/r/wiki/howto/agent-org-chart.md"
chk "chart test fails without the receptionist entry" "! RUN_LOCAL_TESTS_SANDBOX=1 bash '$T/r/tests/test_agent_org_chart.sh' 2>&1 | tee '$T/out' >/dev/null; grep -q 'no entry for receptionist' '$T/out'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
