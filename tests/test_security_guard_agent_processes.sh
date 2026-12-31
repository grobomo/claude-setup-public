#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# check-agent-processes (#4413): a normal list is clean, one extra
# claude process under a wrong account gives exactly one finding, an
# operator rule passes it, a failing host is a finding. #4421: roster
# hosts are asked by default, wrapped agents count, and a worker account
# on a host the roster does not place it on is a finding.
D=$(cd "$(dirname "$0")/.." && pwd)
C=$D/modules/monitoring/security-guard/check-agent-processes
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export GUARD_STATE=$T/st
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1: $out"; fail=$((fail+1)); fi; }
cat > "$T/ok" <<'P'
claude     10 /usr/bin/claude -p x
claude3    11 timeout 9 claude -p y
claude3    12 claude -p y
root        1 /sbin/init
bob        13 vim claude.txt
P
out=$($C --ps-file "$T/ok"); rc=$?
check "normal run: clean, rc 0" '[ $rc = 0 ] && [[ $out == *clean* ]]'
cp "$T/ok" "$T/bad"; echo 'mallory   99 /usr/bin/claude --x' >> "$T/bad"
out=$($C --ps-file "$T/bad"); rc=$?
check "extra process: rc 1, one finding" '[ $rc = 1 ] && [ "$(echo "$out" | grep -c "^agent-process")" = 1 ]'
check "finding names the account" '[[ $out == *local:mallory* ]]'
printf '{"manager_accounts":["claude"],"operator":[{"user":"mallory","host":"local","reason":"hand session","ref":"#1"}]}' > "$T/r.json"
out=$(AGENT_RULES=$T/r.json $C --ps-file "$T/bad"); rc=$?
check "operator rule with reason passes it" '[ $rc = 0 ]'
printf '{"manager_accounts":["claude"],"operator":[{"user":"mallory","host":"local"}]}' > "$T/r2.json"
out=$(AGENT_RULES=$T/r2.json $C --ps-file "$T/bad"); rc=$?
check "rule without reason or ref does not pass" '[ $rc = 1 ]'
printf 'h1 x 1\n' > "$T/ro"; printf '#!/bin/sh\nexit 255\n' > "$T/ssh"; chmod +x "$T/ssh"
out=$(ROUTE_ROSTER=$T/ro ROUTE_SSH=$T/ssh $C --hosts); rc=$?
: "$rc"  # read in the eval below (SC2034)
check "unreachable host is a finding" '[ $rc = 1 ] && [[ $out == *h1:unreadable* ]]'
printf 'h1 claude3 1\n' > "$T/ro3"
printf '#!/bin/sh\necho "$@" >> %s/ssh.log\nprintf "claude3 20 claude -p z\\n"\n' "$T" > "$T/ssh3"; chmod +x "$T/ssh3"
out=$(ROUTE_ROSTER=$T/ro3 ROUTE_SSH=$T/ssh3 $C --ps-file "$T/ok"); rc=$?
check "default asks roster hosts (no flag)" 'grep -q "^h1 " "$T/ssh.log"'
check "worker on its own host is clean, the same worker here is not" '[ $rc = 1 ] && [[ $out == *"local:claude3"*"wrong host"* ]] && [[ $out != *h1:claude3* ]]'
: > "$T/ssh.log"
out=$(ROUTE_ROSTER=$T/ro3 ROUTE_SSH=$T/ssh3 $C --local)
check "--local asks no remote host" '[ ! -s "$T/ssh.log" ]'
printf 'eve 30 timeout 9 claude -p q\neve 31 node /opt/x/claude --print\n' > "$T/wrap"
out=$($C --ps-file "$T/wrap"); rc=$?
check "wrapped agent processes are found" '[ $rc = 1 ] && [ "$(echo "$out" | grep -c "^agent-process")" = 2 ]'
out=$(python3 -I "$D/modules/monitoring/security-guard/check-security-drift.py" verify-log)
check "log chain still verifies" '[[ $out == *ok* ]] || [ -z "$out" ]'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
