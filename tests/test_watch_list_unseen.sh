#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for #4988 (RCA 0238): the watch list is seen (first 1.5 KB of session
# facts, mid-turn line, rate limit), notes dedupe, auto-close, started stage.
cd "$(dirname "$0")/.." || exit 1
R=$PWD
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
export STATE_DIR=$T/st MANAGER_WATCH_DIR=$T/shared
mkdir -p "$STATE_DIR"
W=$R/tools/manager-watch
M=$R/modules/claude/continuous-work
overdue() { python3 -I - "$MANAGER_WATCH_DIR/$1.json" <<'X'
import json, sys
p = sys.argv[1]; n = json.load(open(p)); n["next"] = 1; json.dump(n, open(p, "w"))
X
}
# 1. twelve notes, a huge handoff: watch list in the first 1.5 KB, 8 lines, ask capped
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  id=$($W add --quote "problem number $i with a fairly long quote text that goes on and on and on" --at t --owner "#$i" --check false --every 5)
  [ $i -le 10 ] && overdue "$id"
done
ask=$(head -c 1500 /dev/zero | tr '\0' 'x')
printf 'written: now\ncurrent task: t\nopen ask: %s\nlast finding: f\nnext command: c\n' "$ask" >"$T/handoff.md"
sf=$(SESSION_HEADLESS=0 PACE_CMD='' PROJECT_DIR=$R HANDOFF_FIELDS_FILE=$T/handoff.md sh "$M/show-session-facts.sh" 2>/dev/null)
check "mode line is line 2, watch list line 3" 'printf "%s\n" "$sf" | sed -n 2p | grep -q "^- Mode" && printf "%s\n" "$sf" | sed -n 3p | grep -q "WATCH LIST"'
check "at most 8 note lines" '[ $(printf "%s\n" "$sf" | sed -n "4,\$p" | sed "/^- /,\$d" | wc -l) = 8 ]'
check "watch list ends inside the first 1.5 KB" '[ $(printf "%s\n" "$sf" | sed -n "1,11p" | wc -c) -lt 1500 ] && printf "%s\n" "$sf" | sed -n 11p | grep -q "^  w-"'
check "resume block after the watch list" '[ $(printf "%s\n" "$sf" | grep -n "^- RESUME HERE" | cut -d: -f1) -gt 11 ]'
check "open ask capped at 300 plus pointer" 'printf "%s\n" "$sf" | grep "open ask:" | grep -q "full text: $T/handoff.md" && [ $(printf "%s\n" "$sf" | grep "open ask:" | wc -c) -lt 420 ]'
check "overdue first" '$W list --short | head -1 | grep -q OVERDUE'
# 2. mid-turn hook: line names due notes, once per 10 min
# shellcheck disable=SC2120
mid() { echo "{}" | REMIND_HEADLESS=${1:-0} python3 -I "$M/watch-midturn.py"; }
out=$(mid)
check "mid-turn WATCH line" 'printf %s "$out" | grep -q "WATCH: 10 due: w-.* #"'
check "quote cut to 60" '! printf %s "$out" | grep -q "on and on and on\"\|and on and on and on"'
check "rate limited second call silent" '[ -z "$(mid)" ]'
rm -f "$STATE_DIR/watch-midturn-last"
check "headless run silent" '[ -z "$(mid 1)" ]'
touch -d "11 minutes ago" "$STATE_DIR/watch-midturn-last"
check "after 10 min it fires again" '[ -n "$(mid)" ]'
# 3. dedupe: same owner+check, other quote -> same id; old twins closed
a=$($W add --quote "first words" --at t --owner dl-0000000a --check "tools/manager-watch key-done dl-0000000a" --every 5)
b=$($W add --quote "other words" --at t --owner dl-0000000a --check "tools/manager-watch key-done dl-0000000a" --every 5)
check "add dedupes owner+check" '[ "$a" = "$b" ]'
python3 -I - "$MANAGER_WATCH_DIR" <<'X'
import json, sys
d = {"id": "w-twin0001", "quote": "twin", "at": "t", "owner": "dl-0000000a", "check": "tools/manager-watch key-done dl-0000000a", "every": 5, "next": 9, "t": 99999999999}
json.dump(d, open(sys.argv[1] + "/w-twin0001.json", "w"))
X
# 4. stage and auto-close: card merged -> done row -> note closed by one check run
G=$T/g; mkdir -p "$G"; git -C "$G" init -q
printf '{"key": "dl-0000000a", "state": "carded", "card": "77", "t": 1}\n' >"$STATE_DIR/delegate-cards.jsonl"
check "not started before a start row" '! $W key-started dl-0000000a'
printf '{"time": 1, "card": 77, "action": "start"}\n' >"$STATE_DIR/router-decisions.jsonl"
check "started after the router start row" '$W key-started dl-0000000a'
check "no card is not started" '! $W key-started dl-0000000z'
overdue "$a"
$W check --due >"$T/due.out" 2>&1
check "timer run closes the twin as duplicate" 'grep -q "w-twin0001 closed" "$T/due.out" && ! $W list | grep -q w-twin0001'
check "note shows its stage" '$W list --short | grep "^$a" | grep -q "card not started\|started"'
git -C "$G" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "#77 merged work"; git -C "$G" update-ref refs/remotes/origin/main HEAD
# another note not yet due, key done by merge: the sweep closes it without waiting
python3 -I - "$MANAGER_WATCH_DIR/$a.json" <<'X'
import json, sys
p = sys.argv[1]; n = json.load(open(p)); n["next"] = 99999999999; json.dump(n, open(p, "w"))
X
WATCH_REPO=$G $W check --due >"$T/due2.out" 2>&1
check "merged card closes the note (not due yet)" '! $W list | grep -q "^$a" && grep -q "\"by\": \"key-done\"" "$STATE_DIR/delegate.jsonl"'
# 5. delegate prints the watch line on stderr, stdout stays the key; drafts get a note
err=$(python3 -I "$R/tools/delegate" "Fix the outage today, RCA: none because the test only checks a watch note" --draft 2>&1 >"$T/k.out")
check "delegate says watch opened" 'printf %s "$err" | grep -Eq "watch w-[0-9a-f]{8} opened, next check [0-9]{2}:[0-9]{2}"'
check "stdout is only the key" 'grep -Eq "^dl-[0-9a-f]{8}$" "$T/k.out"'
check "draft has its note" '$W list | grep -q "\[$(cat $T/k.out)\]"'
: "$sf" "$out" "$err" "$b"
[ $fail = 0 ] && echo "PASS test_watch_list_unseen" || { echo "FAIL test_watch_list_unseen"; exit 1; }
