#!/bin/sh
# wake-idle-claude.sh v1
# Also writes state/board-snapshot.txt every run (for the Stop judge).
# Wakes an idle Claude when the secretary queue has items for it that
# waited SECRETARY_GRACE_MIN (5): types one line into the tmux session
# "work", which starts a new turn. Run by claude-wake.timer every 2 min.
#
# Idle = the Stop hook allowed a WAITING stop (state file claude-idle);
# the UserPromptSubmit hook removes the file when a turn starts. Esc
# (user interrupt) runs no Stop hook, so no file and no wake.
# Skips a round while an attached client pressed a key in the last
# IDLE_QUIET_SECS (user typing: never mix into their text).
# The typed text is only counts from the local queue (no GitHub text).
# Env (tests): WATCHDOG_MAX_MIN, STATE_DIR, TMUX_SOCKET, WORK_SESSION, BOARD_CMD, SECRETARY_CMD,
# Wake button (#313): the todo app writes STATE_DIR/wake-request and
# starts this unit. Read (and removed) once per run; if under 10 min
# old and Claude is idle, a wake line is typed even with an empty
# secretary queue. Same guards: STOP-ALL, idle file, user typing.
# SECRETARY_GRACE_MIN, ROUTE_HEARTBEAT (#312 review wake),
# IDLE_QUIET_SECS (90), PROJECT_DIR, SNAP_MAX_MIN (15), CLAUDE_COMM.
# ROUTE_ENABLED (1: run ROUTE_CMD, default tools/route-cards-to-workers,
# each tick: claude2 works worker-ok cards, #239), from the optional
# env file ~/.config/claude-setup/claude-wake.env.
# DISPATCH_ENABLED (1: run SWEEP_CMD, default tools/dispatch-queued-cards,
# before the router: L2 labels Queued cards worker-ok, #264). Off unless
# set. Up to 600 s per tick (2 model calls); timer ticks skip meanwhile.
# MERGE_SWEEP_ENABLED (1: run MERGE_CMD, default tools/route-merge-green-prs,
# after the router: merges green worker PRs while I am down, #324). Off
# unless set. Before it, RETARGET_CMD (default tools/retarget-stacked-prs,
# #516): stacked PRs whose base PR merged -> base main, rebased.
# #1553: skipped when claude-merge-sweep.timer is installed
# (MERGE_TIMER_FILE); MERGE_SWEEP_IN_WAKE=1 forces it here.
# REAP_ORPHANS_ENABLED (1: after the router, run REAP_CMD, default
# tools/reap-worker-orphans: worker processes left by timed-out Bash
# calls, #810). Off unless set; needs ROUTE_ENABLED=1.
# QUEUE_CHECK_ENABLED (1: run QUEUE_CMD, default tools/check-queued-cards,
# after the merge sweep: alerts on Queued cards no worker can take, moves
# merged ones to Verify, #338). Off unless set.
# Manager-off switch (#1596, P0 #1420 B5): STATE_DIR/MANAGER-OFF holds one
# line, the epoch second it ends (tools/manager-off MIN writes it). While
# it is in force this script starts and wakes no manager session (the board
# refresh, router and sweeps still run). Max 4 h: an end later than the
# file's mtime + 4 h counts as mtime + 4 h; an unreadable file counts as
# ended. An ended file is removed, the next tick wakes as usual.
# FLOW_CMD (default tools/flow-line, #1598): `alarms` lists the targets
# that are broken now (flow.jsonl, written by the claude-flow clock job). Only
# then, and when nothing else waits, a wake line names each failing
# metric. The same set is not typed again for FLOW_WAKE_REPEAT_MIN (60).
# WORK_SESSION unset = the session where Claude runs (default work).
set -u
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
S=${WORK_SESSION:-}
P=${PROJECT_DIR:-$HOME/claude-setup}
# #820: gh shim first on PATH: every gh call of the router, secretary and
# the other tools run from here is logged (tools/gh-limit-check --top).
[ -x "$P/tools/gh-shim/gh" ] && PATH=$P/tools/gh-shim:$PATH && export PATH
B=${BOARD_CMD-$P/tools/board}
Q=${IDLE_QUIET_SECS:-90}
IDLE=$ST/claude-idle
LOG=$ST/claude-work.log
tm() { if [ -n "${TMUX_SOCKET:-}" ]; then tmux -L "$TMUX_SOCKET" "$@"; else tmux "$@"; fi; }
# No WORK_SESSION: the tmux session whose live pane is Claude's terminal
# (the user may start Claude in session "cl" instead of "work").
if [ -z "$S" ]; then
  pid=$(pgrep -x "${CLAUDE_COMM:-claude}" | head -n 1)
  tty=$( [ -n "$pid" ] && ps -o tty= -p "$pid" | tr -d ' ')
  [ -n "$tty" ] && S=$(tm list-panes -a -F '#{pane_dead} #{pane_tty} #{session_name}' 2>/dev/null \
    | awk -v t="/dev/$tty" '$1 == 0 && $2 == t { print $3; exit }')
  S=${S:-work}
