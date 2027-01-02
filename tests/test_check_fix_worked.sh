#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for tools/check-fix-worked (#4859). Fake gh and fake board.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
# shellcheck disable=SC2120,SC2016
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
NOW=$(date -u -d 2027-01-10T00:00:00Z +%s)
cat >"$T/list.json" <<'J'
[
{"number":1,"closedAt":"2027-01-05T00:00:00Z","comments":[],
 "body":"x\nProof signal: no file `test -f tools/nope-xyz` 0"},
{"number":2,"closedAt":"2027-01-05T00:00:00Z","comments":[],
 "body":"Proof signal: file exists `test -f tools/board` 1"},
{"number":3,"closedAt":"2027-01-05T00:00:00Z","body":"Proof signal: `test -f tools/nope-xyz`",
 "comments":[{"body":"<!-- fix-worked --> done"}]},
{"number":4,"closedAt":"2027-01-09T00:00:00Z","comments":[],
 "body":"Proof signal: `test -f tools/nope-xyz`"},
{"number":5,"closedAt":"2027-01-05T00:00:00Z","comments":[],
 "body":"Proof signal: repeats per week: 0"},
{"number":6,"closedAt":"2027-01-05T00:00:00Z","comments":[],
 "body":"Proof signal: `rm -rf /tmp/x`"}
]
J
cat >"$T/gh" <<G
#!/bin/bash
if [ "\$2" = list ]; then cat "$T/list.json"; else echo "\$*" >>"$T/gh.log"; fi
G
cat >"$T/board" <<G
#!/bin/bash
echo "\$*" >>"$T/board.log"
G
chmod +x "$T/gh" "$T/board"
# shellcheck disable=SC2120
run() { REPO=o/r GH_BIN=$T/gh BOARD_BIN=$T/board FIX_WORKED_NOW=$NOW "$D/tools/check-fix-worked" "$@"; }
run >"$T/out" 2>&1
t "failing signal is a miss" 'grep -q "^#1 miss" "$T/out"'
t "failing signal is requeued" 'grep -qx "move 1 Queued" "$T/board.log"'
t "passing signal is a pass" 'grep -q "^#2 pass" "$T/out"'
t "passing signal is not requeued" '! grep -q "move 2" "$T/board.log"'
t "already noted card skipped" '! grep -q "^#3" "$T/out"'
t "too young card skipped" '! grep -q "^#4" "$T/out"'
t "no runnable check is unchecked, not requeued" 'grep -q "^#5 unchecked" "$T/out" && ! grep -q "move 5" "$T/board.log"'
t "disallowed command is not run" 'grep -q "^#6 unchecked" "$T/out"'
t "one note per noted card" '[ "$(grep -c "issue comment" "$T/gh.log")" = 4 ]'
t "dry run writes nothing" 'rm -f "$T/gh.log" "$T/board.log"; run --dry-run >/dev/null; [ ! -e "$T/gh.log" ] && [ ! -e "$T/board.log" ]'
# Second run sees the notes: emulate by adding the marker to every comment list.
sed -i 's/"comments":\[\]/"comments":[{"body":"<!-- fix-worked -->"}]/' "$T/list.json"
t "second run notes nothing twice" '[ -z "$(run)" ]'
exit $fail
