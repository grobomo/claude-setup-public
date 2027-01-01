#!/bin/sh
# restart-claude-work.sh v3
# Ends the current Claude session cleanly so a FRESH one takes over:
#   1. refuses unless Claude wrote a handoff in the last 30 minutes
#      (~/.local/state/claude-setup/handoff.md: what it did, what is next);
#   2. writes the session state (write-session-state.py);
#   3. writes $STATE/RESTART-HANDOFF, then schedules claude-work.service
#      to start in 1 and 90 seconds (systemd-run; the start waits on the lock);
#   4. ends the Claude that ran it (SIGTERM); refuses (exit 3) unless
#      that Claude or its direct parent (the cl wrapper) holds the lock.
# Before ending Claude it touches $STATE/RESTART-HANDOFF: start-claude-work.sh
# then tags the start "handoff", which does not count as a crash for the
# back-off (#1411; a marker older than 10 min is ignored).
# It also stamps $ST/HANDOFF-EXPECTED: show-session-facts.sh raises pain
# handoff_missing (rca 0009, #1991) if the fresh start finds no handoff.
# The fresh session's start hook shows handoff + state + facts.
# Run by Claude itself (via Bash) at a logical break. No sudo.
# Env (tests): CLAUDE_LOCK, STATE_DIR, START_CMD,
# SESSION_TRANSCRIPT, DELAY (1), DELAY2 (90), DOING_CMD.
# #1631: before ending Claude it sets the task line to the daily admin card.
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
# v3 (#371): since #306 the cl wrapper holds the lock and starts Claude
# without it (9>&-), so the holder is Claude's direct parent. Only that
# one parent counts, never a further ancestor; the Claude is still the
# process ended (cl then exits and frees the lock).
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
ppid=$(awk '/^PPid:/{print $2}' "/proc/$pid/status" 2>/dev/null)
if ! holds_lock "$pid" && ! holds_lock "${ppid:-0}"; then
  log "REFUSED: neither this Claude (pid $pid) nor its parent (cl, pid ${ppid:-?}) holds $LOCK; ending another session would be wrong. Exit this session yourself."
  exit 3
fi

if [ -n "${SESSION_TRANSCRIPT:-}" ]; then T="--transcript $SESSION_TRANSCRIPT"; else T=""; fi
# shellcheck disable=SC2086
python3 -I "$HERE/write-session-state.py" $T --out "$ST/session-state.md" >/dev/null \
  || { log "ERROR: could not write session state"; exit 1; }

# #4844: the four fixed handoff fields (same writer as the PreCompact
# hook), so a planned restart keeps the resume point. Best effort: a
# refused field is logged in handoff-fields.log, the restart goes on.
# shellcheck disable=SC2086
log "$(python3 -I "$HERE/precompact-save-state.py" --fields-only ${SESSION_TRANSCRIPT:-} 2>&1 | head -c 400)"

# #4735: marker first, then the start, then SIGTERM. The start used to be
# scheduled before a 40 s tools/doing call: it ran before the marker
# existed, saw a live lock, exited "nothing to do", and the next try was
# the 60 s timer (~82 s gap). With the marker already there, the start
# waits on the lock (start-claude-work.sh, #3876) and takes over at once.
echo "$pid" > "$ST/RESTART-HANDOFF"  # pid ended: start-claude-work may SIGKILL it (#3876)
touch "$ST/HANDOFF-EXPECTED"
D=${DELAY:-1}; D2=${DELAY2:-90}  # second start: the old lock may be slow (#3876)
if [ -n "${START_CMD:-}" ]; then
  sh -c "sleep $D; $START_CMD" >/dev/null 2>&1 9>&- &
  sh -c "sleep $D2; $START_CMD" >/dev/null 2>&1 9>&- &
else
  for d in "$D" "$D2"; do
    systemd-run --user --quiet --on-active="${d}s" --timer-property=AccuracySec=1s \
      systemctl --user start claude-work.service || { log "ERROR: could not schedule the start"; exit 1; }
  done
fi
log "handoff ok, state written, fresh start in ${D}s and ${D2}s; ending Claude pid $pid"
# #1631: Now must not go empty while the session is down: point the task
# line at today's admin card (best effort, capped; DOING_CMD: tests).
# #4735: in the background (own session, survives Claude's exit), so it
# never delays the SIGTERM.
setsid timeout 40 "${DOING_CMD:-$HERE/../../../tools/doing}" "admin restart session" </dev/null >/dev/null 2>&1 9>&- &
kill -TERM "$pid"
