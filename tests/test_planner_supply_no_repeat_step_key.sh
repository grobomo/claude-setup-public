#!/bin/bash
# #3547: p0_step.py pick hands each worker a different free step key.
D=$(cd "$(dirname "$0")/.." && pwd)
P=$D/modules/runner/p0_step.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
for i in 1 2 3 4 5 6; do
  echo "{\"key\":\"dl-k$i\",\"kind\":\"delegate\",\"fact\":\"t$i\"}"
done > "$T/feed"
C=$T/claims; : > "$C"; : > "$T/ticks"
pick() { python3 -I "$P" pick --workers "$1" --feed "$T/feed" \
  --claims "$C" --ticks "$T/ticks"; }
r1=$(pick w1,w2,w3)
[ "$(echo "$r1" | wc -l)" = 3 ] && [ "$(echo "$r1" | awk '{print $2}' | sort -u | wc -l)" = 3 ] \
  && ok "1 three different keys" || no "1 three keys: $r1"
r2=$(pick w1,w2,w3)
all=$(printf '%s\n%s\n' "$r1" "$r2" | awk '{print $2}' | sort -u | wc -l)
dup=$(grep -o '"key": "[^"]*"' "$C" | sort | uniq -d | wc -l)
[ "$all" = 6 ] && [ "$dup" = 0 ] && ok "2 second round other keys" \
  || no "2 second round: all=$all dup=$dup"
# 3: titles and posted ticks exclude
: > "$C"; rm -f "$C.counts"
{ cat "$T/feed"; echo '{"key":"card-9","kind":"card","title":"x dl-k1 y","fact":""}'; } > "$T/f3"
echo "{\"t\":$(date +%s),\"result\":\"posted\",\"keys\":[\"dl-k2\"]}" > "$T/ticks"  # fresh: inside PLANNER_POSTED_HOLD_S (#3751)
r=$(python3 -I "$P" pick --workers a,b,c,d,e --feed "$T/f3" --claims "$C" --ticks "$T/ticks")
echo "$r" | grep -qE 'dl-k1$|dl-k2$' && no "3 excluded key picked: $r" \
  || { [ "$(echo "$r" | wc -l)" = 4 ] && ok "3 named/posted keys skipped" || no "3 count: $r"; }
# 4: lease
: > "$T/ticks"
echo '{"key":"dl-k1","worker":"w9","t":1}' > "$C"; rm -f "$C.counts"
r=$(P0_STEP_LEASE_S=10 pick w1,w2,w3,w4,w5,w6)
[ "$(echo "$r" | wc -l)" = 6 ] && ok "4 old claim free" || no "4 lease: $r"
: > "$C"; echo "{\"key\":\"dl-k1\",\"worker\":\"w9\",\"t\":$(date +%s)}" > "$C"; rm -f "$C.counts"
r=$(pick w1,w2,w3,w4,w5,w6)
[ "$(echo "$r" | wc -l)" = 5 ] && ok "4b fresh claim held" || no "4b: $r"
# 5: none free
pick w1,w2,w3,w4,w5,w6 > /dev/null
r=$(pick w1); rc=$?
[ -z "$r" ] && [ $rc = 0 ] && ok "5 none free: silent, exit 0" || no "5: rc=$rc $r"
# 6: parallel
: > "$C"; rm -f "$C.counts"
for i in 1 2 3; do pick w$i > "$T/o$i" & done; wait
n=$(cat "$T"/o? | awk '{print $2}' | sort | wc -l)
u=$(cat "$T"/o? | awk '{print $2}' | sort -u | wc -l)
[ "$n" = 3 ] && [ "$u" = 3 ] && ok "6 parallel runs no repeat" || no "6: n=$n u=$u"
exit $fail