fi
log() { echo "$(date '+%F %T') wake: $*" >> "$LOG" 2>/dev/null; echo "$*"; }
# #1859 (Phase 6 7a-2): pair "board" is new -> the new manager runs the
# board: this script does nothing (no flag, no wake, no claude). A missing
# or failing switch tool reads as old, so the script works as before.
CUT=${CUTOVER_CMD-$P/tools/cutover}
if [ -x "$CUT" ] && "$CUT" is-new board >/dev/null 2>&1; then
  log "cut-over: board is new, wake-idle-claude does nothing"
  exit 0
fi
# #1350: one "step NAME: Ns rc N" log line per tick step, so a slow
# tick (7-10 min seen) shows which step to cut. The line's own time is
# the step's end; end minus N s is its start.
step() {
  _n=$1; shift; _t=$(date +%s)
  "$@" >> "$LOG" 2>&1; _rc=$?
  log "step $_n: $(( $(date +%s) - _t ))s rc $_rc" >/dev/null
  return $_rc
}
# #1571: keep each tick's router output in STATE/router-last.txt (the
# previous tick's in router-last.prev.txt): header line with start, end
# and rc, then the last 2000 lines. Runs "$@", passes its output on (to
# the log, via step) and returns its rc.
router_capture() {
  _o=$ST/router-last.txt; _s=$(date '+%F %T'); _tmp=$(mktemp "$ST/router-last.XXXXXX") || { "$@"; return $?; }
  "$@" > "$_tmp" 2>&1; _rc=$?
  [ -f "$_o" ] && mv -f "$_o" "$ST/router-last.prev.txt"
  { echo "router start $_s end $(date '+%F %T') rc $_rc"; tail -n 2000 "$_tmp"; } > "$_o"
  cat "$_tmp"; rm -f "$_tmp"
  return $_rc
}
# Stop all (#250): the user stopped every Claude; do nothing at all
# (not even the board refresh) until tools/stop-all-claude --resume.
if [ -e "$ST/STOP-ALL" ]; then log "STOP-ALL set; skipping"; exit 0; fi
# #1413: systemd keeps an inline "# comment" in an env value; name the
# file and line in the log each tick. Never fails the tick.
LE=${LINT_ENV_CMD-$P/tools/lint-env-files}
if [ -n "$LE" ] && [ -x "$LE" ]; then
  timeout -k 5 20 "$LE" 2>/dev/null | while IFS= read -r _l; do log "env lint: $_l" >/dev/null; done
fi
REQ=""
line=""
# #312: prints a wake line when the router heartbeat (ROUTE_HEARTBEAT,
# default STATE_DIR/router-heartbeat.json, under 30 min old) lists
# worker PRs waiting ARG1 min or more, or a worker at its review cap.
review_wait() {
  H=${ROUTE_HEARTBEAT:-$ST/router-heartbeat.json}
  [ -f "$H" ] || return 0
  python3 -I - "$H" "$1" 2>/dev/null <<'PY2'
import json, sys, time
h = json.load(open(sys.argv[1]))
now = time.time()
if now - h.get("time", 0) > 1800:
    sys.exit()  # router stopped: stale list
r = h.get("review") or []
cap = sorted(w for w, v in (h.get("workers") or {}).items()
             if (v or {}).get("state") == "cap")
sv = h.get("starved")  # #403: workers idle, no worker-ok card
sv = sorted(x["worker"] for x in sv if isinstance(x, dict) and x.get("worker")) if isinstance(sv, list) else []
if sv:
    print(" ".join(sv) + " starved: queue worker-ok cards or split one")
    sys.exit()
old = int(now - min([x.get("since", now) for x in r] or [now]))
if cap or (r and old >= int(sys.argv[2]) * 60):
    m = f"{len(r)} worker PR(s) wait for review, oldest {old // 60} min"
    if cap:
        m += "; at review cap: " + " ".join(cap)
    print(m + "; review/merge them first")
PY2
}
if [ -e "$ST/wake-request" ]; then
  [ -n "$(find "$ST/wake-request" -mmin -10 2>/dev/null)" ] && REQ=1
  rm -f "$ST/wake-request"
