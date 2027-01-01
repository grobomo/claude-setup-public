#!/usr/bin/env bash
# Tests for wake-idle-claude.sh: a real tmux on a private socket (-L),
# the pane runs `cat` so typed text can be read back; a fake board.
# Usage: bash tests/test_wake_idle_claude.sh [SCRIPT]
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/wake-idle-claude.sh}
T=$(mktemp -d)
export SYNC_GATE=0 && export STATE_DIR=$T/state TMUX_SOCKET=wake$$ WORK_SESSION=work BOARD_CMD=$T/board IDLE_QUIET_SECS=90
# #1878: the switch tool reads a private state dir from the first case on (not the host's), so no case depends on the real switch.
export CUTOVER_CMD=$HERE/../../../tools/cutover CUTOVER_STATE=$T/cut
# #1553: no merge timer unless a test makes one (not the host's file)
export MERGE_TIMER_FILE=$T/merge-sweep.timer
# #1356: short Enter pause (default 1 s) and settle time; each case waited ~3 s.
export WAKE_ENTER_DELAY=${WAKE_ENTER_DELAY:-0.3}
mkdir -p "$STATE_DIR"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
tm() { tmux -L "$TMUX_SOCKET" "$@"; }
# Clean up even when interrupted: a leftover fake Claude or tmux
# server breaks later runs (seen 2026-12-06 after an Esc mid-test).
trap 'tm kill-server 2>/dev/null; rm -rf "$T"' EXIT INT TERM
# fake board: "news" prints $T/news once (like the real one, marks it seen)
printf '#!/bin/sh\n[ "$1" = sync-now ] && echo sync >> "%s/order"\n[ "$1" = list ] && echo list >> "%s/order" && echo x >> "%s/listcalls" && { cat "%s/listout" 2>/dev/null || echo "#1 [Now] card one"; }\n[ "$1" = lint ] && echo x >> "%s/lintcalls" && echo "#9 [Now] untouched 5 days: x"\n[ "$1" = news ] && [ -f "%s/news" ] && cat "%s/news" && rm -f "%s/news"\nexit 0\n' "$T" "$T" "$T" "$T" "$T" "$T" "$T" "$T" > "$T/board"
chmod +x "$T/board"
# #2005: a new tmux server for a case. kill-server returns before the
# old server exits; on exit it unlinks its socket path, which may by then
# be the new server's (Z2/Z3 saw "no server running"). So each restart
# gets its own socket name: the dying server can only unlink its own.
nserv=0
fresh_server() {
  tm kill-server 2>/dev/null; nserv=$((nserv+1))
  export TMUX_SOCKET=wake$$-$nserv
  tm new-session -d -s work -x 200 -y 20 cat; sleep 0.2
}
typed() { tm capture-pane -p -t work 2>/dev/null; }
# fake secretary: `status` prints $T/secst (or an empty queue)
printf '#!/bin/sh\ncat "%s/secst" 2>/dev/null || echo "waiting 0, given 0, outbox 0, failing no, oldest 0 min"\n' "$T" > "$T/sec"; chmod +x "$T/sec"
export SECRETARY_CMD=$T/sec
# never ask the real systemctl (#481 watchdog check: timer "off")
export SYSTEMCTL_CMD=false
# #1598: fake flow-line: `alarms` prints $T/flowout (empty = clean run)
printf '#!/bin/sh\ncat "%s/flowout" 2>/dev/null\n[ -s "%s/flowout" ] && exit 1\nexit 0\n' "$T" "$T" > "$T/flow"; chmod +x "$T/flow"
export FLOW_CMD=$T/flow
q() { echo "waiting $1, given $2, outbox 0, failing $3, oldest $4 min" > "$T/secst"; }
IDLE=$STATE_DIR/claude-idle

out=$(sh "$S" 2>&1); rc=$?
check "1 no tmux session: nothing, exit 0" '[ $rc -eq 0 ]'
tm new-session -d -s work -x 200 -y 20 cat; sleep 0.2

q 1 0 no 9
out=$(sh "$S" 2>&1); rc=$?
check "2b board snapshot written (for the Stop judge)" 'grep -q "#1 \[Now\] card one" "$STATE_DIR/board-snapshot.txt"'
n1=$(wc -l < "$T/listcalls"); sh "$S" >/dev/null 2>&1; n2=$(wc -l < "$T/listcalls")
touch -d '20 minutes ago' "$STATE_DIR/board-snapshot.full"; sh "$S" >/dev/null 2>&1; n3=$(wc -l < "$T/listcalls")
check "2c snapshot fresh: board not asked again; 20 min old: refreshed" '[ "$n1" = 1 ] && [ "$n2" = 1 ] && [ "$n3" = 2 ]'
touch "$STATE_DIR/board-snapshot.txt"; touch -d '20 minutes ago' "$STATE_DIR/board-snapshot.full"
sh "$S" >/dev/null 2>&1; n4=$(wc -l < "$T/listcalls")
check "2e #363: a move-touched snapshot still gets the full list after 15 min" '[ "$n4" = 3 ]'
check "2d #219: sync-now runs right before each refresh, not on fresh runs" '[ "$(tr "\n" " " < "$T/order")" = "sync list sync list sync list " ]'
# #390: a tagless list must not overwrite a tagged snapshot (seen
# 2026-12-14: the Stop hook then claimed worker-ok/blocked cards).
SN=$STATE_DIR/board-snapshot.txt
printf '#5 [Next] w {claude2} {worker-ok}\n#6 [Now] b {blocked}\n' > "$SN"
printf '#5 [Next] w\n#6 [Now] b\n' > "$T/listout"
touch -d '20 minutes ago' "$STATE_DIR/board-snapshot.full"; sh "$S" >/dev/null 2>&1
check "2f #390: tagless list keeps the tagged snapshot, no stamp" 'grep -q "^#5 .*{worker-ok}$" "$SN" && grep -q "^#6 .*{blocked}$" "$SN" && [ -z "$(find "$STATE_DIR/board-snapshot.full" -mmin -15)" ] && grep -q "kept the tagged snapshot" "$STATE_DIR/claude-work.log"'
printf '#5 [Next] w {worker-ok}\n#7 [Now] new\n' > "$T/listout"; sh "$S" >/dev/null 2>&1
check "2g #390: a list with tags replaces it (and stamps)" 'grep -q "^#7 " "$SN" && ! grep -q "^#6 " "$SN" && [ -n "$(find "$STATE_DIR/board-snapshot.full" -mmin -15)" ]'
printf '#8 [Now] plain\n' > "$T/listout"; printf '#5 [Next] w {worker-ok}\n' > "$SN"
touch -d '61 minutes ago' "$STATE_DIR/board-snapshot.full"; sh "$S" >/dev/null 2>&1
check "2h #390: after 60 min without a full list, a tagless list is taken" '[ "$(cat "$SN")" = "#8 [Now] plain" ]'
rm -f "$T/listout"
check "2 not idle (Claude working): no wake" '[ $rc -eq 0 ] && ! typed | grep -q "Secretary"'

