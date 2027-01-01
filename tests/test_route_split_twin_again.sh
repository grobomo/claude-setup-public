#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline test for #4764: a draft the board refused as a twin is refused
# again by the next split while the twin is open (no board add, one p0 item);
# filed once the twin is closed.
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
sh_ board 'echo "$*" >>"$RT/board.log"; echo "#777"'
sh_ secretary 'echo "$*" >>"$RT/sec.log"; exit 0'
chmod +x "$T"/bin/*
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: one\n' >"$T/card.txt"
run_split() {  # $1 = state of card 42
  echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]},
{"number":42,"status":"Queued","prio":0,"pin":false,"state":"'"$1"'","title":"Same thing","labels":[]}]' >"$T/cards.json"
  rm -f "$T/board.log" "$T/sec.log" "$STATE_DIR/split-empty.json" "$T/routes.db"; rm -rf "$T/proc"/*
  printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
  echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
  python3 -I "$S" >>"$T/run.log" 2>&1; rm -rf "$T/proc"/*
  printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix Foo (assign-of-3)\\", \\"body\\": \\"Plan: x\\"}]}\\n```"}' >"$T/out/split-9.out"
  python3 -I "$S" >>"$T/run.log" 2>&1; python3 -I "$S" >>"$T/run.log" 2>&1
}
# a row from an earlier refusal (other head), title with a different tag
row() { printf '[{"head":"OLD","title":"Fix Foo (part of #8)","twin":"42","body":"Plan: x","labs":["--label","worker-ok"],"t":%s}]' "$(date +%s)" >"$STATE_DIR/twin-refused.json"; }
row; run_split OPEN
chk "T1 open twin: board add not called" '! grep -q "^add" "$T/board.log" 2>/dev/null'
# shellcheck disable=SC2034
OUT=$(cat "$T/sec.log" 2>/dev/null)  # shown by chk on failure
chk "T2 open twin: no new p0 item" '! grep -q "^add-local.*refused as twin" "$T/sec.log" 2>/dev/null'
chk "T3 row kept" 'grep -q "Fix Foo" "$STATE_DIR/twin-refused.json"'
row; run_split CLOSED
chk "T4 closed twin: card filed" 'grep -q "^add Queued Fix Foo" "$T/board.log"'

echo "passed $P failed $F"; [ "$F" = 0 ]
