#!/bin/sh
# Tests for tools/check-remote-worker-status (#833). Fake ssh, temp dirs.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
C=${CHECK_TOOL:-$D/tools/check-remote-worker-status}
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
printf 'h1.example w1 2\nh1.example w2 2\nh2.example w3 1\n' >"$T/roster"
export ROUTE_ROSTER=$T/roster ROUTE_SSH=$T/fakessh
fake() { printf '#!/bin/sh\necho "$@" >>%s/ssh.log\n%s\n' "$T" "$1" >"$T/fakessh"; chmod +x "$T/fakessh"; }
run() { : >"$T/ssh.log"; out=$(python3 -I "$C" 2>&1); rc=$?; }

fake 'for u in w1 w2 w3; do echo "{\"user\":\"$u\",\"routes\":[],\"status\":{\"s\":1}}"; done'
run
[ $rc = 0 ] && grep -q 'ctl@h1.example status' "$T/ssh.log" \
  && grep -q 'ctl@h2.example status' "$T/ssh.log" \
  && ok "all set -> 0, both hosts asked" || no "all set ($rc: $out)"

fake 'echo "{\"user\":\"w1\",\"routes\":[],\"status\":{\"s\":1}}"; echo "{\"user\":\"w2\",\"routes\":[],\"status\":null}"; echo "{\"user\":\"w3\",\"routes\":[],\"status\":{}}"'
run
[ $rc = 1 ] && echo "$out" | grep -q '^w2@h1.example' \
  && echo "$out" | grep -q '"status":null' \
  && ! echo "$out" | grep -q '^w1@' \
  && ok "null status -> 1, names user + raw reply" || no "null ($rc: $out)"

fake 'echo "{\"user\":\"w1\",\"routes\":[],\"status\":{\"s\":1}}"'
run
[ $rc = 1 ] && echo "$out" | grep -q 'w2@h1.example.*no reply line' \
  && ok "missing user -> 1" || no "missing ($rc: $out)"

fake 'exit 255'
run
[ $rc = 2 ] && echo "$out" | grep -q 'ssh exit 255' \
  && ok "ssh down -> 2" || no "ssh down ($rc: $out)"

fake 'echo garbage'
run
[ $rc = 2 ] && ok "non-JSON -> 2" || no "non-JSON ($rc: $out)"

: >"$T/roster"; fake 'true'
run
[ $rc = 2 ] && ok "empty roster -> 2" || no "empty roster ($rc: $out)"

# mixed roster: local lines are not ssh hosts
printf 'local c2 1\nlocal c3 1\nh1.example w1 2\n' >"$T/roster"
fake 'echo "{\"user\":\"w1\",\"routes\":[],\"status\":{\"s\":1}}"'
run
[ $rc = 0 ] && ! grep -q 'ctl@local' "$T/ssh.log" \
  && grep -q 'ctl@h1.example status' "$T/ssh.log" \
  && ok "mixed roster: local skipped -> 0" || no "mixed ($rc: $out)"

printf 'local c2 1\n' >"$T/roster"
run
[ $rc = 2 ] && ok "only local -> 2" || no "only local ($rc: $out)"

# output cap: 30 workers all null
for i in $(seq 1 30); do echo "h1.example u$i 1"; done >"$T/roster"
fake 'for i in $(seq 1 30); do echo "{\"user\":\"u$i\",\"status\":null}"; done'
run
n=$(echo "$out" | wc -l)
[ $rc = 1 ] && [ "$n" -le 20 ] && ok "output capped at 20 lines ($n)" || no "cap ($rc, $n lines)"

exit $fail
