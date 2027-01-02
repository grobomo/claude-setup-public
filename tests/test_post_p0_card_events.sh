#!/usr/bin/env bash
# Tests #3685: tools/post-p0-card-events posts one note per event.
# Fake board, fake gh, fake post command; STATE_DIR in a temp dir.
# Usage: bash tests/test_post_p0_card_events.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/st BOARD_CMD=$T/board GH_CMD=$T/gh POST_CMD=$T/post
printf '#!/bin/sh\n[ -f %s/boardfail ] && { echo boom >&2; exit 1; }\ncat %s/cards\n' "$T" "$T" > "$T/board"
# #5213: the fake answers only a search by card number (not the last 100)
printf '#!/bin/sh\ncase "$*" in *"--search #31 in:title"*) ;; *) echo "[]"; exit 0;; esac\necho "[{\\"number\\":901,\\"title\\":\\"#31 First title (part of #20)\\"}]"\n' > "$T/gh"
# #4456: postrc holds the exit code to fake (2 = gate refusal, 1 = locked DB)
printf '#!/bin/sh\n[ -f %s/postfail ] && exit 1\nif [ -f %s/postrc ]; then echo "refused: try $(cat %s/postrc)" >&2; exit $(cat %s/postrc); fi\n[ "$2 $3 $4" = "--no-ask --as L4 service" ] || { echo "no voice: $*" >&2; exit 9; }\necho "$5|$6" >> %s/posts\n' "$T" "$T" "$T" "$T" "$T" > "$T/post"
chmod +x "$T/board" "$T/gh" "$T/post"
cards() { # args: number status state label
  printf '[' > "$T/cards"; local s=""
  while [ $# -ge 4 ]; do
    printf '%s{"number":%s,"title":"T%s","status":"%s","state":"%s","labels":["%s"]}' "$s" "$1" "$1" "$2" "$3" "$4" >> "$T/cards"
    s=","; shift 4
  done; printf ']' >> "$T/cards"
}
run() { python3 -I "$ROOT/tools/post-p0-card-events" --p0 20 2>"$T/err"; }
n() { [ -f "$T/posts" ] && wc -l < "$T/posts" || echo 0; }
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (posts=$(n))"; fail=$((fail+1)); fi; }
cards 31 Now OPEN p0-of-20 32 Now OPEN p0-of-20
run
check "first run records, posts nothing" '[ "$(n)" = 0 ] && [ -f "$STATE_DIR/p0-card-events.json" ]'
cards 31 Done CLOSED p0-of-20 32 "Waiting on user" OPEN p0-of-20 33 Now OPEN p0-of-21
sed -i 's/"title":"T31"/"title":"First title"/; s/"title":"T32"/"title":"Second title"/' "$T/cards"
run
check "closed gives one post with PR" 'grep -qx "#20|#31 First title: closed (PR 901)" "$T/posts"'
check "needs-you gives one post" 'grep -qx "#20|#32 Second title: needs you: Waiting on user" "$T/posts"'
check "exactly two posts" '[ "$(n)" = 2 ]'
run
check "unchanged board posts nothing" '[ "$(n)" = 2 ]'
cards 31 Done CLOSED p0-of-20 32 "Pending approval" OPEN p0-of-20
run
check "waiting -> pending approval is not a new event" '[ "$(n)" = 2 ]'
cards 31 Done CLOSED p0-of-20 32 Now OPEN p0-of-20
run
cards 31 Done CLOSED p0-of-20 32 "Pending approval" OPEN p0-of-20
sed -i 's/"title":"T32"/"title":"Second title"/' "$T/cards"
run
check "back to Now then needs you again: one more" '[ "$(n)" = 3 ] && tail -1 "$T/posts" | grep -q "needs you: Pending approval"'
cards 40 Queued OPEN p0-of-20 41 Now OPEN p0-of-20 42 Done CLOSED p0-of-21
run
check "Queued, Now, other label: no post" '[ "$(n)" = 3 ]'
touch "$T/boardfail"; run; rc=$?; export rc
check "board failure: exit 1, one stderr line, no post" '[ $rc = 1 ] && [ "$(wc -l < "$T/err")" = 1 ] && [ "$(n)" = 3 ]'
rm "$T/boardfail"
cards 43 Done CLOSED p0-of-20
touch "$T/postfail"; run
rm "$T/postfail"; run
check "failed post is retried next run" '[ "$(n)" = 4 ]'
# --dry-run (#3700): prints the note, posts nothing, writes no state.
S=$STATE_DIR/p0-card-events.json
cp "$S" "$T/before"
cards 43 Done CLOSED p0-of-20 44 "Waiting on user" OPEN p0-of-20
sed -i 's/"title":"T44"/"title":"Dry title"/' "$T/cards"
python3 -I "$ROOT/tools/post-p0-card-events" --p0 20 --dry-run >"$T/out" 2>"$T/err"
check "dry run prints the note" 'grep -qx "#44 Dry title: needs you: Waiting on user" "$T/out"'
check "dry run posts nothing" '[ "$(n)" = 4 ]'
check "dry run leaves state unchanged" 'cmp -s "$S" "$T/before"'
STATE_DIR=$T/dry python3 -I "$ROOT/tools/post-p0-card-events" --p0 20 --dry-run >/dev/null 2>&1
check "dry run writes no new state file" '[ ! -e "$T/dry/p0-card-events.json" ]'
run
check "after dry run, live run still posts it" '[ "$(n)" = 5 ]'
# #4456: refusals are dead-lettered, other failures retried 3 times.
# shellcheck disable=SC2034  # used inside eval check strings
DL=$STATE_DIR/p0-card-events-dead.jsonl
# shellcheck disable=SC2034
before=$(n)
cards 44 "Waiting on user" OPEN p0-of-20 45 Done CLOSED p0-of-20
echo 2 > "$T/postrc"; run; rm "$T/postrc"
check "exit 2: one dead-letter row" '[ "$(wc -l < "$DL")" = 1 ] && grep -q "\"card\": 45" "$DL" && grep -q "refused: try 2" "$DL" && grep -q "\"event\": \"closed\"" "$DL"'
check "exit 2: one stderr line" '[ "$(wc -l < "$T/err")" = 1 ]'
run
check "exit 2: not sent again next run" '[ "$(n)" = "$before" ]'
cards 44 "Waiting on user" OPEN p0-of-20 45 Done CLOSED p0-of-20 46 Done CLOSED p0-of-20
echo 1 > "$T/postrc"; run
check "exit 1 try 1: no dead letter, retried" '[ "$(wc -l < "$DL")" = 1 ]'
run
check "exit 1 try 2: still no dead letter" '[ "$(wc -l < "$DL")" = 1 ]'
run; rm "$T/postrc"
check "exit 1 try 3: dead-lettered" '[ "$(wc -l < "$DL")" = 2 ] && tail -1 "$DL" | grep -q "\"card\": 46"'
run
check "after dead letter: no post" '[ "$(n)" = "$before" ]'
cards 47 Done CLOSED p0-of-20
echo 1 > "$T/postrc"; run; rm "$T/postrc"; run
check "exit 1 once, then ok: posted, no dead letter" '[ "$(n)" = $((before+1)) ] && [ "$(wc -l < "$DL")" = 2 ]'
cards 47 Done CLOSED p0-of-20 50 Done CLOSED p0-of-20 51 Done CLOSED p0-of-20 52 Done CLOSED p0-of-20 53 Done CLOSED p0-of-20 54 Done CLOSED p0-of-20
rm -f "$T/posts"; run
# one post = one "#20|" prefix; the note's 5 lines follow it
check "5 due notes: one post" '[ "$(grep -c "^#20|" "$T/posts")" = 1 ]'
check "  ... one line per card" '[ "$(n)" = 5 ] && [ "$(grep -c "^#5[1-4] T5[1-4]: closed$" "$T/posts")" = 4 ] && grep -qx "#20|#50 T50: closed" "$T/posts"'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
