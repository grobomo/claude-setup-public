#!/bin/bash
# Tests for tools/report-l1-dispatch (fake L2 log, file l1.log).
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S="$D/tools/report-l1-dispatch"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() {
  if eval "$2"; then pass=$((pass+1)); echo "PASS  $1"
  else fail=$((fail+1)); echo "FAIL  $1"; echo "      out: $out"; fi
}
export L1_LOG="$T/l1.log"
run() { out=$(python3 -I "$S" "$@" 2>&1); rc=$?; }
now=$(date '+%Y-%m-%d %H:%M:%S CST')
old=$(date -d '-3 days' '+%Y-%m-%d %H:%M:%S CST')
e() { printf '{"at": "%s", "issue": "o/r#%s", "mode": "%s", %s}\n' "$@"; }
{
e "$now" 1 dispatch '"labelled": true, "reason": "ok"'
e "$now" 2 dispatch '"labelled": false, "why": "L2: needs the user"'
e "$now" 3 dispatch '"labelled": false, "why": "L2: needs the user"'
e "$now" 4 dispatch '"labelled": false, "why": "label: gh failed"'
e "$now" 5 dispatch '"labelled": false, "why": "say: outbox full, and a long tail of stderr text"'
e "$now" 15 dispatch '"labelled": false, "why": "say: exit 3: refused: open ask"'
e "$now" 16 dispatch '"labelled": false, "why": "say: exit 3: refused: open ask"'
e "$now" 17 dispatch '"labelled": false, "why": "say: exit 1: gh: HTTP 502 and a very long tail of stderr text"'
e "$now" 12 dispatch '"labelled": false, "why": "gh: rate limit"'
e "$now" 13 dispatch '"labelled": false, "why": "post: comment failed"'
e "$now" 14 dispatch '"labelled": false, "why": "owner login unknown"'
e "$now" 8 dispatch '"labelled": false, "why": "gh: auth failed"'
e "$now" 9 dispatch '"labelled": false, "why": "gh: auth failed"'
e "$now" 10 dispatch '"labelled": false, "why": "gh: auth failed"'
e "$now" 11 dispatch '"labelled": false, "why": "gh: auth failed"'
e "$now" 6 triage '"posted": true'
e "$old" 7 dispatch '"labelled": true, "reason": "ok"'
echo 'not json'
} > "$L1_LOG"
run
check "R1 counts today, triage and old skipped" '[ $rc = 0 ] && echo "$out" | grep -q "asked 15, labelled 1, no 2, errors 12"'
check "R2 top no reason counted" 'echo "$out" | grep -q "no x2: L2: needs the user"'
check "R3 labelled list" 'echo "$out" | grep -q "^labelled: #1$"'
check "R4 label missing with fix" 'echo "$out" | grep -q "LABEL MISSING #4 .*gh issue edit 4 --add-label worker-ok"'
check "R5 say error is not label missing" '! echo "$out" | grep -q "MISSING #5"'
check "R9 errors not listed as no reasons" '! echo "$out" | grep -q "no x.*: \\(say\\|label\\):"'
check "R10 top error with 3 issues max" 'echo "$out" | grep -q "error x5: gh: (#12 #8 #9)$"'
check "R11 label and say errors listed" 'echo "$out" | grep -q "error x4: say: (#5 #15 #16)" && echo "$out" | grep -q "error x1: label: (#4)"'
check "R12 error counts sum to total" '[ "$(echo "$out" | sed -n "s/^  error x\\([0-9]*\\):.*/\\1/p" | awk "{s+=\$1} END{print s}")" = 12 ]'
check "R14 say: top 2 details with counts" 'echo "$out" | grep -qx "    x2  exit 3: refused: open ask" && echo "$out" | grep -q "^    x1  "'
check "R15 detail lines fit 38 columns" '[ -z "$(echo "$out" | grep "^    x" | awk "length>38")" ]'
check "R16 only 2 details per prefix" '[ "$(echo "$out" | sed -n "/error x4: say:/,/error x/p" | grep -c "^    x")" = 2 ]'
check "R13 gh reasons merge in one line" '[ "$(echo "$out" | grep -c "error x.*: gh:")" = 1 ]'
run --days 7
check "R6 --days 7 includes old" 'echo "$out" | grep -q "asked 16, labelled 2" && echo "$out" | grep -q "^labelled: #1 #7$"'
L1_LOG="$T/none" run
check "R7 no log: zeros, rc 0" '[ $rc = 0 ] && echo "$out" | grep -q "asked 0"'
run --days x
check "R8 bad arg: rc 2" '[ $rc = 2 ]'
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
