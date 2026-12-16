#!/bin/bash
# Tests tools/audit-as-claude2 with fake audit + step logs.
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
now=$(date +%s)
hex() { printf '%s' "$1" | od -An -tx1 | tr -d ' \n' | tr a-f A-F; }
rec() { # $1 epoch, $2 uid, $3 cmd field, $4 res
  echo "type=USER_CMD msg=audit($1.100:7): pid=1 uid=$2 auid=$2 ses=1 msg='cwd=\"/\" cmd=$3 exe=\"/usr/bin/sudo\" terminal=pts/1 res=$4'"
}
iso() { date -d "@$1" +%Y-%m-%dT%H:%M:%S%z; }
export AUDIT_LOGS=$T/audit AUDIT_UID=1001 AS_CLAUDE2_LOG=$T/steps
A="python3 -I $R/tools/audit-as-claude2"
# two runs, both with a step (one hex, one plain cmd field)
rec $((now-100)) 1001 "$(hex '/usr/bin/sh -c ls /')" success >"$T/audit"
rec $((now-50)) 1001 '"/usr/bin/id"' success >>"$T/audit"
rec $((now-40)) 1000 '"/usr/bin/id"' success >>"$T/audit"
printf '%s\ts1\tstart\tsh -c ls\\ / \n' "$(iso $((now-101)))" >"$T/steps"
printf '%s\ts2\tstart\tid \n' "$(iso $((now-50)))" >>"$T/steps"
out=$($A); rc=$?
x="2 sudo run(s), 0 child run(s) inside steps, 0 without"
[ $rc = 0 ] && [[ $out == *"$x"* ]] &&
  ok "AA1 all matched, other uid ignored" || no "AA1 rc=$rc $out"
# a bare run (no step line)
rec $((now-30)) 1001 "$(hex '/usr/bin/rm -rf /tmp/x')" success >>"$T/audit"
out=$($A); rc=$?
[ $rc = 1 ] && [[ $out == *"NO STEP:"*"sudo /usr/bin/rm -rf /tmp/x"* ]] &&
  ok "AA2 bare run reported, exit 1" || no "AA2 rc=$rc $out"
# a step line is used once only (2nd run is
# within MAX_GAP but after the step's window)
rec $((now-45)) 1001 '"/usr/bin/id"' success >>"$T/audit"
out=$($A); [[ $out == *"2 without"* ]] &&
  ok "AA3 one step matches one run" || no "AA3 $out"
# same program but too far apart in time
: >"$T/steps"
printf '%s\ts3\tstart\tid \n' "$(iso $((now-49-60)))" >"$T/steps"
rec $((now-49)) 1001 '"/usr/bin/id"' success >"$T/audit"
out=$($A); [[ $out == *"1 without"* ]] &&
  ok "AA4 time gap > 10 s not matched" || no "AA4 $out"
# old record outside the window
rec $((now-90000)) 1001 '"/usr/bin/id"' success >"$T/audit"
out=$($A); rc=$?
[ $rc = 0 ] && [[ $out == *"0 sudo run(s)"* ]] &&
  ok "AA5 older than 24 h ignored" || no "AA5 $out"
out=$($A --hours 48); [ $? = 1 ] && ok "AA6 --hours widens" ||
  no "AA6 $out"
AUDIT_LOGS=$T/missing $A >/dev/null 2>&1; rc=$?
[ $rc != 0 ] && [ $rc != 1 ] && ok "AA7 unreadable audit = error" ||
  no "AA7 rc=$rc"
# bash -l children inside a step window
t=$((now-20))
printf '%s\tk1\tstart\tbash -lc gh\\ x \n' \
  "$(iso $t)" >"$T/steps"
printf '%s\tk1\tend\trc=0\n' \
  "$(iso $((t+1)))" >>"$T/steps"
rec $t 1001 '"/bin/bash -lc gh x"' success >"$T/audit"
rec $t 1001 '"/usr/bin/id -un"' success >>"$T/audit"
rec $((t+3)) 1001 '"/bin/gh x"' success >>"$T/audit"
out=$($A); rc=$?
[ $rc = 0 ] && [[ $out == *"3 sudo"*"2 child"*"0 without"* ]] &&
  ok "AA8 children in step window ok" || no "AA8 rc=$rc $out"
# after end + 2 s: not a child
rec $((t+4)) 1001 '"/bin/curl y"' success >>"$T/audit"
out=$($A); rc=$?
[ $rc = 1 ] && [[ $out == *"NO STEP:"*"/bin/curl y"* ]] &&
  ok "AA9 after window = bad" || no "AA9 rc=$rc $out"
# a rogue bash: only an unused step (other
# program) nearby; unused steps give no window
printf '%s\tz1\tstart\tmake \n' "$(iso $t)" >"$T/steps"
out=$($A); [[ $out == *"0 child"*"4 without"* ]] &&
  ok "AA10 no step, no children" || no "AA10 $out"
# #262: steps from several worker logs (as-claude3 etc.)
rec $((now-20)) 1001 '"/usr/bin/whoami"' success >"$T/audit"
printf '%s\tw3\tstart\twhoami \n' "$(iso $((now-20)))" >"$T/s3"
out=$(AS_CLAUDE2_LOG='' AS_WORKER_LOGS=$T/steps:$T/s3 $A); rc=$?
[ $rc = 0 ] && [[ $out == *"0 without"* ]] &&
  ok "AA11 step in claude3 log matches" || no "AA11 $out"
mkdir -p "$T/xdg/claude-setup"
cp "$T/s3" "$T/xdg/claude-setup/as-claude3.log"
out=$(AS_CLAUDE2_LOG='' XDG_STATE_HOME=$T/xdg $A); rc=$?
[ $rc = 0 ] && [[ $out == *"0 without"* ]] &&
  ok "AA12 default: as-claude[2-9].log" || no "AA12 $out"
if [ $fail = 0 ]; then echo "ALL PASS"; else echo "SOME FAILED"; exit 1; fi
