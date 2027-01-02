#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016,SC2034,SC1090,SC2154  # eval strings, sourced setup
# #4527: the split loop files an "(assign-of-N)" draft that board add
# refuses as off topic again with the p0-of label, never loses it.
# S= overrides the router (run-mutation).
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
sh_ act 'true'
chmod +x "$T"/bin/*
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: x\n1. Card K1: Fix Foo\nl\n' >"$T/card.txt"
rm -rf "$T/proc"/*; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >/dev/null 2>&1
# board stub: logs each add; refuses any add with an assign-of label
sh_ board 'echo "$*" >>"$STATE_DIR/adds"; case "$*" in *"--label assign-of-"*) echo "board: assign-of-1199 refused: the title and body show none of the topic words" >&2; exit 1;; *) echo "#101";; esac'
chmod +x "$T"/bin/*
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix Foo (assign-of-1199)\\", \\"body\\": \\"Plan: x\\"}]}\\n```"}' >"$T/out/split-9.out"
rm -rf "$T/proc"/*; rm -f "$STATE_DIR/split-empty.json" "$STATE_DIR/adds"
python3 -I "$S" >"$T/run.log" 2>&1; python3 -I "$S" >>"$T/run.log" 2>&1
chk "R1 first add had the assign label" 'grep -q "assign-of-1199" "$STATE_DIR/adds"'
chk "R2 a second add without it, with p0-of-9" '[ "$(wc -l <"$STATE_DIR/adds")" = 2 ] && tail -n1 "$STATE_DIR/adds" | grep -q "p0-of-9" && ! tail -n1 "$STATE_DIR/adds" | grep -q -e "--label assign-of"'
chk "R3 one line names the item" 'grep -q "refused for Fix Foo" "$T/run.log"'
chk "R4 no lost-card warning" '! grep -q "card not created" "$T/run.log"'
echo "passed $P failed $F"; [ "$F" = 0 ]
