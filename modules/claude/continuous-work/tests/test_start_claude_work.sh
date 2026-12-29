#!/usr/bin/env bash
# Tests for start-claude-work.sh with a stub instead of Claude (no RAM
# cost) and a private tmux server (-L), so real sessions are untouched.
# Usage: bash tests/test_start_claude_work.sh [SCRIPT]
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
# Run inside tmux too (H7 attach branch).
unset TMUX
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/start-claude-work.sh}
T=$(mktemp -d)
export CLAUDE_LOCK=$T/claude.lock STATE_DIR=$T/state PROJECT_DIR=$T TMUX_SOCKET=cwtest$$ WORK_SESSION=work
# Fake Claude process name: the tests may run under a real Claude.
export CLAUDE_COMM=cwfk$$
# Boot tagging off unless a test sets BOOT_TIME.
export BOOT_TIME=0
# #1631: never the real tools/doing (it writes the real task line)
export DOING_CMD=$T/doing; printf '#!/bin/sh\necho "$*" >> "%s/doing.log"\n' "$T" > "$T/doing"; chmod +x "$T/doing"
# #1356: the script waits START_SETTLE (2 s) before it checks the session lives.
export START_SETTLE=0.5
# #1383: a real apt/rpm on a CI runner made every start stop with "package
# manager running". Match a name nothing has, except where a test sets its own.
export BUSY_PATTERN=cwnobusy$$
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      output: $out"; fail=$((fail+1)); fi; }
tm() { tmux -L "$TMUX_SOCKET" "$@"; }
# waitfor COND [N]: poll COND every 0.1 s, up to N tries (default 100 = 10 s).
# Replaces fixed sleeps: they were flaky under load (#790).
waitfor() { local i=0; while [ $i -lt "${2:-100}" ] && ! eval "$1" 2>/dev/null; do sleep 0.1; i=$((i+1)); done; }
# reset_tm: kill stub + tmux, then WAIT until gone (a fixed sleep
# was flaky under load: test 16 failed in a ship, 2026-12-10).
reset_tm() { pkill -f "$T/cl" 2>/dev/null; tm kill-server 2>/dev/null; i=0; while [ $i -lt 50 ] && { tm has-session 2>/dev/null || pgrep -f "$T/cl" >/dev/null; }; do sleep 0.2; i=$((i+1)); done; }
# killwait PID: kill, then WAIT until the process is gone (a plain kill
# returns at once; a lingering fake Claude blocked the next start, #1383).
killwait() { kill "$1" 2>/dev/null; waitfor "! kill -0 $1" 50; wait "$1" 2>/dev/null; return 0; }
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
check "2 fresh session (no --continue) with the start prompt" 'waitfor "[ -s \$T/args ]"; ! grep -qx -- "--continue" $T/args && grep -q "Read the SESSION FACTS" $T/args'
out=$(sh "$S")
check "3 Claude running (lock held): nothing to do" '[[ "$out" == *"nothing to do"* ]] && [ "$(nstarts)" = 1 ]'
SID1=$(sid)
# A viewer attached like the user's phone (script gives tmux a terminal;
# TERM set because CI runners have none and tmux attach then refuses).
VIEW=""
if command -v script >/dev/null; then
  sleep 60 2>/dev/null | TERM=xterm script -qc "tmux -L $TMUX_SOCKET attach -t work" /dev/null >/dev/null 2>&1 & VIEW=$!
  waitfor '[ "$(tm list-clients -t work | wc -l)" = 1 ]'
  check "3a test viewer attached" '[ "$(tm list-clients -t work | wc -l)" = 1 ]'
else
  echo "SKIP  3a/viewer: no 'script' command"
