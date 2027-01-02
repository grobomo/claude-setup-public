#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for tools/manager-watch and watch_notes.py (#4747): shared
# store, overdue-first list, Stop hook block, close only on a pass.
cd "$(dirname "$0")/.." || exit 1
R=$PWD
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
export STATE_DIR=$T/st MANAGER_WATCH_DIR=$T/shared
W=$R/tools/manager-watch
M=$R/modules/claude/continuous-work
# 1. claude writes, claude2 reads the same shared dir
a=$(LOGNAME=claude $W add --quote "app is broken" --at "22:06" --owner dl-0000000a --check "false" --every 5)
b=$(LOGNAME=claude $W add --quote "later one" --at "22:07" --owner "#12" --check "true" --every 90)
check "ids" '[ "${a#w-}" != "$a" ] && [ "$a" != "$b" ]'
check "same problem same id" '[ "$(LOGNAME=claude $W add --quote "app is broken" --at x --owner dl-0000000a --check false)" = "$a" ]'
check "note is group rw" '[ "$(stat -c %a "$MANAGER_WATCH_DIR/$a.json")" = 660 ]'
check "claude2 sees claude note" 'LOGNAME=claude2 $W list | grep -q "by claude): \"app is broken\""'
check "bad owner refused" '! $W add --quote q --at t --owner bob --check true 2>/dev/null'
# 2. make a overdue: it lists first, Stop hook blocks
python3 -I - "$MANAGER_WATCH_DIR/$a.json" <<'X'
import json, sys
p = sys.argv[1]; n = json.load(open(p)); n["next"] = 1; json.dump(n, open(p, "w"))
X
check "overdue listed first" '$W list | head -1 | grep -q "^$a .*OVERDUE"'
# the hook's main() with headless() off (this test may run under claude -p)
out=$(echo '{"session_id":"s1","last_assistant_message":"done"}' | BOARD_CMD=/bin/true python3 -I -c 'import sys,importlib.util as u;s=u.spec_from_file_location("h",sys.argv[1]);h=u.module_from_spec(s);s.loader.exec_module(h);h.headless=lambda:False;h.main()' "$M/keep-working-on-stop.py")
check "stop hook blocks on overdue" 'printf %s "$out" | grep -q "WATCH LIST: 1 open"'
sf=$(SESSION_HEADLESS=0 PACE_CMD='' PROJECT_DIR=$R sh "$M/show-session-facts.sh" 2>/dev/null)
check "session facts show it first" 'printf "%s\n" "$sf" | sed -n 3p | grep -q "WATCH LIST" && printf %s "$sf" | grep -q "$a"'
# 3. failing check stays open; passing check closes with evidence
$W check "$a" >/dev/null 2>&1; rc=$?
check "failing check exit 1" '[ $rc = 1 ]'
check "failing note still open" '$W list | grep -q "^$a .*last: .*exit 1"'
check "rescheduled, no block" '! python3 -I -c "import importlib.util as u;s=u.spec_from_file_location(\"w\",\"$M/watch_notes.py\");m=u.module_from_spec(s);s.loader.exec_module(m);raise SystemExit(0 if m.stop_reason() else 1)"'
$W check "$b" >/dev/null 2>&1; rc=$?
check "passing check closes" '[ $rc = 0 ] && ! $W list | grep -q "^$b "'
ev=$(python3 -I -c "import json;print(json.load(open('$MANAGER_WATCH_DIR/$b.json'))['evidence'])")
check "closed with kept evidence" 'grep -q "exit: 0" "$ev"'
# 4. key-done and delegate --priority user opens a note
printf '{"key": "dl-0000000a", "done": true}\n' >"$STATE_DIR/delegate.jsonl"
check "key-done" '$W key-done dl-0000000a && ! $W key-done dl-0000000b'
$W check "$a" >/dev/null 2>&1
check "check false keeps a open" '$W list | grep -q "^$a "'
mkdir -p "$STATE_DIR"; printf '{"at": "2026-12-31 22:06:37 CST", "q": "please watch the broken app for me"}\n' >"$STATE_DIR/direct-chats.jsonl"
k=$(python3 -I "$R/tools/delegate" "Plan: do it. Step 1: write it. Files: a.py. Done when: the test passes. Fix the app outage, RCA: none user asked watch only" --draft --priority user --quote-chat "2026-12-31 22:06:37 CST" 2>/dev/null)
check "delegate user opens a note" '[ -n "$k" ] && $W list | grep -q "\[$k\].*key-done $k"'
# 5. merged card: done row written once; open card stays 1
G=$T/g; mkdir -p "$G"; git -C "$G" init -q; git -C "$G" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "#77 merged work"; git -C "$G" update-ref refs/remotes/origin/main HEAD
printf '{"key": "dl-0000000c", "state": "carded", "card": "77", "t": 1}\n{"key": "dl-0000000d", "state": "carded", "card": "78", "t": 1}\n' >"$STATE_DIR/delegate-cards.jsonl"
check "merged card passes" 'WATCH_REPO=$G $W key-done dl-0000000c'
check "open card exits 1" '! WATCH_REPO=$G $W key-done dl-0000000d'
check "one done row by key-done" '[ $(grep -c "dl-0000000c" "$STATE_DIR/delegate.jsonl") = 1 ] && grep -q "\"by\": \"key-done\"" "$STATE_DIR/delegate.jsonl"'
WATCH_REPO=$G $W key-done dl-0000000c; check "rerun adds no row" '[ $(grep -c "dl-0000000c" "$STATE_DIR/delegate.jsonl") = 1 ]'
: "$out" "$sf" "$rc" "$ev" "$k"  # used in check strings (eval)
[ $fail = 0 ] && echo "PASS test_manager_watch_notes" || { echo "FAIL test_manager_watch_notes"; exit 1; }
