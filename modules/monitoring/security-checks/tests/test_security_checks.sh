#!/bin/bash
# Test the folded security checks (#1863): one lock, OnFailure= on the
# folded unit, jobs in order, a hard failure does not stop later jobs.
# shellcheck disable=SC2016
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
R=$D/run-security-checks.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
t "service has OnFailure=" 'grep -q "^OnFailure=security-checks-failed.service" "$D/security-checks.service"'
t "failed unit exists" 'grep -q "^ExecStart=" "$D/security-checks-failed.service"'
t "exactly one flock in runner" '[ "$(grep -c "flock -n" "$R")" = 1 ]'
t "service runs exactly one ExecStart" '[ "$(grep -c "^ExecStart=" "$D/security-checks.service")" = 1 ]'
t "timer is daily" 'grep -q "^OnCalendar=daily" "$D/security-checks.timer"'
t "no old fold timer files left" '! ls "$D"/../../security/cloud-cert/*.timer "$D"/../repo-fingerprints/*.timer "$D"/../token-inventory/*.timer "$D"/../leak-scan/*.timer 2>/dev/null | grep -q .'
t "runner lists the four jobs in order" '[ "$(grep -o "check-cloud-cert-expiry.sh\|check-repo-fingerprints.py\|check-token-inventory.py\|scan-all-repos-for-leaks.py" "$R" | tr "\n" " ")" = "check-cloud-cert-expiry.sh check-repo-fingerprints.py check-token-inventory.py scan-all-repos-for-leaks.py " ]'
# behaviour with fake jobs
printf 'a\techo a >>%s/log; exit 1\nb\techo b >>%s/log; exit 2\nc\techo c >>%s/log\n' "$T" "$T" "$T" >"$T/jobs"
SEC_LOCK=$T/lock SEC_JOBS=$T/jobs "$R" >/dev/null 2>"$T/err"; rc=$?
: "$rc"
t "hard failure: all jobs ran in order" '[ "$(tr "\n" " " <"$T/log")" = "a b c " ]'
t "hard failure: exit 1 so OnFailure fires" '[ $rc = 1 ]'
t "failed job is named" 'grep -q "b failed" "$T/err"'
printf 'a\techo a; exit 1\nc\ttrue\n' >"$T/jobs2"
SEC_LOCK=$T/lock SEC_JOBS=$T/jobs2 "$R" >/dev/null 2>&1
t "exit 1 of a job alone is success" '[ $? = 0 ]'
# second run while the lock is held is skipped
: >"$T/log"
printf 'a\techo a >>%s/log\n' "$T" >"$T/jobs3"
( exec 8>"$T/lock"; flock -n 8; SEC_LOCK=$T/lock SEC_JOBS=$T/jobs3 "$R" >"$T/out" 2>&1; echo $? >"$T/rc" )
t "held lock: skipped, exit 0, no job ran" '[ "$(cat "$T/rc")" = 0 ] && [ ! -s "$T/log" ] && grep -q skipping "$T/out"'
# one missing env file: that job is skipped, the others still run
: >"$T/log"
printf 'a\techo a >>%s/log\t%s/missing.env\nb\techo b >>%s/log\t%s/here.env\nc\techo c >>%s/log\n' "$T" "$T" "$T" "$T" "$T" >"$T/jobs4"
: >"$T/here.env"
SEC_LOCK=$T/lock SEC_JOBS=$T/jobs4 "$R" >"$T/out" 2>&1; rc=$?
t "missing env file: job skipped, others ran, exit 0" '[ $rc = 0 ] && [ "$(tr "\n" " " <"$T/log")" = "b c " ] && grep -q "a not installed" "$T/out"'
t "service env files all have - prefix" '[ "$(grep -c "^EnvironmentFile=-" "$D/security-checks.service")" = 3 ] && ! grep -q "^EnvironmentFile=[^-]" "$D/security-checks.service"'
exit $fail
