#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline test for #4444: a split item that overlaps
# an open PR M is filed with an "After: PR M" line
# (unblock-cards holds it until M ends), not skipped.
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
sh_ board 'printf "%s\n" "$@" >>"'$T'/board.log"; echo "#77"'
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
go() { : >"$T/closed.log"; : >"$T/board.log"; echo "$2" >"$T/prfiles.json"
  split_with "$1"; OUT=$(cat "$T/sec.log" "$T/run.log" 2>/dev/null); export OUT; }
A='{\"title\": \"Part A\", \"body\": \"Plan: edit tools/busy-a\\nWhy: planner draft dl-k1\"}'
F2='{\"title\": \"Part F\", \"body\": \"Plan: edit tools/free-f\"}'
R='{\"title\": \"Part R\", \"replaces_pr\": 55, \"body\": \"Plan: edit tools/busy-r\"}'
PR66='{"number":66,"files":[{"path":"tools/busy-a"}]}'
PR67='{"number":67,"files":[{"path":"tools/busy-a"}]}'
go "$A, $F2" "[$PR66, $PR67]"
chk "A1 overlap item filed, not skipped" '[[ $OUT == *"filed after PR 66, 67: Part A"*"[draft dl-k1]"* && $OUT != *skipped* ]]'
chk "A2 body has one After line per PR" '[[ $(grep -cx "After: PR 6[67]" "$T/board.log") == 2 ]]'
chk "A3 free item has no After line" '[[ $(grep -c "^After:" "$T/board.log") == 2 ]] && grep -qx "Part F (part of #9)" "$T/board.log"'
chk "A4 After lines sit in Part A body" '[[ $(grep -A6 -x "Part A (part of #9)" "$T/board.log") == *"After: PR 66"* ]]'
go "$A" "[$PR66]"
chk "A5 only item overlaps: filed, no empty item" '[[ $OUT == *"add Part A"* && $OUT != *"split found nothing"* && $OUT != *"made 0 of"* ]]'
go "$R, $A" '[{"number":55,"title":"#9 old","files":[{"path":"tools/busy-r"}]},'"$PR66]"
chk "A6 replaced PR 55 closed: every item has a card" '[[ $(grep -c "^55 " "$T/closed.log") == 1 && $OUT == *"add Part A"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
