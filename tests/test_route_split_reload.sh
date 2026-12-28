#!/bin/bash
# Offline test for #3729 (part of #1728): a router pass whose split
# files a card loads the board again before assign, so an idle
# p0-standby worker gets the new card in the same pass; no filed card
# means one cards-json call; a failed reload keeps the first list.
# shellcheck disable=SC2016,SC2034,SC1090,SC2154  # eval strings, sourced setup
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed -n '/^P=0/,/^export ROUTE_CARDBODY_CMD/p' "$D/tests/test_route_split_backoff.sh" >"$T/setup.sh"
# shellcheck disable=SC1091
. "$T/setup.sh"
echo "[]" >"$T/prfiles.json"; mkdir -p "$T/xdg/claude-setup"
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude3; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
echo '[]' >"$T/labelled.json"
sh_ labelled 'cat "$RT/labelled.json"'
export ROUTE_LABELLED_CMD=$T/bin/labelled
# stub cards: counts calls; from call 2 it also lists #80 (p0-of-1728);
# with $RT/fail2 the second call fails
sh_ cards 'n=$(( $(cat "$RT/calls" 2>/dev/null || echo 0) + 1 )); echo $n >"$RT/calls"
[ "$n" -ge 2 ] && [ -f "$RT/fail2" ] && { echo boom >&2; exit 1; }
if [ "$n" -ge 2 ] && [ -f "$RT/new" ]; then
python3 -I -c "import json,sys;c=json.load(open(sys.argv[1]));c.append({\"number\":80,\"status\":\"Queued\",\"prio\":0,\"pin\":False,\"state\":\"OPEN\",\"labels\":[\"p0-of-1728\"],\"title\":\"Fix Aaa (part of #1728)\"});print(json.dumps(c))" "$RT/cards.json"
else cat "$RT/cards.json"; fi'
sh_ board 'echo "$*" >>"$RT/board.log"; [ "$1" = add ] && echo "#80"; exit 0'
chmod +x "$T"/bin/*
ITEMS='{"result":"```json\n{\"cards\": [{\"title\": \"Fix Aaa\", \"body\": \"Plan: x\"}]}\n```"}'
start_split() {  # P0 #1728, its split run started (pass 1), then ended
  rm -f "$T/routes.db" "$T/board.log" "$T/log" "$T/calls" "$T/new" "$T/fail2"
  rm -rf "$T/proc"/* "${STATE_DIR:?}"/* "$T/out"/*
  echo '[{"number":1728,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
  printf 'Card #1728: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: one\n' >"$T/card.txt"
  printf '{"card":1728,"when":1000}' >"$STATE_DIR/P0"
  echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
  python3 -I "$S" >/dev/null 2>&1
  rm -rf "$T/proc"/* "$T/calls" "$T/log"
  touch "$T/new"
}
# case 1: the split files #80; the same pass starts it on a worker
start_split
printf '%s' "$ITEMS" >"$T/out/split-1728.out"
OUT=$(python3 -I "$S" 2>&1)
chk "T1 split filed the card" 'grep -q "^add Queued Fix Aaa (part of #1728)" "$T/board.log"'
chk "T2 two cards-json calls" '[[ $(cat "$T/calls") == 2 ]]'
chk "T3 same pass starts #80 on a worker" 'grep -Eq "^start claude[23] #?80( |$)" "$T/log"'
# case 2: no split output, nothing filed: exactly one cards-json call
start_split
rm -f "$T/new"
OUT=$(python3 -I "$S" 2>&1)
chk "T4 nothing filed" '! grep -q "^add " "$T/board.log" 2>/dev/null'
chk "T5 one cards-json call" '[[ $(cat "$T/calls") == 1 ]]'
# case 3: the reload fails: one line, assign uses the first list
start_split
printf '%s' "$ITEMS" >"$T/out/split-1728.out"
touch "$T/fail2"
OUT=$(python3 -I "$S" 2>&1)
chk "T6 one failed-reload line" '[[ $(grep -c "cards reload after split (1 filed) failed" <<<"$OUT") == 1 ]]'
chk "T7 assign ran from the first list (no #80 start)" '! grep -Eq "^start claude[23] #?80( |$)" "$T/log" 2>/dev/null && [[ $OUT != *"Traceback"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
