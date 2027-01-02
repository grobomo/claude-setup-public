#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5263: the filer never starves a key: 30 keys arrive 5 per run,
# each is carded within 3 runs of its arrival (RCA 0258).
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T DELEGATE_BOARD=$T/board DELEGATE_FIND_ANY=$T/find DELEGATE_CARDS_CMD=$T/cards
printf '#!/bin/sh\necho "$3" >> "$STATE_DIR/adds"\necho "Queued: #1 $3"\n' > "$T/board"
printf '#!/bin/sh\nexit 0\n' > "$T/find"
printf '#!/bin/sh\necho "[]"\n' > "$T/cards"
chmod +x "$T/board" "$T/find" "$T/cards"
fail=0; NOW=1000000
F=$R/tools/file-delegate-cards
# run r (1..8): keys 5(r-1)+1..5r arrive just before it; a run adds at most 5,
# so the queue is always full (worst case for starvation)
# one key waiting before run 1 (a backlog of 1 never drains at 5 in, 5 out)
printf '{"key":"dl-0000ffff","t":%d,"text":"Plan: first. Steps: 1. x"}\n' "$((NOW - 3000))" >> "$T/delegate.jsonl"
for r in $(seq 1 8); do
  for j in 1 2 3 4 5; do
    i=$(( (r-1)*5 + j ))
    printf '{"key":"dl-%08x","t":%d,"text":"Plan: k%d. Steps: 1. x"}\n' "$i" "$((NOW + r*300 - 100 + j))" "$i" >> "$T/delegate.jsonl"
  done
  "$F" --clock --now $((NOW + r*300)) >/dev/null
  n=$(wc -l < "$T/adds")
  # every key that arrived 3 runs ago must be carded now
  if [ "$r" -ge 3 ]; then
    old=$(( (r-3)*5 + 5 ))
    grep -qx 'first\.' "$T/adds" || { echo "FAIL - first not carded by run $r"; fail=1; }
    for i in $(seq 1 $old); do
      grep -qx "k$i\." "$T/adds" || { echo "FAIL - k$i not carded by run $r"; fail=1; }
    done
  fi
done
grep -qx "first\." "$T/adds" || { echo "FAIL - oldest key never carded"; fail=1; }
[ "$(wc -l < "$T/adds")" = 40 ] || { echo "FAIL - adds $(wc -l < "$T/adds")"; fail=1; }
[ $fail = 0 ] && echo "ok - no key waits past 3 runs"
exit $fail
