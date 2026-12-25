#!/bin/bash
# Tests for the live desk link (#1327): desk-urgent counts in
# shellcheck disable=SC2016
# urgent(); `taken` items are never handed by `next`.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export SECRETARY_DB=$T/s.db REPO=o/r BOARD_CMD="" GH=/bin/false
S="python3 -I $ROOT/tools/secretary"
urg() { $S status 2>&1 | grep -o 'urgent [0-9]*' | cut -d' ' -f2; }
out=$($S status 2>&1); check "D0 starts at urgent 0" '[ "$(urg)" = 0 ]'
out=$($S add-local desk-urgent "approve the deploy" "user asked" 2>&1)
check "D1 desk-urgent queued" 'echo "$out" | grep -q queued'
check "D2 urgent count rises" '[ "$(urg)" = 1 ]'
$S add-local sketch "keep me" "x" >/dev/null 2>&1
$S add-local chat "taken one" "y" >/dev/null 2>&1
id=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT id FROM items WHERE title=\"taken one\"").fetchone()[0])' "$SECRETARY_DB")
out=$($S taken "$id" 2>&1); check "D3 taken ok" '[ $? -eq 0 ] && echo "$out" | grep -q taken'
out=$($S taken "$id" 2>&1); check "D4 taken twice refused" '[ $? -ne 0 ] && echo "$out" | grep -q already'
out=$($S taken 9999 2>&1); check "D5 unknown item refused" '[ $? -ne 0 ]'
all=""; for _ in 1 2 3 4; do all="$all$($S next 2>&1)"; $S status >/dev/null 2>&1; done
check "D6 next never hands the taken item" '! echo "$all" | grep -q "taken one"'
check "D7 next hands another item" 'echo "$all" | grep -q "keep me\|approve the deploy"'
# #3063: a taken item is checked against replies on its issue
FG=$T/gh; export FAKE_OUT=$T/comments.json
printf '#!/bin/bash\nif [ -n "$FAKE_FAIL" ]; then exit 1; fi\ncat "$FAKE_OUT"\n' >"$FG"; chmod +x "$FG"
q() { python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); r=c.execute(sys.argv[2],sys.argv[3:]).fetchall(); c.commit(); print(r[0][0] if r else "")' "$SECRETARY_DB" "$@"; }
mk() { q "INSERT INTO items(gh_key,kind,issue,title,body,created,repo) VALUES(?,?,?,?,?,?,?)" "k$1" chat 77 "t$1" b 2026-01-01T00:00:00Z o/r >/dev/null; q "SELECT id FROM items WHERE gh_key='k$1'"; }
old() { q "UPDATE items SET given_at='2000-01-01T00:00:00Z' WHERE id=?" "$1"; }
st() { q "SELECT status FROM items WHERE id=?" "$1"; }
export GH=$FG
a=$(mk a); $S taken "$a" >/dev/null; $S status >/dev/null 2>&1
check "D8 fresh taken stays taken" '[ "$(st $a)" = taken ]'
echo '[{"created_at":"2026-01-01T01:00:00Z","body":"[L4 claude] hi"}]' >"$FAKE_OUT"
old "$a"; $S status >/dev/null 2>&1; $S next >/dev/null 2>&1
check "D9 our reply after created -> done" '[ "$(st $a)" = done ]'
b=$(mk b); $S taken "$b" >/dev/null; old "$b"; echo '[]' >"$FAKE_OUT"
$S next >/dev/null 2>&1
check "D10 no reply -> waiting with note" '[ "$(q "SELECT note FROM items WHERE id=?" $b)" = "taken, but no reply found on #77" ]'
d=$(mk d); $S taken "$d" >/dev/null; old "$d"
echo '[{"created_at":"2025-12-31T00:00:00Z","body":"[L4 claude] old"}]' >"$FAKE_OUT"
$S next >/dev/null 2>&1
check "D11 reply older than created -> waiting" '[ "$(st $d)" = waiting ]'
e=$(mk e); $S taken "$e" >/dev/null; old "$e"; FAKE_FAIL=1 $S next >/dev/null 2>&1
check "D12 gh fails -> still taken" '[ "$(st $e)" = taken ]'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
