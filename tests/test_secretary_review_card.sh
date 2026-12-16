#!/bin/bash
# #759: `secretary done ID` on a kind=review item closes the open card
# titled exactly "Deep GitHub review". Fake gh (logs calls), no network.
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
run() { out=$($S "$@" 2>"$T/err"); err=$(cat "$T/err"); }

# 1. review item done: the exact-title card is closed, a near title is not
fresh a
echo '[{"number":41,"title":"Deep GitHub review"},{"number":42,"title":"Deep GitHub review notes"}]' > "$ISSUES"
$S review-due >/dev/null
run "done" 1
check "1 review done: item done" '[[ "$out" == "item 1 done"* ]]'
check "1b closes #41 with a tagged one-line comment" 'grep -q "^issue close 41 -R o/r -c \[L4 claude\] Review run done (item 1)$" "$GHLOG"'
check "1c says so" '[[ "$out" == *"closed #41"* ]]'
check "1d near title #42 left open" '! grep -q "issue close 42" "$GHLOG"'

# 2. non-review item done: no gh call at all
fresh b
$S add-local chat "hello" "body" >/dev/null
run "done" 1
check "2 non-review done: no card lookup" '[[ "$out" == "item 1 done" ]] && [ ! -s "$GHLOG" ]'

# 3. no card: silent, exit 0
fresh c
echo '[]' > "$ISSUES"
$S review-due >/dev/null
run "done" 1; rc=$?
check "3 no card: exit 0, no output beyond done, no close" '[ $rc -eq 0 ] && [ "$out" = "item 1 done" ] && [ -z "$err" ] && ! grep -q "issue close" "$GHLOG"'

# 4. gh fails: warning, item still done
fresh d
$S review-due >/dev/null
out=$(FAKE_FAIL=1 $S "done" 1 2>"$T/err"); rc=$?; err=$(cat "$T/err")
st=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT status FROM items WHERE id=1").fetchone()[0])' "$SECRETARY_DB")
check "4 gh error: warning, exit 0, item done" '[ $rc -eq 0 ] && [[ "$err" == *"warning: could not close the Deep GitHub review card"* ]] && [ "$st" = done ]'

# 5. defer of a review item does not close the card
fresh e
echo '[{"number":41,"title":"Deep GitHub review"}]' > "$ISSUES"
$S review-due >/dev/null
run defer 1
check "5 defer: card stays open" '! grep -q "issue close" "$GHLOG"'

# 6. checklist text says so
$S review-due >/dev/null; out=$($S next)
check "6 checklist: closing the item closes the card" '[[ "$out" == *"closing the item closes the \"Deep GitHub review\" card"* ]]'

echo "pass $pass fail $fail"
[ "$fail" -eq 0 ]