fi
kill "$(stubpid)"; waitfor '! alive'
check "3b Claude exited: session stays (dead pane), viewer stays" 'tm has-session -t work && ! alive && { [ -z "$VIEW" ] || [ "$(tm list-clients -t work | wc -l)" = 1 ]; }'
out=$(sh "$S")
check "3b #1631 start sets the task line to the admin card" 'grep -q "^admin fresh session started" "$T/doing.log"'
check "4 Claude died: watchdog starts it again" '[[ "$out" == *STARTED* ]] && [ "$(nstarts)" = 2 ] && alive'
check "4b same tmux session reused, viewer still attached" '[ "$(sid)" = "$SID1" ] && { [ -z "$VIEW" ] || [ "$(tm list-clients -t work | wc -l)" = 1 ]; }'
[ -n "$VIEW" ] && { tm detach-client -s work 2>/dev/null; kill $VIEW 2>/dev/null; }
kill "$(stubpid)"; waitfor '! alive'; reset_tm; tm new-session -d -s work sleep 600
out=$(sh "$S")
check "5 leftover session without Claude: replaced" '[[ "$out" == *"old tmux session"*STARTED* ]] && [ "$(nstarts)" = 3 ]'
kill "$(stubpid)"; waitfor '! alive'
out=$(sh "$S")
check "6 4th start within the hour: back-off + alert file" '[[ "$out" == BACKOFF* ]] && [ -s $STATE_DIR/ALERT-claude-work ] && ! alive'
rm -f "$STATE_DIR/claude-work.starts" "$STATE_DIR/ALERT-claude-work"; tm kill-server 2>/dev/null
( exec 9>"$CLAUDE_LOCK"; flock -n 9; : > "$T/held"; exec sleep 600 ) & HOLD=$!; waitfor '[ -e "$T/held" ]'
out=$(sh "$S")
check "7 interactive Claude elsewhere holds lock: no session made" '[[ "$out" == *"nothing to do"* ]] && ! tm has-session -t work 2>/dev/null'
killwait $HOLD  # was a 5 s sleep out (#1356)
printf '#!/bin/sh\nexit 0\n' > "$T/cl"
out=$(sh "$S"); rc=$?
check "8 Claude exits at once: error, exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"ended at once"* ]]'
check "8b died at start: log says so, with exit status and pane text" 'grep -q "DIED AT START: Claude ended with exit status 0 after [0-9]*s" $STATE_DIR/claude-work.log'
printf '#!/bin/sh\necho OOM-STUB-LAST-LINE\nexit 7\n' > "$T/cl"
sh "$S" >/dev/null
check "8c exit status 7 and last pane line logged" 'grep -q "exit status 7 .*OOM-STUB-LAST-LINE" $STATE_DIR/claude-work.log'
# the pane from 8c (status 7) is seen again after a claimed 500 s life:
# "exited", not "DIED AT START"
rm -f "$STATE_DIR/claude-work.starts"
echo $(( $(date +%s) - 500 )) > "$STATE_DIR/claude-work.started"
sh "$S" >/dev/null 2>&1
check "8d lived 500 s then quit: logged as exited, not DIED AT START" 'grep -qE "exited: Claude ended with exit status 7 after [45][0-9][0-9]s" $STATE_DIR/claude-work.log'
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
kill "$(stubpid)"; waitfor '! alive'
# A renamed bash (not sleep: some systems ship coreutils as one multi-call
# program that exits when renamed). "; true" keeps bash itself running
# under the fake name instead of exec-ing sleep.
cp "$(command -v bash)" "$T/fakednf"; "$T/fakednf" -c 'sleep 30; true' >/dev/null 2>&1 & FD=$!
waitfor 'pgrep -x fakednf >/dev/null'
pgrep -x fakednf >/dev/null || echo "      (setup problem: fake dnf not running)"
out=$(BUSY_PATTERN=fakednf sh "$S")
check "12 package manager running: not starting" '[[ "$out" == *"package manager running"* ]] && ! alive'
killwait $FD
# Another Claude (fake name) running without the lock.
cp "$(command -v bash)" "$T/$CLAUDE_COMM"
"$T/$CLAUDE_COMM" -c 'sleep 30; true' >/dev/null 2>&1 & OC=$!
waitfor '[ "$(cat /proc/$OC/comm)" = $CLAUDE_COMM ]'
out=$(sh "$S")
check "13 another Claude running (no lock): not starting" '[[ "$out" == *"another Claude is running (pid $OC"* ]] && ! alive'
out=$(CLAUDE_UID=99999 sh "$S")
check "13b other user's Claude: ignored, starts" '[[ "$out" == *STARTED* ]]'
kill "$(stubpid)" 2>/dev/null; waitfor '! alive'
killwait $OC
# Command line "cwfk daemon run", like the real one: bash runs the file
# named daemon as its script.
printf 'sleep 30; true\n' > "$T/daemon"
(cd "$T" && exec "./$CLAUDE_COMM" daemon run >/dev/null 2>&1) & OC=$!
waitfor '[ "$(cat /proc/$OC/comm)" = $CLAUDE_COMM ]'
out=$(sh "$S")
check "14 only a \"claude daemon\" running: starts" '[[ "$out" == *STARTED* ]]'
killwait $OC
# One-shot "claude -p" / "--print" runs of the same user do not count (#3638).
for flag in -p --print; do
  reset_tm; rm -f "$STATE_DIR/claude-work.starts"
  "$T/$CLAUDE_COMM" -c 'sleep 30; true' x --model opus $flag "do a task" >/dev/null 2>&1 & OC=$!
  waitfor '[ "$(cat /proc/$OC/comm)" = $CLAUDE_COMM ]'
  out=$(sh "$S")
  check "14b Claude $flag run only: starts" '[[ "$out" == *STARTED* ]]'
  killwait $OC
