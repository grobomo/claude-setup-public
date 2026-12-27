#!/bin/bash
# Offline test for #2447: a card the board refuses as a twin is named
# in the p0 item (title + twin number), not hidden as "found nothing".
# shellcheck disable=SC2016,SC2034,SC1090,SC2154  # eval strings, sourced setup
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed -n '/^P=0/,/^export ROUTE_CARDBODY_CMD/p' "$D/tests/test_route_split_backoff.sh" >"$T/setup.sh"
. "$T/setup.sh"
echo "[]" >"$T/prfiles.json"; echo "x" >"$T/card.txt"; mkdir -p "$T/xdg/claude-setup"
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude3; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
# fake board: refuses as a twin, rc=3
sh_ board 'echo "#42 looks like a twin: Same thing" >&2; exit 3'
chmod +x "$T"/bin/*
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: one\n' >"$T/card.txt"
rm -rf "$T/proc"/*; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >>"$T/run.log" 2>&1
rm -rf "$T/proc"/*
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix Foo\\", \\"body\\": \\"Plan: x\\"}]}\\n```"}' >"$T/out/split-9.out"
python3 -I "$S" >/dev/null 2>&1; python3 -I "$S" >>"$T/run.log" 2>&1
OUT=$(cat "$T/sec.log" 2>/dev/null)
chk "T1 item names title and twin" '[[ $OUT == *"Fix Foo (part of #9) refused as twin of #42"* ]]'
chk "T2 item says made 0 of 1" '[[ $OUT == *"split made 0 of 1"* ]]'
# #3461: 2 cards, the board adds the first and refuses the second
rm -f "$T/sec.log" "$STATE_DIR/split-empty.json" "$T/b1" "$T/routes.db"; rm -rf "$T/proc"/*
sh_ board 'if [ -e "$RT/b1" ]; then echo "#42 looks like a twin: Same thing" >&2; exit 3; fi; : >"$RT/b1"; echo "#777"'
chmod +x "$T"/bin/*
python3 -I "$S" >/dev/null 2>&1; rm -rf "$T/proc"/*
printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix One\\", \\"body\\": \\"Plan: x\\"}, {\\"title\\": \\"Fix Two\\", \\"body\\": \\"Plan: y\\"}]}\\n```"}' >"$T/out/split-9.out"
python3 -I "$S" >/dev/null 2>&1; python3 -I "$S" >>"$T/run.log" 2>&1
OUT=$(cat "$T/sec.log" 2>/dev/null); M=$(cat "$STATE_DIR/split-empty.json" 2>/dev/null)
chk "T3 item names 2nd title and twin" '[[ $OUT == *"Fix Two (part of #9) refused as twin of #42"* ]]'
chk "T4 no back-off mark after a refusal" '[[ $M != *"plan"* ]]'
# #3471: two passes, same refusal each pass; second pass sees the first item open
sh_ board 'case "$*" in *"Fix Two"*) echo "#42 looks like a twin: Same thing" >&2; exit 3;; esac; echo "#777"'
sh_ secretary 'echo "$*" >>"$RT/sec.log"
[ "$1" = add-local ] && [ -n "$OPENS" ] && : >"$RT/open"
[ "$1" = has-open ] && { [ -e "$RT/open" ] && echo open || echo none; }; exit 0'
chmod +x "$T"/bin/*
two_pass() {
  rm -f "$T/sec.log" "$STATE_DIR/split-empty.json" "$T/routes.db"; rm -rf "$T/proc"/*
  for _ in 1 2; do
    python3 -I "$S" >>"$T/run.log" 2>&1; rm -rf "$T/proc"/*
    printf '{"result":"```json\\n{\\"cards\\": [{\\"title\\": \\"Fix One\\", \\"body\\": \\"Plan: x\\"}, {\\"title\\": \\"Fix Two\\", \\"body\\": \\"Plan: y\\"}]}\\n```"}' >"$T/out/split-9.out"
    python3 -I "$S" >>"$T/run.log" 2>&1; rm -rf "$T/proc"/*
  done
}
rm -f "$T/open"; two_pass
chk "T5 no open item -> add-local per pass" '[ "$(grep -c "^add-local p0.*refused as twin" "$T/sec.log")" -ge 2 ]'
rm -f "$T/open"; OPENS=1 two_pass
chk "T6 item open -> one add-local only" '[ "$(grep -c "^add-local p0.*refused as twin" "$T/sec.log")" = 1 ]'
echo "passed $P failed $F"; [ "$F" = 0 ]
