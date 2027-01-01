#!/usr/bin/env bash
# Tests for restart-claude-work.sh with a stand-in "claude" process (a
# renamed bash holding a test lock) and a fake start command.
# Usage: bash tests/test_restart_claude_work.sh [SCRIPT]
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/restart-claude-work.sh}
T=$(mktemp -d)
# Clean up even when interrupted (Lesson 28).
trap 'rm -rf "$T"' EXIT INT TERM
# #1631: a fake tools/doing
export DOING_CMD=$T/doing; printf '#!/bin/sh\necho "$*" >> "%s/doing.log"; sleep 3\n' "$T" > "$T/doing"; chmod +x "$T/doing"
export CLAUDE_LOCK=$T/claude.lock STATE_DIR=$T/st START_CMD="touch $T/started; test -e $T/st/RESTART-HANDOFF && touch $T/started-after-marker" DELAY=1
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      output: $out"; fail=$((fail+1)); fi; }
echo '{"type":"user","timestamp":"2026-12-06T10:00:00Z","message":{"content":"user asked for X"}}' > "$T/t.jsonl"
export SESSION_TRANSCRIPT=$T/t.jsonl
mkdir -p "$STATE_DIR"
cp "$(command -v bash)" "$T/claude"
# Run the script the way Claude does: as a child of a process named
# claude. $1: "lock" = that Claude holds the lock first. Output -> $T/out.
in_claude() {
  rm -f "$T/out"
  if [ "$1" = lock ]; then
    "$T/claude" -c "exec 9>'$CLAUDE_LOCK'; flock 9; sh '$S' >'$T/out' 2>&1; sleep 60 9>&-" >/dev/null 2>&1 &
  else
    "$T/claude" -c "sh '$S' >'$T/out' 2>&1; echo \$? >>'$T/out'; sleep 60" >/dev/null 2>&1 &
  fi
  C=$!; sleep 2; out=$(cat "$T/out" 2>/dev/null)
}
# H: another Claude holding the lock (the 2026-12-07 incident setup).
"$T/claude" -c "exec 9>'$CLAUDE_LOCK'; flock 9; sleep 60 9>&-; true" >/dev/null 2>&1 & H=$!
sleep 1

