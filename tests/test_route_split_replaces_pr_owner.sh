#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline test for #4302 (dl-eafc5f48, after #4228):
# a split item's replaces_pr is honoured only for an
# open PR of the card being split; else the overlap
# check stays and the PR is never closed. An empty
# PUBLIC_REPO closes nothing.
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
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: one\n' >"$T/card.txt"
rm -rf "$T/proc"/*; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >/dev/null 2>&1
sh_ board 'echo "#77"'
sh_ prclose 'echo "$@" >>"'$T'/closed.log"'
export ROUTE_PRCLOSE_CMD=$T/bin/prclose BOARD_CONFIG=$T/board.env
chmod +x "$T"/bin/*
go() {  # go ITEMS PRS REPO
  echo "PUBLIC_REPO=$3" >"$T/board.env"; : >"$T/closed.log"
  echo "$2" >"$T/prfiles.json"
  rm -rf "$T/proc"/*; rm -f "$STATE_DIR/split-empty.json"
  printf '{"result":"```json\\n{\\"cards\\": [%s]}\\n```"}' "$1" >"$T/out/split-9.out"
  python3 -I "$S" >"$T/run.log" 2>&1; python3 -I "$S" >>"$T/run.log" 2>&1
  OUT=$(cat "$T/run.log"); export OUT
}
A='{\"title\": \"Part A\", \"replaces_pr\": 55, \"body\": \"Plan: edit tools/busy-a\"}'
mk() { echo '[{"number":55,"title":"'"$1"'","files":[{"path":"tools/busy-a"}]}]'; }
go "$A" "$(mk '#12 other card')" o/r
chk "O1 unrelated PR: A waits on it (#4444)" '[[ $OUT == *"filed after PR 55: Part A"* && $OUT == *"replaces_pr 55 is no open PR of #9"* ]]'
chk "O2 unrelated PR not closed" '[[ ! -s "$T/closed.log" ]]'
go "$A" "$(mk '#90 starts with 9')" o/r
chk "O3 #90 is not #9" '[[ $OUT == *"filed after PR 55: Part A"* && ! -s "$T/closed.log" ]]'
go "$A" "$(mk '#9 own work')" o/r
chk "O4 own PR (#9 lead) closed" '[[ $OUT == *"add Part A"* && $(cat "$T/closed.log") == "55 -R o/r "* ]]'
go "$A" "$(mk 'Fix x (part of #9)')" o/r
chk "O5 own PR (part of #9) closed" '[[ $OUT == *"add Part A"* && $(grep -c "^55 " "$T/closed.log") == 1 ]]'
go "$A" "$(mk '#9 own work')" ""
chk "O6 empty PUBLIC_REPO closes nothing" '[[ $OUT == *"add Part A"* && $OUT == *"PR 55 not closed"* && ! -s "$T/closed.log" ]]'
go "$A" '[]' o/r
chk "O7 PR not open: warned, not closed" '[[ $OUT == *"no open PR of #9"* && ! -s "$T/closed.log" ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
