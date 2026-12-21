#!/bin/sh
# install-daily-reflection.sh: daily 05:00 reflection (#206).
# Usage:  sh install-daily-reflection.sh OWNER/NAME
# Creates and pins a "Daily reflection" issue in OWNER/NAME once
# (reuses it on re-run), writes the private env file, turns the
# timer on. Needs gh (logged in) and claude. Undo:
#   sh modules/claude/weekly-report/install-weekly-report.sh \
#     --off daily-reflection
# (#1864: runs in the shared weekly-report.timer)
#   systemctl --user disable --now label-issue-types.timer
set -eu
R=${1:-}
case "$R" in */*) ;; *) echo "Usage: sh $0 OWNER/NAME"; exit 2 ;; esac
HERE=$(cd "$(dirname "$0")" && pwd)
E=$HOME/.config/claude-setup/daily-reflection.env
mkdir -p "$(dirname "$E")" "$HOME/.config/systemd/user"
N=$(gh issue list -R "$R" --state open \
  --search 'in:title "Daily reflection"' --json number,title \
  --jq '[.[]|select(.title=="Daily reflection")][0].number // empty')
if [ -z "$N" ]; then
  TAG=$("$HERE/../../../tools/board" tag 2>/dev/null) || TAG="[L4]"  # #414
  U=$(gh issue create -R "$R" --title "Daily reflection" --body \
    "$TAG One comment per day: counts, recurring problems, proposed changes. Each proposal is its own card with a yes|no question. Plan: claude-setup wiki/plans/daily-reflection.md")
  N=${U##*/}
  gh issue pin "$N" -R "$R"
fi
# #1084: update our two keys in place, keep every other line
# (e.g. SIGNALS_ISSUE); write a temp file, then mv (atomic).
TMP=$(mktemp "$E.XXXXXX")
trap 'rm -f "$TMP"' EXIT
chmod 600 "$TMP"
{ [ -f "$E" ] && cat "$E"; true; } | awk -v r="$R" -v i="$R#$N" '
  /^REFLECTION_REPO=/  { if (!a++) print "REFLECTION_REPO=" r; next }
  /^REFLECTION_ISSUE=/ { if (!b++) print "REFLECTION_ISSUE=" i; next }
  { print }
  END { if (!a) print "REFLECTION_REPO=" r
        if (!b) print "REFLECTION_ISSUE=" i }' > "$TMP"
mv "$TMP" "$E"
cp "$HERE/label-issue-types.service" "$HERE/label-issue-types.timer" \
  "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
sh "$HERE/../weekly-report/install-weekly-report.sh" daily-reflection
# #780: hourly type labels so new cards keep up (add-only)
systemctl --user enable --now label-issue-types.timer
echo "daily reflection: timer on; issue #$N"