done
reset_tm; rm -f "$STATE_DIR/claude-work.starts"
"$T/$CLAUDE_COMM" -c 'sleep 30; true' x --model opus "do a task" >/dev/null 2>&1 & OC=$!
waitfor '[ "$(cat /proc/$OC/comm)" = $CLAUDE_COMM ]'
out=$(sh "$S")
check "14c Claude without -p/--print: not starting" '[[ "$out" == *"another Claude is running (pid $OC"* ]] && ! alive'
killwait $OC
# The log line names the blocking command (argv words, max 200 chars).
reset_tm; rm -f "$STATE_DIR/claude-work.starts"
"$T/$CLAUDE_COMM" -c 'sleep 30; true' x --resume abc >/dev/null 2>&1 & OC=$!
waitfor '[ "$(cat /proc/$OC/comm)" = $CLAUDE_COMM ]'
out=$(sh "$S")
line=$(printf '%s\n' "$out" | grep '^.*another Claude is running' | head -1)
check "14d log line holds cmd: and the argv words" '[[ "$line" == *"cmd: "*"x --resume abc"* ]]'
killwait $OC
LONG=$(printf 'a%.0s' $(seq 1 300))
"$T/$CLAUDE_COMM" -c 'sleep 30; true' $LONG >/dev/null 2>&1 & OC=$!
waitfor '[ "$(cat /proc/$OC/comm)" = $CLAUDE_COMM ]'
out=$(sh "$S")
line=$(printf '%s\n' "$out" | grep 'another Claude is running' | head -1)
cmdtxt=${line#*cmd: }; cmdtxt=${cmdtxt%%);*}
check "14e argv text cut to 200 chars" '[ ${#cmdtxt} -eq 200 ]'
killwait $OC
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
rm -f "$STATE_DIR/STOP-ALL"
# #330: Stop on my own row
reset_tm; mkdir -p "$STATE_DIR/STOP-ONE"; : > "$STATE_DIR/STOP-ONE/mgr"
out=$(CLAUDE_STATUS_NAME=mgr sh "$S"); rc=$?
check "SO1 STOP-ONE/me: no start, logged, exit 0" '[ $rc -eq 0 ] && [[ "$out" == *"STOP-ONE/mgr"* && "$out" != *STARTED* ]] && ! tm has-session -t work 2>/dev/null'
out=$(CLAUDE_STATUS_NAME=other sh "$S")
check "SO2 STOP-ONE for another name: starts" '[[ "$out" == *STARTED* ]]'
rm -rf "$STATE_DIR/STOP-ONE"; reset_tm; n=$(date +%s)
printf '%s\n' $((n-1000)) $((n-900)) > "$STATE_DIR/claude-work.starts"
for i in 1 2 3 4 5; do printf '%s resume\n' $((n-800+i)) >> "$STATE_DIR/claude-work.starts"; done
: > "$STATE_DIR/RESUME"; out=$(sh "$S")
check "SA7 RESUME: start tagged resume, file removed" '[[ "$out" == *STARTED* ]] && tail -n 1 $STATE_DIR/claude-work.starts | grep -q " resume$" && [ ! -e "$STATE_DIR/RESUME" ]'
reset_tm; out=$(sh "$S")
check "SA8 2 starts + 6 resume starts in the hour: plain start still allowed" '[[ "$out" == *STARTED* ]] && tail -n 1 $STATE_DIR/claude-work.starts | grep -qv " resume$"'
reset_tm

# #1411 Handoff restarts: tagged, own cap (8), stale marker = crash.
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$STATE_DIR/ALERT-claude-work"; n=$(date +%s)
for i in 1 2 3; do printf '%s handoff\n' $((n-300+i)) >> "$STATE_DIR/claude-work.starts"; done
: > "$STATE_DIR/RESTART-HANDOFF"; out=$(sh "$S")
check "HO1 4th handoff start in the hour: starts, tagged, marker removed" '[[ "$out" == *STARTED* ]] && tail -n 1 $STATE_DIR/claude-work.starts | grep -q " handoff$" && [ ! -e "$STATE_DIR/RESTART-HANDOFF" ]'
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$STATE_DIR/ALERT-claude-work"
for i in 1 2 3 4 5 6 7 8; do printf '%s handoff\n' $((n-300+i)) >> "$STATE_DIR/claude-work.starts"; done
: > "$STATE_DIR/RESTART-HANDOFF"; out=$(sh "$S")
check "HO2 9th handoff start: back-off, alert says handoff restarts" '[[ "$out" == BACKOFF*"handoff restarts"* ]] && grep -q "handoff restarts" $STATE_DIR/ALERT-claude-work && ! alive'
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$STATE_DIR/ALERT-claude-work"
printf '%s\n' $((n-30)) $((n-20)) $((n-10)) > "$STATE_DIR/claude-work.starts"
out=$(sh "$S")
check "HO3 3 untagged starts still trip back-off" '[[ "$out" == BACKOFF* ]] && ! alive'
: > "$STATE_DIR/RESTART-HANDOFF"; touch -d "11 minutes ago" "$STATE_DIR/RESTART-HANDOFF"; out=$(sh "$S")
check "HO4 stale marker (11 min): removed, counted as crash, back-off" '[[ "$out" == *"stale RESTART-HANDOFF"*BACKOFF* ]] && [ ! -e "$STATE_DIR/RESTART-HANDOFF" ]'
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$STATE_DIR/ALERT-claude-work"
printf '%s\n' $((n-30)) $((n-20)) $((n-10)) > "$STATE_DIR/claude-work.starts"
: > "$STATE_DIR/RESTART-HANDOFF"; out=$(sh "$S")
check "HO5 fresh marker with 3 crashes in window: handoff start is allowed" '[[ "$out" == *STARTED* ]]'
rm -f "$STATE_DIR/ALERT-claude-work"

# #3876 planned restart: wait for the old session's lock.
reset_tm; rm -f "$STATE_DIR/claude-work.starts"
( exec 9>"$CLAUDE_LOCK"; flock 9; sleep 1 ) & HW=$!
sleep 0.3; echo $HW > "$STATE_DIR/RESTART-HANDOFF"
out=$(HANDOFF_WAIT=10 HANDOFF_POLL=0.2 sh "$S"); wait $HW
check "HW1 fresh marker, holder frees the lock in the window: session starts" '[[ "$out" == *STARTED* ]] && alive'
reset_tm; rm -f "$STATE_DIR/claude-work.starts"
bash -c 'trap "" TERM; exec 9>"$1"; flock 9; while :; do sleep 0.2 9>&-; done' x "$CLAUDE_LOCK" & HK=$!
sleep 0.5; echo $HK > "$STATE_DIR/RESTART-HANDOFF"
out=$(HANDOFF_WAIT=10 KILL_AFTER=1 HANDOFF_POLL=0.2 sh "$S"); wait $HK 2>/dev/null
check "HW2 holder ignores SIGTERM: that pid gets SIGKILL, session starts" '[[ "$out" == *STARTED* ]] && ! kill -0 $HK 2>/dev/null && grep -q "SIGKILL to it only" $STATE_DIR/claude-work.log'
reset_tm; rm -f "$STATE_DIR/claude-work.starts"
( exec 9>"$CLAUDE_LOCK"; flock 9; sleep 5 ) & HN=$!
sleep 0.3; s0=$(date +%s)
out=$(HANDOFF_WAIT=10 sh "$S"); s1=$(date +%s)
check "HW3 held lock, no marker: exits at once as before" '[[ "$out" == *"nothing to do"* ]] && [ $((s1 - s0)) -lt 3 ]'
kill $HN 2>/dev/null; wait $HN 2>/dev/null
reset_tm; rm -f "$STATE_DIR/claude-work.starts"
( exec 9>"$CLAUDE_LOCK"; flock 9; sleep 5 ) & HN=$!
sleep 0.3; echo 999999 > "$STATE_DIR/RESTART-HANDOFF"
out=$(HANDOFF_WAIT=1 HANDOFF_POLL=0.2 sh "$S")
check "HW4 wait over, lock still held (no such pid): gives up, no kill" '[[ "$out" == *"nothing to do"* ]] && kill -0 $HN'
kill $HN 2>/dev/null; wait $HN 2>/dev/null; rm -f "$STATE_DIR/RESTART-HANDOFF"
reset_tm

# #305 Hand start: start-work takes the same lock and session, so the
# watchdog sees it as running; a dead holder is stale (restart).
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$STATE_DIR/ALERT-claude-work"
mkdir -p "$T/bin"; ln -sf "$HERE/start-work" "$T/bin/start-work"
out=$("$T/bin/start-work" </dev/null)
check "H1 start-work (via symlink): starts 'work' by hand, tagged hand" '[[ "$out" == "STARTED by hand"* ]] && alive && tail -n 1 $STATE_DIR/claude-work.starts | grep -q " hand$"'
P1=$(stubpid); n1=$(nstarts)
out=$(sh "$S")
check "H2 watchdog tick after hand start: running, no second session" '[[ "$out" == *"nothing to do"* ]] && [ "$(nstarts)" = $n1 ] && [ "$(tm list-sessions | wc -l)" = 1 ] && [ "$(pgrep -fc "$T/cl")" = 1 ] && [ "$(stubpid)" = $P1 ]'
kill "$P1"; i=0; while [ $i -lt 25 ] && alive; do sleep 0.2; i=$((i+1)); done
out=$(sh "$S")
check "H3 hand-started holder died: watchdog restarts it" '[[ "$out" == *STARTED* ]] && alive && [ "$(stubpid)" != $P1 ]'
reset_tm; n=$(date +%s)
printf '%s\n' $((n-30)) $((n-20)) $((n-10)) > "$STATE_DIR/claude-work.starts"
out=$(sh "$S")
check "H4a 3 crash starts in the hour: watchdog backs off" '[[ "$out" == BACKOFF* ]] && ! alive'
out=$("$T/bin/start-work" </dev/null)
check "H4b back-off does not block a hand start" '[[ "$out" == *"STARTED by hand"* ]] && alive'
reset_tm
cp "$(command -v bash)" "$T/$CLAUDE_COMM"
"$T/$CLAUDE_COMM" -c 'sleep 30; true' >/dev/null 2>&1 & OC=$!
waitfor '[ "$(cat /proc/$OC/comm)" = $CLAUDE_COMM ]'
out=$("$T/bin/start-work" </dev/null)
check "H5 lockless Claude running: hand start refuses, says kill PID" '[[ "$out" == *"kill $OC"* ]] && ! alive'
killwait $OC; rm -f "$STATE_DIR/claude-work.starts"
# The commands the user types (README) fit the 38-column phone.
out=$(grep -E '^(sudo -iu claude )?start-work$' "$HERE/README.md")
check "H6 README shows both start-work commands, each <= 38 cols" '[ "$(wc -l <<<"$out")" = 2 ] && ! awk "length>38" <<<"$out" | grep -q .'
if command -v script >/dev/null; then
  reset_tm
  sleep 60 2>/dev/null | TERM=xterm script -qc "$T/bin/start-work" /dev/null >/dev/null 2>&1 & VIEW=$!
  i=0; while [ $i -lt 40 ] && [ "$(tm list-clients 2>/dev/null | wc -l)" = 0 ]; do sleep 0.25; i=$((i+1)); done
  check "H7 on a terminal: start-work attaches to 'work'" 'alive && [ "$(tm list-clients -t work | wc -l)" = 1 ]'
  tm detach-client -s work 2>/dev/null; kill $VIEW 2>/dev/null; reset_tm
else
  echo "SKIP  H7: no 'script' command"
fi

# #306 Session env: a start from a bare environment (sudo -iu, cron) still
# gives the session XDG_RUNTIME_DIR and ~/.local/bin on PATH.
reset_tm; rm -f "$STATE_DIR/claude-work.starts"
mkdir -p "$T/run" "$T/home"
cat > "$T/cl" <<STUB
#!/usr/bin/env bash
printf '%s\n' "\${XDG_RUNTIME_DIR:-NONE}" "\$PATH" > "$T/env"
exec sleep 600
STUB
out=$(env -i BUSY_PATTERN="$BUSY_PATTERN" START_SETTLE="$START_SETTLE" PATH=/usr/bin:/bin HOME="$T/home" RUN_USER_DIR="$T/run" CLAUDE_LOCK="$CLAUDE_LOCK" STATE_DIR="$STATE_DIR" PROJECT_DIR="$T" TMUX_SOCKET="$TMUX_SOCKET" WORK_SESSION=work CL_CMD="$T/cl" CLAUDE_COMM="$CLAUDE_COMM" BOOT_TIME=0 sh "$S"); waitfor '[ -s "$T/env" ]'
check "E1 env -i start: session has XDG_RUNTIME_DIR" '[ "$(sed -n 1p $T/env)" = "$T/run" ]'
check "E2 env -i start: session PATH has ~/.local/bin once" '[ "$(sed -n 2p $T/env | tr : "\n" | grep -cx "$T/home/.local/bin")" = 1 ]'
reset_tm

# #308: a session takes the tmux SERVER's env, not the caller's. The server
# below is born bare (like one from `sudo -iu`); the script runs with XDG set.
envrun() { env -i BUSY_PATTERN="$BUSY_PATTERN" START_SETTLE="$START_SETTLE" PATH=/usr/bin:/bin HOME="$T/home" XDG_RUNTIME_DIR="$T/run" CLAUDE_LOCK="$CLAUDE_LOCK" STATE_DIR="$STATE_DIR" PROJECT_DIR="$T" TMUX_SOCKET="$TMUX_SOCKET" WORK_SESSION=work CL_CMD="$T/cl" CLAUDE_COMM="$CLAUDE_COMM" BOOT_TIME=0 sh "$S"; }
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$T/env"
env -i PATH=/usr/bin:/bin tmux -L "$TMUX_SOCKET" new-session -d -s other sleep 600
out=$(envrun); waitfor '[ -s "$T/env" ]'
check "E3 old bare server, new session: has XDG_RUNTIME_DIR" '[ "$(sed -n 1p $T/env)" = "$T/run" ]'
# E4: the old session itself was made bare (E3's has the vars from -e)
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$T/env"
env -i PATH=/usr/bin:/bin tmux -L "$TMUX_SOCKET" new-session -d -s work sleep 600
out=$(envrun); waitfor '[ -s "$T/env" ]'
check "E4 old bare server, respawn-pane: has XDG_RUNTIME_DIR" '[[ "$out" == *"restarting Claude"* ]] && [ "$(sed -n 1p $T/env)" = "$T/run" ]'
reset_tm

# 18 (#795): a blocked Claude writes no statusline row; the wake check
# reads the pane and logs the limit to the usage CSV.
reset_tm; rm -f "$STATE_DIR/claude-work.starts"
export CLAUDE_USAGE_CSV=$T/limits.csv
mkcl() {  # mkcl TEXT: stub cl that takes the lock, shows TEXT, sleeps
  cat > "$T/cl2" <<STUB2
#!/usr/bin/env bash
exec 9>"$CLAUDE_LOCK"; flock -n 9 || exit 1
echo "$1"; exec sleep 600
STUB2
  chmod +x "$T/cl2"; }
mkcl "Working on it..."; CL_CMD=$T/cl2 sh "$S" >/dev/null
waitfor 'tm capture-pane -p -t work | grep -q Working'
out=$(CL_CMD=$T/cl2 sh "$S")
check "18a normal pane: no usage row" '[[ "$out" == *"nothing to do"* ]] && [ ! -e $CLAUDE_USAGE_CSV ]'
reset_tm; rm -f "$STATE_DIR/claude-work.starts"
mkcl "You've hit your session limit - resets Jan 1 2099 7pm"; CL_CMD=$T/cl2 sh "$S" >/dev/null
waitfor 'tm capture-pane -p -t work | grep -q "hit your"'
out=$(CL_CMD=$T/cl2 sh "$S")
check "18b session limit: one row, 100 in the 5h field" '[[ "$out" == *"limited: 5h"* ]] && [ "$(wc -l < $CLAUDE_USAGE_CSV)" = 1 ] && grep -Eq "^[0-9]+,100,,[0-9]+$" $CLAUDE_USAGE_CSV'
check "18c wake check still ok" '[[ "$out" == *"nothing to do"* ]]'
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$CLAUDE_USAGE_CSV"
mkcl "You've hit your weekly limit - resets Jan 1 2099 7pm"; CL_CMD=$T/cl2 sh "$S" >/dev/null
waitfor 'tm capture-pane -p -t work | grep -q "hit your"'
out=$(CL_CMD=$T/cl2 sh "$S")
check "18d weekly limit: 100 in the weekly field" '[[ "$out" == *"limited: weekly"* ]] && grep -Eq "^[0-9]+,,100,[0-9]+$" $CLAUDE_USAGE_CSV'
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$CLAUDE_USAGE_CSV"
mkcl "You've hit your monthly spend limit"; CL_CMD=$T/cl2 sh "$S" >/dev/null
waitfor 'tm capture-pane -p -t work | grep -q "monthly"'
out=$(CL_CMD=$T/cl2 sh "$S")
check "18e spend limit is not a usage limit: no row" '[ ! -e $CLAUDE_USAGE_CSV ]'
reset_tm; rm -f "$STATE_DIR/claude-work.starts"
# lock held, no tmux session at all: skipped, exit 0
( exec 8>"$CLAUDE_LOCK"; flock -n 8 || exit 9; out=$(sh "$S"; echo rc=$?); echo "$out" > "$T/o19" ) &
waitfor '[ -s "$T/o19" ]'; out=$(cat "$T/o19")
check "18f no pane: wake check still ok, no row" '[[ "$out" == *"nothing to do"*rc=0* ]] && [ ! -e $CLAUDE_USAGE_CSV ]'
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$CLAUDE_USAGE_CSV"
mkcl "You've hit your session limit - resets Jan 1 2020 7pm"; CL_CMD=$T/cl2 sh "$S" >/dev/null
waitfor 'tm capture-pane -p -t work | grep -q "hit your"'
out=$(CL_CMD=$T/cl2 sh "$S")
check "18g stale message, reset passed: no row" '[[ "$out" == *"nothing to do"* ]] && [ ! -e $CLAUDE_USAGE_CSV ]'
reset_tm; rm -f "$STATE_DIR/claude-work.starts"
mkcl "You've hit your session limit - resets Jan 1 2099 7pm"; CL_CMD=$T/cl2 sh "$S" >/dev/null
waitfor 'tm capture-pane -p -t work | grep -q "hit your"'
out=$(CL_CMD=$T/cl2 sh "$S")
check "18h live limit: row has the reset epoch" 'grep -Eq "^[0-9]+,100,,4[0-9]{9}$" $CLAUDE_USAGE_CSV'
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$CLAUDE_USAGE_CSV"
N=$(date -u -d "2099-01-01 23:00" +%s)
mkcl "You've hit your session limit - resets 1am (UTC)"; CL_CMD=$T/cl2 sh "$S" >/dev/null
waitfor 'tm capture-pane -p -t work | grep -q "hit your"'
out=$(CLAUDE_LIMIT_NOW=$N CL_CMD=$T/cl2 sh "$S")
check "18i midnight: 1am seen at 11pm is live (+1 day)" 'grep -q ",100,,$(date -u -d "2099-01-02 01:00" +%s)$" $CLAUDE_USAGE_CSV'
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$CLAUDE_USAGE_CSV"
N=$(date -u -d "2099-01-01 16:00" +%s)
mkcl "You've hit your session limit - resets 3pm (UTC)"; CL_CMD=$T/cl2 sh "$S" >/dev/null
waitfor 'tm capture-pane -p -t work | grep -q "hit your"'
out=$(CLAUDE_LIMIT_NOW=$N CL_CMD=$T/cl2 sh "$S")
check "18j 3pm seen at 4pm is stale: no row" '[ ! -e $CLAUDE_USAGE_CSV ]'
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$CLAUDE_USAGE_CSV"
N=$(date -u -d "2099-01-01 12:00" +%s)
mkcl "You've hit your session limit - resets 7pm (America/Chicago)"; CL_CMD=$T/cl2 sh "$S" >/dev/null
waitfor 'tm capture-pane -p -t work | grep -q "hit your"'
out=$(CLAUDE_LIMIT_NOW=$N CL_CMD=$T/cl2 sh "$S")
check "18k (Zone) is parsed with TZ" 'grep -q ",100,,$(TZ=America/Chicago date -d "2099-01-01 19:00" +%s)$" $CLAUDE_USAGE_CSV'
reset_tm; rm -f "$STATE_DIR/claude-work.starts" "$CLAUDE_USAGE_CSV"
N=$(date -u -d "2099-01-01 12:00" +%s)
mkcl "You've hit your session limit - resets 7pm"; CL_CMD=$T/cl2 sh "$S" >/dev/null
waitfor 'tm capture-pane -p -t work | grep -q "hit your"'
out=$(env -u TZ CLAUDE_LIMIT_NOW="$N" CL_CMD="$T/cl2" sh "$S")
check "18l no zone, TZ unset: local time, not UTC" 'grep -q ",100,,$(env -u TZ date -d "2099-01-01 19:00" +%s)$" $CLAUDE_USAGE_CSV'
unset CLAUDE_USAGE_CSV

# #1087 asleep: the watchdog leaves a slept session alone; a hand start wakes it
reset_tm; : > "$STATE_DIR/asleep"
out=$(sh "$S"); rc=$?
check "AS1 asleep file: no start, logged, exit 0" '[ $rc -eq 0 ] && [[ "$out" == *"asleep"* && "$out" != *STARTED* ]] && ! tm has-session -t work 2>/dev/null && [ -e "$STATE_DIR/asleep" ]'
out=$(sh "$S" --by-hand </dev/null)
check "AS2 hand start: removes asleep, starts" '[[ "$out" == *STARTED* ]] && [ ! -e "$STATE_DIR/asleep" ]'
# 17 (#107): the scope gets the soft memory cap, and systemd accepts it.
out=$(grep -c 'MemoryHigh="${MEMORY_HIGH:-700M}"' "$HERE/start-claude-work.sh")
check "17a scope start sets MemoryHigh" '[ "$out" = 1 ]'
# Opt-in only (#363): systemd-run --user on the live bus is a suspect in
# the 2nd bus break; test_no_unsafe_user_verify.sh flags unguarded uses.
if [ "${ALLOW_LIVE_USER_BUS:-}" = 1 ] && out=$(systemd-run --user --scope --quiet -p MemoryHigh=700M sh -c 'cat /sys/fs/cgroup$(cut -d: -f3 /proc/self/cgroup)/memory.high'); then
  check "17b live scope gets memory.high 700M" '[ "$out" = 734003200 ]'
fi

tm kill-server 2>/dev/null; rm -rf "$T"
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
