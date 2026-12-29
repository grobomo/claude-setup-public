#!/bin/bash
# manager-running + check-manager-session alarm (#3922). Fake claude =
# shellcheck disable=SC2034,SC2016,SC2155,SC2164
# a copy of bash under another comm name; fake gh keeps issues in a file.
H=$(cd "$(dirname "$0")/../../../.." && pwd)
MR=$H/modules/claude/continuous-work/manager-running
CM=$H/modules/monitoring/heartbeat/check-manager-session.py
T=$(mktemp -d); PIDS=
trap 'kill $PIDS 2>/dev/null; rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
export CLAUDE_LOCK=$T/lock CLAUDE_COMM=fakeclaude CLAUDE_UID=$(id -u)
cp "$(command -v bash)" "$T/fakeclaude"
fake() { "$T/fakeclaude" -c 'sleep 60; true' "$@" >/dev/null 2>&1 & PIDS="$PIDS $!"; LP=$!
  for _ in $(seq 50); do [ "$(cat /proc/$LP/comm 2>/dev/null)" = fakeclaude ] && break; sleep 0.1; done; }
cat > "$T/gh" <<'G'
#!/bin/bash
echo "$*" >> "$CALLS"
case "$*" in *"-X POST"*) echo '{"number": 7}';; esac
G
chmod +x "$T/gh"; export GH=$T/gh CALLS=$T/calls HEARTBEAT_REPO=o/r BOOT_TIME=0
export NOTIFY_LOGIN=owner HOME=$T
alarm() { rm -rf "$T/st"; : > "$CALLS"
  STATE_DIR=$T/st NOW=1000000 DOWN_MAX_MIN=15 python3 -I "$CM" >/dev/null 2>&1
  STATE_DIR=$T/st NOW=$((1000000+1000)) DOWN_MAX_MIN=15 python3 -I "$CM" 2>&1; }
check "none: no process" '[ "$("$MR")" = none ]'
out=$(alarm); check "none: issue opened, body without cc" 'grep -q "issues -X POST" $CALLS && ! grep -q "cc @" $CALLS && [[ "$out" == *"opened alert"* ]]'
( exec 9>"$CLAUDE_LOCK"; flock 9; exec sleep 60 ) >/dev/null 2>&1 & PIDS="$PIDS $!"; sleep 0.3
check "lock held: lock" '[ "$("$MR")" = lock ]'
out=$(alarm); check "lock held: live, no issue" '! grep -q POST $CALLS && [[ "$out" == *"manager session live"* ]]'
kill $PIDS; PIDS=; sleep 0.2
fake; check "lockless claude: lockless PID" '[ "$("$MR")" = "lockless $LP" ]'
out=$(alarm); check "lockless claude: live, no issue" '! grep -q POST $CALLS && [[ "$out" == *"manager session live"* ]]'
kill $LP; PIDS=; sleep 0.2
fake -p; check "claude -p only: none" '[ "$("$MR")" = none ]'
out=$(alarm); check "claude -p only: issue opened" 'grep -q POST $CALLS'
fake --print; check "claude --print only: none" '[ "$("$MR")" = none ]'
printf 'sleep 60\n' > "$T/daemon"; (cd "$T"; exec "$T/fakeclaude" daemon) >/dev/null 2>&1 & PIDS="$PIDS $!"; sleep 0.5
check "claude daemon only: none" '[ "$("$MR")" = none ]'
export CLAUDE_UID=99999; fake x
check "other uid's claude: none" '[ "$("$MR")" = none ]'
out=$(alarm); check "other uid: issue opened" 'grep -q POST $CALLS'
echo "---"; echo "passed $pass, failed $fail"; [ $fail = 0 ]
