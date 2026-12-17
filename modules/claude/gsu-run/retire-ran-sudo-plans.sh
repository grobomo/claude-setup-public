#!/bin/sh
# retire-ran-sudo-plans.sh v2 (#107)
# gsu stacks every file in sudo-plans/ into one "yes", so a plan
# left there after a good run runs again (it happened 3 times; a
# lesson alone did not stop it). This moves a plan to
# sudo-plans-done/ once one gsu window ran every one of its steps
# with exit 0 (gsu-if-ok/gsu-if-fail steps are optional). Only runs
# newer than the plan file count: a new plan that repeats an old
# command must wait for its own run. Plans with
# no gsu steps ("$ sudo" style) are left alone. No root: it reads
# the gsu run.log files (group-readable).
# Run by claude-sudo-audit-post.service after each window; safe to
# run by hand any time. Env (tests): STATE_DIR, ROOT_LOG.
set -u
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
ROOT_LOG=${ROOT_LOG:-/var/log/claude-sudo-window}
P=$ST/sudo-plans; DONE=$ST/sudo-plans-done
log() {
  echo "retire-ran-sudo-plans: $*"
  logger -t retire-ran-sudo-plans "$*" 2>/dev/null || true
}
[ -d "$P" ] || exit 0
for f in "$P"/*.md; do
  [ -f "$f" ] || continue
  for r in "$ROOT_LOG"/*/run.log; do
    [ -r "$r" ] || continue
    [ -n "$(find "$r" -newer "$f" 2>/dev/null)" ] || continue
    # file 1 = plan (needed steps), file 2 = run.log (steps exit 0)
    awk '
      FNR == NR {
        if (match($0, /^\$ gsu-(run|run-private|ask|check) /)) {
          need[substr($0, RLENGTH + 1)] = 1; n++
        }
        next
      }
      /^== step [0-9]+ \([^)]*\): / {
        c = $0; sub(/^== step [0-9]+ \([^)]*\): /, "", c); cmd[$3] = c
        next
      }
      /^== step [0-9]+ exit 0$/ { if ($3 in cmd) ok[cmd[$3]] = 1 }
      END {
        if (n == 0) exit 1
        for (s in need) if (!(s in ok)) exit 1
        exit 0
      }' "$f" "$r" || continue
    w=$(basename "$(dirname "$r")")
    mkdir -p "$DONE" || exit 1
    to=$DONE/$w-$(basename "$f")
    [ -e "$to" ] && to=$DONE/$w-$$-$(basename "$f")
    mv "$f" "$to" && log "moved $(basename "$f"): all steps ran OK in window $w"
    break
  done
done
exit 0
