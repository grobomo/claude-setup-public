#!/bin/sh
# start-claude-work.sh v3
# Starts Claude in a tmux session named "work", unless a Claude already
# runs. Run by claude-work.service (at boot and every minute, from
# claude-work.timer): together they are the autostart and the watchdog.
#
# Rules:
# - A Claude holds the lock (modules/claude/lock/cl): do nothing. Never touches a
#   running Claude.
# - Lock free: start a fresh Claude via cl (takes the lock) with a short
#   prompt, inside tmux, so SSH drops do not kill it.
# - Back-off: after 3 starts within an hour, stop starting and write an
#   alert file (the start hook shows it; a human or later fix must look).
#   Planned handoff restarts (#1411) are not crashes: restart-claude-work.sh
#   touches $STATE/RESTART-HANDOFF, the next start is tagged "handoff" and
#   removes it. Handoff starts have their own cap (MAX_HANDOFF_STARTS, 8
#   per hour); over it: the same BACKOFF + alert, worded "handoff restarts".
#   A marker older than 10 min is stale: removed, the start counts as a crash.
# User: "tmux attach -t work" to watch or take over; Ctrl-b d to leave.
# The session lives on when Claude exits (remain-on-exit): the next start
# reruns Claude in the same pane, so an attached user stays attached.
# By hand (#305): `start-work` (= this script --by-hand) is how the
# user starts the manager after a kill: same lock, same session, so the
# next watchdog tick sees it as running. A hand start is tagged "hand"
# (not counted for back-off, and back-off does not block it: the human
# looking is what the alert asks for). On a terminal it then attaches.
# Pause: touch ~/.local/state/claude-setup/PAUSE (expires after 60 min).
# Also waits while a package manager (dnf, apt, apk) is running.
# Env (tests): CLAUDE_LOCK, CL_CMD, TMUX_SOCKET, WORK_SESSION, STATE_DIR,
# PROJECT_DIR, MAX_STARTS (3), MAX_HANDOFF_STARTS (8), WINDOW_SECS (3600), PAUSE_MINS (60),
# BUSY_PATTERN (pgrep -x pattern of package managers),
# MEMORY_HIGH (700M; soft cap on the tmux scope),
# HANDOFF_WAIT (120), KILL_AFTER (60), HANDOFF_POLL (1) for the planned-restart lock wait.
set -eu
# A Claude Bash shell has no XDG_RUNTIME_DIR; systemctl/systemd-run --user
# then cannot find the user bus (#315). RUN_USER_DIR: tests only.
R=${RUN_USER_DIR:-/run/user/$(id -u)}
if [ -z "${XDG_RUNTIME_DIR:-}" ] && [ -d "$R" ]; then XDG_RUNTIME_DIR=$R; export XDG_RUNTIME_DIR; fi
# `sudo -iu claude start-work` can leave ~/.local/bin off PATH; then gh-based
# tools in the new session fail (#306). Passed to tmux with -e below (#308).
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) PATH=$HOME/.local/bin:$PATH; export PATH ;; esac
# #820: gh shim first: the interactive Claude's gh calls are logged too.
[ -x "${PROJECT_DIR:-$HOME/claude-setup}/tools/gh-shim/gh" ] &&
  PATH=${PROJECT_DIR:-$HOME/claude-setup}/tools/gh-shim:$PATH && export PATH
BYHAND=""; [ "${1:-}" = --by-hand ] && BYHAND=1
LOCK=${CLAUDE_LOCK:-$HOME/.cache/claude/claude.lock}
STATE=${STATE_DIR:-$HOME/.local/state/claude-setup}
P=${PROJECT_DIR:-$HOME/claude-setup}
CL=${CL_CMD:-$P/modules/claude/lock/cl}
S=${WORK_SESSION:-work}
MAX=${MAX_STARTS:-3}; MAXH=${MAX_HANDOFF_STARTS:-8}; WIN=${WINDOW_SECS:-3600}
mkdir -p "$STATE" "$(dirname "$LOCK")"
LOG=$STATE/claude-work.log; STARTS=$STATE/claude-work.starts; ALERT=$STATE/ALERT-claude-work
tm() { if [ -n "${TMUX_SOCKET:-}" ]; then tmux -L "$TMUX_SOCKET" "$@"; else tmux "$@"; fi; }
log() { echo "$(date '+%F %T') $*" >> "$LOG"; echo "$*"; }
alive() { [ "$(tm display -p -t "$S" '#{pane_dead}' 2>/dev/null)" = 0 ]; }
# finish RC: by hand on a terminal, show the running session; else exit.
finish() {
  # (exec cannot run the tm function; inside tmux, attach would nest)
  if [ -n "$BYHAND" ] && [ -t 0 ] && [ -t 1 ] && alive; then
    if [ -n "${TMUX:-}" ]; then echo "Inside tmux: leave it, then: tmux attach -t $S"
    elif [ -n "${TMUX_SOCKET:-}" ]; then exec tmux -L "$TMUX_SOCKET" attach -t "$S"
    else exec tmux attach -t "$S"; fi
  fi
  exit "$1"
}

