#!/usr/bin/env bash
# Tests for start-claude-work.sh with a stub instead of Claude (no RAM
# cost) and a private tmux server (-L), so real sessions are untouched.
# Usage: bash tests/test_start_claude_work.sh [SCRIPT]
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/start-claude-work.sh}
T=$(mktemp -d)
export CLAUDE_LOCK=$T/claude.lock STATE_DIR=$T/state PROJECT_DIR=$T TMUX_SOCKET=cwtest$$ WORK_SESSION=work
# Fake Claude process name: the tests may run under a real Claude.
export CLAUDE_COMM=cwfk$$
# Boot tagging off unless a test sets BOOT_TIME.
export BOOT_TIME=0
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      output: $out"; fail=$((fail+1)); fi; }
tm() { tmux -L "$TMUX_SOCKET" "$@"; }
# reset_tm: kill stub + tmux, then WAIT until gone (a fixed sleep
# was flaky under load: test 16 failed in a ship, 2026-12-10).
reset_tm() { pkill -f "$T/cl" 2>/dev/null; tm kill-server 2>/dev/null; i=0; while [ $i -lt 50 ] && { tm has-session 2>/dev/null || pgrep -f "$T/cl" >/dev/null; }; do sleep 0.2; i=$((i+1)); done; }
# Clean up even when interrupted (Lesson 28).
trap 'pkill -f "$T/cl" 2>/dev/null; tm kill-server 2>/dev/null; kill $(jobs -p) 2>/dev/null; rm -rf "$T"' EXIT INT TERM
# Stub "cl": takes the lock like tools/cl, records its arguments, sleeps.
cat > "$T/cl" <<STUB
#!/usr/bin/env bash
exec 9>"$CLAUDE_LOCK"; flock -n 9 || exit 1
printf '%s\n' "\$@" > "$T/args"
exec sleep 600
STUB
chmod +x "$T/cl"; export CL_CMD=$T/cl
nstarts() { wc -l < "$STATE_DIR/claude-work.starts" 2>/dev/null | tr -d ' ' || echo 0; }
stubpid() { tm list-panes -t work -F '#{pane_pid}' 2>/dev/null | head -n 1; }
alive() { [ "$(tm display -p -t work '#{pane_dead}' 2>/dev/null)" = 0 ]; }  # pane runs a program
sid() { tm display -p -t work '#{session_id}' 2>/dev/null; }

out=$(sh "$S"); rc=$?
check "1 lock free: starts session 'work'" '[ $rc -eq 0 ] && [[ "$out" == STARTED* ]] && tm has-session -t work'
check "2 fresh session (no --continue) with the start prompt" 'sleep 1; ! grep -qx -- "--continue" $T/args && grep -q "Read the SESSION FACTS" $T/args'
out=$(sh "$S")
check "3 Claude running (lock held): nothing to do" '[[ "$out" == *"nothing to do"* ]] && [ "$(nstarts)" = 1 ]'
SID1=$(sid)
# A viewer attached like the user's phone (script gives tmux a terminal;
# TERM set because CI runners have none and tmux attach then refuses).
VIEW=""
if command -v script >/dev/null; then
  sleep 60 | TERM=xterm script -qc "tmux -L $TMUX_SOCKET attach -t work" /dev/null >/dev/null 2>&1 & VIEW=$!; sleep 1
  check "3a test viewer attached" '[ "$(tm list-clients -t work | wc -l)" = 1 ]'
else
  echo "SKIP  3a/viewer: no 'script' command"
fi
kill "$(stubpid)"; sleep 1
check "3b Claude exited: session stays (dead pane), viewer stays" 'tm has-session -t work && ! alive && { [ -z "$VIEW" ] || [ "$(tm list-clients -t work | wc -l)" = 1 ]; }'
out=$(sh "$S")
check "4 Claude died: watchdog starts it again" '[[ "$out" == *STARTED* ]] && [ "$(nstarts)" = 2 ] && alive'
check "4b same tmux session reused, viewer still attached" '[ "$(sid)" = "$SID1" ] && { [ -z "$VIEW" ] || [ "$(tm list-clients -t work | wc -l)" = 1 ]; }'
[ -n "$VIEW" ] && { tm detach-client -s work 2>/dev/null; kill $VIEW 2>/dev/null; }
kill "$(stubpid)"; sleep 1; tm kill-server 2>/dev/null; sleep 1; tm new-session -d -s work sleep 600
out=$(sh "$S")
check "5 leftover session without Claude: replaced" '[[ "$out" == *"old tmux session"*STARTED* ]] && [ "$(nstarts)" = 3 ]'
kill "$(stubpid)"; sleep 1
out=$(sh "$S")
check "6 4th start within the hour: back-off + alert file" '[[ "$out" == BACKOFF* ]] && [ -s $STATE_DIR/ALERT-claude-work ] && ! alive'
rm -f "$STATE_DIR/claude-work.starts" "$STATE_DIR/ALERT-claude-work"; tm kill-server 2>/dev/null
( exec 9>"$CLAUDE_LOCK"; flock -n 9; sleep 5 ) & HOLD=$!; sleep 1
out=$(sh "$S")
check "7 interactive Claude elsewhere holds lock: no session made" '[[ "$out" == *"nothing to do"* ]] && ! tm has-session -t work 2>/dev/null'
wait $HOLD
printf '#!/bin/sh\nexit 0\n' > "$T/cl"
out=$(sh "$S"); rc=$?
check "8 Claude exits at once: error, exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"ended at once"* ]]'
check "9 every run logged" '[ "$(wc -l < $STATE_DIR/claude-work.log)" -ge 8 ]'