echo "WAITING: user answers" > "$IDLE"; rm -f "$T/secst"
out=$(sh "$S" 2>&1); rc=$?
check "3 idle, queue empty: no wake, still idle" '[ $rc -eq 0 ] && [ -f "$IDLE" ] && ! typed | grep -q "Secretary"'

q 2 0 no 7
out=$(sh "$S" 2>&1); rc=$?; sleep 0.2
check "4 idle + items waiting 5+ min: counts typed (no GitHub text), Enter sent" '[ $rc -eq 0 ] && typed | grep -qF "Secretary (automated wake-up): 2 item(s) from the user, oldest 7 min; run tools/secretary next"'
check "5 after a wake: idle flag removed (no double wake)" '[ ! -f "$IDLE" ]'
n=$(typed | grep -c "Secretary")
q 3 0 no 8
out=$(sh "$S" 2>&1)
check "6 not idle any more: no second wake" '[ "$(typed | grep -c "Secretary")" = "$n" ]'

# user attached and active (attach counts as activity): skip this round
echo "WAITING: x" > "$IDLE"
VIEW=""
if command -v script >/dev/null; then
  sleep 60 2>/dev/null | TERM=xterm script -qc "tmux -L $TMUX_SOCKET attach -t work" /dev/null >/dev/null 2>&1 & VIEW=$!
  for _ in $(seq 50); do [ "$(tm list-clients -t work 2>/dev/null | wc -l)" = 1 ] && break; sleep 0.1; done
  out=$(sh "$S" 2>&1); rc=$?
  check "7 user active in the last 90 s: skipped" '[ $rc -eq 0 ] && [ -f "$IDLE" ] && [[ "$out" == *"user active"* ]]'
  tm detach-client -s work 2>/dev/null; kill $VIEW 2>/dev/null
else
  echo "SKIP  7: no 'script' command"
fi

out=$(sh "$S" 2>&1); rc=$?; sleep 0.2
check "8 user gone: wakes" '[ $rc -eq 0 ] && typed | grep -qF "3 item(s) from the user, oldest 8 min" && [ ! -f "$IDLE" ]'

echo "WAITING: x" > "$IDLE"; q 1 0 no 2
out=$(sh "$S" 2>&1); sleep 0.2
check "9 item younger than the grace time: no wake (the Monitor's turn)" '[ -f "$IDLE" ] && ! typed | grep -q "oldest 2 min"'
# #78 debounce: newest item 2+ min old wakes early; a busy burst waits; cap 5 min
qn() { echo "waiting 2, given 0, outbox 0, failing no, oldest $1 min, reminders 0, newest $2 min" > "$T/secst"; }
echo "WAITING: x" > "$IDLE"; qn 3 2; out=$(sh "$S" 2>&1); sleep 0.2
check "9q quiet 2 min after the newest item: wakes before the 5-min cap" 'typed | grep -q "oldest 3 min"'
echo "WAITING: x" > "$IDLE"; qn 4 1; out=$(sh "$S" 2>&1); sleep 0.2
check "9r newest only 1 min old (burst going on): no wake" '[ -f "$IDLE" ] && ! typed | grep -q "oldest 4 min"'
echo "WAITING: x" > "$IDLE"; qn 5 0; out=$(sh "$S" 2>&1); sleep 0.2
check "9s cap: oldest 5 min wakes even mid-burst" 'typed | grep -q "oldest 5 min"'
# #430: a finished deploy/gsu run (urgent) skips the quiet rule
echo "WAITING: x" > "$IDLE"; echo "waiting 1, given 0, outbox 0, failing no, oldest 0 min, reminders 0, newest 0 min, steps 0, urgent 1, stale marks 0" > "$T/secst"
out=$(sh "$S" 2>&1); sleep 0.2
check "9u urgent item: wakes at once, no quiet wait" 'typed | grep -q "oldest 0 min"'
echo "WAITING: x" > "$IDLE"   # the next test expects an idle Claude
q 0 0 yes 0
out=$(sh "$S" 2>&1); sleep 0.2
check "9b relay failing: wakes at once" 'typed | grep -qF "the GitHub relay is failing" && [ ! -f "$IDLE" ]'

