#!/bin/bash
# Offline test for #3000: a card made but not on the board is adopted and counted as made.
# shellcheck disable=SC2016,SC2034,SC1090,SC2154  # eval strings, sourced setup
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed -n '/^P=0/,/^export ROUTE_CARDBODY_CMD/p' "$D/tests/test_route_split_backoff.sh" >"$T/setup.sh"
# shellcheck disable=SC1091
. "$T/setup.sh"
echo "[]" >"$T/prfiles.json"; echo "x" >"$T/card.txt"; mkdir -p "$T/xdg/claude-setup"
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude3; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
# fake board: add makes #77 but fails rc=3; adopt works
sh_ board 'echo "$*" >>"'"$T"'/board.log"; if [ "$1" = add ]; then echo "#77 made but not on the board" >&2; exit 3; fi'
chmod +x "$T"/bin/*
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: one\n' >"$T/card.txt"
rm -rf "$T/proc"/*; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >/dev/null 2>&1
rm -rf "$T/proc"/*
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix Foo\\", \\"body\\": \\"Plan: x\\"}]}\\n```"}' >"$T/out/split-9.out"
python3 -I "$S" >/dev/null 2>&1; python3 -I "$S" >/dev/null 2>&1
OUT=$(cat "$T/sec.log" 2>/dev/null)
chk "T1 adopt ran once for #77" '[[ $(grep -c "^adopt 77$" "$T/board.log") == 1 ]]'
chk "T2 journal records #77 as made" 'grep -q "split: #9 .*#77" "$STATE_DIR/claude-work.log"'
chk "T3 no found-nothing item" '[[ $OUT != *"split found nothing"* ]]'
# twin case: the board refuses the add as a twin; no adopt, no card made
sh_ board 'echo "$*" >>"'"$T"'/board2.log"; if [ "$1" = add ]; then echo "#5 looks like a twin" >&2; exit 3; fi'
chmod +x "$T"/bin/*
echo '[{"number":10,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
printf 'Card #10: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: two\n' >"$T/card.txt"
rm -rf "$T/proc"/*; printf '{"card":10,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
: >"$T/sec.log"
python3 -I "$S" >/dev/null 2>&1
rm -rf "$T/proc"/*
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix Bar\\", \\"body\\": \\"Plan: y\\"}]}\\n```"}' >"$T/out/split-10.out"
python3 -I "$S" >/dev/null 2>&1; python3 -I "$S" >/dev/null 2>&1
OUT2=$(cat "$T/sec.log" 2>/dev/null)
chk "T4 twin refused: add tried, no adopt" 'grep -q "^add " "$T/board2.log" && ! grep -q "^adopt" "$T/board2.log"'
chk "T5 twin refused: item names the twin" '[[ $OUT2 == *"split made 0 of"*"twin of #5"* ]]'
chk "T6 twin refused: no card counted made" '! grep -q "split: #10 " "$STATE_DIR/claude-work.log"'
echo "passed $P failed $F"; [ "$F" = 0 ]
