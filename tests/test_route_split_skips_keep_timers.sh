#!/bin/bash
# Offline test for #2624: a split card that folds a timer which
# timers.tsv marks keep is never filed; other timers still are.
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
printf 'claude-merge-sweep.timer\tkeep\tmerger\nclaude-other.timer\tfold\tx\n' >"$T/timers.tsv"
export ROUTE_TIMERS_TSV=$T/timers.tsv
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: one\n' >"$T/card.txt"
printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >/dev/null 2>&1
rm -rf "$T/proc"/*
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"fold claude-merge-sweep\\", \\"body\\": \\"Plan: a\\"}, {\\"title\\": \\"fold claude-merge-sweep.timer\\", \\"body\\": \\"Plan: b\\"}, {\\"title\\": \\"fold claude-other\\", \\"body\\": \\"Plan: c\\"}]}\\n```"}' >"$T/out/split-9.out"
python3 -I "$S" >/dev/null 2>&1; python3 -I "$S" >/dev/null 2>&1
OUT=$(cat "$T/board.log" 2>/dev/null)
chk "T1 keep timer not filed" '[[ $OUT != *merge-sweep* ]]'
chk "T2 other timer filed" '[[ $OUT == *"fold claude-other"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
