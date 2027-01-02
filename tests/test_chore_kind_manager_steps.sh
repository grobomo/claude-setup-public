#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for tools/chore-kinds/manager-steps (#5404): fake board, read-card and
# keep-output; a scripted step is closed with evidence, sudo / two-command /
# no-command steps are "hand", the cap of 3 holds, comments are ignored.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; echo "     out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/root/tools" "$T/cards"
for t in alpha beta gamma delta; do printf '#!/bin/sh\necho %s ran\n' $t > "$T/root/tools/$t"; chmod +x "$T/root/tools/$t"; done
export REPO_ROOT=$T/root CLOSED=$T/closed
: > "$CLOSED"
cat > "$T/board" <<'X'
#!/bin/bash
case "$1" in
  cards-json) cat "$CARDS_JSON" ;;
  close-step) echo "$*" >> "$CLOSED" ;;
esac
X
cat > "$T/read" <<'X'
#!/bin/bash
cat "$CARDS_DIR/$1"
X
cat > "$T/keep" <<'X'
#!/bin/bash
f=$(mktemp "$CARDS_DIR/ev-XXXX"); { echo "\$ $*"; "$@"; echo "exit: $?"; } > "$f"; echo "$f"; exit "$(tail -1 "$f" | sed 's/exit: //')"
X
chmod +x "$T/board" "$T/read" "$T/keep"
export BOARD=$T/board READ_CARD=$T/read KEEP=$T/keep CARDS_DIR=$T/cards CARDS_JSON=$T/cards.json
card() { printf '[body, by x]\n%s\n' "$2" > "$T/cards/$1"; }
card 1 'Run `tools/alpha` to finish.'
card 2 'Run sudo tools/beta as root.'
card 3 'Run tools/alpha and tools/beta.'
card 4 'Nothing scripted here.'
card 5 'Run tools/gamma'
card 6 'Run tools/delta'
card 7 'Nothing to run.
[comment by z]
tools/gamma'
cat > "$T/cards.json" <<'X'
[{"number":1,"status":"Queued","title":"Manager step from PR 9: a"},
 {"number":2,"status":"Queued","title":"Manager step from PR 9: b"},
 {"number":3,"status":"Queued","title":"Manager step from PR 9: c"},
 {"number":4,"status":"Queued","title":"Manager step from PR 9: d"},
 {"number":8,"status":"Queued","title":"Other card"},
 {"number":9,"status":"Done","title":"Manager step from PR 9: done"}]
X
K="python3 -I tools/chore-kinds/manager-steps"

out=$($K 2>&1)
# shellcheck disable=SC2034 # rc is read in the check eval
rc=$?
check "1 card 1 closed with evidence" '[ $rc = 0 ] && [ "$(wc -l < "$CLOSED")" = 1 ] && grep -q "^close-step 1 --evidence .*/ev-.* ran tools/alpha" "$CLOSED"'
check "1b evidence file holds the output" 'grep -q "alpha ran" "$(awk "{print \$4}" "$CLOSED")"'
check "2 sudo step is hand" '[[ $out == *"hand: #2 needs sudo"* ]]'
check "3 two commands is hand" '[[ $out == *"hand: #3 more than one command"* ]]'
check "4 no command is hand" '[[ $out == *"hand: #4 no scripted command"* ]]'
check "5 last line ok" '[[ $(echo "$out" | tail -1) == "ok 1 step(s) closed, 3 hand" ]]'

# cap: four scripted cards, 3 run, the last is over the cap
: > "$CLOSED"
cat > "$T/cards.json" <<'X'
[{"number":1,"status":"Queued","title":"Manager step from PR 9: a"},
 {"number":5,"status":"Queued","title":"Manager step from PR 9: a"},
 {"number":6,"status":"Queued","title":"Manager step from PR 9: a"},
 {"number":7,"status":"Queued","title":"Manager step from PR 9: a"}]
X
card 7 'Run tools/beta
[comment by z]
tools/gamma'
out=$($K 2>&1)
check "6 cap of 3 kept" '[ "$(wc -l < "$CLOSED")" = 3 ] && [[ $out == *"hand: #7 over the cap"* ]]'
card 7 'Nothing to run.
[comment by z]
tools/gamma'
: > "$CLOSED"
out=$($K 2>&1)
check "7 comment text ignored" '[[ $out == *"hand: #7 no scripted command"* ]]'

# dry run closes nothing
: > "$CLOSED"
out=$($K --dry-run 2>&1)
check "8 dry run lists, closes nothing" '[ ! -s "$CLOSED" ] && [[ $out == *"would run: #1 tools/alpha"* ]] && [[ $out == *"ok dry run: 3 would run"* ]]'

# failing step is left, not closed
printf '#!/bin/sh\nexit 3\n' > "$T/root/tools/alpha"
: > "$CLOSED"
echo '[{"number":1,"status":"Queued","title":"Manager step from PR 9: a"}]' > "$T/cards.json"
out=$($K 2>&1)
check "9 failed step left open" '[ ! -s "$CLOSED" ] && [[ $out == *"hand: #1 step failed"* ]]'

check "10 registered kind" 'python3 -I tools/chore-agent --list | grep -qx manager-steps'
[ $fail = 0 ] && echo "all ok" || echo "$fail FAILED"
exit $fail
