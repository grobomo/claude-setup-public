#!/bin/bash
# Offline test for #3550: a twin-refused split card is kept, and a
# "not-twin" answer from the manager re-files it once with --not-twin.
# shellcheck disable=SC2016,SC2034,SC1090,SC1091,SC2154  # eval strings, sourced setup
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed -n '/^P=0/,/^export ROUTE_CARDBODY_CMD/p' "$D/tests/test_route_split_backoff.sh" >"$T/setup.sh"
. "$T/setup.sh"
echo "[]" >"$T/prfiles.json"; mkdir -p "$T/xdg/claude-setup"
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude3; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
# board: logs every add; refuses Fix Two as a twin unless --not-twin
sh_ board 'echo "$*" >>"$RT/board.log"
case "$*" in *--not-twin*) echo "#800"; exit 0;; esac
case "$*" in *"Fix Two"*) echo "#42 looks like a twin: Same thing" >&2; exit 3;; esac
echo "#777"'
# secretary: logs; answer-of prints $RT/answer if present
sh_ secretary 'echo "$*" >>"$RT/sec.log"
[ "$1" = answer-of ] && [ -e "$RT/answer" ] && cat "$RT/answer"
exit 0'
chmod +x "$T"/bin/*
export PAIN_CMD=true  # #4681: split_zero_streak raises pain
export RT=$T
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: one\n' >"$T/card.txt"
rm -rf "$T/proc"/*; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >>"$T/run.log" 2>&1; rm -rf "$T/proc"/*
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix One\\", \\"body\\": \\"Plan: x\\"}, {\\"title\\": \\"Fix Two\\", \\"body\\": \\"Plan: y\\"}]}\\n```"}' >"$T/out/split-9.out"
python3 -I "$S" >>"$T/run.log" 2>&1
K=$(cat "$STATE_DIR/twin-refused.json" 2>/dev/null)
SEC=$(cat "$T/sec.log" 2>/dev/null)
chk "T1 kept title" '[[ $K == *"Fix Two (part of #9)"* ]]'
chk "T2 kept body" '[[ $K == *"Plan: y"* ]]'
chk "T3 kept label" '[[ $K == *"p0-of-9"* ]]'
chk "T4 item names the not-twin answer" '[[ $SEC == *"add-local p0"*"starts with not-twin"* ]]'
chk "T5 item does not ask to run board" '[[ $SEC != *"tools/board"* && $SEC != *"drop it"* ]]'
chk "T6 no second add yet" '[ "$(grep -c "^add .*Fix Two" "$T/board.log")" = 1 ]'
# no answer: another pass runs no add with --not-twin
rm -f "$T/out/split-9.out"; rm -rf "$T/proc"/*  # the split run is over
python3 -I "$S" >>"$T/run.log" 2>&1
chk "T7 no answer, no re-file" '! grep -q -- "--not-twin" "$T/board.log"'
# answer given
echo "not-twin: different file" >"$T/answer"
python3 -I "$S" >>"$T/run.log" 2>&1
chk "T8 answer -> one add --not-twin" '[ "$(grep -c -- "--not-twin" "$T/board.log")" = 1 ]'
chk "T9 re-file uses kept title" 'grep -- "--not-twin" "$T/board.log" | grep -q "Fix Two (part of #9)"'
chk "T10 re-file passes twin number" 'grep -q -- "--not-twin #42" "$T/board.log"'
rm -f "$T/out/split-9.out"; rm -rf "$T/proc"/*  # the split run is over
python3 -I "$S" >>"$T/run.log" 2>&1
chk "T11 one more pass, no more add" '[ "$(grep -c -- "--not-twin" "$T/board.log")" = 1 ]'
# made-0 path (split_empty): every card refused as a twin
rm -f "$T/answer" "$T/sec.log" "$STATE_DIR/twin-refused.json"; rm -rf "$T/proc"/*
printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix Two\\", \\"body\\": \\"Plan: y\\"}]}\\n```"}' >"$T/out/split-9.out"
python3 -I "$S" >>"$T/run.log" 2>&1
K0=$(cat "$STATE_DIR/twin-refused.json" 2>/dev/null); SEC0=$(cat "$T/sec.log" 2>/dev/null)
chk "T12 made-0 item names the not-twin answer" '[[ $SEC0 == *"add-local p0"*"split made 0"*"starts with not-twin"* ]]'
chk "T13 made-0 item does not ask to run board" '[[ $SEC0 != *"tools/board"* && $SEC0 != *"drop it"* ]]'
chk "T14 made-0 card is kept" '[[ $K0 == *"Fix Two (part of #9)"* ]]'
# saved again: the row keeps its first "t" (48 h clock)
T0=$(( $(date +%s) - 3600 ))
rm -f "$STATE_DIR/split-empty.json"
sed -i 's/"t": *[0-9]*/"t": '"$T0"'/' "$STATE_DIR/twin-refused.json"
rm -rf "$T/proc"/*
printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix Two\\", \\"body\\": \\"Plan: y\\"}]}\\n```"}' >"$T/out/split-9.out"
python3 -I "$S" >>"$T/run.log" 2>&1
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix Two\\", \\"body\\": \\"Plan: y\\"}]}\\n```"}' >"$T/out/split-9.out"
python3 -I "$S" >>"$T/run.log" 2>&1
chk "T14a re-save keeps the old t" 'grep -q "\"t\": $T0" "$STATE_DIR/twin-refused.json"'
# other answer ("drop") drops the row, no re-file
rm -f "$T/out/split-9.out"; rm -rf "$T/proc"/*
echo '[{"head":"Fix Two","title":"Fix Two (part of #9)","twin":42,"body":"b","labs":[],"t":'"$(date +%s)"'}]' >"$STATE_DIR/twin-refused.json"
chk "T14b row kept before the drop answer" 'grep -q "Fix Two" "$STATE_DIR/twin-refused.json"'
rm -f "$T/out/split-9.out"; rm -rf "$T/proc"/*
echo "drop: not worth it" >"$T/answer"; N=$(grep -c -- "--not-twin" "$T/board.log")
python3 -I "$S" >>"$T/run.log" 2>&1
chk "T15 drop answer removes the row" '! grep -q "Fix Two" "$STATE_DIR/twin-refused.json"'
chk "T16 drop answer files nothing" '[ "$(grep -c -- "--not-twin" "$T/board.log")" = "$N" ]'
# old row (t=1, no answer) drops after 48 h
rm -f "$T/answer"
echo '[{"head":"x","title":"Old","twin":1,"body":"b","labs":[],"t":1}]' >"$STATE_DIR/twin-refused.json"
python3 -I "$S" >>"$T/run.log" 2>&1
chk "T17 row older than 48 h dropped" '! grep -q Old "$STATE_DIR/twin-refused.json"'
# #3719: two rows under one head (twins #11, #12); the answer names twins
two() { rm -rf "$T/proc"/*; : >"$T/board.log"
  echo '[{"head":"H","title":"A (part of #9)","twin":11,"body":"b","labs":[],"t":'"$(date +%s)"'},{"head":"H","title":"B (part of #9)","twin":12,"body":"b","labs":[],"t":'"$(date +%s)"'}]' >"$STATE_DIR/twin-refused.json"
  echo "$1" >"$T/answer"; python3 -I "$S" >>"$T/run.log" 2>&1; }
two "not-twin #11"
chk "N1 named twin: one add --not-twin #11" '[ "$(grep -c -- "--not-twin" "$T/board.log")" = 1 ] && grep -q -- "--not-twin #11" "$T/board.log"'
chk "N1b no add for #12" '! grep -q -- "--not-twin #12" "$T/board.log"'
chk "N1c #12 row left the state file" '! grep -q "\"twin\": 12" "$STATE_DIR/twin-refused.json"'
two "not-twin #11, #12"
chk "N2 both named: two adds" '[ "$(grep -c -- "--not-twin" "$T/board.log")" = 2 ]'
two "not-twin"
chk "N3 bare not-twin: two adds" '[ "$(grep -c -- "--not-twin" "$T/board.log")" = 2 ]'
# #3766: kept twins as strings ('11', '12') and one int twin
str2() { rm -rf "$T/proc"/*; : >"$T/board.log"
  echo '[{"head":"H","title":"A (part of #9)","twin":"11","body":"b","labs":[],"t":'"$(date +%s)"'},{"head":"H","title":"B (part of #9)","twin":"12","body":"b","labs":[],"t":'"$(date +%s)"'}]' >"$STATE_DIR/twin-refused.json"
  echo "$1" >"$T/answer"; python3 -I "$S" >>"$T/run.log" 2>&1; }
str2 "not-twin #11"
chk "S1 string twin named: one add #11" '[ "$(grep -c -- "--not-twin" "$T/board.log")" = 1 ] && grep -q -- "--not-twin #11" "$T/board.log"'
chk "S1b string twin #12 dropped" '! grep -q -- "--not-twin #12" "$T/board.log" && ! grep -q "\"12\"" "$STATE_DIR/twin-refused.json"'
str2 "not-twin #11, #12"
chk "S2 both string twins named: two adds" '[ "$(grep -c -- "--not-twin" "$T/board.log")" = 2 ]'
str2 "not-twin"
chk "S3 bare not-twin: two string rows re-filed" '[ "$(grep -c -- "--not-twin" "$T/board.log")" = 2 ]'
rm -rf "$T/proc"/*; : >"$T/board.log"
echo '[{"head":"H","title":"A (part of #9)","twin":"x","body":"b","labs":[],"t":'"$(date +%s)"'}]' >"$STATE_DIR/twin-refused.json"
echo "not-twin #11" >"$T/answer"; python3 -I "$S" >>"$T/run.log" 2>&1
chk "S4 non-number twin: old drop path" '! grep -q -- "--not-twin" "$T/board.log" && grep -q "twin: drop A (part of #9) (not-twin names" "$T/run.log"'
rm -rf "$T/proc"/*; : >"$T/board.log"
echo '[{"head":"H","title":"A (part of #9)","twin":11,"body":"b","labs":[],"t":'"$(date +%s)"'}]' >"$STATE_DIR/twin-refused.json"
echo "not-twin #11" >"$T/answer"; python3 -I "$S" >>"$T/run.log" 2>&1
chk "S5 int twin named: one add" '[ "$(grep -c -- "--not-twin #11" "$T/board.log")" = 1 ]'
rm -f "$T/answer"
# #3792: two heads keep the same draft title; one pass files it once
now=$(date +%s)
rm -rf "$T/proc"/*; : >"$T/board.log"
echo '[{"head":"H1","title":"A (part of #9)","twin":11,"body":"b","labs":[],"t":'"$now"'},{"head":"H2","title":"2: A (part of #9)","twin":11,"body":"b","labs":[],"t":'"$now"'}]' >"$STATE_DIR/twin-refused.json"
echo "not-twin" >"$T/answer"; python3 -I "$S" >>"$T/run.log" 2>&1
chk "D1 same title, two heads: one add" '[ "$(grep -c -- "--not-twin" "$T/board.log")" = 1 ]'
# an open board card has the title ('N: ' counter ignored): no add
rm -rf "$T/proc"/*; : >"$T/board.log"; cp "$T/cards.json" "$T/cards.bak"
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]},{"number":55,"title":"3: A (part of #9)","status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":[]}]' >"$T/cards.json"
echo '[{"head":"H1","title":"A (part of #9)","twin":11,"body":"b","labs":[],"t":'"$now"'}]' >"$STATE_DIR/twin-refused.json"
python3 -I "$S" >>"$T/run.log" 2>&1; cp "$T/cards.bak" "$T/cards.json"
chk "D2 open card has the title: no add" '! grep -q -- "--not-twin" "$T/board.log"'
chk "D2b log names the open card" 'grep -q "twin: re-file A (part of #9) skipped: open #55" "$T/run.log"'
rm -f "$T/answer"
# twin_save + split_refused: title already kept under another head
rm -rf "$T/proc"/* "$STATE_DIR/split-empty.json"; : >"$T/sec.log"
echo '[{"head":"OTHER","title":"Fix Two (part of #9)","twin":42,"body":"b","labs":[],"t":'"$now"'}]' >"$STATE_DIR/twin-refused.json"
printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix One\\", \\"body\\": \\"Plan: x\\"}, {\\"title\\": \\"Fix Two\\", \\"body\\": \\"Plan: y\\"}]}\\n```"}' >"$T/out/split-9.out"
python3 -I "$S" >>"$T/run.log" 2>&1
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix One\\", \\"body\\": \\"Plan: x\\"}, {\\"title\\": \\"Fix Two\\", \\"body\\": \\"Plan: y\\"}]}\\n```"}' >"$T/out/split-9.out"
python3 -I "$S" >>"$T/run.log" 2>&1
chk "D3 one row for the kept title" '[ "$(grep -o "Fix Two (part of #9)" "$STATE_DIR/twin-refused.json" | wc -l)" = 1 ]'
chk "D4 no second p0 item for a kept title" '! grep -q "add-local p0.*refused: Fix Two" "$T/sec.log"'
chk "D4b log says why" 'grep -q "refused twins already kept; no second p0 item" "$T/run.log"'
# made-0 (split_empty -> twin_save): kept title under another head
rm -rf "$T/proc"/* "$STATE_DIR/split-empty.json"
echo '[{"head":"OTHER","title":"Fix Two (part of #9)","twin":42,"body":"b","labs":[],"t":'"$now"'}]' >"$STATE_DIR/twin-refused.json"
printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
for i in 1 2; do
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix Two\\", \\"body\\": \\"Plan: y\\"}]}\\n```"}' >"$T/out/split-9.out"
python3 -I "$S" >>"$T/run.log" 2>&1; done
chk "D3b twin_save keeps one row per title" '[ "$(grep -o "Fix Two (part of #9)" "$STATE_DIR/twin-refused.json" | wc -l)" = 1 ] && grep -q "\"head\": \"OTHER\"" "$STATE_DIR/twin-refused.json" && grep -q "split made 0" "$T/sec.log"'
echo "passed $P failed $F"; [ "$F" = 0 ]