# note_limit_from_pane (#795): if the work pane's last lines show Claude
# Code's "You've hit your [weekly|session|5-hour] limit" message, append
# "epoch,5h,weekly,reset" to the usage CSV with 100 in the named field
# (weekly -> weekly; session, 5-hour or bare "limit" -> 5h; the scorer
# treats both the same). Other limit messages (monthly spend, fast) do
# not match. No tmux pane or no message: nothing happens.
# The message stays on screen after the limit resets, so the "resets
# <time>" part is parsed: a reset already in the past means a stale
# message and no row; a live one fills the reset field (epoch). A
# trailing "(Zone)" (e.g. America/Chicago) is removed and read as TZ.
# Time only ("resets 1am") has no date: if that time has passed today,
# it is tomorrow's, kept only when at most 5 h ahead (the session
# window), else stale. Unparseable: row without reset.
# CLAUDE_LIMIT_NOW overrides "now" (tests).
note_limit_from_pane() {
  txt=$(tm capture-pane -p -t "$S" 2>/dev/null | grep . | tail -n 12) || return 0
  msg=$(printf '%s\n' "$txt" | grep -iE "hit your (weekly |5-hour |session )?limit" | tail -n 1) || return 0
  [ -n "$msg" ] || return 0
  csv=${CLAUDE_USAGE_CSV:-$STATE/usage-limits.csv}
  now=${CLAUDE_LIMIT_NOW:-$(date +%s)}; reset=
  rt=$(printf '%s\n' "$msg" | sed -nE 's/.*[Rr]esets +([^.]*).*/\1/p' | tr -d ',')
  zone=$(printf '%s\n' "$rt" | sed -nE 's/.*\(([A-Za-z0-9_\/+-]+)\).*/\1/p')
  rt=$(printf '%s\n' "$rt" | sed -E 's/ *\([^)]*\)//g; s/ +$//')
  if [ -n "$rt" ]; then
    # The zone is only used when it is a real one (date falls back to UTC).
    if [ -n "$zone" ] && [ -e "/usr/share/zoneinfo/$zone" ]; then
      tz=$zone
    else
      tz=${TZ:-}
    fi
    today=$(env ${tz:+TZ="$tz"} date -d "@$now" +%F)
    if printf '%s\n' "$rt" | grep -qiE '^[0-9]{1,2}(:[0-9]{2})? ?[ap]m$'; then
      reset=$(env ${tz:+TZ="$tz"} date -d "$today $rt" +%s 2>/dev/null) || reset=
      if [ -n "$reset" ] && [ "$reset" -le "$now" ]; then
        reset=$((reset + 86400))
        [ $((reset - now)) -le 18000 ] || return 0
      fi
    else
      reset=$(env ${tz:+TZ="$tz"} date -d "$rt" +%s 2>/dev/null) || reset=
      [ -z "$reset" ] || [ "$reset" -gt "$now" ] || return 0
    fi
  fi
  case "$msg" in
    *[Ww]eekly*) kind=weekly; row="$now,,100,$reset" ;;
    *) kind=5h; row="$now,100,,$reset" ;;
  esac
  echo "$row" >> "$csv" 2>/dev/null || return 0
  log "limited: $kind"
}

