#!/bin/bash
# Tests for tools/delegate (#3346, card NJ of #1728).
# Run: bash tests/test_delegate.sh
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D/s
fail=0
# t NAME CMD...: ok when CMD succeeds, else FAIL.
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
k1=$(tools/delegate --draft "check the backup timer")
k2=$(tools/delegate --draft "check the backup timer")
t "key shape $k1" grep -qxE 'dl-[0-9a-f]{8}' <<<"$k1"
t "same text, same key" [ "$k1" = "$k2" ]
want=dl-$(printf %s "check the backup timer" | sha1sum | cut -c1-8)
t "key is sha1 of text" [ "$k1" = "$want" ]
t "two rows" [ "$(wc -l <"$STATE_DIR/delegate.jsonl")" = 2 ]
touch "$D/ev"
t "abs evidence" tools/delegate --draft "check x now" --evidence "$D/ev"
t "evidence kept" grep -qF "\"evidence\": [\"$D/ev\"]" "$STATE_DIR/delegate.jsonl"
tools/delegate --draft "check x now" --evidence ev 2>/dev/null; rc=$?
t "relative evidence rc 2 ($rc)" [ "$rc" = 2 ]
tools/delegate --draft "check x now" --evidence "$D/nope" 2>/dev/null; rc=$?
t "missing evidence rc 2 ($rc)" [ "$rc" = 2 ]
n=$(wc -l <"$STATE_DIR/delegate.jsonl")
tools/delegate --draft list 2>/dev/null; rc=$?
t "one word rc 2 ($rc)" [ "$rc" = 2 ]
t "one word writes no row" [ "$(wc -l <"$STATE_DIR/delegate.jsonl")" = "$n" ]
t usage grep -q usage <<<"$(tools/delegate 2>&1)"
tools/delegate --done dl-0123abcd >"$D/o"; rc=$?
t "done rc 0 ($rc)" [ "$rc" = 0 ]
t "done prints key" [ "$(cat "$D/o")" = dl-0123abcd ]
t "done row" grep -qF '"done": true, "key": "dl-0123abcd"' "$STATE_DIR/delegate.jsonl"
n=$(wc -l <"$STATE_DIR/delegate.jsonl")
for bad in dl-0123abc dl-0123abcg x dl-0123abcdef; do
  tools/delegate --done "$bad" 2>/dev/null; rc=$?
  t "done $bad rc 2 ($rc)" [ "$rc" = 2 ]
done
t "bad done writes no row" [ "$(wc -l <"$STATE_DIR/delegate.jsonl")" = "$n" ]
echo '{"at":"T1","q":"please do the user job today"}' >"$STATE_DIR/receptionist-chats.jsonl"
tools/delegate --draft 'Plan: do it. Step 1: write it. Files: a.py. Done when: the test passes. do "please do the user job today"' --priority user >"$D/o"; rc=$?
t "priority user rc 0 ($rc)" [ "$rc" = 0 ]
t "priority user row" grep -qF '"priority": "user"' "$STATE_DIR/delegate.jsonl"
n=$(wc -l <"$STATE_DIR/delegate.jsonl")
for bad in high User ""; do
  tools/delegate --draft "do the job" --priority "$bad" 2>/dev/null; rc=$?
  t "priority '$bad' rc 2 ($rc)" [ "$rc" = 2 ]
done
t "bad priority writes no row" [ "$(wc -l <"$STATE_DIR/delegate.jsonl")" = "$n" ]
exit $fail
