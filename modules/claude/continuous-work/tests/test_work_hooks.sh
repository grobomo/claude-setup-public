#!/usr/bin/env bash
# #1833: the hook skips under a claude -p ancestor (a worker runs these tests); force "not headless".
# shellcheck disable=SC2034  # eval-style checks use the vars (#1833 touched this file)
export SESSION_HEADLESS=0
# Tests for keep-working-on-stop.py and show-session-facts.sh.
# Usage: bash tests/test_work_hooks.sh [STOP_SCRIPT]
# Checks are strings run later by eval, so shellcheck cannot see that
# $vars in single quotes expand (SC2016) or that vars are used (SC2034).
# shellcheck disable=SC2016,SC2034
set -u
export DIRECT_CHAT=0  # #4000: tests never post
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/keep-working-on-stop.py}
T=$(mktemp -d); export HOME=$T   # log goes to the fake home
# Clean up even when interrupted (Lesson 28).
trap 'rm -rf "$T"' EXIT INT TERM
# fake board tool: records its arguments (the real one would call GitHub)
printf '#!/bin/sh\nprintf "%%s|" "$@" >> "%s/board.log"; echo >> "%s/board.log"\n[ "$1" = news ] && [ -f "%s/news" ] && cat "%s/news" && rm -f "%s/news"\n[ "$1" = list ] && [ -f "%s/next" ] && cat "%s/next"\n[ "$1" = list ] && [ -f "%s/listfail" ] && exit 1\nexit 0\n' "$T" "$T" "$T" "$T" "$T" "$T" "$T" "$T" > "$T/board"; chmod +x "$T/board"
export BOARD_CMD=$T/board
# fake secretary: prints $T/sec-out (if any), exits with $T/sec-rc (default 0)
printf '#!/bin/sh\n[ -f "%s/sec-out" ] && cat "%s/sec-out"\nexit $(cat "%s/sec-rc" 2>/dev/null || echo 0)\n' "$T" "$T" "$T" > "$T/sec"; chmod +x "$T/sec"
export SECRETARY_CMD=$T/sec
# fake usage pace (#783): prints $T/pace-out, default "ok weekly=1% elapsed=50%"
printf '#!/bin/sh\ncat "%s/pace-out" 2>/dev/null || echo "ok weekly=1%% elapsed=50%%"\n' "$T" > "$T/pace"; chmod +x "$T/pace"
export PACE_CMD=$T/pace
export FLEET_BUSY_CMD=""  # #1484: off unless a test sets it
export SHIP_PROC_ROOT="$T/proc"; mkdir -p "$T/proc"
export STATE_DIR=$T/state; IDLE=$T/state/claude-idle
# #1744: this test may run inside a claude -p (worker): not headless
export MARK_HEADLESS=0
export TASK_BOUNDARY_TOKENS=0  # #5018: off except in test 21
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
# The hook walks up the parent processes to the first "claude" and skips
# a -p run (#84). Workers run the test under their own "claude -p", so a
# direct call was skipped (52 failures, #483). Always put a fake
# interactive "claude" between: the first one found is ours.
printf '#!/bin/bash\npython3 -I "%s"\n' "$S" > "$T/claude"; chmod +x "$T/claude"
stop() { printf '%s' "$1" | "$T/claude" "Fresh session"; }
js() { python3 -c 'import json,sys; print(json.dumps({"session_id":"abc12345","stop_hook_active":False,"last_assistant_message":sys.argv[1]}))' "$1"; }

out=$(stop "$(js 'Done with step 1. Next I will test it.')"); rc=$?
check "1 normal reply: blocked with the stop message" '[ $rc -eq 0 ] && [[ "$out" == *"\"decision\": \"block\""* ]] && [[ "$out" == *"KEEP WORKING"* ]]'
out=$(stop "$(js $'Report.\n\nWAITING: user answers to questions 1-2')"); rc=$?
check "2 last line WAITING: -> allowed (no output)" '[ $rc -eq 0 ] && [ -z "$out" ]'
out=$(stop "$(js $'**WAITING:** user OK on the plan\n')")
check "3 bold **WAITING:** and trailing blank line -> allowed" '[ -z "$out" ]'
out=$(stop "$(js $'WAITING: x\nmore work after it')")
check "4 WAITING: not on the last line -> blocked" '[[ "$out" == *block* ]]'
out=$(stop "$(js 'I mention WAITING: in the middle of a line')")
check "5 WAITING: not at line start -> blocked" '[[ "$out" == *block* ]]'
out=$(stop "$(js $'Board ready.\n\nWAITING: answer 1 (building the board hooks meanwhile)')")
check "5b WAITING: but claims work meanwhile -> blocked, says why" '[[ "$out" == *block* ]] && [[ "$out" == *"claims work"* ]]'
out=$(stop "$(js $'I will keep working on the hooks in the meantime.\nWAITING: user answer 1')")
check "5c in the meantime (any line) -> blocked" '[[ "$out" == *"claims work"* ]]'
out=$(stop "$(js $'Harden applied; nothing else is unblocked.\nWAITING: user logs in again')"); rc=$?
check "5d honest WAITING: still allowed" '[ $rc -eq 0 ] && [ -z "$out" ]'
out=$(stop "$(js $'You asked me to decide while you are away.\nWAITING: user answers question 1')"); rc=$?
check "5d2 while you are away (not a claim) -> allowed (#355)" '[ $rc -eq 0 ] && [ -z "$out" ]'
out=$(stop "$(js $'I will build more while you sleep.\nWAITING: user answer 1')")
check "5d3 while you sleep (a claim) -> blocked (#355)" '[[ "$out" == *"claims work"* ]]'
out=$(stop "$(js $'More work while you wait.\nWAITING: user answer 1')")
check "5d4 while you wait (a claim) -> blocked (#355)" '[[ "$out" == *"claims work"* ]]'
sleep 1
check "5e allowed WAITING: no board title update (user: one card per task)" '! grep -qs "^now|" "$T/board.log"'
check "5f blocked replies: no board update" '[ "$(cat "$T/board.log" 2>/dev/null | grep -c "^now|")" -le 3 ]'
mkdir -p "$STATE_DIR"; printf '#9 [Now] other\n#13 [Queued] Logging window {manager}\n#15 [Next] Reboot test {manager}\n' > "$STATE_DIR/board-snapshot.txt"
out=$(stop "$(js $'done x\nWAITING: CI run')"); rc=$?
check "5s WAITING while Queued has cards: blocked, top card named" '[[ "$out" == *"\"block\""* && "$out" == *"#13"* && "$out" == *"Waiting on user"* && "$out" == *"tools/doing"* && "$out" != *"move N Now"* ]]'
echo $(( $(date +%s) + 3600 )) > "$STATE_DIR/usage-pause-until"; out=$(stop "$(js $'done x\nWAITING: CI run')")
check "5s2 usage pause active: WAITING allowed despite Queued cards (#76)" '[[ "$out" != *"block"* ]]'
echo $(( $(date +%s) - 60 )) > "$STATE_DIR/usage-pause-until"; out=$(stop "$(js $'done x\nWAITING: CI run')")
check "5s3 usage pause expired: Queued blocks again" '[[ "$out" == *"\"block\""* ]]'
rm -f "$STATE_DIR/usage-pause-until"
# fake /proc: uptime 100000 s; fakeship UID AGE_SECS ARGV0 ARGV1 ... writes pid 4242
echo "100000.00 1.00" > "$T/proc/uptime"; TCK=$(getconf CLK_TCK)
fakeship() { mkdir -p "$T/proc/4242"; printf 'Name:\tpython3\nUid:\t%s\t%s\t%s\t%s\n' "$1" "$1" "$1" "$1" > "$T/proc/4242/status"
  printf '4242 (py) thon3) S 1 1 1 0 -1 0 0 0 0 0 0 0 0 0 20 0 1 0 %s 0 0\n' $(( (100000 - $2) * TCK )) > "$T/proc/4242/stat"
  shift 2; printf '%s\0' "$@" > "$T/proc/4242/cmdline"; }
