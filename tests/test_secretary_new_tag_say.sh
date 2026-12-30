#!/bin/bash
# #4148: `secretary say --item ID #N` for a chat item tagged new
# is refused unless the user's own words name #N.
# shellcheck disable=SC2016,SC2034  # eval strings
# Fake gh, temp DB, no network.
. "$(dirname "$0")/lib/hermetic-header.sh"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
printf '#!/bin/bash\necho "{}"\n' > "$T/gh"; chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD=
S=$ROOT/tools/secretary
add() { $S add-local chat "$1" "$2" | sed -n 's/.*item //p'; }
NEW=$(add "chat (new issue?): idle workers" $'User: workers are idle again\nReceptionist: I will pass it on, see #1199')
NAMED=$(add "chat (new issue?): vps" $'User: please add this to #1199\nReceptionist: ok')
ABOUT=$(add "chat about #1199: vps" $'User: more on vps\nReceptionist: ok')
out=$($S say --no-ask o/r#1199 --item "$NEW" 'Noted.' 2>&1); rc=$?
check "N1 new tag, #N not in user words: refused, exit 2" '[ $rc -eq 2 ] && [[ "$out" == *"refused: chat item $NEW is tagged new"* ]]'
check "N2 the refusal names board add" '[[ "$out" == *"tools/board add"* ]]'
check "N3 the receptionist naming #N does not count" '[[ "$out" == *refused* ]]'
n=$(python3 -I -c "import sqlite3,sys;print(sqlite3.connect(sys.argv[1]).execute('SELECT count(*) FROM outbox').fetchone()[0])" "$T/s.db")
check "N4 nothing queued" '[ "$n" = 0 ]'
out=$($S say --no-ask o/r#1199 --item "$NAMED" 'Noted.' 2>&1); rc=$?
check "N5 new tag, user wrote #N: say passes" '[ $rc -eq 0 ] && [[ "$out" == *"queued for GitHub"* ]]'
out=$($S say --no-ask o/r#119 --item "$NAMED" 'Noted.' 2>&1); rc=$?
check "N6 #119 is not #1199: refused" '[ $rc -eq 2 ] && [[ "$out" == *"tagged new"* ]]'
out=$($S say --no-ask o/r#1199 --item "$ABOUT" 'Noted.' 2>&1); rc=$?
check "N7 a chat tagged with a card is not checked" '[ $rc -eq 0 ]'
out=$($S say --no-ask o/r#1199 'Noted.' 2>&1); rc=$?
check "N8 no given chat: say without --item unchanged" '[ $rc -eq 0 ]'
out=$($S say --no-ask o/r#1199 --item 999 'Noted.' 2>&1); rc=$?
check "N9 unknown item: refused" '[ $rc -eq 2 ] && [[ "$out" == *"no such item"* ]]'
# #4148 review: no --item: every given new-tagged chat is checked
sq() { python3 -I -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);r=c.execute(sys.argv[2]).fetchone();c.commit();print(r[0] if r else '')" "$T/s.db" "$1"; }
q0=$(sq "SELECT count(*) FROM outbox")
sq "UPDATE items SET status='given' WHERE id=$NEW" >/dev/null
out=$($S say --no-ask o/r#1199 'Noted.' 2>&1); rc=$?
check "A1 given new chat, no --item, #N not named: refused" '[ $rc -eq 2 ] && [[ "$out" == *"chat item $NEW is tagged new"* ]]'
check "A2 nothing queued" '[ "$(sq "SELECT count(*) FROM outbox")" = "$q0" ]'
out=$($S say --as 'L4 router' o/r#1199 'Noted.' 2>&1); rc=$?
check "A3 --as L4 router before #N: posts" '[ $rc -eq 0 ] && [[ "$out" == *"queued for GitHub"* ]]'
out=$($S say --no-ask o/r#1199 --as router 'Noted.' 2>&1); rc=$?
check "A4 --as after #N: posts" '[ $rc -eq 0 ]'
sq "UPDATE items SET status='done' WHERE id=$NEW" >/dev/null
sq "UPDATE items SET status='given' WHERE id=$NAMED" >/dev/null
out=$($S say --no-ask o/r#1199 'Noted.' 2>&1); rc=$?
check "A5 given new chat whose user words name #N: posts" '[ $rc -eq 0 ]'
out=$($S say --no-ask o/r#1200 'Noted.' 2>&1); rc=$?
check "A6 same item, other #N: refused" '[ $rc -eq 2 ]'
sq "UPDATE items SET status='done' WHERE id=$NAMED" >/dev/null
sq "UPDATE items SET status='given' WHERE id=$ABOUT" >/dev/null
out=$($S say --no-ask o/r#1200 'Noted.' 2>&1); rc=$?
check "A7 given chat with a card tag only: say unchanged" '[ $rc -eq 0 ]'
# #4272: a card opened after the item was given (board add) passes
sq "UPDATE items SET status='given', given_at='2026-12-30T10:00:00Z' WHERE id=$NEW" >/dev/null
printf '#!/bin/bash\ncase " $* " in *" --jq "*) echo "$FAKE_MADE";; *) echo "{}";; esac\n' > "$T/gh"
export FAKE_MADE=2026-12-30T10:05:00Z
out=$($S say --no-ask o/r#1300 'Noted.' 2>&1); rc=$?
check "B1 card created after the item was given: posts" '[ $rc -eq 0 ] && [[ "$out" == *"queued for GitHub"* ]]'
out=$($S say --no-ask o/r#1300 --item "$NEW" 'Noted.' 2>&1); rc=$?
check "B2 same with --item: posts" '[ $rc -eq 0 ]'
export FAKE_MADE=2026-12-29T09:00:00Z
out=$($S say --no-ask o/r#1200 'Noted.' 2>&1); rc=$?
check "B3 old card (made before given): refused" '[ $rc -eq 2 ]'
export FAKE_MADE=
out=$($S say --no-ask o/r#1200 'Noted.' 2>&1); rc=$?
check "B4 gh gives no date: refused" '[ $rc -eq 2 ]'
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
