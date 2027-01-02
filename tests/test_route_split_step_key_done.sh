#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC1090,SC2154  # eval strings, sourced setup
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline test for dl-c597aa31 (#3761, part of #1728): a split run that
# ends with 'Step key done: KEY (SHA or #N)' for its own step key makes
# the router run 'delegate --done KEY' once and store no empty split.
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed -n '/^P=0/,/^export ROUTE_CARDBODY_CMD/p' "$D/tests/test_route_split_backoff.sh" >"$T/setup.sh"
. "$T/setup.sh"
echo "[]" >"$T/prfiles.json"; mkdir -p "$T/xdg/claude-setup" "$T/planner"
export PAIN_CMD=true  # #4681: its empty splits now raise pain (not tested here)
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude3; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
sh_ delegate 'echo "$*" >>"$RT/delegate.log"'
chmod +x "$T"/bin/*
export ROUTE_DELEGATE_CMD=$T/bin/delegate P0_STEP_CLAIMS=$T/planner/claims.jsonl
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: x\n' >"$T/card.txt"
split_with() {  # $1 result text (JSON-escaped)
  rm -rf "$T/proc"/*; rm -f "$T/delegate.log"; printf '{"x":1}' >"$STATE_DIR/split-empty.json"
  printf "{\"card\":9,\"when\":%s}" "$(date +%s)" >"$STATE_DIR/P0"
  echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
  printf '{"worker":"%s","key":"dl-0123abcd","t":%s}\n' "${CW:-claude2}" "$(date +%s)" >"$T/planner/claims.jsonl"
  rm -f "$T/run.log"; python3 -I "$S" >"$T/run.log" 2>&1
  printf '{"result":"%s"}' "$1" >"$T/out/split-9.out"
  python3 -I "$S" >>"$T/run.log" 2>&1
  OUT=$(cat "$T/run.log"); CALLS=$(cat "$T/delegate.log" 2>/dev/null)
}
EMPTY='```json\n{\"cards\": []}\n```'
split_with "Main has it.\nStep key done: dl-0123abcd (272a4a211)\n$EMPTY"
chk "D1 own key done: delegate --done once" '[ "$CALLS" = "--done dl-0123abcd" ]'
chk "D2 split-empty.json unchanged" '[ "$(cat "$STATE_DIR/split-empty.json")" = "{\"x\":1}" ]'
split_with "Nothing to do.\n$EMPTY"
chk "D3 no line: delegate not called" '[ -z "$CALLS" ]'
chk "D4 no line: empty split stored" '[ "$(cat "$STATE_DIR/split-empty.json")" != "{\"x\":1}" ]'
split_with "Step key done: dl-99999999 (#12)\n$EMPTY"
chk "D5 other key: nothing called" '[ -z "$CALLS" ]'
chk "D6 other key: empty split stored" '[ "$(cat "$STATE_DIR/split-empty.json")" != "{\"x\":1}" ]'
CW=claude3 split_with "Step key done: dl-0123abcd (272a4a211)\n$EMPTY"
chk "D8 key claimed by another worker: nothing called" '[ -z "$CALLS" ]'
ONE='```json\n{\"cards\": [{\"title\": \"fold it\", \"body\": \"Plan: a\"}]}\n```'
split_with "Filed one.\n$ONE\nStep key done: dl-0123abcd (272a4a211)"
chk "D9 1 card + done line: key closed once" '[ "$CALLS" = "--done dl-0123abcd" ]'
split_with "Step key done: dl-99999999 (#12)\n$ONE"
chk "D10 1 card + other key: nothing closed" '[ -z "$CALLS" ]'
grep -q "Step key done: {key} (SHA or #N)" "$D/tools/route-start"; R=$?
chk "D7 both route-start lines ask for it" '[ $R = 0 ] && [ "$(grep -c "Step key done: {key}" "$D/tools/route-start")" = 2 ]'
echo "passed $P failed $F"; [ "$F" = 0 ]
