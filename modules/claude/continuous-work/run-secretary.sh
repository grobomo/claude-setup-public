#!/bin/sh
# run-secretary.sh: collect new user issues/comments into the queue and
# relay Claude's queued replies to GitHub. Run by the fast-lane clock job every
# 2 min; needs no running Claude. Plan: wiki/plans/github-secretary.md.
# Logs one line per run to the shared work log only when something
# happened or failed (quiet otherwise).
HERE=$(cd "$(dirname "$0")" && pwd)
SEC=${SECRETARY:-$HERE/../../../tools/secretary}
LOG=${LOG:-${STATE_DIR:-$HOME/.local/state/claude-setup}/claude-work.log}
mkdir -p "$(dirname "$LOG")"
log() { echo "$(date '+%F %T') secretary: $*" >> "$LOG"; }
rc=0; fail=; skipped=
T0=$(date +%s)  # #3440: start of the pass, for the time left
# #3493: every step after relay gets the time left of SECRETARY_MAX_SEC
# minus a margin (SECRETARY_MARGIN), so one slow step cannot eat the pass.
MAXS=${SECRETARY_MAX_SEC:-110}; MARGIN=${SECRETARY_MARGIN:-10}
# room NAME DEFAULT_CAP: sets bt = the cap, or logs "NAME skipped" and
# returns 1 when no time is left.
room() {
  bt=$(( MAXS - ($(date +%s) - T0) - MARGIN )); [ "$bt" -gt "$2" ] && bt=$2
  [ "$bt" -ge 1 ] && return 0
  log "$1 skipped: no time left in this pass"; skipped="$skipped${skipped:+; }$1: no time left"; return 1
}
# #835: a failed step used to log only to $LOG, so the journal showed
# "status=1/FAILURE" with no reason. Now each step retries once; a
# GitHub/network/lock blip that still fails is "skipped: REASON"
# (exit 0, no last-ok: the heartbeat still sees a long outage); any
# other error exits 1 with one "secretary: FAILED ..." stderr line.
RETRY_SLEEP=${RETRY_SLEEP:-5}
# Error text of a blip: gh's "HTTP %d: %s" (5xx) and Go net errors
# (strings in the gh binary), timeout(1) exit 124, sqlite busy.
BLIP='HTTP 5[0-9][0-9]|i/o timeout|TLS handshake timeout|connection reset by peer|connection refused|unexpected EOF|no such host|network is unreachable|context deadline exceeded|database is locked|timed out after|Something went wrong while executing your query'
# #3558: a rate limit (gh "API rate limit exceeded", our "secondary
# rate limit" guard, exit 75) is skipped at once: a retry 5 s later
# only spends more of the quota.
RATE='rate limit'
# step NAME CMD...: run CMD (60 s cap), once more on failure. Sets
# out (its output). Returns 0 ok, 1 real failure (logged, rc=1),
# 2 skipped blip (logged). A real failure on either try is real.
# #3413: "step NAME -t SECS CMD..." gives the step its own time cap
# and no retry on a timeout (a slow step is skipped, not run twice).
# A TERM (systemd stop) logs the step it hit: "killed by TERM in X".
cur=start; _ef=
trap '[ -n "$_ef" ] && rm -f "$_ef"; log "killed by TERM in $cur"; exit 143' TERM
step() {
  _n=$1; shift; _t=0; _s=${STEP_T:-60}; _nr=
  [ "$1" = -t ] && { _s=$2; _nr=1; shift 2; }
  cur=$_n
  while :; do
    # Card NC of #1728 (decision 0069): stderr is caught apart, so
    # the reason is its last line, not a success line on stdout
    # (was "FAILED qa-close: #2290 -> Done"). out = stdout + stderr.
    _ef=$(mktemp); out=$(timeout "$_s" "$@" 2>"$_ef"); _e=$?
    _se=$(cat "$_ef"); rm -f "$_ef"; _ef=
    [ -n "$_se" ] && out="$out${out:+
}$_se"
    [ $_e -eq 0 ] && return 0
    _w=$(printf '%s\n' "$_se" | grep . | tail -n 1 | cut -c1-200)
    [ -n "$_w" ] || _w=$(printf '%s\n' "$out" | grep . | tail -n 1 | cut -c1-200)
    [ $_e -eq 124 ] && _w="timed out after $_s s"
    [ -n "$_w" ] || _w="exit $_e, no output"
    if [ $_e -eq 124 ] && [ -n "$_nr" ]; then
      log "$_n skipped: $_w (not retried)"; skipped="$skipped${skipped:+; }$_n: $_w"; return 2
    fi
    if printf '%s\n%s\n' "$out" "$_w" | grep -qi "$RATE"; then
      log "$_n skipped: $_w (not retried)"; skipped="$skipped${skipped:+; }$_n: $_w"; return 2
    fi
    printf '%s\n%s\n' "$out" "$_w" | grep -qE "$BLIP" || break
    _t=$((_t+1)); [ $_t -ge 2 ] && break
    sleep "$RETRY_SLEEP"
  done
  if [ $_t -ge 2 ]; then
    log "$_n skipped: $_w (retried once)"; skipped="$skipped${skipped:+; }$_n: $_w"; return 2
  fi
  rc=1; log "$_n FAILED: $_w"; fail="$fail${fail:+; }$_n: $_w"; return 1
}
# #3513: collect and relay get their cap from room() too (at most
# STEP_T), and -t: a timeout is skipped, not run twice; a blip
# (HTTP 502) still gets its one retry.
c=; room collect "${STEP_T:-60}" && { step collect -t "$bt" python3 -I "$SEC" collect; c=$out; }
[ $rc -eq 0 ] && [ -z "$skipped" ] && cok=1
# one line per repo now ("OWNER/NAME: queued N"); keep only news
c=$(printf '%s\n' "$c" | grep -vE '(^|: )queued 0$|^repo discovery: 0 new$' | paste -sd ';' -)
[ -n "$c" ] && [ "$cok" = 1 ] && log "$c"
# #3413: relay right after collect, so a slow qa-close never delays
# Claude's replies. #1076 QA notes: own unit qa-notes.timer since
# #1378 (a 10-min run here held the relay).
room relay "${STEP_T:-60}" && step relay -t "$bt" python3 -I "$SEC" relay && case "$out" in "relay: sent 0, failed 0") ;; *) [ $rc -eq 0 ] && log "$out" ;; esac
# #167: close Verify cards whose 48 h watch passed with no reply. Only
# after a good collect, so a reply that just arrived is seen first.
BOARD=${BOARD-$HERE/../../../tools/board}
if [ -n "$BOARD" ] && [ "$cok" = 1 ]; then
  # #3440, #3493: the cap is at most the time left minus the margin, so a
  # slow qa-close ends in a skip, not a kill.
  if room qa-close "${QA_CLOSE_T:-90}"; then
    step qa-close -t "$bt" python3 -I "$BOARD" qa-close; qr=$?; q=$out
    [ $qr -eq 0 ] && [ -n "$q" ] && log "qa-close: $(printf '%s\n' "$q" | paste -sd ';' -)"
  fi
