#!/bin/sh
# Tests record-claude-status.py (#132): status file per instance.
# shellcheck disable=SC2015  # ok/bad always return 0
H=$(cd "$(dirname "$0")/.." && pwd)/record-claude-status.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR="$T" CLAUDE_STATUS_NAME=c1
F=$T/status/c1.json
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }
hook() { printf '%s' "$1" | python3 -I "$H"; }
txt() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["text"])' "$F"; }

if out=$(hook '{"tool_name":"Bash","tool_input":{"command":"rm x","description":"Run the e2e test (#68)"}}'); then
  [ -z "$out" ] && ok || bad "output: $out"
else bad "exit"; fi
[ "$(txt)" = "Run the e2e test (#68)" ] && ok || bad "bash: $(txt)"
grep -q "rm x" "$F" && bad "command text leaked" || ok
[ "$(stat -c %a "$T/status")" = 700 ] && ok || bad "dir mode"

hook '{"tool_name":"Edit","tool_input":{"file_path":"/home/u/secret/app.py"}}'
[ "$(txt)" = "Editing app.py" ] && ok || bad "edit: $(txt)"
grep -q /home/u "$F" && bad "full path leaked" || ok

# small tools keep the previous line
hook '{"tool_name":"ToolSearch","tool_input":{"query":"x"}}'
[ "$(txt)" = "Editing app.py" ] && ok || bad "kept: $(txt)"

# Bash with no description: generic line, never a stale one
hook '{"tool_name":"Bash","tool_input":{"command":"cat x"}}'
[ "$(txt)" = "Running a command" ] && ok || bad "nodesc: $(txt)"

long=$(printf 'a%.0s' $(seq 1 200))
hook "{\"tool_name\":\"Bash\",\"tool_input\":{\"description\":\"$long\"}}"
[ "$(txt | wc -c)" = 81 ] && ok || bad "cut to 80"

hook 'not json' && ok || bad "bad json must exit 0"
chmod 500 "$T/status"
hook '{"tool_name":"Bash","tool_input":{"description":"x"}}' &&
  ok || bad "unwritable dir must exit 0"
chmod 700 "$T/status"

# task line (#132): tools/doing -> NAME.task, "#N" first
TK=$T/status/c1.task
D=$(cd "$(dirname "$H")/../../.." && pwd)/tools/doing
"$D" "#138  Investigating   SSH" && ok || bad "doing exit"
python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));sys.exit(d["task"]!="#138 Investigating SSH")' "$TK" && ok || bad "task text"
[ "$(txt)" != "#138 Investigating SSH" ] && ok || bad "task wrote step file"
"$D" "no issue" 2>/dev/null && bad "no #N accepted" || ok
"$D" 2>/dev/null && bad "no args accepted" || ok
[ -f "$TK" ] && ok || bad "bad call removed task"
"$D" "" && [ ! -f "$TK" ] && ok || bad "clear"
"$D" "" && ok || bad "clear twice"

echo "test_record_claude_status: passed $pass, failed $fail"
[ "$fail" = 0 ]
