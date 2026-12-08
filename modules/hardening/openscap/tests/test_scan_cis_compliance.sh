#!/bin/sh
# Tests for scan-cis-compliance.sh. Run as root in a throwaway RHEL-family
# container (it installs packages). Also reports the scan's peak memory.
# Usage: sh tests/test_scan_cis_compliance.sh [SCRIPT]
# Checks are strings run later by eval, so shellcheck cannot see that
# $vars in single quotes expand (SC2016) or that vars are used (SC2034).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/scan-cis-compliance.sh}
[ "$(id -u)" = 0 ] || { echo "FATAL: run as root in a container"; exit 1; }
export OUT_ROOT=/tmp/oscap-test
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }

out=$(sh "$S" 'bad;name' 2>&1); rc=$?
check "1 bad profile name: usage, exit 2" '[ $rc -eq 2 ]'
out=$(echo no | sh "$S" 2>&1); rc=$?
check "2 answer no to install: exit 3, nothing installed" '[ $rc -eq 3 ] && ! rpm -q openscap-scanner >/dev/null 2>&1'
out=$(ASSUME_YES=1 sh "$S" list 2>&1); rc=$?
check "3 list: installs, shows cis_server_l1" '[ $rc -eq 0 ] && echo "$out" | grep -q "^  cis_server_l1$"'
out=$(sh "$S" no_such_profile 2>&1); rc=$?
check "4 unknown profile: exit 1" '[ $rc -eq 1 ] && echo "$out" | grep -q "Unknown profile"'
out=$(MIN_MEM_MB=99999999 sh "$S" 2>&1); rc=$?
check "5 too little memory: refuses" '[ $rc -eq 1 ] && echo "$out" | grep -q "free memory"'
if command -v /usr/bin/time >/dev/null 2>&1; then TM="/usr/bin/time -v"; else TM=""; fi
out=$($TM sh "$S" 2>/tmp/time.txt); rc=$?
echo "$out" | sed -n '/---8<---/,/---8<---/p' | sed 's/^/    /'
[ -n "$TM" ] && echo "    peak memory (oscap): $(awk -F': ' '/Maximum resident/ {print int($2/1024)" MB"}' /tmp/time.txt)"
D=$(find "$OUT_ROOT" -mindepth 1 -maxdepth 1 -type d | sort | tail -n 1)
echo "    script exit $rc; last script lines:"; echo "$out" | tail -n 6 | sed "s/^/      /"
dmesg 2>/dev/null | grep -i -E "killed process|out of memory" | tail -n 3 | sed "s/^/      dmesg: /"
echo "    saved files: $(cd "$D" && echo *)"
echo "    scan.log lines: $(wc -l < "$D/scan.log"); first and last lines:"
head -n 8 "$D/scan.log" | cut -c1-150 | cat -A | sed "s/^/      /"
tail -n 8 "$D/scan.log" | cut -c1-150 | sed "s/^/      /"
check "6 scan: exit 0, pass + fail counts" '[ $rc -eq 0 ] && echo "$out" | grep -q "^pass [0-9]" && echo "$out" | grep -q "^fail [0-9]"'
check "7 results and failed list saved" '[ -s "$D/results.xml" ] && [ -s "$D/failed-rules.txt" ]'
check "8 failed list = number of fail results" '[ "$(wc -l < "$D/failed-rules.txt")" -eq "$(echo "$out" | sed -n "s/^fail //p")" ]'
check "9 failed list holds short rule ids" '! grep -q "xccdf_org" "$D/failed-rules.txt" && grep -qE "^[a-z0-9_]+$" "$D/failed-rules.txt"'
out2=$(REPORT=1 $TM sh "$S" 2>/tmp/time2.txt); rc2=$?
[ -n "$TM" ] && echo "    peak memory with REPORT=1: $(awk -F': ' '/Maximum resident/ {print int($2/1024)" MB"}' /tmp/time2.txt)"
check "10 REPORT=1: scan still succeeds even if the report fails" '[ $rc2 -eq 0 ] && echo "$out2" | grep -q "^pass [0-9]"'
echo "    first failed rules:"; head -n 5 "$D/failed-rules.txt" | sed 's/^/      /'

echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