out=$(sh "$S" 2>&1); rc=$?
check "1 no handoff: refused (exit 2), Claude untouched" '[ $rc -eq 2 ] && [[ "$out" == REFUSED* ]] && kill -0 $H'
echo "old notes" > "$STATE_DIR/handoff.md"; touch -d "2 hours ago" "$STATE_DIR/handoff.md"
out=$(sh "$S" 2>&1); rc=$?
check "2 stale handoff (2 h old): refused" '[ $rc -eq 2 ] && kill -0 $H'
echo "Did: A. Next: B." > "$STATE_DIR/handoff.md"
# Double fork: the script's parent becomes init, so no claude ancestor
# (needed because the tests themselves may run under a real Claude).
( ( sleep 0.5; sh "$S" >"$T/o7" 2>&1; echo "rc=$?" >>"$T/o7" ) & ); sleep 2
out=$(cat "$T/o7"); rc=${out##*rc=}
check "7 not run from a Claude: exit 1, holder untouched" '[ $rc -eq 1 ] && [[ "$out" == *"not run from inside"* ]] && kill -0 $H'
in_claude nolock
check "9 caller lacks the lock: REFUSED exit 3" '[[ "$out" == REFUSED* ]] && [[ "$out" == *3 ]]'
check "9b ... the other Claude (lock holder) survives" 'kill -0 $H'
check "9c ... the caller survives too" 'kill -0 $C'
kill $C $H 2>/dev/null; sleep 1
sleep 300 >/dev/null 2>&1 & DECOY=$!
CLAUDE_PID=$DECOY in_claude lock
sleep 1
check "8 CLAUDE_PID (set by Claude Code) is ignored: decoy untouched" 'kill -0 $DECOY'
kill $DECOY 2>/dev/null
check "3 caller holds the lock: state written" 'grep -q "user asked for X" "$STATE_DIR/session-state.md"'
check "4 ended the calling Claude" '! kill -0 $C 2>/dev/null'
check "5 fresh start was scheduled and ran" '[ -e "$T/started" ]'
check "5b #1631 task line set to the admin card before ending Claude" '[ "$(cat "$T/doing.log")" = "admin restart session" ]'
check "5c #3876 second start scheduled at +90 s (and first at +1 s)" 'grep -q "fresh start in 1s and 90s" "$STATE_DIR/claude-work.log" && grep -q "DELAY2:-90" "$S" && grep -q "DELAY:-1}" "$S"'
check "5f #4735 marker written before the start ran (slow doing cannot delay it)" '[ -e "$T/started-after-marker" ]'
check "5d marker holds the ended pid" 'grep -qx "$C" "$STATE_DIR/RESTART-HANDOFF"'
check "5e #3876 timer: OnBootSec=1min, OnUnitActiveSec=1min" 'grep -qx "OnBootSec=1min" "$HERE/claude-work.timer" && grep -qx "OnUnitActiveSec=1min" "$HERE/claude-work.timer"'
check "6 logged" 'grep -q "ending Claude pid $C" "$STATE_DIR/claude-work.log"'
check "6b #1411 handoff marker written for the start script" '[ -e "$STATE_DIR/RESTART-HANDOFF" ]'
check "6c #1991 handoff-expected stamp written for the start hook" '[ -e "$STATE_DIR/HANDOFF-EXPECTED" ]'

# 10: #315. A Claude Bash shell has no XDG_RUNTIME_DIR; the scheduling
# step (systemd-run --user, stubbed) must see it set.
mkdir -p "$T/bin" "$T/run"
printf '#!/bin/sh\necho "xdg=${XDG_RUNTIME_DIR:-UNSET}" > "%s/sdrun"\n' "$T" > "$T/bin/systemd-run"
chmod +x "$T/bin/systemd-run"
echo "Did: A. Next: B." > "$STATE_DIR/handoff.md"
rm -f "$T/sdrun"
env -u XDG_RUNTIME_DIR -u START_CMD PATH="$T/bin:$PATH" RUN_USER_DIR="$T/run" \
  "$T/claude" -c "exec 9>'$CLAUDE_LOCK'; flock 9; sh '$S' >'$T/out10' 2>&1; sleep 60 9>&-" >/dev/null 2>&1 &
C=$!; sleep 2; out=$(cat "$T/sdrun" 2>/dev/null; cat "$T/out10" 2>/dev/null)
check "10 XDG_RUNTIME_DIR unset: script sets it before systemd-run" '[ "$(cat "$T/sdrun")" = "xdg=$T/run" ]'
rm -f "$T/sdrun"; echo "Did: A. Next: B." > "$STATE_DIR/handoff.md"
env -u START_CMD XDG_RUNTIME_DIR=/already/set PATH="$T/bin:$PATH" RUN_USER_DIR="$T/run" \
  "$T/claude" -c "exec 9>'$CLAUDE_LOCK'; flock 9; sh '$S' >'$T/out10' 2>&1; sleep 60 9>&-" >/dev/null 2>&1 &
C2=$!; sleep 2; out=$(cat "$T/sdrun" 2>/dev/null)
check "10b already set: left alone" '[ "$out" = "xdg=/already/set" ]'
rm -f "$T/sdrun"; echo "Did: A. Next: B." > "$STATE_DIR/handoff.md"
env -u XDG_RUNTIME_DIR -u START_CMD PATH="$T/bin:$PATH" RUN_USER_DIR="$T/nonexistent" \
  "$T/claude" -c "exec 9>'$CLAUDE_LOCK'; flock 9; sh '$S' >'$T/out10' 2>&1; sleep 60 9>&-" >/dev/null 2>&1 &
C3=$!; sleep 2; out=$(cat "$T/sdrun" 2>/dev/null)
check "10c dir missing: stays unset" '[ "$out" = "xdg=UNSET" ]'
kill $C2 $C3 2>/dev/null

# 11: #371. The real launcher (modules/claude/lock/cl, since #306) holds
# the lock itself and starts Claude WITHOUT it (9>&-). Same shape here:
# wrapper "cl" -> "claude" (no lock fd) -> the script.
cp "$(command -v bash)" "$T/cl"
printf '%s\n' "sh '$S' >'$T/out11' 2>&1; echo \$? >>'$T/out11'; sleep 60" > "$T/claude-body"
printf '%s\n' "exec 9>'$CLAUDE_LOCK'; flock 9" \
  "'$T/claude' '$T/claude-body' 9>&- & echo \$! >'$T/cpid'; wait" \
  "echo END >>'$T/wrap'; sleep 60 9>&-" > "$T/cl-body"
rm -f "$T/started" "$T/wrap"; echo "Did: A. Next: B." > "$STATE_DIR/handoff.md"
"$T/cl" "$T/cl-body" >/dev/null 2>&1 & W=$!
sleep 3; C=$(cat "$T/cpid"); out=$(cat "$T/out11" 2>/dev/null)
check "11 lock held by the cl wrapper: not refused" '[[ "$out" != *REFUSED* ]] && [[ "$out" == *"ending Claude pid $C"* ]]'
check "11b ... the Claude (not the wrapper) was ended" '! kill -0 $C 2>/dev/null && grep -q END "$T/wrap"'
check "11c ... fresh start scheduled" '[ -e "$T/started" ]'
kill $W 2>/dev/null; sleep 1
# 12: only the DIRECT parent counts: lock two levels up -> refused.
printf '%s\n' "exec 9>'$CLAUDE_LOCK'; flock 9" \
  "'$T/cl' -c \"'$T/claude' '$T/claude-body'; true\" 9>&- & echo \$! >'$T/mid'; wait" > "$T/gp-body"
rm -f "$T/out11"; echo "Did: A. Next: B." > "$STATE_DIR/handoff.md"
"$T/cl" "$T/gp-body" >/dev/null 2>&1 & G=$!
sleep 3; out=$(cat "$T/out11" 2>/dev/null)
check "12 lock held by a grandparent only: REFUSED exit 3" '[[ "$out" == REFUSED* ]] && [[ "$out" == *3 ]]'
pkill -P "$(cat "$T/mid")" 2>/dev/null; kill $G "$(cat "$T/mid")" 2>/dev/null

kill "$C" "$H" 2>/dev/null; rm -rf "$T"
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
