#!/bin/bash
# Offline test for #3727 (part of #1728): a split pass killed after its
# first board add keeps its output and leaves the splits row open, so
# the next pass files only the item left; a p0-of-N / assign-of-N issue
# with no board item is adopted once.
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
# stub board: add N files card #(70+N) on the board; with $RT/hang,
# the second add hangs (the pass is killed there)
sh_ board 'echo "$*" >>"$RT/board.log"
[ "$1" = add ] || exit 0
n=$(grep -c "^add " "$RT/board.log"); [ "$n" = 2 ] && [ -f "$RT/hang" ] && { rm -f "$RT/hang"; exec sleep 20; }
python3 -I -c "import json,sys;p=sys.argv[1];c=json.load(open(p));c.append({\"number\":70+int(sys.argv[3]),\"status\":\"Queued\",\"prio\":0,\"pin\":False,\"state\":\"OPEN\",\"labels\":[\"p0-of-9\"],\"title\":sys.argv[2]});json.dump(c,open(p,\"w\"))" "$RT/cards.json" "$3" "$n"
echo "#$((70+n))"'
chmod +x "$T"/bin/*
export ROUTE_LABELLED_CMD=$T/bin/labelled
row() { python3 -I -c 'import sqlite3,sys;r=sqlite3.connect(sys.argv[1]).execute("SELECT state FROM splits WHERE card=9 ORDER BY id DESC").fetchone();print(r[0] if r else "-")' "$T/routes.db"; }
ITEMS='{"result":"```json\n{\"cards\": [{\"title\": \"Fix Aaa\", \"body\": \"Plan: x\"}, {\"title\": \"Fix Bbb\", \"body\": \"Plan: y\"}]}\n```"}'
start_split() {  # a fresh tree state: P0 #9, its split run started, then ended
  rm -f "$T/routes.db" "$T/board.log"; rm -rf "$T/proc"/* "${STATE_DIR:?}"/* "$T/out"/*
  echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
  printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: one\n' >"$T/card.txt"
  printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
  echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
  python3 -I "$S" >/dev/null 2>&1
  rm -rf "$T/proc"/*
  printf '%s' "$ITEMS" >"$T/out/split-9.out"
}
# case 1: the pass is killed by timeout while the second add hangs
start_split
touch "$T/hang"
OUT=$(timeout 6 python3 -I "$S" 2>&1)
chk "T1 killed run's output holds the first add line" '[[ $OUT == *"split #9: add Fix Aaa (part of #9)"* ]]'
chk "T2 killed run: splits row is not done" '[[ $(row) != done ]]'
OUT=$(python3 -I "$S" 2>&1)
chk "T3 next run files only the second item" '[[ $(grep "^add " "$T/board.log" | grep -c "Fix Aaa") == 1 && $(grep "^add " "$T/board.log" | grep -c "Fix Bbb") == 2 ]]'
chk "T4 next run marks the row done" '[[ $(row) == done ]]'
# case 2: an uncut run marks the row done after both adds
start_split
OUT=$(python3 -I "$S" 2>&1)
chk "T5 uncut run: both adds" '[[ $(grep -c "^add " "$T/board.log") == 2 ]]'
chk "T6 uncut run: row done" '[[ $(row) == done ]]'
# case 3: a labelled issue with no board item is adopted once
echo '[{"number":55,"labels":[{"name":"assign-of-9"}]},{"number":56,"labels":[{"name":"bug"}]},{"number":71,"labels":[{"name":"p0-of-9"}]}]' >"$T/labelled.json"
: >"$T/board.log"
OUT=$(python3 -I "$S" 2>&1)
chk "T7 one adopt call for the orphan" '[[ $(grep -c "^adopt " "$T/board.log") == 1 ]] && grep -qx "adopt 55" "$T/board.log"'
chk "T8 one log line" '[[ $(grep -c "label orphan #55 (assign-of-9)" <<<"$OUT") == 1 ]]'
OUT=$(python3 -I "$S" 2>&1)
chk "T9 second tick: no adopt call" '[[ $(grep -c "^adopt " "$T/board.log") == 1 ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
