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

out=$(hook '{"tool_name":"Bash","tool_input":{"command":"rm x","description":"Run the e2e test (#68)"}}')
[ $? = 0 ] && [ -z "$out" ] && ok || bad "exit/output"
[ "$(txt)" = "Run the e2e test (#68)" ] && ok || bad "bash: $(txt)"
grep -q "rm x" "$F" && bad "command text leaked" || ok
[ "$(stat -c %a "$T/status")" = 700 ] && ok || bad "dir mode"

hook '{"tool_name":"Edit","tool_input":{"file_path":"/home/u/secret/app.py"}}'
[ "$(txt)" = "Editing app.py" ] && ok || bad "edit: $(txt)"
grep -q /home/u "$F" && bad "full path leaked" || ok

# small tools keep the previous line
hook '{"tool_name":"ToolSearch","tool_input":{"query":"x"}}'
[ "$(txt)" = "Editing app.py" ] && ok || bad "kept: $(txt)"

long=$(printf 'a%.0s' $(seq 1 200))
hook "{\"tool_name\":\"Bash\",\"tool_input\":{\"description\":\"$long\"}}"
[ "$(txt | wc -c)" = 81 ] && ok || bad "cut to 80"

hook 'not json'; [ $? = 0 ] && ok || bad "bad json must exit 0"
chmod 500 "$T/status"
hook '{"tool_name":"Bash","tool_input":{"description":"x"}}'
[ $? = 0 ] && ok || bad "unwritable dir must exit 0"
chmod 700 "$T/status"

echo "test_record_claude_status: passed $pass, failed $fail"
[ "$fail" = 0 ]