# Claude started in another session (e.g. "cl"): found by its terminal.
# The fake Claude is a shell script that echoes its input, named fc<PID>
# so neither the real claude nor an old run is matched. Not a copy of
# cat: multi-call coreutils (e.g. Rust uutils) exits under a new name.
printf '#!/bin/sh\nwhile IFS= read -r l; do printf "%%s\\n" "$l"; done\n' > "$T/fc$$"; chmod +x "$T/fc$$"
tm new-session -d -s other -x 200 -y 20 "$T/fc$$"; sleep 0.2
echo "WAITING: x" > "$IDLE"; q 4 0 no 9
out=$(WORK_SESSION='' CLAUDE_COMM=fc$$ sh "$S" 2>&1)
# Wait up to 5 s for cat to echo (CI is slower), then add what the
# detection saw to $out, so a failure explains itself.
for _ in 1 2 3 4 5 6 7 8 9 10; do tm capture-pane -p -t other | grep -qF "4 item(s)" && break; sleep 0.5; done
fpid=$(pgrep -x "fc$$" | head -n 1)
out="$out | pid=$fpid tty=$( [ -n "$fpid" ] && ps -o tty= -p "$fpid") panes=$(tm list-panes -a -F '#{pane_dead},#{pane_tty},#{session_name}' | tr '\n' ' ')"
check "10 no WORK_SESSION: wakes the session where Claude runs" 'tm capture-pane -p -t other | grep -qF "4 item(s) from the user" && ! typed | grep -qF "4 item(s)"'

