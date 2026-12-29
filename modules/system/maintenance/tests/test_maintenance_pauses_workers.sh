#!/bin/bash
# Test (#4087): run-maintenance-while-claude-stopped.sh pauses the local
# workers (STOP-ONE switch), ends their running claude, runs the job, and
# resumes them, also when it aborts. Runs as a normal user: fake id,
# runuser, getent and logger on PATH; the current user is the "worker".
# Usage: bash modules/system/maintenance/tests/test_maintenance_pauses_workers.sh [SCRIPT]
# shellcheck disable=SC2016,SC2034  # checks are strings run later by eval
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/run-maintenance-while-claude-stopped.sh}
T=$(mktemp -d); trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$T"' EXIT INT TERM
ME=$(/usr/bin/id -un)
mkdir -p "$T/bin" "$T/home/.local/state/claude-setup" "$T/jobs"
ST=$T/home/.local/state/claude-setup
printf '#!/bin/sh\n[ "$1" = -u ] && { echo 0; exit 0; }\nexec /usr/bin/id "$@"\n' > "$T/bin/id"
printf '#!/bin/sh\nshift 2; [ "$1" = -- ] && shift; exec "$@"\n' > "$T/bin/runuser"     # runuser -u U -- CMD
printf '#!/bin/sh\necho "%s:x:1:1::%s/home:/bin/sh"\n' "$ME" "$T" > "$T/bin/getent"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/logger"
chmod +x "$T"/bin/*
# the job records whether the worker's switch exists while it runs
printf '#!/bin/sh\nif [ -e "%s/STOP-ONE/%s" ]; then echo paused > "%s/seen"; else echo not-paused > "%s/seen"; fi\n' "$ST" "$ME" "$T" "$T" > "$T/jobs/apply-system-updates.sh"
cp "$(command -v bash)" "$T/fkclaude"
export PATH="$T/bin:$PATH" MAINT_USER="$ME" JOBDIR="$T/jobs" LOGROOT="$T/log" CLAUDE_LOCK="$T/claude.lock" \
  CLAUDE_COMM=fkclaude WORKER_GRACE=1 WORKER_KILL_WAIT=2 WAIT_SECS=2 REBOOT_CMD="touch $T/rebooted" KERNEL_CHECK="echo no"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

# 1 a running worker claude: paused, ended, job runs with the switch set, resumed
"$T/fkclaude" -c 'sleep 60; true' & W=$!; sleep 0.5
export WORKERS="$ME"
out=$(sh "$S" updates 2>&1); rc=$?
check "1 worker paused during the job, job ran, exit 0" '[ $rc -eq 0 ] && [ "$(cat $T/seen)" = paused ]'
check "1b the running worker claude was ended" '! kill -0 $W 2>/dev/null'
check "1c switch removed after the run" '[ ! -e $ST/STOP-ONE/$ME ]'
wait $W 2>/dev/null

# 2 abort (lock held): nothing runs, switches removed, a pre-existing one stays
rm -f "$T/seen"; mkdir -p "$ST/STOP-ONE"; echo manual > "$ST/STOP-ONE/other"
export WORKERS="$ME other"
( exec 9>"$CLAUDE_LOCK"; flock -n 9; sleep 6 ) & H=$!; sleep 0.5
out=$(sh "$S" updates 2>&1); rc=$?
check "2 abort: exit 1, no job run" '[ $rc -eq 1 ] && [ ! -e $T/seen ] && grep -q ABORTED $T/log/*/result.md'
check "2b abort: own switch removed" '[ ! -e $ST/STOP-ONE/$ME ]'
check "2c abort: a switch that existed before stays" '[ "$(cat $ST/STOP-ONE/other)" = manual ]'
kill $H 2>/dev/null; wait $H 2>/dev/null

# 3 the manager's own claude (MAINT_USER, not a worker) runs: PAUSE is set, it is ended, the job runs
rm -f "$T/seen" "$ST/PAUSE"; rm -rf "$ST/STOP-ONE"
printf '#!/bin/sh\nif [ -e "%s/PAUSE" ]; then echo pause > "%s/seen3"; fi\n' "$ST" "$T" > "$T/jobs/apply-system-updates.sh"
export WORKERS="nobody-here"
"$T/fkclaude" -c 'sleep 60; true' & M=$!; sleep 0.5
out=$(sh "$S" updates 2>&1); rc=$?
check "3 manager claude running: job still runs, exit 0" '[ $rc -eq 0 ] && ! grep -q ABORTED "$(ls -d $T/log/*/ | tail -1)result.md"'
check "3b manager claude ended, PAUSE set during the job and removed after" '! kill -0 $M 2>/dev/null && [ "$(cat $T/seen3)" = pause ] && [ ! -e $ST/PAUSE ]'
wait $M 2>/dev/null

# 5 TERM while it waits for a worker: the runner ends (143), runs no job, removes its switch
rm -rf "$ST/STOP-ONE"; rm -f "$T/seen5"
printf '#!/bin/sh\necho ran > "%s/seen5"\n' "$T" > "$T/jobs/apply-system-updates.sh"
export WORKERS="$ME"
"$T/fkclaude" -c 'sleep 60; true' & W=$!; sleep 0.5
WORKER_GRACE=30 sh "$S" updates > "$T/out5" 2>&1 & R=$!
i=0; while [ $i -lt 50 ] && [ ! -e "$ST/STOP-ONE/$ME" ]; do i=$((i+1)); sleep 0.1; done
kill -TERM $R
i=0; while [ $i -lt 50 ] && kill -0 $R 2>/dev/null; do i=$((i+1)); sleep 0.1; done
kill -0 $R 2>/dev/null && kill -KILL $R   # still running after 5 s: the trap swallowed TERM
wait $R; rc=$?; out=$(cat "$T/out5")
check "5 TERM in the wait: runner ends within 5 s, exit 143, no job ran" '[ $rc -eq 143 ] && [ ! -e $T/seen5 ]'
check "5b TERM: own switch removed" '[ ! -e $ST/STOP-ONE/$ME ]'
kill $W 2>/dev/null; wait $W 2>/dev/null

# 4 the detached start wrapper: refuses unknown jobs, starts the pinned runner through systemd-run
W=$HERE/start-maintenance-detached.sh
sed "s|/usr/bin/systemd-run|$T/bin/fake-sdrun|" "$W" > "$T/wrap.sh"
printf '#!/bin/sh\necho "$@" > "%s/sdrun.args"\n' "$T" > "$T/bin/fake-sdrun"; chmod +x "$T/bin/fake-sdrun"
out=$(sh "$T/wrap.sh" updates "rm -rf" 2>&1); rc=$?
check "4 wrapper refuses an unknown job, starts nothing" '[ $rc -eq 2 ] && [ ! -e $T/sdrun.args ]'
out=$(sh "$T/wrap.sh" updates openscap 2>&1); rc=$?
check "4b wrapper starts the pinned runner detached with the jobs" '[ $rc -eq 0 ] && grep -q -- "--on-active=90s /usr/local/lib/claude-maint/run-maintenance-while-claude-stopped.sh updates openscap" $T/sdrun.args'
grep -q '^/usr/bin/systemd-run' "$W" && out=ok || out="wrapper has no exec systemd-run"
check "4c the real wrapper calls /usr/bin/systemd-run" '[ "$out" = ok ]'

echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
