#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4864: the 5 min filer run is bounded: cap, newest first, no old or
# superseded key, time budget, one board read, no twin after a crash.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T DELEGATE_BOARD=$T/board DELEGATE_FIND_ANY=$T/find DELEGATE_CARDS_CMD=$T/cards
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
cat > "$T/board" <<'B'
#!/bin/sh
echo "$3" >> "$STATE_DIR/adds"
echo "Queued: #$(wc -l < "$STATE_DIR/adds") $3"
B
cat > "$T/find" <<'F'
#!/bin/sh
echo "$1" >> "$STATE_DIR/lookups"
sleep "$(cat "$STATE_DIR/slow" 2>/dev/null || echo 0)"
exit 0
F
cat > "$T/cards" <<'C'
#!/bin/sh
echo x >> "$STATE_DIR/reads"
cat "$STATE_DIR/cards.json" 2>/dev/null || echo "[]"
C
chmod +x "$T/board" "$T/find" "$T/cards"
NOW=1000000
# 30 keys: 01-10 old (>24 h), 11-13 superseded, 14-30 fresh; t rises with id
for i in $(seq 1 30); do
  id=$(printf 'dl-%08x' "$i")
  if [ "$i" -le 10 ]; then t=$((NOW - 200000 + i)); else t=$((NOW - 3600 + i)); fi
  printf '{"key":"%s","t":%d,"text":"Plan: job %d. Steps: 1. x"}\n' "$id" "$t" "$i" >> "$T/delegate.jsonl"
done
printf '{"key":"dl-000000ff","t":%d,"text":"Plan: new. Steps: 1. x. It supersedes dl-0000000b, supersedes dl-0000000c and supersedes dl-0000000d."}\n' "$((NOW - 100))" >> "$T/delegate.jsonl"
F=$R/tools/file-delegate-cards
# an already carded fresh key is found on the one board read, no lookup
echo '[{"number":9,"title":"dl-0000001e: job 30."}]' > "$T/cards.json"
out=$("$F" --clock --now $NOW); adds=$(cat "$T/adds" 2>/dev/null)
[ "$(wc -l < "$T/adds")" = 5 ] && ok "run 1 adds the cap (5)" || no "cap: $adds"
[ "$(sed -n 1p "$T/adds")" = "new." ] && ok "newest first" || no "order: $adds"
echo "$adds" | grep -q 'job 2[0-9]\.' && ok "fresh keys filed" || no "adds: $adds"
echo "$adds" | grep -Eq 'job (1|2|3|4|5|6|7|8|9|10|11|12|13)\.$' && no "old or superseded filed: $adds" || ok "no old or superseded key"
grep -q 'dl-0000001e' "$T/lookups" && no "titled key looked up" || ok "titled key found without lookup"
[ "$(wc -l < "$T/reads")" = 1 ] && ok "board read once" || no "reads"
echo "$out" | grep -q '^run: added 5 found 1 folded 3 old 10 capped' && ok "counts line" || no "counts: $(echo "$out" | tail -1)"
"$F" --clock --now $NOW >/dev/null
[ "$(wc -l < "$T/adds")" = 10 ] && ok "run 2 adds the next batch" || no "run 2: $(wc -l < "$T/adds")"
sort "$T/adds" | uniq -d | grep -q . && no "twin card" || ok "no twin"
# crash between add and log: the card exists on the board, no ledger row
rm "$T/delegate-cards.jsonl" "$T/adds"
python3 -I -c '
import json
print(json.dumps([{"number":n,"title":"dl-%08x: job."%n} for n in list(range(14,31))+[255]]))' > "$T/cards.json"
"$F" --clock --now $NOW >/dev/null
[ ! -e "$T/adds" ] && ok "after a crash: found, nothing added twice" || no "twin after crash"
# time budget: slow lookup, budget 1 s
rm "$T/delegate-cards.jsonl" "$T/cards.json"; echo 2 > "$T/slow"
s=$(date +%s); "$F" --now $NOW --budget 1 >/dev/null; e=$(( $(date +%s) - s ))
[ "$e" -lt 6 ] && ok "budget stops the run (${e}s)" || no "budget ${e}s"
# ledger: old keys are counted apart
"$R/tools/delegate-ledger" --summary --now $NOW | grep -q '10 older than 24 h' && ok "summary counts old keys" || no "summary: $("$R/tools/delegate-ledger" --summary --now $NOW)"
exit $fail
