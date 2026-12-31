#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline test for #4228: a split item with replaces_pr
# is not blocked by that PR; another PR still blocks;
# the replaced PR is closed after every item is filed.
# shellcheck disable=SC2016,SC2034,SC1090,SC2154  # eval strings, sourced setup
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed -n '/^P=0/,/^export ROUTE_CARDBODY_CMD/p' "$D/tests/test_route_split_backoff.sh" >"$T/setup.sh"
. "$T/setup.sh"
echo "[]" >"$T/prfiles.json"; echo "x" >"$T/card.txt"; mkdir -p "$T/xdg/claude-setup"
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude3; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
# fake board: refuses as a twin, rc=3
chmod +x "$T"/bin/*
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: one\n' >"$T/card.txt"
rm -rf "$T/proc"/*; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >/dev/null 2>&1
rm -rf "$T/proc"/*
sh_ board 'echo "#77"'
sh_ prclose 'echo "$@" >>"'$T'/closed.log"'
export ROUTE_PRCLOSE_CMD=$T/bin/prclose BOARD_CONFIG=$T/board.env
echo "PUBLIC_REPO=o/r" >"$T/board.env"
chmod +x "$T"/bin/*
split_with() {
  rm -rf "$T/proc"/*; : >"$T/sec.log"; rm -f "$STATE_DIR/split-empty.json"
  printf '{"result":"```json\\n{\\"cards\\": [%s]}\\n```"}' "$1" >"$T/out/split-9.out"
  python3 -I "$S" >"$T/run.log" 2>&1; python3 -I "$S" >>"$T/run.log" 2>&1
  OUT=$(cat "$T/sec.log" 2>/dev/null)
}
A='{\"title\": \"Part A\", \"replaces_pr\": 55, \"body\": \"Plan: edit tools/busy-a\\nWhy: planner draft dl-k1\"}'
B='{\"title\": \"Part B\", \"replaces_pr\": 55, \"body\": \"Plan: edit tools/busy-b\"}'
C='{\"title\": \"Part C\", \"body\": \"Plan: edit tools/busy-c\\nWhy: planner draft dl-k2\"}'
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
go() { : >"$T/closed.log"; echo "$2" >"$T/prfiles.json"; split_with "$1"; OUT=$(cat "$T/sec.log" "$T/run.log" 2>/dev/null); export OUT; }
PR55='[{"number":55,"title":"#9 old work","files":[{"path":"tools/busy-a"},{"path":"tools/busy-b"}]}]'
go "$A, $B" "$PR55"
chk "R1 both items file despite PR 55" '[[ $OUT == *"add Part A"* && $OUT == *"add Part B"* && $OUT != *skipped* ]]'
chk "R2 PR 55 closed once" '[[ $(grep -c "^55 " "$T/closed.log") == 1 ]]'
go "$C" '[{"number":66,"files":[{"path":"tools/busy-c"}]}]'
chk "R3 other PR: C waits, key in line" '[[ $OUT == *"filed after PR 66: Part C"*"[draft dl-k2]"* ]]'
go "$A, $C" '[{"number":55,"title":"#9 old","files":[{"path":"tools/busy-a"}]},{"number":66,"files":[{"path":"tools/busy-c"}]}]'
chk "R4 C waits on PR 66, A filed" '[[ $OUT == *"add Part A"* && $OUT == *"filed after PR 66: Part C"* ]]'
chk "R5 every item has a card: 55 closed (#4444)" '[[ $(grep -c "^55 " "$T/closed.log") == 1 ]]'
X1='{\"title\": \"X1\", \"body\": \"Plan: x1\"}'
X2='{\"title\": \"X2\", \"body\": \"Plan: x2\"}'
X3='{\"title\": \"X3\", \"body\": \"Plan: x3\"}'
python3 -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("DELETE FROM splits WHERE made>0"); c.commit()' "$ROUTE_DB"  # #4444: cap 3 of 5
ROUTE_CARD_CAP=3 go "$A, $X1, $X2, $X3, $B" "$PR55"
chk "R6 cap cut the list: PR 55 not closed" '[[ $OUT == *"add X2"* && $OUT != *"add X3"* && ! -s "$T/closed.log" ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
