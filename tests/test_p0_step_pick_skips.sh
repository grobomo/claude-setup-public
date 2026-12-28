#!/bin/bash
# #3669: p0_step.py pick skips a key in a live claim, in a posted
# tick row, or named in a non-delegate feed row; an expired claim
# frees it; two calls never hand out the same key twice.
D=$(cd "$(dirname "$0")/.." && pwd)
P=$D/modules/runner/p0_step.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
F=$T/feed; C=$T/claims; K=$T/ticks
: > "$K"
for k in dl-aaa dl-bbb dl-ccc dl-ddd; do
  echo "{\"key\":\"$k\",\"kind\":\"delegate\"}" >> "$F"
done
W=w1,w2,w3,w4
run() {
  python3 -I "$P" pick --workers $W --feed "$1" --claims "$C" \
    --ticks "$K" --main-log "$T/nolog" | awk '{print $2}'
}
now=$(date +%s)
# a: live claim on key 1
echo "{\"key\":\"dl-aaa\",\"worker\":\"x\",\"t\":$((now-60))}" > "$C"; rm -f "$C.counts"
out=$(run "$F")
! grep -qx dl-aaa <<<"$out" && [ "$(wc -l <<<"$out")" = 3 ] \
  && ok "a live claim: key 1 not returned" || no "a: $out"
# b: same claim, older than the lease (3600 s)
echo "{\"key\":\"dl-aaa\",\"worker\":\"x\",\"t\":$((now-4000))}" > "$C"; rm -f "$C.counts"
out=$(run "$F")
grep -qx dl-aaa <<<"$out" && ok "b expired claim: key 1 returned" \
  || no "b: $out"
# c: posted key in ticks
: > "$C"; rm -f "$C.counts"
echo '{"result":"posted","keys":["dl-bbb"]}' > "$K"
out=$(run "$F")
! grep -qx dl-bbb <<<"$out" && grep -qx dl-aaa <<<"$out" \
  && ok "c posted key not returned" || no "c: $out"
: > "$K"
# d: key named in a non-delegate row's fact
: > "$C"; rm -f "$C.counts"
cp "$F" "$T/feed2"
echo '{"key":"card-9","kind":"card","title":"t","fact":"see dl-ccc"}' \
  >> "$T/feed2"
out=$(run "$T/feed2")
! grep -qx dl-ccc <<<"$out" && grep -qx dl-ddd <<<"$out" \
  && ok "d key named in a fact not returned" || no "d: $out"
# e: two calls in a row share no key
: > "$C"; rm -f "$C.counts"
W=w1,w2
o1=$(run "$F"); o2=$(run "$F")
both=$(printf '%s\n%s\n' "$o1" "$o2" | grep . | sort)
[ "$(wc -l <<<"$both")" = 4 ] && [ -z "$(uniq -d <<<"$both")" ] \
  && ok "e two calls: no key twice" || no "e: $o1 / $o2"
exit $fail
