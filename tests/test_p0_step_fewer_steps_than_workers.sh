#!/bin/bash
# #3670: 2 free steps, 3 standby workers: 2 different keys, third gets none.
D=$(cd "$(dirname "$0")/.." && pwd)
P=$D/modules/runner/p0_step.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
for i in 1 2; do
  echo "{\"key\":\"dl-k$i\",\"kind\":\"delegate\",\"fact\":\"t$i\"}"
done > "$T/feed"
: > "$T/claims"; : > "$T/ticks"
r=$(python3 -I "$P" pick --workers w1,w2,w3 --feed "$T/feed" \
  --claims "$T/claims" --ticks "$T/ticks"); rc=$?
n=$(echo "$r" | grep -c .)
u=$(echo "$r" | awk 'NF{print $2}' | sort -u | wc -l)
w=$(echo "$r" | awk 'NF{print $1}' | sort -u | wc -l)
dup=$(grep -o '"key": "[^"]*"' "$T/claims" | sort | uniq -d | wc -l)
if [ $rc = 0 ] && [ "$n" = 2 ] && [ "$u" = 2 ] && [ "$w" = 2 ] \
  && [ "$dup" = 0 ] && ! echo "$r" | grep -q w3; then
  echo "ok   2 steps, 3 workers: 2 keys once, w3 empty"
else echo "FAIL rc=$rc n=$n u=$u w=$w dup=$dup: $r"; fail=1; fi
exit $fail
