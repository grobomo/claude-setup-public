#!/bin/bash
# #3644: p0_step.py pick: bad usage exits 2; empty or missing feed
# is silent, exit 0; extra workers get no line.
D=$(cd "$(dirname "$0")/.." && pwd)
P=$D/modules/runner/p0_step.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
C=$T/claims
run() { python3 -I "$P" "$@" 2>"$T/err"; }
# 1: no --workers
out=$(run pick --feed "$T/f" --claims "$C"); rc=$?
[ $rc = 2 ] && [ -z "$out" ] && ok "1 no --workers: exit 2, silent" \
  || no "1: rc=$rc out=$out"
# 2: unknown subcommand
out=$(run bogus --workers w1 --feed "$T/f" --claims "$C"); rc=$?
[ $rc = 2 ] && [ -z "$out" ] && ok "2 unknown subcommand: exit 2" \
  || no "2: rc=$rc out=$out"
# 2b: no feed or claims at all
out=$(env -u P0_STEP_FEED -u P0_STEP_CLAIMS python3 -I "$P" pick --workers w1 2>/dev/null); rc=$?
[ $rc = 2 ] && [ -z "$out" ] && ok "2b no feed/claims: exit 2" \
  || no "2b: rc=$rc out=$out"
# 3: missing feed
out=$(run pick --workers w1,w2 --feed "$T/none" --claims "$C"); rc=$?
[ $rc = 0 ] && [ -z "$out" ] && ok "3 missing feed: silent, exit 0" \
  || no "3: rc=$rc out=$out"
# 4: only non-delegate rows
: > "$C"
echo '{"key":"card-1","kind":"card","title":"t","fact":"f"}' > "$T/f4"
echo '{"key":"dl-x","kind":"note"}' >> "$T/f4"
out=$(run pick --workers w1,w2 --feed "$T/f4" --claims "$C"); rc=$?
[ $rc = 0 ] && [ -z "$out" ] && [ ! -s "$C" ] \
  && ok "4 non-delegate feed: silent, no claim" \
  || no "4: rc=$rc out=$out claims=$(cat "$C")"
# 5: more workers than keys
: > "$C"
printf '%s\n' '{"key":"dl-a","kind":"delegate"}' \
  '{"key":"dl-b","kind":"delegate"}' > "$T/f5"
out=$(run pick --workers w1,w2,w3,w4 --feed "$T/f5" --claims "$C"); rc=$?
n=$(echo "$out" | wc -l)
u=$(echo "$out" | awk '{print $2}' | sort -u | wc -l)
[ $rc = 0 ] && [ "$n" = 2 ] && [ "$u" = 2 ] \
  && ! echo "$out" | grep -qE '^(w3|w4) ' \
  && [ "$(wc -l < "$C")" = 2 ] \
  && ok "5 extra workers get no line" || no "5: rc=$rc out=$out"
exit $fail
