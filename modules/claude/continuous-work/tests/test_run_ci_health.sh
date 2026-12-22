#!/bin/bash
# #1889: ci-health.service runs the three CI jobs in turn, one lock,
# each on its own cadence; a failing job does not stop the rest.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
U=$D/ci-health.service
t "service has one flock" '[ "$(grep -c "^ExecStart=/usr/bin/flock -n " "$U")" = 1 ]'
t "service runs the runner" 'grep -q "^ExecStart=.*/run-ci-health.sh$" "$U"'
t "service sets WorkingDirectory (#1006)" 'grep -q "^WorkingDirectory=%h/claude-setup/modules/claude/role-agents$" "$U"'
t "timer every 5 min" 'grep -q "^OnUnitActiveSec=5min$" "$D/ci-health.timer"'
real=$(awk '/^  cat <<JOBS/{f=1;next} /^JOBS/{f=0} f' "$D/run-ci-health.sh")
t "real list: watcher every 300 s" 'printf "%s\n" "$real" | grep -q "^watch-ci-failures 300 .*/watch-ci-failures.py$"'
t "real list: CI role every 600 s" 'printf "%s\n" "$real" | grep -q "^role-agent-ci 600 .*/trigger-role-agent.py ci$"'
t "real list: report daily 06:30" 'printf "%s\n" "$real" | grep -q "^report-ci-health @06:30 .*/report-ci-health --file$"'
t "real list: timeouts valid" 'printf "%s\n" "$real" | while read -r n p tmo c; do timeout "$tmo" true || exit 1; done'
# fake commands: touch a file, then exit with the given code
printf '#!/bin/sh\ntouch "$1"; exit "$2"\n' >"$T/job"; chmod +x "$T/job"
cat >"$T/jobs" <<J
w 300 5s touch $T/w.ran
r 600 5s $T/job $T/r.ran 1
x 300 5s $T/job $T/x.ran 75
d @06:30 5s touch $T/d.ran
J
run() { CI_HEALTH_STATE=$T/s CI_HEALTH_JOBS=$T/jobs CI_HEALTH_NOW=$1 bash "$D/run-ci-health.sh" 2>/dev/null; }
at() { date -d "$1" +%s; }
run "$(at '2026-12-21 06:00')"; rc=$?
t "failing job gives exit 1" '[ $rc = 1 ]'
t "jobs after the failure ran" '[ -f $T/x.ran ] && [ -f $T/w.ran ]'
t "exit 75 is not a failure" '[ "$(cat $T/s/failed)" = r ]'
t "daily job waits for 06:30" '[ ! -f $T/d.ran ]'
rm -f "$T"/*.ran
run "$(at '2026-12-21 06:06')"
t "5 min later: w due, r not" '[ -f $T/w.ran ] && [ ! -f $T/r.ran ]'
t "still before 06:30: no report" '[ ! -f $T/d.ran ]'
rm -f "$T"/*.ran
run "$(at '2026-12-21 06:31')"
t "after 06:30: report ran" '[ -f $T/d.ran ]'
rm -f "$T"/*.ran
run "$(at '2026-12-21 23:00')"
t "same day again: no report" '[ ! -f $T/d.ran ] && [ -f $T/r.ran ]'
run "$(at '2026-12-22 06:35')"
t "next day: report again" '[ -f $T/d.ran ]'
# #2207: a daily job that exits 75 (GitHub blip) retries next tick,
# at most 6 runs a day; one that exits 0 does not run again.
printf 'b @06:30 5s %s/job %s/b.ran 75\n' "$T" "$T" >"$T/jobs"
rb() { CI_HEALTH_STATE=$T/sb CI_HEALTH_JOBS=$T/jobs CI_HEALTH_NOW=$(at "2026-12-21 $1") bash "$D/run-ci-health.sh" 2>/dev/null; }
rb 06:31; rm -f "$T"/b.ran; rb 06:36
t "daily blip: runs again next tick" '[ -f $T/b.ran ]'
for m in 41 46 51 56; do rm -f "$T"/b.ran; rb 06:$m; done
t "daily blip: 6th run happened" '[ -f $T/b.ran ]'
rm -f "$T"/b.ran; rb 07:01
t "daily blip: no 7th run today" '[ ! -f $T/b.ran ]'
CI_HEALTH_STATE=$T/sb CI_HEALTH_JOBS=$T/jobs CI_HEALTH_NOW=$(at "2026-12-22 06:31") bash "$D/run-ci-health.sh" 2>/dev/null
t "daily blip: next day runs again" '[ -f $T/b.ran ]'
printf 'g @06:30 5s %s/job %s/g.ran 0\n' "$T" "$T" >"$T/jobs"
rb 06:31; rm -f "$T"/g.ran; rb 06:36
t "daily ok: no second run" '[ ! -f $T/g.ran ]'
# real job list with fake python: all three jobs start
mkdir -p "$T/fake"
sed -e "s|/usr/bin/python3|$T/fake/py|" "$D/run-ci-health.sh" >"$T/run.sh"
printf '#!/bin/sh\necho "$*" >>%s/calls\n' "$T" >"$T/fake/py"; chmod +x "$T/fake/py"
cp "$T/run.sh" "$D/.run-ci-health-test.$$.sh"
CI_HEALTH_STATE=$T/s2 CI_HEALTH_NOW=$(at '2026-12-21 07:00') bash "$D/.run-ci-health-test.$$.sh"; rc=$?
rm -f "$D/.run-ci-health-test.$$.sh"
t "real list: exit 0" '[ $rc = 0 ]'
t "real list: watcher ran" 'grep -q "watch-ci-failures.py$" $T/calls'
t "real list: CI role ran" 'grep -q "trigger-role-agent.py ci$" $T/calls'
t "real list: report ran" 'grep -q "report-ci-health --file$" $T/calls'
exit $fail
