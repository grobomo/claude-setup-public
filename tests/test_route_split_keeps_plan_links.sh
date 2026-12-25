#!/bin/bash
# Offline test for #2866: a split card body keeps the links the newest Plan
# holds; other links, and look-alikes with a longer tail, are removed.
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
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: see [doc](https://example.org/keep/me). Card A: Fix Foo\n' >"$T/card.txt"
rm -rf "$T/proc"/*; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >/dev/null 2>&1
split_with() {
  rm -rf "$T/proc"/*; : >"$T/board.log"; rm -f "$STATE_DIR/split-empty.json"
  printf '{"result":"```json\\n{\\"cards\\": [%s]}\\n```"}' "$1" >"$T/out/split-9.out"
  python3 -I "$S" >"$T/run.log" 2>&1; python3 -I "$S" >>"$T/run.log" 2>&1
  OUT=$(cat "$T/board.log" 2>/dev/null)
}
split_with '{\"title\": \"Other\", \"body\": \"see https://example.org/keep/me and https://example.org/other and (https://example.org/keep/me) and https://example.org/keep/me/more\"}'
chk "K1 Plan link kept" '[[ $OUT == *"see https://example.org/keep/me and"* ]]'
chk "K2 Plan link in parens kept" '[[ $OUT == *"(https://example.org/keep/me) and"* ]]'
chk "K3 other link removed" '[[ $OUT != *example.org/other* && $OUT == *"[link removed] and"* ]]'
chk "K4 look-alike with longer tail removed" '[[ $OUT != *keep/me/more* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
