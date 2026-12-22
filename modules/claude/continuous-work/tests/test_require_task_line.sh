#!/bin/bash
# Tests require-task-line.py (#571): with no task line, edits and
# most commands are denied; card commands run; a set task line,
# headless runs and bad input are allowed.
# shellcheck disable=SC2016
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
H=$D/require-task-line.py
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T CLAUDE_STATUS_NAME=mgr TASK_LINE_HEADLESS=0
export CUTOVER_STATE=$T/cs  # #1925: never read the live switch
mkdir -p "$T/status"
fail=0
run() { # want tool input-json
  got=0
  printf '{"tool_name":"%s","tool_input":%s}' "$2" "$3" \
    | python3 -I "$H" 2>/dev/null || got=$?
  if [ "$got" = "$1" ]; then echo "ok   $2 $3"
  else echo "FAIL want $1 got $got: $2 $3"; fail=1; fi
}
bash_() { run "$1" Bash "{\"command\":$(printf '%s' "$2" \
  | python3 -c 'import json,sys;print(json.dumps(sys.stdin.read()))')}"; }
# no task file
run 2 Edit '{"file_path":"/x"}'
run 2 Write '{"file_path":"/x"}'
run 2 Agent '{"prompt":"x"}'
bash_ 2 'ls /'
bash_ 0 'tools/doing "#5 x"'
bash_ 0 'cd ~/r; tools/board cards-json'
bash_ 0 'gh issue view 5 --repo o/r'
bash_ 0 'git status && git log --oneline -3'
bash_ 0 'git -C /r log -1'
bash_ 2 'tools/doing "#5 x"; rm -rf /tmp/y'
bash_ 2 'tools/board cards-json | python3 -c "x"'
bash_ 0 'tools/secretary next 2>&1 | head -30'
bash_ 2 'echo "tools/doing x"'
# #718: quoted arg plus redirect
bash_ 0 'cd ~/r; tools/doing "#700 x" 2>&1 | tail -1'
bash_ 0 'tools/doing "#700 x" >/dev/null 2>&1'
bash_ 0 'tools/doing "a; rm y"'
bash_ 2 'cd x; rm -f y'
bash_ 2 'tools/doing "x" 2>&1; rm -f y'
bash_ 2 'tools/doing "x" > /etc/y'
bash_ 2 'tools/doing "x" 2>&1 | rm y'
bash_ 2 'tools/doing "$(rm y)" 2>&1'
bash_ 2 'tools/doing "x" 2>&1 rm y'
# empty task line (tools/doing "")
echo '{"time":1,"task":""}' >"$T/status/mgr.task"
run 2 Edit '{"file_path":"/x"}'
# broken file
echo 'nope' >"$T/status/mgr.task"
run 2 Edit '{"file_path":"/x"}'
# task set
echo '{"time":1,"task":"#5 x"}' >"$T/status/mgr.task"
run 0 Edit '{"file_path":"/x"}'
bash_ 0 'ls /'
# headless, no task
rm "$T/status/mgr.task"
TASK_LINE_HEADLESS=1 run 0 Edit '{"file_path":"/x"}'
# #1925: board switch new/retired -> no task line needed; old, no
# file or an unreadable word keeps the rules
mkdir -p "$T/cs/cutover"
echo new > "$T/cs/cutover/board"
bash_ 0 'ls /'
run 0 Edit '{"file_path":"/x"}'
echo retired > "$T/cs/cutover/board"
run 0 Agent '{"prompt":"x"}'
echo old > "$T/cs/cutover/board"
bash_ 2 'ls /'
run 2 Edit '{"file_path":"/x"}'
echo garbage > "$T/cs/cutover/board"
bash_ 2 'ls /'
rm -rf "$T/cs"
bash_ 2 'ls /'
# bad hook input -> fail open
got=0; echo 'not json' | python3 -I "$H" 2>/dev/null || got=$?
if [ "$got" = 0 ]; then echo "ok   bad input"
else echo "FAIL bad input got $got"; fail=1; fi
echo "fail=$fail"
exit $fail
