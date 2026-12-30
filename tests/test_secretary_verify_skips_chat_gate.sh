#!/bin/bash
# #4298: a given chat item tagged new refuses a manager say, but
# not the merge-sweep's verify post (SECRETARY_SPEAKER=router).
# shellcheck disable=SC2016,SC2034  # eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
printf '#!/bin/bash\necho "{}"\n' > "$T/gh"; chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD=
S=$ROOT/tools/secretary
ID=$($S add-local chat "chat (new issue?): idle" $'User: workers idle' | sed -n 's/.*item //p')
python3 -I -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute(\"UPDATE items SET status='given' WHERE id=\"+sys.argv[2]);c.commit()" "$T/s.db" "$ID"
out=$($S say --no-ask o/r#4213 'Steps.' 2>&1); rc=$?
check "V1 manager say, given new chat: refused" '[ $rc -eq 2 ] && [[ "$out" == *"tagged new"* ]]'
out=$(SECRETARY_SPEAKER=router $S say --no-ask o/r#4213 'Steps.' 2>&1); rc=$?
check "V2 merge-sweep speaker: posts" '[ $rc -eq 0 ] && [[ "$out" == *"queued for GitHub"* ]]'
out=$(SECRETARY_SPEAKER=other $S say --no-ask o/r#4213 'Steps.' 2>&1); rc=$?
check "V3 any other value: still refused" '[ $rc -eq 2 ]'
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
