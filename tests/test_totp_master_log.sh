#!/bin/bash
# approve.py confirm -> master-log: totp.approved / refused / failed (#2984).
# Fake secret only. S=path overrides approve.py (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
R=$(cd "$(dirname "$0")/.." && pwd)
A=${S:-$R/modules/security/totp/approve.py}
export MASTER_LOG_CMD=$R/tools/master-log
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export MASTER_LOG_DIR=$T/ml MASTER_LOG_JOURNAL=0
J=$MASTER_LOG_DIR/master.jsonl
mkdir "$T/d"; chmod 755 "$T/d"
SEC=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ
echo $SEC > "$T/sec"; chmod 600 "$T/sec"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
ap() { APPROVE_NOW=59 python3 -I "$A" --dir "$T/d" --no-owner-check "$@" >/dev/null 2>&1; rc=$?; }
conf() { APPROVE_NOW=59 TOTP_NOW=59 python3 -I "$A" --dir "$T/d" --no-owner-check confirm --id "$2" --secret-file "${SF:-$T/sec}" --state-file "$T/st" --stdin <<< "$1" >/dev/null 2>&1; rc=$?; }
lvl() { grep "\"$1\"" "$J" | grep -c "\"level\": *$2"; }
ap request --id a1 --text x; ap request --id a2 --text x
check "L0 request writes no line" '[ ! -s "$J" ]'
conf 000000 a1
check "L1 wrong code: one totp.refused, level 2" '[ "$(lvl totp.refused 2)" = 1 ]'
conf 287082 a1
check "L2 right code: one totp.approved, level 1" '[ "$(lvl totp.approved 1)" = 1 ]'
SF=$T/missing conf 287082 a2
check "L3 bad secret file: totp.failed, level 2" '[ "$(lvl totp.failed 2)" = 1 ]'
check "L4 no line holds code or secret" '! grep -q -e 287082 -e 000000 -e $SEC "$J"'
check "L5 lines name part totp" '[ "$(grep -c "\"totp\"" "$J")" = 3 ]'
ap request --id a3 --text x; MASTER_LOG_CMD=/nonexistent conf 287082 a3
check "L6 missing writer: still works (rc 1: code reused)" '[ $rc = 1 ]'
for i in 1 2 3 4; do conf 111111 a3; done
ap request --id a4 --text x; conf 111111 a4
check "L7 lockout: totp.refused with rc 3" '[ $rc = 3 ] && grep -q "locked out" "$J"'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
