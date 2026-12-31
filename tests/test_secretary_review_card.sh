#!/bin/bash
# #759, #1232: `secretary review-notes ID -F FILE` on a kind=review
# item posts the notes on the open card titled exactly "Deep GitHub
# review", then closes it; plain `done` is refused. Fake gh, no network.
# shellcheck disable=SC2016,SC2034
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; echo "      err: $err"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
open(os.environ["GHLOG"], "a").write(" ".join(a).replace("\n", "|") + "\n")
if os.environ.get("FAKE_FAIL") == "1":
    print("HTTP 502: bad gateway", file=sys.stderr); sys.exit(1)
if a[:2] == ["issue", "list"]:
    print(open(os.environ["ISSUES"]).read()); sys.exit(0)
if a[:2] == ["issue", "close"]:
    sys.exit(0)
print("[]")
G
chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh GHLOG=$T/gh.log ISSUES=$T/issues.json REPO=o/r BOARD_CMD=
S="python3 -I $ROOT/tools/secretary"
fresh() { export SECRETARY_DB=$T/$1.db; : > "$GHLOG"; }
run() { out=$($S "$@" 2>"$T/err"); local r=$?; err=$(cat "$T/err"); return $r; }

# 1. review item done: the exact-title card is closed, a near title is not
fresh a
echo '[{"number":41,"title":"Deep GitHub review"},{"number":42,"title":"Deep GitHub review notes"}]' > "$ISSUES"
$S review-due >/dev/null
printf 'Report: 0 findings.\nBoard lint: clean.\n' > "$T/notes"
run review-notes 1 -F "$T/notes"
check "1a notes posted once, before the close" '[ "$(grep -c "^api -X POST repos/o/r/issues/41/comments" "$GHLOG")" = 1 ] && [ "$(grep -n "issues/41/comments" "$GHLOG" | cut -d: -f1)" -lt "$(grep -n "issue close 41" "$GHLOG" | cut -d: -f1)" ]'
check "1e notes text in the comment" 'grep "issues/41/comments" "$GHLOG" | grep -q "Report: 0 findings.|Board lint: clean."'
check "1 review done: item done" '[[ "$out" == "item 1 done"* ]]'
check "1b closes #41 with a tagged one-line comment" 'grep -q "^issue close 41 -R o/r -c \[L4 claude\] Review run done (item 1)$" "$GHLOG"'
check "1c says so" '[[ "$out" == *"closed #41"* ]]'
check "1d near title #42 left open" '! grep -q "issue close 42" "$GHLOG"'

# 2. non-review item done: no gh call at all
fresh b
$S add-local chat "hello" "body" >/dev/null
run "done" 1 "answered on #1"
check "2 non-review done: no card lookup" '[[ "$out" == "item 1 done" ]] && [ ! -s "$GHLOG" ]'

# 3. no card: silent, exit 0
fresh c
echo '[]' > "$ISSUES"
$S review-due >/dev/null
run review-notes 1 -F "$T/notes"; rc=$?
st=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT status FROM items WHERE id=1").fetchone()[0])' "$SECRETARY_DB")
check "3 no card: refused, item stays open, nothing posted" '[ $rc -ne 0 ] && [[ "$err" == *"no open \"Deep GitHub review\" card"* ]] && [ "$st" = waiting ] && ! grep -q "issue close\|comments" "$GHLOG"'

# 4. gh fails: warning, item still done
fresh d
$S review-due >/dev/null
out=$(FAKE_FAIL=1 $S review-notes 1 -F "$T/notes" 2>"$T/err"); rc=$?; err=$(cat "$T/err")
st=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT status FROM items WHERE id=1").fetchone()[0])' "$SECRETARY_DB")
check "4 gh error: refused, item stays open" '[ $rc -ne 0 ] && [[ "$err" == *"could not find the Deep GitHub review card"* ]] && [ "$st" = waiting ]'

# 5. defer of a review item does not close the card
fresh e
echo '[{"number":41,"title":"Deep GitHub review"}]' > "$ISSUES"
$S review-due >/dev/null
run defer 1 "waiting for findings"; rc=$?
st=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT status FROM items WHERE id=1").fetchone()[0])' "$SECRETARY_DB")
check "5 defer: refused with usage, item open, card open" '[ $rc -eq 2 ] && [[ "$err" == *"review-notes 1 -F FILE"* ]] && [ "$st" = waiting ] && ! grep -q "issue close" "$GHLOG"'

# 9. an item already deferred (old data): review-notes still works (#1419)
python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("UPDATE items SET status=\"deferred\" WHERE id=1"); c.commit()' "$SECRETARY_DB"
run review-notes 1 -F "$T/notes"; rc=$?
st=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT status FROM items WHERE id=1").fetchone()[0])' "$SECRETARY_DB")
check "9 deferred review: notes posted, item done, card closed" '[ $rc -eq 0 ] && [ "$st" = done ] && grep -q "issues/41/comments" "$GHLOG" && grep -q "issue close 41" "$GHLOG"'

# 7. done without notes is refused, with the usage (#1232)
fresh f
echo '[{"number":41,"title":"Deep GitHub review"}]' > "$ISSUES"
$S review-due >/dev/null
run "done" 1; rc=$?
st=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT status FROM items WHERE id=1").fetchone()[0])' "$SECRETARY_DB")
check "7 done without notes: refused with usage, item open" '[ $rc -eq 2 ] && [[ "$err" == *"secretary review-notes 1 -F FILE"* ]] && [ "$st" = waiting ] && [ ! -s "$GHLOG" ]'
run "done" 1 "some text"; rc=$?
check "7b done with text also refused" '[ $rc -eq 2 ]'

# 8. review-notes on a non-review item is refused
$S add-local chat "hello" "body" >/dev/null
run review-notes 2 -F "$T/notes"; rc=$?
check "8 not a review item: refused" '[ $rc -eq 2 ] && [[ "$err" == *"not a review item"* ]]'

# 6. checklist text says so
$S review-due >/dev/null; out=$($S next)
check "6 checklist: closing the item closes the card" '[[ "$out" == *"closing the item closes the card"* ]] && [[ "$out" == *"review-notes ID -F FILE"* ]]'

echo "pass $pass fail $fail"
[ "$fail" -eq 0 ]