pkill -f "$T/cl" 2>/dev/null; tm kill-server 2>/dev/null; rm -f "$STATE_DIR/claude-work.starts"
cat > "$T/cl" <<STUB
#!/usr/bin/env bash
exec 9>"$CLAUDE_LOCK"; flock -n 9 || exit 1
exec sleep 600
STUB
touch "$STATE_DIR/PAUSE"
out=$(sh "$S")
check "10 fresh pause: not starting" '[[ "$out" == paused* ]] && ! tm has-session -t work 2>/dev/null'
touch -d "2 hours ago" "$STATE_DIR/PAUSE"
out=$(sh "$S")
check "11 pause older than 60 min: removed, starts" '[[ "$out" == *"pause expired"*STARTED* ]] && [ ! -e "$STATE_DIR/PAUSE" ]'
kill "$(stubpid)"; sleep 1
# A renamed bash (not sleep: some systems ship coreutils as one multi-call
# program that exits when renamed). "; true" keeps bash itself running
# under the fake name instead of exec-ing sleep.
cp "$(command -v bash)" "$T/fakednf"; "$T/fakednf" -c 'sleep 30; true' >/dev/null 2>&1 & FD=$!
sleep 1
pgrep -x fakednf >/dev/null || echo "      (setup problem: fake dnf not running)"
out=$(BUSY_PATTERN=fakednf sh "$S")
check "12 package manager running: not starting" '[[ "$out" == *"package manager running"* ]] && ! alive'
kill $FD 2>/dev/null
# Another Claude (fake name) running without the lock.
cp "$(command -v bash)" "$T/$CLAUDE_COMM"
"$T/$CLAUDE_COMM" -c 'sleep 30; true' >/dev/null 2>&1 & OC=$!
sleep 1
out=$(sh "$S")
check "13 another Claude running (no lock): not starting" '[[ "$out" == *"another Claude is running (pid $OC"* ]] && ! alive'
out=$(CLAUDE_UID=99999 sh "$S")
check "13b other user's Claude: ignored, starts" '[[ "$out" == *STARTED* ]]'
kill "$(stubpid)" 2>/dev/null; sleep 1
kill $OC 2>/dev/null
# Command line "cwfk daemon run", like the real one: bash runs the file
# named daemon as its script.
printf 'sleep 30; true\n' > "$T/daemon"
(cd "$T" && exec "./$CLAUDE_COMM" daemon run >/dev/null 2>&1) & OC=$!
sleep 1
out=$(sh "$S")
check "14 only a \"claude daemon\" running: starts" '[[ "$out" == *STARTED* ]]'
kill $OC 2>/dev/null
# First start after a boot: tagged "boot", not counted for back-off.
reset_tm
rm -f "$STATE_DIR/claude-work.starts" "$STATE_DIR/ALERT-claude-work"
n=$(date +%s); B=$((n-600))
printf '%s\n' $((n-1000)) $((n-900)) > "$STATE_DIR/claude-work.starts"
printf '%s boot\n' $((n-500)) >> "$STATE_DIR/claude-work.starts"
out=$(BOOT_TIME=$B sh "$S")
check "15 2 starts + 1 boot start in window: starts" '[[ "$out" == *STARTED* ]] && tail -n 1 $STATE_DIR/claude-work.starts | grep -qv boot'
reset_tm
printf '%s\n' $((n-100)) > "$STATE_DIR/claude-work.starts"
out=$(BOOT_TIME=$((n-50)) sh "$S")
check "16 first start since boot: line tagged boot" '[[ "$out" == *STARTED* ]] && tail -n 1 $STATE_DIR/claude-work.starts | grep -q " boot$"'
# #250 Stop all: the switch blocks every start; RESUME tags one
reset_tm; : > "$STATE_DIR/STOP-ALL"
out=$(sh "$S"); rc=$?
check "SA6 STOP-ALL set: no start, logged, exit 0" '[ $rc -eq 0 ] && [[ "$out" == *"STOP-ALL set"* && "$out" != *STARTED* ]] && ! tm has-session -t work 2>/dev/null'
rm -f "$STATE_DIR/STOP-ALL"; n=$(date +%s)
printf '%s\n' $((n-1000)) $((n-900)) > "$STATE_DIR/claude-work.starts"
for i in 1 2 3 4 5; do printf '%s resume\n' $((n-800+i)) >> "$STATE_DIR/claude-work.starts"; done
: > "$STATE_DIR/RESUME"; out=$(sh "$S")
check "SA7 RESUME: start tagged resume, file removed" '[[ "$out" == *STARTED* ]] && tail -n 1 $STATE_DIR/claude-work.starts | grep -q " resume$" && [ ! -e "$STATE_DIR/RESUME" ]'
reset_tm; out=$(sh "$S")
check "SA8 2 starts + 6 resume starts in the hour: plain start still allowed" '[[ "$out" == *STARTED* ]] && tail -n 1 $STATE_DIR/claude-work.starts | grep -qv " resume$"'
reset_tm

# 17 (#107): the scope gets the soft memory cap, and systemd accepts it.
out=$(grep -c 'MemoryHigh="${MEMORY_HIGH:-700M}"' "$HERE/start-claude-work.sh")
check "17a scope start sets MemoryHigh" '[ "$out" = 1 ]'
if systemd-run --user --scope --quiet true >/dev/null 2>&1; then
  out=$(systemd-run --user --scope --quiet -p MemoryHigh=700M sh -c 'cat /sys/fs/cgroup$(cut -d: -f3 /proc/self/cgroup)/memory.high')
  check "17b live scope gets memory.high 700M" '[ "$out" = 734003200 ]'
fi

tm kill-server 2>/dev/null; rm -rf "$T"
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