fi
# #172: L2 (quarantined Sonnet) triages each new user issue; its
# reply goes out on the next relay. Runs after relay so a slow L2
# never delays Claude's replies; needs only a good collect.
# Off: L1= (empty).
L1=${L1-$HERE/../../l1-support/triage-issue-with-l1}
# Stop all (#250): keep collecting and relaying, but start no Claude.
if [ -e "${STATE_DIR:-$HOME/.local/state/claude-setup}/STOP-ALL" ] && [ -n "$L1" ]; then
  log "STOP-ALL set; L2 skipped"; L1=
fi
# #461: daily cap or usage pause: check once, log one line a day
# (marker holds the date), skip both loops. Was ~1 line per issue
# per tick. Exit 3 (skipped, e.g. cap hit mid-loop) is not logged.
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
if [ -n "$L1" ] && [ "$cok" = 1 ]; then
  cur="L2 capped"
  if room "L2 capped" 60; then
    why=$(timeout "$bt" python3 -I "$L1" capped 2>/dev/null); ce=$?
    if [ $ce -eq 0 ]; then
      [ "$(cat "$ST/l2-capped-day" 2>/dev/null)" = "$(date +%F)" ] || { log "L2 skipped today: $why"; date +%F > "$ST/l2-capped-day"; }
      L1=
    elif [ $ce -eq 124 ]; then
      log "L2 capped skipped: timed out after $bt s"; skipped="$skipped${skipped:+; }L2 capped: timed out"; L1=
    fi
  else
    L1=
  fi
fi
# #3440: L2 runs as its own unit (secretary-l2) and the pass does not wait
# for it. One L2 unit at a time. #3447: collect reports an issue as new only
# once, so the refs of this tick are saved in $ST/l2-refs-pending when the
# unit is active or fails to start, and the next free tick triages them too.
# SYSTEMD_RUN and SYSTEMCTL override the binaries (tests).
if [ -n "$L1" ] && [ "$cok" = 1 ]; then
  SAVED=$ST/l2-refs-pending
  refs=$(printf '%s\n' "$c" | tr ';' '\n' | awk '
    { p = ""; if ($1 ~ /^[^ ]+\/[^ ]+:$/) p = substr($1, 1, length($1) - 1)
      n = split($0, a, "#")
      for (i = 2; i <= n; i++) if (a[i] ~ /^[0-9]+ new issue/) { split(a[i], b, " "); print p "#" b[1] } }')
  refs="$(cat "$SAVED" 2>/dev/null)
$refs"
  if "${SYSTEMCTL:-systemctl}" --user -q is-active secretary-l2.service 2>/dev/null; then
    printf '%s\n' "$refs" | grep . | awk '!s[$0]++' > "$SAVED.tmp" && mv "$SAVED.tmp" "$SAVED"
  else
    # #421: issues Claude itself opened (collect skips them): "pending".
    cur="L2 pending"
    if room "L2 pending" 120; then
      pr=$(timeout "$bt" python3 -I "$L1" pending 2>/dev/null); pe=$?
      if [ $pe -eq 124 ]; then
        log "L2 pending skipped: timed out after $bt s"; skipped="$skipped${skipped:+; }L2 pending: timed out"
      else
        refs="$refs
$pr"
      fi
    fi
    refs=$(printf '%s\n' "$refs" | grep . | awk '!s[$0]++')
    if [ -n "$refs" ]; then
      cur="start L2"
      # shellcheck disable=SC2086
      if "${SYSTEMD_RUN:-systemd-run}" --user -q --collect --unit=secretary-l2 \
        --setenv=PATH --setenv=LOG="$LOG" --setenv=STATE_DIR="$ST" \
        -- /bin/sh "$HERE/run-secretary-l2.sh" "$L1" $refs 2>/dev/null; then
        rm -f "$SAVED"
      else
        log "L2 unit not started"
        printf '%s\n' "$refs" > "$SAVED"
      fi
    fi
  fi
fi
# #835: one stderr line (the journal) for a failed or skipped run.
if [ $rc -ne 0 ]; then
  echo "secretary: FAILED $fail${skipped:+ (also skipped: $skipped)}" >&2
elif [ -n "$skipped" ]; then
  echo "secretary: skipped: $skipped (retried once; transient)" >&2
else
  date +%s > "${STATE_DIR:-$HOME/.local/state/claude-setup}/secretary-last-ok"
fi
exit $rc
