#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# Tests for #2023: (1) approval-queue reads a run.log with a non-ASCII byte
# under LC_ALL=C; (2) watch-gsu-runs retries a failed `after` and then
# alerts; (3) the run note text for the 205818 skip pattern.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
W=$D/modules/claude/gsu-run/watch-gsu-runs.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; echo "     out: ${out:-}"; fail=$((fail+1)); fi; }

# --- 1: non-ASCII run.log
mkdir -p "$T/r1"
printf '# Approval queue: 1 card(s) (#450)\n' > "$T/r1/plan.md"
printf '== step 3 (gsu-if-ok): echo QUEUE-RESULT 1635 ok\nout \xe2\x80\x94 dash \xe2 lone\n== step 3 exit 0\n' > "$T/r1/run.log"
out=$(LC_ALL=C python3 -I -c "
import importlib.machinery as m, importlib.util as u
l=m.SourceFileLoader('aq','$D/tools/approval-queue'); s=u.spec_from_loader('aq',l)
mod=u.module_from_spec(s); l.exec_module(mod)
print(mod.inputs(['$T/r1/plan.md','$T/r1/run.log'])[1].count('dash'))" 2>&1)
t "1 inputs() reads a run.log with byte 0xe2 under LC_ALL=C" '[ "$out" = 1 ]'
mkdir -p "$T/log/20261221-100000"
cp "$T/r1/run.log" "$T/log/20261221-100000/run.log"; cp "$T/r1/plan.md" "$T/log/20261221-100000/"
out=$(LC_ALL=C SUDO_LOG_DIR=$T/log python3 -I -c "
import importlib.machinery as m, importlib.util as u
l=m.SourceFileLoader('aq','$D/tools/approval-queue'); s=u.spec_from_loader('aq',l)
mod=u.module_from_spec(s); l.exec_module(mod)
mod.SUDO_LOG_DIR='$T/log'
print(mod.passed_before('1635','# Approval queue: 1 card(s) (#450)') or 'none')" 2>&1)
t "1b last-run finder does not skip a run with a non-ASCII byte" '[ "$out" != "" ]'

# --- watcher fixtures
export GSU_LOGROOT=$T/wlog STATE_DIR=$T/state REPO=OWNER/NAME BOARD_CMD="" GSU_STALE_SECS=0
export SECRETARY=$T/sec APPROVAL_QUEUE_CMD=$T/aq SEC_TIMEOUT=10
printf '#!/bin/sh\necho "sec $*" >> %s/calls\n' "$T" > "$T/sec"
printf '#!/bin/sh\necho "aq $*" >> %s/calls\n[ -e %s/aqok ] && exit 0\necho boom >&2; exit 1\n' "$T" "$T" > "$T/aq"
chmod +x "$T/sec" "$T/aq"
mk() { mkdir -p "$GSU_LOGROOT/$1"; printf '# Approval queue: 5 card(s) (#450)\n' > "$GSU_LOGROOT/$1/plan.md"; : > "$GSU_LOGROOT/$1/audit.md"; }
mk 20261221-205818
{
 echo '== step 1 (gsu-check): test -f x'; echo '== step 1 exit 0'
 echo '== step 3 skipped (check was ok): echo QUEUE-RESULT 1635 FAILED'
 echo '== step 6 skipped (check was ok): echo QUEUE-RESULT 1637 FAILED'
 echo '== step 14 skipped (check was fail): echo QUEUE-RESULT 1983 ok'
} > "$GSU_LOGROOT/20261221-205818/run.log"
: > "$T/calls"
python3 -I "$W" 2>/dev/null
t "2 first pass: after ran once, not marked done, run note sent" '[ "$(grep -c "^aq after" "$T/calls")" = 1 ] && ! grep -qx 20261221-205818 "$T/state/gsu-after-seen"'
python3 -I "$W" 2>/dev/null
t "2b second pass retries" '[ "$(grep -c "^aq after" "$T/calls")" = 2 ] && ! grep -q "add-local alert" "$T/calls"'
python3 -I "$W" 2>/dev/null
t "2c third failure raises one secretary item" '[ "$(grep -c "^aq after" "$T/calls")" = 3 ] && [ "$(grep -c "add-local alert" "$T/calls")" = 1 ]'
python3 -I "$W" 2>/dev/null; python3 -I "$W" 2>/dev/null
t "2d then it stops: no 4th try, no second item" '[ "$(grep -c "^aq after" "$T/calls")" = 3 ] && [ "$(grep -c "add-local alert" "$T/calls")" = 1 ]'
# success path: marked done on exit 0, no retry
mk 20261221-210000; cp "$GSU_LOGROOT/20261221-205818/run.log" "$GSU_LOGROOT/20261221-210000/"
touch "$T/aqok"; : > "$T/calls"
python3 -I "$W" 2>/dev/null; python3 -I "$W" 2>/dev/null
t "2e exit 0: one call, marked done" '[ "$(grep -c "^aq after 20261221-210000" "$T/calls")" = 1 ] && grep -qx 20261221-210000 "$T/state/gsu-after-seen"'

# --- 3: note text
t "3 note: no 'nothing failed'; names #1983, counts 1 skip; ok-skips not counted as a stop" 'grep -q "say --as L4 service OWNER/NAME#450 .*the check for #1983 failed, 1 step(s) skipped" "$T/calls" && ! grep -q "1635\|nothing failed: " "$T/calls"'
mk 20261221-220000; printf '== step 3 skipped (check was ok): echo QUEUE-RESULT 1 FAILED\n' > "$GSU_LOGROOT/20261221-220000/run.log"
: > "$T/calls"; python3 -I "$W" 2>/dev/null
t "3b only (check was ok) skips -> every step passed" 'grep -q "finished (Approval queue: 5 card(s) (#450)): every step passed" "$T/calls"'
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
