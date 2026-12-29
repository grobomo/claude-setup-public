#!/bin/bash
# #4135: a clone missing status_log.py must still save status; a stale
# remote status file with a running route must raise pain.
. "$(dirname "$0")/lib/hermetic-header.sh"
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }

# 1. hook in a clone copy WITHOUT status_log.py
H=$D/modules/claude/continuous-work
mkdir -p "$T/cw"; cp "$H/record-claude-status.py" "$T/cw/"
echo '{"tool_name":"Bash","tool_input":{"description":"Doing x"}}' |
  STATE_DIR=$T/st CLAUDE_STATUS_NAME=w1 python3 -I "$T/cw/record-claude-status.py"
grep -q 'Doing x' "$T/st/status/w1.json" 2>/dev/null \
  && ok "status saved without status_log.py" \
  || no "status lost without status_log.py"
STATE_DIR=$T/st CLAUDE_STATUS_NAME=w1 python3 -I "$T/cw/record-claude-status.py" --task "#1 Hi"
grep -q '#1 Hi' "$T/st/status/w1.task" 2>/dev/null \
  && ok "task saved without status_log.py" || no "task lost"

# 2. alarm
C=$D/tools/check-remote-worker-status
printf 'h1.example w1 2\n' >"$T/roster"
printf '#!/bin/sh\necho "$@" >>%s/pain.log\n' "$T" >"$T/pain"; chmod +x "$T/pain"
printf '#!/bin/sh\ncat %s/reply\n' "$T" >"$T/fakessh"; chmod +x "$T/fakessh"
export ROUTE_ROSTER=$T/roster ROUTE_SSH=$T/fakessh PAIN_CMD=$T/pain
now=$(date +%s)
mk() { # $1 = status time, $2 = route state
  printf '{"user":"w1","routes":[{"card":7,"state":"%s"}],"status":"{\\"time\\": %s}"}\n' "$2" "$1" >"$T/reply"
  : >"$T/pain.log"
  out=$(python3 -I "$C" 2>&1); rc=$?; }
mk $((now - 7200)) running
[ $rc = 1 ] && echo "$out" | grep -q 'w1@h1.example status stale' \
  && grep -q tool_crash "$T/pain.log" \
  && ok "stale + running -> 1, pain raised" || no "stale ($rc: $out)"
mk $((now - 60)) running
[ $rc = 0 ] && [ ! -s "$T/pain.log" ] && ok "fresh -> 0, no pain" || no "fresh ($rc: $out)"
mk $((now - 7200)) 'done'
[ $rc = 0 ] && ok "stale but idle -> 0" || no "idle ($rc: $out)"
exit $fail
