#!/bin/sh
# restart-claude-work.sh v2
# Ends the current Claude session cleanly so a FRESH one takes over:
#   1. refuses unless Claude wrote a handoff in the last 30 minutes
#      (~/.local/state/claude-setup/handoff.md: what it did, what is next);
#   2. writes the session state (write-session-state.py);
#   3. schedules claude-work.service to start in 20 seconds (systemd-run);
#   4. ends the Claude that ran it (SIGTERM); refuses (exit 3) if that
#      Claude does not hold the lock.
# The fresh session's start hook shows handoff + state + facts.
# Run by Claude itself (via Bash) at a logical break. No sudo.
# Env (tests): CLAUDE_LOCK, STATE_DIR, START_CMD,
# SESSION_TRANSCRIPT, DELAY (20).
set -eu
# A Claude Bash shell has no XDG_RUNTIME_DIR; systemctl/systemd-run --user
# then cannot find the user bus (#315). RUN_USER_DIR: tests only.
R=${RUN_USER_DIR:-/run/user/$(id -u)}
if [ -z "${XDG_RUNTIME_DIR:-}" ] && [ -d "$R" ]; then XDG_RUNTIME_DIR=$R; export XDG_RUNTIME_DIR; fi
HERE=$(cd "$(dirname "$0")" && pwd)
LOCK=${CLAUDE_LOCK:-$HOME/.cache/claude/claude.lock}
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
LOG=$ST/claude-work.log
log() { echo "$(date '+%F %T') restart: $*" >> "$LOG"; echo "$*"; }
mkdir -p "$ST"

H=$ST/handoff.md
if [ ! -s "$H" ] || [ -z "$(find "$H" -mmin -30 2>/dev/null)" ]; then
  log "REFUSED: write $H first (what you did, what is next), then rerun"; exit 2
fi

# The Claude to end: the one that ran this script (first process named
# claude among our ancestors), and only if it holds the lock. Found by
# looking, never taken from the environment: Claude Code itself sets
# CLAUDE_PID, and an earlier version trusting that variable killed the
# real session during a test (2026-12-06 19:34). v1 ended whichever
# Claude held the lock; when the caller did not hold it, the wrong
# session died and two Claudes ran on low RAM (2026-12-07 12:46).
holds_lock() {
  for fd in "/proc/$1"/fd/*; do
    [ "$(readlink "$fd" 2>/dev/null)" = "$LOCK" ] && return 0
  done
  return 1
}
pid=""
p=$$
while [ "${p:-0}" -gt 1 ]; do
  p=$(awk '/^PPid:/{print $2}' "/proc/$p/status" 2>/dev/null)
  [ "$(cat "/proc/${p:-0}/comm" 2>/dev/null)" = claude ] && pid=$p && break
done
[ -n "$pid" ] || { log "ERROR: not run from inside a Claude session"; exit 1; }
if ! holds_lock "$pid"; then
  log "REFUSED: this Claude (pid $pid) does not hold $LOCK; ending another session would be wrong. Exit this session yourself."
  exit 3
fi

if [ -n "${SESSION_TRANSCRIPT:-}" ]; then T="--transcript $SESSION_TRANSCRIPT"; else T=""; fi
# shellcheck disable=SC2086
python3 -I "$HERE/write-session-state.py" $T --out "$ST/session-state.md" >/dev/null \
  || { log "ERROR: could not write session state"; exit 1; }

D=${DELAY:-20}
if [ -n "${START_CMD:-}" ]; then
  sh -c "sleep $D; $START_CMD" >/dev/null 2>&1 &
else
  systemd-run --user --quiet --on-active="${D}s" --timer-property=AccuracySec=1s \
    systemctl --user start claude-work.service || { log "ERROR: could not schedule the start"; exit 1; }
fi
log "handoff ok, state written, fresh start in ${D}s; ending Claude pid $pid"
kill -TERM "$pid"