fi

# #481 (office-watchdog design 7; replaces #476's log-only check):
# the watchdog's own death. Here
# because this timer does not depend on the manager or the watchdog.
# Timer enabled and STATE_DIR/watchdog.json missing or older than
# WATCHDOG_MAX_MIN (15) = one log line + one secretary alert item,
# at most once per 6 h (stamp file). Timer not enabled = silent.
# Env (tests): SYSTEMCTL_CMD (default systemctl).
if timeout -k 5 10 "${SYSTEMCTL_CMD:-systemctl}" --user is-enabled -q office-watchdog.timer >/dev/null 2>&1; then
  WJ=$ST/watchdog.json WS=$ST/watchdog-stale.alerted
  WM=${WATCHDOG_MAX_MIN:-15}
  if [ -z "$(find "$WJ" -mmin "-$WM" 2>/dev/null)" ] &&
     [ -z "$(find "$WS" -mmin -360 2>/dev/null)" ]; then
    if [ -f "$WJ" ]; then wa="last run $(( ($(date +%s) - $(date -r "$WJ" +%s)) / 60 )) min ago"
    else wa="no watchdog.json"; fi
    mkdir -p "$ST"; touch "$WS"
    log "ALERT watchdog stopped ($wa, limit $WM min); check office-watchdog.timer" >/dev/null
    WSEC=${SECRETARY_CMD-$P/tools/secretary}
    [ -z "$WSEC" ] || timeout -k 10 20 "$WSEC" add-local alert "watchdog stopped ($wa)" \
      "office-watchdog.timer is enabled but watchdog.json is stale ($wa, limit $WM min). Check: systemctl --user status office-watchdog.timer office-watchdog.service" >/dev/null 2>&1 \
      || log "watchdog alert: secretary add-local failed" >/dev/null
  fi
fi

[ -n "$B" ] && [ -x "$B" ] || exit 0
# Board snapshot for the Stop judge (read there, never fetched at stop
# time, so stops stay fast). Kept only if the board answered.
# One `board list` costs ~204 of 5000 GraphQL points/hour (measured
# 2026-12-06); every 2 min used ~6100/h and ran the budget dry. So:
# refresh only when older than SNAP_MAX_MIN (15) minutes.
# sync-now first (#219): a missed Now update is fixed within 15 min.
# Since 2026-12-06 22:40 tools/board uses narrow queries (~2 points),
# so this limit is now a safety margin, not a necessity (Lesson 29).
# #4746: sync-now only when its inputs changed (sync_now_gate.py); SYNC_GATE=0 = always (tests)
sync_now() {
  if [ "${SYNC_GATE:-1}" = 0 ]; then timeout -k 5 20 "$B" sync-now >/dev/null 2>&1
  else python3 -I "$P/modules/claude/continuous-work/sync_now_gate.py" "$B" 20 >/dev/null 2>&1; fi
}
mkdir -p "$ST"
# #4766: token monitor (#4745): plain script, writes STATE_DIR/restart-wanted; never blocks the tick
WST=$P/modules/claude/continuous-work/watch-session-tokens.py
[ -f "$WST" ] && timeout -k 2 10 python3 -I "$WST" >/dev/null 2>&1 || true
M=${SNAP_MAX_MIN:-15}
# #363: age = last FULL list (stamp file), not the snapshot's mtime:
# tools/board snapshot_set rewrites the file on every move, so on a
# busy board the full list never ran and a lost {worker-ok} tag
# stayed for hours (the Stop hook then claimed worker cards).
SF=$ST/board-snapshot.full
T0=$(date +%s)
if [ -s "$ST/board-snapshot.txt" ] &&
   [ -n "$(find "$SF" -mmin "-$M" 2>/dev/null)" ]; then
  :   # fresh enough
