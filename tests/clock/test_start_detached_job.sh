#!/bin/bash
# Tests modules/clock/start-detached-job (#3144): fake systemd-run and
# systemctl, then a live run when systemctl --user works.
cd "$(dirname "$0")/../.." || exit 1
H=$PWD/modules/clock/start-detached-job
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
fail=0
ok() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; fail=1; fi; }
printf '#!/bin/sh\nprintf "%%s\\n" "$@" >> %s/argv\n' "$W" > "$W/run"
printf '#!/bin/sh\nexit $FAKE_ACTIVE\n' > "$W/ctl"
chmod +x "$W/run" "$W/ctl"
export SYSTEMD_RUN=$W/run SYSTEMCTL=$W/ctl
FAKE_ACTIVE=0 "$H" abc 5 /bin/true > "$W/out"; rc=$?
ok "active: exit 0" "[ $rc = 0 ]"
ok "active: skip line" "grep -qx 'abc: skipped, still running' $W/out"
ok "active: no systemd-run call" "[ ! -e $W/argv ]"
FAKE_ACTIVE=3 "$H" abc 5 /bin/true; rc=$?
ok "inactive: exit 0" "[ $rc = 0 ]"
ok "unit name" "grep -qx -- '--unit=clock-abc-run' $W/argv"
ok "RuntimeMaxSec" "grep -qx 'RuntimeMaxSec=5' $W/argv"
ok "setenv PATH" "grep -qx -- '--setenv=PATH' $W/argv"
ok "one ExecStopPost naming master-log and job.failed" "[ \$(grep -c '^ExecStopPost=' $W/argv) = 1 ] && grep '^ExecStopPost=' $W/argv | grep -q 'modules/clock/log-detached-result abc\$'"
ok "no dollar in ExecStopPost" "! grep '^ExecStopPost=' $W/argv | grep -q '[\$]'"
ok "no MemoryMax by default" "! grep -q MemoryMax $W/argv"
ok "no GH setenv when unset" "! grep -qx -- '--setenv=GH' $W/argv"
rm -f "$W/argv"
FAKE_ACTIVE=3 MEMORY_MAX=300M GH=x "$H" abc 5 /bin/true
ok "MemoryMax" "grep -qx 'MemoryMax=300M' $W/argv"
ok "MemorySwapMax" "grep -qx 'MemorySwapMax=100M' $W/argv"
ok "GH passed on" "grep -qx -- '--setenv=GH' $W/argv"
rm -f "$W/argv"
for bad in "A 5" "a_b 5" "abc x" "abc ''" "'' 5"; do
  eval "FAKE_ACTIVE=3 \"$H\" $bad /bin/true 2>$W/err"; rc=$?
  ok "bad args ($bad): exit 2, one line" "[ $rc = 2 ] && [ \$(wc -l < $W/err) = 1 ]"
