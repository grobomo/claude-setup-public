#!/bin/bash
# Offline test for #2800: a split card whose title is a "Card X:" in the
# newest Plan gets that Plan text word for word + Evidence; else the
# split body is kept.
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
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: one\nCard A: Fix Foo\nline two of A\nline three of A\nCard B: Fix Bar\nline of B\nMy next steps: go\nEvidence:\n- #11\nSources:\n- #12\n' >"$T/card.txt"
rm -rf "$T/proc"/*; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >/dev/null 2>&1
split_with() {
  rm -rf "$T/proc"/*; : >"$T/board.log"; rm -f "$STATE_DIR/split-empty.json"
  printf '{"result":"```json\\n{\\"cards\\": [%s]}\\n```"}' "$1" >"$T/out/split-9.out"
  python3 -I "$S" >"$T/run.log" 2>&1; python3 -I "$S" >>"$T/run.log" 2>&1
  OUT=$(cat "$T/board.log" 2>/dev/null)
}
split_with '{\"title\": \"Fix Foo\", \"body\": \"short\"}'
chk "V1 Plan card lines unchanged" '[[ $OUT == *"Plan: Card A: Fix Foo
line two of A
line three of A"* ]]'
chk "V2 Evidence and Sources added" '[[ $OUT == *"Evidence:
- #11
Sources:
- #12"* ]]'
chk "V3 shortened body dropped" '[[ $OUT != *short* && $OUT != *"line of B"* ]]'
split_with '{\"title\": \"Other\", \"body\": \"my own body\"}'
chk "V4 title not in Plan keeps split body" '[[ $OUT == *"Plan: my own body"* && $OUT != *Evidence* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
