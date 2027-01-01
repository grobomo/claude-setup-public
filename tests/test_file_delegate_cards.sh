#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4834: tools/file-delegate-cards is idempotent and fails closed.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T DELEGATE_BOARD=$T/board DELEGATE_FIND_ANY=$T/find DELEGATE_CARDS_CMD=$T/cards
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
# fake board: logs calls; $T/mode = ok|refuse|flaky
cat > "$T/board" <<'B'
#!/bin/sh
echo "$*" >> "$STATE_DIR/calls"
case $(cat "$STATE_DIR/mode") in
  ok) echo "Queued: #42 $3" ;;
  refuse) echo "board: refused: twin of #5" >&2; exit 3 ;;
  *) echo "gh: 502" >&2; exit 1 ;;
esac
B
# fake lookup: $T/found holds numbers; $T/findfail makes it fail
cat > "$T/find" <<'F'
#!/bin/sh
[ -e "$STATE_DIR/findfail" ] && { echo down >&2; exit 1; }
cat "$STATE_DIR/found" 2>/dev/null; exit 0
F
printf '#!/bin/sh\ncat "$STATE_DIR/cards.json" 2>/dev/null || echo "[]"\n' > "$T/cards"
chmod +x "$T/board" "$T/find" "$T/cards"
F=$R/tools/file-delegate-cards
row() { printf '{"key":"%s","t":1000,"text":"%s"}\n' "$1" "$2" >> "$T/delegate.jsonl"; }
row dl-0000000a "Plan: build A now. Steps: 1. a"
row dl-0000000b "a note, not a full spec"
echo ok > "$T/mode"
out=$("$F" --now 2000 | grep -v "^run:")
[ "$out" = "dl-0000000a carded #42" ] && ok "adds one card" || no "add: $out"
grep -q -- 'add Queued build A now\. -F .* --key dl-0000000a' "$T/calls" && ok "title and key" || no "call: $(cat "$T/calls")"
"$F" --now 2100 >/dev/null
[ "$(wc -l < "$T/calls")" = 1 ] && ok "second run adds nothing" || no "idempotent"
row dl-0000000c "Job: build C. Done when: x"
echo 77 > "$T/found"
out=$("$F" --now 2200 | grep -v "^run:")
[ "$out" = "dl-0000000c carded #77 (found)" ] && [ "$(wc -l < "$T/calls")" = 1 ] && ok "board lookup prevents twin" || no "found: $out"
rm "$T/found"; row dl-0000000d "Job: build D. Done when: x"
touch "$T/findfail"
"$F" --now 2300 >/dev/null 2>&1; rc=$?
[ $rc = 1 ] && [ "$(wc -l < "$T/calls")" = 1 ] && ok "lookup failure fails closed" || no "closed rc=$rc"
rm "$T/findfail"; echo refuse > "$T/mode"
"$F" --now 2400 | grep -q 'dl-0000000d dead refused:' && ok "refused is dead" || no "refused"
"$R/tools/file-delegate-cards" --requeue dl-0000000d >/dev/null
echo flaky > "$T/mode"; export FILE_BASE_S=100 FILE_MAX_TRIES=3
"$F" --now 3000 | grep -q 'dl-0000000d retry 1' && ok "transient retries" || no "retry"
"$F" --now 3050 | grep -q 'dl-0000000d waits' && ok "backoff waits" || no "backoff"
"$F" --now 3200 | grep -q 'retry 2' && ok "retry 2 after base" || no "retry2"
"$F" --now 3500 | grep -q 'dead retries exhausted' && ok "capped" || no "cap"
exit $fail