ME=$(id -u)
fakeship "$ME" 60 python3 -I /x/tools/ship msg; out=$(stop "$(js $'done x\nWAITING: ship CI')")
check "5s5 ship running: WAITING allowed despite Queued (#188)" '[[ "$out" != *"block"* ]]'
fakeship "$ME" 60 python3 -I /x/tools/ship --plan; out=$(stop "$(js $'done x\nWAITING: ship CI')")
check "5s6 ship --plan only: Queued still blocks" '[[ "$out" == *"\"block\""* ]]'
fakeship "$ME" 60 vim /x/tools/ship.md; out=$(stop "$(js $'done x\nWAITING: ship CI')")
check "5s7 other process: Queued still blocks" '[[ "$out" == *"\"block\""* ]]'
fakeship $((ME + 1)) 60 python3 -I /x/tools/ship msg; out=$(stop "$(js $'done x\nWAITING: ship CI')")
check "5s8 another user's ship: Queued still blocks (#185)" '[[ "$out" == *"\"block\""* ]]'
fakeship "$ME" 1860 python3 -I /x/tools/ship msg; out=$(stop "$(js $'done x\nWAITING: ship CI')")
check "5s9 ship older than 30 min: Queued blocks again, logged (#185)" '[[ "$out" == *"\"block\""* ]] && grep -qs "older than 30 min" "$T/.cache/claude-setup/work-hooks.log"'
check "5s11 old ship: block says do not edit the repo (#185)" '[[ "$out" == *"STILL RUNNING (pid 4242): do not edit the repo"* ]]'
fakeship "$ME" 1740 python3 -I /x/tools/ship msg; out=$(stop "$(js $'done x\nWAITING: ship CI')")
check "5s10 ship 29 min old: still waits (#185)" '[[ "$out" != *"block"* ]]'
rm -rf "$T/proc/4242"
printf '#9 [Now] other\n#15 [Next] Reboot test {manager}\n' > "$STATE_DIR/board-snapshot.txt"; out=$(stop "$(js $'done x\nWAITING: CI run')")
check "5s4 legacy [Next] snapshot still blocks (#141)" '[[ "$out" == *"\"block\""* && "$out" == *"#15"* ]]'
mv "$STATE_DIR/board-snapshot.txt" "$T/snap.bak"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5u no board snapshot: fail open (allowed)" '[[ "$out" != *"block"* ]]'
printf '#9 [Now] other\n' > "$STATE_DIR/board-snapshot.txt"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5t Queued empty: allowed" '[[ "$out" != *"block"* ]]'
# #307: worker-ok cards are for workers, not the manager
printf '#9 [Now] other\n#20 [Queued] w1 {worker-ok}\n#21 [Queued] w2 {worker-ok}\n' > "$STATE_DIR/board-snapshot.txt"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5w1 only worker-ok queued: allowed, logged (#307)" '[[ "$out" != *"block"* ]] && grep -qs "allow: 2 card(s) are worker cards, not yours to start" "$T/.cache/claude-setup/work-hooks.log"'
printf '#20 [Queued] w1 {worker-ok}\n#22 [Queued] mine {manager}\n' > "$STATE_DIR/board-snapshot.txt"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5w2 mixed: blocks, lists only manager card (#307)" '[[ "$out" == *"\"block\""* && "$out" == *"#22"* && "$out" != *"#20"* && "$out" == *"1 card(s) are worker cards"* ]]'
printf '#20 [Queued] w1\n' > "$STATE_DIR/board-snapshot.txt"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5w3 old snapshot, no {manager} tag: nothing to start, allowed (#4649)" '[[ "$out" != *"block"* ]]'
printf '#20 [Queued] w1 {claude2} {worker-ok}\n#22 [Queued] mine {manager}\n' > "$STATE_DIR/board-snapshot.txt"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5w4 owner tag before worker-ok: still a worker card (#297)" '[[ "$out" == *"\"block\""* && "$out" == *"#22"* && "$out" != *"#20"* && "$out" == *"1 card(s) are worker cards"* ]]'
R=$(cd "$(dirname "$0")/../stop-rules" && pwd)
check "5w5 rules 02+06 read the {NAME} owner tag, not the reply (#297)" 'grep -q "owner tag {NAME}" "$R/02-unblocked-work-left.yaml" && grep -q "owner tag {NAME}" "$R/06-board-matches-work.yaml" && ! grep -q "reply says another Claude" "$R"/0[26]-*.yaml'
check "5w6 rule 06 exempts the {p0-active} card, the tag tools/board writes (#589)" 'grep -q "four cases" "$R/06-board-matches-work.yaml" && grep -q "(4) the card.s snapshot line has the tag {p0-active}" "$R/06-board-matches-work.yaml" && grep -q "^P0_TAG = \"{p0-active}\"" "$R/../../../../tools/board"'
# #358: blocked cards truly wait: they do not block WAITING
printf '#30 [Queued] waits PR {blocked} {manager}\n#31 [Queued] waits card {blocked} {manager}\n' > "$STATE_DIR/board-snapshot.txt"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5b1 only blocked queued: allowed, logged (#358)" '[[ "$out" != *"block"* ]] && grep -qs "allow: blocked: 2" "$T/.cache/claude-setup/work-hooks.log"'
printf '#30 [Queued] waits PR {blocked} {manager}\n#32 [Queued] free card {manager}\n' > "$STATE_DIR/board-snapshot.txt"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5b2 blocked + unlabelled: blocks, lists only unlabelled, counts blocked (#358)" '[[ "$out" == *"\"block\""* && "$out" == *"#32"* && "$out" != *"#30"* && "$out" == *"blocked: 1"* && "$out" == *"tools/board block N"* ]]'
printf '#33 [Queued] mine {claude3} {blocked} {manager}\n#34 [Queued] w {claude2} {worker-ok}\n' > "$STATE_DIR/board-snapshot.txt"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5b3 owner tag before blocked, plus worker card: allowed (#358)" '[[ "$out" != *"block"* ]]'
printf '#35 [Queued] says {blocked} in title {manager}\n' > "$STATE_DIR/board-snapshot.txt"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5b4 {blocked} mid-title is not a tag: blocks (#358)" '[[ "$out" == *"\"block\""* && "$out" == *"#35"* ]]'
# #385: while STATE/P0 is set, only card N and {p0-of-N} cards block
printf '#40 [Queued] other work {manager}\n#41 [Queued] the P0 card {manager}\n#42 [Queued] sub {p0-of-41} {manager}\n#43 [Queued] old sub {p0-of-9} {manager}\n' > "$STATE_DIR/board-snapshot.txt"
printf '{"card": 41, "old": "P2", "who": "u", "when": 1}' > "$STATE_DIR/P0"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5p1 P0 set: blocks, names card N and its sub-issue only (#385)" '[[ "$out" == *"\"block\""* && "$out" == *"#41"* && "$out" == *"#42"* && "$out" != *"#40"* && "$out" != *"#43"* ]]'
check "5p2 P0 set: logs the waiting cards (#385)" 'grep -qs "P0 #41: 2 other Queued" "$T/.cache/claude-setup/work-hooks.log"'
printf '#40 [Queued] other work {manager}\n#43 [Queued] old sub {p0-of-9} {manager}\n' > "$STATE_DIR/board-snapshot.txt"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5p3 P0 set, only other cards queued: allowed (#385)" '[[ "$out" != *"block"* ]]'
printf 'not json' > "$STATE_DIR/P0"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5p4 garbage P0 file: as before, blocks on every card (#385)" '[[ "$out" == *"\"block\""* && "$out" == *"#40"* ]]'
rm -f "$STATE_DIR/P0"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5p5 no P0 file: as before (#385)" '[[ "$out" == *"\"block\""* && "$out" == *"#40"* ]]'
# #1580: the running P0 (card N with open p0-of-N cards) is in progress when the reply names it
printf '#40 [Queued] other work {manager}\n#41 [Queued] the P0 card {manager}\n#42 [Queued] sub {p0-of-41} {manager}\n' > "$STATE_DIR/board-snapshot.txt"
printf '{"card": 41, "old": "P2", "who": "u", "when": 1}' > "$STATE_DIR/P0"
out=$(stop "$(js $'reviewing for #41\nWAITING: CI run')")
check "5p6 reply names the P0 card: allowed (#1580)" '[[ "$out" != *"block"* ]]'
out=$(stop "$(js $'merged the p0-of-41 PR\nWAITING: CI run')")
check "5p7 reply names a p0-of-N PR: allowed (#1580)" '[[ "$out" != *"block"* ]]'
out=$(stop "$(js $'sub-card #42 is open\nWAITING: CI run')")
check "5p8 reply names a sub-card: allowed (#1580)" '[[ "$out" != *"block"* ]]'
out=$(stop "$(js $'#410 is fine\nWAITING: CI run')")
check "5p9 reply names neither (#410 is not #41): still blocks (#1580)" '[[ "$out" == *"\"block\""* && "$out" == *"#41"* ]]'
printf '#41 [Queued] the P0 card {manager}\n' > "$STATE_DIR/board-snapshot.txt"
out=$(stop "$(js $'working on #41\nWAITING: CI run')")
check "5p10 no open sub-card: naming N does not excuse it (#1580)" '[[ "$out" == *"\"block\""* ]]'
rm -f "$STATE_DIR/P0"
printf '#9 [Now] other\n' > "$STATE_DIR/board-snapshot.txt"
# #312: worker PRs waiting for review (router heartbeat "review")
HB=$STATE_DIR/router-heartbeat.json
hbw() { # AGE-SECONDS HEAD...: heartbeat listing one PR per head
  python3 -I -c 'import json,sys,time
t=int(time.time())-int(sys.argv[2])
r=[{"card":5,"worker":"claude2","pr":"u/pull/%d"%i,"head":h,"since":t-600} for i,h in enumerate(sys.argv[3:])]
json.dump({"time":t,"workers":{},"review":r},open(sys.argv[1],"w"))' "$HB" "$@"; }
export CUTOVER_STATE=$T/cut
mkdir -p "$T/cut/cutover"; echo new >"$T/cut/cutover/builds"
hbw 30 hX; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5pr0 builds new: heartbeat review list not read (#1957)" '[[ "$out" != *"worker PR(s) wait"* ]]'
rm -rf "$T/cut"
hbw 30 h1; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5pr1 worker PR waits: WAITING blocked, PR named (#312)" '[[ "$out" == *"\"block\""* && "$out" == *"1 worker PR(s) wait for review"* && "$out" == *"u/pull/0"* && "$out" == *"10 min"* ]]'
out=$(stop "$(js $'x\nWAITING: CI run')")
check "5pr2 same PRs, same session: asked once, then allowed" '[[ "$out" != *"block"* ]]'
# #1629: a manager PR has no card: listed as "manager: URL", no "#None"
python3 -I -c 'import json,sys,time
t=int(time.time())-30
json.dump({"time":t,"workers":{},"review":[{"card":None,"worker":"manager","pr":"u/pull/9","head":"m1","since":t-600}]},open(sys.argv[1],"w"))' "$HB"
out=$(stop "$(js $'x\nWAITING: CI run')")
check "5pr1m manager PR waits: named without a card number (#1629)" '[[ "$out" == *"\"block\""* && "$out" == *"manager: u/pull/9"* && "$out" != *"#None"* ]]'
hbw 30 h2; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5pr3 new head: blocked again" '[[ "$out" == *"wait for review"* ]]'
hbw 1200 h3; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5pr4 heartbeat >15 min old: ignored" '[[ "$out" != *"block"* ]]'
printf '{"time":%s,"workers":{}}' "$(date +%s)" > "$HB"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5pr5 old heartbeat without review key: allowed" '[[ "$out" != *"block"* ]]'
echo 'not json' > "$HB"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5pr6 broken heartbeat: fail open" '[[ "$out" != *"block"* ]]'
# #343: untriaged P1/P2 cards (heartbeat key "untriaged", written by the router)
hbu() { # AGE-SECONDS CARD...: heartbeat listing untriaged P1 cards
  python3 -I -c 'import json,sys,time
t=int(time.time())-int(sys.argv[2])
u=[{"card":int(c),"prio":1,"since":t-900} for c in sys.argv[3:]]
json.dump({"time":t,"workers":{},"review":[],"untriaged":u},open(sys.argv[1],"w"))' "$HB" "$@"; }
hbu 30 312 336; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5u1 untriaged P1 cards: WAITING blocked, cards named, fix said (#343)" '[[ "$out" == *"\"block\""* && "$out" == *"#312 P1"* && "$out" == *"#336 P1"* && "$out" == *"add worker-ok or tag {claude}"* ]]'
out=$(stop "$(js $'x\nWAITING: CI run')")
check "5u2 not once-only: still blocked while they stay" '[[ "$out" == *"untriaged"* ]]'
hbu 30; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5u3 router lists none (labelled or {claude}-tagged): allowed" '[[ "$out" != *"block"* ]]'
hbu 1200 312; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5u4 heartbeat >15 min old: ignored" '[[ "$out" != *"block"* ]]'
printf '{"time":%s,"workers":{},"review":[],"untriaged":"junk"}' "$(date +%s)" > "$HB"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5u5 malformed untriaged key: fail open" '[[ "$out" != *"block"* ]]'
mkdir -p "$T/cut/cutover"; echo new >"$T/cut/cutover/builds"
hbu 30 312; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5u6 builds new: untriaged list not read (#1957)" '[[ "$out" != *"block"* ]]'
rm -rf "$T/cut"
hbu 30 312; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5u7 builds old again: untriaged blocks (#1957)" '[[ "$out" == *"untriaged"* ]]'
# #403: starved workers (heartbeat key "starved")
hbs() { # AGE-SECONDS WORKER...: heartbeat listing starved workers
  python3 -I -c 'import json,sys,time
t=int(time.time())-int(sys.argv[2])
u=[{"worker":w,"since":t-400} for w in sys.argv[3:]]
json.dump({"time":t,"workers":{},"review":[],"untriaged":[],"starved":u},open(sys.argv[1],"w"))' "$HB" "$@"; }
hbs 30 claude4; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5v1 starved worker: WAITING blocked, worker named, fix said (#403)" '[[ "$out" == *"\"block\""* && "$out" == *"claude4 starved"* && "$out" == *"queue worker-ok cards or split one"* ]]'
out=$(stop "$(js $'x\nWAITING: CI run')")
check "5v2 not once-only: still blocked" '[[ "$out" == *"claude4 starved"* ]]'
hbs 30; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5v3 worker busy again (list empty): allowed" '[[ "$out" != *"block"* ]]'
hbs 1200 claude4; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5v4 heartbeat >15 min old: ignored" '[[ "$out" != *"block"* ]]'
printf '{"time":%s,"starved":"junk"}' "$(date +%s)" > "$HB"; out=$(stop "$(js $'x\nWAITING: CI run')")
check "5v5 malformed starved key: fail open" '[[ "$out" != *"block"* ]]'
rm -f "$HB" "$STATE_DIR/review-block-asked"
check "5x stops never list the board live (GraphQL budget)" '! grep -qs "^list|" "$T/board.log"'
echo "#9 [Now] untouched 5 days: x" > "$STATE_DIR/board-lint.txt"
out=$(stop "$(js $'x\nWAITING: CI run')"); out2=$(stop "$(js $'x\nWAITING: CI run')")
check "5y daily lint: shown once (block), then not again" '[[ "$out" == *"BOARD LINT"*"tools/doing"*"Board lint"*"untouched 5 days"* ]] && [[ "$out2" != *"BOARD LINT"* ]] && [ -f "$STATE_DIR/board-lint.txt.shown" ]'
echo "- #25 failed 3 ships in a row" > "$STATE_DIR/self-review-due.md"
out=$(stop "$(js $'x\nWAITING: CI run')"); out2=$(stop "$(js $'x\nWAITING: CI run')")
check "5z self-review due: shown once (block), then not again (#188)" '[[ "$out" == *"SELF-REVIEW DUE"*"tools/doing"*"Self-review: stuck ship"*"#25 failed"* ]] && [[ "$out2" != *"SELF-REVIEW"* ]] && [ -f "$STATE_DIR/self-review-due.md.shown" ]'
out=$(BOARD_CMD=/nonexistent/board stop "$(js $'x\nWAITING: y')"); rc=$?
check "5g board tool missing: stop still allowed" '[ $rc -eq 0 ] && [ -z "$out" ]'
out=$(stop 'not json'); rc=$?
check "6 broken input: fails open (exit 0, no block)" '[ $rc -eq 0 ] && [ -z "$out" ]'
out=$(stop '{}')
check "7 no message at all -> blocked" '[[ "$out" == *block* ]]'
printf 'ITEM 4 (2 more waiting): #10 comment\nYes after hardening works\n' > "$T/sec-out"
out=$(stop "$(js $'All done.\nWAITING: user')")
check "5k one GitHub item: stop blocked, the item in the reason" '[[ "$out" == *block* && "$out" == *"ITEM(S) FROM THE USER"* && "$out" == *"Yes after hardening works"* && "$out" == *"secretary done"* ]]'
# #84: a headless run (claude -p, e.g. a haiku summary) must get
# nothing: the item stays for the work session. Fake "claude" parent.
out=$(js $'All done.' | "$T/claude" -p "summarize")
check "5hl headless claude -p parent: no item, no block (#84)" '[ -z "$out" ]'
out=$(js $'All done.' | "$T/claude" --print "x")
check "5hl2 --print too: no block (#84)" '[ -z "$out" ]'
check "5hl4 headless skip is logged (#84)" '[ "$(grep -c "skip: headless" "$T/.cache/claude-setup/work-hooks.log")" = 2 ]'
rm -f "$STATE_DIR/secretary-items-shown"  # #4744: repeat items print one short line
out=$(js $'All done.\nWAITING: user' | "$T/claude" "Fresh session")
check "5hl3 interactive claude parent: item still handed over" '[[ "$out" == *"ITEM(S) FROM THE USER"* ]]'
printf 'BLOCKED: a reply to #10 has not reached GitHub (HTTP 502)\n' > "$T/sec-out"; echo 3 > "$T/sec-rc"
out=$(stop "$(js $'All done.\nWAITING: user')")
check "5k2 relay failing: stop blocked with BLOCKED text" '[[ "$out" == *block* && "$out" == *"RELAY FAILING"* && "$out" == *"HTTP 502"* ]]'
echo "nothing waiting" > "$T/sec-out"; rm -f "$T/sec-rc"
out=$(stop "$(js $'All done.\nWAITING: user')")
check "5l nothing waiting: WAITING allowed again" '[ -z "$out" ]'
check "5n allowed WAITING: idle flag written (for the wake timer)" 'grep -q "WAITING: user" "$IDLE"'
W=$HERE/mark-board-working.sh
check "5r hook scripts: shell syntax valid (sh -n)" 'sh -n "$W" && sh -n "$HERE/show-session-facts.sh" && sh -n "$HERE/wake-idle-claude.sh"'
: > "$T/board.log"; mkdir -p "$T/state"; echo "WAITING: z" > "$IDLE"; rm -f "$T/state/claude-idle.sid"
out=$(echo '{"prompt":"hi"}' | sh "$W"); rc=$?; sleep 1
check "5m user message: idle flag removed" '[ ! -e "$IDLE" ]'
check "5h user message: no output, no board title update" '[ $rc -eq 0 ] && [ -z "$out" ] && ! grep -q "^now|" "$T/board.log"'
for i in 1 2 3 4 5 6; do printf '{"prompt":"user msg %s\\nsecond line"}' $i | BOARD_CMD='' sh "$W"; done
OM=$T/state/user-messages.txt
check "5o user messages kept for the judge: last 5, one line each" '[ "$(grep -c "user msg" "$OM")" = 5 ] && ! grep -q "user msg 1 " "$OM" && grep -q "user msg 6 / second line" "$OM"'
# #1744: only the session that went idle clears the flag; a headless
# claude -p prompt never writes user-messages.txt
SID=$T/state/claude-idle.sid
echo "WAITING: a" > "$IDLE"; echo sessA > "$SID"
echo '{"session_id":"sessB","prompt":"claim check"}' | MARK_HEADLESS=0 sh "$W"
check "5s #1744: prompt from session B: A's idle flag stays" '[ -e "$IDLE" ] && [ -e "$SID" ]'
echo '{"session_id":"sessB","prompt":"judge"}' | MARK_HEADLESS=1 sh "$W"
check "5t #1744: headless prompt from B: flag stays" '[ -e "$IDLE" ]'
echo '{"session_id":"sessA","prompt":"next"}' | MARK_HEADLESS=0 sh "$W"
check "5u #1744: prompt from session A: flag and .sid removed" '[ ! -e "$IDLE" ] && [ ! -e "$SID" ]'
cp "$OM" "$T/om.before"
echo '{"session_id":"sessC","prompt":"headless secret"}' | MARK_HEADLESS=1 sh "$W"
check "5v #1744: headless prompt: user-messages.txt unchanged" 'cmp -s "$OM" "$T/om.before"'
echo "WAITING: old" > "$IDLE"; rm -f "$SID"
echo '{"session_id":"x","prompt":"j"}' | MARK_HEADLESS=1 sh "$W"
check "5w #1744: old flag (no .sid): headless keeps it" '[ -e "$IDLE" ]'
echo '{"session_id":"x","prompt":"hi"}' | MARK_HEADLESS=0 sh "$W"
check "5x #1744: old flag (no .sid): interactive prompt removes it" '[ ! -e "$IDLE" ]'
out=$(echo '{}' | BOARD_CMD='' sh "$W"); rc=$?
check "5i board off: nothing, exit 0" '[ $rc -eq 0 ] && [ -z "$out" ]'
# installer, hooks only, into the fake home (twice: no duplicates)
mkdir -p "$T/.claude"; echo '{"permissions":{"allow":["Bash(ls)"]},"hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo mine"}]}]}}' > "$T/.claude/settings.json"
SKIP_UNITS=1 sh "$HERE/install-continuous-work.sh" >/dev/null 2>&1; SKIP_UNITS=1 sh "$HERE/install-continuous-work.sh" >/dev/null 2>&1; rc=$?
hk() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["hooks"]; print(" ".join(e + ":" + str(sum(len(g["hooks"]) for g in d[e])) for e in sorted(d)))' "$T/.claude/settings.json"; }
out=$(hk)
check "5j installer: hooks + judge, user hook kept, no duplicates" '[ $rc -eq 0 ] && [ "$out" = "PostToolUse:4 PreToolUse:11 SessionStart:2 Stop:3 UserPromptSubmit:2" ] && grep -q mark-board-working.sh "$T/.claude/settings.json"'
sm=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["hooks"]["PreToolUse"]; print([g.get("matcher") for g in d if "record-claude-status" in g["hooks"][0]["command"]])' "$T/.claude/settings.json")
check "5x status hook: own matcher (main tools only)" '[ "$sm" = "['"'"'Bash|Edit|Write|Read|NotebookEdit|Agent|WebSearch|WebFetch'"'"']" ]'
jg=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["hooks"]["Stop"]; a=[h for g in d for h in g["hooks"] if h.get("type")=="agent"]; print(len(a), a[0].get("model"), "/stop-rules.txt" in a[0]["prompt"], "$ARGUMENTS" in a[0]["prompt"])' "$T/.claude/settings.json")
check "5p judge: one agent hook, haiku, reads the rules, gets the hook input" '[ "$jg" = "1 haiku True True" ]'
pa() { python3 -c 'import json,sys; print(" ".join(json.load(open(sys.argv[1])).get("permissions",{}).get("allow",[])))' "$T/.claude/settings.json"; }
out=$(pa)
check "5v judge + review may Read their 5 files only; user rule kept; bundle built" '[ "$(echo "$out" | tr " " "\n" | grep -c "^Read(//")" = 5 ] && [[ "$out" == *"Bash(ls)"* ]] && [[ "$out" == *"stop-rules.txt)"* ]] && grep -q "^--- end: [1-9]" "$STATE_DIR/stop-rules.txt"'
rv=$(python3 -c 'import json,sys; g=json.load(open(sys.argv[1]))["hooks"]["PostToolUse"]; h=g[0]["hooks"][0]; print(g[0].get("matcher"), h["type"], h["model"], h["if"], "ship-plan.txt" in h["prompt"] and "ship-plan-added.txt" in h["prompt"], "Never repeat the value" in h["prompt"], "at once and read nothing" in h["prompt"])' "$T/.claude/settings.json")
check "5r privacy review: Bash matcher, agent on haiku, only on ship --plan (+ early exit: if cannot split heredocs), reads the plan, never echoes values" '[ "$rv" = "Bash agent haiku Bash(tools/ship --plan*) True True True" ]'
JUDGE=0 SKIP_UNITS=1 sh "$HERE/install-continuous-work.sh" >/dev/null 2>&1; out=$(hk)
check "5q JUDGE=0: judge and review removed, rest kept" '[ "$out" = "PostToolUse:3 PreToolUse:11 SessionStart:2 Stop:2 UserPromptSubmit:2" ]'
out=$(pa)
check "5w JUDGE=0: judge Read rules removed, user rule kept" '[ "$out" = "Bash(ls)" ]'
L=$T/.cache/claude-setup/work-hooks.log
check "8 log has block, allow and error lines" 'grep -q "abc12345 block" $L && grep -q "abc12345 allow" $L && grep -q "ERROR" $L'

F=$HERE/show-session-facts.sh
mkdir -p "$T/p/wiki"; printf '# TODO\n## Now\n- [ ] first task\n- [x] done task\n## Next\n- [ ] later task\n' > "$T/p/wiki/todo.md"
out=$(PROJECT_DIR=$T/p sh "$F"); rc=$?
check "9 facts: exit 0; todo.md not read (board is the only list)" '[ $rc -eq 0 ] && [[ "$out" != *"first task"* ]] && [[ "$out" != *"todo.md"* ]]'
printf '#!/bin/sh\n[ "$1" = list ] && echo "#5 [Queued] user card"\nexit 0\n' > "$T/board-list"; chmod +x "$T/board-list"
out2=$(PROJECT_DIR=$T/p BOARD_CMD=$T/board-list sh "$F")
check "9b facts: board Queued shown" '[[ "$out2" == *"Board (Queued"* && "$out2" == *"#5 [Queued] user card"* ]]'
# #455: the facts ask the board for Pending approval too, in order
printf '#!/bin/sh\n[ "$1" = list ] && printf "%%s|" "$@" > "$BL_ARGS"\nexit 0\n' > "$T/board-args"; chmod +x "$T/board-args"
BL_ARGS=$T/bl-args PROJECT_DIR=$T/p BOARD_CMD=$T/board-args sh "$F" >/dev/null
check "9g facts: board list asks Now, Waiting, Pending approval, Queued (#455)" '[ "$(cat "$T/bl-args")" = "list|Now|Waiting on user|Pending approval|Queued|" ]'
# #495: the facts line shows how many cards wait in the approval queue
printf '#!/bin/sh\n[ "$1" = list ] && printf "%%s\\n" "#5 [Queued] a" "#6 [Pending approval] b" "#7 [Pending approval] c"\nexit 0\n' > "$T/board-pa"; chmod +x "$T/board-pa"
out2=$(PROJECT_DIR=$T/p BOARD_CMD=$T/board-pa sh "$F")
check "9h facts: approval queue count shown (#495)" '[[ "$out2" == *"Approval queue: 2 card(s)"* ]]'
printf '#!/bin/sh\n[ "$1" = qa-due ] && { echo "#9 QA due 2026-12-10 03:00 CST: search"; exit 0; }\necho "#5 [Queued] user card"\n' > "$T/board-qa"; chmod +x "$T/board-qa"
out2=$(PROJECT_DIR=$T/p BOARD_CMD=$T/board-qa sh "$F")
check "9d facts: due QA watches listed (#83)" '[[ "$out2" != *"qa-note N"* && "$out2" == *"QA watch (due"*"write-qa-notes posts it by itself"*"#9 QA due"*"search"* ]]'
check "9f facts: due watch auto-closes; never close it yourself (#167)" '[[ "$out2" == *"auto-closes via board qa-close"*"never close it yourself"* ]]'
check "9e facts: no due watch -> no QA line" '[[ "$(PROJECT_DIR=$T/p BOARD_CMD=$T/board-list sh "$F")" != *"QA watch"* ]]'
echo "waiting 2, given 0, outbox 0, failing no, oldest 3 min" > "$T/sec-out"
out2=$(PROJECT_DIR=$T/p BOARD_CMD='' sh "$F"); rm -f "$T/sec-out"
check "9e facts: secretary queue, no Monitor watch (usage, #72)" '[[ "$out2" == *"Secretary queue: waiting 2"* && "$out2" == *"Do NOT start a Monitor watch"* && "$out2" != *"secretary watch"* ]]'
printf '#!/bin/sh\necho "board: gh down" >&2; exit 1\n' > "$T/board-bad"; chmod +x "$T/board-bad"
out2=$(PROJECT_DIR=$T/p BOARD_CMD=$T/board-bad sh "$F"); rc2=$?
check "9c facts: board fails -> one line, exit 0" '[ $rc2 -eq 0 ] && [[ "$out2" == *"Board: could not read it (board: gh down)"* ]]'
mkdir -p "$STATE_DIR"; printf '# Maintenance x\n- updates: ok\n' > "$STATE_DIR/maintenance-result.md"
m1=$(PROJECT_DIR=$T/p BOARD_CMD='' sh "$F"); m2=$(PROJECT_DIR=$T/p BOARD_CMD='' sh "$F")
check "9d facts: maintenance result shown once, then archived" '[[ "$m1" == *"MAINTENANCE RESULT"*"updates: ok"* ]] && [[ "$m2" != *"MAINTENANCE RESULT"* ]] && [ -e "$STATE_DIR/maintenance-result.md.shown" ]'
check "10 facts: under the 10,000-character hook limit" '[ ${#out} -lt 10000 ]'
check "11 facts: ASCII only" '! printf "%s" "$out" | LC_ALL=C grep -q "[^ -~]"'

H=$T/handoff.md; printf 'Was doing: X.\nNext: verify Y.\n' > "$H"
out=$(HANDOFF_FILE=$H PROJECT_DIR=$T/p sh "$F")
check "12 handoff shown, marked read-first" '[[ "$out" == *"HANDOFF"*"Was doing: X."*"Next: verify Y."* ]]'
check "13 handoff archived after showing" '[ ! -e "$H" ] && ls "$H".done-* >/dev/null 2>&1'
out=$(HANDOFF_FILE=$H PROJECT_DIR=$T/p sh "$F")
check "14 next session: no handoff again" '[[ "$out" != *"HANDOFF"* ]]'
head -c 20000 /dev/zero | tr '\0' 'a' > "$H"
out=$(HANDOFF_FILE=$H PROJECT_DIR=$T/p sh "$F")
check "15 long handoff cut; output under 10,000 chars" '[[ "$out" == *"cut at 4000"* ]] && [ ${#out} -lt 10000 ]'
printf 'For the restart.\n' > "$H"
out=$(printf '{"source":"compact"}' | HANDOFF_FILE=$H PROJECT_DIR=$T/p sh "$F")
check "15b compaction: handoff kept, not shown" '[ -s "$H" ] && [[ "$out" != *"HANDOFF"* ]]'
out=$(printf '{"source":"startup"}' | HANDOFF_FILE=$H PROJECT_DIR=$T/p sh "$F")
check "15c next startup shows it" '[[ "$out" == *"For the restart."* ]] && [ ! -e "$H" ]'

mkdir -p "$T/st"; echo "3 starts in 3600s; stopped restarting." > "$T/st/ALERT-claude-work"
out=$(STATE_DIR=$T/st PROJECT_DIR=$T/p sh "$F")
check "16 watchdog alert shown" '[[ "$out" == *"ALERT (claude-work): 3 starts"* ]]'

SS=$T/state.md
{ echo "# Session state"; echo "## User's last messages (newest last)"; echo "[10:00] build the review timer"; echo "## Recent activity"; head -c 9000 /dev/zero | tr '\0' 'b'; echo; echo "NEWEST-LINE"; } > "$SS"
head -c 20000 /dev/zero | tr '\0' 'a' > "$H"
out=$(SESSION_STATE_FILE=$SS HANDOFF_FILE=$H PROJECT_DIR=$T/p sh "$F")
check "17 session state: user messages + newest activity shown" '[[ "$out" == *"SESSION STATE"*"build the review timer"*"NEWEST-LINE"* ]]'
check "18 handoff + state + facts together under 10,000 chars" '[ ${#out} -lt 10000 ]'
check "19 session state archived after showing" '[ ! -e "$SS" ] && ls "$SS".done-* >/dev/null 2>&1'

# card #37: compaction counter (facts hook) -> restart hint (Stop hook)
fx() { printf '{"session_id":"s","source":"%s"}' "$1" | PROJECT_DIR=$T/p BOARD_CMD='' SECRETARY_CMD='' sh "$F" >/dev/null 2>&1; }
fx startup
check "R1 fresh start: counter 0" '[ "$(cat $STATE_DIR/compactions)" = 0 ]'
out=$(stop "$(js "working")")
check "R2 no compaction: no restart hint" '[[ "$out" != *"CONTEXT: compacted"* ]]'
fx compact
out=$(stop "$(js "working")")
check "R4 after 1 compaction: block message suggests restart at a break" '[[ "$out" == *"KEEP WORKING"* ]] && [[ "$out" == *"CONTEXT: compacted 1 time(s)"* ]] && [[ "$out" == *"restart-claude-work.sh"* ]]'
fx compact
check "R3 two compactions counted" '[ "$(cat $STATE_DIR/compactions)" = 2 ]'
fx resume
check "R5 resume keeps the count" '[ "$(cat $STATE_DIR/compactions)" = 2 ]'
fx clear
check "R6 /clear resets to 0" '[ "$(cat $STATE_DIR/compactions)" = 0 ]'
out=$(PROJECT_DIR=$T/p BOARD_CMD='' SECRETARY_CMD='' sh "$F" < /dev/null 2>&1); rc=$?
check "R7 facts hook without input: still runs" '[ $rc -eq 0 ] && [[ "$out" == *"SESSION FACTS"* ]]'
# #97: gsu run in progress = run.log, no audit.md, changed < 6 h.
G=$T/gsu; mkdir -p "$G/20261209-100000" "$G/20261209-110000" "$G/20261209-120000"
echo "== step 1 exit 0" > "$G/20261209-100000/run.log"; : > "$G/20261209-100000/audit.md"
echo "== step 2 (cmd): dnf x" > "$G/20261209-110000/run.log"
echo "== step 1 (cmd): old" > "$G/20261209-120000/run.log"; touch -d '-7 hours' "$G/20261209-120000/run.log"
gf() { GSU_LOGROOT=$1 PROJECT_DIR=$T/p BOARD_CMD='' SECRETARY_CMD='' sh "$F" < /dev/null 2>&1; }
out=$(gf "$G")
check "G1 live run shown with last line" '[[ "$out" == *"IN PROGRESS: $G/20261209-110000"* && "$out" == *"last: == step 2"* ]]'
check "G2 finished (audit.md) and stale (>6 h) runs not shown" '[ "$(echo "$out" | grep -c "IN PROGRESS")" = 1 ]'
mkdir -p "$G/20261209-130000"; printf '== step 1 exit 1\nScript done on 2026-12-09 13:00:05-06:00 [COMMAND_EXIT_CODE="1"]\n' > "$G/20261209-130000/run.log"
out=$(gf "$G")
check "G4 aborted run (script(1) done line, no audit.md): not in progress" '[[ "$out" != *"20261209-130000"* && "$out" == *"IN PROGRESS: $G/20261209-110000"* ]]'
out=$(gf "$T/nogsu")
check "G3 no log root: no line, still runs" '[[ "$out" != *"IN PROGRESS"* && "$out" == *"SESSION FACTS"* ]]'
# Memory facts: fake meminfo; fake Claude process name (cwfk + pid).
printf 'MemAvailable: 102400 kB\nSwapTotal: 524288 kB\nSwapFree: 102400 kB\n' > "$T/mi"
export CLAUDE_COMM=cwfk$$
cp "$(command -v bash)" "$T/$CLAUDE_COMM"
# #1562: a forked pid shows its new comm only after exec; a fixed
# sleep 1 lost that race on a slow CI runner. Poll (max 5 s) for the
# same /proc/PID/comm the hook reads. Args: pids; "-c PID" also waits
# for a child of PID with that comm.
wait_comm() {
  local i p c ok
  for i in $(seq 50); do
    ok=1
    for p in "$@"; do
      if [ "${p#-c}" != "$p" ]; then
        c=$(pgrep -P "${p#-c}" -x "$CLAUDE_COMM" 2>/dev/null)
        [ -n "$c" ] || ok=0
      else
        [ "$(cat /proc/$p/comm 2>/dev/null)" = "$CLAUDE_COMM" ] || ok=0
      fi
    done
    [ $ok = 1 ] && return 0; sleep 0.1
  done
  echo "wait_comm: timed out on $*" >&2
}
out=$(MEMINFO=$T/mi PROJECT_DIR=$T/p BOARD_CMD='' sh "$F" </dev/null)
check "17 facts: memory + swap shown; low (100 MB) warned" '[[ "$out" == *"Free memory: 100 MB (swap used: 412 of 512 MB)"* && "$out" == *"WARNING: low memory"* ]]'
check "17b one Claude or none: no count warning" '[[ "$out" != *"Claude sessions running"* ]]'
"$T/$CLAUDE_COMM" -c 'sleep 20; true' & A1=$!; "$T/$CLAUDE_COMM" -c 'sleep 20; true' & A2=$!; wait_comm $A1 $A2
out=$(PROJECT_DIR=$T/p BOARD_CMD='' sh "$F" </dev/null)
check "18 two Claudes: warned with pids" '[[ "$out" == *"WARNING: 2 Claude sessions running"*"$A1"* && "$out" == *"$A2"* ]]'
check "18b normal memory (real meminfo, 150 MB limit lowered to 1): no low warning" '[[ "$(MEM_WARN_MB=1 PROJECT_DIR=$T/p BOARD_CMD="" sh "$F" </dev/null)" != *"low memory"* ]]'
out=$(OWN_UID=99999 PROJECT_DIR=$T/p BOARD_CMD='' sh "$F" </dev/null)
check "18d other user's Claudes: listed, no count warning" '[[ "$out" != *"Claude sessions running"* && "$out" == *"Other users"*"$A1"*"$A2"* ]]'
kill $A1 $A2 2>/dev/null
"$T/$CLAUDE_COMM" -c '"$0" -c "sleep 20; true"; true' & A3=$!; wait_comm $A3 -c$A3
out=$(PROJECT_DIR=$T/p BOARD_CMD='' sh "$F" </dev/null)
check "18c Claude + its own Claude child: no count warning" '[[ "$out" != *"Claude sessions running"* ]]'
pkill -P $A3 2>/dev/null; kill $A3 2>/dev/null
# claude binary run as ugrep: same comm, argv0 ugrep -> not a session.
(exec -a ugrep "$T/$CLAUDE_COMM" -c 'sleep 20; true') & A4=$!
(exec -a "$T/$CLAUDE_COMM" "$T/$CLAUDE_COMM" -c 'sleep 20; true') & A5=$!; wait_comm $A4 $A5
out=$(PROJECT_DIR=$T/p BOARD_CMD='' sh "$F" </dev/null)
check "18e Claude + claude-as-ugrep: no count warning" '[[ "$out" != *"Claude sessions running"* ]]'
kill $A4 $A5 2>/dev/null
# #2682: own `claude -p` helper is not a second session; other users' still listed.
"$T/$CLAUDE_COMM" -c 'sleep 20; true' & B1=$!; "$T/$CLAUDE_COMM" -p -c 'sleep 20; true' & B2=$!; wait_comm $B1 $B2
out=$(PROJECT_DIR=$T/p BOARD_CMD='' sh "$F" </dev/null)
check "18f interactive Claude + own claude -p: no count warning" '[[ "$out" != *"Claude sessions running"* ]]'
"$T/$CLAUDE_COMM" --print -c 'sleep 20; true' & B3=$!; wait_comm $B3
out=$(PROJECT_DIR=$T/p BOARD_CMD='' sh "$F" </dev/null)
check "18g interactive + --print helper: no count warning" '[[ "$out" != *"Claude sessions running"* ]]'
"$T/$CLAUDE_COMM" -c 'sleep 20; true' & B4=$!; wait_comm $B4
out=$(PROJECT_DIR=$T/p BOARD_CMD='' sh "$F" </dev/null)
check "18h two interactive + helpers: still warned" '[[ "$out" == *"WARNING: 2 Claude sessions running"* ]]'
out=$(OWN_UID=99999 PROJECT_DIR=$T/p BOARD_CMD='' sh "$F" </dev/null)
check "18i other user's claude -p still listed" '[[ "$out" == *"Other users"*"$B2"* ]]'
kill $B1 $B2 $B3 $B4 2>/dev/null

# 19 (#78 step 4): big context before an idle stop -> one restart ask
mk_tr() { printf '{"type":"user"}\n{"message":{"usage":{"input_tokens":5,"cache_read_input_tokens":%s,"cache_creation_input_tokens":0}}}\n' "$2" > "$1"; }
jt() { python3 -c 'import json,sys; print(json.dumps({"session_id":sys.argv[3],"stop_hook_active":False,"transcript_path":sys.argv[2],"last_assistant_message":sys.argv[1]}))' "$1" "$2" "$3"; }
rm -f "$T/next" "$STATE_DIR/usage-pause-until"
mk_tr "$T/big.jsonl" 120000; mk_tr "$T/small.jsonl" 40000
out=$(stop "$(jt $'done\nWAITING: user' "$T/big.jsonl" bigsess1)")
check "19a WAITING + 120k context: blocked, asks for restart" '[[ "$out" == *"\"block\""* && "$out" == *"BIG CONTEXT"* && "$out" == *"120k"* ]]'
out=$(stop "$(jt $'done\nWAITING: user' "$T/big.jsonl" bigsess1)")
check "19b same session again: allowed (asked once, no loop)" '[[ "$out" != *"block"* ]]'
out=$(stop "$(jt $'done\nWAITING: user' "$T/small.jsonl" smallses)")
check "19c WAITING + 40k context: allowed" '[[ "$out" != *"block"* ]]'
out=$(IDLE_RESTART_TOKENS=0 stop "$(jt $'done\nWAITING: user' "$T/big.jsonl" offsess1)")
check "19d IDLE_RESTART_TOKENS=0: off, allowed" '[[ "$out" != *"block"* ]]'
out=$(stop "$(jt $'done\nWAITING: user' "$T/missing.jsonl" nofile01)")
check "19e missing transcript: allowed (fail open)" '[[ "$out" != *"block"* ]]'

# 20 (#334): firm restart ask: big context or 2 compactions
mk_tr "$T/huge.jsonl" 160000
echo 0 > "$STATE_DIR/compactions"; rm -f "$STATE_DIR/firm-restart-asked"
out=$(stop "$(jt $'working' "$T/huge.jsonl" firm0001)")
check "20a 160k mid-work: blocked, firm ask" '[[ "$out" == *"RESTART NOW"* && "$out" == *"160k"* ]]'
out=$(stop "$(jt $'working' "$T/huge.jsonl" firm0001)")
check "20b same session soon after: no 2nd ask" '[[ "$out" != *"RESTART NOW"* ]]'
echo "firm0001 1 $(( $(date +%s) - 1900 ))" > "$STATE_DIR/firm-restart-asked"
out=$(stop "$(jt $'working' "$T/huge.jsonl" firm0001)")
check "20c 30+ min later: escalates (2nd ask)" '[[ "$out" == *"RESTART NOW (2nd ask)"* ]]'
out=$(stop "$(jt $'working' "$T/huge.jsonl" firm0001)")
check "20d never a 3rd ask" '[[ "$out" != *"RESTART NOW"* ]]'
out=$(stop "$(jt $'working' "$T/huge.jsonl" firm0002)")
check "20e new session id (restarted): asked afresh" '[[ "$out" == *"RESTART NOW"* ]]'
echo "firm0002 1 $(date +%s)" > "$STATE_DIR/firm-restart-asked"
out=$(stop "$(jt $'working' "$T/small.jsonl" firm0003)")
check "20f 40k, no compactions: no ask" '[[ "$out" != *"RESTART NOW"* ]]'
echo 2 > "$STATE_DIR/compactions"
out=$(stop "$(jt $'working' "$T/small.jsonl" firm0003)")
check "20g 40k but 2 compactions: ask" '[[ "$out" == *"RESTART NOW"* && "$out" == *"2 compaction"* ]]'
echo 1 > "$STATE_DIR/compactions"
out=$(stop "$(jt $'working' "$T/small.jsonl" firm0004)")
check "20h 1 compaction: no firm ask" '[[ "$out" != *"RESTART NOW"* ]]'
out=$(FIRM_RESTART_TOKENS=0 stop "$(jt $'working' "$T/huge.jsonl" firm0005)")
check "20i FIRM_RESTART_TOKENS=0: off" '[[ "$out" != *"RESTART NOW"* ]]'
check "20j both asks logged" '[ "$(grep -c "firm restart ask" $HOME/.cache/claude-setup/work-hooks.log)" -ge 4 ]'
echo 0 > "$STATE_DIR/compactions"

# 21 (#5018): task boundary restart ask
export TASK_BOUNDARY_TOKENS=50000 CLAUDE_STATUS_NAME=tb
mkdir -p "$STATE_DIR/status"
settask() { printf '{"task": "%s", "time": %s}' "$1" "$(date +%s)" > "$STATE_DIR/status/tb.task"; }
mk_tr "$T/mid.jsonl" 90000
rm -f "$STATE_DIR"/task-boundary-* "$STATE_DIR/HANDOFF-EXPECTED"; echo 0 > "$STATE_DIR/compactions"
settask "#4788 Handoff task"
out=$(stop "$(jt working "$T/mid.jsonl" tbsess01)")
check "21a task running: no boundary ask" '[[ "$out" != *"TASK BOUNDARY"* ]]'
settask "#77 Manager admin 2027-01-02"
printf 'ITEM 1: user wrote\n' > "$T/sec-out"
out=$(stop "$(jt working "$T/mid.jsonl" tbsess01)")
check "21b task closed + open secretary item: restart ask, not the item" '[[ "$out" == *"TASK BOUNDARY (task closed)"* && "$out" != *"ITEM 1"* ]]'
out=$(stop "$(jt working "$T/mid.jsonl" tbsess01)")
check "21c asked 0 min ago: no second ask" '[[ "$out" != *"TASK BOUNDARY"* ]]'
settask "#5 Next task"; out=$(stop "$(jt working "$T/mid.jsonl" tbsess01)")
settask ""; echo "tbsess01 $(( $(date +%s) - 300 ))" > "$STATE_DIR/task-boundary-asked"
out=$(stop "$(jt working "$T/mid.jsonl" tbsess01)")
check "21d restart 5 min ago: no ask" '[[ "$out" != *"TASK BOUNDARY"* ]]'
echo "tbsess01 $(( $(date +%s) - 700 ))" > "$STATE_DIR/task-boundary-asked"
out=$(stop "$(jt working "$T/mid.jsonl" tbsess01)")
check "21e 11 min later, new task closed: ask again" '[[ "$out" == *"TASK BOUNDARY (task closed)"* ]]'
rm -f "$STATE_DIR"/task-boundary-*
out=$(stop "$(jt working "$T/mid.jsonl" tbsess02)")
check "21f closed, never saw a task, item waiting: no ask (item shown)" '[[ "$out" != *"TASK BOUNDARY"* && "$out" == *"ITEM 1"* ]]'
rm -f "$T/sec-out"
out=$(stop "$(jt working "$T/mid.jsonl" tbsess02)")
check "21g queue drained: ask" '[[ "$out" == *"TASK BOUNDARY (queue drained)"* ]]'
rm -f "$STATE_DIR"/task-boundary-*; mk_tr "$T/tiny.jsonl" 20000
out=$(stop "$(jt working "$T/tiny.jsonl" tbsess03)")
check "21h small context: no ask" '[[ "$out" != *"TASK BOUNDARY"* ]]'
export TASK_BOUNDARY_TOKENS=0; unset CLAUDE_STATUS_NAME

# #352: new worker flags block once each (fake flags file)
export ROUTE_FLAGS=$T/flags.jsonl; rm -f "$STATE_DIR/worker-flags-seen"
fl() { python3 -c 'import json,sys,time; print(json.dumps({"t":int(time.time())+int(sys.argv[4]),"card":int(sys.argv[1]),"worker":"claude3","kind":sys.argv[5] if len(sys.argv)>5 else "flag","text":sys.argv[2][:500],"full":sys.argv[2]}))' "$1" "$2" x "$3" "${4:-flag}"; }
LONG=$(printf 'w%.0s' $(seq 400))END
: > "$ROUTE_FLAGS"
out=$(stop "$(js 'working')"); check "21a no flags: normal block only" '[[ "$out" != *"WORKER FLAG"* ]]'
fl 220 "$LONG" 0 >> "$ROUTE_FLAGS"
out=$(stop "$(js 'working')")
check "21b new flag blocks: card, worker, 300 chars, not the end" '[[ "$out" == *"WORKER FLAG"* && "$out" == *"#220 claude3"* && "$out" == *"www"* && "$out" != *"wEND"* && "$out" != *"END"* ]]'
out=$(stop "$(js 'working')")
check "21c second stop: not blocked again" '[[ "$out" != *"WORKER FLAG"* ]]'
fl 221 "second" 1 >> "$ROUTE_FLAGS"; fl 222 "same-second" 1 >> "$ROUTE_FLAGS"
out=$(stop "$(js 'working')")
check "21d two more: both shown, old one not" '[[ "$out" == *"#221"* && "$out" == *"#222"* && "$out" != *"#220"* ]]'
fl 223 "done one" 2 "done" >> "$ROUTE_FLAGS"
out=$(stop "$(js 'working')")
check "21e kind done: not shown" '[[ "$out" != *"WORKER FLAG"* ]]'
python3 -c 'import json,time
for i in range(200): print(json.dumps({"t":int(time.time())+10,"card":900+i,"worker":"w","kind":"flag","text":"x","full":"x"}))' > "$ROUTE_FLAGS"
out=$(stop "$(js 'working')")
check "21f trimmed file (last line gone): later rows still shown" '[[ "$out" == *"WORKER FLAG"* ]]'
fl 230 "new after trim" 20 >> "$ROUTE_FLAGS"; sed -i 1d "$ROUTE_FLAGS"
out=$(stop "$(js 'working')")
check "21g file stays 200 lines (offset drift): new flag still shown" '[[ "$out" == *"#230"* ]]'
check "21h full text is stored whole in the row" '[ "$(python3 -c "import json;print(len(json.loads(open(\"$ROUTE_FLAGS\").readlines()[-1])[\"full\"]))")" = 14 ]'
# #393: no mark file: old history is not replayed
rm -f "$STATE_DIR/worker-flags-seen" "$STATE_DIR/fleet-busy.cache"  # #4571: 25q cache would trip the P0 gate first
fl 300 "old one" -7200 > "$ROUTE_FLAGS"; fl 301 "older" -80000 >> "$ROUTE_FLAGS"
out=$(stop "$(js 'working')")
check "22a no mark, only old flags: no block" '[[ "$out" != *"WORKER FLAG"* ]]'
fl 302 "fresh" 0 >> "$ROUTE_FLAGS"
out=$(stop "$(js 'working')")
check "22b old flags + a new one: only new blocks" '[[ "$out" == *"#302"* && "$out" != *"#300"* && "$out" != *"#301"* ]]'
# #2105: a flag waiting > 15 min goes before a secretary item
echo "ITEM 77: user text" > "$T/sec-out"
fl 310 "young" -60 >> "$ROUTE_FLAGS"
out=$(stop "$(js 'working')")
check "22c 1-min flag + secretary item: item first" '[[ "$out" == *"ITEM 77"* && "$out" != *"#310"* ]]'
fl 311 "starved" -1200 >> "$ROUTE_FLAGS"
out=$(stop "$(js 'working')")
check "22d 20-min flag + item: flags first" '[[ "$out" == *"WORKER FLAG"* && "$out" == *"#310"* && "$out" == *"#311"* && "$out" != *"ITEM 77"* ]]'
rm -f "$STATE_DIR/secretary-items-shown"  # #4744
out=$(stop "$(js 'working')")
check "22e flag shown once: item next" '[[ "$out" == *"ITEM 77"* && "$out" != *"WORKER FLAG"* ]]'
rm -f "$T/sec-out"
unset ROUTE_FLAGS

# #586: commits or board moves this turn need a fresh doing line.
# tr FILE CMD...: a transcript; the user prompt, then one Bash call each.
mktr() { f=$1; shift; python3 -c 'import json,sys
rows=[{"type":"user","message":{"role":"user","content":"old prompt"}},
 {"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"git commit -m old"}}]}},
 {"type":"user","message":{"role":"user","content":[{"type":"text","text":"Stop hook feedback: go on"}]}}]
for c in sys.argv[2:]:
    rows.append({"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":c}}]}})
    rows.append({"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"x","content":"ok"}]}})
open(sys.argv[1],"w").write("\n".join(json.dumps(r) for r in rows)+"\n")' "$f" "$@"; }
dg() { mkdir -p "$STATE_DIR/status"; printf '{"time":%s,"task":"%s"}' "$(( $(date +%s) - $2 ))" "$1" > "$STATE_DIR/status/$(id -un).task"; }
rm -f "$STATE_DIR/status/$(id -un).task" "$STATE_DIR/doing-asked"
mktr "$T/t586" "ls" "git -C x commit -m y"
out=$(stop "$(jt 'working' "$T/t586" s586a)")
check "23a #586 commit this turn, no doing line: blocks, says set it" '[[ "$out" == *"DOING LINE is empty"* && "$out" == *"committed"* && "$out" == *"tools/doing"* ]]'
out=$(stop "$(jt 'working' "$T/t586" s586a)")
check "23b #586 asked once: next stop not blocked by it" '[[ "$out" != *"DOING LINE"* ]]'
mktr "$T/t586" "tools/board move 12 Done"; dg "#12 x" 4000
out=$(stop "$(jt 'working' "$T/t586" s586a)")
check "23c #586 board move, doing 66 min old: blocks once" '[[ "$out" == *"DOING LINE is 66 min old"* && "$out" == *"moved cards"* && "$out" != *"committed"* ]]'
dg "#12 x" 60
out=$(stop "$(jt 'working' "$T/t586" s586b)")
check "23d #586 fresh doing line: no block" '[[ "$out" != *"DOING LINE"* ]]'
rm -f "$STATE_DIR/status/$(id -un).task"
mktr "$T/t586" "git status" "tools/board list"
out=$(stop "$(jt 'working' "$T/t586" s586c)")
check "23e #586 no commit/move this turn (old turn had one): no block" '[[ "$out" != *"DOING LINE"* ]]'
out=$(stop "$(js 'working')")
check "23f #586 no transcript: no block (fail open)" '[[ "$out" != *"DOING LINE"* ]]'

# --- #579: repeat blocks get a prefix that forces a decision
jsid() { python3 -c 'import json,sys; print(json.dumps({"session_id":sys.argv[1],"stop_hook_active":False,"last_assistant_message":sys.argv[2]}))' "$1" "$2"; }
W=$'done\nWAITING: CI run'
rm -f "$STATE_DIR/usage-pause-until" "$STATE_DIR/P0" "$STATE_DIR"/stop-repeat-*
printf '#13 [Queued] Logging window {manager}\n' > "$STATE_DIR/board-snapshot.txt"
o1=$(stop "$(jsid rep00001 "$W")"); o2=$(stop "$(jsid rep00001 "$W")"); o3=$(stop "$(jsid rep00001 "$W")")
check "24a #579 stops 1-2: no REPEAT prefix" '[[ "$o1" != *REPEAT* && "$o2" != *REPEAT* && "$o1" == *"\"block\""* ]]'
check "24b #579 3rd identical stop: prefix, still a block" '[[ "$o3" == *"REPEAT 3 in 10 min, same cards."* && "$o3" == *"\"decision\": \"block\""* && "$o3" == *"#13"* ]]'
check "24c #579 log has block: repeat 3" 'grep -q "rep00001 block: repeat 3 WAITING with" $(find "$T" -name "*.log" | head -20)'
o4=$(stop "$(jsid rep00001 "$W")")
check "24d #579 4th stop: REPEAT 4" '[[ "$o4" == *"REPEAT 4 in 10 min"* ]]'
printf '#13 [Queued] Logging window {manager}\n#14 [Queued] New card {manager}\n' > "$STATE_DIR/board-snapshot.txt"
o5=$(stop "$(jsid rep00001 "$W")")
check "24e #579 changed card list resets the count" '[[ "$o5" != *REPEAT* && "$o5" == *"#14"* ]]'
o6=$(stop "$(jsid rep00002 "$W")")
check "24f #579 other session: own count" '[[ "$o6" != *REPEAT* ]]'
printf '#14 [Queued] New card {manager}\n' > "$STATE_DIR/board-snapshot.txt"
printf '{"kind":"WAITING with","hash":"x","times":[1,2,3]}' > "$STATE_DIR/stop-repeat-rep00003.json"
o7=$(stop "$(jsid rep00003 "$W")")
check "24g #579 old/other-hash state: count restarts" '[[ "$o7" != *REPEAT* ]]'
printf 'not json' > "$STATE_DIR/stop-repeat-rep00004.json"
o8=$(stop "$(jsid rep00004 "$W")")
check "24h #579 corrupt state file: still a block, no crash" '[[ "$o8" == *"\"block\""* && "$o8" != *REPEAT* ]]'

# #783: usage pace "triage" (weekly cap near): stop allowed once the
# secretary, FLAG and review queues are empty; no "keep working" push.
rm -f "$HB" "$STATE_DIR/board-snapshot.txt" "$STATE_DIR"/stop-repeat-* "$IDLE"
printf '#14 [Queued] New card {manager}\n' > "$STATE_DIR/board-snapshot.txt"
echo "triage weekly=96% elapsed=97%" > "$T/pace-out"
out=$(stop "$(jsid tri00001 'Done with step 1. Next I will test it.')")
check "25a #783 triage: plain reply allowed (no keep-working push)" '[ -z "$out" ] && [ -s "$IDLE" ]'
out=$(stop "$(jsid tri00002 $'x\nWAITING: CI run')")
check "25b #783 triage: Queued card does not block WAITING" '[ -z "$out" ]'
echo "ITEM 7: #10 hi" > "$T/sec-out"; out=$(stop "$(jsid tri00003 x)"); rm -f "$T/sec-out"
check "25c #783 triage: secretary item still blocks" '[[ "$out" == *"ITEM(S) FROM THE USER"* ]]'
hbw 30 t1; out=$(stop "$(jsid tri00004 x)")
check "25d #783 triage: worker PR waiting still blocks" '[[ "$out" == *"wait for review"* ]]'
out=$(stop "$(jsid tri00004 x)")
check "25e #783 triage: same PRs asked once, then allowed" '[ -z "$out" ]'
echo "lean weekly=60% elapsed=40%" > "$T/pace-out"; rm -f "$HB"
out=$(stop "$(jsid tri00005 'Done with step 1. Next I will test it.')")
check "25f #783 lean: stop hook as before (keep working)" '[[ "$out" == *"KEEP WORKING"* ]]'
printf '#!/bin/sh\nexit 3\n' > "$T/pace-bad"; chmod +x "$T/pace-bad"
out=$(PACE_CMD=$T/pace-bad stop "$(jsid tri00006 'Done with step 1. Next I will test it.')")
check "25g #783 pace tool fails: fail open to normal (blocked)" '[[ "$out" == *"KEEP WORKING"* ]]'
rm -f "$T/pace-out" "$STATE_DIR/board-snapshot.txt"
printf '#!/bin/sh\necho "triage weekly=96%% elapsed=97%%"\n' > "$T/pace-tri"; chmod +x "$T/pace-tri"
o=$(PROJECT_DIR=$T/p PACE_CMD=$T/pace-tri sh "$HERE/show-session-facts.sh")
check "25h #783 facts: triage line and its rule" '[[ "$o" == *"Usage pace: triage (weekly 96%, week 97% gone)"* && "$o" == *"Rule: secretary items, merges"* ]]'
printf '#!/bin/sh\necho "ok weekly=? elapsed=? missing"\n' > "$T/pace-mis"; chmod +x "$T/pace-mis"
o=$(PROJECT_DIR=$T/p PACE_CMD=$T/pace-mis sh "$HERE/show-session-facts.sh")
check "25i #783 facts: no data -> ok, said so" '[[ "$o" == *"Usage pace: ok (weekly ?, week ? gone, no data)"* && "$o" == *"Rule: normal work."* ]]'
printf '#!/bin/sh\necho "lean weekly=86%% elapsed=80%%"\n' > "$T/pace-lean"; chmod +x "$T/pace-lean"
o=$(PROJECT_DIR=$T/p PACE_CMD=$T/pace-lean sh "$HERE/show-session-facts.sh")
check "25k #783 facts: lean rule (no subagents/research; reviews stay)" '[[ "$o" == *"Usage pace: lean (weekly 86%, week 80% gone)"* && "$o" == *"no subagents, no research"* && "$o" == *"reviews stay"* ]]'
o=$(PROJECT_DIR=$T/p PACE_CMD='' sh "$HERE/show-session-facts.sh")
check "25j #783 facts: PACE_CMD empty -> no pace line" '[[ "$o" != *"Usage pace"* ]]'

# #1484: fleet busy share + low-busy rule, cached 10 min
fbf() { printf '#!/bin/sh\necho x >> %s/fb-calls\n%s\n' "$T" "$2" > "$T/$1"; chmod +x "$T/$1"; }
fbr() { rm -f "$STATE_DIR/fleet-busy.cache"; PROJECT_DIR=$T/p PACE_CMD='' FLEET_BUSY_CMD=$1 sh "$HERE/show-session-facts.sh"; }
fbf fb-hi "echo '[{\"worker\":\"claude2\",\"busy\":80},{\"worker\":\"claude3\",\"busy\":70}]'"
o=$(fbr "$T/fb-hi")
check "25l #1484 high: per-worker line, avg, no Rule" '[[ "$o" == *"Fleet busy 3h: c2 80 c3 70 (avg 75%)"* && "$o" != *"fleet under 60%"* ]]'
fbf fb-lo "echo '[{\"worker\":\"claude2\",\"busy\":49,\"causes\":{\"no-card\":90}},{\"worker\":\"claude5\",\"unreadable\":true},{\"worker\":\"claude6\",\"busy\":7,\"causes\":{\"no-card\":60,\"wait-ci\":100}}]'"
o=$(fbr "$T/fb-lo")
check "25m #1484 low: Rule line, top cause summed over workers; unreadable worker ? not 0" '[[ "$o" == *"Fleet busy 3h: c2 49 c5 ? c6 7 (avg 28%)"* && "$o" == *"Rule: fleet under 60% busy: fix the top idle cause first"*"top: no-card 150m"* ]]'
fbf fb-bad "echo 'no workers in the roster' >&2; exit 2"
o=$(fbr "$T/fb-bad")
check "25n #1484 failing tool: unreadable (reason), never 0" '[[ "$o" == *"Fleet busy: unreadable (no workers in the roster)"* && "$o" != *"avg 0"* ]]'
rm -f "$T/fb-calls"; o=$(fbr "$T/fb-hi"); o=$(PROJECT_DIR=$T/p PACE_CMD='' FLEET_BUSY_CMD=$T/fb-hi sh "$HERE/show-session-facts.sh")
check "25o #1484 warm cache: second start does not rerun the tool" '[ "$(wc -l < "$T/fb-calls")" -eq 1 ] && [[ "$o" == *"avg 75%"* ]]'
fbf fb-live "echo '[{\"worker\":\"claude2\",\"busy\":41,\"causes\":{\"busy\":62,\"p0-standby/B,C,D,G,H\":33,\"no-data\":50}},{\"worker\":\"claude3\",\"busy\":20,\"causes\":{\"busy\":30,\"no-data\":40}}]'"
o=$(fbr "$T/fb-live")
check "25q #1484 top cause skips busy and no-data (live shape)" '[[ "$o" == *"top: p0-standby/B,C,D,G,H 33m"* ]]'
o=$(PROJECT_DIR=$T/p PACE_CMD='' FLEET_BUSY_CMD='' sh "$HERE/show-session-facts.sh")
check "25p #1484 FLEET_BUSY_CMD empty -> no fleet line" '[[ "$o" != *"Fleet busy"* ]]'

# #2815: manager-step cards in Queued over 24 h, from the saved board copy
python3 -I -c '
import json, sys, time
from datetime import datetime, timezone
def ago(h): return datetime.fromtimestamp(time.time() - h * 3600, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
def c(n, h, title="Manager step from PR #1", st="Queued", state="OPEN"):
    return {"number": n, "title": title, "status": st, "state": state, "updated": ago(h), "iu": ago(h)}
json.dump({"v": 2, "status": [], "items": [c(901, 50), c(902, 30), c(903, 2),
    c(904, 99, title="Other card"), c(905, 99, st="Now"), c(906, 99, state="CLOSED")]},
    open(sys.argv[1], "w"))' "$T/cards-ms.json"
o=$(PROJECT_DIR=$T/p PACE_CMD='' FLEET_BUSY_CMD='' BOARD_CARDS_CACHE=$T/cards-ms.json sh "$HERE/show-session-facts.sh")
check "25s #2815 two manager steps over 24 h, oldest first" '[[ "$o" == *"- Manager steps waiting: 2 (oldest 2d): #901 #902"* ]] && [[ "$o" != *"#903"* ]]'
echo '{"v": 2, "status": [], "items": []}' > "$T/cards-empty.json"
o=$(PROJECT_DIR=$T/p PACE_CMD='' FLEET_BUSY_CMD='' BOARD_CARDS_CACHE=$T/cards-empty.json sh "$HERE/show-session-facts.sh")
check "25t #2815 empty copy -> no manager-steps line" '[[ "$o" != *"Manager steps waiting"* ]]'

# #1049: a failed mark write (full disk) keeps the old mark; old flags do not return
export ROUTE_FLAGS=$T/flags2.jsonl
rm -f "$STATE_DIR/worker-flags-seen" "$STATE_DIR/fleet-busy.cache"  # #4571: 25q cache would trip the P0 gate first
fl 400 "handled" -5 > "$ROUTE_FLAGS"
out=$(stop "$(js 'working')")
check "26a mark written, flag shown once" '[[ "$out" == *"#400"* ]] && [ -s "$STATE_DIR/worker-flags-seen" ]'
M1=$(cat "$STATE_DIR/worker-flags-seen")
fl 401 "fresh" 1 >> "$ROUTE_FLAGS"
chmod 555 "$STATE_DIR"   # the mark cannot be written now (same effect as a full disk)
out=$(stop "$(js 'working')")
chmod 755 "$STATE_DIR"
check "26b failed write: old mark intact, no tmp left" '[ "$(cat "$STATE_DIR/worker-flags-seen")" = "$M1" ] && [ ! -e "$STATE_DIR/worker-flags-seen.tmp" ]'
check "26c failed write: new flag shown, handled one not" '[[ "$out" == *"#401"* && "$out" != *"#400"* ]]'
out=$(stop "$(js 'working')")
check "26d disk back: only the unmarked flag again, not #400" '[[ "$out" == *"#401"* && "$out" != *"#400"* ]]'
out=$(stop "$(js 'working')")
check "26e then quiet" '[[ "$out" != *"WORKER FLAG"* ]]'
unset ROUTE_FLAGS

echo "---"; echo "passed $pass, failed $fail"
rm -rf "$T"
[ $fail -eq 0 ]
