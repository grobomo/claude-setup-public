#!/bin/bash
# shellcheck disable=SC2034  # rc is read in eval strings
# Tests for modules/review-agent/brief-manager-pr (#1183): the review
# agent runner reads the inbox the merge sweep writes. Card A: no model
# call, log only. Gates: STOP-ALL, lock, usage-pace, daily cap.
set -u
D=$(cd "$(dirname "$0")/../../.." && pwd)
R=$D/modules/review-agent/brief-manager-pr
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/st
A=$T/st/review-agent
printf '#!/bin/sh\necho "${PACE:-ok} weekly=1"\n' >"$T/pace"; chmod +x "$T/pace"
export PACE_CMD=$T/pace
reset() { rm -rf "$T/st"; mkdir -p "$A"; }
item() { echo '{"pr": '"$1"', "head": "'"$2"'", "why": "protected path: x", "ci": "green", "at": 1}' >>"$A/inbox.jsonl"; }
go() { out=$(python3 -I "$R" "$@" 2>&1); rc=$?; }
done_n() { [ "$( { wc -l <"$A/done.jsonl"; } 2>/dev/null || echo 0)" -eq "$1" ]; }

reset; item 5 aaaaaaa1; go
t "one item: logged once, marked done" '[ $rc = 0 ] && grep -q "PR 5 head aaaaaaa: would brief (protected path: x; CI green)" <<<"$out" && done_n 1'
go; t "same item again: not logged twice" '! grep -q "would brief" <<<"$out" && done_n 1'
item 5 aaaaaaa1; go; t "duplicate inbox line: still one" 'done_n 1'
item 5 bbbbbbb2; go; t "new head: logged" 'grep -q "PR 5 head bbbbbbb" <<<"$out" && done_n 2'
reset; item 5 aaaaaaa1; touch "$T/st/STOP-ALL"; go
t "STOP-ALL: no run, inbox kept" 'grep -q "STOP-ALL set" <<<"$out" && done_n 0 && [ -s "$A/inbox.jsonl" ]'
reset; item 5 aaaaaaa1; PACE=lean go
t "pace not ok: no run, inbox kept" 'grep -q "pace lean; skipping" <<<"$out" && done_n 0'
reset; item 5 aaaaaaa1; PACE_CMD=$T/missing go
t "pace tool broken: fails open" 'done_n 1'
reset; item 5 aaaaaaa1
python3 -I -c 'import fcntl,sys,time;f=open(sys.argv[1],"w");fcntl.flock(f,fcntl.LOCK_EX);open(sys.argv[2],"w").close();time.sleep(5)' "$A/run.lock" "$T/locked" &
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -e "$T/locked" ] && break; sleep 0.2; done
go; t "lock held: no run" 'grep -q "holds the lock" <<<"$out" && done_n 0'
wait
reset; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do item "$i" "h$i"; done; go
t "daily cap: 10 handled, 2 wait" 'done_n 10 && grep -q "daily cap 10 reached; 2 item(s) wait" <<<"$out"'
go; t "cap reached: next run handles none" 'done_n 10'
reset; item 5 aaaaaaa1; BRIEF_CAP=0 go; t "BRIEF_CAP=0: none" 'done_n 0'
reset; echo 'not json' >"$A/inbox.jsonl"; item 6 ccccccc3; go
t "bad line skipped" 'done_n 1 && [ $rc = 0 ]'
go x; t "extra arg: usage, rc 2" '[ $rc = 2 ]'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
