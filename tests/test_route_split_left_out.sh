#!/bin/bash
# Offline test for #3569: a numbered Plan item ("N. Card KEY: TITLE")
# the split run left out is logged and named in a p0 item.
# shellcheck disable=SC2016,SC2034,SC1090,SC2154  # eval strings, sourced setup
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
chmod +x "$T"/bin/*
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
plan() { printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: x\n%b' "$1" >"$T/card.txt"; }
THREE='1. Card A: Fix Foo\nl\n2. Card B: Fix Bar\nl\n3. Card C: Fix Baz\nl\n'
plan "$THREE"
rm -rf "$T/proc"/*; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >/dev/null 2>&1
rm -rf "$T/proc"/*
sh_ board 'echo "#77"'
chmod +x "$T"/bin/*
split_with() {
  rm -rf "$T/proc"/*; : >"$T/sec.log"; rm -f "$STATE_DIR/split-empty.json"
  printf '{"result":"```json\\n{\\"cards\\": [%s]}\\n```"}' "$1" >"$T/out/split-9.out"
  python3 -I "$S" >"$T/run.log" 2>&1; python3 -I "$S" >>"$T/run.log" 2>&1
  OUT=$(cat "$T/sec.log" 2>/dev/null); LOG=$(cat "$T/run.log")
}
card() { printf '{\\"title\\": \\"%s\\", \\"body\\": \\"Plan: x\\"}' "$1"; }
split_with "$(card 'Fix Foo'),$(card 'Fix Bar')"
chk "L1 log names missing key C" '[[ $LOG == *"split #9: plan item C left out by the split run"* ]]'
chk "L2 no line for A or B" '[[ $LOG != *"plan item A left"* && $LOG != *"plan item B left"* ]]'
chk "L3 secretary item names key C" '[[ $OUT == *"add-local p0"*"left out plan item C"* ]]'
plan '1. Card A: Fix Foo\nl\n2. Card B: Fix Bar\nl\n'
split_with "$(card 'Fix Foo'),$(card 'Fix Bar')"
chk "L4 2 of 2: no left-out line" '[[ $LOG != *"left out"* && $OUT != *"left out"* ]]'
plan "$THREE"
echo '[{"number":55,"files":[{"path":"tools/busy-tool"}]}]' >"$T/prfiles.json"
C3=$(printf '{\\"title\\": \\"Fix Baz\\", \\"body\\": \\"Plan: edit tools/busy-tool\\"}')
split_with "$C3,$(card 'Fix Foo'),$(card 'Fix Bar')"
chk "L5 overlap-dropped key: no left-out line" '[[ $LOG == *"overlap with an open PR"* && $LOG != *"left out"* ]]'
export ROUTE_CARD_CAP=99  # the cases above used up the hour
# #4687: the planner writes "N. KEY: TITLE" (no "Card"); same checks
plan '1. dl-a: Fix Foo\nl\n2. dl-b: Fix Bar\nl\n3. dl-c: Fix Baz\nl\n'
split_with "$(card 'Fix Foo'),$(card 'Fix Bar')"
chk "L6 no-Card form: log names missing key" '[[ $LOG == *"plan item dl-c left out by the split run"* && $LOG != *"item dl-a left"* ]]'
chk "L7 no-Card form: p0 item names key" '[[ $OUT == *"add-local p0"*"left out plan item dl-c"* ]]'
chk "L8 not-filed line in the work log" '[[ $LOG == *"plan item dl-c not filed"* ]]'
# #4790: every item ends as filed #N or "not filed: REASON" in the log
chk "O1 filed items: filed #N line" '[[ $LOG == *"plan item dl-a filed #77"* && $LOG == *"plan item dl-b filed #77"* ]]'
chk "O2 left-out item: reason" '[[ $LOG == *"plan item dl-c not filed: left out by the split run"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