done
ok "bad args: no call" "[ ! -e $W/argv ]"
# Helper unit tests (fake master-log dir).
L=$PWD/modules/clock/log-detached-result
mkdir "$W/h"
MASTER_LOG_DIR=$W/h SERVICE_RESULT=success "$L" abc
ok "helper: success logs nothing" "! cat $W/h/master.jsonl 2>/dev/null | grep -q job.failed"
MASTER_LOG_DIR=$W/h SERVICE_RESULT=timeout EXIT_STATUS=TERM "$L" abc
ok "helper: timeout logs one line" "[ \$(cat $W/h/master.jsonl | grep -c 'job.failed') = 1 ] && cat $W/h/master.jsonl | grep -q 'detached run: timeout'"
# #3379: last journal line of a failed run (fake journalctl).
printf '#!/bin/sh\necho "$*" > %s/jargs\necho noise\necho "step failed: X"\n' "$W" > "$W/fj"; chmod +x "$W/fj"
# -u: CI runners are systemd units and set INVOCATION_ID (#3379).
jrun() { env -u INVOCATION_ID MASTER_LOG_DIR="$W/j" MASTER_LOG_JOURNAL=0 JOURNALCTL="$W/fj" "$@" "$L" abc; }
# Fresh log dir per case: master-log folds repeats (master.state).
newj() { rm -rf "$W/j" "$W/jargs"; mkdir "$W/j"; }
newj
jrun SERVICE_RESULT=exit-code EXIT_STATUS=1 INVOCATION_ID=abc123
ok "helper: failed run adds last journal line" "grep job.failed $W/j/master.jsonl | grep -q '\"detached run: exit-code (status 1): step failed: X\"'"
ok "helper: journal read by invocation id" "grep -q '_SYSTEMD_INVOCATION_ID=abc123' $W/jargs"
newj
jrun SERVICE_RESULT=success INVOCATION_ID=abc123
ok "helper: success reads no journal, no line" "[ ! -e $W/jargs ] && ! grep -qs job.failed $W/j/master.jsonl"
newj
jrun SERVICE_RESULT=exit-code EXIT_STATUS=1
ok "helper: no INVOCATION_ID, no suffix" "grep -q '\"detached run: exit-code (status 1)\"' $W/j/master.jsonl"
newj
jrun JOURNALCTL=/bin/false SERVICE_RESULT=exit-code EXIT_STATUS=1 INVOCATION_ID=x
ok "helper: failing journal read, no suffix" "grep -q '\"detached run: exit-code (status 1)\"' $W/j/master.jsonl"
newj
printf '#!/bin/sh\nprintf "%%0300d\\n" 0\n' > "$W/fl"; chmod +x "$W/fl"
jrun JOURNALCTL="$W/fl" SERVICE_RESULT=exit-code EXIT_STATUS=1 INVOCATION_ID=x
ok "helper: message cut to 200" "[ \$(grep -o '\"msg\": *\"[^\"]*' $W/j/master.jsonl | sed 's/.*\"//' | wc -c) = 201 ]"
# #3511: NAME.why replaces the journal line and is removed.
newj; mkdir "$W/st"; echo "step failed: Y" > "$W/st/abc.why"
printf '#!/bin/sh\necho noise\n' > "$W/fn"; chmod +x "$W/fn"
jrun JOURNALCTL="$W/fn" CLOCK_STATE_DIR="$W/st" SERVICE_RESULT=exit-code EXIT_STATUS=1 INVOCATION_ID=x
ok "helper: .why line ends the msg, file removed" "grep job.failed $W/j/master.jsonl | grep -q 'step failed: Y\"' && ! grep job.failed $W/j/master.jsonl | grep -q noise && [ ! -e $W/st/abc.why ]"
newj
jrun JOURNALCTL="$W/fn" CLOCK_STATE_DIR="$W/st" SERVICE_RESULT=exit-code EXIT_STATUS=1 INVOCATION_ID=x
ok "helper: no .why, msg ends with journal line" "grep job.failed $W/j/master.jsonl | grep -q 'noise\"'"
# Live test.
unset SYSTEMD_RUN SYSTEMCTL
if systemctl --user is-active --quiet default.target 2>/dev/null || systemctl --user show-environment >/dev/null 2>&1; then
  N=t3144-$$
  mkdir "$W/log"
  MASTER_LOG_DIR=$W/log "$H" "$N-ok" 20 /bin/true >/dev/null
  sleep 3
  ok "live: success writes no job.failed" "! cat $W/log/master.jsonl 2>/dev/null | grep -q job.failed"
  MASTER_LOG_DIR=$W/log "$H" "$N" 1 /bin/sleep 10 >/dev/null
  n=0
  for _ in $(seq 20); do
    n=$(cat "$W/log"/master.jsonl 2>/dev/null | grep -c "job.failed.*$N.*timeout\|$N.*job.failed.*timeout")
    [ "$n" -ge 1 ] && break; sleep 1
  done
  systemctl --user stop "clock-$N-run" 2>/dev/null
  ok "live: one job.failed line with timeout" "[ '$n' = 1 ]"
  ok "live: msg has no digits" "! cat $W/log/master.jsonl | grep job.failed | grep -o '\"msg\":\"[^\"]*' | grep -q '[0-9]'"
else
  echo "SKIP  live test: systemctl --user not available"
fi
exit $fail
