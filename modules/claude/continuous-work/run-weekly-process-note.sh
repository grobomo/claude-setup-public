#!/bin/sh
# run-weekly-process-note.sh: draft the weekly process note and hand it
# to the manager as ONE secretary alert item (#517, more-workers step 8).
# Run by weekly-process-note.timer (Mon 08:00 America/Chicago). Posts
# nothing to GitHub itself: the manager reviews and posts on #239.
# Guards: STOP-ALL = do nothing; at most one item per ISO week (state
# file), so a re-run or a catch-up after downtime adds no duplicate.
# Env (tests): DRAFT, SECRETARY, STATE_DIR, LOG, WEEK.
HERE=$(cd "$(dirname "$0")" && pwd)
DRAFT=${DRAFT:-$HERE/../../../tools/draft-weekly-process-note}
SEC=${SECRETARY:-$HERE/../../../tools/secretary}
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
LOG=${LOG:-$ST/claude-work.log}
WEEK=${WEEK:-$(date +%G-W%V)}
TITLE="Weekly process note draft: review and post on #239"
mkdir -p "$ST" "$(dirname "$LOG")"
log() { echo "$(date '+%F %T') weekly-note: $*" >> "$LOG"; }
if [ -e "$ST/STOP-ALL" ]; then log "STOP-ALL set; skipped"; exit 0; fi
# #1878 (Phase 5 step 7): pair "replies" is new -> the hub reporter owns
# this report: post nothing. A missing or failing switch tool reads as old.
CUT=${CUTOVER_CMD-$HERE/../../../tools/cutover}
if [ -x "$CUT" ] && "$CUT" is-new replies >/dev/null 2>&1; then
  log "replies switch new: skipped"; exit 0
fi
if [ "$(cat "$ST/weekly-note-week" 2>/dev/null)" = "$WEEK" ]; then
  log "$WEEK already handed over; skipped"; exit 0
fi
d=$(timeout 300 python3 -I "$DRAFT" 2>&1); rc=$?
if [ $rc -ne 0 ] || [ -z "$d" ]; then
  why=$(printf '%s\n' "$d" | tail -n 1 | cut -c1-200)
  python3 -I "$SEC" add-local alert "Weekly process note draft FAILED" \
    "draft-weekly-process-note failed (exit $rc) or printed nothing. Last line: ${why:-none}. Run tools/draft-weekly-process-note by hand." >/dev/null
  log "draft FAILED (exit $rc): $why"
  exit 1
fi
python3 -I "$SEC" add-local alert "$TITLE" "$d" >/dev/null || { log "add-local FAILED"; exit 1; }
echo "$WEEK" > "$ST/weekly-note-week"
log "$WEEK draft handed to the manager"
