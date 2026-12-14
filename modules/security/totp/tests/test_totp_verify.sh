#!/bin/bash
# Tests totp-verify.py: RFC 6238 vectors, window, replay, lockout, files.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
V=$(cd "$(dirname "$0")/.." && pwd)/totp-verify.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (rc=$rc)"; fail=$((fail+1)); fi; }
# RFC 6238 appendix B secret "12345678901234567890", SHA-1
echo GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ > "$T/sec"; chmod 600 "$T/sec"
# try NOW CODE: fresh state unless ST is set
try() { TOTP_NOW=$1 python3 -I "$V" check --secret-file "${SF:-$T/sec}" --state-file "${ST:-$T/st}" --no-owner-check <<< "$2" 2>/dev/null; rc=$?; }
ST=$T/a; try 59 287082;         check "T1 RFC vector t=59" '[ $rc = 0 ]'
ST=$T/b; try 1111111109 081804; check "T2 RFC vector t=1111111109" '[ $rc = 0 ]'
ST=$T/c; try 1234567890 005924; check "T3 RFC vector t=1234567890 (leading zeros)" '[ $rc = 0 ]'
ST=$T/d; try 59 287083;         check "T4 wrong code rejected" '[ $rc = 1 ]'
ST=$T/e; try 89 287082;         check "T5 one step late accepted (window +-1)" '[ $rc = 0 ]'
ST=$T/f; try 119 287082;        check "T6 two steps late rejected" '[ $rc = 1 ]'
ST=$T/g; try 59 287082; try 59 287082
check "T7 same code twice = replay rejected" '[ $rc = 1 ]'
try 60 081804; try 61 287082
check "T8 older counter after newer = rejected" '[ $rc = 1 ]'
ST=$T/h; try 59 "12345";  check "T9 short code rejected" '[ $rc = 1 ]'
try 59 "abcdef"; check "T9b non-digits rejected" '[ $rc = 1 ]'
ST=$T/i
for i in 1 2 3 4 5; do try 59 000000; done
try 59 287082; check "T10 5 wrong codes lock; right code now refused (rc 3)" '[ $rc = 3 ]'
try 958 287082; check "T10b still locked just before 15 min" '[ $rc = 3 ]'
try 1000 081804; rc0=$rc; try 1010 000000
check "T10c lock over after 15 min" '[ $rc0 = 1 ]'
ST=$T/j; try 59 000000; try 59 000000; try 59 000000; try 59 000000; try 59 287082
check "T11 4 wrong then right still works; count cleared" '[ $rc = 0 ] && grep -q "\"fails\": 0" "$T/j"'
chmod 644 "$T/sec"; ST=$T/k; try 59 287082
check "T12 world-readable secret refused (rc 2)" '[ $rc = 2 ]'
chmod 600 "$T/sec"; echo "not base32!" > "$T/bad"; chmod 600 "$T/bad"; SF=$T/bad try 59 287082
check "T13 bad secret refused (rc 2)" '[ $rc = 2 ]'; unset SF
rc=0; python3 -I "$V" check --secret-file "$T/sec" --state-file "$T/l" <<< 287082 2>/dev/null || rc=$?
check "T14 owner check on by default: non-root secret refused" '[ "$(id -u)" = 0 ] || [ $rc = 2 ]'
out=$(python3 -I "$V" new-secret); rc=$?
check "T15 new-secret: base32 + otpauth URI, 32 chars" '[ $rc = 0 ] && [ "$(echo "$out" | head -1 | wc -c)" = 33 ] && echo "$out" | grep -q "^otpauth://totp/.*secret="'
check "T16 state file mode 600" '[ "$(stat -c %a "$T/a")" = 600 ]'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
