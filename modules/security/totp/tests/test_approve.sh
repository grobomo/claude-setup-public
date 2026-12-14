#!/bin/bash
# Tests approve.py: request -> confirm (real verifier) -> check.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
A=$D/approve.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/d"; chmod 755 "$T/d"
echo GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ > "$T/sec"; chmod 600 "$T/sec"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (rc=$rc)"; fail=$((fail+1)); fi; }
# ap ARGS: approve.py with a temp dir, fixed clock N (default 59)
ap() { APPROVE_NOW=${N:-59} python3 -I "$A" --dir "${DIR:-$T/d}" --no-owner-check "$@" >/dev/null 2>&1; rc=$?; }
# conf CODE ID: confirm with the real verifier; its clock is t=59 (code 287082)
conf() { APPROVE_NOW=${N:-59} TOTP_NOW=59 python3 -I "$A" --dir "$T/d" --no-owner-check confirm --id "$2" --secret-file "$T/sec" --state-file "${ST:-$T/st}" --stdin <<< "$1" 2>/dev/null; rc=$?; }

ap request --id r1 --text "grant sudo 5 min"; check "T1 request ok" '[ $rc = 0 ] && [ -f "$T/d/r1.req" ]'
ap check --id r1 --text "grant sudo 5 min"; check "T2 no record before confirm" '[ $rc = 1 ]'
conf 000000 r1; check "T3 wrong code refused, no record" '[ $rc = 1 ] && [ ! -f "$T/d/r1.ok" ]'
conf 287082 r1; check "T4 right code -> record" '[ $rc = 0 ] && [ -f "$T/d/r1.ok" ]'
ap check --id r1 --text "grant sudo 5 min"; check "T5 check matches same text" '[ $rc = 0 ]'
ap check --id r1 --text "grant sudo 60 min"; check "T6 other text refused" '[ $rc = 1 ]'
ap check --id r2 --text "grant sudo 5 min"; check "T7 other id refused" '[ $rc = 1 ]'
N=700 ap check --id r1 --text "grant sudo 5 min"; check "T8 record expires after 10 min" '[ $rc = 1 ]'
ap check --id r1 --text "grant sudo 5 min" --consume; first=$rc
ap check --id r1 --text "grant sudo 5 min" --consume
check "T9 consume works once" '[ $first = 0 ] && [ $rc = 1 ]'
ap request --id r1 --text x; check "T10 used id cannot be requested again" '[ $rc = 2 ]'
ap request --id ../evil --text x; check "T11 path-like id refused" '[ $rc = 2 ]'
ap request --id r3 --text "a"; N=700 conf 287082 r3
check "T12 expired request cannot be confirmed" '[ $rc = 1 ] && [ ! -f "$T/d/r3.ok" ]'
# replay: r4 confirmed with the code already used for r1
ap request --id r4 --text "b"; conf 287082 r4
check "T13 code already used for r1 is replay: refused" '[ $rc = 1 ] && [ ! -f "$T/d/r4.ok" ]'
# a forged request edit (text swapped after request) is caught
ap request --id r5 --text "small"; sed -i 's/small/BIG/' "$T/d/r5.req"
ST=$T/st5 conf 287082 r5; check "T14 edited request refused" '[ $rc = 2 ] && [ ! -f "$T/d/r5.ok" ]'
chmod 777 "$T/d"; ap request --id r6 --text x
check "T15 world-writable dir refused" '[ $rc = 2 ]'; chmod 755 "$T/d"
rc=0; python3 -I "$A" --dir "$T/d" request --id r7 --text x 2>/dev/null || rc=$?
check "T16 owner check default: non-root dir refused" '[ "$(id -u)" = 0 ] || [ $rc = 2 ]'
# notify hook (#249 part 4): command in a file, message on stdin
printf '%s\n' "tee $T/got" > "$T/nf"; chmod 600 "$T/nf"
ap request --id n1 --text "grant sudo" --notify-file "$T/nf"
check "T17 notify runs, gets id+text on stdin" '[ $rc = 0 ] && grep -q "Approve n1? grant sudo" "$T/got"'
printf 'false\n' > "$T/nf"; ap request --id n2 --text x --notify-file "$T/nf"
check "T18 failing notify does not fail the request" '[ $rc = 0 ] && [ -f "$T/d/n2.req" ]'
printf '%s\n' "touch $T/ran" > "$T/nf"; chmod 666 "$T/nf"; ap request --id n3 --text x --notify-file "$T/nf"
check "T19 world-writable notify file not run" '[ $rc = 0 ] && [ ! -f "$T/ran" ]'
ap request --id n4 --text x --notify-file "$T/none"
check "T20 no notify file = plain request" '[ $rc = 0 ] && [ -f "$T/d/n4.req" ]'
printf '%s\n' "tee $T/got5" > "$T/nf"; chmod 600 "$T/nf"; ap request --id n5 --text '$(touch '"$T"'/inj2)' --notify-file "$T/nf"
check "T21 no shell: nothing interpreted" '[ ! -f "$T/inj2" ] && grep -q "inj2" "$T/got5"'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
