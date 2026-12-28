#!/bin/bash
# #3710: bad lines in the ticks file are skipped, not fatal.
D=$(cd "$(dirname "$0")/.." && pwd)
P=$D/modules/runner/p0_step.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
for i in 1 2 3; do
  echo "{\"key\":\"dl-k$i\",\"kind\":\"delegate\"}"
done > "$T/feed"
G='not json at all'
A='["dl-k2","dl-k3"]'
H='{"result":"posted","keys":["dl-k'
V='{"result":"posted","keys":["dl-k1"]}'
printf '%s\n' "$G" "$A" "$H" "$V" > "$T/t1"
printf '%s\n' "$G" "$A" "$H" > "$T/t2"
run() {
  : > "$T/claims"
  python3 -I "$P" pick --workers w1,w2 \
    --feed "$T/feed" --claims "$T/claims" \
    --ticks "$1"
}
# a: bad lines plus one posted row (dl-k1)
r=$(run "$T/t1"); rc=$?
k=$(echo "$r" | awk 'NF{print $2}' | sort | tr '\n' ' ')
if [ $rc = 0 ] && [ "$k" = "dl-k2 dl-k3 " ]; then
  echo "ok   bad lines skipped, posted key held"
else echo "FAIL a rc=$rc: $r"; fail=1; fi
# b: only bad lines: each worker gets a key
r=$(run "$T/t2"); rc=$?
n=$(echo "$r" | awk 'NF{print $2}' | sort -u | grep -c .)
if [ $rc = 0 ] && [ "$n" = 2 ]; then
  echo "ok   only bad lines: 2 workers, 2 keys"
else echo "FAIL b rc=$rc: $r"; fail=1; fi
exit $fail
