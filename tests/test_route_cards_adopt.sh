#!/bin/bash
# Offline test for #3349: a "[L4 planner] Plan:" of the P0 card adopts the
# cards its "Adopt: #N (key K)" lines name. S= overrides the router.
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
sh_ act 'echo "$*" >>"$RT/act.log"'
chmod +x "$T"/bin/*
card() { printf '{"number":%s,"status":"%s","prio":0,"pin":false,"state":"%s","labels":%s}' "$1" "$2" "$3" "$4"; }
cards() { echo "[$(card 9 Now OPEN '["worker-ok"]'),$(card 20 Queued OPEN '["worker-ok"]'),$(card 21 Queued OPEN '["worker-ok","blocked"]'),$(card 22 Queued OPEN '["manager"]'),$(card 23 Queued OPEN '["p0-of-5"]'),$(card 24 Now OPEN '["worker-ok"]'),$(card 25 Queued CLOSED '["worker-ok"]')]" >"$T/cards.json"; }
plan() { printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n%s Plan: x\nAdopt: #20 (key a)\nAdopt: #21 (key b)\nAdopt: #22 (key c)\nAdopt: #23 (key d)\nAdopt: #24 (key e)\nAdopt: #25 (key f)\n' "$1" >"$T/card.txt"; }
tick() { rm -rf "$T/proc"/*; : >"$T/act.log"; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
  echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
  OUT=$(python3 -I "$S" "$@" 2>&1); ACT=$(cat "$T/act.log"); }
reset() { rm -f "$STATE_DIR"/route-adopt* "$STATE_DIR/claude-work.log" "$T/routes.db"; }
J=$STATE_DIR/route-adopted.jsonl
cards; plan "[L4 planner]"
tick --dry-run
chk "A1 dry run: prints would adopt" '[[ $OUT == *"would adopt #20"* ]]'
chk "A2 dry run: changes nothing" '[[ -z $ACT && ! -e $J ]]'
reset; tick
chk "A3 adopt #20 labelled once" '[[ $(grep -c "^adopt 20 9$" <<<"$ACT") == 1 ]]'
chk "A4 row in jsonl" 'grep -q "\"parent\": 9, \"card\": 20, \"key\": \"a\"" "$J"'
chk "A5 comment names NM and #1728" 'grep -q "^note 20 .*card NM of #1728" <<<"$ACT"'
chk "A6 blocked refused" '[[ $OUT == *"adopt #21 refused: is blocked"* ]]'
chk "A7 manager refused" '[[ $OUT == *"adopt #22 refused: has the manager label"* ]]'
chk "A8 p0-of- refused" '[[ $OUT == *"adopt #23 refused: already has a p0-of- label"* ]]'
chk "A9 non-Queued refused" '[[ $OUT == *"adopt #24 refused: not in Queued"* ]]'
chk "A10 closed refused" '[[ $OUT == *"adopt #25 refused: not open"* ]]'
chk "A11 only #20 adopted" '[[ $(grep -c "^adopt " <<<"$ACT") == 1 ]] && grep -q "refused: is blocked" "$STATE_DIR/claude-work.log"'
tick
chk "A12 second run adds nothing" '! grep -q "^adopt " <<<"$ACT" && [[ $(wc -l <"$J") == 1 ]]'
chk "A13 second run: refusals not repeated" '[[ $OUT != *"refused: is blocked"* ]]'
reset; plan "[L4 claude]"; tick
chk "A14 other speaker ignored" '! grep -q "^adopt " <<<"$ACT" && [[ ! -e $J && $OUT != *"adopt #"* ]]'
reset; plan "[L4 planner]"; ROUTE_CARD_CAP=0 tick
chk "A15 cap 0 adopts nothing" '! grep -q "^adopt " <<<"$ACT" && [[ $OUT == *"adopt #20 refused: card cap reached"* ]]'
reset; ROUTE_CARD_CAP=1 tick
chk "A16 cap 1 adopts one" '[[ $(grep -c "^adopt " <<<"$ACT") == 1 ]]'
# #3368: a Plan made by start-planner-run's render() numbers its items.
R=$D/modules/runner/start-planner-run
rplan() { python3 -I - "$R" "$1" >"$T/rp.txt" <<'PY'
import sys
from importlib.machinery import SourceFileLoader
m = SourceFileLoader("spr", sys.argv[1]).load_module()
print(sys.argv[2] + " " + m.render([{"adopt": 20, "step": "Step two"},
      {"step": "S", "title": "t", "files": ["f"], "accept": "a", "problem": "p", "found": "f", "approach": "ap"}], 9))
PY
  printf 'Card #9: t\n\n[comment by u]\n%s' "$(cat "$T/rp.txt")" >"$T/card.txt"; }
reset; rplan "[L4 planner]"; tick
chk "A17 render() plan: numbered line" 'grep -q "^1\. Adopt: #20 (key Step two)" "$T/rp.txt"'
chk "A18 render() plan adopts #20" '[[ $(grep -c "^adopt 20 9$" <<<"$ACT") == 1 ]]'
chk "A19 key with space kept" 'grep -q "\"card\": 20, \"key\": \"Step two\"" "$J"'
reset; printf 'Card #9: t\n\n[comment by u]\n[L4 planner] Plan: x\n1. Adopt: #20 (key )\nx Adopt: #20 (key a)\n' >"$T/card.txt"; tick
chk "A20 empty key or junk prefix ignored" '! grep -q "^adopt " <<<"$ACT"'
echo "passed $P failed $F"; [ "$F" = 0 ]
