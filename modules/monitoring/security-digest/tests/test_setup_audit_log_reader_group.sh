#!/usr/bin/env bash
# Tests for setup-audit-log-reader-group.sh with groupadd, usermod,
# getent, id, chgrp, chmod stubbed (records calls). No root needed.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir "$T/bin" "$T/log"
for c in groupadd usermod chgrp chmod; do
  printf '#!/bin/sh\necho "%s $*" >> "$CALLS"\n' "$c" > "$T/bin/$c"
done
printf '#!/bin/sh\n[ "$2" = nobody ] && exit 1; exit 0\n' > "$T/bin/id"
printf '#!/bin/sh\ngrep -q "groupadd" "$CALLS" 2>/dev/null\n' > "$T/bin/getent"
chmod +x "$T/bin"/*
touch "$T/log/audit.log" "$T/log/audit.log.1"
export PATH="$T/bin:$PATH" CALLS=$T/calls AUDIT_CONF=$T/auditd.conf \
  AUDIT_DIR=$T/log RESTART="echo restarted"
S="sh $D/setup-audit-log-reader-group.sh"
printf 'log_file = x\nlog_group = root\n' > "$AUDIT_CONF"; : > "$CALLS"
out=$($S alice bob 2>&1); rc=$?
check "1 runs ok" '[ $rc -eq 0 ]'
check "2 group made once, both users added" '[ "$(grep -c "^groupadd -r auditread" "$CALLS")" = 1 ] && grep -q "usermod -aG auditread alice" "$CALLS" && grep -q "usermod -aG auditread bob" "$CALLS"'
check "3 log_group replaced, other lines kept" 'grep -qx "log_group = auditread" "$AUDIT_CONF" && grep -qx "log_file = x" "$AUDIT_CONF" && [ "$(grep -c log_group "$AUDIT_CONF")" = 1 ]'
check "4 dir 0750 to group, rotated logs too" 'grep -q "chmod 0750 $T/log" "$CALLS" && grep -q "chgrp auditread $T/log/audit.log.1" "$CALLS"'
check "5 auditd restarted" '[[ "$out" == *restarted* ]]'
out=$($S alice 2>&1); rc=$?
check "6 second run: ok, no second groupadd" '[ $rc -eq 0 ] && [ "$(grep -c "^groupadd" "$CALLS")" = 1 ]'
printf 'log_file = x\n' > "$AUDIT_CONF"; out=$($S alice 2>&1)
check "7 no log_group line: added" 'grep -qx "log_group = auditread" "$AUDIT_CONF"'
: > "$CALLS"; out=$($S alice nobody 2>&1); rc=$?
check "8 unknown user: stops before any change" '[ $rc -ne 0 ] && [ ! -s "$CALLS" ] && [[ "$out" == *"No such user: nobody"* ]]'
out=$($S 2>&1); rc=$?
check "9 no users: usage, exit 2" '[ $rc -eq 2 ]'
out=$(AUDIT_CONF=$T/none $S alice 2>&1); rc=$?
check "10 no auditd.conf: clear error" '[ $rc -eq 1 ] && [[ "$out" == *"is auditd installed"* ]]'
echo "---"; echo "passed $pass, failed $fail"; [ "$fail" -eq 0 ]