elif sync_now   # #219: Now = task lines
     timeout -k 10 20 "$B" list Now Next "Waiting on user" "Pending approval" > "$ST/board-snapshot.txt.tmp" 2>/dev/null; then
  # #390: a list with no {tags} at all, over a tagged snapshot, means the
  # list lost its label data (2026-12-14: the Stop hook then claimed
  # worker-ok and blocked cards). Keep the old file, no stamp (retry next
  # tick). Bounded: after 4*M min without a full list, accept it (a board
  # may truly have no tags left).
  TAG=' \{[^{} ]+\}$'
  if grep -Eq "$TAG" "$ST/board-snapshot.txt" 2>/dev/null &&
     ! grep -Eq "$TAG" "$ST/board-snapshot.txt.tmp" &&
     [ -n "$(find "$SF" -mmin "-$((M * 4))" 2>/dev/null)" ]; then
    rm -f "$ST/board-snapshot.txt.tmp"
    log "board list had no tags; kept the tagged snapshot (#390)" >/dev/null
  else
    # #2168: log Pending approval enter/leave (needs an old snapshot)
    [ -s "$ST/board-snapshot.txt" ] && python3 -I -c '
import sys
sys.path.insert(0, sys.argv[1])
import pending_moves as p
r = lambda f: open(f, encoding="utf-8", errors="replace").read()
p.log_moves(r(sys.argv[2]), r(sys.argv[3]), sys.argv[4])' \
      "$(dirname "$0")/../../phase5" "$ST/board-snapshot.txt" \
      "$ST/board-snapshot.txt.tmp" "$ST/pending-moves.jsonl" 2>/dev/null
    mv -f "$ST/board-snapshot.txt.tmp" "$ST/board-snapshot.txt"
    touch "$SF"
  fi
else
  rm -f "$ST/board-snapshot.txt.tmp"
fi
log "step board: $(( $(date +%s) - T0 ))s" >/dev/null
# Daily board lint (plan step 5): stale and duplicate cards, written
# once per day; the Stop hook shows it once (then renames it .shown).
DAY=$(date +%F)
# #841: a failed or timed-out lint left no day stamp and was retried
# every tick (3.9 gh calls/min). Every attempt now touches board-lint.try;
# after a failure the next try waits LINT_RETRY_MIN (default 60) minutes.
LT="$ST/board-lint.try"
if [ "$(cat "$ST/board-lint.day" 2>/dev/null)" != "$DAY" ] &&
   [ -z "$(find "$LT" -mmin "-${LINT_RETRY_MIN:-60}" 2>/dev/null)" ]; then
  touch "$LT"; T0=$(date +%s)
  if timeout -k 10 20 "$B" lint > "$ST/board-lint.txt.tmp" 2>/dev/null; then
    echo "$DAY" > "$ST/board-lint.day"
    if [ -s "$ST/board-lint.txt.tmp" ]; then mv -f "$ST/board-lint.txt.tmp" "$ST/board-lint.txt"
    else rm -f "$ST/board-lint.txt.tmp"; fi
  else
    rm -f "$ST/board-lint.txt.tmp"
  fi
  log "step lint: $(( $(date +%s) - T0 ))s" >/dev/null
fi
# L2 dispatch sweep (#264, plan l1-dispatch step 3); off unless enabled.
# Before the router, so a card labelled now is routed this tick.
if [ "${DISPATCH_ENABLED:-}" = 1 ]; then
  W=${SWEEP_CMD-$P/tools/dispatch-queued-cards}
  step dispatch timeout -k 10 600 "$W" || log "dispatch sweep failed (rc $?)"
