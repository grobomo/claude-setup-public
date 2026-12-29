#!/bin/bash
# #4001: the secretary's hand-off line fits the item kind (run item,
# comment, worker flag), a closed card is never named, done restores
# the old line, and the transcript timer replaces only words the timer
# or the secretary wrote, never tools/doing words. Fake gh, no board.
# shellcheck disable=SC2016,SC2034
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# fake gh: "api repos/o/r/issues/N" -> closed when $T/closed lists N
cat > "$T/gh" <<'G'
#!/bin/sh
case $2 in
  repos/*/issues/*) n=${2##*/}
    if grep -qx "$n" "$T/closed" 2>/dev/null; then echo '{"state":"closed"}'; else echo '{"state":"open"}'; fi ;;
  *) exit 1 ;;
esac
G
chmod +x "$T/gh"
export T CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db BOARD_CMD=true PAIN_CMD=true
export CLAUDE_STATUS_NAME=t1 BOARD_SNAPSHOT=$T/none
S="python3 -I $ROOT/tools/secretary"
RCS="python3 -I $ROOT/modules/claude/continuous-work/record-claude-status.py"
TK=$T/status/t1.task
tk() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["task"])' "$TK" 2>/dev/null; }
$S status >/dev/null
add() {  # add KIND ISSUE TITLE BODY: one waiting item
  python3 -I - "$SECRETARY_DB" "$@" <<'P'
import sqlite3, sys
db, kind, n, t, b = sys.argv[1:6]
c = sqlite3.connect(db)
c.execute("INSERT INTO items(gh_key,kind,issue,title,body,created,repo) VALUES(?,?,?,?,?,'2020-01-01T00:00:00Z','o/r')",
          (f"{kind}:{n}:{t}", kind, int(n), t, b))
c.commit()
P
}
nextid() { out=$($S next); id=$(echo "$out" | sed -n 's/^ITEM \([0-9]*\).*/\1/p'); }
start() { STATE_DIR=$T $RCS --task "#50 main work"; }

# 1 run item: gsu named, card of the run
start; add run 71 "gsu run 2026-12-28 finished: check failed" "stopped at a check"; nextid
check "1 run item: '#71 gsu run result: check failed'" '[ "$(tk)" = "#71 gsu run result: check failed" ]'
$S "done" "$id" ok >/dev/null
check "1b done restores the old line (#132)" '[ "$(tk)" = "#50 main work" ]'

# 2 run item for a closed card: never named; the queue card instead
echo 72 > "$T/closed"
add run 72 "gsu run 2026-12-28 finished: check failed" "x"; nextid
check "2 closed card not named, gsu is" '[ "$(tk)" = "#700 gsu run result: check failed" ] && ! tk | grep -q "#72"'
$S "done" "$id" ok >/dev/null
check "2b done restores" '[ "$(tk)" = "#50 main work" ]'

# 3 plain comment keeps 'reading your comment'
add comment 73 "Some card" "please change it"; nextid
check "3 comment: '#73 reading your comment'" '[ "$(tk)" = "#73 reading your comment" ]'
$S "done" "$id" ok >/dev/null

# 4 worker flag
add comment 74 "Fix thing" "FLAG: can't do: needs sudo"; nextid
check "4 flag: '#74 worker flag: ...'" '[[ "$(tk)" == "#74 worker flag: Fix thing" ]]'
$S "done" "$id" ok >/dev/null
check "4b done restores" '[ "$(tk)" = "#50 main work" ]'

# 5 a worker's card is not named either (lesson 818)
printf '%s\n' "#75 [Now] Worker card {claude2}" > "$T/board-snapshot.txt"
BOARD_SNAPSHOT=$T/board-snapshot.txt add run 75 "gsu run x finished: ok" "x"
BOARD_SNAPSHOT=$T/board-snapshot.txt nextid
check "5 worker's card not named" '[ "$(tk)" = "#700 gsu run result: ok" ]'
$S "done" "$id" ok >/dev/null

# 6 timer vs doing words (fake claude answers "#50 Other work")
mkdir -p "$T/proj/-x-p"; export CLAUDE_PROJECTS=$T/proj PROJECT_DIR=/x/p
printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"text","text":"working"}]}}' > "$T/proj/-x-p/s.jsonl"
printf '#!/bin/sh\necho "{\\"type\\":\\"result\\",\\"result\\":\\"#50 Other work\\"}"\n' > "$T/fc"; chmod 700 "$T/fc"
export CLAUDE_CMD=$T/fc STATE_DIR=$T
W="python3 -I $ROOT/modules/claude/continuous-work/write-task-line-from-transcript.py"
start
out=$($W)
check "6 tools/doing words survive a timer run" '[ "$(tk)" = "#50 main work" ]'
rm -f "$T/status/t1.task-writer" "$T"/status/t1.task-writer*; touch "$T/proj/-x-p/s.jsonl"
TASK_BY=secretary STATE_DIR=$T $RCS --task "#50 Old title"
rm -f "$T"/status/t1.task-writer*; echo more >> "$T/proj/-x-p/s.jsonl"
out=$($W)
check "6b a secretary-written same-card phrase is replaced" '[ "$(tk)" = "#50 Other work" ]'
printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"text","text":"again"}]}}' >> "$T/proj/-x-p/s.jsonl"
printf '#!/bin/sh\necho "{\\"type\\":\\"result\\",\\"result\\":\\"#50 Third words\\"}"\n' > "$T/fc"
out=$($W)
check "6c a phrase the timer wrote is replaced again" '[ "$(tk)" = "#50 Third words" ]'
STATE_DIR=$T $RCS --task "#50 mine"
printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"text","text":"more"}]}}' >> "$T/proj/-x-p/s.jsonl"
out=$($W)
check "6d doing words after a timer line survive" '[ "$(tk)" = "#50 mine" ]'

# 7 a hand-off line is never replaced by the timer (by mark, no tail)
STATE_DIR=$T $RCS --hand "#50 gsu run result: ok"
printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"text","text":"x"}]}}' >> "$T/proj/-x-p/s.jsonl"
out=$($W)
check "7 hand-off kept by the timer" '[ "$(tk)" = "#50 gsu run result: ok" ] && [[ "$out" == *hand-off* ]]'
check "8 QUEUE_CARD is the duty card" 'grep -q "^DUTY_LINE = \"#700 " $ROOT/modules/claude/continuous-work/record-claude-status.py && grep -q "^QUEUE_CARD = 700" $ROOT/tools/secretary'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
