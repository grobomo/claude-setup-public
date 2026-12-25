#!/bin/bash
# firewall hook -> master-log: agent-firewall.denied (#2968).
# shellcheck disable=SC2034,SC2016  # OUT is read inside eval strings
H=$(cd "$(dirname "$0")/.." && pwd)/modules/agent-firewall/hooks/firewall-pretooluse.py
ML=$(cd "$(dirname "$0")/.." && pwd)/tools/master-log
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export MASTER_LOG_DIR=$T/ml FIREWALL_HOOK_LOG=$T/hook.log
export MASTER_LOG_CMD=$ML
J=$MASTER_LOG_DIR/master.jsonl
F=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; F=1; fi; }
D='{"tool_name":"WebFetch","tool_input":{"url":"http://x.test/SECRETPAYLOAD"}}'
A='{"tool_name":"Bash","tool_input":{"command":"ls"}}'
OUT=$(echo "$D" | python3 -I "$H")
chk "1 deny printed" 'echo "$OUT" | grep -q "\"deny\""'
chk "2 one line, kind, level 1, subject" \
  '[ "$(wc -l <"$J")" = 1 ] && grep -q "agent-firewall.denied" "$J" && grep -q "\"level\": *1" "$J" && grep -q "\"subject\": *\"WebFetch\"" "$J"'
chk "3 no payload text in log" '! grep -q SECRETPAYLOAD "$J"'
echo "$A" | python3 -I "$H" >"$T/a.out"
chk "4 allow prints nothing, writes no line" '[ ! -s "$T/a.out" ] && [ "$(wc -l <"$J")" = 1 ]'
OUT=$(echo "$D" | MASTER_LOG_CMD=/nonexistent python3 -I "$H")
chk "5 missing writer: deny still printed" 'echo "$OUT" | grep -q "\"deny\""'
printf '#!/bin/sh\nexit 3\n' >"$T/bad"; chmod +x "$T/bad"
OUT=$(echo "$D" | MASTER_LOG_CMD=$T/bad python3 -I "$H")
chk "6 failing writer: deny still printed" 'echo "$OUT" | grep -q "\"deny\""'
exit $F