fi
# Route worker-ok cards to claude2 (#239 step 3); off unless enabled.
# Before the idle check: workers run while I work too.
if [ "${ROUTE_ENABLED:-}" = 1 ]; then
  R=${ROUTE_CMD-$P/tools/route-cards-to-workers}
  # 960: room for one shadow review (900 s in the router).
  # #5379: ROUTE_HOLDER names this run in the lock note; ROUTE_TICK_LOCK_WAIT 170 = wait out
  # a route-now pass (cap 145 s + 10 s kill) instead of losing the tick to "another route run".
  ROUTE_HOLDER=wake ROUTE_TICK_LOCK_WAIT=${ROUTE_TICK_LOCK_WAIT:-170} \
    step router router_capture timeout -k 10 960 "$R"; _rrc=$?
  [ "$_rrc" = 0 ] || log "router failed (rc $_rrc)"
  # #5253: a killed tick (timeout rc 124, -k rc 137) still leaves a
  # fresh heartbeat with a "tick: killed" error and one pain signal.
  case $_rrc in 124|137) timeout -k 5 60 "$R" --tick-killed "$_rrc" 960 >> "$LOG" 2>&1 \
    || log "tick-killed mark failed (rc $?)";; esac
  # #810: stop worker processes orphaned by timed-out Bash calls.
  # Off unless REAP_ORPHANS_ENABLED=1; never fails the tick.
  if [ "${REAP_ORPHANS_ENABLED:-}" = 1 ]; then
    RP=${REAP_CMD-$P/tools/reap-worker-orphans}
    step reap timeout -k 5 60 "$RP" || log "orphan reap failed (rc $?)"
  fi
  # #325: keep each heartbeat (one JSON line) for the daily manager
  # scorecard (idle minutes); trimmed to ~2 days of 2-min ticks.
  HBF=${ROUTE_HEARTBEAT:-$ST/router-heartbeat.json}
  HIS=$ST/router-history.jsonl
  [ -f "$HBF" ] && { cat "$HBF"; echo; } >> "$HIS" 2>/dev/null
  if [ "$(wc -l < "$HIS" 2>/dev/null || echo 0)" -gt 2000 ]; then
    tail -n 1500 "$HIS" > "$HIS.tmp" && mv -f "$HIS.tmp" "$HIS"
  fi
fi
# Merge sweep (#324): same gates as a worker's self-merge. #1553: its
# own timer (claude-merge-sweep, run-merge-sweep.sh) runs it when
# installed; a review the router writes now counts on the next sweep
# run (~2 min). Here only on hosts without that timer, or with
# MERGE_SWEEP_IN_WAKE=1 (0 = never here).
MT=${MERGE_TIMER_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/claude-merge-sweep.timer}
IW=${MERGE_SWEEP_IN_WAKE:-}
[ -z "$IW" ] && { if [ -f "$MT" ]; then IW=0; else IW=1; fi; }
if [ "${MERGE_SWEEP_ENABLED:-}" = 1 ] && [ "$IW" = 1 ]; then
  # #516: first point stacked PRs whose base merged at main.
  RC=${RETARGET_CMD-$P/tools/retarget-stacked-prs}
  step retarget timeout -k 10 300 "$RC" || log "retarget failed (rc $?)"
  MC=${MERGE_CMD-$P/tools/route-merge-green-prs}
  step sweep timeout -k 10 300 "$MC" || log "merge sweep failed (rc $?)"
fi
# Queue check (#338): cards nobody can take; merged cards to Verify.
if [ "${QUEUE_CHECK_ENABLED:-}" = 1 ]; then
  QC=${QUEUE_CMD-$P/tools/check-queued-cards}
  step queue timeout -k 10 300 "$QC" || log "queue check failed (rc $?)"
fi
# Manager-off switch (#1596): see the header. Past here a session would start.
MOFF=$ST/MANAGER-OFF
if [ -e "$MOFF" ]; then
  mend=$(head -n 1 "$MOFF" 2>/dev/null | tr -cd '0-9')
  mcap=$(( $(date -r "$MOFF" +%s 2>/dev/null || echo 0) + 14400 ))
  [ -n "$mend" ] && [ "${#mend}" -le 12 ] || mend=0
  [ "$mend" -le "$mcap" ] || mend=$mcap
  if [ "$(date +%s)" -lt "$mend" ]; then
    log "manager-off until $(date -d "@$mend" '+%F %T'); no manager session started"
    exit 0
  fi
  rm -f "$MOFF"; log "manager-off ended; waking as usual"