rm -f "$STATE_DIR/board-lint.day" "$STATE_DIR/board-lint.txt" "$STATE_DIR/board-lint.try" "$T/lintcalls"
sh "$S" >/dev/null 2>&1; sh "$S" >/dev/null 2>&1
check "13 daily lint: written once per day, not every run" '[ "$(wc -l < "$T/lintcalls")" = 1 ] && grep -q "untouched 5 days" "$STATE_DIR/board-lint.txt" && [ "$(cat "$STATE_DIR/board-lint.day")" = "$(date +%F)" ]'
# 13b (#841): a failing lint is retried at most once per
# LINT_RETRY_MIN, not every tick.
cp "$T/board" "$T/board.ok"
sed 's|echo x >> "\([^"]*\)/lintcalls" \&\& echo "#9 \[Now\] untouched 5 days: x"|echo x >> "\1/lintcalls"; exit 1|' "$T/board.ok" > "$T/board"
rm -f "$STATE_DIR/board-lint.day" "$STATE_DIR/board-lint.txt" "$STATE_DIR/board-lint.try" "$T/lintcalls"
sh "$S" >/dev/null 2>&1; sh "$S" >/dev/null 2>&1; sh "$S" >/dev/null 2>&1
check "13b failing lint: one gh read for 3 ticks" '[ "$(wc -l < "$T/lintcalls")" = 1 ] && [ ! -e "$STATE_DIR/board-lint.day" ]'
cp "$T/board.ok" "$T/board"
rm -f "$STATE_DIR/board-lint.day" "$STATE_DIR/board-lint.txt" "$STATE_DIR/board-lint.try"
# 14: the first Enter is swallowed (seen 2026-12-07 00:05). Fake TUI:
# the first line it gets stays "in the box" between rule lines; the
# next Enter sends it. The wake must notice and press Enter again.
R=$(printf '\342\224\200\342\224\200\342\224\200')
cat > "$T/tui$$" <<EOF
#!/bin/sh
IFS= read -r p; printf '$R\n> %s\n$R\n' "\$p"
IFS= read -r x; printf 'SENT: %s\n$R\n> \n$R\n' "\$p"
cat >/dev/null
EOF
chmod +x "$T/tui$$"
tm new-session -d -s tui -x 200 -y 20 "$T/tui$$"; sleep 0.2
echo "WAITING: x" > "$IDLE"; q 5 0 no 6
WORK_SESSION=tui WAKE_ENTER_DELAY=0.5 sh "$S" >/dev/null 2>&1; sleep 0.2
p14=$(tm capture-pane -p -t tui)
check "14 swallowed Enter: wake presses Enter again, text sent" 'printf "%s\n" "$p14" | grep -q "^SENT: Secretary.*5 item(s)" && grep -q "Enter again (1)" "$STATE_DIR"/*.log'
# #239 step 3: router runs only with ROUTE_ENABLED=1; a failing
# router does not stop the wake run.
printf '#!/bin/sh\necho x >> "%s/routecalls"\nexit "${RX:-0}"\n' "$T" > "$T/route"; chmod +x "$T/route"
rm -f "$IDLE"; ROUTE_CMD=$T/route sh "$S" >/dev/null 2>&1
check "15 ROUTE_ENABLED unset: router not run" '[ ! -e "$T/routecalls" ]'
ROUTE_ENABLED=1 ROUTE_CMD=$T/route sh "$S" >/dev/null 2>&1
check "16 ROUTE_ENABLED=1: router runs (also when not idle)" '[ "$(wc -l < "$T/routecalls")" = 1 ]'
RX=3 ROUTE_ENABLED=1 ROUTE_CMD=$T/route sh "$S" >/dev/null 2>&1; rc=$?
check "17 router fails: logged, wake exits 0" '[ $rc -eq 0 ] && grep -q "router failed (rc 3)" "$STATE_DIR/claude-work.log"'
# #1571: router output kept in router-last.txt (header + lines), the
# previous tick's in router-last.prev.txt, capped at 2000 lines.
printf '#!/bin/sh\necho one; echo two; echo err >&2\nexit 3\n' > "$T/route3"; chmod +x "$T/route3"
rm -f "$STATE_DIR"/router-last*.txt
ROUTE_ENABLED=1 ROUTE_CMD=$T/route3 sh "$S" >/dev/null 2>&1
RL=$STATE_DIR/router-last.txt
check "RL1 router-last.txt: header with rc 3 + the 3 output lines" '[ "$(wc -l < "$RL")" = 4 ] && head -n 1 "$RL" | grep -q "^router start .* end .* rc 3$" && grep -qx one "$RL" && grep -qx two "$RL" && grep -qx err "$RL"'
printf '#!/bin/sh\necho second\n' > "$T/route4"; chmod +x "$T/route4"
ROUTE_ENABLED=1 ROUTE_CMD=$T/route4 sh "$S" >/dev/null 2>&1
check "RL2 second tick: new file, old one moved to .prev" 'head -n 1 "$RL" | grep -q "rc 0$" && grep -qx second "$RL" && grep -qx one "$STATE_DIR/router-last.prev.txt" && head -n 1 "$STATE_DIR/router-last.prev.txt" | grep -q "rc 3$"'
printf '#!/bin/sh\nseq 1 5000\n' > "$T/route5"; chmod +x "$T/route5"
ROUTE_ENABLED=1 ROUTE_CMD=$T/route5 sh "$S" >/dev/null 2>&1
check "RL3 5000 lines: header + last 2000 only" '[ "$(wc -l < "$RL")" = 2001 ] && sed -n 2p "$RL" | grep -qx 3001 && tail -n 1 "$RL" | grep -qx 5000'
check "RL4 router output still reaches the log" 'grep -qx 5000 "$STATE_DIR/claude-work.log"'
# #264: L2 sweep runs only with DISPATCH_ENABLED=1, before the
# router; a failing sweep does not stop the wake run.
printf '#!/bin/sh\necho sweep >> "%s/wo"\nexit "${WX:-0}"\n' "$T" > "$T/sweep"
printf '#!/bin/sh\necho route >> "%s/wo"\n' "$T" > "$T/route2"; chmod +x "$T/sweep" "$T/route2"
ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 SWEEP_CMD=$T/sweep sh "$S" >/dev/null 2>&1
check "18 DISPATCH_ENABLED unset: sweep not run" '[ "$(cat "$T/wo")" = route ]'
rm -f "$T/wo"; DISPATCH_ENABLED=1 ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 SWEEP_CMD=$T/sweep sh "$S" >/dev/null 2>&1
check "19 DISPATCH_ENABLED=1: sweep, then router" '[ "$(tr "\n" " " < "$T/wo")" = "sweep route " ]'
rm -f "$T/wo"; WX=4 DISPATCH_ENABLED=1 ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 SWEEP_CMD=$T/sweep sh "$S" >/dev/null 2>&1; rc=$?
check "20 sweep fails: logged, router still runs, exit 0" '[ $rc -eq 0 ] && grep -q "dispatch sweep failed (rc 4)" "$STATE_DIR/claude-work.log" && grep -q route "$T/wo"'
rm -f "$T/wo"
# #324: merge sweep only with MERGE_SWEEP_ENABLED=1, after the
# router; a failing sweep is logged and the wake run goes on.
printf '#!/bin/sh\necho merge >> "%s/wo"\nexit "${MX:-0}"\n' "$T" > "$T/merge"; chmod +x "$T/merge"
# #516: the retarget step runs first, under the same flag
printf '#!/bin/sh\necho retarget >> "%s/wo"\nexit "${RX:-0}"\n' "$T" > "$T/retarget"; chmod +x "$T/retarget"
export RETARGET_CMD=$T/retarget
ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 MERGE_CMD=$T/merge sh "$S" >/dev/null 2>&1
check "21 MERGE_SWEEP_ENABLED unset: sweep not run" '[ "$(cat "$T/wo")" = route ]'
rm -f "$T/wo"; MERGE_SWEEP_ENABLED=1 ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 MERGE_CMD=$T/merge sh "$S" >/dev/null 2>&1
check "22 MERGE_SWEEP_ENABLED=1: router, retarget, then sweep" '[ "$(tr "\n" " " < "$T/wo")" = "route retarget merge " ]'
rm -f "$T/wo"; MX=5 MERGE_SWEEP_ENABLED=1 MERGE_CMD=$T/merge sh "$S" >/dev/null 2>&1; rc=$?
check "23 sweep fails: logged, exit 0" '[ $rc -eq 0 ] && grep -q "merge sweep failed (rc 5)" "$STATE_DIR/claude-work.log"'
rm -f "$T/wo"; RX=6 MERGE_SWEEP_ENABLED=1 MERGE_CMD=$T/merge sh "$S" >/dev/null 2>&1; rc=$?
check "23b retarget fails: logged, sweep still runs" '[ $rc -eq 0 ] && grep -q "retarget failed (rc 6)" "$STATE_DIR/claude-work.log" && grep -q merge "$T/wo"'
# #1553: the merge timer is installed -> no retarget/sweep in the
# wake run; MERGE_SWEEP_IN_WAKE=1 brings them back.
touch "$MERGE_TIMER_FILE"; rm -f "$T/wo"
MERGE_SWEEP_ENABLED=1 ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 MERGE_CMD=$T/merge sh "$S" >/dev/null 2>&1
check "23f #1553: timer installed: router only, no sweep step" '[ "$(cat "$T/wo")" = route ]'
rm -f "$T/wo"; MERGE_SWEEP_IN_WAKE=1 MERGE_SWEEP_ENABLED=1 ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 MERGE_CMD=$T/merge sh "$S" >/dev/null 2>&1
check "23g #1553: MERGE_SWEEP_IN_WAKE=1: sweep runs anyway" '[ "$(tr "\n" " " < "$T/wo")" = "route retarget merge " ]'
rm -f "$MERGE_TIMER_FILE" "$T/wo"
MERGE_SWEEP_IN_WAKE=0 MERGE_SWEEP_ENABLED=1 ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 MERGE_CMD=$T/merge sh "$S" >/dev/null 2>&1
check "23h #1553: MERGE_SWEEP_IN_WAKE=0: no sweep, no timer" '[ "$(cat "$T/wo")" = route ]'
rm -f "$T/wo"
# #1350: each step logs "step NAME: Ns rc N" (a slow tick shows its
# slow step); a failing step's rc reaches both lines.
L=$STATE_DIR/claude-work.log; : > "$L"; rm -f "$T/wo"
MERGE_SWEEP_ENABLED=1 ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 MERGE_CMD=$T/merge sh "$S" >/dev/null 2>&1
check "23c #1350: router, retarget, sweep each log a step time" 'grep -Eq "wake: step router: [0-9]+s rc 0$" "$L" && grep -Eq "wake: step retarget: [0-9]+s rc 0$" "$L" && grep -Eq "wake: step sweep: [0-9]+s rc 0$" "$L"'
: > "$L"; MX=5 MERGE_SWEEP_ENABLED=1 MERGE_CMD=$T/merge sh "$S" >/dev/null 2>&1
check "23d #1350: a failing step logs its rc in the step line" 'grep -Eq "wake: step sweep: [0-9]+s rc 5$" "$L" && grep -q "merge sweep failed (rc 5)" "$L"'
touch -d "20 minutes ago" "$STATE_DIR/board-snapshot.full"; : > "$L"; sh "$S" >/dev/null 2>&1
check "23e #1350: a board refresh logs its step time" 'grep -Eq "wake: step board: [0-9]+s$" "$L"'
rm -f "$T/wo"
# #810: orphan reap only with REAP_ORPHANS_ENABLED=1, after the
# router; a failing reap is logged and the tick goes on.
printf '#!/bin/sh\necho reap >> "%s/wo"\nexit "${PX:-0}"\n' "$T" > "$T/reap"; chmod +x "$T/reap"
ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 REAP_CMD=$T/reap sh "$S" >/dev/null 2>&1
check "O1 REAP_ORPHANS_ENABLED unset: reap not run" '[ "$(cat "$T/wo")" = route ]'
rm -f "$T/wo"; REAP_ORPHANS_ENABLED=1 ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 REAP_CMD=$T/reap sh "$S" >/dev/null 2>&1
check "O2 REAP_ORPHANS_ENABLED=1: router, then reap" '[ "$(tr "\n" " " < "$T/wo")" = "route reap " ]'
rm -f "$T/wo"; PX=7 REAP_ORPHANS_ENABLED=1 ROUTE_ENABLED=1 ROUTE_CMD=$T/route2 REAP_CMD=$T/reap sh "$S" >/dev/null 2>&1; rc=$?
check "O3 reap fails: logged, exit 0" '[ $rc -eq 0 ] && grep -q "orphan reap failed (rc 7)" "$STATE_DIR/claude-work.log"'
rm -f "$T/wo"; REAP_ORPHANS_ENABLED=1 REAP_CMD=$T/reap sh "$S" >/dev/null 2>&1
check "O4 router off: no reap" '[ ! -e "$T/wo" ]'
rm -f "$T/wo"
# #325: each router heartbeat is appended to router-history.jsonl
HIS=$STATE_DIR/router-history.jsonl; rm -f "$HIS"
printf '#!/bin/sh\nprintf "{\\"time\\": $(date +%%s)}" > "%s/router-heartbeat.json"\n' "$STATE_DIR" > "$T/route3"; chmod +x "$T/route3"
ROUTE_ENABLED=1 ROUTE_CMD=$T/route3 sh "$S" >/dev/null 2>&1
ROUTE_ENABLED=1 ROUTE_CMD=$T/route3 sh "$S" >/dev/null 2>&1
check "H1 two router runs: two JSON lines in the history" '[ "$(wc -l < "$HIS")" = 2 ] && [ "$(grep -c "^{\"time\": [0-9]*}$" "$HIS")" = 2 ]'
seq 2001 > "$HIS"; ROUTE_ENABLED=1 ROUTE_CMD=$T/route3 sh "$S" >/dev/null 2>&1
check "H2 history over 2000 lines: trimmed to the newest 1500" '[ "$(wc -l < "$HIS")" = 1500 ] && tail -n 1 "$HIS" | grep -q "^{\"time\""'
rm -f "$HIS" "$STATE_DIR/router-heartbeat.json"
ROUTE_CMD=$T/route3 sh "$S" >/dev/null 2>&1
check "H3 router off: no history written" '[ ! -e "$HIS" ]'
rm -f "$STATE_DIR/router-heartbeat.json"
# #250: STOP-ALL: no board refresh, no router, nothing typed
L0=$(wc -l < "$T/listcalls" 2>/dev/null || echo 0); R0=$(wc -l < "$T/routecalls"); : > "$STATE_DIR/STOP-ALL"
out=$(MERGE_SWEEP_ENABLED=1 MERGE_CMD=$T/merge DISPATCH_ENABLED=1 SWEEP_CMD=$T/sweep ROUTE_ENABLED=1 ROUTE_CMD=$T/route sh "$S" 2>&1); rc=$?
check "SA9 STOP-ALL: exit 0, logged, no board list, no router" '[ $rc -eq 0 ] && [[ "$out" == *"STOP-ALL set"* ]] && [ "$(wc -l < "$T/listcalls" 2>/dev/null || echo 0)" = "$L0" ] && [ "$(wc -l < "$T/routecalls")" = "$R0" ] && [ ! -e "$T/wo" ]'
rm -f "$STATE_DIR/STOP-ALL"
# #313 Wake button: the app writes wake-request; empty queue still wakes
WR=$STATE_DIR/wake-request; rm -f "$T/secst"
echo "WAITING: x" > "$IDLE"; echo '{"name":"claude"}' > "$WR"
out=$(sh "$S" 2>&1); rc=$?; sleep 0.2
check "W1 fresh wake-request, idle, empty queue: wake line typed, request + idle file gone" '[ $rc -eq 0 ] && typed | grep -qF "Wake button (automated wake-up): the user tapped Wake" && [ ! -e "$WR" ] && [ ! -f "$IDLE" ]'
n=$(typed | grep -c "Wake button")
echo "WAITING: x" > "$IDLE"; echo x > "$WR"; touch -d '20 minutes ago' "$WR"
out=$(sh "$S" 2>&1); sleep 0.2
check "W2 request 20 min old: dropped, no wake (still idle)" '[ ! -e "$WR" ] && [ -f "$IDLE" ] && [ "$(typed | grep -c "Wake button")" = "$n" ]'
rm -f "$IDLE"; echo x > "$WR"; out=$(sh "$S" 2>&1); sleep 0.2
echo "WAITING: x" > "$IDLE"; out=$(sh "$S" 2>&1); sleep 0.2
check "W3 request while busy: dropped, not kept for a later idle" '[ ! -e "$WR" ] && [ -f "$IDLE" ] && [ "$(typed | grep -c "Wake button")" = "$n" ]'
echo x > "$WR"; : > "$STATE_DIR/STOP-ALL"; out=$(sh "$S" 2>&1); sleep 0.2
check "W4 STOP-ALL: request ignored, nothing typed" '[ -f "$IDLE" ] && [ "$(typed | grep -c "Wake button")" = "$n" ]'
rm -f "$STATE_DIR/STOP-ALL" "$WR"
# #312 review wake: router heartbeat lists worker PRs waiting for me
HB=$STATE_DIR/router-heartbeat.json; rm -f "$T/secst"
hb() { now=$(date +%s); printf '{"time": %s, "workers": {"w1": {"state": "%s"}}, "review": [%s]}' "$(( now - $1 ))" "$2" "$3" > "$HB"; }
pr() { printf '{"card": 1, "pr": "u", "since": %s}' "$(( $(date +%s) - $1 ))"; }
rc_n() { typed | grep -c "Review queue"; }
echo "WAITING: x" > "$IDLE"; hb 10 busy "$(pr 600)"
out=$(sh "$S" 2>&1); rc=$?; sleep 0.2
check "R1 idle, empty queue, PR waiting 10 min: review wake typed, idle gone" '[ $rc -eq 0 ] && tm capture-pane -pJ -t work | grep -qF "Review queue (automated wake-up): 1 worker PR(s) wait for review, oldest 10 min; review/merge them first" && [ ! -f "$IDLE" ]'
n=$(rc_n)
echo "WAITING: x" > "$IDLE"; hb 10 busy "$(pr 60)"
out=$(sh "$S" 2>&1); sleep 0.2
check "R2 PR waiting 1 min (under grace): no wake" '[ -f "$IDLE" ] && [ "$(rc_n)" = "$n" ]'
hb 10 busy ""; out=$(sh "$S" 2>&1); sleep 0.2
check "R3 no PRs waiting: no wake" '[ -f "$IDLE" ] && [ "$(rc_n)" = "$n" ]'
hb 10 cap "$(pr 60)"; out=$(sh "$S" 2>&1); sleep 0.2
check "R4 worker at review cap: wakes at once (no grace)" 'typed | grep -qF "at review cap: w1" && [ ! -f "$IDLE" ]'
n=$(rc_n)
# #403: a starved worker wakes the manager at once
echo "WAITING: x" > "$IDLE"; now=$(date +%s)
printf '{"time": %s, "workers": {}, "review": [], "starved": [{"worker": "w9", "since": 1}]}' "$now" > "$HB"
out=$(sh "$S" 2>&1); sleep 0.2
check "R4s starved worker: wakes, names it" 'typed | grep -qF "w9 starved: queue worker-ok cards or split one" && [ ! -f "$IDLE" ]'
n=$(rc_n)
echo "WAITING: x" > "$IDLE"; hb 3600 busy "$(pr 7200)"
out=$(sh "$S" 2>&1); sleep 0.2
check "R5 heartbeat 1 h old (router stopped): no wake" '[ -f "$IDLE" ] && [ "$(rc_n)" = "$n" ]'
q 1 0 no 9; hb 10 busy "$(pr 600)"; out=$(sh "$S" 2>&1); sleep 0.2
check "R6 user items and PRs both: secretary line wins" 'typed | grep -qF "1 item(s) from the user, oldest 9 min" && [ "$(rc_n)" = "$n" ]'
rm -f "$HB" "$T/secst"
# #1598 flow breach: wakes only on a broken target, names the metric
echo "WAITING: x" > "$IDLE"; rm -f "$T/flowout"
out=$(sh "$S" 2>&1); sleep 0.2
check "F1 clean flow run: no wake" '[ -f "$IDLE" ] && ! tm capture-pane -pJ -t work | grep -q "flow target"'
printf 'ALARM busy: busy share target >= 80%%; action card-writer-tick\nALARM open_prs: open PRs target <= 15; action merger-run-now\n' > "$T/flowout"
out=$(sh "$S" 2>&1); sleep 0.2
check "F2 breach: wakes, names both metrics and targets" 'tm capture-pane -pJ -t work | grep -qF "Flow target (automated wake-up): flow target broken: busy (busy share, target >= 80%), open_prs (open PRs, target <= 15);" && [ ! -f "$IDLE" ]'
echo "WAITING: x" > "$IDLE"; n=$(tm capture-pane -pJ -t work | grep -c "flow target broken")
out=$(sh "$S" 2>&1); sleep 0.2
check "F3 same breach again within 60 min: not typed twice" '[ -f "$IDLE" ] && [ "$(tm capture-pane -pJ -t work | grep -c "flow target broken")" = "$n" ]'
touch -d '61 minutes ago' "$STATE_DIR/flow-woke"; out=$(sh "$S" 2>&1); sleep 0.2
check "F4 same breach after 60 min: wakes again" '[ ! -f "$IDLE" ]'
echo "WAITING: x" > "$IDLE"; printf 'ALARM errors: error min/worker/h target <= 1; action error-tick-report\n' > "$T/flowout"
out=$(sh "$S" 2>&1); sleep 0.2
check "F5 a different breach wakes at once" '[ ! -f "$IDLE" ] && tm capture-pane -pJ -t work | grep -qF "broken: errors (error min/worker/h, target <= 1)"'
echo "WAITING: x" > "$IDLE"; q 1 0 no 9; out=$(sh "$S" 2>&1); sleep 0.2
check "F6 user item beats the flow line" 'tm capture-pane -pJ -t work | grep -qF "1 item(s) from the user, oldest 9 min"'
rm -f "$T/secst" "$T/flowout" "$STATE_DIR/flow-woke"
# #1087 idle = asleep: ends an idle session once; a user item starts a fresh one
export ASLEEP_ENABLED=1 START_CMD=$T/start
printf '#!/bin/sh\necho x >> "%s/starts"\n' "$T" > "$T/start"; chmod +x "$T/start"
fresh_server
q 0 0 no 0; rm -f "$HB" "$STATE_DIR/handoff.md"
echo "WAITING: user answers" > "$IDLE"
out=$(sh "$S" 2>&1); sleep 0.2
check "Z1 idle 0 min: not asleep yet" '[ -f "$IDLE" ] && [ ! -e "$STATE_DIR/asleep" ] && ! typed | grep -q "/exit"'
touch -d '40 minutes ago' "$IDLE"
# #1878: Z2 failed in CI with an empty out and no reason. Trace this run (sh -x) and, if /exit is
# not typed, put the guard's decision, the session state and the wake log in out (shown on FAIL only).
out=$(sh -x "$S" 2>&1); sleep 0.2
for _ in $(seq 25); do typed | grep -qF "/exit" && break; sleep 0.2; done
if ! typed | grep -qF "/exit"; then
  _g=$("$CUTOVER_CMD" is-new replies 2>&1); _grc=$?
  out="Z2 diag: replies is-new rc=$_grc out=[$_g] CUTOVER_CMD=$CUTOVER_CMD ($([ -x "$CUTOVER_CMD" ] && echo executable || echo NOT executable)) CUTOVER_STATE=$CUTOVER_STATE ($(find "$CUTOVER_STATE" 2>&1 | tr '\n' ' '))
      session: $(tm has-session -t work 2>&1 && echo present || echo MISSING); idle file: $(ls -l --time-style=+%T "$IDLE" 2>&1)
      pane: $(typed | tr -s '\n' '|' | cut -c1-300)
      log: $(tail -n 8 "$STATE_DIR/claude-work.log" 2>&1 | tr '\n' '|')
      trace tail: $(printf '%s' "$out" | tail -n 40)"
