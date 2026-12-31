#!/bin/bash
# #3690: secretary done calls board sync-now only when the task line
# shellcheck disable=SC2016
# changed or items were handed over. Stub board logs argv. No network.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (sync calls: $(syncs))"; fail=$((fail+1)); fi; }
printf '#!/bin/sh\necho "$*" >> "%s/board.log"\n' "$T" > "$T/board"
chmod +x "$T/board"; : > "$T/board.log"
export CLAUDE_AGENT=claude SECRETARY_DB=$T/s.db BOARD_CMD=$T/board PAIN_CMD=true GH=false STATE_DIR=$T
S="python3 -I $ROOT/tools/secretary"
RCS="python3 -I $ROOT/modules/claude/continuous-work/record-claude-status.py"
syncs() { grep -c '^sync-now' "$T/board.log"; }
$RCS --task "#50 main work"
# case 1: 20 closes, nothing given, line unchanged -> no sync
for i in $(seq 1 20); do
  $S add-local chat "c$i" "hi" >/dev/null
  id=$($S add-local chat "d$i" "hi" | sed -n 's/.*item \([0-9]*\).*/\1/p')
  $S "done" "$id" "answered on #1" >/dev/null 2>&1
done
check "1 20 closes, line unchanged: no sync-now" '[ "$(syncs)" = 0 ]'
# case 2: hand-off, then closing the last given item restores the task
$S add-local chat "given" "hi" >/dev/null
$S next >/dev/null 2>&1
$RCS --hand "#7 reading your comment"
: > "$T/board.log"
ids=$(python3 -I -c 'import sqlite3,sys;print(*[r[0] for r in sqlite3.connect(sys.argv[1]).execute("select id from items where status=\"given\"")])' "$T/s.db")
for id in $ids; do $S "done" "$id" "answered on #1" >/dev/null 2>&1; done
check "2 last given closed, line changed: 1 sync-now" '[ "$(syncs)" = 1 ] && [ "$($RCS --current)" = "#50 main work" ]'
# case 3: items handed over by focus_board -> still one sync-now
export SECRETARY_DB=$T/s3.db
cat > "$T/gh.real" <<'G'
#!/usr/bin/env python3
import json, sys
a = sys.argv[1:]
if a[:1] == ["api"] and "/issues?" in a[1]:
    L = ([{"id": 1, "number": 9, "title": "Fix it", "body": "b",
        "created_at": "2099-01-01T00:00:00Z", "labels": [], "user": {"type": "User"},
        "author_association": "OWNER"}])
    print(json.dumps([L] if "--slurp" in a else L))
else:
    print("[[]]" if "--slurp" in a else "[]")
G
printf '#!/bin/sh\n[ -f "%s/on" ] && exec %s/gh.real "$@"\necho "[]"\n' "$T" "$T" > "$T/gh"
chmod +x "$T/gh" "$T/gh.real"; export GH=$T/gh REPO=o/r
$RCS --task "#50 main work"; : > "$T/board.log"
$S collect >/dev/null 2>&1; touch "$T/on"; $S collect >/dev/null 2>&1; $S next >/dev/null 2>&1
check "3 next hands items over: 1 sync-now" '[ "$(syncs)" = 1 ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
