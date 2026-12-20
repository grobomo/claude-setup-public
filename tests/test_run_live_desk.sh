#!/usr/bin/env bash
# Tests #1328: run-live-desk --once lists new user comments once,
# skips bots and other authors, makes no API call when nothing is
# watched. Stub gh and stub watching.
# Usage: bash tests/test_run_live_desk.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH=$T/gh WATCHING_CMD=$T/watching STATE_DIR=$T/sd REPO=O/R
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'STUB'
#!/usr/bin/env bash
D=$(dirname "$0")
echo "$*" >> "$D/log"
cat "$D/comments.json"
STUB
cat > "$T/watching" <<'STUB'
#!/usr/bin/env bash
cat "$(dirname "$0")/watched"
STUB
printf '#!/bin/sh\necho "{\\"session_id\\":\\"S\\"}"\n' > "$T/claude"
export CLAUDE_CMD=$T/claude
chmod +x "$T/gh" "$T/watching" "$T/claude"
run() { out=$("$ROOT/tools/run-live-desk" --once 2>&1); }
c() { printf '{"id":%s,"author_association":"%s","user":{"type":"%s"},"body":"%s"}' "$@"; }

echo "" > "$T/watched"
echo "[]" > "$T/comments.json"
run
check "no watched card: no API call" '[ ! -e "$T/log" ] && [ -z "$out" ]'

echo "#7" > "$T/watched"
echo "[$(c 1 OWNER User old)]" > "$T/comments.json"
run
check "first sight: old comment not printed" '[ -z "$out" ] && grep -q issues/7/comments "$T/log"'

echo "[$(c 1 OWNER User old),$(c 2 OWNER User 'hi there'),$(c 3 NONE User other),$(c 4 OWNER Bot robot)]" > "$T/comments.json"
run
check "new user comment listed" '[ "$out" = "#7 comment 2: hi there" ]'
run
check "listed once only" '[ -z "$out" ]'

echo "[$(c 5 OWNER User 'a\nb')]" > "$T/comments.json"
run
check "newline flattened" '[ "$out" = "#7 comment 5: a b" ]'
echo "[$(c 6 OWNER User '[claude] hi'),$(c 7 OWNER User real)]" > "$T/comments.json"
run
check "[claude] reply from OWNER not listed" '[ "$out" = "#7 comment 7: real" ]'

echo "[[$(c 8 OWNER User p1)],[$(c 9 OWNER User p2)]]" > "$T/comments.json"
run
check "two slurped pages flattened" '[ "$out" = "#7 comment 8: p1
#7 comment 9: p2" ]'
check "gh called with --slurp" 'grep -q -- "--paginate --slurp" "$T/log"'
echo "== $pass passed, $fail failed"
[ "$fail" = 0 ]