fi
# #1598: sets line (empty = no breach, or the same set was typed lately)
# and FLOWSIG (what flow_done stamps once the wake went out). Metric
# names and targets are fixed text of tools/flow-line, never GitHub text.
FLOWSTAMP=$ST/flow-woke
FLOWSIG=""
flow_breach() {
  FC=${FLOW_CMD-$P/tools/flow-line}
  [ -n "$FC" ] && [ -x "$FC" ] || return 0
  fb=$(timeout -k 5 20 "$FC" alarms 2>/dev/null | sed -n 's/^ALARM \([a-z0-9_]*\): \(.*\) target \([^;]*\);.*/\1 (\2, target \3)/p' | paste -sd'|' | sed 's/|/, /g')
  [ -n "$fb" ] || return 0
  if [ "$(sed -n 1p "$FLOWSTAMP" 2>/dev/null)" = "$fb" ] &&
     [ -n "$(find "$FLOWSTAMP" -mmin "-${FLOW_WAKE_REPEAT_MIN:-60}" 2>/dev/null)" ]; then
    return 0
  fi
  FLOWSIG=$fb
  line="flow target broken: $fb; run tools/flow-line facts and fix the cause"
}
flow_done() { [ -n "$FLOWSIG" ] && printf '%s\n' "$FLOWSIG" > "$FLOWSTAMP"; return 0; }
# compute_line: sets M and line (empty = nothing to wake for).
compute_line() {
  # Watchdog for the secretary (wiki/plans/github-secretary.md): items
  # reach a working Claude through the Stop hook; an idle one only here
  # (no Monitor watch since #72). If an item has waited GRACE min,
  # type a nudge. Only counts are typed, never GitHub text.
  M="Secretary (automated wake-up)"
  # #1878 (Phase 5 step 7): pair "replies" is new -> the hub answers the
  # user: no Wake-button line. #3222: the queue line stays, since under
  # new the secretary status counts only kinds the hub skips (p0, alert,
  # gsu-fail, chat). A missing or failing switch tool reads as old.
  RNEW=""
  if [ -x "$CUT" ] && "$CUT" is-new replies >/dev/null 2>&1; then RNEW=1; fi
  if [ -n "$REQ" ] && [ -z "$RNEW" ]; then
    M="Wake button (automated wake-up)"
    line="the user tapped Wake in the todo app; check the board and continue"
  else
    SEC=${SECRETARY_CMD-$P/tools/secretary}
    GRACE=${SECRETARY_GRACE_MIN:-5}   # cap: wake once the OLDEST item is this old
    QUIET=${SECRETARY_QUIET_MIN:-2}   # #78: or once the NEWEST is this old (burst over)
    st=""
    [ -z "$SEC" ] || st=$(timeout -k 10 20 "$SEC" status 2>/dev/null) || st=""
    w=$(echo "$st" | sed -n 's/^waiting \([0-9]*\),.*/\1/p')
    g=$(echo "$st" | sed -n 's/.* given \([0-9]*\),.*/\1/p')
    age=$(echo "$st" | sed -n 's/.*oldest \([0-9]*\) min.*/\1/p')
    new=$(echo "$st" | sed -n 's/.*newest \([0-9]*\) min.*/\1/p')   # empty on old secretary: cap only
    urg=$(echo "$st" | sed -n 's/.*urgent \([0-9]*\),.*/\1/p')  # #430: a deploy/gsu run ended
    case "$st" in
      *"failing yes"*) line="the GitHub relay is failing; run tools/secretary next" ;;
      *) if [ $(( ${w:-0} + ${g:-0} )) -gt 0 ] \
           && { [ "${age:-0}" -ge "$GRACE" ] || [ "${urg:-0}" -gt 0 ] \
                || { [ -n "$new" ] && [ "$new" -ge "$QUIET" ]; }; }; then
           line="$(( ${w:-0} + ${g:-0} )) item(s) from the user, oldest ${age} min; run tools/secretary next"
         fi ;;
    esac
    # #312: nothing from the user, but worker PRs wait for my review
    # (router heartbeat): wake once the oldest waited GRACE min, or at
    # once when a worker is idle at its review cap.
    if [ -z "$line" ]; then
      # #1871 (Phase 5 step 12): pair "review" is new -> the new reviewer
      # owns the review queue: type no review line. Failing tool = old.
      if [ -x "$CUT" ] && "$CUT" is-new review >/dev/null 2>&1; then
        line=""
      else
        line=$(review_wait "$GRACE")
      fi
      if [ -n "$line" ]; then
        M="Review queue (automated wake-up)"
      else
        flow_breach
        [ -n "$line" ] || return 0
        M="Flow target (automated wake-up)"
      fi
    fi
  fi
}
# Idle = asleep (#1087, wiki/plans/claude-usage.md step 2). Off unless
# ASLEEP_ENABLED=1. An idle session is re-read on every wake-up; when
# nothing waits for it, end the session instead (no AI here, only counts).
# STATE_DIR/asleep = the session was ended; start-claude-work.sh then does
# not restart it. Here, a user item, a review wait or the Wake button
# removes the file, writes a handoff and starts a fresh Claude.
ASLEEP=$ST/asleep
if [ "${ASLEEP_ENABLED:-}" = 1 ] && [ -e "$ASLEEP" ]; then
  compute_line
  [ -n "$line" ] || exit 0
  rm -f "$ASLEEP"; flow_done
  HF=$ST/handoff.md
  [ -e "$HF" ] || printf '%s\n' "Woken from sleep at $(date '+%F %H:%M'): $line." \
    "I ended the idle session because every card waited on the user. Start with that." > "$HF"
  log "waking from sleep: $(printf '%s' "$line" | cut -c1-120)"
  timeout -k 10 60 "${START_CMD:-$P/modules/claude/continuous-work/start-claude-work.sh}" >> "$LOG" 2>&1 \
    || log "start after sleep failed (rc $?)"
  exit 0