# note_exit (#1614): the work pane is dead (Claude ended). Log how it
# ended, so "killed at start" (memory kill, SIGTERM/SIGKILL = status 143/137,
# or an error) is told apart from "quit": exit status, seconds lived since
# STARTED ($STATE/claude-work.started) and the last pane lines. Lived
# <= 60 s: "DIED AT START", else "exited". (-S -30: the dead-pane
# message pushes the program's own last output into the scrollback.) Pane alive or no tmux session:
# nothing. A restart (respawn) wipes the pane, so call this first.
# Never fails the caller.
note_exit() {
  [ "$(tm display -p -t "$S" '#{pane_dead}' 2>/dev/null)" = 1 ] || return 0
  st=$(tm display -p -t "$S" '#{pane_dead_status}' 2>/dev/null) || st=
  dt=$(tm display -p -t "$S" '#{pane_dead_time}' 2>/dev/null) || dt=
  t0=$(cat "$STATE/claude-work.started" 2>/dev/null) || t0=
  life=unknown; kind=exited
  case "$dt:$t0" in
    *[!0-9:]*|:*|*:) ;;
    *) life=$((dt - t0))
       [ "$life" -ge 0 ] || life=0
       [ "$life" -gt 60 ] || kind="DIED AT START" ;;
  esac
  tail_txt=$(tm capture-pane -p -S -30 -t "$S" 2>/dev/null | grep . | tail -n 6 | tr -cd '\11\12\40-\176' | tr '\n\t' '| ' | cut -c1-400) || tail_txt=
  log "$kind: Claude ended with exit status ${st:-unknown} after ${life}s; last pane lines: ${tail_txt:-none}"
  return 0
}

command -v tmux >/dev/null 2>&1 || { log "ERROR tmux not installed"; exit 1; }
command -v flock >/dev/null 2>&1 || { log "ERROR flock not installed"; exit 1; }

# Stop all (#250): never expires; only tools/stop-all-claude --resume
# removes it. Separate from PAUSE (maintenance never touches it).
if [ -e "$STATE/STOP-ALL" ]; then log "STOP-ALL set; not starting"; exit 0; fi

# Stop on my own row (#330): tools/stop-all-claude --only NAME; the
# same name the app shows (CLAUDE_STATUS_NAME, else the login name).
ME=${CLAUDE_STATUS_NAME:-$(id -un)}
if [ -e "$STATE/STOP-ONE/$ME" ]; then log "stopped (STOP-ONE/$ME); not starting"; exit 0; fi

# Asleep (#1087): wake-idle-claude.sh ended an idle session (ASLEEP_ENABLED);
# it removes this file and starts Claude when the user writes. A hand start
# (start-work) wakes it too.
if [ -e "$STATE/asleep" ]; then
  if [ -n "$BYHAND" ]; then rm -f "$STATE/asleep"
  else log "asleep (idle, all cards wait on the user); not starting"; exit 0; fi
fi

# Paused (e.g. for updates): honored for PAUSE_MINS, then expires by
# itself so a forgotten pause cannot stop work for good.
PAUSE=$STATE/PAUSE
if [ -e "$PAUSE" ]; then
  if [ -n "$(find "$PAUSE" -mmin -"${PAUSE_MINS:-60}" 2>/dev/null)" ]; then
    log "paused ($PAUSE); not starting"; exit 0
  fi
  rm -f "$PAUSE"; log "pause expired (older than ${PAUSE_MINS:-60} min); removed"
fi

# Package manager at work (updates need the memory Claude would use).
if pgrep -x "${BUSY_PATTERN:-dnf|dnf-3|yum|rpm|apt-get|apt|dpkg|apk}" >/dev/null 2>&1; then
  log "package manager running; not starting now"; exit 0
fi

