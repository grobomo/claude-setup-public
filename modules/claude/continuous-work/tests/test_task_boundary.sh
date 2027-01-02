#!/usr/bin/env bash
# #5018: task boundary restart ask in keep-working-on-stop.py.
# Usage: bash tests/test_task_boundary.sh [STOP_SCRIPT]
# shellcheck disable=SC2016,SC2034
set -u
export SESSION_HEADLESS=0 DIRECT_CHAT=0 MARK_HEADLESS=0
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/keep-working-on-stop.py}
T=$(mktemp -d); export HOME=$T
trap 'rm -rf "$T"' EXIT INT TERM
printf '#!/bin/sh\nexit 0\n' > "$T/board"; chmod +x "$T/board"; export BOARD_CMD=$T/board
printf '#!/bin/sh\n[ -f "%s/sec-out" ] && cat "%s/sec-out"\nexit 0\n' "$T" "$T" > "$T/sec"; chmod +x "$T/sec"
export SECRETARY_CMD=$T/sec
printf '#!/bin/sh\necho "ok weekly=1%% elapsed=50%%"\n' > "$T/pace"; chmod +x "$T/pace"; export PACE_CMD=$T/pace
export FLEET_BUSY_CMD="" SHIP_PROC_ROOT="$T/proc"; mkdir -p "$T/proc"
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR/status"
export TASK_BOUNDARY_TOKENS=50000 CLAUDE_STATUS_NAME=tb
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
printf '#!/bin/bash\npython3 -I "%s"\n' "$S" > "$T/claude"; chmod +x "$T/claude"
stop() { printf '%s' "$1" | "$T/claude" "Fresh session"; }
mk_tr() { printf '{"type":"user"}\n{"message":{"usage":{"input_tokens":5,"cache_read_input_tokens":%s,"cache_creation_input_tokens":0}}}\n' "$2" > "$1"; }
jt() { python3 -c 'import json,sys; print(json.dumps({"session_id":sys.argv[3],"stop_hook_active":False,"transcript_path":sys.argv[2],"last_assistant_message":sys.argv[1]}))' "$1" "$2" "$3"; }
settask() { printf '{"task": "%s", "time": %s}' "$1" "$(date +%s)" > "$STATE_DIR/status/tb.task"; }
mk_tr "$T/mid.jsonl" 90000; mk_tr "$T/tiny.jsonl" 20000
echo 0 > "$STATE_DIR/compactions"
settask "#4788 Handoff task"
out=$(stop "$(jt working "$T/mid.jsonl" tbsess01)")
check "a task running: no boundary ask" '[[ "$out" != *"TASK BOUNDARY"* ]]'
settask "#77 Manager admin 2027-01-02"
printf 'ITEM 1: user wrote\n' > "$T/sec-out"
out=$(stop "$(jt working "$T/mid.jsonl" tbsess01)")
check "b task closed + open secretary item: restart ask, not the item" '[[ "$out" == *"TASK BOUNDARY (task closed)"* && "$out" != *"ITEM 1"* ]]'
out=$(stop "$(jt working "$T/mid.jsonl" tbsess01)")
check "c asked 0 min ago: no second ask" '[[ "$out" != *"TASK BOUNDARY"* ]]'
settask "#5 Next task"; stop "$(jt working "$T/mid.jsonl" tbsess01)" >/dev/null
settask ""; echo "tbsess01 $(( $(date +%s) - 300 ))" > "$STATE_DIR/task-boundary-asked"
out=$(stop "$(jt working "$T/mid.jsonl" tbsess01)")
check "d restart 5 min ago: no ask" '[[ "$out" != *"TASK BOUNDARY"* ]]'
echo "tbsess01 $(( $(date +%s) - 700 ))" > "$STATE_DIR/task-boundary-asked"
out=$(stop "$(jt working "$T/mid.jsonl" tbsess01)")
check "e 11 min later, new task closed: ask again" '[[ "$out" == *"TASK BOUNDARY (task closed)"* ]]'
rm -f "$STATE_DIR"/task-boundary-*
out=$(stop "$(jt working "$T/mid.jsonl" tbsess02)")
check "f closed, never saw a task, item waiting: no ask (item shown)" '[[ "$out" != *"TASK BOUNDARY"* && "$out" == *"ITEM 1"* ]]'
rm -f "$T/sec-out"
out=$(stop "$(jt working "$T/mid.jsonl" tbsess02)")
check "g queue drained: ask" '[[ "$out" == *"TASK BOUNDARY (queue drained)"* ]]'
rm -f "$STATE_DIR"/task-boundary-*
out=$(stop "$(jt working "$T/tiny.jsonl" tbsess03)")
check "h small context: no ask" '[[ "$out" != *"TASK BOUNDARY"* ]]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
