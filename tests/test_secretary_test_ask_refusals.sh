#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC1091  # eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5099: an ok|problem ask refuses server commands/paths and open sub-cards.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# fake gh: "issue list" answers the cards in $T/subs (JSON), others []
cat > "$T/gh" <<'G'
#!/bin/bash
if [ "$1 $2" = "issue list" ] && [ -f "$T_SUBS" ]; then cat "$T_SUBS"; else echo "[]"; fi
G
chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD='' T_SUBS="$T/subs"
S=$ROOT/tools/secretary
ask() { $S say "o/r#$1" "How to test: $2 <!-- ask: ok|problem -->" 2>&1; }
out=$(ask 1 'open the app, tap Board'); rc=$?
check "R1 an app step passes" '[ $rc -eq 0 ]'
out=$(ask 2 'run `tools/check-wiki-links.py` and read it'); rc=$?
check "R2 backtick command refused, names #4861" '[ $rc -eq 2 ] && [[ "$out" == *"#4861"* ]]'
out=$(ask 3 'look in /etc/foo for the line'); rc=$?
check "R3 server path refused" '[ $rc -eq 2 ] && [[ "$out" == *"refused"* ]]'
out=$(ask 4 'see journalctl output'); rc=$?
check "R4 journalctl refused" '[ $rc -eq 2 ]'
out=$(ask 5 'open the app, tap `Board`'); rc=$?
check "R5 a backticked button name passes" '[ $rc -eq 0 ]'
out=$($S say o/r#6 'Pick? see tools/secretary <!-- ask: a|b -->' 2>&1); rc=$?
check "R6 other asks are not checked" '[ $rc -eq 0 ]'
echo '[{"number":4809,"title":"x (part of #7)"},{"number":4789,"title":"y (part of #7; z)"},{"number":9,"title":"w (part of #70)"}]' > "$T/subs"
out=$(ask 7 'open the app, tap Board'); rc=$?
check "R7 open sub-cards refuse the ask and are listed" '[ $rc -eq 2 ] && [[ "$out" == *"#4809, #4789"* ]] && [[ "$out" != *"#9"* ]]'
out=$(ask 8 'open the app, tap Board'); rc=$?
check "R8 cards of another parent do not block" '[ $rc -eq 0 ]'
out=$($S say --no-ask o/r#7 'status note' 2>&1); rc=$?
check "R9 a plain note passes with sub-cards open" '[ $rc -eq 0 ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
