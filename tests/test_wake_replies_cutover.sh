#!/bin/bash
# Tests for #1878: the replies cut-over switch in wake-idle-claude.sh and
# run-weekly-process-note.sh (plan rebuild-phase-5 step 7, second half).
# new: no Wake-button line, no report item; the secretary-queue line
# still types when status counts a waiting item (#3222: under new the
# secretary counts only p0/alert/gsu-fail/chat, not hub kinds).
# old/shadow/missing: as before. Real tmux on a private socket, fake
# secretary and board, real tools/cutover on a temp switch dir.
# shellcheck disable=SC2016,SC2034
ROOT=$(cd "$(dirname "$0")/.." && pwd)
CD=$ROOT/modules/claude/continuous-work
WAKE=${WAKE:-$CD/wake-idle-claude.sh}
NOTE=${NOTE:-$CD/run-weekly-process-note.sh}
T=$(mktemp -d)
export STATE_DIR=$T/state TMUX_SOCKET=wrc$$ WORK_SESSION=work BOARD_CMD=$T/board IDLE_QUIET_SECS=90
export MERGE_TIMER_FILE=$T/mt WAKE_ENTER_DELAY=0.3 SYSTEMCTL_CMD=false
export CUTOVER_CMD=$ROOT/tools/cutover CUTOVER_STATE=$T/cut SECRETARY_CMD=$T/sec
mkdir -p "$STATE_DIR" "$T/cut"
pass=0; fail=0; out=""
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
tm() { tmux -L "$TMUX_SOCKET" "$@"; }
trap 'tm kill-server 2>/dev/null; rm -rf "$T"' EXIT INT TERM
printf '#!/bin/sh\nexit 0\n' > "$T/board"; chmod +x "$T/board"
printf '#!/bin/sh\necho "waiting 2, given 0, outbox 0, failing no, oldest 9 min"\n' > "$T/sec"; chmod +x "$T/sec"
printf '#!/bin/sh\nexit 0\n' > "$T/flow"; export FLOW_CMD=$T/flow
tm new-session -d -s work -x 200 -y 20 cat; sleep 0.2
IDLE=$STATE_DIR/claude-idle
run() {  # $1 = switch word ("" = no file); $2 = wake-request yes/no
  rm -f "$CUTOVER_STATE/cutover/replies" 2>/dev/null; [ -z "$1" ] || "$CUTOVER_CMD" replies "$1" >/dev/null
  tm respawn-pane -k -t work cat; tm clear-history -t work; sleep 0.3
  echo "WAITING: x" > "$IDLE"; rm -f "$STATE_DIR/wake-request"
  [ "$2" != yes ] || touch "$STATE_DIR/wake-request"
  out=$(sh "$WAKE" 2>&1); sleep 0.3; out="$out $(tm capture-pane -p -t work)"
}
for w in "" old shadow; do
  run "$w" no
  check "wake ${w:-missing}: secretary line typed as before" 'echo "$out" | grep -q "item(s) from the user.*tools/secretary next"'
  run "$w" yes
  check "wake ${w:-missing}: Wake button line typed as before" 'echo "$out" | grep -q "tapped Wake"'
done
printf '#!/bin/sh\necho "waiting 1, given 0, outbox 0, failing no, oldest 10 min"\n' > "$T/sec"
run new no
check "wake new, waiting 1: secretary line typed" 'echo "$out" | grep -q "item(s) from the user.*tools/secretary next"'
printf '#!/bin/sh\necho "waiting 0, given 0, outbox 0, failing no, oldest 0 min"\n' > "$T/sec"
run new no
check "wake new, waiting 0: no secretary line" '! echo "$out" | grep -q "tools/secretary next"'
run new yes
check "wake new: no Wake button line" '! echo "$out" | grep -q "tapped Wake"'

# weekly report runner
printf 'print("DRAFT")\n' > "$T/draft"
printf 'import os, sys\nopen(os.environ["T"]+"/sec.ran","a").write("x\\n")\n' > "$T/sec2"
export T DRAFT=$T/draft SECRETARY=$T/sec2 LOG=$T/st/w.log WEEK=2026-W51
note() { rm -f "$T/sec.ran" "$STATE_DIR/weekly-note-week"; [ -z "$1" ] || "$CUTOVER_CMD" replies "$1" >/dev/null; [ -n "$1" ] || rm -f "$CUTOVER_STATE/cutover/replies"; sh "$NOTE"; rc=$?; }
for w in "" old shadow; do
  note "$w"
  check "report ${w:-missing}: item posted as before" '[ $rc -eq 0 ] && [ -f "$T/sec.ran" ]'
done
note new
check "report new: nothing posted, rc 0, log line" '[ $rc -eq 0 ] && [ ! -f "$T/sec.ran" ] && grep -q "replies switch new: skipped" "$LOG"'
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