# Is a Claude running? Test the lock without keeping it.
# After a planned restart (fresh RESTART-HANDOFF, #3876) the old session
# may still be shutting down: wait up to HANDOFF_WAIT (120) s for the
# lock. The marker holds the pid restart-claude-work.sh ended; if that pid
# still lives after KILL_AFTER (60) s and it (or its parent, the cl
# wrapper) holds the lock, it ignored SIGTERM: only that pid gets SIGKILL.
HMW=$STATE/RESTART-HANDOFF
if [ -z "$BYHAND" ] && [ -e "$HMW" ] && [ -n "$(find "$HMW" -mmin -10 2>/dev/null)" ] && ! flock -n "$LOCK" true; then
  t0=$(date +%s); killed=""
  hpid=$(tr -cd '0-9' < "$HMW" 2>/dev/null)
  holds() { for fd in "/proc/$1"/fd/*; do [ "$(readlink "$fd" 2>/dev/null)" = "$LOCK" ] && return 0; done; return 1; }
  log "planned restart: waiting up to ${HANDOFF_WAIT:-120}s for the old session's lock"
  while ! flock -n "$LOCK" true; do
    el=$(($(date +%s) - t0))
    [ "$el" -lt "${HANDOFF_WAIT:-120}" ] || break
    if [ -z "$killed" ] && [ "$el" -ge "${KILL_AFTER:-60}" ] && [ -n "$hpid" ] && kill -0 "$hpid" 2>/dev/null; then
      hp=$(awk '/^PPid:/{print $2}' "/proc/$hpid/status" 2>/dev/null)
      if holds "$hpid" || holds "${hp:-0}"; then
        log "old Claude pid $hpid ignored SIGTERM for ${el}s; sending SIGKILL to it only"
        kill -KILL "$hpid" 2>/dev/null || true; killed=1
      fi
    fi
    sleep "${HANDOFF_POLL:-1}"
  done
fi

if ! flock -n "$LOCK" true; then
  # A session blocked by the usage limit writes no statusline row, so the
  # usage CSV has a gap (#795). The pane shows the limit message: log it.
  # Never fails the wake check: any problem is skipped.
  note_limit_from_pane || true
  log "ok: a Claude holds the lock; nothing to do"; finish 0
fi

# Another Claude CLI running without the lock (for example the user's own
# plain `claude`): do not start a second one. Two Claudes on a small
# server filled RAM and swap and froze it (2026-12-07 13:00-13:43).
# "claude daemon" (a background helper) does not count. CLAUDE_COMM:
# process name to look for (tests use a fake name).
# Only MY user's processes count: worker users (claude3, ...) run their
# own Claudes under their own memory caps. Counting them kept this
# session dead 12:49-15:14 on 2026-12-13 (claude3's setup-token).
# CLAUDE_UID: owner to match (tests set a different one).
# A one-shot "claude -p" / "claude --print" run of mine (a manager or
# worker helper) ends by itself and holds no pane: it does not count,
# or it blocks the manager start (#3638). Only the argv words -p and
# --print are matched, as whole words.
MY_UID=${CLAUDE_UID:-$(id -u)}
for p in /proc/[0-9]*; do
  [ "$(cat "$p/comm" 2>/dev/null)" = "${CLAUDE_COMM:-claude}" ] || continue
  [ "$(stat -c %u "$p" 2>/dev/null)" = "$MY_UID" ] || continue
  a1=$(tr '\0' '\n' < "$p/cmdline" 2>/dev/null | sed -n 2p)
  [ "$a1" = daemon ] && continue
  tr '\0' '\n' < "$p/cmdline" 2>/dev/null | sed 1d | grep -qx -e -p -e --print && continue
  # The blocking command (argv words, first 200 chars) shows in the log.
  cmd=$(tr '\0' '\n' < "$p/cmdline" 2>/dev/null | sed 1d | paste -sd' ' - | cut -c1-200)
  log "another Claude is running (pid ${p#/proc/}, without the lock; cmd: $cmd); not starting a second one"
  [ -n "$BYHAND" ] && echo "Stop it first (kill ${p#/proc/}), then run start-work again."
  exit 0
done

# Back-off: count recent starts. The first start after a boot is tagged
# "boot" and not counted: a reboot is not a crash loop (2026-12-09: two
# reboots + one planned restart tripped it). BOOT_TIME: epoch of the
# boot (default: btime in /proc/stat, see proc(5)); 0 turns tagging off.
now=$(date +%s)
BT=${BOOT_TIME:-$(awk '/^btime/{print $2}' /proc/stat 2>/dev/null || echo 0)}
TAG=""
if [ "${BT:-0}" -gt 0 ] && ! awk -v b="$BT" '$1 > b {f=1} END {exit !f}' "$STARTS" 2>/dev/null; then
  TAG=" boot"
fi
# A start right after tools/stop-all-claude --resume is tagged "resume"
# and not counted either (#250: stop/resume cycles are not crashes).
if [ -e "$STATE/RESUME" ]; then TAG=" resume"; rm -f "$STATE/RESUME"; fi
# A start right after restart-claude-work.sh (planned handoff, #1411) is
# tagged "handoff": counted against its own cap, not the crash cap. The
# marker is always consumed; one older than 10 min is stale and ignored,
# so a leftover file cannot hide a crash. Boot/resume tags win (uncounted).
HM=$STATE/RESTART-HANDOFF
if [ -e "$HM" ]; then
  if [ -n "$(find "$HM" -mmin -10 2>/dev/null)" ]; then [ -n "$TAG" ] || TAG=" handoff"
  else log "stale RESTART-HANDOFF (older than 10 min); removed, counted as a crash"; fi
  rm -f "$HM"
fi
recent=$(awk -v n="$now" -v w="$WIN" '$1 > n - w && $2 == ""' "$STARTS" 2>/dev/null | wc -l | tr -d ' ')
recenth=$(awk -v n="$now" -v w="$WIN" '$1 > n - w && $2 == "handoff"' "$STARTS" 2>/dev/null | wc -l | tr -d ' ')
if [ -n "$BYHAND" ]; then TAG=" hand"
elif [ "$TAG" = " handoff" ]; then
  if [ "$recenth" -ge "$MAXH" ]; then
    [ -e "$ALERT" ] || echo "$(date '+%F %T %Z'): $recenth handoff restarts in ${WIN}s; stopped restarting. Check $LOG, then delete this file." > "$ALERT"
    log "BACKOFF: $recenth handoff restarts in ${WIN}s; not starting (alert: $ALERT)"; exit 0
  fi
elif [ "$recent" -ge "$MAX" ]; then
  [ -e "$ALERT" ] || echo "$(date '+%F %T %Z'): $recent starts in ${WIN}s; stopped restarting. Check $LOG, then delete this file." > "$ALERT"
  log "BACKOFF: $recent starts in ${WIN}s; not starting (alert: $ALERT)"; exit 0
fi

REUSE=""
if tm has-session -t "$S" 2>/dev/null; then
  note_exit || true
  log "old tmux session '$S' without Claude: restarting Claude in it"
  REUSE=1
fi

echo "$now$TAG" >> "$STARTS"
# A FRESH session (user: --continue "keeps context bloated and is fragile"):
# the start hook gives it the handoff, session state and facts.
MSG="Fresh session started by start-claude-work at $(date '+%F %H:%M %Z'). Read the SESSION FACTS from the start hook first (handoff, session state), then continue the work they describe."
# Own scope: when run from claude-work.service (Type=oneshot), systemd kills
# everything left in the service's cgroup once this script exits, which
# took the tmux server (and Claude) down 2 s after start (2026-12-06,
# journal 19:34:48-50). A transient scope keeps tmux out of that cgroup.
# Reuse: respawn-pane runs inside the existing tmux server (already out of
# the service cgroup); -k ends whatever still runs in the pane.
# A tmux session gets the SERVER's environment, not this script's (#308):
# a server born in `sudo -iu claude` has no XDG_RUNTIME_DIR, so the new
# Claude could not run `systemctl --user`. Pass the vars with -e.
set --
if [ -n "${XDG_RUNTIME_DIR:-}" ]; then
  set -- -e "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" -e "DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus"
fi
set -- "$@" -e "PATH=$PATH"
if [ -n "$REUSE" ]; then
  tm respawn-pane -k "$@" -t "$S" -c "$P" "$CL" "$MSG"
elif [ -z "${TMUX_SOCKET:-}" ] && systemd-run --user --scope --quiet true >/dev/null 2>&1; then
  # Soft memory cap (#107 step A): over MEMORY_HIGH the kernel reclaims
  # and slows this Claude instead of freezing the server.
  systemd-run --user --scope --quiet --unit="claude-work-tmux-$now" \
    -p MemoryHigh="${MEMORY_HIGH:-700M}" tmux new-session -d "$@" -s "$S" -c "$P" "$CL" "$MSG" \; set-option -w remain-on-exit on
else
  # remain-on-exit in the same tmux call (#1614): a Claude that dies in
  # the first second still leaves a dead pane for note_exit to read.
  tm new-session -d "$@" -s "$S" -c "$P" "$CL" "$MSG" \; set-option -w remain-on-exit on
fi
tm set-option -w -t "$S" remain-on-exit on 2>/dev/null || true
echo "$now" > "$STATE/claude-work.started"  # #1614: for note_exit
sleep "${START_SETTLE:-2}"  # #1356: tests shorten this
# #1631: keep Now filled until the fresh session names its card (best effort).
timeout 40 "${DOING_CMD:-$(dirname "$0")/../../../tools/doing}" "admin fresh session started" >/dev/null 2>&1 || true
if alive; then log "STARTED${BYHAND:+ by hand}: tmux session '$S' ($CL, fresh session)"; finish 0
else note_exit || true; log "ERROR: session '$S' ended at once; check $CL"; exit 1; fi