fi
# #1744: a wake is wanted (Wake button, queue, review wait, flow) but
# no idle flag: log it once per reason (NOFLAG keeps the last one),
# not every tick, so a lost flag shows in the log.
NOFLAG=$ST/wake-noflag
if [ ! -f "$IDLE" ]; then
  compute_line
  if [ -z "$line" ]; then rm -f "$NOFLAG"
  elif [ "$(cat "$NOFLAG" 2>/dev/null)" != "$M" ]; then
    printf '%s\n' "$M" > "$NOFLAG"
    log "wake wanted ($M) but no idle flag (Claude busy, or the flag was lost): not waking"
  fi
  exit 0
fi
rm -f "$NOFLAG"
tm has-session -t "$S" 2>/dev/null || exit 0

now=$(date +%s)
last=$(tm list-clients -t "$S" -F '#{client_activity}' 2>/dev/null | sort -n | tail -n 1)
if [ -n "$last" ] && [ $((now - last)) -lt "$Q" ]; then
  log "user active in the last ${Q}s: not waking this round"; exit 0
fi

compute_line
if [ -z "$line" ]; then
  # Nothing to wake for. Idle long enough: end the session (once).
  if [ "${ASLEEP_ENABLED:-}" = 1 ] &&
     [ -z "$(find "$IDLE" -mmin "-${ASLEEP_AFTER_MIN:-30}" 2>/dev/null)" ]; then
    tm send-keys -t "$S" -l "/exit" || exit 0
    sleep "${WAKE_ENTER_DELAY:-1}"; tm send-keys -t "$S" Enter
    touch "$ASLEEP"; rm -f "$IDLE"
    log "asleep: idle over ${ASLEEP_AFTER_MIN:-30} min, nothing waits; sent /exit"
  fi
  exit 0
fi
# Enter right after a burst of typed text can be swallowed (seen
# 2026-12-07 00:05: text sat unsent in the box). So: pause, Enter,
# then if the marker is still in the bottom lines (the input box),
# press Enter again. An Enter on an empty box does nothing.
D=${WAKE_ENTER_DELAY:-1}
# Input box = lines between the last two rule lines (U+2500 "─").
in_box() {
  tm capture-pane -p -t "$S" | tac \
    | awk '/^\xe2\x94\x80\xe2\x94\x80/{n++; next} n==1' \
    | grep -qF "$M"
}
tm send-keys -t "$S" -l "$M: $line" || exit 0
sleep "$D"; tm send-keys -t "$S" Enter
for i in 1 2 3; do
  sleep "$D"; in_box || break
  log "wake: text still in input box, Enter again ($i)"
  tm send-keys -t "$S" Enter
done
rm -f "$IDLE"; flow_done
log "woke Claude: $(printf '%s' "$line" | cut -c1-120)"
exit 0
