#!/bin/bash
# Offline test for #3598: after a split files cards from a Plan, the
# router posts one note on #N mapping each Plan key to its card.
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
# act stub records every note in one file per call
sh_ act 'case "$1" in note) n=$(ls "$RT"/note.* 2>/dev/null | wc -l); printf "%s\n" "$*" >"$RT/note.$n";; esac; true'
chmod +x "$T"/bin/*
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
plan() { printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: x\n%b' "$1" >"$T/card.txt"; }
plan '1. Card KEY1: Fix Foo\nl\n2. Card KEY2: Fix Bar\nl\n3. Card KEY3: Fix Baz\nl\n'
rm -rf "$T/proc"/*; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
python3 -I "$S" >/dev/null 2>&1
sh_ board 'case "$*" in *"Fix Foo"*) echo "#101";; *"Fix Bar"*) echo "#102";; *) echo "#90 looks like a twin: x" >&2; exit 3;; esac'
chmod +x "$T"/bin/*
card() { printf '{\\"title\\": \\"%s\\", \\"body\\": \\"Plan: x\\"}' "$1"; }
THREE="$(card 'Fix Foo'),$(card 'Fix Bar'),$(card 'Fix Baz')"
split_with() {  # $1 cards JSON, $2 extra router flag
  rm -rf "$T/proc"/*; rm -f "$STATE_DIR/split-empty.json"
  printf '{"result":"```json\\n{\\"cards\\": [%s]}\\n```"}' "$1" >"$T/out/split-9.out"
  python3 -I "$S" ${2:+"$2"} >"$T/run.log" 2>&1
  python3 -I "$S" ${2:+"$2"} >>"$T/run.log" 2>&1
  NOTES=$(ls "$RT"/note.* 2>/dev/null | wc -l); OUT=$(cat "$RT"/note.* 2>/dev/null)
}
# a dry tick keeps the split row running, so its k fills the cap: raise it
ROUTE_CARD_CAP=20 split_with "$THREE" --dry-run
chk "M0 dry run: no note" '[ "$NOTES" = 0 ] && grep -q "would add" "$T/run.log"'
split_with "$THREE"
chk "M1 one note on #9" '[ "$NOTES" = 1 ] && [[ $OUT == "note 9 "* ]]'
chk "M2 rows are #N TITLE" '[[ $OUT == *"#101 Fix Foo"* && $OUT == *"#102 Fix Bar"* ]]'
chk "M3 twin row: title and twin" '[[ $OUT == *"Fix Baz: not filed (twin of #90)"* ]]'
chk "M3b no step key in the note" '[[ $OUT != *KEY* ]]'
chk "M4 one task line" '[[ $OUT == *"Each card is one task for one worker."* ]]'
split_with "$THREE"
chk "M5 second pass, same Plan: no second note" '[ "$NOTES" = 1 ]'
rm -f "$RT"/note.* "$STATE_DIR/split-map-note.json"
sh_ board 'echo "#90 looks like a twin: x" >&2; exit 3'; chmod +x "$T"/bin/*
split_with "$THREE"
chk "M6 no card filed: no note" '[ "$NOTES" = 0 ]'
# #3711: rows are "#N TITLE", no key, for both Plan item formats
sh_ board 'case "$*" in *"First title"*) echo "#101";; *"Second title"*) echo "#102";; *) echo "#90 looks like a twin: x" >&2; exit 3;; esac'
chmod +x "$T"/bin/*
TWO="$(card 'First title'),$(card 'Second title'),$(card 'Third title')"
for form in "" "Card "; do
  rm -f "$RT"/note.* "$STATE_DIR/split-map-note.json"
  plan "1. ${form}KEY1: First title\nl\n2. ${form}KEY2: Second title\nl\n3. ${form}KEY3: Third title\nl\n"
  ROUTE_CARD_CAP=50 split_with "$TWO"  # earlier cases used the cap
  chk "K1 '${form}KEY:' rows #101/#102, no key" '[ "$NOTES" = 1 ] && [[ $OUT == *$'"'"'\n#101 First title\n'"'"'* && $OUT == *$'"'"'\n#102 Second title\n'"'"'* && $OUT != *KEY1* && $OUT != *KEY2* ]]'
  chk "K2 '${form}KEY:' twin row names #90 and title" '[[ $OUT == *"Third title: not filed (twin of #90)"* && $OUT != *KEY3* ]]'
done
# #4687: an item the split run left out gets a "not filed" row
rm -f "$RT"/note.* "$STATE_DIR/split-map-note.json"
plan '1. KEY1: First title\nl\n2. KEY2: Second title\nl\n3. KEY3: Third title\nl\n'
ROUTE_CARD_CAP=80 split_with "$(card 'First title'),$(card 'Second title')"
chk "K3 left-out item: not filed row, no key" '[[ $OUT == *"Third title: not filed (no card made)"* && $OUT != *KEY3* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