fi
check "Z2 idle 40 min, nothing waits: /exit typed, asleep set, idle gone" 'typed | grep -qF "/exit" && [ -e "$STATE_DIR/asleep" ] && [ ! -f "$IDLE" ]'
fresh_server
out=$(sh "$S" 2>&1); sleep 0.2
check "Z3 asleep, nothing new: no second /exit, no start" '! typed | grep -q "/exit" && [ ! -e "$T/starts" ] && [ -e "$STATE_DIR/asleep" ]'
q 1 0 no 9
out=$(sh "$S" 2>&1)
check "Z4 user wrote: asleep removed, one start, handoff names it" '[ ! -e "$STATE_DIR/asleep" ] && [ "$(wc -l < "$T/starts")" = 1 ] && grep -q "1 item(s) from the user" "$STATE_DIR/handoff.md"'
out=$(sh "$S" 2>&1)
check "Z5 awake again: no second start" '[ "$(wc -l < "$T/starts")" = 1 ]'
q 0 0 no 0; rm -f "$STATE_DIR/handoff.md" "$T/starts"
echo "WAITING: x" > "$IDLE"; touch -d '40 minutes ago' "$IDLE"
out=$(ASLEEP_ENABLED='' sh "$S" 2>&1)
check "Z6 switch off: never ends the session" '[ -f "$IDLE" ] && [ ! -e "$STATE_DIR/asleep" ]'
unset ASLEEP_ENABLED START_CMD
# #1596 manager-off switch: no wake while set; expiry wakes; 4 h cap
MO=$STATE_DIR/MANAGER-OFF
q 1 0 no 9; echo "WAITING: x" > "$IDLE"
echo $(( $(date +%s) + 600 )) > "$MO"
out=$(sh "$S" 2>&1); rc=$?
check "M1 manager-off set: nothing typed, idle kept, file kept" '[ $rc -eq 0 ] && ! typed | grep -q "Secretary" && [ -f "$IDLE" ] && [ -e "$MO" ]'
echo $(( $(date +%s) - 5 )) > "$MO"
out=$(sh "$S" 2>&1)
check "M2 expired: next tick wakes, file removed" 'typed | grep -q "Secretary" && [ ! -e "$MO" ]'
q 1 0 no 9; echo "WAITING: x" > "$IDLE"; tm respawn-pane -k -t work cat; sleep 1
echo $(( $(date +%s) + 99999 )) > "$MO"; touch -d '5 hours ago' "$MO"
out=$(sh "$S" 2>&1)
check "M3 end set far ahead, file 5 h old: 4 h cap, expired, wakes" 'typed | grep -q "Secretary" && [ ! -e "$MO" ]'
q 1 0 no 9; echo "WAITING: x" > "$IDLE"; tm respawn-pane -k -t work cat; sleep 1
echo junk > "$MO"; out=$(sh "$S" 2>&1)
check "M4 unreadable file counts as ended" 'typed | grep -q "Secretary" && [ ! -e "$MO" ]'
q 0 0 no 0; rm -f "$IDLE"
# tools/manager-off writes at most 4 h
MOT=$HERE/../../../tools/manager-off
STATE_DIR=$T/mo sh "$MOT" 9999 >/dev/null; e=$(cat "$T/mo/MANAGER-OFF"); n=$(date +%s)
check "M5 tools/manager-off 9999 min is cut to 240" '[ $((e - n)) -le 14400 ] && [ $((e - n)) -gt 14300 ]'
STATE_DIR=$T/mo sh "$MOT" --clear >/dev/null
check "M6 --clear removes it; bad arg exits 2" '[ ! -e "$T/mo/MANAGER-OFF" ] && { STATE_DIR=$T/mo sh "$MOT" abc 2>/dev/null; [ $? -eq 2 ]; }'
# Office watchdog age: #481 replaced #476's check; tests are in
# test_watchdog_age.sh.
# #1413: an inline env comment is named in the log each tick
printf '#!/bin/sh\necho "/h/x.env:3: A has an inline comment"\nexit 1\n' > "$T/le"; chmod +x "$T/le"
out=$(LINT_ENV_CMD=$T/le sh "$S" 2>&1)
check "E1 env lint hit is logged" 'grep -q "wake: env lint: /h/x.env:3: A has" "$STATE_DIR/claude-work.log"'
# #1744: a wake is wanted but no idle flag: one log line per reason
rm -f "$IDLE" "$STATE_DIR/wake-noflag"; q 0 0 no 0; : > "$STATE_DIR/claude-work.log"
touch "$STATE_DIR/wake-request"; sh "$S" >/dev/null 2>&1
touch "$STATE_DIR/wake-request"; sh "$S" >/dev/null 2>&1
n=$(grep -c "but no idle flag" "$STATE_DIR/claude-work.log")
check "N1 #1744: Wake tap with no flag: logged once, not per tick" '[ "$n" = 1 ] && grep -q "Wake button.*no idle flag" "$STATE_DIR/claude-work.log"'
q 2 0 no 9; sh "$S" >/dev/null 2>&1; sh "$S" >/dev/null 2>&1
n=$(grep -c "but no idle flag" "$STATE_DIR/claude-work.log")
check "N2 #1744: reason changes (queue due): one more line" '[ "$n" = 2 ] && grep -q "Secretary.*no idle flag" "$STATE_DIR/claude-work.log"'
q 0 0 no 0; sh "$S" >/dev/null 2>&1
check "N3 #1744: nothing wanted: no new line, state reset" '[ "$(grep -c "but no idle flag" "$STATE_DIR/claude-work.log")" = 2 ] && [ ! -e "$STATE_DIR/wake-noflag" ]'
# #1859: cut-over switch. Real tools/cutover on a private state dir.
export CUTOVER_CMD=$HERE/../../../tools/cutover CUTOVER_STATE=$T/cut
mkdir -p "$T/cut"
: > "$STATE_DIR/claude-work.log"
rm -f "$IDLE" "$STATE_DIR/wake-request" "$STATE_DIR/board-snapshot.txt" "$T/listcalls"
touch "$IDLE" "$STATE_DIR/wake-request"; q 2 0 no 9
"$CUTOVER_CMD" board new >/dev/null 2>&1
before=$(typed); out=$(sh "$S" 2>&1); rc=$?
check "WN1 #1859 board new: exit 0, no wake line typed" '[ $rc -eq 0 ] && [ "$(typed)" = "$before" ]'
check "WN2 #1859 board new: flags untouched, no snapshot, no board call" '[ -e "$STATE_DIR/wake-request" ] && [ -e "$IDLE" ] && [ ! -e "$STATE_DIR/board-snapshot.txt" ] && [ ! -e "$T/listcalls" ]'
check "WN3 #1859 board new: says so in the log" 'grep -q "board is new" "$STATE_DIR/claude-work.log"'
"$CUTOVER_CMD" board old >/dev/null 2>&1
out=$(sh "$S" 2>&1); rc=$?
check "WN4 #1859 board old: works as before (snapshot, request read)" '[ $rc -eq 0 ] && [ -e "$STATE_DIR/board-snapshot.txt" ] && [ ! -e "$STATE_DIR/wake-request" ]'
rm -f "$IDLE" "$STATE_DIR/wake-request"; q 0 0 no 0
# #1871: cut-over switch for pair "review": new types no review line
echo "WAITING: x" > "$IDLE"; hb 10 busy "$(pr 600)"; : > "$STATE_DIR/claude-work.log"
for w in old shadow; do
  "$CUTOVER_CMD" review $w >/dev/null 2>&1; echo "WAITING: x" > "$IDLE"
  out=$(sh "$S" 2>&1); sleep 0.2
  check "RC-$w #1871 review $w: review line typed as before" 'echo "$out" | grep -q "wait for review, oldest 10 min" && [ ! -f "$IDLE" ]'
done
"$CUTOVER_CMD" review new >/dev/null 2>&1; echo "WAITING: x" > "$IDLE"
out=$(sh "$S" 2>&1); rc=$?; sleep 0.2
check "RC-new #1871 review new: no review line typed, idle flag kept" '[ $rc -eq 0 ] && ! echo "$out" | grep -q "wait for review" && [ -f "$IDLE" ]'
"$CUTOVER_CMD" review old >/dev/null 2>&1; rm -f "$IDLE"; hb 10 busy ""
# #338/#373: a plain timeout can hang on a child; always -k
check "K1 every timeout has -k (kill after TERM)" '! grep -nE "\btimeout [0-9]" "$S"'
tm kill-server 2>/dev/null; rm -rf "$T"
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
